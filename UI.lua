-- Auctionator Price History: window, tabs, AH docking/follow, tooltip, slash
local ADDON, ns = ...

local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetItemIcon = (C_Item and C_Item.GetItemIconByID) or GetItemIcon

local DEFAULTS = {
  window = 30, tooltip = true, autoOpen = true, follow = true, dock = true, tab = 1, size = 1,
  model = "linear", ma = { [7] = true, [14] = false, [30] = true, [90] = false },
  showPurchases = true, tooltipShift = false, tooltipBuys = true, purchases = {},
  trackerPeriod = 30, trackerView = "overview", ledger = {},
  dealDisc = 0.20, dealSort = "profit", dealSkipFalling = true,
  style = { preset = "game", panel = "black", grid = "major", border = false, ticks = true, fill = true,
            points = "none", width = "normal", palette = "classic", font = "game", titles = false,
            legend = "off", band = "shaded", supply = true, reset = true },
  hiddenStats = { pctile = true, median = true, allLow = true, allHigh = true, supplyChg = true }, trackerChar = nil,
}
local db

local FRAME_W, FRAME_H = 760, 470
local CONTENT_TOP = -92
local PLOT_X, PLOT_TOP = 66, -100
local PLOT_W, PLOT_H = 410, 236
local SIDE_X = PLOT_X + PLOT_W + 64
local FONT_SMALL = "GameFontHighlightSmall"

local COL = {
  price    = { 1.00, 0.80, 0.20, 1.0 },
  area     = { 1.00, 0.80, 0.20 },
  trend    = { 0.80, 0.82, 0.88, 0.55 },
  forecast = { 0.35, 0.90, 0.55, 1.0 },
  band     = { 0.35, 0.90, 0.55, 0.14 },
  fcZone   = { 1, 1, 1, 0.03 },
  grid     = { 1, 1, 1, 0.06 },
  axis     = { 1, 1, 1, 0.22 },
  avgLine  = { 1, 1, 1, 0.35 },
  plotBg   = { 0.035, 0.035, 0.045, 0.92 },
  border   = { 1, 1, 1, 0.10 },
  cross    = { 1, 1, 1, 0.35 },
  tagBg    = { 0.13, 0.13, 0.16, 0.95 },
  week     = { 1.00, 0.45, 0.25, 1.0 },
  buy      = { 0.20, 0.90, 1.00, 1.0 },
  buyLine  = { 0.20, 0.90, 1.00, 0.45 },
  supply   = { 0.55, 0.62, 0.75, 0.45 },
}
local MA_SPANS = { 7, 14, 30, 90 }
local MA_COL = {
  [7]  = { 0.36, 0.66, 1.00, 0.95 },
  [14] = { 0.74, 0.54, 1.00, 0.95 },
  [30] = { 0.27, 0.84, 0.80, 0.95 },
  [90] = { 1.00, 0.48, 0.62, 0.95 },
}

---------------------------------------------------------------------------
-- Chart appearance: presets, palettes, panel shades, fonts
---------------------------------------------------------------------------
local MEDIA = "Interface\\AddOns\\AuctionatorPriceHistory\\Media\\"
local STYLE_PRESETS = {
  game = { panel = "black", grid = "major", border = false, ticks = true, fill = true, points = "none",
           width = "normal", palette = "classic", font = "game", titles = false, legend = "off", band = "shaded",
           supply = true, reset = true },
  -- dark take on R/ggplot2 theme_bw(): panel border, fine grid, point markers, Okabe-Ito colours,
  -- clean sans-serif type, axis titles, caption and an in-panel legend
  scientific = { panel = "charcoal", grid = "fine", border = true, ticks = true, fill = false, points = "circle",
                 width = "thin", palette = "okabe", font = "clean", titles = true, legend = "left", band = "shaded",
                 supply = true, reset = true },
}
local PALETTES = {
  classic = { price = { 1.00, 0.80, 0.20 }, forecast = { 0.35, 0.90, 0.55 }, band = { 0.35, 0.90, 0.55 }, bandA = 0.14,
              buy = { 0.20, 0.90, 1.00 }, week = { 1.00, 0.45, 0.25 },
              ma = { [7] = { 0.36, 0.66, 1.00 }, [14] = { 0.74, 0.54, 1.00 }, [30] = { 0.27, 0.84, 0.80 }, [90] = { 1.00, 0.48, 0.62 } } },
  -- Okabe & Ito colour-blind-safe set (the price series is near-white, as a main series is on a dark panel)
  okabe = { price = { 0.94, 0.94, 0.94 }, forecast = { 0.84, 0.37, 0.00 }, band = { 0.72, 0.72, 0.75 }, bandA = 0.20,
            buy = { 0.94, 0.89, 0.26 }, week = { 0.94, 0.94, 0.94 },
            ma = { [7] = { 0.34, 0.71, 0.91 }, [14] = { 0.90, 0.62, 0.00 }, [30] = { 0.00, 0.62, 0.45 }, [90] = { 0.80, 0.47, 0.65 } } },
  -- viridis steps for the averages, plasma accents for forecast and purchases
  viridis = { price = { 0.94, 0.94, 0.94 }, forecast = { 0.80, 0.28, 0.47 }, band = { 0.72, 0.72, 0.75 }, bandA = 0.20,
              buy = { 0.97, 0.58, 0.25 }, week = { 0.94, 0.94, 0.94 },
              ma = { [7] = { 0.28, 0.40, 0.75 }, [14] = { 0.13, 0.57, 0.55 }, [30] = { 0.37, 0.79, 0.38 }, [90] = { 0.99, 0.91, 0.15 } } },
}
local PANELS = {
  black    = { 0.035, 0.035, 0.045, 0.92 },
  dark     = { 0.075, 0.080, 0.095, 0.95 },
  charcoal = { 0.140, 0.145, 0.160, 0.97 },
}
local LINE_WIDTH = { thin = 1.25, normal = 2, thick = 3 }
local SUPPLY_H = 30
local MARK_TEX = { circle = MEDIA .. "Circle", ring = MEDIA .. "Ring", triangle = MEDIA .. "Triangle" }

local state = { link = nil, hist = {}, key = nil, extraKeys = nil, dailyOffset = 0 }
local frame, pages, plot
local statRows
local chart = {}
local points, pointN = {}, 0 -- hover targets, tables reused between redraws

local function AddPoint(x, y, kind, entry, day, mid, lo, hi, idx)
  pointN = pointN + 1
  local p = points[pointN]
  if not p then p = {}; points[pointN] = p end
  p.x, p.y, p.kind, p.entry, p.day, p.mid, p.lo, p.hi, p.idx = x, y, kind, entry, day, mid, lo, hi, idx
end
local dockedToAH = false
local UpdateLaunchers -- defined near the end
local SetItem, SelectTab -- defined further down, used by earlier closures
local LayoutStats, ToggleStatPicker

local function Report(err)
  print("|cffff5050Price History error:|r " .. tostring(err))
  if debugstack then print("|cff808080" .. (debugstack(2, 3, 0) or "") .. "|r") end
end

local function EnsureDB()
  if db then return end
  AuctionatorPriceHistoryDB = AuctionatorPriceHistoryDB or {}
  db = AuctionatorPriceHistoryDB
  if not db.tabsV2 then -- 1.11 removed two tabs: old 4/5 are now 2/3
    db.tabsV2 = true
    db.tab = ({ [4] = 2, [5] = 3 })[db.tab or 1] or 1
  end
  for k, v in pairs(DEFAULTS) do
    if type(v) == "table" then
      if type(db[k]) ~= "table" then db[k] = {} end
      for k2, v2 in pairs(v) do if db[k][k2] == nil then db[k][k2] = v2 end end
    elseif db[k] == nil then
      db[k] = v
    end
  end
end

-- Your recorded AH purchases for an item (newest last), if shown
local function GetBuys(link, ignoreOption)
  if not db or not db.purchases or (not ignoreOption and db.showPurchases == false) then return nil end
  local id = link and ns.ItemIDFromLink(link)
  local list = id and db.purchases[tostring(id)]
  if list and #list > 0 then return list end
end

local function BuyDay(b) return (b.t - ns.ScanDay0()) / ns.DAY end

---------------------------------------------------------------------------
-- Live prices: the lowest listing seen in AH search results this session.
-- Session-only (never saved), capped, a few numbers per item.
---------------------------------------------------------------------------
local live, liveN, LIVE_MAX, LIVE_FRESH = {}, 0, 150, 30 * 60

-- price is per item. For single auctions also: q = items in the listing that gave it,
-- low/lowQ = the cheapest auction outright (its buyout and size), when that's a different listing.
local function SetLive(itemID, price, q, low, lowQ)
  if not itemID or not price or price <= 0 then return false end
  local e = live[itemID]
  if not e then
    liveN = liveN + 1
    if liveN > LIVE_MAX then wipe(live); liveN = 1 end
    e = {}
    live[itemID] = e
  end
  local changed = e.p ~= price or e.q ~= q or e.low ~= low
  e.p, e.t, e.q, e.low, e.lowQ = price, time(), q, low, lowQ
  return changed
end

-- the AH just said there's nothing listed: drop any earlier live price for the item
local function ClearLive(itemID)
  if itemID and live[itemID] then live[itemID] = nil; liveN = liveN - 1; return true end
  return false
end

-- largest stack the item can form; a listing can never hold more than this
local function MaxStack(itemID)
  local n
  if C_Item and C_Item.GetItemMaxStackSizeByID then
    local ok, v = pcall(C_Item.GetItemMaxStackSizeByID, itemID); if ok then n = v end
  end
  if not n then n = select(8, GetItemInfo(itemID)) end
  return n
end

-- price, age in seconds (only if seen in the last 30 minutes)
local function LivePrice(itemID)
  local e = itemID and live[itemID]
  if e and time() - e.t <= LIVE_FRESH then return e.p, time() - e.t, e end
end

local function AgeText(sec)
  if sec < 60 then return "just now" end
  if sec < 3600 then return math.floor(sec / 60) .. "m ago" end
  return math.floor(sec / 3600) .. "h ago"
end

-- "5g each in a stack of 3" reads as 5g for one unless it says so
local function LiveText(p, age, e)
  if e and e.q and e.q > 1 then -- short enough for the stats column; the chart tooltip has the rest
    return ns.Money(p) .. " |cffb0b0b0ea\194\183x" .. e.q .. "|r |cff40ff40live|r"
  end
  return ns.Money(p) .. " |cff40ff40live " .. AgeText(age) .. "|r"
end

---------------------------------------------------------------------------
-- Ledger: your purchases, sales and listing deposits (saved, compact rows).
--   buys  {time, itemID, quantity, totalPaid}
--   sales {time, itemID, quantity, gross, ahCut, depositRefunded}
--   posts {time, itemID, quantity, depositPaid}
-- Old rows are folded into per-item totals so the file stays small.
---------------------------------------------------------------------------
local LEDGER_KEEP, LEDGER_FOLD = 2000, 400
ns.ledgerVersion = 0

-- which column of each row holds the character (index into L.chars)
local CHAR_COL = { buys = 5, posts = 5, sales = 7 }
local charIndexCache

local function CharIndexFor(L, name)
  if not name or name == "" then return nil end
  L.chars = L.chars or {}
  for i, n in ipairs(L.chars) do if n == name then return i end end
  L.chars[#L.chars + 1] = name
  return #L.chars
end

local function CurrentCharIndex(L)
  if not charIndexCache then
    charIndexCache = CharIndexFor(L, UnitName and UnitName("player") or nil)
  end
  return charIndexCache
end

local function Ledger()
  local L = db.ledger
  L.buys, L.sales, L.posts = L.buys or {}, L.sales or {}, L.posts or {}
  L.names, L.archive = L.names or {}, L.archive or {}
  if not L.migrated then
    -- seed with purchases recorded before the ledger existed
    local rows = {}
    for key, list in pairs(db.purchases or {}) do
      for _, b in ipairs(list) do rows[#rows + 1] = { b.t, tonumber(key), b.q or 1, (b.u or 0) * (b.q or 1) } end
    end
    table.sort(rows, function(a, b) return a[1] < b[1] end)
    for _, r in ipairs(rows) do L.buys[#L.buys + 1] = r end
    L.migrated = true
  end
  if not L.charsBackfilled then
    L.charsBackfilled = true
    for _, r in ipairs(L.buys) do
      if not r[5] then
        for _, b in ipairs((db.purchases or {})[tostring(r[2])] or {}) do
          if b.t == r[1] and b.c then r[5] = CharIndexFor(L, b.c); break end
        end
      end
    end
  end
  return L
end

local ARCH_FIELD = { buys = { 3, "qb", 4, "spent" }, sales = { 3, "qs", 4, "gross", 5, "cut", 6, "refund" }, posts = { 4, "depPaid" } }

local function LedgerAdd(listName, row, name)
  local L = Ledger()
  row[CHAR_COL[listName]] = CurrentCharIndex(L)
  local list = L[listName]
  list[#list + 1] = row
  if name and row[2] then L.names[row[2]] = name end
  if #list > LEDGER_KEEP then
    -- fold the oldest rows into per-item archive totals (still counted under "All")
    local f = ARCH_FIELD[listName]
    for i = 1, LEDGER_FOLD do
      local r = list[i]
      local a = L.archive[r[2]]
      if not a then a = {}; L.archive[r[2]] = a end
      for j = 1, #f, 2 do a[f[j + 1]] = (a[f[j + 1]] or 0) + (r[f[j]] or 0) end
      L.archivedBefore = math.max(L.archivedBefore or 0, r[1])
    end
    local n = #list
    for i = 1, n - LEDGER_FOLD do list[i] = list[i + LEDGER_FOLD] end
    for i = n - LEDGER_FOLD + 1, n do list[i] = nil end
  end
  ns.ledgerVersion = ns.ledgerVersion + 1
end

local cleanFont
local function CleanFont()
  if cleanFont == nil then
    cleanFont = false
    if CreateFont then
      local f = CreateFont("AuctionatorPriceHistoryCleanFont")
      local ok, res = pcall(f.SetFont, f, MEDIA .. "LiberationSans-Regular.ttf", 10, "")
      if ok and res ~= false then cleanFont = f end
    end
  end
  return cleanFont or nil
end

local function SetRGB(dst, src, a)
  dst[1], dst[2], dst[3] = src[1], src[2], src[3]
  if a then dst[4] = a end
end

local function TrendColor(label)
  if not label then return "|cffcccccc" end
  if label:find("Rising") then return "|cff40ff40" end
  if label:find("Falling") then return "|cffff5050" end
  return "|cffcccccc"
end

---------------------------------------------------------------------------
-- Chart primitives (pooled, parented to the plot)
---------------------------------------------------------------------------
local pools = { line = {}, tex = {}, grad = {}, fs = {}, mark = {} }
local used = { line = 0, tex = 0, grad = 0, fs = 0, mark = 0 }

local function ReleaseAll()
  for kind, list in pairs(pools) do
    for _, obj in ipairs(list) do obj:Hide() end
    used[kind] = 0
  end
end

local function Acquire(kind)
  used[kind] = used[kind] + 1
  local obj = pools[kind][used[kind]]
  if not obj then
    if kind == "line" then obj = plot:CreateLine(nil, "ARTWORK")
    elseif kind == "fs" then obj = plot:CreateFontString(nil, "OVERLAY", FONT_SMALL)
    else obj = plot:CreateTexture(nil, "BACKGROUND") end
    pools[kind][used[kind]] = obj
  end
  obj:Show()
  return obj
end

local function Line(x1, y1, x2, y2, c, thick, sub, layer)
  local l = Acquire("line")
  l:SetDrawLayer(layer or "ARTWORK", sub or 0)
  l:SetColorTexture(c[1], c[2], c[3], c[4])
  l:SetThickness(thick or 2)
  l:SetStartPoint("BOTTOMLEFT", plot, x1, y1)
  l:SetEndPoint("BOTTOMLEFT", plot, x2, y2)
end

local function Dashed(x1, y1, x2, y2, c, thick, sub, dash, gap)
  dash, gap = dash or 6, gap or 4
  local dx, dy = x2 - x1, y2 - y1
  local len = math.sqrt(dx * dx + dy * dy)
  if len < 1 then return end
  local ux, uy, t = dx / len, dy / len, 0
  while t < len do
    local e = math.min(t + dash, len)
    Line(x1 + ux * t, y1 + uy * t, x1 + ux * e, y1 + uy * e, c, thick, sub)
    t = e + gap
  end
end

local function Rect(x, y, w, h, c, layer, sub)
  local t = Acquire("tex")
  t:SetDrawLayer(layer or "BACKGROUND", sub or 0)
  t:SetColorTexture(c[1], c[2], c[3], c[4])
  t:ClearAllPoints()
  t:SetPoint("BOTTOMLEFT", plot, "BOTTOMLEFT", x, y)
  t:SetSize(math.max(w, 1), math.max(h, 1))
  return t
end

-- vertical gradient (transparent at the bottom, alpha `a` at the top)
local function GradRect(x, y, w, h, c, a)
  local t = Acquire("grad")
  t:SetDrawLayer("BACKGROUND", 2)
  t:ClearAllPoints()
  t:SetPoint("BOTTOMLEFT", plot, "BOTTOMLEFT", x, y)
  t:SetSize(math.max(w, 1), math.max(h, 1))
  if not t.gradOK then
    t:SetColorTexture(1, 1, 1, 1)
    t.gradOK = (CreateColor and t.SetGradient and pcall(t.SetGradient, t, "VERTICAL",
      CreateColor(c[1], c[2], c[3], 0), CreateColor(c[1], c[2], c[3], a)))
      or (t.SetGradientAlpha and pcall(t.SetGradientAlpha, t, "VERTICAL", c[1], c[2], c[3], 0, c[1], c[2], c[3], a))
    if not t.gradOK then t:SetColorTexture(c[1], c[2], c[3], a * 0.45) end
    t.gradOK = t.gradOK and true or false
  end
end

local function Mark(x, y, size, c, shape, sub)
  local t = Acquire("mark")
  t:SetDrawLayer("OVERLAY", sub or 1)
  t:SetTexture(MARK_TEX[shape] or MARK_TEX.circle)
  t:SetVertexColor(c[1], c[2], c[3], 1)
  t:ClearAllPoints()
  t:SetPoint("CENTER", plot, "BOTTOMLEFT", x, y)
  t:SetSize(size, size)
end

local function Label(text, point, relPoint, x, y, r, g, b, font)
  local fs = Acquire("fs")
  if fs.rotated then fs:SetRotation(0); fs.rotated = nil end
  fs:SetFontObject(font or chart.font or FONT_SMALL)
  fs:SetDrawLayer("OVERLAY", 7)
  fs:ClearAllPoints()
  fs:SetPoint(point, plot, relPoint, x, y)
  fs:SetText(text)
  fs:SetTextColor(r or 0.62, g or 0.64, b or 0.70)
  return fs
end

-- value tag: dark pill with coloured text, anchored by its left/right/centre edge
local function Tag(text, anchor, x, y, c)
  local fs = Label(text, anchor, "BOTTOMLEFT", x + (anchor == "LEFT" and 4 or anchor == "RIGHT" and -4 or 0), y,
    c[1], c[2], c[3])
  local w = (fs:GetStringWidth() or 30) + 8
  local left = anchor == "LEFT" and x or anchor == "RIGHT" and x - w or x - w / 2
  Rect(left, y - 7, w, 14, COL.tagBg, "OVERLAY", 3)
  Rect(left, y - 7, 2, 14, c, "OVERLAY", 4)
end

---------------------------------------------------------------------------
-- Label/value side panels
---------------------------------------------------------------------------
local function BuildRows(parent, defs, top, spacing)
  local rows = {}
  for i, def in ipairs(defs) do
    local y = top - (i - 1) * spacing
    if def[1] == "-" then
      local h = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
      h:SetPoint("TOPLEFT", parent, "TOPLEFT", SIDE_X, y)
      h:SetText(def[2])
    else
      local lbl = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
      lbl:SetPoint("TOPLEFT", parent, "TOPLEFT", SIDE_X, y)
      lbl:SetText(def[2])
      local val = parent:CreateFontString(nil, "OVERLAY", FONT_SMALL)
      val:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -18, y)
      val:SetJustifyH("RIGHT")
      rows[def[1]] = val
    end
  end
  return rows
end

local function SetRows(rows, values)
  for k, fs in pairs(rows) do fs:SetText(values[k] or "|cff808080-|r") end
end

---------------------------------------------------------------------------
-- Flat toolbar buttons
---------------------------------------------------------------------------
local function FlatButton(parent, text, w, swatch)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, 18)
  b.bg = b:CreateTexture(nil, "BACKGROUND")
  b.bg:SetAllPoints()
  b.label = b:CreateFontString(nil, "OVERLAY", FONT_SMALL)
  if swatch then
    b.swatch = b:CreateTexture(nil, "ARTWORK")
    b.swatch:SetSize(8, 3)
    b.swatch:SetPoint("LEFT", 5, 0)
    b.swatch:SetColorTexture(swatch[1], swatch[2], swatch[3], 1)
    b.label:SetPoint("LEFT", b.swatch, "RIGHT", 4, 0)
  else
    b.label:SetPoint("CENTER")
  end
  b.label:SetText(text)
  b.color = swatch
  function b:SetActive(on)
    self.active = on
    if on then
      local c = self.color or { 1, 0.80, 0.20 }
      self.bg:SetColorTexture(c[1], c[2], c[3], 0.22)
      self.label:SetTextColor(1, 1, 1)
      if self.swatch then self.swatch:SetColorTexture(c[1], c[2], c[3], 1); self.swatch:SetAlpha(1) end
    else
      self.bg:SetColorTexture(1, 1, 1, 0.05)
      self.label:SetTextColor(0.55, 0.57, 0.62)
      if self.swatch then
        local c = self.color
        self.swatch:SetColorTexture(c[1], c[2], c[3], 1)
        self.swatch:SetAlpha(0.35)
      end
    end
  end
  b:SetScript("OnEnter", function(self)
    if not self.active then self.bg:SetColorTexture(1, 1, 1, 0.12) end
    if self.tip then
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine(self.tip[1], 1, 1, 1)
      GameTooltip:AddLine(self.tip[2], 0.8, 0.8, 0.8, true)
      GameTooltip:Show()
    end
  end)
  b:SetScript("OnLeave", function(self) self:SetActive(self.active); GameTooltip:Hide() end)
  b:SetActive(false)
  return b
end

---------------------------------------------------------------------------
-- Tab 1: chart + stats
---------------------------------------------------------------------------
local STAT_DEFS = {
  { "current",   "Current price" },
  { "lastSeen",  "Last scanned" },
  { "weekAgo",   "Price 7 days ago" },
  { "weekChg",   "Change vs 7 days ago" },
  { "avgWin",    "Range average" },
  { "avg7",      "Avg this week" },
  { "avgChg",    "Week-over-week avg" },
  { "vs30",      "Current vs 30d avg" },
  { "signal",    "Signal" },
  { "pctile",    "Cheaper than" },
  { "median",    "Median (all data)" },
  { "allLow",    "Lowest recorded" },
  { "allHigh",   "Highest recorded" },
  { "supplyChg", "Listings vs last week" },
  { "buy",       "Your last buy" },
  { "buyVs",     "Now vs your buy" },
  { "range",     "Range low / high" },
  { "vol",       "Volatility" },
  { "trend",     "Trend" },
  { "trendRate", "Trend rate" },
  { "model",     "Forecast model" },
  { "fc",        "Forecast in 7 days" },
  { "fcRange",   "95% range" },
}

local function RangeName(w) return w == 0 and "All" or (w .. "D") end

local statLabels
local MAX_STAT_ROWS = 18 -- what fits between the button and the footer
function LayoutStats()
  if not statRows then return end
  local y, shown = PLOT_TOP - 22, 0
  for _, def in ipairs(STAT_DEFS) do
    local key = def[1]
    local lbl, val = statLabels[key], statRows[key]
    if db.hiddenStats[key] or shown >= MAX_STAT_ROWS then
      lbl:Hide(); val:Hide()
    else
      lbl:ClearAllPoints(); lbl:SetPoint("TOPLEFT", chart.statsPage, "TOPLEFT", SIDE_X, y)
      val:ClearAllPoints(); val:SetPoint("TOPRIGHT", chart.statsPage, "TOPRIGHT", -18, y)
      lbl:Show(); val:Show()
      y = y - 16
      shown = shown + 1
    end
  end
end

-- checklist window beside the main window (built on first use)
local statPicker
function ToggleStatPicker()
  if not statPicker then
    local pk = CreateFrame("Frame", nil, frame)
    pk:SetFrameStrata("DIALOG")
    pk:SetSize(230, 10)
    pk:EnableMouse(true)
    pk:SetClampedToScreen(true)
    local border = pk:CreateTexture(nil, "BACKGROUND", nil, -8)
    border:SetAllPoints()
    border:SetColorTexture(1, 0.82, 0.2, 0.35)
    local bg = pk:CreateTexture(nil, "BACKGROUND", nil, -7)
    bg:SetPoint("TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", -1, 1)
    bg:SetColorTexture(0.06, 0.06, 0.08, 0.97)
    local title = pk:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 12, -10)
    title:SetText("Stats to show")
    local hint = pk:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("TOPRIGHT", -28, -12)
    local close = CreateFrame("Button", nil, pk, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    local checks = {}
    local function CountShown()
      local n = 0
      for _, def in ipairs(STAT_DEFS) do if not db.hiddenStats[def[1]] then n = n + 1 end end
      return n
    end
    local function UpdateHint(full)
      hint:SetText((full and "|cffff6050" or "") .. CountShown() .. " / " .. MAX_STAT_ROWS .. " rows" .. (full and "|r" or ""))
    end
    local y = -32
    for _, def in ipairs(STAT_DEFS) do
      local key = def[1]
      local cb = CreateFrame("CheckButton", nil, pk, "UICheckButtonTemplate")
      cb:SetSize(22, 22)
      cb:SetPoint("TOPLEFT", 9, y)
      local text = cb.text or cb.Text
      if not text then
        text = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        text:SetPoint("LEFT", cb, "RIGHT", 2, 0)
      end
      text:SetFontObject("GameFontHighlightSmall")
      text:SetText(def[2])
      cb:SetScript("OnClick", function(self)
        local on = self:GetChecked()
        if on and CountShown() >= MAX_STAT_ROWS then -- column is full: untick another one first
          self:SetChecked(false); UpdateHint(true)
          return
        end
        db.hiddenStats[key] = not on
        UpdateHint(); LayoutStats()
      end)
      cb.key = key
      checks[#checks + 1] = cb
      y = y - 20
    end
    local function SyncAll()
      for _, c in ipairs(checks) do c:SetChecked(not db.hiddenStats[c.key]) end
      UpdateHint()
    end
    local function SetAll(hidden) -- "All" fills the column from the top
      for i, def in ipairs(STAT_DEFS) do db.hiddenStats[def[1]] = hidden or i > MAX_STAT_ROWS end
      SyncAll(); LayoutStats()
    end
    local all = FlatButton(pk, "First " .. MAX_STAT_ROWS, 60)
    all:SetPoint("TOPLEFT", 12, y - 6)
    all:SetScript("OnClick", function() SetAll(false) end)
    local none = FlatButton(pk, "None", 60)
    none:SetPoint("LEFT", all, "RIGHT", 4, 0)
    none:SetScript("OnClick", function() SetAll(true) end)
    pk:SetHeight(-(y - 6) + 30)
    pk:SetScript("OnShow", function(self)
      SyncAll()
      -- open beside the window, on whichever side has room
      self:ClearAllPoints()
      local right = (frame:GetRight() or 0) * frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
      if right + 240 <= (UIParent:GetRight() or 0) then
        self:SetPoint("TOPLEFT", frame, "TOPRIGHT", 4, -60)
      else
        self:SetPoint("TOPRIGHT", frame, "TOPLEFT", -4, -60)
      end
    end)
    frame:HookScript("OnHide", function() pk:Hide() end)
    pk:Hide()
    statPicker = pk
  end
  statPicker:SetShown(not statPicker:IsShown())
end

local function UpdateStats(s, ins, winAvg)
  local v = {}
  local liveP, liveAge, liveE = LivePrice(ns.ItemIDFromLink(state.link or ""))
  local cur = liveP or s.current
  v.current = liveP and LiveText(liveP, liveAge, liveE)
    or (ns.Money(s.current) .. " |cff808080scan|r")
  if s.daysSinceSeen <= 0 then v.lastSeen = "today"
  elseif s.daysSinceSeen == 1 then v.lastSeen = "yesterday"
  else v.lastSeen = "|cffff9933" .. s.daysSinceSeen .. " days ago|r" end
  if s.weekAgo then
    local d = s.today - s.weekAgoDay
    v.weekAgo = ns.Money(s.weekAgo) .. (d > 7 and ("|cff808080 (" .. d .. "d)|r") or "")
  end
  v.weekChg = s.weekAgo and ns.Pct((cur - s.weekAgo) / s.weekAgo)
  v.avgWin = winAvg and (ns.Money(winAvg) .. " |cff808080" .. RangeName(db.window) .. "|r")
  v.avg7 = s.avg7 and ns.Money(s.avg7)
  v.avgChg = s.avgWeekChange and ns.Pct(s.avgWeekChange)
  if ins then
    local pct, vs30, sig, sigCol = ns.PriceStanding(ins, cur)
    v.vs30 = vs30 and ns.Pct(vs30, true)
    if pct then v.pctile = string.format("%.0f%% of days", (1 - pct) * 100) end
    v.median = ins.median and ns.Money(ins.median)
    if ins.allLow then
      v.allLow = ns.Money(ins.allLow.low) .. " |cff808080" .. ns.DayLabel(ins.allLow.day) .. "|r"
      v.allHigh = ns.Money(ins.allHigh.low) .. " |cff808080" .. ns.DayLabel(ins.allHigh.day) .. "|r"
    end
    v.supplyChg = ins.supplyChg and ns.Pct(ins.supplyChg)
    v.signal = sig and ("|c" .. sigCol .. sig .. (liveP and " |cff40ff40(live)|r" or "") .. "|r")
  end
  local buys = GetBuys(state.link)
  if buys then
    local b = buys[#buys]
    v.buy = ns.MoneyTag(b.u) .. (b.q and b.q > 1 and (" x" .. b.q) or "") ..
      " |cff808080" .. date("%b %d", b.t) .. "|r"
    v.buyVs = ns.Pct((cur - b.u) / b.u)
  end
  v.range = ns.Money(s.low) .. " / " .. ns.Money(s.high)
  if s.volatility then
    local x = s.volatility
    local word = x < 0.08 and "|cff40ff40stable|r" or x < 0.2 and "|cffffd100moderate|r" or "|cffff5050high|r"
    v.vol = string.format("%s (%.0f%%)", word, x * 100)
  end
  if s.fit then
    v.trend = TrendColor(s.trendLabel) .. s.trendLabel .. "|r"
    v.trendRate = ns.Pct(s.fit.weeklyPct) .. " / week"
  else
    v.trend = "|cff808080need 3+ days|r"
  end
  if s.model then
    v.model = s.model.short
    if s.modelNote then v.model = "|cffff9933*|r " .. v.model end
    v.fc = ns.Money(s.forecast)
    v.fcRange = ns.Money(s.forecastLo) .. " - " .. ns.Money(s.forecastHi)
  end
  SetRows(statRows, v)
  chart.modelNote = s.modelNote
end

-- 1-2-5 "nice" tick spacing
local function NiceStep(range, count)
  if range <= 0 then return 1 end
  local raw = range / count
  local mag = 10 ^ math.floor(math.log10(raw))
  local norm = raw / mag
  local step = (norm < 1.5 and 1) or (norm < 3 and 2) or (norm < 7 and 5) or 10
  return step * mag
end

local function DayStep(span)
  for _, st in ipairs({ 1, 2, 3, 5, 7, 14, 30, 60, 90 }) do
    if span / st <= 6 then return st end
  end
  return 180
end

local function HideCrosshair()
  for _, k in ipairs({ "vLine", "hLine", "dot", "dotRing" }) do chart[k]:Hide() end
  chart.yTag:Hide(); chart.xTag:Hide()
end

local function ApplyStyle()
  local st = db.style
  local P = PALETTES[st.palette] or PALETTES.classic
  SetRGB(COL.price, P.price, 1)
  SetRGB(COL.area, P.price)
  SetRGB(COL.forecast, P.forecast, 1)
  SetRGB(COL.band, P.band, P.bandA)
  SetRGB(COL.buy, P.buy, 1)
  SetRGB(COL.buyLine, P.buy, 0.45)
  SetRGB(COL.week, P.week, 1)
  for span, c in pairs(P.ma) do SetRGB(MA_COL[span], c, 0.95) end
  local panel = PANELS[st.panel] or PANELS.black
  SetRGB(COL.plotBg, panel, panel[4])
  if chart.bg then chart.bg:SetColorTexture(COL.plotBg[1], COL.plotBg[2], COL.plotBg[3], COL.plotBg[4]) end
  if chart.border then
    if st.border then chart.border:SetColorTexture(0.70, 0.71, 0.76, 0.85)
    else chart.border:SetColorTexture(COL.border[1], COL.border[2], COL.border[3], COL.border[4]) end
  end
  chart.font = (st.font == "clean" and CleanFont()) or FONT_SMALL
  if chart.yTag then
    chart.yTag.text:SetFontObject(chart.font)
    chart.xTag.text:SetFontObject(chart.font)
  end
  if chart.refreshToolbar then chart.refreshToolbar() end
end
ns.ApplyStyle = function() if db then ApplyStyle() end end

local function RedrawChart()
  ApplyStyle()
  local st = db.style
  local LW = LINE_WIDTH[st.width] or 2
  ReleaseAll()
  pointN = 0
  HideCrosshair()
  plot.hovered, plot.lastCursorX = nil, nil

  local hist = state.hist
  local s = ns.Analyze(hist, db.window, db.model)
  local today = s.today
  -- the visible range is the tail of the history: index it instead of copying entries
  local sIdx = 1
  if not s.windowFallback and db.window and db.window > 0 then
    sIdx = #hist + 1
    while sIdx > 1 and hist[sIdx - 1].day > today - db.window do sIdx = sIdx - 1 end
    if sIdx > #hist then sIdx = 1 end
  end
  local visible = chart.visible or {}
  chart.visible = visible
  for j = 1, #hist - sIdx + 1 do visible[j] = hist[sIdx + j - 1] end
  for j = #hist - sIdx + 2, #visible do visible[j] = nil end

  local winSum = 0
  for _, e in ipairs(visible) do winSum = winSum + e.low end
  local winAvg = winSum / #visible
  UpdateStats(s, ns.Insights(hist), winAvg)

  -- moving averages for the switched-on spans
  local maLines = chart.maLines or {}
  wipe(maLines)
  for _, span in ipairs(MA_SPANS) do
    if db.ma[span] then
      maLines[#maLines + 1] = span
      maLines[span] = ns.MovingAverage(hist, span) -- array aligned with the history
    end
  end
  chart.maLines = maLines

  -- X range
  local xMin = visible[1].day
  local lastData = visible[#visible].day
  local xMax = math.max(lastData, today)
  if s.model then xMax = math.max(xMax, s.forecastDay) end
  if xMax - xMin < 2 then xMin = xMax - 2 end

  -- Y range: data + averages, forecast band allowed to stretch it a little
  local dLo, dHi = math.huge, 0
  for j, e in ipairs(visible) do
    dLo, dHi = math.min(dLo, e.low), math.max(dHi, e.low)
    for _, m in ipairs(maLines) do
      local v = maLines[m][sIdx + j - 1]
      if v then dLo, dHi = math.min(dLo, v), math.max(dHi, v) end
    end
  end
  local buys = GetBuys(state.link)
  if buys then
    for i, b in ipairs(buys) do
      local d = BuyDay(b)
      if (i == #buys or (d >= xMin and d <= xMax)) and b.u >= dLo / 3 and b.u <= dHi * 3 then
        dLo, dHi = math.min(dLo, b.u), math.max(dHi, b.u)
      end
    end
  end
  local yLo, yHi = dLo, dHi
  if s.model then
    for d = lastData, s.forecastDay do
      local _, lo, hi = s.model.Predict(d)
      yLo, yHi = math.min(yLo, math.max(lo, dLo * 0.7)), math.max(yHi, math.min(hi, dHi * 1.35))
    end
  end
  local pad = (yHi - yLo) * 0.06
  if pad == 0 then pad = yHi * 0.05 + 1 end
  yLo, yHi = math.max(0, yLo - pad), yHi + pad
  local step = NiceStep(yHi - yLo, 4)
  yLo = math.max(0, math.floor(yLo / step) * step)
  yHi = math.ceil(yHi / step) * step
  if yHi <= yLo then yHi = yLo + step end

  -- supply strip: bars along the bottom; the price area sits above it
  local maxAvail = 0
  if st.supply then
    for _, e in ipairs(visible) do if e.available and e.available > maxAvail then maxAvail = e.available end end
  end
  local base = (maxAvail > 0) and (SUPPLY_H + 8) or 0

  local function X(day) return (day - xMin) / (xMax - xMin) * PLOT_W end
  local function Y(val)
    return math.max(base, math.min(PLOT_H, base + (val - yLo) / (yHi - yLo) * (PLOT_H - base)))
  end
  chart.X, chart.Y = X, Y

  -- grid + axes
  local gridA = (st.grid == "fine") and 0.10 or 0.06
  local gridC = { 1, 1, 1, gridA }
  local axisC = st.border and { 0.70, 0.71, 0.76, 0.85 } or COL.axis
  local v = yLo
  while v <= yHi + step * 0.01 do
    local y = Y(v)
    if st.grid ~= "none" and v > yLo then Line(0, y, PLOT_W, y, gridC, 1, -4) end
    if st.grid == "fine" and v + step / 2 < yHi then
      local ym = Y(v + step / 2)
      Line(0, ym, PLOT_W, ym, { 1, 1, 1, 0.035 }, 1, -5)
    end
    if st.ticks then Line(-4, y, 0, y, axisC, 1, -3) end
    if not (base > 0 and v <= yLo) then -- the strip's own labels sit at the very bottom
      Label(ns.MoneyShort(v), "RIGHT", "BOTTOMLEFT", st.ticks and -7 or -6, y)
    end
    v = v + step
  end
  Line(0, 0, PLOT_W, 0, axisC, 1, -3)
  if st.border then
    Line(0, 0, 0, PLOT_H, axisC, 1, -3)
    Line(PLOT_W, 0, PLOT_W, PLOT_H, axisC, 1, -3)
    Line(0, PLOT_H, PLOT_W, PLOT_H, axisC, 1, -3)
  end
  local dStep = DayStep(xMax - xMin)
  local firstTick = xMin + ((dStep - ((xMin - xMin % 1) % dStep)) % dStep)
  for d = firstTick, xMax, dStep do
    if st.grid == "fine" then Line(X(d), 0, X(d), PLOT_H, gridC, 1, -4) end
    if st.ticks then Line(X(d), 0, X(d), -4, axisC, 1, -3) end
    Label(ns.DayLabel(d), "TOP", "BOTTOMLEFT", X(d), -7)
  end

  -- supply strip (bucketed so long ranges stay at ~140 bars)
  if base > 0 then
    Line(0, base - 4, PLOT_W, base - 4, gridC, 1, -4)
    local n = #visible
    local bucket = math.max(1, math.ceil(n / 140))
    local dayW = PLOT_W / math.max(xMax - xMin, 1)
    local barW = math.max(1, math.min(6, dayW * bucket * 0.65))
    local sc = { COL.supply[1], COL.supply[2], COL.supply[3], COL.supply[4] }
    for i = 1, n, bucket do
      local sum, cnt, dsum = 0, 0, 0
      for j = i, math.min(n, i + bucket - 1) do
        local e = visible[j]
        if e.available then sum, cnt, dsum = sum + e.available, cnt + 1, dsum + e.day end
      end
      if cnt > 0 then
        local h = math.max(1, (sum / cnt) / maxAvail * SUPPLY_H)
        Rect(X(dsum / cnt) - barW / 2, 0, barW, h, sc, "BACKGROUND", 3)
      end
    end
    Label(maxAvail >= 10000 and string.format("%.0fk", maxAvail / 1000) or tostring(maxAvail),
      "RIGHT", "BOTTOMLEFT", st.ticks and -7 or -6, SUPPLY_H, 0.55, 0.57, 0.62)
    Label("listed", "RIGHT", "BOTTOMLEFT", st.ticks and -7 or -6, 6, 0.45, 0.47, 0.52)
  end

  -- weekly reset markers (the game's own reset time, so it's right for your region)
  chart.resetShown = false
  if st.reset and C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset then
    local ok, secs = pcall(C_DateAndTime.GetSecondsUntilWeeklyReset)
    if ok and type(secs) == "number" then
      local nextReset = time() + secs
      local rc = { 0.72, 0.62, 1.00, 0.28 }
      local labeled = false
      chart.resetShown = false
      for k = 0, 60 do
        local d = (nextReset - k * 604800 - ns.ScanDay0()) / ns.DAY
        if d < xMin then break end
        if d <= xMax then
          Line(X(d), base, X(d), PLOT_H, rc, 1, -2) -- one faint solid line instead of ~40 dashes
          chart.resetShown = true
          if not labeled then
            Label("reset", "TOPLEFT", "BOTTOMLEFT", X(d) + 3, PLOT_H - 16, rc[1], rc[2], rc[3])
            labeled = true
          end
        end
      end
    end
  end

  -- forecast zone
  if s.model then
    local zx = X(lastData)
    Rect(zx, 0, PLOT_W - zx, PLOT_H, COL.fcZone, "BACKGROUND", 0)
    Line(zx, 0, zx, PLOT_H, COL.grid, 1, -4)
    local topRight = st.legend == "right"
    Label("FORECAST", topRight and "BOTTOMLEFT" or "TOPLEFT", topRight and "BOTTOMLEFT" or "TOPLEFT", zx + 5, topRight and 5 or -5, COL.forecast[1] * 0.85, COL.forecast[2] * 0.85, COL.forecast[3] * 0.85)
  end

  -- range-average reference line
  local ay = Y(winAvg)
  Dashed(0, ay, X(lastData), ay, COL.avgLine, 1, -2, 8, 5)

  -- area under the price line
  if st.fill and #visible > 1 then
    local seg = 1
    local xStart, xEnd = math.floor(X(visible[1].day)), math.floor(X(visible[#visible].day))
    for px = xStart, xEnd - 1, 4 do
      local mid = px + 2
      while seg < #visible - 1 and X(visible[seg + 1].day) < mid do seg = seg + 1 end
      local a, b = visible[seg], visible[seg + 1]
      local x1, x2 = X(a.day), X(b.day)
      local t = math.max(0, math.min(1, (mid - x1) / math.max(x2 - x1, 0.001)))
      local top = Y(a.low + (b.low - a.low) * t)
      GradRect(px, base, math.min(4, xEnd - px), top - base, COL.area, 0.22)
    end
  end

  -- linear trend over the range
  if s.fit then
    local wFirst = visible[1].day
    Dashed(X(wFirst), Y(s.fit.Predict(wFirst)), X(lastData), Y(s.fit.Predict(lastData)), COL.trend, 1, 0, 6, 5)
  end

  -- forecast band (integer-aligned columns, interpolated between days) + median path
  if s.model then
    local los, his = {}, {}
    for d = lastData, s.forecastDay do
      local _, lo, hi = s.model.Predict(d)
      los[d], his[d] = lo, hi
    end
    local dayW = PLOT_W / (xMax - xMin)
    if st.band == "lines" then
      local bc = { COL.band[1], COL.band[2], COL.band[3], 0.85 }
      for d = lastData, s.forecastDay - 1 do
        Dashed(X(d), Y(los[d]), X(d + 1), Y(los[d + 1]), bc, 1, 1, 3, 2)
        Dashed(X(d), Y(his[d]), X(d + 1), Y(his[d + 1]), bc, 1, 1, 3, 2)
      end
    end
    for px = math.floor(X(lastData)), (st.band == "lines") and -1 or (math.floor(X(s.forecastDay)) - 1), 3 do
      local fd = xMin + (px + 1.5) / dayW
      local d0 = math.max(lastData, math.min(s.forecastDay - 1, math.floor(fd)))
      local t = math.max(0, math.min(1, fd - d0))
      local yl = Y(los[d0] + (los[d0 + 1] - los[d0]) * t)
      local yh = Y(his[d0] + (his[d0 + 1] - his[d0]) * t)
      Rect(px, yl, 3, yh - yl, COL.band, "BACKGROUND", 1)
    end
    local prevX, prevY
    for d = lastData, s.forecastDay do
      local m, lo, hi = s.model.Predict(d)
      local x, y = X(d), Y(m)
      if prevX then Dashed(prevX, prevY, x, y, COL.forecast, LW, 2, 5, 3) end
      if d > lastData then
        AddPoint(x, y, "forecast", nil, d, m, lo, hi)
      end
      prevX, prevY = x, y
    end
    Rect(prevX - 3, prevY - 3, 6, 6, COL.forecast, "OVERLAY", 2)
  end

  -- moving averages
  for _, span in ipairs(maLines) do
    local arr = maLines[span]
    local px, py
    for j, e in ipairs(visible) do
      local val = arr[sIdx + j - 1]
      if val then
        local x, y = X(e.day), Y(val)
        if px then Line(px, py, x, y, MA_COL[span], math.max(1, LW * 0.75), 1) end
        px, py = x, y
      end
    end
  end

  -- price line (markers only when points are at least 5 px apart, like a readable R plot)
  local showMarks = st.points ~= "none" and #visible > 0 and (PLOT_W / math.max(#visible, 1)) >= 5
  local px, py
  for j, e in ipairs(visible) do
    local x, y = X(e.day), Y(e.low)
    if px then Line(px, py, x, y, COL.price, LW, 4) end
    if showMarks then Mark(x, y, LW >= 3 and 7 or 6, COL.price, st.points) end
    AddPoint(x, y, "price", e, nil, nil, nil, nil, sIdx + j - 1)
    px, py = x, y
  end
  if #visible == 1 then Rect(px - 2, py - 2, 4, 4, COL.price, "OVERLAY", 2) end

  -- 7-days-ago marker
  if s.weekAgoDay and s.weekAgoDay >= xMin then
    local x, y = X(s.weekAgoDay), Y(s.weekAgo)
    if st.points ~= "none" then
      Mark(x, y, 12, COL.week, "ring", 2)
    else
      Rect(x - 4, y - 4, 8, 8, COL.week, "OVERLAY", 1)
      Rect(x - 2, y - 2, 4, 4, COL.plotBg, "OVERLAY", 2)
    end
    Label("7d ago", "BOTTOM", "BOTTOMLEFT", x, y + 8, COL.week[1], COL.week[2], COL.week[3])
  end

  -- your purchases: markers, plus a reference line at the last price you paid
  if buys then
    for _, b in ipairs(buys) do
      local d = BuyDay(b)
      if d >= xMin and d <= xMax then
        local x, y = X(d), Y(b.u)
        if st.points ~= "none" then
          Mark(x, y + 0.5, 13, COL.plotBg, "triangle", 3)
          Mark(x, y + 0.5, 10, COL.buy, "triangle", 4)
        else
          Rect(x - 5, y - 5, 10, 10, { 0.02, 0.02, 0.03, 0.9 }, "OVERLAY", 3)
          Rect(x - 4, y - 4, 8, 8, COL.buy, "OVERLAY", 4)
          Rect(x - 1.5, y - 1.5, 3, 3, { 0.02, 0.02, 0.03, 1 }, "OVERLAY", 5)
        end
        AddPoint(x, y, "buy", b, d, b.u)
      end
    end
    local last = buys[#buys]
    local ly = Y(last.u)
    Dashed(0, ly, PLOT_W, ly, COL.buyLine, 1, -1, 10, 5)
    local lastD = BuyDay(last)
    local text = "your buy " .. ns.MoneyTag(last.u) .. (lastD < xMin and ("  (" .. date("%b %d", last.t) .. ")") or "")
    Label(text, "BOTTOMLEFT", "BOTTOMLEFT", 4, math.min(ly + 2, PLOT_H - 12), COL.buy[1], COL.buy[2], COL.buy[3])
  end

  -- last price: marker, guide to the edge, value tag
  if st.points ~= "none" then
    Mark(px, py, 12, COL.price, "ring", 2)
  else
    Rect(px - 4, py - 4, 8, 8, COL.price, "OVERLAY", 1)
    Rect(px - 2, py - 2, 4, 4, COL.plotBg, "OVERLAY", 2)
  end
  if px < PLOT_W - 2 then
    Dashed(px + 5, py, PLOT_W, py, { COL.price[1], COL.price[2], COL.price[3], 0.30 }, 1, -1, 3, 4)
  end
  local liveP = LivePrice(ns.ItemIDFromLink(state.link or ""))
  if liveP then
    local lx, ly = X(today), Y(liveP)
    Dashed(px, py, lx, ly, COL.price, 1, 3, 2, 2)
    Mark(lx, ly, 13, COL.price, "ring", 3)
    Mark(lx, ly, 5, COL.price, "circle", 4)
    Label("live", "BOTTOM", "BOTTOMLEFT", lx, ly + 8, COL.price[1], COL.price[2], COL.price[3])
    AddPoint(lx, ly, "live", nil, today, liveP)
    py = ly
  end
  Tag(ns.MoneyTag(liveP or s.current), "LEFT", PLOT_W + 2, py, COL.price)
  -- range-average tag on the same axis, nudged clear of the price tag
  local tagY = ay
  if math.abs(tagY - py) < 16 then tagY = (ay >= py) and py + 16 or py - 16 end
  tagY = math.max(7, math.min(PLOT_H - 7, tagY))
  Tag("avg " .. ns.MoneyTag(winAvg), "LEFT", PLOT_W + 2, tagY, { 0.80, 0.82, 0.88, 1 })

  -- model note / axis titles / caption
  chart.modelName = s.model and s.model.name
  if st.titles then
    chart.noteFS:SetText("")
    local yt = Label("Lowest buyout (gold)", "CENTER", "BOTTOMLEFT", -54, PLOT_H / 2, 0.80, 0.82, 0.88)
    local rotated = yt.SetRotation and pcall(yt.SetRotation, yt, math.pi / 2)
    if rotated then yt.rotated = true else yt:Hide() end
    Label("Date", "TOP", "BOTTOMLEFT", PLOT_W / 2, -21, 0.80, 0.82, 0.88)
    local parts = { "n = " .. #visible .. " days" }
    if not rotated then parts[#parts + 1] = "y: lowest buyout (gold)" end
    if s.model then
      parts[#parts + 1] = (s.model.kind == "arima" and s.model.name or "linear trend on log price")
      parts[#parts + 1] = (st.band == "lines" and "dotted" or "shaded") .. " band = 95% prediction interval"
    end
    if chart.modelNote then parts[#parts + 1] = "* " .. chart.modelNote end
    Label(table.concat(parts, "  \194\183  "), "TOPLEFT", "BOTTOMLEFT", -50, -36, 0.55, 0.57, 0.62)
  else
    chart.noteFS:SetText(chart.modelNote and ("|cffff9933*|r " .. chart.modelNote) or "")
  end

  if st.legend ~= "off" then
    local entries = { { "Lowest buyout", "line", COL.price, st.points ~= "none" and st.points } }
    for _, span in ipairs(maLines) do entries[#entries + 1] = { span .. "-day average", "line", MA_COL[span] } end
    if s.fit then entries[#entries + 1] = { "Trend (log-linear)", "dash", COL.trend } end
    if s.model then
      entries[#entries + 1] = { "Forecast (" .. s.model.short .. ")", "dash", COL.forecast }
      entries[#entries + 1] = { "95% prediction interval", st.band == "lines" and "dash" or "box",
        st.band == "lines" and { COL.band[1], COL.band[2], COL.band[3], 0.85 } or COL.band }
    end
    if buys then entries[#entries + 1] = { "Your purchases", "buy", COL.buy } end
    if base > 0 then entries[#entries + 1] = { "Quantity listed", "box", COL.supply } end
    if chart.resetShown then entries[#entries + 1] = { "Weekly reset", "dash", { 0.72, 0.62, 1.00, 0.8 } } end
    local rowH, labels, wMax = 12, {}, 0
    for i, e in ipairs(entries) do
      local fs = Label(e[1], "LEFT", "BOTTOMLEFT", 0, 0, 0.85, 0.86, 0.90)
      labels[i] = fs
      wMax = math.max(wMax, fs:GetStringWidth() or 60)
    end
    local w, h = wMax + 34, #entries * rowH + 8
    local x0 = (st.legend == "right") and (PLOT_W - w - 5) or 5
    local top = PLOT_H - 5
    Rect(x0, top - h, w, h, { COL.plotBg[1], COL.plotBg[2], COL.plotBg[3], 0.92 }, "OVERLAY", 5)
    local edge = { 1, 1, 1, 0.18 }
    Rect(x0, top - 1, w, 1, edge, "OVERLAY", 6); Rect(x0, top - h, w, 1, edge, "OVERLAY", 6)
    Rect(x0, top - h, 1, h, edge, "OVERLAY", 6); Rect(x0 + w - 1, top - h, 1, h, edge, "OVERLAY", 6)
    for i, e in ipairs(entries) do
      local cy = top - 4 - (i - 0.5) * rowH
      local sx = x0 + 6
      if e[2] == "line" then
        Line(sx, cy, sx + 18, cy, e[3], math.max(1, LW * 0.85), 6, "OVERLAY")
        if e[4] then Mark(sx + 9, cy, 6, e[3], e[4], 7) end
      elseif e[2] == "dash" then
        Line(sx, cy, sx + 7, cy, e[3], 1.5, 6, "OVERLAY")
        Line(sx + 11, cy, sx + 18, cy, e[3], 1.5, 6, "OVERLAY")
      elseif e[2] == "box" then
        Rect(sx, cy - 4, 18, 8, { e[3][1], e[3][2], e[3][3], 0.45 }, "OVERLAY", 6)
      else
        if st.points ~= "none" then Mark(sx + 9, cy, 9, e[3], "triangle", 7)
        else Rect(sx + 5, cy - 4, 8, 8, e[3], "OVERLAY", 6) end
      end
      labels[i]:ClearAllPoints()
      labels[i]:SetPoint("LEFT", plot, "BOTTOMLEFT", sx + 24, cy)
    end
  end
end

local function OnPlotUpdate(self)
  if pointN == 0 then return end
  local rawX = GetCursorPosition()
  if rawX == self.lastCursorX then return end
  self.lastCursorX = rawX
  local cx = rawX / self:GetEffectiveScale() - (self:GetLeft() or 0)
  local best, bestD
  for i = 1, pointN do
    local p = points[i]
    local d = math.abs(p.x - cx)
    if p.kind == "buy" then d = d - 4 end -- purchase markers win ties with the price point under them
    if not bestD or d < bestD then best, bestD = p, d end
  end
  if not best or best == self.hovered then return end
  self.hovered = best

  local c = ((best.kind == "price" or best.kind == "live") and COL.price) or (best.kind == "buy" and COL.buy) or COL.forecast
  chart.vLine:ClearAllPoints(); chart.vLine:SetPoint("BOTTOM", self, "BOTTOMLEFT", best.x, 0); chart.vLine:Show()
  chart.hLine:ClearAllPoints(); chart.hLine:SetPoint("LEFT", self, "BOTTOMLEFT", 0, best.y); chart.hLine:Show()
  chart.dotRing:ClearAllPoints(); chart.dotRing:SetPoint("CENTER", self, "BOTTOMLEFT", best.x, best.y)
  chart.dotRing:SetColorTexture(c[1], c[2], c[3], 1); chart.dotRing:Show()
  chart.dot:ClearAllPoints(); chart.dot:SetPoint("CENTER", self, "BOTTOMLEFT", best.x, best.y); chart.dot:Show()

  local value = best.kind == "price" and best.entry.low or best.mid
  local day = best.kind == "price" and best.entry.day or math.floor(best.day)
  chart.yTag.text:SetText(ns.MoneyTag(value))
  chart.yTag:SetWidth(chart.yTag.text:GetStringWidth() + 10)
  chart.yTag:ClearAllPoints(); chart.yTag:SetPoint("RIGHT", self, "BOTTOMLEFT", -2, best.y); chart.yTag:Show()
  chart.xTag.text:SetText(ns.DayLabel(day, "%a %b %d"))
  chart.xTag:SetWidth(chart.xTag.text:GetStringWidth() + 10)
  chart.xTag:ClearAllPoints(); chart.xTag:SetPoint("TOP", self, "BOTTOMLEFT", best.x, -2); chart.xTag:Show()

  GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT", 16, 0)
  if best.kind == "price" then
    local e = best.entry
    GameTooltip:AddLine(ns.DayLabel(e.day, "%A, %b %d %Y"), 1, 1, 1)
    GameTooltip:AddDoubleLine("Lowest buyout", ns.Money(e.low), 1, 0.8, 0.2)
    if e.high and e.high ~= e.low then GameTooltip:AddDoubleLine("Highest seen", ns.Money(e.high), 0.7, 0.7, 0.7) end
    if e.available then GameTooltip:AddDoubleLine("Listed", tostring(e.available), 0.7, 0.7, 0.7, 1, 1, 1) end
    for _, span in ipairs(chart.maLines or {}) do
      local v = best.idx and chart.maLines[span][best.idx]
      if v then
        local mc = MA_COL[span]
        GameTooltip:AddDoubleLine(span .. "-day avg", ns.Money(v), mc[1], mc[2], mc[3])
      end
    end
  elseif best.kind == "live" then
    GameTooltip:AddLine("Live auction house price", COL.price[1], COL.price[2], COL.price[3])
    local _, age, e = LivePrice(ns.ItemIDFromLink(state.link or ""))
    if e and e.q and e.q > 1 then
      GameTooltip:AddDoubleLine("Cheapest per item", ns.Money(best.mid) .. " each", 0.8, 0.8, 0.8)
      GameTooltip:AddDoubleLine("  from a stack of " .. e.q, ns.Money(best.mid * e.q), 0.6, 0.6, 0.6, 0.8, 0.8, 0.8)
    else
      GameTooltip:AddDoubleLine("Lowest listing", ns.Money(best.mid), 0.8, 0.8, 0.8)
    end
    if e and e.low then
      GameTooltip:AddDoubleLine("Cheapest auction", ns.Money(e.low) .. (e.lowQ and e.lowQ > 1 and (" for " .. e.lowQ) or ""), 0.8, 0.8, 0.8)
    end
    GameTooltip:AddLine("From the search results you viewed " .. AgeText(age or 0) .. ".", 0.6, 0.6, 0.6, true)
    GameTooltip:AddLine("Auctionator's scan history keeps the lowest price per day.", 0.5, 0.5, 0.5, true)
  elseif best.kind == "buy" then
    local b = best.entry
    GameTooltip:AddLine("You bought", COL.buy[1], COL.buy[2], COL.buy[3])
    GameTooltip:AddDoubleLine(date("%A, %b %d %Y", b.t), date("%H:%M", b.t), 1, 1, 1, 0.7, 0.7, 0.7)
    GameTooltip:AddDoubleLine("Price each", ns.Money(b.u), 0.8, 0.8, 0.8)
    if b.q and b.q > 1 then
      GameTooltip:AddDoubleLine("Quantity", tostring(b.q), 0.8, 0.8, 0.8, 1, 1, 1)
      GameTooltip:AddDoubleLine("Total paid", ns.Money(b.u * b.q), 0.8, 0.8, 0.8)
    end
    local hist = state.hist
    if hist and #hist > 0 then
      GameTooltip:AddDoubleLine("Latest price vs this buy", ns.Pct((hist[#hist].low - b.u) / b.u), 0.8, 0.8, 0.8)
    end
    if b.c then GameTooltip:AddLine("Character: " .. b.c, 0.5, 0.5, 0.5) end
  else
    GameTooltip:AddLine("Forecast  " .. ns.DayLabel(best.day, "%A, %b %d"), 0.35, 0.9, 0.55)
    GameTooltip:AddDoubleLine("Expected", ns.Money(best.mid), 0.8, 0.8, 0.8)
    GameTooltip:AddDoubleLine("95% range", ns.Money(best.lo) .. " - " .. ns.Money(best.hi), 0.8, 0.8, 0.8)
    GameTooltip:AddLine(chart.modelName or "", 0.5, 0.5, 0.5)
  end
  GameTooltip:Show()
end

local function MakeTag(parent)
  local t = CreateFrame("Frame", nil, parent)
  t:SetSize(40, 15)
  t:SetFrameLevel(parent:GetFrameLevel() + 5)
  local bg = t:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.85, 0.86, 0.9, 0.95)
  t.text = t:CreateFontString(nil, "OVERLAY", FONT_SMALL)
  t.text:SetPoint("CENTER")
  t.text:SetTextColor(0.05, 0.05, 0.07)
  t:Hide()
  return t
end

local RedrawChartSafe
local function BuildChartPage(page)
  -- plot with a subtle border
  local border = page:CreateTexture(nil, "BACKGROUND", nil, -7)
  chart.border = border
  border:SetColorTexture(unpack(COL.border))
  border:SetPoint("TOPLEFT", page, "TOPLEFT", PLOT_X - 1, PLOT_TOP + 1)
  border:SetSize(PLOT_W + 2, PLOT_H + 2)

  plot = CreateFrame("Frame", nil, page)
  plot:SetSize(PLOT_W, PLOT_H)
  plot:SetPoint("TOPLEFT", page, "TOPLEFT", PLOT_X, PLOT_TOP)
  local bg = plot:CreateTexture(nil, "BACKGROUND", nil, -8)
  chart.bg = bg
  bg:SetAllPoints()
  bg:SetColorTexture(unpack(COL.plotBg))
  plot:EnableMouse(true)
  -- the hover handler only runs while the mouse is over the chart
  plot:SetScript("OnEnter", function(self)
    self.lastCursorX = nil
    self:SetScript("OnUpdate", OnPlotUpdate)
  end)
  plot:SetScript("OnLeave", function(self)
    self:SetScript("OnUpdate", nil)
    self.hovered = nil; HideCrosshair(); GameTooltip:Hide()
  end)

  -- crosshair parts
  chart.vLine = plot:CreateTexture(nil, "OVERLAY", nil, 5)
  chart.vLine:SetColorTexture(unpack(COL.cross)); chart.vLine:SetSize(1, PLOT_H)
  chart.hLine = plot:CreateTexture(nil, "OVERLAY", nil, 5)
  chart.hLine:SetColorTexture(unpack(COL.cross)); chart.hLine:SetSize(PLOT_W, 1)
  chart.dotRing = plot:CreateTexture(nil, "OVERLAY", nil, 6); chart.dotRing:SetSize(9, 9)
  chart.dot = plot:CreateTexture(nil, "OVERLAY", nil, 7); chart.dot:SetSize(5, 5)
  chart.dot:SetColorTexture(unpack(COL.plotBg))
  chart.yTag, chart.xTag = MakeTag(plot), MakeTag(plot)

  chart.noteFS = page:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  chart.noteFS:SetPoint("TOPLEFT", plot, "BOTTOMLEFT", 0, -24)

  -- stats column: a "Select stats" button, then only the stats you've chosen, packed together
  statRows, statLabels = {}, {}
  chart.statsPage = page
  for _, def in ipairs(STAT_DEFS) do
    local lbl = page:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lbl:SetText(def[2])
    local val = page:CreateFontString(nil, "OVERLAY", FONT_SMALL)
    val:SetJustifyH("RIGHT")
    statLabels[def[1]], statRows[def[1]] = lbl, val
  end
  -- hovering the signal explains it: level plus the 14- and 7-day direction behind it
  local sigHover = CreateFrame("Frame", nil, page)
  sigHover:SetPoint("TOPLEFT", statLabels.signal, "TOPLEFT", -2, 2)
  sigHover:SetPoint("BOTTOMRIGHT", statRows.signal, "BOTTOMRIGHT", 2, -2)
  sigHover:EnableMouse(true)
  sigHover:SetScript("OnEnter", function(self)
    if not statRows.signal:IsShown() then return end
    local ins = state.hist and #state.hist > 0 and ns.Insights(state.hist)
    if not ins then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("Signal", 1, 1, 1)
    GameTooltip:AddLine("Price level: vs the 30-day average and its rank among all recorded days. " ..
      "Direction: a straight line through the daily lows of the last 14 and 7 days.", 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine(" ")
    local function TrendLine(label, t)
      if not t then
        GameTooltip:AddDoubleLine(label, "|cff808080not enough scans|r", 0.8, 0.8, 0.8)
        return
      end
      local tag = ns.Falling(t) and " |cffff6050falling|r" or
        ((t.chg >= ns.TREND_MOVE and t.r2 >= ns.TREND_FIT) and " |cff40ff40rising|r" or
        (t.r2 < ns.TREND_FIT and " |cff808080no clear line|r" or ""))
      GameTooltip:AddDoubleLine(label, string.format("%+.0f%%%s", t.chg * 100, tag), 0.8, 0.8, 0.8, 1, 1, 1)
    end
    TrendLine("14-day trend", ins.t14)
    TrendLine("7-day trend", ins.t7)
    GameTooltip:AddLine(string.format("Falling or rising means %d%%+ over 14 days on a reasonably steady line.",
      ns.TREND_MOVE * 100), 0.5, 0.5, 0.5, true)
    GameTooltip:Show()
  end)
  sigHover:SetScript("OnLeave", function() GameTooltip:Hide() end)

  local selectBtn = FlatButton(page, "Select stats", 84)
  selectBtn:SetPoint("TOPLEFT", page, "TOPLEFT", SIDE_X, PLOT_TOP + 2)
  selectBtn.tip = { "Select stats", "Choose which numbers appear in this column." }
  selectBtn:SetScript("OnClick", function() ToggleStatPicker() end)
  LayoutStats()

  -- toolbar: range | moving averages | forecast model
  local bar = CreateFrame("Frame", nil, page)
  bar:SetSize(PLOT_W + 60, 18)
  bar:SetPoint("BOTTOMLEFT", plot, "TOPLEFT", -50, 8)

  local function Caption(text, anchor, x)
    local fs = bar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    fs:SetPoint("LEFT", anchor, anchor == bar and "LEFT" or "RIGHT", x, 0)
    fs:SetText(text)
    return fs
  end

  page.rangeButtons, page.maButtons, page.modelButtons = {}, {}, {}
  local function RefreshToolbar()
    for _, b in ipairs(page.rangeButtons) do b:SetActive(b.days == db.window) end
    for _, b in ipairs(page.maButtons) do b:SetActive(db.ma[b.span] and true or false) end
    for _, b in ipairs(page.modelButtons) do b:SetActive(b.model == db.model) end
  end

  local prev = Caption("RANGE", bar, 0)
  for _, r in ipairs({ 7, 14, 30, 90, 0 }) do
    local b = FlatButton(bar, RangeName(r), 30)
    b:SetPoint("LEFT", prev, "RIGHT", prev == bar and 0 or (#page.rangeButtons == 0 and 6 or 2), 0)
    b.days = r
    b:SetScript("OnClick", function() db.window = r; RefreshToolbar(); RedrawChartSafe() end)
    page.rangeButtons[#page.rangeButtons + 1] = b
    prev = b
  end

  prev = Caption("AVG", prev, 12)
  for i, span in ipairs(MA_SPANS) do
    local b = FlatButton(bar, tostring(span), 34, MA_COL[span])
    b:SetPoint("LEFT", prev, "RIGHT", i == 1 and 6 or 2, 0)
    b.span = span
    b.tip = { span .. "-day moving average", "Average lowest buyout over the " .. span .. " days up to each point." }
    b:SetScript("OnClick", function() db.ma[span] = not db.ma[span]; RefreshToolbar(); RedrawChartSafe() end)
    page.maButtons[i] = b
    prev = b
  end

  prev = Caption("FORECAST", prev, 12)
  local models = {
    { "linear", "Linear", "Straight-line trend on log price over the selected range. Simple and stable." },
    { "arima", "ARIMA", "Auto-selected ARIMA(p,d,q) on log price. Picks up momentum and mean-reversion; " ..
      "needs 14+ days of data. Model is chosen by AICc, with a KPSS test for differencing." },
  }
  for i, m in ipairs(models) do
    local b = FlatButton(bar, m[2], 46)
    b:SetPoint("LEFT", prev, "RIGHT", i == 1 and 6 or 2, 0)
    b.model = m[1]
    b.tip = { m[2] .. " forecast", m[3] }
    b:SetScript("OnClick", function() db.model = m[1]; RefreshToolbar(); RedrawChartSafe() end)
    page.modelButtons[i] = b
    prev = b
  end
  RefreshToolbar()
  chart.refreshToolbar = RefreshToolbar
end

function RedrawChartSafe()
  local ok, err = pcall(RedrawChart)
  if not ok then Report(err) end
end

---------------------------------------------------------------------------
-- Tab 4: profit tracker (purchases, sales, AH cut, deposits)
---------------------------------------------------------------------------
local TRACK_ROWS = 8
local trackerUI
local trackerCache = {}

local function SignedMoney(c)
  if not c then return "|cff808080-|r" end
  if c < -0.5 then return "|cffff5050-|r" .. ns.Money(-c) end
  return ns.Money(c)
end

local function ProfitMoney(c)
  if c > 0.5 then return "|cff40ff40+|r" .. ns.Money(c) end
  if c < -0.5 then return "|cffff5050-" .. "|r" .. ns.Money(-c) end
  return ns.Money(0)
end

local function ItemLabel(id)
  if id == 0 then return "|cff999999Unknown item|r", nil end
  local name, link = GetItemInfo(id)
  return link or name or Ledger().names[id] or ("item:" .. id), link or ("item:" .. id)
end

-- charFilter: nil = everyone, 0 = rows recorded before characters were tracked, n = that character
local function RowMatches(row, list, charFilter)
  if charFilter == nil then return true end
  local c = row[CHAR_COL[list]]
  if charFilter == 0 then return c == nil end
  return c == charFilter
end

local function Aggregate(periodDays)
  local charFilter = db.trackerChar
  local key = ns.ledgerVersion .. ":" .. periodDays .. ":" .. tostring(charFilter) .. ":" .. math.floor(time() / 3600)
  if trackerCache.key == key then return trackerCache.res end
  local L = Ledger()
  local since = (periodDays > 0) and (time() - periodDays * 86400) or nil
  local items = {}
  local function I(id)
    local it = items[id]
    if not it then
      it = { id = id, spent = 0, qb = 0, gross = 0, cut = 0, refund = 0, qs = 0, depPaid = 0 }
      items[id] = it
    end
    return it
  end
  for _, r in ipairs(L.buys) do
    if (not since or r[1] >= since) and RowMatches(r, "buys", charFilter) then
      local it = I(r[2]); it.qb, it.spent = it.qb + r[3], it.spent + r[4]
    end
  end
  for _, r in ipairs(L.sales) do
    if (not since or r[1] >= since) and RowMatches(r, "sales", charFilter) then
      local it = I(r[2])
      it.qs, it.gross, it.cut, it.refund = it.qs + r[3], it.gross + r[4], it.cut + r[5], it.refund + r[6]
    end
  end
  for _, r in ipairs(L.posts) do
    if (not since or r[1] >= since) and RowMatches(r, "posts", charFilter) then
      local it = I(r[2]); it.depPaid = it.depPaid + r[4]
    end
  end
  if not since and charFilter == nil then -- folded history isn't split by character
    for id, a in pairs(L.archive) do
      local it = I(id)
      for k, v in pairs(a) do it[k] = (it[k] or 0) + v end
    end
  end
  local tot = { spent = 0, qb = 0, gross = 0, cut = 0, refund = 0, qs = 0, depPaid = 0 }
  local list = {}
  for _, it in pairs(items) do
    it.net = it.gross - it.cut
    it.depCost = it.depPaid - it.refund
    it.profit = it.net - it.spent - it.depCost
    for k in pairs(tot) do tot[k] = tot[k] + it[k] end
    list[#list + 1] = it
  end
  table.sort(list, function(a, b)
    if math.abs(a.profit) ~= math.abs(b.profit) then return math.abs(a.profit) > math.abs(b.profit) end
    return a.id < b.id
  end)
  tot.net = tot.gross - tot.cut
  tot.depCost = tot.depPaid - tot.refund
  tot.profit = tot.net - tot.spent - tot.depCost
  -- daily cash flow -> cumulative profit (archived history, if any, is the starting point)
  local flow, firstDay = {}, nil
  local function F(t, v)
    local d = math.floor(t / 86400)
    flow[d] = (flow[d] or 0) + v
    if not firstDay or d < firstDay then firstDay = d end
  end
  for _, r in ipairs(L.buys) do
    if (not since or r[1] >= since) and RowMatches(r, "buys", charFilter) then F(r[1], -r[4]) end
  end
  for _, r in ipairs(L.sales) do
    if (not since or r[1] >= since) and RowMatches(r, "sales", charFilter) then F(r[1], r[4] - r[5] + r[6]) end
  end
  for _, r in ipairs(L.posts) do
    if (not since or r[1] >= since) and RowMatches(r, "posts", charFilter) then F(r[1], -r[4]) end
  end
  local start = 0
  if not since and charFilter == nil then
    for _, a in pairs(L.archive) do
      start = start + (a.gross or 0) - (a.cut or 0) + (a.refund or 0) - (a.spent or 0) - (a.depPaid or 0)
    end
  end
  local series
  if firstDay then
    local today = math.floor(time() / 86400)
    if since then firstDay = math.min(firstDay, math.floor(since / 86400)) end
    series = { first = firstDay, start = start }
    local run = start
    for d = firstDay, today do
      run = run + (flow[d] or 0)
      series[#series + 1] = run
    end
  end
  trackerCache.key, trackerCache.res = key, { items = items, list = list, tot = tot, series = series }
  return trackerCache.res
end

local SUMMARY_DEFS = {
  { "spent", "Spent on purchases" }, { "gross", "Sales (gross)" }, { "cut", "AH cut" },
  { "depPaid", "Deposits paid" }, { "refund", "Deposits refunded" }, { "depCost", "Lost deposits" },
  { "profit", "Profit" }, { "units", "Units bought / sold" },
}
local ITEM_DEFS = {
  { "bought", "Bought" }, { "sold", "Sold (after AH cut)" }, { "margin", "Margin per unit" },
  { "price", "Current price" }, { "held", "Units on hand (est.)" }, { "value", "Value at current price" },
  { "profit", "Profit so far" }, { "ifSold", "If you sold the rest now" },
}

local RedrawTracker

local function TrackerTable(parent, top, cols, rowsN)
  local x0 = 22
  local x = x0
  for _, c in ipairs(cols) do
    local h = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    h:SetPoint("TOPLEFT", parent, "TOPLEFT", x, top)
    h:SetWidth(c[2]); h:SetJustifyH(c[3]); h:SetText(c[1])
    x = x + c[2]
  end
  local total = x - x0
  local rule = parent:CreateTexture(nil, "ARTWORK")
  rule:SetColorTexture(1, 0.82, 0, 0.35)
  rule:SetSize(total, 1)
  rule:SetPoint("TOPLEFT", parent, "TOPLEFT", x0, top - 14)
  local rows = {}
  for r = 1, rowsN do
    local y = top - 18 - (r - 1) * 17
    local row = CreateFrame("Button", nil, parent)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", x0 - 4, y + 2)
    row:SetSize(total + 8, 17)
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.08)
    if r % 2 == 0 then
      local stripe = row:CreateTexture(nil, "BACKGROUND")
      stripe:SetAllPoints()
      stripe:SetColorTexture(1, 1, 1, 0.035)
    end
    row.cells = {}
    local cx = 4
    for ci, c in ipairs(cols) do
      local fs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      fs:SetPoint("LEFT", row, "LEFT", cx, 0)
      fs:SetWidth(c[2] - (ci == 1 and 6 or 0)); fs:SetJustifyH(c[3])
      if fs.SetWordWrap then fs:SetWordWrap(false) end
      row.cells[ci] = fs
      cx = cx + c[2]
    end
    rows[r] = row
  end
  local footer = parent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  footer:SetPoint("TOPLEFT", parent, "TOPLEFT", x0, top - 18 - rowsN * 17 - 2)
  footer:SetWidth(total)
  footer:SetJustifyH("LEFT")
  return rows, footer, total
end

local function Panel(parent, defs, x, title, valueX)
  local rows = {}
  local head = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  head:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -94)
  head:SetText(title)
  for i, d in ipairs(defs) do
    local y = -114 - (i - 1) * 16 - ((d[1] == "profit") and 6 or 0)
    local lbl = parent:CreateFontString(nil, "OVERLAY", d[1] == "profit" and "GameFontNormal" or "GameFontNormalSmall")
    lbl:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    lbl:SetText(d[2])
    local val = parent:CreateFontString(nil, "OVERLAY", d[1] == "profit" and "GameFontHighlight" or "GameFontHighlightSmall")
    val:SetPoint("TOPRIGHT", parent, "TOPLEFT", valueX, y)
    val:SetJustifyH("RIGHT")
    rows[d[1]] = val
    if d[1] == "profit" then
      local rule = parent:CreateTexture(nil, "ARTWORK")
      rule:SetColorTexture(1, 0.82, 0, 0.35)
      rule:SetSize(valueX - x, 1)
      rule:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y + 4)
    end
  end
  return rows, head
end

local function OpenTrackerItem(link)
  db.trackerView = "item"
  state.tradeOffset = 0
  if link and link ~= state.link then SetItem(link) end
  RedrawTracker()
end

-- small cumulative-profit chart (own little pool of lines/labels)
local CUM_W, CUM_H = 330, 120
local function BuildCumChart(parent)
  local c = CreateFrame("Frame", nil, parent)
  c:SetSize(CUM_W, CUM_H)
  c:SetPoint("TOPLEFT", parent, "TOPLEFT", 396, -112)
  local bg = c:CreateTexture(nil, "BACKGROUND", nil, -8)
  bg:SetAllPoints()
  bg:SetColorTexture(0.035, 0.035, 0.045, 0.85)
  local head = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  head:SetPoint("BOTTOMLEFT", c, "TOPLEFT", 0, 4)
  head:SetText("Cumulative profit")
  c.lines, c.used, c.labels = {}, 0, {}
  for i = 1, 4 do
    local fs = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetTextColor(0.62, 0.64, 0.70)
    c.labels[i] = fs
  end
  c.zero = c:CreateTexture(nil, "ARTWORK")
  c.zero:SetColorTexture(1, 1, 1, 0.25)
  c.zero:SetSize(CUM_W, 1)
  c.endDot = c:CreateTexture(nil, "OVERLAY")
  c.endDot:SetSize(5, 5)
  c.empty = c:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  c.empty:SetPoint("CENTER")
  c.empty:SetText("No trades in this period")
  c:EnableMouse(true)
  c:SetScript("OnEnter", function(self)
    if not self.series then return end
    local sr = self.series
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Cumulative profit", 1, 1, 1)
    GameTooltip:AddDoubleLine("Start (" .. date("%b %d", sr.first * 86400 + 43200) .. ")", ProfitMoney(sr[1]), 0.8, 0.8, 0.8)
    GameTooltip:AddDoubleLine("Now", ProfitMoney(sr[#sr]), 0.8, 0.8, 0.8)
    local lo, hi = math.huge, -math.huge
    for _, v in ipairs(sr) do lo, hi = math.min(lo, v), math.max(hi, v) end
    GameTooltip:AddDoubleLine("Lowest / highest", ProfitMoney(lo) .. " / " .. ProfitMoney(hi), 0.8, 0.8, 0.8)
    GameTooltip:AddLine("Cash flow: sales after AH cut and refunds, minus purchases and deposits.", 0.5, 0.5, 0.5, true)
    GameTooltip:Show()
  end)
  c:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return c
end

local function DrawCumChart(c, series)
  for i = 1, c.used do c.lines[i]:Hide() end
  c.used = 0
  c.series = series
  local has = series and #series > 0
  c.empty:SetShown(not has)
  c.zero:SetShown(has); c.endDot:SetShown(has)
  for _, fs in ipairs(c.labels) do fs:SetShown(has) end
  if not has then return end
  local n = #series
  local lo, hi = 0, 0
  for i = 1, n do lo, hi = math.min(lo, series[i]), math.max(hi, series[i]) end
  if hi - lo < 1 then hi = lo + 10000 end
  local pad = (hi - lo) * 0.08
  lo, hi = lo - pad, hi + pad
  local function X(i) return (n == 1) and CUM_W / 2 or (i - 1) / (n - 1) * (CUM_W - 2) + 1 end
  local function Y(v) return (v - lo) / (hi - lo) * CUM_H end
  -- step through the series; long periods are thinned to ~1 point per 2 px
  local step = math.max(1, math.floor(n / (CUM_W / 2)))
  local final = series[n]
  local col = final >= 0 and { 0.30, 0.90, 0.45 } or { 1.00, 0.40, 0.35 }
  local px, py
  local i = 1
  while true do
    local x, y = X(i), Y(series[i])
    if px then
      c.used = c.used + 1
      local l = c.lines[c.used]
      if not l then l = c:CreateLine(nil, "ARTWORK"); c.lines[c.used] = l end
      l:SetColorTexture(col[1], col[2], col[3], 1)
      l:SetThickness(1.75)
      l:SetStartPoint("BOTTOMLEFT", c, px, py)
      l:SetEndPoint("BOTTOMLEFT", c, x, y)
      l:Show()
    end
    px, py = x, y
    if i == n then break end
    i = math.min(n, i + step)
  end
  c.zero:ClearAllPoints()
  c.zero:SetPoint("LEFT", c, "BOTTOMLEFT", 0, Y(0))
  c.endDot:SetColorTexture(col[1], col[2], col[3], 1)
  c.endDot:ClearAllPoints()
  c.endDot:SetPoint("CENTER", c, "BOTTOMLEFT", px, py)
  local L = c.labels
  L[1]:ClearAllPoints(); L[1]:SetPoint("RIGHT", c, "TOPLEFT", -4, -6); L[1]:SetText(ns.MoneyShort(math.max(hi - pad, 0)))
  L[2]:ClearAllPoints(); L[2]:SetPoint("RIGHT", c, "BOTTOMLEFT", -4, 6)
  L[2]:SetText(lo + pad < 0 and ("-" .. ns.MoneyShort(-(lo + pad))) or "0")
  L[3]:ClearAllPoints(); L[3]:SetPoint("TOPLEFT", c, "BOTTOMLEFT", 0, -3); L[3]:SetText(date("%b %d", series.first * 86400 + 43200))
  L[4]:ClearAllPoints(); L[4]:SetPoint("TOPRIGHT", c, "BOTTOMRIGHT", 0, -3); L[4]:SetText("today")
end

local function BuildTrackerPage(page)
  trackerUI = { periodButtons = {}, viewButtons = {} }
  local bar = CreateFrame("Frame", nil, page)
  bar:SetSize(700, 18)
  bar:SetPoint("TOPLEFT", page, "TOPLEFT", 18, -68)
  local function Caption(text, anchor, x)
    local fs = bar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    fs:SetPoint("LEFT", anchor, anchor == bar and "LEFT" or "RIGHT", x, 0)
    fs:SetText(text)
    return fs
  end
  local prev = Caption("VIEW", bar, 0)
  for i, v in ipairs({ { "overview", "Overview", 70 }, { "item", "This item", 70 } }) do
    local b = FlatButton(bar, v[2], v[3])
    b:SetPoint("LEFT", prev, "RIGHT", i == 1 and 6 or 2, 0)
    b.view = v[1]
    b:SetScript("OnClick", function() db.trackerView = v[1]; RedrawTracker() end)
    trackerUI.viewButtons[i] = b
    prev = b
  end
  prev = Caption("PERIOD", prev, 14)
  for i, d in ipairs({ 7, 30, 90, 0 }) do
    local b = FlatButton(bar, d == 0 and "All" or (d .. "D"), 34)
    b:SetPoint("LEFT", prev, "RIGHT", i == 1 and 6 or 2, 0)
    b.days = d
    b:SetScript("OnClick", function()
      db.trackerPeriod = d; state.trackerOffset, state.tradeOffset = 0, 0; RedrawTracker()
    end)
    trackerUI.periodButtons[i] = b
    prev = b
  end
  prev = Caption("CHARACTER", prev, 14)
  local charBtn = FlatButton(bar, "All characters", 120)
  charBtn:SetPoint("LEFT", prev, "RIGHT", 6, 0)
  trackerUI.charBtn = charBtn
  local charPop
  charBtn:SetScript("OnClick", function()
    if charPop and charPop:IsShown() then charPop:Hide(); return end
    charPop = charPop or CreateFrame("Frame", nil, page)
    charPop:SetFrameStrata("DIALOG")
    charPop:EnableMouse(true)
    charPop:ClearAllPoints()
    charPop:SetPoint("TOPLEFT", charBtn, "BOTTOMLEFT", 0, -2)
    if not charPop.bg then
      charPop.bg = charPop:CreateTexture(nil, "BACKGROUND")
      charPop.bg:SetAllPoints()
      charPop.bg:SetColorTexture(0.06, 0.06, 0.08, 0.97)
      charPop.buttons = {}
    end
    local L = Ledger()
    local choices = { { nil, "All characters" } }
    for i, n in ipairs(L.chars or {}) do choices[#choices + 1] = { i, n } end
    local hasUnknown = false
    for list, col in pairs(CHAR_COL) do
      for _, r in ipairs(L[list]) do if r[col] == nil then hasUnknown = true; break end end
      if hasUnknown then break end
    end
    if hasUnknown then choices[#choices + 1] = { 0, "Before tracking" } end
    for _, b in ipairs(charPop.buttons) do b:Hide() end
    for i, c in ipairs(choices) do
      local b = charPop.buttons[i]
      if not b then
        b = FlatButton(charPop, "", 140)
        charPop.buttons[i] = b
      end
      b.label:SetText(c[2])
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", charPop, "TOPLEFT", 2, -2 - (i - 1) * 20)
      b:SetActive(db.trackerChar == c[1])
      b:SetScript("OnClick", function()
        db.trackerChar = c[1]
        state.trackerOffset, state.tradeOffset = 0, 0
        charPop:Hide()
        RedrawTracker()
      end)
      b:Show()
    end
    charPop:SetSize(144, #choices * 20 + 4)
    charPop:Show()
  end)
  page:HookScript("OnHide", function() if charPop then charPop:Hide() end end)

  -- Overview: totals, cumulative chart, every item
  local ov = CreateFrame("Frame", nil, page)
  ov:SetAllPoints()
  trackerUI.ov = ov
  trackerUI.sum, trackerUI.sumHead = Panel(ov, SUMMARY_DEFS, 24, "All items", 330)
  trackerUI.cum = BuildCumChart(ov)
  trackerUI.rows, trackerUI.footer = TrackerTable(ov, -268, {
    { "Item", 232, "LEFT" }, { "Spent", 108, "RIGHT" }, { "Sales (net)", 108, "RIGHT" },
    { "Deposits", 100, "RIGHT" }, { "Profit", 120, "RIGHT" } }, TRACK_ROWS)
  for _, row in ipairs(trackerUI.rows) do
    row:SetScript("OnClick", function(self) if self.it then OpenTrackerItem(self.link) end end)
    row:SetScript("OnEnter", function(self)
      if not self.it then return end
      local it = self.it
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(self.cells[1]:GetText() or "", 1, 1, 1)
      GameTooltip:AddDoubleLine("Bought", it.qb .. " for " .. ns.Money(it.spent), 0.8, 0.8, 0.8, 1, 1, 1)
      GameTooltip:AddDoubleLine("Sold", it.qs .. " for " .. ns.Money(it.gross), 0.8, 0.8, 0.8, 1, 1, 1)
      GameTooltip:AddDoubleLine("AH cut", ns.Money(it.cut), 0.8, 0.8, 0.8)
      GameTooltip:AddDoubleLine("Deposits paid / refunded", ns.Money(it.depPaid) .. " / " .. ns.Money(it.refund), 0.8, 0.8, 0.8)
      GameTooltip:AddDoubleLine("Profit", ProfitMoney(it.profit), 1, 0.82, 0)
      GameTooltip:AddLine("Click for this item's trades.", 0.5, 0.5, 0.5)
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end
  trackerUI.empty = ov:CreateFontString(nil, "OVERLAY", "GameFontDisable")
  trackerUI.empty:SetPoint("TOPLEFT", ov, "TOPLEFT", 22, -292)
  trackerUI.empty:SetWidth(660)
  trackerUI.empty:SetJustifyH("LEFT")
  trackerUI.empty:SetText("Nothing recorded in this period yet. Purchases are recorded when you buy, deposits when " ..
    "an auction is created, and sales when you collect the gold from the mailbox.")

  -- This item: its numbers and every trade
  local iv = CreateFrame("Frame", nil, page)
  iv:SetAllPoints()
  trackerUI.iv = iv
  trackerUI.item, trackerUI.itemHead = Panel(iv, ITEM_DEFS, 24, "This item", 330)
  local back = FlatButton(iv, "< Overview", 80)
  back:SetPoint("TOPLEFT", iv, "TOPLEFT", 396, -92)
  back:SetScript("OnClick", function() db.trackerView = "overview"; RedrawTracker() end)
  local chartBtn = FlatButton(iv, "Price chart", 80)
  chartBtn:SetPoint("LEFT", back, "RIGHT", 4, 0)
  chartBtn:SetScript("OnClick", function() if state.link then SelectTab(1) end end)
  trackerUI.itemNote = iv:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  trackerUI.itemNote:SetPoint("TOPLEFT", iv, "TOPLEFT", 396, -122)
  trackerUI.itemNote:SetWidth(330)
  trackerUI.itemNote:SetJustifyH("LEFT")
  trackerUI.itemNote:SetText("Shows the item open in the price chart. Pick another from the Overview table, " ..
    "or click one at the auction house.")
  trackerUI.trades, trackerUI.tradesFooter = TrackerTable(iv, -268, {
    { "Date", 150, "LEFT" }, { "What", 150, "LEFT" }, { "Qty", 70, "RIGHT" },
    { "Each", 110, "RIGHT" }, { "Total", 120, "RIGHT" } }, TRACK_ROWS)
  for _, row in ipairs(trackerUI.trades) do row:EnableMouse(false) end

  page:EnableMouseWheel(true)
  page:SetScript("OnMouseWheel", function(_, delta)
    if db.trackerView == "item" then state.tradeOffset = (state.tradeOffset or 0) - delta * 3
    else state.trackerOffset = (state.trackerOffset or 0) - delta * 3 end
    RedrawTracker()
  end)
end

-- every recorded trade for one item, newest first
local function ItemTrades(id, since)
  local L, out = Ledger(), {}
  local cf = db.trackerChar
  local multi = cf == nil and L.chars and #L.chars > 1
  local function who(r, list)
    if not multi then return "" end
    local c = r[CHAR_COL[list]]
    return "  |cff999999" .. ((c and L.chars[c]) or "?") .. "|r"
  end
  for _, r in ipairs(L.buys) do
    if r[2] == id and (not since or r[1] >= since) and RowMatches(r, "buys", cf) then
      out[#out + 1] = { r[1], "Bought" .. who(r, "buys"), r[3], -r[4] }
    end
  end
  for _, r in ipairs(L.sales) do
    if r[2] == id and (not since or r[1] >= since) and RowMatches(r, "sales", cf) then
      out[#out + 1] = { r[1], "Sold (after AH cut)" .. who(r, "sales"), r[3], r[4] - r[5] }
      if r[6] and r[6] > 0 then out[#out + 1] = { r[1], "Deposit refunded" .. who(r, "sales"), nil, r[6] } end
    end
  end
  for _, r in ipairs(L.posts) do
    if r[2] == id and (not since or r[1] >= since) and RowMatches(r, "posts", cf) then
      out[#out + 1] = { r[1], "Listed (deposit)" .. who(r, "posts"), r[3], -r[4] }
    end
  end
  table.sort(out, function(x, y) return x[1] > y[1] end)
  return out
end

function RedrawTracker()
  if not trackerUI then return end
  local period = db.trackerPeriod or 30
  local view = db.trackerView or "overview"
  if view == "item" and not ns.ItemIDFromLink(state.link or "") then view = "overview" end
  for _, b in ipairs(trackerUI.periodButtons) do b:SetActive(b.days == period) end
  for _, b in ipairs(trackerUI.viewButtons) do b:SetActive(b.view == view) end
  local Lg = Ledger()
  local cf = db.trackerChar
  if cf and cf > 0 and not (Lg.chars and Lg.chars[cf]) then cf = nil; db.trackerChar = nil end
  trackerUI.charBtn.label:SetText(cf == nil and "All characters" or (cf == 0 and "Before tracking") or Lg.chars[cf])
  trackerUI.charBtn:SetActive(cf ~= nil)
  trackerUI.ov:SetShown(view == "overview")
  trackerUI.iv:SetShown(view == "item")
  local agg = Aggregate(period)
  local periodText = period == 0 and "all time" or ("last " .. period .. " days")

  if view == "overview" then
    local t = agg.tot
    local sv = trackerUI.sum
    sv.spent:SetText(t.spent > 0 and ("|cffff7070-|r" .. ns.Money(t.spent)) or ns.Money(0))
    sv.gross:SetText(ns.Money(t.gross))
    sv.cut:SetText(t.cut > 0 and ("|cffff7070-|r" .. ns.Money(t.cut)) or ns.Money(0))
    sv.depPaid:SetText(t.depPaid > 0 and ("|cffff7070-|r" .. ns.Money(t.depPaid)) or ns.Money(0))
    sv.refund:SetText(ns.Money(t.refund))
    sv.depCost:SetText(SignedMoney(-t.depCost))
    sv.profit:SetText(ProfitMoney(t.profit))
    sv.units:SetText(t.qb .. " / " .. t.qs)
    trackerUI.sumHead:SetText("All items  |cff999999" .. periodText .. "|r")
    DrawCumChart(trackerUI.cum, agg.series)

    local list = agg.list
    local n = #list
    state.trackerOffset = math.max(0, math.min(state.trackerOffset or 0, math.max(0, n - TRACK_ROWS)))
    for r = 1, TRACK_ROWS do
      local row = trackerUI.rows[r]
      local it = list[state.trackerOffset + r]
      if it then
        local label, link = ItemLabel(it.id)
        row.cells[1]:SetText(label)
        row.cells[2]:SetText(it.spent > 0 and ns.Money(it.spent) or "|cff808080-|r")
        row.cells[3]:SetText(it.net ~= 0 and ns.Money(it.net) or "|cff808080-|r")
        row.cells[4]:SetText(it.depCost ~= 0 and SignedMoney(-it.depCost) or "|cff808080-|r")
        row.cells[5]:SetText(ProfitMoney(it.profit))
        row.it, row.link = it, link
        row:Show()
      else
        row.it, row.link = nil, nil
        row:Hide()
      end
    end
    trackerUI.empty:SetShown(n == 0)
    local archNote = (cf ~= nil and Lg.archivedBefore) and " Very old entries are only in the all-characters view." or ""
    trackerUI.footer:SetText(n > 0 and string.format("%d items%s. Click an item for its trades. Sales count when you " ..
      "collect the gold. Items you still hold count as spent until sold.%s", n,
      n > TRACK_ROWS and " (scroll for more)" or "", archNote) or "")
    return
  end

  -- This item
  local id = ns.ItemIDFromLink(state.link or "")
  trackerUI.itemHead:SetText((ItemLabel(id)) .. "  |cff999999" .. periodText .. "|r")
  local it = agg.items[id]
  local values = {}
  local liveP, age, liveE = LivePrice(id)
  local price = liveP or (#state.hist > 0 and state.hist[#state.hist].low) or nil
  values.price = price and (liveP and LiveText(liveP, age, liveE) or (ns.Money(price) .. " |cff808080scan|r"))
  if it then
    local avgBuy = it.qb > 0 and it.spent / it.qb
    local avgSell = it.qs > 0 and it.net / it.qs
    values.bought = it.qb > 0 and (it.qb .. " @ " .. ns.MoneyTag(avgBuy)) or "0"
    values.sold = it.qs > 0 and (it.qs .. " @ " .. ns.MoneyTag(avgSell)) or "0"
    if avgBuy and avgSell then values.margin = ProfitMoney(avgSell - avgBuy) end
    local held = math.max(0, it.qb - it.qs)
    values.held = tostring(held)
    if price and held > 0 then
      values.value = ns.Money(held * price)
      values.ifSold = ProfitMoney(it.profit + held * price * 0.95)
    end
    values.profit = ProfitMoney(it.profit)
  end
  for k, fs in pairs(trackerUI.item) do fs:SetText(values[k] or "|cff808080-|r") end

  local trades = ItemTrades(id, period > 0 and (time() - period * 86400) or nil)
  local n = #trades
  state.tradeOffset = math.max(0, math.min(state.tradeOffset or 0, math.max(0, n - TRACK_ROWS)))
  for r = 1, TRACK_ROWS do
    local row = trackerUI.trades[r]
    local tr = trades[state.tradeOffset + r]
    if tr then
      local c = row.cells
      c[1]:SetText(date("%b %d  %H:%M", tr[1]))
      c[2]:SetText(tr[2])
      c[3]:SetText(tr[3] and tostring(tr[3]) or "")
      c[4]:SetText((tr[3] and tr[3] > 0) and ns.Money(math.abs(tr[4]) / tr[3]) or "")
      c[5]:SetText(ProfitMoney(tr[4]))
      row:Show()
    else
      row:Hide()
    end
  end
  trackerUI.tradesFooter:SetText(n == 0 and "No recorded trades for this item in this period." or
    string.format("%d trades, newest first%s.", n, n > TRACK_ROWS and " (scroll for more)" or ""))
end

---------------------------------------------------------------------------
-- Tab 5: deals from a full auction house scan
--   A listing is a deal when it's at least 15% under the item's 14-day median
--   lowest buyout (Auctionator history, 4+ days). Auctions are read in small
--   batches over several frames so big auction houses don't stall the game.
---------------------------------------------------------------------------
local RedrawDeals, BuildDealsPage, OnReplicateUpdate
do
  local SCAN_COOLDOWN = 15 * 60      -- the game allows one full scan per 15 min per account
  local DEAL_CUT = 0.15              -- listings at least this far below the median count
  local DEAL_MIN_PROFIT = 10000      -- ignore deals worth less than 1 gold in total
  local DEAL_BATCH = 2500            -- auctions read per frame
  local DEAL_ROWS, DEAL_KEEP = 18, 100
  -- herbs, ore, cloth, leather, elemental... prices that are steadier than gear or consumables
  local TRADE_GOODS = (Enum and Enum.ItemClass and Enum.ItemClass.Tradegoods) or 7
  local RECIPE = (Enum and Enum.ItemClass and Enum.ItemClass.Recipe) or 9
  local getInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
  -- recipe items by name, in case a client files one under trade goods
  local RECIPE_PREFIX = { "Recipe:", "Pattern:", "Plans:", "Formula:", "Schematic:", "Design:", "Manual:", "Technique:" }
  local goodCache = {} -- itemID -> true/false; item classes never change
  local function IsTradeGood(itemID)
    local ok = goodCache[itemID]
    if ok ~= nil then return ok end
    ok = true -- no lookup available: don't filter
    if getInstant then
      local _, _, _, _, _, classID = getInstant(itemID)
      ok = classID == TRADE_GOODS and classID ~= RECIPE
    end
    if ok then
      local name = GetItemInfo(itemID)
      if name then
        for _, pre in ipairs(RECIPE_PREFIX) do
          if name:sub(1, #pre) == pre then ok = false; break end
        end
      else
        goodCache[itemID] = nil -- name not loaded yet: check again next time
        return true
      end
    end
    goodCache[itemID] = ok
    return ok
  end
  local dealsUI
  local deals = { state = "idle" }   -- idle | waiting | processing
  local dealProc = CreateFrame("Frame")
  dealProc:Hide()
  local refCache, dealAgg            -- only alive while a scan is being read

  local function AHOpen()
    local ah = AuctionHouseFrame or AuctionFrame
    return ah and ah:IsShown()
  end

  local function CooldownLeft()
    return math.max(0, (db.lastFullScan or 0) + SCAN_COOLDOWN - time())
  end

  
  local function FinishDeals()
    local all = {}
    for _, a in pairs(dealAgg) do
      if a.profit >= DEAL_MIN_PROFIT then
        a.disc = 1 - a.unit / a.ref
        all[#all + 1] = a
      end
    end
    -- keep the top 100 by profit and the top 100 by discount (they overlap a lot)
    local keep, seen = {}, {}
    local function take(cmp)
      table.sort(all, cmp)
      for i = 1, math.min(#all, DEAL_KEEP) do
        local a = all[i]
        if not seen[a.id] then
          seen[a.id] = true
          keep[#keep + 1] = { a.id, math.floor(a.unit + 0.5), a.qty, math.floor(a.ref + 0.5), math.floor(a.profit + 0.5) }
        end
      end
    end
    take(function(x, y) return x.profit > y.profit end)
    take(function(x, y) return x.disc > y.disc end)
    db.lastDeals = { t = time(), n = deals.total, rows = keep, src = deals.source }
    refCache, dealAgg = nil, nil -- drop the scan-sized tables
    deals.state = "idle"
    -- ask the game to load names/icons for the items we'll show
    if C_Item and C_Item.RequestLoadItemDataByID then
      for _, r in ipairs(keep) do pcall(C_Item.RequestLoadItemDataByID, r[1]) end
    end
    if RedrawDeals and dealsUI and dealsUI.page:IsVisible() then
      RedrawDeals()
      C_Timer.After(1.5, function() if dealsUI.page:IsVisible() then RedrawDeals() end end)
    end
  end

  local function StartReading(source)
    local AH = C_AuctionHouse
    local ok, total = pcall(AH.GetNumReplicateItems)
    if not ok or not total or total == 0 then deals.state = "idle"; return end
    deals.state, deals.source, deals.total, deals.idx = "processing", source, total, 0
    deals.today = ns.Today()
    db.lastFullScan = time()
    refCache, dealAgg = {}, {}
    deals.me = UnitName and UnitName("player")
    dealProc:Show()
  end

  dealProc:SetScript("OnUpdate", function(self)
    local get = C_AuctionHouse.GetReplicateItemInfo
    local stop = math.min(deals.total, deals.idx + DEAL_BATCH)
    local me = deals.me
    local clock = debugprofilestop
    local t0 = clock and clock()
    for i = deals.idx, stop - 1 do -- indices run from 0 to total-1
      -- stay within ~4 ms per frame so reading never causes a stutter
      if t0 and i % 200 == 0 and i > deals.idx and clock() - t0 > 4 then stop = i; break end
      local _, _, count, _, _, _, _, _, _, buyout, _, _, _, owner, _, _, itemID = get(i)
      if itemID and buyout and buyout > 0 and count and count > 0 and (not owner or owner ~= me) then
        local ref = refCache[itemID]
        if ref == nil then
          -- trade goods only: the item's class comes instantly from its ID (no server request),
          -- so every other auction is dropped before any price work is done
          ref = IsTradeGood(itemID) and (ns.DealReference(itemID, deals.today) or false) or false
          refCache[itemID] = ref
        end
        if ref then
          local unit = buyout / count
          if unit <= ref * (1 - DEAL_CUT) then
            local a = dealAgg[itemID]
            if not a then
              a = { id = itemID, unit = unit, qty = 0, profit = 0, ref = ref }
              dealAgg[itemID] = a
            end
            if unit < a.unit then a.unit = unit end
            a.qty = a.qty + count
            a.profit = a.profit + (ref * 0.95 - unit) * count
          end
        end
      end
    end
    deals.idx = stop
    if stop >= deals.total then
      self:Hide()
      local ok, err = pcall(FinishDeals)
      if not ok then deals.state = "idle"; Report(err) end
    end
  end)

  local function RequestScan()
    if deals.state ~= "idle" then return end
    if not AHOpen() then print("|cffffd100Price History:|r open the auction house to scan.") return end
    local left = CooldownLeft()
    if left > 0 then
      print(string.format("|cffffd100Price History:|r the auction house allows one full scan every 15 minutes; %d:%02d left.",
        math.floor(left / 60), left % 60))
      return
    end
    local ok = pcall(C_AuctionHouse.ReplicateItems)
    if not ok then print("|cffffd100Price History:|r this client can't run a full scan.") return end
    deals.state, deals.requestedAt = "waiting", GetTime()
    C_Timer.After(30, function()
      if deals.state == "waiting" and GetTime() - deals.requestedAt >= 29 then
        deals.state = "idle"
        deals.message = "The auction house didn't return a scan. It allows one full scan every 15 minutes per account " ..
          "(Auctionator's Full Scan counts too); try again later."
        if RedrawDeals and dealsUI and dealsUI.page:IsVisible() then RedrawDeals() end
      end
    end)
    if RedrawDeals then RedrawDeals() end
  end

  -- the full-scan results arrived: ours, or someone else's (e.g. Auctionator's Full Scan button)
  local externalPending = false
  function OnReplicateUpdate()
    if deals.state == "waiting" then
      deals.message = nil
      StartReading("you")
    elseif deals.state == "idle" and not externalPending and time() - (db.lastFullScan or 0) > 120 and AHOpen() then
      externalPending = true
      C_Timer.After(3, function() -- let the other scanner get going first
        externalPending = false
        if deals.state == "idle" and time() - (db.lastFullScan or 0) > 120 then StartReading("Auctionator") end
      end)
    end
  end

  local function OpenDeal(id)
    local name, link = GetItemInfo(id)
    link = link or ("item:" .. id)
    SetItem(link)
    -- if Auctionator offers it, search for the item so you can buy it there
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if name and AHOpen() and api and api.MultiSearchExact then
      pcall(api.MultiSearchExact, "AuctionatorPriceHistory", { name })
    end
  end

  function BuildDealsPage(page)
    dealsUI = { page = page, discButtons = {}, sortButtons = {} }
    local scan = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    scan:SetSize(160, 22)
    scan:SetPoint("TOPLEFT", page, "TOPLEFT", 18, -66)
    scan:SetText("Scan auction house")
    scan:SetScript("OnClick", RequestScan)
    dealsUI.scan = scan
    dealsUI.status = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    dealsUI.status:SetPoint("LEFT", scan, "RIGHT", 10, 0)
    dealsUI.status:SetWidth(250)
    dealsUI.status:SetJustifyH("LEFT")

    -- built right-to-left from the window's right edge, so the row can never run off the window
    local prev
    local function Place(w, gap)
      if prev then w:SetPoint("RIGHT", prev, "LEFT", -gap, 0)
      else w:SetPoint("TOPRIGHT", page, "TOPRIGHT", -18, -68) end
      prev = w
    end
    local sorts = { { "profit", "Profit" }, { "disc", "Discount" } }
    for i = #sorts, 1, -1 do
      local v = sorts[i]
      local b = FlatButton(page, v[2], 56)
      Place(b, 2)
      b.sort = v[1]
      b:SetScript("OnClick", function() db.dealSort = v[1]; dealsUI.offset = 0; RedrawDeals() end)
      dealsUI.sortButtons[i] = b
    end
    local cap2 = page:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    cap2:SetText("SORT")
    Place(cap2, 6)
    local discs = { 0.20, 0.35, 0.50 }
    for i = #discs, 1, -1 do
      local d = discs[i]
      local b = FlatButton(page, math.floor(d * 100) .. "%+", 40)
      Place(b, i == #discs and 12 or 2)
      b.disc = d
      b:SetScript("OnClick", function() db.dealDisc = d; dealsUI.offset = 0; RedrawDeals() end)
      dealsUI.discButtons[i] = b
    end
    local cap = page:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    cap:SetText("BELOW MEDIAN")
    Place(cap, 6)
    -- the status text gets whatever room is left between the scan button and the controls
    dealsUI.status:SetWidth(0)
    dealsUI.status:SetPoint("RIGHT", cap, "LEFT", -8, 0)
    if dealsUI.status.SetWordWrap then dealsUI.status:SetWordWrap(false) end

    local cols = { { "Item", 212, "LEFT" }, { "Qty", 46, "RIGHT" }, { "Price each", 96, "RIGHT" },
                   { "Usual (14d)", 96, "RIGHT" }, { "Below", 58, "RIGHT" }, { "14d trend", 74, "RIGHT" },
                   { "Est. profit", 112, "RIGHT" } }
    dealsUI.rows, dealsUI.footer = TrackerTable(page, -98, cols, DEAL_ROWS)
    dealsUI.footer:SetWidth(520)
    if dealsUI.footer.SetWordWrap then dealsUI.footer:SetWordWrap(false) end
    -- hide items whose price has been sliding for two weeks: "cheap" there often means "still falling"
    local skip = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
    skip:SetSize(20, 20)
    skip:SetPoint("TOPLEFT", page, "TOPLEFT", 22 + 540, -98 - 18 - DEAL_ROWS * 17 + 3)
    local skipText = skip.text or skip.Text
    if not skipText then
      skipText = skip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      skipText:SetPoint("LEFT", skip, "RIGHT", 2, 0)
    end
    skipText:SetFontObject("GameFontHighlightSmall")
    skipText:SetText("Skip falling markets")
    skip:SetChecked(db.dealSkipFalling)
    skip:SetScript("OnClick", function(self)
      db.dealSkipFalling = self:GetChecked() and true or false
      dealsUI.offset = 0; RedrawDeals()
    end)
    skip:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine("Skip falling markets", 1, 1, 1)
      GameTooltip:AddLine(string.format("Hide items whose price has fallen %d%% or more over the last 14 days on a steady downward line. " ..
        "Those often look cheap only because the market is still dropping.", ns.TREND_MOVE * 100), 0.8, 0.8, 0.8, true)
      GameTooltip:Show()
    end)
    skip:SetScript("OnLeave", function() GameTooltip:Hide() end)
    dealsUI.skip = skip
    for _, row in ipairs(dealsUI.rows) do
      row:SetScript("OnClick", function(self) if self.deal then OpenDeal(self.deal[1]) end end)
      row:SetScript("OnEnter", function(self)
        local r = self.deal
        if not r then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local _, link = GetItemInfo(r[1])
        if link and GameTooltip.SetHyperlink then
          GameTooltip:SetHyperlink(link)
        else
          GameTooltip:AddLine(self.cells[1]:GetText() or "", 1, 1, 1)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine("Cheapest listing", ns.Money(r[2]), 0.8, 0.8, 0.8)
        GameTooltip:AddDoubleLine("14-day median", ns.Money(r[4]), 0.8, 0.8, 0.8)
        GameTooltip:AddDoubleLine("Listed 15%+ below median", tostring(r[3]), 0.8, 0.8, 0.8, 1, 1, 1)
        local chg = dealsUI.Trend(r[1])
        if chg then
          GameTooltip:AddDoubleLine("14-day trend", string.format("%+.0f%%%s", chg * 100,
            dealsUI.FallingID(r[1]) and " (falling)" or ""), 0.8, 0.8, 0.8)
        end
        GameTooltip:AddDoubleLine("Est. profit if resold at median", ns.Money(r[5]), 0.4, 1, 0.4)
        GameTooltip:AddLine("After the 5% AH cut, before deposits. Prices may have changed since the scan.", 0.5, 0.5, 0.5, true)
        GameTooltip:AddLine("Click to open its chart" .. (AHOpen() and " and search for it." or "."), 0.5, 0.5, 0.5)
        GameTooltip:Show()
      end)
      row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    dealsUI.empty = page:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    dealsUI.empty:SetPoint("TOPLEFT", page, "TOPLEFT", 22, -124)
    dealsUI.empty:SetWidth(700)
    dealsUI.empty:SetJustifyH("LEFT")
    local nameWatch, namePending = CreateFrame("Frame"), false
    nameWatch:SetScript("OnEvent", function()
      if namePending then return end
      namePending = true
      C_Timer.After(0.25, function() namePending = false; if page:IsVisible() then RedrawDeals() end end)
    end)
    page:HookScript("OnShow", function() nameWatch:RegisterEvent("GET_ITEM_INFO_RECEIVED") end)
    page:HookScript("OnHide", function() nameWatch:UnregisterEvent("GET_ITEM_INFO_RECEIVED") end)
    if page:IsVisible() then nameWatch:RegisterEvent("GET_ITEM_INFO_RECEIVED") end

    -- 14-day trend per item, worked out once a day from Auctionator's table
    local trendCache, trendDay = {}, nil
    function dealsUI.Trend(id)
      local today = ns.Today()
      if trendDay ~= today then trendCache, trendDay = {}, today end
      local t = trendCache[id]
      if t == nil then
        local chg, r2 = ns.DealTrend(id, today)
        t = chg and { chg, r2 } or false
        trendCache[id] = t
      end
      if t then return t[1], t[2] end
    end
    function dealsUI.FallingID(id)
      local chg, r2 = dealsUI.Trend(id)
      return chg and ns.Falling({ chg = chg, r2 = r2 })
    end

    page:EnableMouseWheel(true)
    page:SetScript("OnMouseWheel", function(_, delta)
      dealsUI.offset = (dealsUI.offset or 0) - delta * 3
      RedrawDeals()
    end)
    -- keep the status line ticking while the tab is open (1 s)
    local acc = 0
    page:SetScript("OnUpdate", function(_, dt)
      acc = acc + (dt or 0)
      if acc >= (deals.state == "processing" and 0.2 or 1) then acc = 0; dealsUI.UpdateStatus() end
    end)
    function dealsUI.UpdateStatus()
      local left = CooldownLeft()
      local text
      if deals.state == "waiting" then
        text = "Waiting for the auction house..."
      elseif deals.state == "processing" then
        text = string.format("Reading auctions... %d%%", math.floor(deals.idx / math.max(deals.total, 1) * 100))
      elseif left > 0 then
        text = string.format("Next scan in %d:%02d", math.floor(left / 60), left % 60)
      elseif AHOpen() then
        text = "|cff40ff40Ready to scan|r"
      else
        text = "|cff999999Open the auction house to scan|r"
      end
      if text ~= dealsUI.lastStatus then dealsUI.lastStatus = text; dealsUI.status:SetText(text) end
      local can = deals.state == "idle" and left == 0 and AHOpen()
      if can ~= dealsUI.lastCan then
        dealsUI.lastCan = can
        if can then dealsUI.scan:Enable() else dealsUI.scan:Disable() end
      end
    end
  end

  function RedrawDeals()
    if not dealsUI then return end
    dealsUI.UpdateStatus()
    local minDisc, sortKey = db.dealDisc or 0.20, db.dealSort or "profit"
    for _, b in ipairs(dealsUI.discButtons) do b:SetActive(b.disc == minDisc) end
    for _, b in ipairs(dealsUI.sortButtons) do b:SetActive(b.sort == sortKey) end
    local last = db.lastDeals
    local list, skipped = {}, 0
    local skipFalling = db.dealSkipFalling
    if dealsUI.skip then dealsUI.skip:SetChecked(skipFalling) end
    if last and last.rows then
      for _, r in ipairs(last.rows) do
        -- re-checked here too, so a list saved by an older version drops its non-trade goods
        if 1 - r[2] / r[4] >= minDisc - 1e-9 and IsTradeGood(r[1]) then
          if skipFalling and dealsUI.FallingID(r[1]) then skipped = skipped + 1
          else list[#list + 1] = r end
        end
      end
      if sortKey == "disc" then
        table.sort(list, function(a, b) return (1 - a[2] / a[4]) > (1 - b[2] / b[4]) end)
      else
        table.sort(list, function(a, b) return a[5] > b[5] end)
      end
      for i = #list, DEAL_KEEP + 1, -1 do list[i] = nil end
    end
    local n = #list
    dealsUI.offset = math.max(0, math.min(dealsUI.offset or 0, math.max(0, n - DEAL_ROWS)))
    for i = 1, DEAL_ROWS do
      local row, r = dealsUI.rows[i], list[dealsUI.offset + i]
      if r then
        local c = row.cells
        c[1]:SetText((ItemLabel(r[1])))
        c[2]:SetText(tostring(r[3]))
        c[3]:SetText(ns.Money(r[2]))
        c[4]:SetText(ns.Money(r[4]))
        c[5]:SetText(string.format("|cff40ff40%d%%|r", math.floor((1 - r[2] / r[4]) * 100 + 0.5)))
        local chg = dealsUI.Trend(r[1])
        if chg then
          local col = dealsUI.FallingID(r[1]) and "ffff6050" or (chg >= ns.TREND_MOVE and "ff40ff40" or "ffb0b0b0")
          c[6]:SetText(string.format("|c%s%+.0f%%|r", col, chg * 100))
        else
          c[6]:SetText("|cff808080-|r")
        end
        c[7]:SetText(ns.Money(r[5]))
        row.deal = r
        row:Show()
      else
        row.deal = nil
        row:Hide()
      end
    end
    local msg
    if deals.message then
      msg = deals.message
    elseif not last then
      msg = "No scan yet. Open the auction house and press Scan (or use Auctionator's Full Scan). Deals are trade goods " ..
        "(herbs, ore, cloth, leather, elemental and other crafting materials) listed at least 20% under their 14-day " ..
        "median price from Auctionator's history; items need 5+ days of history."
    elseif n == 0 then
      msg = skipped > 0
        and string.format("All %d trade goods at this discount are in falling markets. Untick \"Skip falling markets\" to see them.", skipped)
        or "No trade goods at this discount in the last scan. Try a lower threshold or scan again later."
    end
    dealsUI.empty:SetText(msg or "")
    dealsUI.empty:SetShown(msg ~= nil)
    if last then
      local ago = time() - last.t
      dealsUI.footer:SetText(string.format("%d deals from %s auctions, scanned %s%s%s%s", n, last.n or "?",
        ago < 3600 and (math.floor(ago / 60) .. " min ago") or date("%b %d %H:%M", last.t),
        last.src == "Auctionator" and " by Auctionator" or "",
        skipped > 0 and string.format(", %d falling hidden", skipped) or "",
        n > DEAL_ROWS and ". Scroll for more." or "."))
    else
      dealsUI.footer:SetText("")
    end
  end
end

---------------------------------------------------------------------------
-- Refresh / item loading
---------------------------------------------------------------------------
local function Refresh()
  if not frame then return end
  local msg
  if db.tab == 2 or db.tab == 3 then
    -- the tracker works without an item or Auctionator history
  elseif not ns.AuctionatorReady() then
    msg = "Auctionator isn't loaded."
  elseif not state.link then
    msg = "Search an item in Auctionator or the auction house,\nshift-click / drag an item here,\nor hover an item and type /aph"
  elseif #state.hist == 0 then
    msg = "No Auctionator price history for this item yet.\nRun a full scan or search it at the auction house."
  end
  local page = pages[db.tab]
  if page and page.build and not msg then
    local build = page.build
    page.build = nil
    build(page)
  end
  for i, p in ipairs(pages) do p:SetShown(not msg and i == db.tab) end
  if msg then
    frame.empty:SetText(msg)
    frame.empty:Show()
    return
  end
  frame.empty:Hide()
  local redraw = (db.tab == 1 and RedrawChart) or (db.tab == 2 and RedrawTracker) or RedrawDeals
  local t0 = debugprofilestop and debugprofilestop()
  local ok, err = pcall(redraw)
  if t0 then ns.perf.redraw, ns.perf.redrawTab = debugprofilestop() - t0, db.tab end
  if not ok then Report(err) end
end

local function SetPortrait(tex)
  if frame.SetPortraitToAsset then
    if pcall(frame.SetPortraitToAsset, frame, tex) then return end
  end
  local p = frame.portrait or (frame.PortraitContainer and frame.PortraitContainer.portrait) or frame.icon
  if p then p:SetTexture(tex) end
end

function SetItem(link, extraKeys)
  if not link then return end
  if not link:find("item:") then
    local _, l = GetItemInfo(link)
    if not l then
      print("|cffffd100Price History:|r item not found in cache: " .. link)
      return
    end
    link = l
  end
  if state.link ~= link then state.dailyOffset = 0 end
  state.link, state.extraKeys = link, extraKeys
  local id = ns.ItemIDFromLink(link)
  SetPortrait(id and GetItemIcon(id) or ns.ICON)
  frame.itemName:SetText(link)
  ns.GetHistory(link, function(hist, key)
    if state.link ~= link then return end
    if hist == state.hist and key == state.key and state.shownLink == link then return end -- unchanged
    state.hist, state.key, state.shownLink = hist, key, link
    state.sig = key and ns.HistorySignature(key)
    Refresh()
  end, extraKeys)
end

---------------------------------------------------------------------------
-- Placement next to the auction house
---------------------------------------------------------------------------
local function AHFrame()
  local ah = AuctionHouseFrame or AuctionFrame
  if ah and ah:IsShown() then return ah end
end

local SIZE_MIN, SIZE_MAX = 0.6, 1.5
local OptionsChanged

-- largest scale that still fits right of the AH (it's ~800 wide; screens are ~1365 UI units)
local function DockFit(ah)
  local ratio = ah:GetEffectiveScale() / UIParent:GetEffectiveScale()
  local avail = (UIParent:GetRight() or 0) - (ah:GetRight() or 0) * ratio - 12
  return math.max(SIZE_MIN, avail / FRAME_W)
end

-- the window's top-left corner in screen (UIParent) units, which don't change with its scale
local function SavePosition()
  local sc = frame:GetScale()
  if frame:GetLeft() then db.pos = { ui = true, frame:GetLeft() * sc, frame:GetTop() * sc } end
end

local function PlaceFrame(undock)
  frame:ClearAllPoints()
  local size = math.max(SIZE_MIN, math.min(SIZE_MAX, db.size or 1))
  local ah = db.dock and not undock and AHFrame()
  if ah then
    frame:SetScale(math.min(size, DockFit(ah)))
    frame:SetPoint("TOPLEFT", ah, "TOPRIGHT", 8 / frame:GetScale(), 0)
    dockedToAH = true
  else
    dockedToAH = false
    frame:SetScale(size)
    local pos = db.pos
    if pos and pos.ui then frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos[1] / size, pos[2] / size)
    elseif pos then frame:SetPoint(pos[1], UIParent, pos[2], pos[3] / size, pos[4] / size) -- saved by 1.11 or older
    else frame:SetPoint("CENTER") end
  end
end

-- drag the corner grip: the whole window scales, keeping its shape and its top-left corner in place
local function AddResizeGrip()
  local grip = CreateFrame("Button", nil, frame)
  grip:SetSize(16, 16)
  grip:SetPoint("BOTTOMRIGHT", -3, 3)
  grip:SetFrameLevel(frame:GetFrameLevel() + 20)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  grip:RegisterForClicks("RightButtonUp")
  local leftU, topU, grab, maxSize
  local function Apply(size)
    frame:SetScale(size)
    frame:ClearAllPoints()
    local ah = dockedToAH and AHFrame()
    if ah then frame:SetPoint("TOPLEFT", ah, "TOPRIGHT", 8 / size, 0)
    else frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", leftU / size, topU / size) end
  end
  grip:SetScript("OnMouseDown", function(self, button)
    if button ~= "LeftButton" then return end
    local sc, ui = frame:GetScale(), UIParent:GetEffectiveScale()
    leftU, topU = frame:GetLeft() * sc, frame:GetTop() * sc
    grab = frame:GetRight() * sc - GetCursorPosition() / ui -- so the corner doesn't jump to the cursor
    local ah = dockedToAH and AHFrame()
    maxSize = ah and math.min(SIZE_MAX, DockFit(ah)) or SIZE_MAX
    self:SetScript("OnUpdate", function()
      local w = GetCursorPosition() / ui + grab - leftU
      local size = math.max(SIZE_MIN, math.min(maxSize, w / FRAME_W))
      if math.abs(size - frame:GetScale()) > 0.002 then Apply(size) end
    end)
  end)
  grip:SetScript("OnMouseUp", function(self, button)
    if button ~= "LeftButton" or not self:GetScript("OnUpdate") then return end
    self:SetScript("OnUpdate", nil)
    db.size = math.floor(frame:GetScale() * 100 + 0.5) / 100
    if not dockedToAH then SavePosition() end
    if OptionsChanged then OptionsChanged() end
  end)
  grip:SetScript("OnClick", function() -- right-click: back to normal size
    db.size = 1
    if not dockedToAH then SavePosition() end
    PlaceFrame(not dockedToAH)
    if OptionsChanged then OptionsChanged() end
  end)
  grip:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Resize")
    GameTooltip:AddLine("Drag to make the window bigger or smaller. Right-click for normal size.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  grip:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

---------------------------------------------------------------------------
-- Frame construction
---------------------------------------------------------------------------
local function MakeCheck(label, key, tip)
  local cb = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
  cb:SetSize(22, 22)
  local text = cb.text or cb.Text
  if not text then
    text = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", cb, "RIGHT", 2, 0)
  end
  text:SetFontObject("GameFontHighlightSmall")
  text:SetText(label)
  cb:SetChecked(db[key])
  cb:SetScript("OnClick", function(self) db[key] = self:GetChecked() and true or false end)
  cb:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(label, 1, 1, 1)
    GameTooltip:AddLine(tip, 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
  end)
  cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return cb
end

---------------------------------------------------------------------------
-- Options (footer popup + Settings > AddOns page share one builder)
---------------------------------------------------------------------------
local function MinimapButtonShown()
  if db.minimapButton == nil then return not AddonCompartmentFrame end
  return db.minimapButton
end

local OPTIONS = {
  { "-", "Tooltips" },
  { key = "tooltip", label = "Add price lines to item tooltips",
    tip = "Price 7 days ago, 30-day trend and 7-day forecast on every item tooltip. Turning this off also skips all tooltip work." },
  { key = "tooltipShift", label = "Only while holding Shift", indent = 18, needs = "tooltip",
    tip = "Keep tooltips clean; hold Shift to see the price lines." },
  { key = "tooltipBuys", label = "Show my last purchase", indent = 18, needs = "tooltip" },
  { "-", "Purchases" },
  { key = "showPurchases", label = "Show my purchases on the chart",
    tip = "Marks each auction house purchase you've made with this addon installed, and draws a line at the last price you paid." },
  { "-", "Auction house" },
  { key = "autoOpen", label = "Open with the auction house" },
  { key = "dock", label = "Dock beside the auction house", onChange = function() if frame then PlaceFrame() end end },
  { key = "follow", label = "Follow the item I'm viewing" },
  { "-", "Window" },
  { key = "size", label = "Window size", choices = { { 0.8, "80%" }, { 1, "100%" }, { 1.15, "115%" }, { 1.3, "130%" } },
    tip = "Or drag the grip in the window's bottom-right corner for any size from 60% to 150%. When docked, the window never grows past the space beside the auction house.",
    onChange = function() if frame then if not dockedToAH then SavePosition() end; PlaceFrame(not dockedToAH) end end },
  { "-", "Other" },
  { key = "minimapButton", label = "Show minimap button", get = MinimapButtonShown,
    onChange = function() if UpdateLaunchers then UpdateLaunchers() end end },
}

local APPEARANCE = {
  { "-", "Chart appearance" },
  { preset = true, label = "Preset", choices = { { "game", "Game" }, { "scientific", "Scientific" } },
    tip = "Scientific is a dark take on R's ggplot2 theme_bw(): panel border, fine grid, point markers, " ..
          "colour-blind-safe colours, clean type, axis titles, caption and legend. Any change below makes it Custom." },
  { skey = "panel", label = "Background", choices = { { "black", "Black" }, { "dark", "Dark" }, { "charcoal", "Charcoal" } } },
  { skey = "grid", label = "Gridlines", choices = { { "none", "None" }, { "major", "Major" }, { "fine", "Fine" } } },
  { skey = "palette", label = "Colours", choices = { { "classic", "Classic" }, { "okabe", "Okabe-Ito" }, { "viridis", "Viridis" } },
    tip = "Okabe-Ito and Viridis are colour-blind-safe palettes widely used in scientific figures." },
  { skey = "width", label = "Line width", choices = { { "thin", "Thin" }, { "normal", "Normal" }, { "thick", "Thick" } } },
  { skey = "points", label = "Data points", choices = { { "none", "None" }, { "circle", "Dot" }, { "ring", "Ring" }, { "triangle", "Tri" } } },
  { skey = "band", label = "Forecast range", choices = { { "shaded", "Shaded" }, { "lines", "Lines" } } },
  { skey = "legend", label = "Legend", choices = { { "off", "Off" }, { "left", "Left" }, { "right", "Right" } } },
  { skey = "font", label = "Chart font", choices = { { "game", "Game" }, { "clean", "Clean" } },
    tip = "Clean uses Liberation Sans (bundled; metrically compatible with Arial/Helvetica, the usual ggplot look)." },
  { skey = "supply", label = "Supply strip (quantity listed)", check = true,
    tip = "Bars along the bottom of the chart showing how many were listed each day, from Auctionator's scans." },
  { skey = "reset", label = "Weekly reset marker", check = true,
    tip = "A faint line at each weekly reset, using the game's own reset time for your region." },
  { skey = "border", label = "Panel border", check = true },
  { skey = "ticks", label = "Tick marks", check = true },
  { skey = "fill", label = "Shade under price line", check = true },
  { skey = "titles", label = "Axis titles and caption", check = true,
    tip = "Adds axis titles and a caption with the number of days, the forecast model and what the band means." },
}

-- OptionsChanged is declared above PlaceFrame; set below, re-syncs every options view

local function AddTip(widget, title, tip)
  if not tip then return end
  widget:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(title, 1, 1, 1)
    GameTooltip:AddLine(tip, 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
  end)
  widget:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

local optionViews = {}

local function BuildOptions(parent, x, y, list)
  local rows = {}
  local first = true
  for _, o in ipairs(list) do
    if o[1] == "-" then
      y = y - (first and 0 or 8)
      local h = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
      h:SetPoint("TOPLEFT", x, y)
      h:SetText(o[2])
      y = y - 18
    elseif o.choices then
      local lbl = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      lbl:SetPoint("TOPLEFT", x, y - 4)
      lbl:SetText(o.label)
      local row = { buttons = {} }
      local prev
      for i, ch in ipairs(o.choices) do
        local b = FlatButton(parent, ch[2], (#o.choices >= 4) and 44 or 60)
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 2, 0) else b:SetPoint("TOPLEFT", x + 92, y - 1) end
        b.value = ch[1]
        b:SetScript("OnClick", function()
          if o.preset then
            local p = STYLE_PRESETS[ch[1]]
            for k, v in pairs(p) do db.style[k] = v end
            db.style.preset = ch[1]
          elseif o.key then
            db[o.key] = ch[1]
            if o.onChange then o.onChange() end
          else
            db.style[o.skey] = ch[1]
            db.style.preset = "custom"
          end
          OptionsChanged()
        end)
        if i == 1 then AddTip(b, o.label, o.tip) end
        row.buttons[i] = b
        prev = b
      end
      function row:Sync()
        local cur = o.preset and db.style.preset or (o.key and db[o.key]) or db.style[o.skey]
        for _, b in ipairs(self.buttons) do
          local v = b.value
          b:SetActive(type(v) == "number" and type(cur) == "number" and math.abs(v - cur) < 0.005 or v == cur)
        end
      end
      rows[#rows + 1] = row
      y = y - 22
    else
      local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
      cb:SetSize(22, 22)
      cb:SetPoint("TOPLEFT", x + (o.indent or 0) - 3, y)
      local text = cb.text or cb.Text
      if not text then
        text = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        text:SetPoint("LEFT", cb, "RIGHT", 2, 0)
      end
      text:SetFontObject("GameFontHighlightSmall")
      text:SetText(o.label)
      cb.label = text
      cb:SetScript("OnClick", function(self)
        local on = self:GetChecked() and true or false
        if o.check then
          db.style[o.skey] = on
          db.style.preset = "custom"
        else
          db[o.key] = on
        end
        if o.onChange then o.onChange() end
        OptionsChanged()
      end)
      AddTip(cb, o.label, o.tip)
      function cb:Sync()
        local on
        if o.check then on = db.style[o.skey]
        elseif o.get then on = o.get()
        else on = db[o.key] end
        self:SetChecked(on and true or false)
        local enabled = not o.needs or db[o.needs]
        if enabled then self:Enable(); self.label:SetTextColor(1, 1, 1)
        else self:Disable(); self.label:SetTextColor(0.5, 0.5, 0.5) end
      end
      rows[#rows + 1] = cb
      y = y - 22
    end
    first = false
  end
  local view = { rows = rows }
  function view:Sync() for _, r in ipairs(self.rows) do r:Sync() end end
  optionViews[#optionViews + 1] = view
  parent:HookScript("OnShow", function() view:Sync() end)
  view:Sync()
  return y
end

function OptionsChanged()
  for _, v in ipairs(optionViews) do v:Sync() end
  if frame and frame.tooltipCheck then frame.tooltipCheck:SetChecked(db.tooltip and true or false) end
  if frame and frame:IsShown() then Refresh() end
end

local settingsBuilt = false
function ns.BuildSettingsPanel()
  if settingsBuilt or not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
  settingsBuilt = true
  local panel = CreateFrame("Frame")
  panel.name = "Auctionator Price History"
  local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -16)
  title:SetText("Auctionator Price History")
  local sub = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
  sub:SetText("Type /aph to open the price chart.")
  panel:SetScript("OnShow", function(self)
    if self.built then return end
    self.built = true -- controls are created the first time the page is opened
    BuildOptions(self, 16, -60, OPTIONS)
    BuildOptions(self, 300, -60, APPEARANCE)
  end)
  local category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
  Settings.RegisterAddOnCategory(category)
  ns.settingsCategory = category
end

local function BuildOptionsPopup(anchor)
  local pop = CreateFrame("Frame", nil, frame)
  pop:SetFrameStrata("DIALOG")
  pop:SetSize(580, 10)
  pop:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", 0, 6)
  pop:EnableMouse(true)
  local border = pop:CreateTexture(nil, "BACKGROUND", nil, -8)
  border:SetAllPoints()
  border:SetColorTexture(1, 0.82, 0.2, 0.35)
  local bg = pop:CreateTexture(nil, "BACKGROUND", nil, -7)
  bg:SetPoint("TOPLEFT", 1, -1)
  bg:SetPoint("BOTTOMRIGHT", -1, 1)
  bg:SetColorTexture(0.06, 0.06, 0.08, 0.97)
  local b1 = BuildOptions(pop, 12, -10, OPTIONS)
  local b2 = BuildOptions(pop, 252, -10, APPEARANCE)
  pop:SetHeight(-math.min(b1, b2) + 8)
  pop:Hide()
  frame:HookScript("OnHide", function() pop:Hide() end)
  return pop
end

function SelectTab(i)
  db.tab = i
  if PanelTemplates_SetTab and pcall(PanelTemplates_SetTab, frame, i) then
    -- styled by the game's tab templates
  else
    for j, t in ipairs(frame.Tabs) do
      if j == i then t:LockHighlight() else t:UnlockHighlight() end
    end
  end
  Refresh()
end

---------------------------------------------------------------------------
-- CPU / memory readout (footer, visible on every tab)
---------------------------------------------------------------------------
local BuildPerfStrip
do
  local function GetMemoryKB()
    if UpdateAddOnMemoryUsage then pcall(UpdateAddOnMemoryUsage) end
    local f = GetAddOnMemoryUsage or (C_AddOns and C_AddOns.GetAddOnMemoryUsage)
    if not f then return nil end
    local ok, kb = pcall(f, ADDON)
    return ok and kb or nil
  end

  local cpuInfo = {}
  local function ProfilerMetric(fn, a, b)
    local ok, v
    if b ~= nil then ok, v = pcall(fn, a, b) else ok, v = pcall(fn, a) end
    return ok and v or nil
  end

  -- Fills and returns one reused table (no garbage per tick)
  local function GetCPU()
    local P = C_AddOnProfiler
    local M = Enum and Enum.AddOnProfilerMetric
    if P and P.GetAddOnMetric and M then
      local on = true
      if P.IsEnabled then on = ProfilerMetric(P.IsEnabled) end
      if on then
        cpuInfo.source = "profiler"
        cpuInfo.recent = M.RecentAverageTime and ProfilerMetric(P.GetAddOnMetric, ADDON, M.RecentAverageTime)
        cpuInfo.session = M.SessionAverageTime and ProfilerMetric(P.GetAddOnMetric, ADDON, M.SessionAverageTime)
        cpuInfo.peak = M.PeakTime and ProfilerMetric(P.GetAddOnMetric, ADDON, M.PeakTime)
        cpuInfo.allRecent = P.GetOverallMetric and M.RecentAverageTime and ProfilerMetric(P.GetOverallMetric, M.RecentAverageTime)
        cpuInfo.total = nil
        return cpuInfo
      end
    end
    if GetCVar and GetCVar("scriptProfile") == "1" and GetAddOnCPUUsage then
      if UpdateAddOnCPUUsage then UpdateAddOnCPUUsage() end
      cpuInfo.source, cpuInfo.total = "scriptProfile", GetAddOnCPUUsage(ADDON)
      cpuInfo.recent, cpuInfo.session, cpuInfo.peak, cpuInfo.allRecent = nil, nil, nil, nil
      return cpuInfo
    end
    return nil
  end

  local function Graded(v, good, ok, fmt)
    local c = (v < good and "ff40ff40") or (v < ok and "ffffd100") or "ffff5050"
    return "|c" .. c .. string.format(fmt, v) .. "|r"
  end

  local perf = { mem = nil, memAt = -100, cpu = nil }

  local perfParts, perfLast = {}, nil
  local function UpdatePerfText()
    local now = GetTime()
    -- UpdateAddOnMemoryUsage walks every add-on's memory, so it's sampled sparingly
    if now - perf.memAt >= 30 and not (InCombatLockdown and InCombatLockdown()) then
      perf.mem, perf.memAt = GetMemoryKB(), now
    end
    perf.cpu = GetCPU()
    local parts = perfParts
    wipe(parts)
    local cpu = perf.cpu
    if cpu and cpu.recent then
      parts[#parts + 1] = "|cff8a8d96CPU|r " .. Graded(cpu.recent, 0.1, 0.5, "%.3f") .. " ms/frame"
    elseif cpu and cpu.total then
      parts[#parts + 1] = "|cff8a8d96CPU|r " .. string.format("%.0f ms total", cpu.total)
    else
      parts[#parts + 1] = "|cff8a8d96CPU|r |cff808080n/a|r"
    end
    if perf.mem then
      local mem = perf.mem >= 1024 and string.format("%.2f MB", perf.mem / 1024) or string.format("%.0f KB", perf.mem)
      local mb = perf.mem / 1024
      local col = (mb < 2 and "ff40ff40") or (mb < 8 and "ffffd100") or "ffff5050"
      parts[#parts + 1] = "|cff8a8d96MEM|r |c" .. col .. mem .. "|r"
    end
    if ns.perf.redraw then
      parts[#parts + 1] = "|cff8a8d96DRAW|r " .. Graded(ns.perf.redraw, 8, 25, "%.1f") .. " ms"
    end
    local text = table.concat(parts, "   ")
    if text ~= perfLast then perfLast = text; frame.perfText:SetText(text) end
  end

  local function ShowPerfTooltip(self)
    UpdatePerfText()
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Auctionator Price History: performance", 1, 1, 1)
    local cpu = perf.cpu
    if cpu and cpu.source == "profiler" then
      if cpu.recent then GameTooltip:AddDoubleLine("CPU, recent avg", string.format("%.3f ms/frame", cpu.recent), 0.8, 0.8, 0.8, 1, 1, 1) end
      if cpu.session then GameTooltip:AddDoubleLine("CPU, session avg", string.format("%.3f ms/frame", cpu.session), 0.8, 0.8, 0.8, 1, 1, 1) end
      if cpu.peak then GameTooltip:AddDoubleLine("CPU, peak frame", string.format("%.2f ms", cpu.peak), 0.8, 0.8, 0.8, 1, 1, 1) end
      if cpu.recent and cpu.allRecent and cpu.allRecent > 0 then
        GameTooltip:AddDoubleLine("Share of all add-ons", string.format("%.1f%%", cpu.recent / cpu.allRecent * 100), 0.8, 0.8, 0.8, 1, 1, 1)
      end
    elseif cpu and cpu.source == "scriptProfile" then
      GameTooltip:AddDoubleLine("CPU since load", string.format("%.0f ms", cpu.total or 0), 0.8, 0.8, 0.8, 1, 1, 1)
    else
      GameTooltip:AddLine("This client doesn't expose per-add-on CPU numbers.", 0.7, 0.7, 0.7, true)
    end
    if perf.mem then GameTooltip:AddDoubleLine("Memory", string.format("%.0f KB", perf.mem), 0.8, 0.8, 0.8, 1, 1, 1) end
    if ns.perf.redraw then
      local names = { "Price Chart", "Profit", "Trade Deals" }
      GameTooltip:AddDoubleLine("Last redraw (" .. (names[ns.perf.redrawTab] or "?") .. ")",
        string.format("%.1f ms", ns.perf.redraw), 0.8, 0.8, 0.8, 1, 1, 1)
    end
    if ns.perf.arima then
      GameTooltip:AddDoubleLine("Last ARIMA fit", string.format("%.1f ms", ns.perf.arima), 0.8, 0.8, 0.8, 1, 1, 1)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Redraws and ARIMA fits only happen when you change item, range or tab, " ..
      "so the per-frame cost stays near zero while the window is idle.", 0.6, 0.6, 0.6, true)
    GameTooltip:AddLine("Memory includes temporary garbage the game hasn't cleaned up yet, so it climbs while " ..
      "you browse and drops when the game's garbage collector runs.", 0.6, 0.6, 0.6, true)
    GameTooltip:AddLine("Click to clean up now and see what the addon really uses (cleans every add-on; " ..
      "may cause a brief hitch).", 0.4, 0.8, 1, true)
    GameTooltip:Show()
  end

  function BuildPerfStrip()
    frame.perfText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.perfText:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 12, 9)
    frame.perfText:SetJustifyH("LEFT")
    local hit = CreateFrame("Frame", nil, frame)
    hit:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 8, 4)
    hit:SetSize(300, 20)
    hit:EnableMouse(true)
    hit:SetScript("OnEnter", ShowPerfTooltip)
    -- click: let the game collect garbage now, then report what this addon really keeps
    hit:SetScript("OnMouseUp", function(self)
      local before = GetMemoryKB()
      collectgarbage("collect")
      local after = GetMemoryKB()
      perf.mem, perf.memAt = after, GetTime()
      if before and after then
        print(string.format("|cffffd100Price History:|r memory %.0f KB -> %.0f KB after cleanup " ..
          "(%.0f KB was temporary garbage).", before, after, math.max(0, before - after)))
      end
      UpdatePerfText()
      ShowPerfTooltip(self)
    end)
    hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- one tick per second, only while the window is open
    local ticker
    local function Start()
      if ticker or not C_Timer or not C_Timer.NewTicker then return end
      UpdatePerfText()
      ticker = C_Timer.NewTicker(1, UpdatePerfText)
    end
    local function Stop()
      if ticker then ticker:Cancel(); ticker = nil end
    end
    frame:HookScript("OnShow", Start)
    frame:HookScript("OnHide", Stop)
    if not (C_Timer and C_Timer.NewTicker) then
      local elapsed = 1
      hit:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + (dt or 0)
        if elapsed >= 1 then elapsed = 0; UpdatePerfText() end
      end)
    end
    if frame:IsShown() then Start() end
  end
end

local BuildFrame
function ns.CreateFrame()
  if frame then return frame end
  EnsureDB()
  local ok, err = pcall(BuildFrame)
  if not ok then
    -- don't leave a half-built window behind; the next attempt starts clean
    if frame then frame:Hide() end
    frame = nil
    error(err, 0)
  end
  return frame
end

function BuildFrame()

  -- Use the game's own window templates so the frame matches the auction house
  -- (and whatever skin the client uses). Fall back step by step if one is missing.
  local f
  for _, tpl in ipairs({ "ButtonFrameTemplate", "PortraitFrameTemplate", "BasicFrameTemplateWithInset" }) do
    local ok, res = pcall(CreateFrame, "Frame", "AuctionatorPriceHistoryFrame", UIParent, tpl)
    if ok and res then f = res; break end
  end
  if not f then
    f = CreateFrame("Frame", "AuctionatorPriceHistoryFrame", UIParent)
    local bg = f:CreateTexture(nil, "BACKGROUND", nil, -8)
    bg:SetAllPoints()
    bg:SetColorTexture(0.05, 0.05, 0.07, 0.95)
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
  end
  frame = f

  frame:SetSize(FRAME_W, FRAME_H)
  -- same layer as the bags and other game windows, so whichever was clicked or dragged last is on top
  frame:SetFrameStrata("MEDIUM")
  frame:SetToplevel(true)
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  AddResizeGrip()
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    if dockedToAH then
      dockedToAH = false -- moved away from the AH for this visit
    else
      SavePosition()
    end
  end)
  tinsert(UISpecialFrames, frame:GetName())

  if frame.SetTitle then frame:SetTitle("Auctionator Price History")
  else
    local t = frame.TitleText or (frame.TitleContainer and frame.TitleContainer.TitleText)
    if not t then
      t = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      t:SetPoint("TOP", 0, -5)
    end
    t:SetText("Auctionator Price History")
  end
  if frame.Inset then
    frame.Inset:ClearAllPoints()
    frame.Inset:SetPoint("TOPLEFT", 4, -60)
    frame.Inset:SetPoint("BOTTOMRIGHT", -6, 28)
  end
  local hasPortrait = frame.SetPortraitToAsset or frame.portrait or (frame.PortraitContainer and frame.PortraitContainer.portrait)
  if not hasPortrait then
    frame.icon = frame:CreateTexture(nil, "ARTWORK")
    frame.icon:SetSize(32, 32)
    frame.icon:SetPoint("TOPLEFT", 24, -26)
  end
  SetPortrait(ns.ICON)

  frame.itemName = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  frame.itemName:SetPoint("TOPLEFT", 66, -34)
  frame.itemName:SetWidth(420)
  frame.itemName:SetJustifyH("LEFT")
  frame.itemName:SetText("No item selected")

  local input = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
  input:SetSize(200, 20)
  input:SetPoint("TOPRIGHT", -16, -32)
  input:SetAutoFocus(false)
  input:SetScript("OnEnterPressed", function(self)
    local t = strtrim(self:GetText() or "")
    self:SetText(""); self:ClearFocus()
    if t ~= "" then SetItem(t) end
  end)
  input:SetScript("OnEscapePressed", input.ClearFocus)
  local hint = input:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  hint:SetPoint("RIGHT", input, "LEFT", -10, 0)
  hint:SetText("Item / shift-click:")

  local function OnInsertLink(link)
    if input:HasFocus() and type(link) == "string" and link:find("item:") then
      input:SetText(""); input:ClearFocus()
      SetItem(link)
    end
  end
  if type(ChatEdit_InsertLink) == "function" then hooksecurefunc("ChatEdit_InsertLink", OnInsertLink) end
  if ChatFrameUtil and type(ChatFrameUtil.InsertLink) == "function" then
    hooksecurefunc(ChatFrameUtil, "InsertLink", OnInsertLink)
  end

  local function OnDrop()
    local kind, _, link = GetCursorInfo()
    if kind == "item" and link then ClearCursor(); SetItem(link) end
  end
  frame:SetScript("OnReceiveDrag", OnDrop)
  frame:SetScript("OnMouseUp", function() if GetCursorInfo() then OnDrop() end end)

  frame.empty = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  frame.empty:SetPoint("CENTER", 0, -10)
  frame.empty:SetJustifyH("CENTER")

  -- Pages
  pages = {}
  for i = 1, 3 do
    local p = CreateFrame("Frame", nil, frame)
    p:SetAllPoints()
    p:Hide()
    pages[i] = p
  end
  BuildChartPage(pages[1])
  -- the other tabs are built the first time you open them
  pages[2].build, pages[3].build = BuildTrackerPage, BuildDealsPage
  plot:SetScript("OnReceiveDrag", OnDrop)

  -- Tabs under the window, like the auction house's Buy/Sell/Auctions tabs
  frame.Tabs = {}
  local names = { "Price Chart", "Profit", "Trade Deals" }
  for i, name in ipairs(names) do
    local ok, tab = pcall(CreateFrame, "Button", "AuctionatorPriceHistoryFrameTab" .. i, frame, "PanelTabButtonTemplate")
    if not ok or not tab then
      tab = CreateFrame("Button", "AuctionatorPriceHistoryFrameTab" .. i, frame, "UIPanelButtonTemplate")
      tab:SetSize(110, 22)
    end
    tab:SetID(i)
    tab:SetText(name)
    if PanelTemplates_TabResize then pcall(PanelTemplates_TabResize, tab, 0) end
    if i == 1 then tab:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 12, 2)
    else tab:SetPoint("LEFT", frame.Tabs[i - 1], "RIGHT", 3, 0) end
    tab:SetScript("OnClick", function()
      if PlaySound and SOUNDKIT then PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB) end
      SelectTab(i)
    end)
    frame.Tabs[i] = tab
  end
  if PanelTemplates_SetNumTabs then pcall(PanelTemplates_SetNumTabs, frame, #names) end

  -- Footer controls
  local refresh = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
  refresh:SetSize(70, 20)
  refresh:SetPoint("BOTTOMRIGHT", -8, 4)
  refresh:SetText("Refresh")
  refresh:SetScript("OnClick", function()
    ns.ClearCache()
    if state.link then SetItem(state.link, state.extraKeys) else Refresh() end
  end)
  local optionsBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
  optionsBtn:SetSize(70, 20)
  optionsBtn:SetPoint("RIGHT", refresh, "LEFT", -4, 0)
  optionsBtn:SetText("Options")
  local pop
  optionsBtn:SetScript("OnClick", function()
    pop = pop or BuildOptionsPopup(optionsBtn) -- built on first use
    pop:SetShown(not pop:IsShown())
  end)
  local follow = MakeCheck("Follow AH", "follow",
    "Show whatever item you're looking at in Auctionator or the auction house.")
  follow:SetPoint("RIGHT", optionsBtn, "LEFT", -72, 0)
  local tips = MakeCheck("Tooltips", "tooltip",
    "Add price lines (7 days ago, trend, forecast, your last buy) to item tooltips. More choices under Options.")
  tips:SetPoint("RIGHT", follow, "LEFT", -66, 0)
  tips:HookScript("OnClick", function() OptionsChanged() end)
  frame.tooltipCheck = tips

  frame:SetScript("OnHide", function() GameTooltip:Hide() end)
  BuildPerfStrip()
  frame:Hide()
  PlaceFrame()
  SelectTab(db.tab or 1)
end

local function ShowFrame(link)
  EnsureDB()
  local ok = xpcall(function()
    ns.CreateFrame()
    frame:Show()
    frame:Raise()
    if link then SetItem(link) else Refresh() end
  end, Report)
  if ok and not (frame and frame:IsVisible()) then
    print("|cffffd100Price History:|r window was created but isn't visible. Try /aph reset")
  end
end

local function HoveredItemLink()
  for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
    if tt and tt:IsShown() then
      local link
      if TooltipUtil and TooltipUtil.GetDisplayedItem then
        local _; _, link = TooltipUtil.GetDisplayedItem(tt)
      elseif tt.GetItem then
        local _; _, link = tt:GetItem()
      end
      if link then return link end
    end
  end
end

function AuctionatorPriceHistory_ShowHovered()
  local link = HoveredItemLink()
  if link then ShowFrame(link)
  elseif frame and frame:IsShown() then frame:Hide()
  else ShowFrame() end
end

---------------------------------------------------------------------------
-- Following the item you're viewing in the AH / Auctionator
---------------------------------------------------------------------------
-- AH searches fire several events per search (and Auctionator can fire many in a row).
-- Requests are coalesced: only the latest one is acted on, once, after a short pause.
local pending = { link = nil, extra = nil, scheduled = false, recheck = false }

local function RecheckData()
  pending.recheck = false
  if not frame or not frame:IsShown() or not state.key then return end
  if ns.HistorySignature(state.key) ~= state.sig then
    SetItem(state.link, state.extraKeys) -- Auctionator stored a new price: reload once
  end
end

local function ApplyPending()
  pending.scheduled = false
  local link, extra = pending.link, pending.extra
  pending.link = nil
  if not link or not frame or not frame:IsShown() then return end
  if link ~= state.link then SetItem(link, extra) end
  state.sig = state.key and ns.HistorySignature(state.key)
  -- Auctionator records the price from this search a moment later; check once
  if not pending.recheck then
    pending.recheck = true
    C_Timer.After(1.5, RecheckData)
  end
end

local function FollowLink(link, extraKeys)
  if not db or not db.follow or not frame or not frame:IsShown() or not link then return end
  pending.link, pending.extra = link, extraKeys
  if not pending.scheduled then
    pending.scheduled = true
    C_Timer.After(0.2, ApplyPending)
  end
end

local function FollowItemID(itemID, itemLevel)
  if not db or not db.follow or not frame or not frame:IsShown() or not itemID then return end
  if itemID == ns.ItemIDFromLink(state.link or "") and not pending.link then
    -- same item already shown: just make sure fresh prices get picked up
    if not pending.recheck then
      state.sig = state.key and ns.HistorySignature(state.key)
      pending.recheck = true
      C_Timer.After(1.5, RecheckData)
    end
    return
  end
  local extra = itemLevel and itemLevel > 0 and { "g:" .. itemID .. ":" .. itemLevel } or nil
  if Item and Item.CreateFromItemID then
    local it = Item:CreateFromItemID(itemID)
    if it:IsItemEmpty() then return end
    it:ContinueOnItemLoad(function() FollowLink(it:GetItemLink(), extra) end)
  else
    local _, link = GetItemInfo(itemID)
    FollowLink(link, extra)
  end
end

local busHooked = false
local function HookAuctionatorBus()
  if busHooked then return end
  local A = Auctionator
  if not (A and A.EventBus and A.EventBus.Register) then return end
  local evs = {}
  if A.Selling and A.Selling.Events then
    for _, name in ipairs({ "BagItemClicked", "BagItemRequest" }) do
      if A.Selling.Events[name] then evs[#evs + 1] = A.Selling.Events[name] end
    end
  end
  if #evs == 0 then return end
  local listener = {}
  function listener:ReceiveEvent(_, data)
    local link = type(data) == "table" and (data.itemLink or data.link) or (type(data) == "string" and data)
    if link and link:find("item:") then FollowLink(link) end
  end
  busHooked = pcall(A.EventBus.Register, A.EventBus, listener, evs) and true or false
end

---------------------------------------------------------------------------
-- Purchase tracking: records your own AH buyouts from now on.
-- Commodities: StartCommoditiesPurchase -> COMMODITY_PRICE_UPDATED (total cost)
--   -> ConfirmCommoditiesPurchase -> COMMODITY_PURCHASE_SUCCEEDED.
-- Single auctions: PlaceBid at the buyout price -> AUCTION_HOUSE_PURCHASE_COMPLETED.
-- Nothing is saved unless the game confirms the purchase went through.
---------------------------------------------------------------------------
local MAX_BUYS_PER_ITEM = 20
local buying = { commodity = nil, auctions = {}, lastItemKey = nil }

local function RecordPurchase(itemID, unit, qty)
  itemID = tonumber(itemID)
  if not db or not itemID or not unit or unit <= 0 then return end
  db.purchases = db.purchases or {}
  local key = tostring(itemID)
  local list = db.purchases[key]
  if not list then list = {}; db.purchases[key] = list end
  list[#list + 1] = { t = time(), u = math.floor(unit + 0.5), q = qty or 1, c = UnitName and UnitName("player") or nil }
  while #list > MAX_BUYS_PER_ITEM do table.remove(list, 1) end
  local name = GetItemInfo(itemID)
  LedgerAdd("buys", { time(), itemID, qty or 1, math.floor(unit * (qty or 1) + 0.5) }, name)
  if frame and frame:IsShown() and ns.ItemIDFromLink(state.link or "") == itemID then Refresh() end
end

-- cost of buying `qty` from the cheapest commodity listings (fallback if no price event was seen)
local function CommodityCost(itemID, qty)
  local AH = C_AuctionHouse
  if not (AH and AH.GetNumCommoditySearchResults and AH.GetCommoditySearchResultInfo) then return nil end
  local ok, n = pcall(AH.GetNumCommoditySearchResults, itemID)
  if not ok or not n then return nil end
  local left, total = qty, 0
  for i = 1, n do
    local ok2, r = pcall(AH.GetCommoditySearchResultInfo, itemID, i)
    if not ok2 or not r then break end
    local take = math.min(left, r.quantity or 0)
    total, left = total + take * (r.unitPrice or 0), left - take
    if left <= 0 then return total end
  end
  return nil
end

local function FindAuction(auctionID)
  local AH, key = C_AuctionHouse, buying.lastItemKey
  if not (key and AH and AH.GetNumItemSearchResults and AH.GetItemSearchResultInfo) then return nil end
  local ok, n = pcall(AH.GetNumItemSearchResults, key)
  if not ok or not n then return nil end
  for i = 1, n do
    local ok2, info = pcall(AH.GetItemSearchResultInfo, key, i)
    if ok2 and info and info.auctionID == auctionID then return info end
  end
  return nil
end

-- Listing deposits: computed when you post, recorded once the game confirms the auction exists.
local posting = {}

local function ItemFromLocation(loc)
  local id, name
  if loc and C_Item then
    if C_Item.GetItemID then local ok, v = pcall(C_Item.GetItemID, loc); if ok then id = v end end
    if C_Item.GetItemName then local ok, v = pcall(C_Item.GetItemName, loc); if ok then name = v end end
  end
  return id, name
end

local function OnPost(isCommodity, loc, duration, quantity)
  local AH = C_AuctionHouse
  local id, name = ItemFromLocation(loc)
  if not id then return end
  local dep
  if isCommodity and AH.CalculateCommodityDeposit then
    local ok, v = pcall(AH.CalculateCommodityDeposit, id, duration, quantity); dep = ok and v or nil
  elseif AH.CalculateItemDeposit then
    local ok, v = pcall(AH.CalculateItemDeposit, loc, duration, quantity); dep = ok and v or nil
  end
  posting[#posting + 1] = { id = id, name = name, q = quantity or 1, dep = dep or 0, t = GetTime() }
end

local function OnAuctionCreated()
  local now = GetTime()
  while posting[1] and now - posting[1].t > 120 do table.remove(posting, 1) end -- abandoned posts
  local p = table.remove(posting, 1)
  if p then LedgerAdd("posts", { time(), p.id, p.q, p.dep }, p.name) end
end

-- Sales: read from the "Auction successful" invoice at the moment you collect the gold,
-- so each sale is counted exactly once (gold can only be taken once).
local recentTakes = {}
local function NameToID(name)
  local L = Ledger()
  for id, n in pairs(L.names) do if n == name then return id end end
  local _, link = GetItemInfo(name)
  return link and ns.ItemIDFromLink(link)
end

local function OnTakeMail(index)
  if not index or not GetInboxInvoiceInfo then return end
  local invoiceType, itemName, _, bid, _, deposit, consignment, _, _, _, count = GetInboxInvoiceInfo(index)
  if invoiceType ~= "seller" or not itemName then return end
  local _, _, _, subject, money, _, daysLeft = GetInboxHeaderInfo(index)
  if not money or money <= 0 then return end
  local key = table.concat({ index, subject or "", money, math.floor((daysLeft or 0) * 1440) }, "|")
  local now = GetTime()
  if recentTakes[key] and now - recentTakes[key] < 5 then return end -- double-click guard
  recentTakes[key] = now
  local arrived = time() - math.max(0, 30 - (daysLeft or 30)) * 86400
  local id = NameToID(itemName)
  LedgerAdd("sales", { math.floor(arrived), id or 0, count or 1, bid or 0, consignment or 0, deposit or 0 },
    nil)
  if not id then Ledger().names[0] = "Unknown items" end
  if frame and frame:IsShown() and db.tab == 2 then Refresh() end
end

local mailHooked = false
local function HookMail()
  if mailHooked then return end
  mailHooked = true
  if TakeInboxMoney then hooksecurefunc("TakeInboxMoney", OnTakeMail) end
  if AutoLootMailItem then hooksecurefunc("AutoLootMailItem", OnTakeMail) end
end

-- Live price from the search results the AH just returned
local function CaptureLiveCommodity(itemID)
  local AH = C_AuctionHouse
  if not (itemID and AH and AH.GetNumCommoditySearchResults) then return false end
  local ok, n = pcall(AH.GetNumCommoditySearchResults, itemID)
  if not ok or not n then return false end
  if n == 0 then return ClearLive(itemID) end
  local k = itemID .. ":" .. n
  if k == buying.lastLiveKey and GetTime() - (buying.lastLiveAt or 0) < 2 then return false end
  buying.lastLiveKey, buying.lastLiveAt = k, GetTime()
  local best
  for i = 1, math.min(n, 3) do
    local ok2, r = pcall(AH.GetCommoditySearchResultInfo, itemID, i)
    -- skip rows that belong to another item (results left over from an earlier search)
    if ok2 and r and r.unitPrice and (r.itemID == nil or r.itemID == itemID)
       and (not best or r.unitPrice < best) then best = r.unitPrice end
  end
  if not best then return ClearLive(itemID) end
  return SetLive(itemID, best)
end

local function CaptureLiveItem(itemKey)
  local AH = C_AuctionHouse
  if not (itemKey and itemKey.itemID and AH and AH.GetNumItemSearchResults) then return false end
  local ok, n = pcall(AH.GetNumItemSearchResults, itemKey)
  if not ok or not n then return false end
  if n == 0 then return ClearLive(itemKey.itemID) end
  local best, bestQ, low, lowQ
  local k = itemKey.itemID .. ":" .. (itemKey.itemLevel or 0) .. ":" .. n
  if k == buying.lastLiveKey and GetTime() - (buying.lastLiveAt or 0) < 2 then return false end
  buying.lastLiveKey, buying.lastLiveAt = k, GetTime()
  buying.liveKey = itemKey -- for /aph live
  -- results come back cheapest first, so the first few listings are enough.
  -- buyoutAmount is for the whole listing, so stacks are divided down to a price per item
  -- (the same unit Auctionator's scan history uses).
  local maxStack = MaxStack(itemKey.itemID)
  for i = 1, math.min(n, 10) do
    local ok2, r = pcall(AH.GetItemSearchResultInfo, itemKey, i)
    local rid = r and r.itemKey and r.itemKey.itemID
    if ok2 and r and r.buyoutAmount and r.buyoutAmount > 0 and (rid == nil or rid == itemKey.itemID) then
      local q = math.max(r.quantity or 1, 1)
      -- a quantity the item can't stack to isn't a stack count: price the listing as one item
      if maxStack and q > maxStack then q = 1 end
      local each = r.buyoutAmount / q
      if not best or each < best then best, bestQ = each, q end
      if not low or r.buyoutAmount < low then low, lowQ = r.buyoutAmount, q end
    end
  end
  if not best then return ClearLive(itemKey.itemID) end
  best = math.floor(best + 0.5)
  if bestQ == 1 and low == best then low, lowQ = nil, nil end -- same listing: nothing extra to say
  return SetLive(itemKey.itemID, best, bestQ, low, lowQ)
end

local liveRedrawPending = false
local function LiveChanged(itemID)
  if liveRedrawPending or not frame or not frame:IsShown() then return end
  if itemID ~= ns.ItemIDFromLink(state.link or "") and db.tab ~= 2 then return end
  liveRedrawPending = true
  C_Timer.After(0.3, function() liveRedrawPending = false; Refresh() end)
end

local purchaseHooked = false
local function HookPurchases()
  local AH = C_AuctionHouse
  if purchaseHooked or not AH then return end
  purchaseHooked = true
  if AH.StartCommoditiesPurchase then
    hooksecurefunc(AH, "StartCommoditiesPurchase", function(itemID, quantity)
      buying.commodity = { itemID = itemID, qty = quantity }
    end)
  end
  if AH.ConfirmCommoditiesPurchase then
    hooksecurefunc(AH, "ConfirmCommoditiesPurchase", function(itemID, quantity)
      local c = buying.commodity
      if not c or c.itemID ~= itemID then c = { itemID = itemID }; buying.commodity = c end
      c.qty = quantity or c.qty
      if not c.total and c.qty then c.total = CommodityCost(itemID, c.qty) end
      c.confirmed = true
    end)
  end
  if AH.PostCommodity then
    hooksecurefunc(AH, "PostCommodity", function(loc, duration, quantity) OnPost(true, loc, duration, quantity) end)
  end
  if AH.PostItem then
    hooksecurefunc(AH, "PostItem", function(loc, duration, quantity) OnPost(false, loc, duration, quantity) end)
  end
  for _, fn in ipairs({ "ConfirmPostCommodity", "ConfirmPostItem" }) do
    if AH[fn] then -- a confirmation dialog can delay the post; keep the pending entry fresh
      hooksecurefunc(AH, fn, function() local last = posting[#posting]; if last then last.t = GetTime() end end)
    end
  end
  if AH.PlaceBid then
    hooksecurefunc(AH, "PlaceBid", function(auctionID, bidAmount)
      local info = FindAuction(auctionID)
      if info and info.buyoutAmount and bidAmount < info.buyoutAmount then return end -- a bid, not a buyout
      local itemID = (info and info.itemKey and info.itemKey.itemID) or (buying.lastItemKey and buying.lastItemKey.itemID)
      if not itemID then return end
      local qty = (info and info.quantity) or 1
      buying.auctions[auctionID] = { itemID = itemID, unit = bidAmount / math.max(qty, 1), qty = qty, t = GetTime() }
    end)
  end
end

local function OnPurchaseEvent(event, arg1, arg2)
  if event == "COMMODITY_PRICE_UPDATED" then
    local c = buying.commodity
    if c then c.total = arg2 or (arg1 and c.qty and arg1 * c.qty) or c.total end
  elseif event == "COMMODITY_PURCHASE_SUCCEEDED" then
    local c = buying.commodity
    if c and c.total and c.qty and c.qty > 0 then RecordPurchase(c.itemID, c.total / c.qty, c.qty) end
    buying.commodity = nil
  elseif event == "COMMODITY_PURCHASE_FAILED" then
    buying.commodity = nil
  elseif event == "AUCTION_HOUSE_PURCHASE_COMPLETED" then
    local a = buying.auctions[arg1]
    if a then RecordPurchase(a.itemID, a.unit, a.qty); buying.auctions[arg1] = nil end
    local now = GetTime()
    for id, p in pairs(buying.auctions) do
      if now - p.t > 300 then buying.auctions[id] = nil end -- forget stale attempts
    end
  end
end

---------------------------------------------------------------------------
-- Tooltip lines
---------------------------------------------------------------------------
local buyLineCache = setmetatable({}, { __mode = "k" })

local function AddTooltipLines(tt, link, needShow)
  if not db or not db.tooltip or not link then return end
  if db.tooltipShift and not IsShiftKeyDown() then return end
  local buys = db.tooltipBuys and GetBuys(link, true)
  if buys then
    local b = buys[#buys]
    local line = buyLineCache[b]
    if not line then
      line = ns.MoneyTag(b.u) .. (b.q and b.q > 1 and (" x" .. b.q) or "") .. "  |cff999999" .. date("%b %d", b.t) .. "|r"
      buyLineCache[b] = line
    end
    tt:AddDoubleLine("Your last buy", line, COL.buy[1], COL.buy[2], COL.buy[3])
  end
  if not ns.AuctionatorReady() then
    if buys and needShow then tt:Show() end
    return
  end
  local ok, s = pcall(ns.TooltipSummary, link, InCombatLockdown and InCombatLockdown())
  if not ok or not s then
    if buys and needShow then tt:Show() end
    return
  end
  if s.weekAgo then
    local liveP = LivePrice(ns.ItemIDFromLink(link))
    if liveP then
      tt:AddDoubleLine("Price 7 days ago", ns.Money(s.weekAgo) .. "  " .. ns.Pct((liveP - s.weekAgo) / s.weekAgo) ..
        " |cff40ff40vs live|r", 0.6, 0.8, 1)
    else
      s.line1 = s.line1 or (ns.Money(s.weekAgo) .. "  " .. ns.Pct(s.weekChange))
      tt:AddDoubleLine("Price 7 days ago", s.line1, 0.6, 0.8, 1)
    end
  end
  if s.trendLabel then
    s.line2 = s.line2 or (TrendColor(s.trendLabel) .. s.trendLabel .. "|r " .. ns.Pct(s.weeklyPct) .. "/wk")
    s.line3 = s.line3 or ns.Money(s.forecast)
    tt:AddDoubleLine("30d trend", s.line2, 0.6, 0.8, 1)
    tt:AddDoubleLine("Forecast +7d", s.line3, 0.6, 0.8, 1)
  end
  if needShow then tt:Show() end
end

local function HookTooltips()
  if TooltipDataProcessor and Enum and Enum.TooltipDataType and TooltipDataProcessor.AddTooltipPostCall then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt)
      if tt ~= GameTooltip and tt ~= ItemRefTooltip then return end
      local link
      if TooltipUtil and TooltipUtil.GetDisplayedItem then
        local _; _, link = TooltipUtil.GetDisplayedItem(tt)
      elseif tt.GetItem then
        local _; _, link = tt:GetItem()
      end
      AddTooltipLines(tt, link)
    end)
  else
    for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
      tt:HookScript("OnTooltipSetItem", function(self)
        local _, link = self:GetItem()
        AddTooltipLines(self, link, true)
      end)
    end
  end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
BINDING_HEADER_AUCTIONATORPRICEHISTORY = "Auctionator Price History"
BINDING_NAME_AUCTIONATORPRICEHISTORY_SHOW = "Show price history (hovered item)"

local autoOpened = false
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
-- rare events: always on (purchases and new auctions must never be missed)
for _, e in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED",
                     "COMMODITY_PRICE_UPDATED", "COMMODITY_PURCHASE_SUCCEEDED", "COMMODITY_PURCHASE_FAILED",
                     "AUCTION_HOUSE_PURCHASE_COMPLETED", "AUCTION_HOUSE_AUCTION_CREATED" }) do
  pcall(ev.RegisterEvent, ev, e) -- some events only exist on some clients
end
-- frequent events (they fire thousands of times during scans): only while the AH is open
local AH_BUSY_EVENTS = { "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED",
                         "REPLICATE_ITEM_LIST_UPDATE" }
local function SetAHListening(on)
  for _, e in ipairs(AH_BUSY_EVENTS) do
    if on then pcall(ev.RegisterEvent, ev, e) else pcall(ev.UnregisterEvent, ev, e) end
  end
end

local function OnAHShow()
  HookAuctionatorBus()
  HookPurchases()
  if not db.autoOpen then
    if frame and frame:IsShown() and db.dock then PlaceFrame() end
    return
  end
  ns.CreateFrame()
  PlaceFrame()
  if not frame:IsShown() then
    autoOpened = true
    frame:Show()
    Refresh()
  end
end

ev:SetScript("OnEvent", function(self, event, arg1, arg2)
  if event == "ADDON_LOADED" then
    if arg1 ~= ADDON then return end
    EnsureDB()
    local ok, err = pcall(HookTooltips)
    if not ok then Report(err) end
    self:UnregisterEvent("ADDON_LOADED")
  elseif event == "PLAYER_LOGIN" then
    EnsureDB()
    pcall(HookPurchases)
    pcall(HookMail)
    pcall(Ledger) -- set up the ledger (and import earlier purchases) once
    if ns.BuildSettingsPanel then
      local okS, errS = pcall(ns.BuildSettingsPanel)
      if not okS then Report("settings page: " .. tostring(errS)) end
    end
    local ok, err = pcall(UpdateLaunchers)
    if not ok then Report(err) end
    local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local version = getMeta and getMeta(ADDON, "Version")
    print("|cffffd100Auctionator Price History|r " .. (version and ("v" .. version .. " ") or "") .. "loaded" ..
      (ns.AuctionatorReady() and "" or " |cffff5050(Auctionator data not found)|r") .. ". Type /aph to open.")
  elseif event == "AUCTION_HOUSE_SHOW" then
    SetAHListening(true)
    -- let Blizzard build/show the AH frame first
    C_Timer.After(0.05, function() xpcall(OnAHShow, Report) end)
  elseif event == "AUCTION_HOUSE_CLOSED" then
    SetAHListening(false)
    if frame then
      if autoOpened then frame:Hide() end
      if dockedToAH then PlaceFrame(true) end
    end
    autoOpened = false
  elseif event == "REPLICATE_ITEM_LIST_UPDATE" then
    local ok, err = pcall(OnReplicateUpdate)
    if not ok then Report(err) end
  elseif event == "AUCTION_HOUSE_AUCTION_CREATED" then
    local ok, err = pcall(OnAuctionCreated)
    if not ok then Report(err) end
  elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
    if CaptureLiveCommodity(arg1) then LiveChanged(arg1) end
    FollowItemID(arg1)
  elseif event == "COMMODITY_PRICE_UPDATED" or event == "COMMODITY_PURCHASE_SUCCEEDED"
      or event == "COMMODITY_PURCHASE_FAILED" or event == "AUCTION_HOUSE_PURCHASE_COMPLETED" then
    local ok, err = pcall(OnPurchaseEvent, event, arg1, arg2)
    if not ok then Report(err) end
  elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
    if type(arg1) == "table" then
      buying.lastItemKey = arg1
      if CaptureLiveItem(arg1) then LiveChanged(arg1.itemID) end
    end
    if type(arg1) == "table" and (arg1.battlePetSpeciesID or 0) == 0 then
      FollowItemID(arg1.itemID, arg1.itemLevel)
    end
  end
end)

---------------------------------------------------------------------------
-- Launchers: add-on compartment (minimap add-on menu) or a minimap button
---------------------------------------------------------------------------
function AuctionatorPriceHistory_Toggle()
  if frame and frame:IsShown() then frame:Hide() else ShowFrame() end
end

function AuctionatorPriceHistory_OnCompartmentClick()
  AuctionatorPriceHistory_Toggle()
end

function AuctionatorPriceHistory_OnCompartmentEnter(_, menuButton)
  GameTooltip:SetOwner(type(menuButton) == "table" and menuButton or UIParent, "ANCHOR_LEFT")
  GameTooltip:AddLine("Auctionator Price History", 1, 1, 1)
  GameTooltip:AddLine("Click to open or close the price chart.", 0.8, 0.8, 0.8)
  GameTooltip:Show()
end

function AuctionatorPriceHistory_OnCompartmentLeave()
  GameTooltip:Hide()
end

local minimapButton
local function PlaceMinimapButton()
  local a = math.rad(db.minimapAngle or 200)
  local r = (Minimap:GetWidth() / 2) + 6
  minimapButton:ClearAllPoints()
  minimapButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

local function CreateMinimapButton()
  if minimapButton or not Minimap then return end
  local b = CreateFrame("Button", "AuctionatorPriceHistoryMinimapButton", Minimap)
  b:SetSize(31, 31)
  b:SetFrameStrata("MEDIUM")
  b:SetFrameLevel(8)
  b:RegisterForClicks("AnyUp")
  b:RegisterForDrag("LeftButton")
  local icon = b:CreateTexture(nil, "ARTWORK")
  icon:SetSize(20, 20)
  icon:SetPoint("CENTER")
  icon:SetTexture(ns.ICON)
  local border = b:CreateTexture(nil, "OVERLAY")
  border:SetSize(53, 53)
  border:SetPoint("TOPLEFT")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  b:SetScript("OnClick", AuctionatorPriceHistory_Toggle)
  b:SetScript("OnEnter", function(self) AuctionatorPriceHistory_OnCompartmentEnter(nil, self) end)
  b:SetScript("OnLeave", GameTooltip_Hide or function() GameTooltip:Hide() end)
  b:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
      local mx, my = Minimap:GetCenter()
      local cx, cy = GetCursorPosition()
      local sc = Minimap:GetEffectiveScale()
      db.minimapAngle = math.deg(math.atan2(cy / sc - my, cx / sc - mx))
      PlaceMinimapButton()
    end)
  end)
  b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  minimapButton = b
  PlaceMinimapButton()
end

function UpdateLaunchers()
  -- Clients with the add-on compartment list us there via the .toc; elsewhere
  -- (or if the player asks) show a classic minimap button.
  local wantButton = db.minimapButton
  if wantButton == nil then wantButton = not AddonCompartmentFrame end
  if wantButton then
    CreateMinimapButton()
    if minimapButton then minimapButton:Show() end
  elseif minimapButton then
    minimapButton:Hide()
  end
end

SLASH_AUCTIONATORPRICEHISTORY1 = "/aph"
SLASH_AUCTIONATORPRICEHISTORY2 = "/pricehistory"
SlashCmdList.AUCTIONATORPRICEHISTORY = function(msg)
  EnsureDB()
  msg = strtrim(msg or "")
  local cmd = msg:lower()
  local function Toggle(key, label)
    db[key] = not db[key]
    print("|cffffd100Price History:|r " .. label .. " " .. (db[key] and "on" or "off"))
  end
  if cmd == "reset" then
    db.pos, db.size = nil, 1
    if frame then PlaceFrame() end
    ShowFrame()
  elseif cmd == "live" then
    local AH = C_AuctionHouse
    local id = ns.ItemIDFromLink(state.link or "")
    if not (id and AH) then
      print("|cffffd100Price History:|r open an item in the window first.")
      return
    end
    local p, age, e = LivePrice(id)
    print(("|cffffd100Price History:|r item %d, max stack %s. Live price shown: %s"):format(id,
      tostring(MaxStack(id) or "?"), p and (ns.Money(p) .. (e.q and e.q > 1 and (" each from a stack of " .. e.q) or "") .. ", " .. AgeText(age)) or "none"))
    local nc = AH.GetNumCommoditySearchResults and AH.GetNumCommoditySearchResults(id) or 0
    if nc > 0 then
      print(("  commodity listings: %d (first 5)"):format(nc))
      for i = 1, math.min(nc, 5) do
        local r = AH.GetCommoditySearchResultInfo(id, i)
        if r then print(("  %d) %s each  qty %s  item %s"):format(i, ns.Money(r.unitPrice or 0), tostring(r.quantity), tostring(r.itemID))) end
      end
    end
    local key = buying.liveKey
    if key and key.itemID == id and AH.GetNumItemSearchResults then
      local n = AH.GetNumItemSearchResults(key) or 0
      print(("  item listings: %d (first 10)"):format(n))
      for i = 1, math.min(n, 10) do
        local r = AH.GetItemSearchResultInfo(key, i)
        if r then
          print(("  %d) buyout %s  qty %s  bid %s  item %s"):format(i,
            r.buyoutAmount and ns.Money(r.buyoutAmount) or "-", tostring(r.quantity),
            r.bidAmount and ns.Money(r.bidAmount) or "-", tostring(r.itemKey and r.itemKey.itemID)))
        end
      end
    elseif nc == 0 then
      print("  no search results for this item right now (search it in the auction house, then run this again)")
    end
  elseif cmd:match("^size") then
    local pct = tonumber(cmd:match("^size%s+(%d+)"))
    if pct then
      db.size = math.max(SIZE_MIN, math.min(SIZE_MAX, pct / 100))
      if frame then
        if not dockedToAH and frame:IsShown() then SavePosition() end
        PlaceFrame(not dockedToAH)
      end
      OptionsChanged()
    end
    print(("|cffffd100Price History:|r window size %d%% (/aph size 60-150)"):format(math.floor((db.size or 1) * 100 + 0.5)))
  elseif cmd == "tooltip" then Toggle("tooltip", "tooltip lines")
  elseif cmd == "options" or cmd == "config" then
    if Settings and Settings.OpenToCategory and ns.BuildSettingsPanel then
      ns.BuildSettingsPanel()
      local cat = ns.settingsCategory
      local id = cat and cat.GetID and cat:GetID()
      if not (id and pcall(Settings.OpenToCategory, id)) then pcall(Settings.OpenToCategory, "Auctionator Price History") end
    end
  elseif cmd == "buys" then
    local n = 0
    for _, list in pairs(db.purchases or {}) do n = n + #list end
    print("|cffffd100Price History:|r " .. n .. " recorded purchases. /aph buys clear to delete them.")
  elseif cmd == "buys clear" then
    db.purchases = {}
    print("|cffffd100Price History:|r purchase history cleared.")
    if frame and frame:IsShown() then Refresh() end
  elseif cmd == "auto" then Toggle("autoOpen", "open with auction house")
  elseif cmd == "follow" then Toggle("follow", "follow auction house item")
  elseif cmd == "dock" then
    Toggle("dock", "dock next to auction house")
    if frame then PlaceFrame() end
  elseif cmd == "minimap" then
    local current = db.minimapButton
    if current == nil then current = not AddonCompartmentFrame end
    db.minimapButton = not current
    UpdateLaunchers()
    print("|cffffd100Price History:|r minimap button " .. (db.minimapButton and "on" or "off"))
  elseif cmd == "help" then
    print("|cffffd100Price History:|r /aph [item] - open (no argument = hovered item)")
    print("  /aph options - settings.  /aph auto | follow | dock | tooltip | minimap - toggle options.")
    print("  /aph buys - purchase count (/aph buys clear to delete).  /aph size 60-150 - window size.  /aph reset - recenter and normal size.")
  elseif msg ~= "" then
    ShowFrame(msg)
  else
    AuctionatorPriceHistory_ShowHovered()
  end
end
