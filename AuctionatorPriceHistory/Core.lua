-- Auctionator Price History: data access + analysis
local ADDON, ns = ...
ns = ns or {}

ns.DAY = 86400
ns.ICON = "Interface\\AddOns\\AuctionatorPriceHistory\\Media\\Icon"
ns.perf = {}
ns.FORECAST_DAYS = 7

---------------------------------------------------------------------------
-- Time helpers (Auctionator stores history as "days since SCAN_DAY_0")
---------------------------------------------------------------------------
local fallbackDay0
function ns.ScanDay0()
  if Auctionator and Auctionator.Constants and Auctionator.Constants.SCAN_DAY_0 then
    return Auctionator.Constants.SCAN_DAY_0
  end
  fallbackDay0 = fallbackDay0 or time({ year = 2020, month = 1, day = 1, hour = 0 })
  return fallbackDay0
end

function ns.Today()
  return math.floor((time() - ns.ScanDay0()) / ns.DAY)
end

function ns.DayToTime(day)
  return ns.ScanDay0() + day * ns.DAY
end

-- Date style (set from the options): short = "Dec 28", long = with weekday and year
local DATE_STYLES = {
  mon = { short = "%b %d", day = "%a %b %d", long = "%A, %b %d %Y" },
  us  = { short = "%m/%d", day = "%a %m/%d", long = "%A, %m/%d/%Y" },
  eu  = { short = "%d/%m", day = "%a %d/%m", long = "%A, %d/%m/%Y" },
}
ns.dateStyle = DATE_STYLES.mon
function ns.SetDateStyle(key) ns.dateStyle = DATE_STYLES[key] or DATE_STYLES.mon end
-- kind: nil/"short", "day" or "long"
function ns.DateText(t, kind) return date(ns.dateStyle[kind or "short"], t) end
function ns.DayLabel(day, kind)
  return ns.DateText(ns.DayToTime(day) + 12 * 3600, kind)
end

---------------------------------------------------------------------------
-- Formatting
---------------------------------------------------------------------------
local G, S, C = "|cffffd700g|r", "|cffc7c7cfs|r", "|cffeda55fc|r"

local function Commas(n)
  if BreakUpLargeNumbers then return BreakUpLargeNumbers(n) end
  local s = tostring(n)
  local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
  return (out:gsub("^,", ""))
end

-- Money style (set from the options): full = "12g 40s", short = "12.4g", icons = coin pictures
local ICON_G = "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:1:0|t"
local ICON_S = "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:1:0|t"
local ICON_C = "|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:1:0|t"
local moneyStyle = "full"
function ns.SetMoneyStyle(key) moneyStyle = key end

local function Trim(x) return (x:gsub("0+$", ""):gsub("%.$", "")) end

function ns.Money(copper)
  if not copper then return "|cff808080-|r" end
  copper = math.floor(copper + 0.5)
  local g = math.floor(copper / 10000)
  local s = math.floor((copper % 10000) / 100)
  local c = copper % 100
  if moneyStyle == "short" then
    if g >= 100 then return Commas(g) .. G end
    if g > 0 then return Trim(string.format(g >= 10 and "%.1f" or "%.2f", copper / 10000)) .. G end
    if s > 0 then return Trim(string.format("%.1f", copper / 100)) .. S end
    return c .. C
  end
  local cg, cs, cc = G, S, C
  if moneyStyle == "icons" then cg, cs, cc = ICON_G, ICON_S, ICON_C end
  if g >= 100 then
    return Commas(g) .. cg
  elseif g > 0 then
    return string.format("%d%s %d%s", g, cg, s, cs)
  elseif s > 0 then
    return string.format("%d%s %d%s", s, cs, c, cc)
  end
  return string.format("%d%s", c, cc)
end

-- Value tags: compact but precise (4.66g, 12.4s)
function ns.MoneyTag(copper)
  copper = math.floor((copper or 0) + 0.5)
  if copper >= 1000000 then return Commas(math.floor(copper / 10000 + 0.5)) .. "g" end
  if copper >= 10000 then return string.format("%.2fg", copper / 10000) end
  if copper >= 100 then return string.format("%.1fs", copper / 100) end
  return copper .. "c"
end

-- Axis labels: plain text, no colour codes
function ns.MoneyShort(copper)
  copper = math.floor((copper or 0) + 0.5)
  if copper >= 10000 then
    local g = copper / 10000
    if g >= 1000 then return string.format("%.1fkg", g / 1000) end
    if g >= 100 then return string.format("%dg", math.floor(g + 0.5)) end
    local t = string.format(g >= 10 and "%.1f" or "%.2f", g):gsub("0+$", ""):gsub("%.$", "")
    return t .. "g"
  elseif copper >= 100 then
    return string.format("%.1fs", copper / 100)
  end
  return copper .. "c"
end

function ns.Pct(p, invertColor)
  if not p then return "|cff808080-|r" end
  local up = p >= 0
  local good = up
  if invertColor then good = not up end
  local color = (math.abs(p) < 0.005) and "ffcccccc" or (good and "ff40ff40" or "ffff5050")
  return string.format("|c%s%s%.1f%%|r", color, up and "+" or "", p * 100)
end

---------------------------------------------------------------------------
-- Reading Auctionator's database
---------------------------------------------------------------------------
function ns.AuctionatorReady()
  return Auctionator ~= nil and Auctionator.Database ~= nil
end

local function SortByDay(t)
  table.sort(t, function(a, b) return a.day < b.day end)
  return t
end

-- Preferred: Auctionator's own accessor (same data its "Price History" tab shows)
local function HistoryFromApi(db, key)
  if type(db.GetPriceHistory) ~= "function" then return nil end
  local ok, res = pcall(db.GetPriceHistory, db, key)
  if not ok or type(res) ~= "table" then return nil end
  local out = {}
  for _, e in ipairs(res) do
    local day = tonumber(e.rawDay)
    local low = tonumber(e.minSeen) or tonumber(e.maxSeen)
    if day and low and low > 0 then
      out[#out + 1] = { day = day, low = low, high = tonumber(e.maxSeen) or low, available = tonumber(e.available) }
    end
  end
  return SortByDay(out)
end

-- Reads Auctionator's saved table using its own keys (no temporary key strings or day sets)
local function HistoryFromRaw(entry)
  local out = {}
  if type(entry) ~= "table" then return out end
  local h, l, a = entry.h, entry.l, entry.a
  if type(h) ~= "table" then h = nil end
  if type(l) ~= "table" then l = nil end
  if type(a) ~= "table" then a = nil end
  local n = 0
  if h then
    for k, hv in pairs(h) do
      local day, high = tonumber(k), tonumber(hv)
      local low = (l and tonumber(l[k])) or high
      if day and low and low > 0 then
        n = n + 1
        out[n] = { day = day, low = low, high = high or low, available = a and tonumber(a[k]) }
      end
    end
  end
  if l then
    for k, lv in pairs(l) do
      if not (h and h[k]) then
        local day, low = tonumber(k), tonumber(lv)
        if day and low and low > 0 then
          n = n + 1
          out[n] = { day = day, low = low, high = low, available = a and tonumber(a[k]) }
        end
      end
    end
  end
  return SortByDay(out)
end

-- Cheap "has this item's data changed?" check: Auctionator's latest price for the key + today
local function Signature(key)
  local raw = Auctionator.Database.db
  local entry = type(raw) == "table" and raw[key]
  local m = type(entry) == "table" and entry.m or 0
  return ns.Today() * 1e9 + (tonumber(m) or 0)
end

-- A few recent histories are kept so re-selecting an item (or the AH firing the same
-- search event repeatedly) reuses the same table instead of rebuilding it.
local histCache, histCacheN, HIST_CACHE_MAX = {}, 0, 3

local function ReadHistory(key)
  local db = Auctionator.Database
  local hist = HistoryFromApi(db, key)
  if (not hist or #hist == 0) and type(db.db) == "table" then
    hist = HistoryFromRaw(db.db[key])
  end
  return hist or {}
end

function ns.GetHistoryForKey(key)
  if not key or not ns.AuctionatorReady() then return {} end
  local sig = Signature(key)
  local c = histCache[key]
  if c and c.sig == sig then return c.hist end
  local hist = ReadHistory(key)
  if not c then
    histCacheN = histCacheN + 1
    if histCacheN > HIST_CACHE_MAX then wipe(histCache); histCacheN = 1 end
  end
  histCache[key] = { sig = sig, hist = hist }
  return hist
end

function ns.HistorySignature(key)
  if not key or not ns.AuctionatorReady() then return nil end
  return Signature(key)
end

local function ItemIDFromLink(link)
  return link and tonumber(link:match("item:(%d+)"))
end
ns.ItemIDFromLink = ItemIDFromLink

local function AddUnique(list, k)
  if k == nil or k == "" then return end
  k = tostring(k)
  for _, x in ipairs(list) do if x == k then return end end
  list[#list + 1] = k
end

-- Keys that can be resolved without waiting on the item cache
local function SyncKeys(link, keys)
  local U = Auctionator and Auctionator.Utilities
  if U and U.BasicDBKeyFromLink then
    local ok, k = pcall(U.BasicDBKeyFromLink, link)
    if ok then AddUnique(keys, k) end
  end
  AddUnique(keys, ItemIDFromLink(link))
  return keys
end

local function FirstWithData(keys)
  for _, k in ipairs(keys) do
    local h = ns.GetHistoryForKey(k)
    if #h > 0 then return h, k end
  end
  return {}, keys[1]
end

-- Async: tries Auctionator's exact key (gear with item level etc.) first
function ns.GetHistory(link, callback, extraKeys)
  local keys, done = {}, false
  for _, k in ipairs(extraKeys or {}) do AddUnique(keys, k) end
  local function finish()
    if done then return end
    done = true
    SyncKeys(link, keys)
    callback(FirstWithData(keys))
  end
  local U = Auctionator and Auctionator.Utilities
  if U and U.DBKeyFromLink then
    local ok = pcall(U.DBKeyFromLink, link, function(res)
      if type(res) == "table" then
        for _, k in ipairs(res) do AddUnique(keys, k) end
      else
        AddUnique(keys, res)
      end
      finish()
    end)
    if not ok then finish() return end
    if not done and C_Timer then C_Timer.After(1.5, finish) end
  else
    finish()
  end
end

---------------------------------------------------------------------------
-- Tooltip summary: computed straight from Auctionator's saved table into
-- reusable scratch arrays (no per-day tables), cached as a few numbers per item.
-- Game tooltips refresh several times a second while hovered, so this path
-- must be close to free.
---------------------------------------------------------------------------
local scratchDay, scratchLow = {}, {}
local summaryCache, summaryN, SUMMARY_MAX = {}, 0, 100
local linkKey, linkKeyN = {}, 0

local function SummaryFromArrays(n, today)
  local s = {}
  local cur, curDay, wk, wkDay = nil, -1, nil, -1
  local inWin = 0
  for i = 1, n do
    local d, v = scratchDay[i], scratchLow[i]
    if d > curDay then cur, curDay = v, d end
    if d <= today - 7 and d > wkDay then wk, wkDay = v, d end
    if d > today - 30 then inWin = inWin + 1 end
  end
  if not cur then return nil end
  if wk then s.weekAgo, s.weekChange = wk, (cur - wk) / wk end
  local useAll = inWin < 3
  local m, sx, sy, sxx, sxy, x0 = 0, 0, 0, 0, 0, today - 30
  for i = 1, n do
    local d = scratchDay[i]
    if useAll or d > today - 30 then
      local x, y = d - x0, math.log(scratchLow[i])
      m, sx, sy, sxx, sxy = m + 1, sx + x, sy + y, sxx + x * x, sxy + x * y
    end
  end
  local denom = m * sxx - sx * sx
  if m >= 3 and denom ~= 0 then
    local b = (m * sxy - sx * sy) / denom
    local a = (sy - b * sx) / m
    local ybar, ssRes, ssTot = sy / m, 0, 0
    for i = 1, n do
      local d = scratchDay[i]
      if useAll or d > today - 30 then
        local y = math.log(scratchLow[i])
        local r = y - (a + b * (d - x0))
        ssRes, ssTot = ssRes + r * r, ssTot + (y - ybar) ^ 2
      end
    end
    s.weeklyPct = math.exp(7 * b) - 1
    s.forecast = math.exp(a + b * (today + ns.FORECAST_DAYS - x0))
    local w = s.weeklyPct
    s.trendLabel = (w > 0.03 and "Rising") or (w < -0.03 and "Falling") or "Flat"
    if ssTot > 0 and (1 - ssRes / ssTot) < 0.3 and s.trendLabel ~= "Flat" then
      s.trendLabel = s.trendLabel .. " (weak)"
    end
  end
  return s
end

local function FillFromRaw(entry)
  local n = 0
  local h, l = entry.h, entry.l
  if type(h) == "table" then
    for k, hv in pairs(h) do
      local d = tonumber(k)
      local v = tonumber(type(l) == "table" and l[k]) or tonumber(hv)
      if d and v and v > 0 then n = n + 1; scratchDay[n], scratchLow[n] = d, v end
    end
  end
  if type(l) == "table" then
    for k, lv in pairs(l) do
      if not (type(h) == "table" and h[k]) then
        local d, v = tonumber(k), tonumber(lv)
        if d and v and v > 0 then n = n + 1; scratchDay[n], scratchLow[n] = d, v end
      end
    end
  end
  return n
end

local function ResolveKeySync(link)
  local k = linkKey[link]
  if k ~= nil then return k or nil end
  local keys = SyncKeys(link, {})
  local raw = Auctionator.Database.db
  local found = false
  for _, key in ipairs(keys) do
    if type(raw) == "table" and raw[key] then found = key; break end
  end
  if not found and keys[1] and #ns.GetHistoryForKey(keys[1]) > 0 then found = keys[1] end
  linkKeyN = linkKeyN + 1
  if linkKeyN > SUMMARY_MAX then wipe(linkKey); linkKeyN = 1 end
  linkKey[link] = found
  return found or nil
end

function ns.TooltipSummary(link, cachedOnly)
  if not link or not ns.AuctionatorReady() then return nil end
  if cachedOnly then -- in combat: never compute, only reuse what's already known
    local k = linkKey[link]
    local c = k and summaryCache[k]
    return c and c.s or nil
  end
  local key = ResolveKeySync(link)
  if not key then return nil end
  local sig = Signature(key)
  local c = summaryCache[key]
  if c and c.sig == sig then return c.s end

  local today = ns.Today()
  local s
  local raw = Auctionator.Database.db
  local entry = type(raw) == "table" and raw[key]
  if type(entry) == "table" and (entry.h or entry.l) then
    s = SummaryFromArrays(FillFromRaw(entry), today)
  else
    local hist = ns.GetHistoryForKey(key)
    for i, e in ipairs(hist) do scratchDay[i], scratchLow[i] = e.day, e.low end
    s = SummaryFromArrays(#hist, today)
  end
  if not c then
    summaryN = summaryN + 1
    if summaryN > SUMMARY_MAX then wipe(summaryCache); summaryN = 1 end
  end
  summaryCache[key] = { sig = sig, s = s }
  return s
end

function ns.ClearCache()
  wipe(histCache); histCacheN = 0
  wipe(summaryCache); summaryN = 0
  wipe(linkKey); linkKeyN = 0
end

---------------------------------------------------------------------------
-- Analysis
---------------------------------------------------------------------------
local function EntryAtOrBefore(hist, day)
  for i = #hist, 1, -1 do
    if hist[i].day <= day then return hist[i] end
  end
  return nil
end
ns.EntryAtOrBefore = EntryAtOrBefore

local function MeanRange(hist, fromExcl, toIncl)
  local sum, n = 0, 0
  for _, e in ipairs(hist) do
    if e.day > fromExcl and e.day <= toIncl then sum, n = sum + e.low, n + 1 end
  end
  if n == 0 then return nil end
  return sum / n
end
ns.MeanRange = MeanRange

-- Results derived from a history table are remembered on that table (weak keys:
-- they vanish with it), so redraws, tab switches and hovers don't recompute.
local memo = setmetatable({}, { __mode = "k" })
function ns.Memo(hist, key, fn, ...)
  local m = memo[hist]
  if not m then m = {}; memo[hist] = m end
  local v = m[key]
  if v == nil then
    v = fn(...)
    m[key] = (v == nil) and false or v
  end
  return v or nil
end

-- Trailing average over (day-span, day] for each point: sliding window, O(n)
local function MovingAverageRaw(hist, span)
  local out, sum, j = {}, 0, 1
  for i, e in ipairs(hist) do
    sum = sum + e.low
    while hist[j].day <= e.day - span do
      sum = sum - hist[j].low
      j = j + 1
    end
    out[i] = sum / (i - j + 1)
  end
  return out
end

function ns.MovingAverage(hist, span)
  span = span or 7
  return ns.Memo(hist, "ma" .. span, MovingAverageRaw, hist, span)
end

function ns.WindowEntries(hist, window, today)
  if not window or window <= 0 then return hist end
  local out = {}
  for _, e in ipairs(hist) do
    if e.day > today - window then out[#out + 1] = e end
  end
  return out
end

-- Least squares on log(price): trend is a % per day, forecast stays positive,
-- and residual spread gives an honest prediction band.
function ns.FitTrend(entries)
  local m = #entries
  if m < 3 then return nil end
  local x0 = entries[1].day
  local sx, sy, sxx, sxy = 0, 0, 0, 0
  for _, e in ipairs(entries) do
    local x, y = e.day - x0, math.log(e.low)
    sx, sy, sxx, sxy = sx + x, sy + y, sxx + x * x, sxy + x * y
  end
  local denom = m * sxx - sx * sx
  if denom == 0 then return nil end
  local b = (m * sxy - sx * sy) / denom
  local a = (sy - b * sx) / m
  local ybar, xbar = sy / m, sx / m
  local ssRes, ssTot = 0, 0
  for _, e in ipairs(entries) do
    local x, y = e.day - x0, math.log(e.low)
    local r = y - (a + b * x)
    ssRes = ssRes + r * r
    ssTot = ssTot + (y - ybar) ^ 2
  end
  local var = ssRes / (m - 2)
  local Sxx = sxx - sx * sx / m
  local fit = {
    a = a, b = b, x0 = x0, n = m,
    r2 = ssTot > 0 and (1 - ssRes / ssTot) or nil,
    dailyPct = math.exp(b) - 1,
    weeklyPct = math.exp(7 * b) - 1,
  }
  function fit.Predict(day)
    local x = day - x0
    local mu = a + b * x
    local se = math.sqrt(var * (1 + 1 / m + ((x - xbar) ^ 2) / Sxx))
    return math.exp(mu), math.exp(mu - 1.96 * se), math.exp(mu + 1.96 * se)
  end
  return fit
end

local function AnalyzeRaw(hist, window, modelName)
  local n = #hist
  if n == 0 then return nil end
  local today = ns.Today()
  local s = { today = today, points = n }

  local last = hist[n]
  s.current, s.lastDay = last.low, last.day
  s.daysSinceSeen = today - last.day

  local wk = EntryAtOrBefore(hist, today - 7)
  if wk then
    s.weekAgo, s.weekAgoDay = wk.low, wk.day
    s.weekChange = (s.current - wk.low) / wk.low
  end

  s.avg7 = MeanRange(hist, today - 7, today)
  s.avgPrevWeek = MeanRange(hist, today - 14, today - 7)
  if s.avg7 and s.avgPrevWeek then
    s.avgWeekChange = (s.avg7 - s.avgPrevWeek) / s.avgPrevWeek
  end
  s.avg30 = MeanRange(hist, today - 30, today)

  local win = ns.WindowEntries(hist, window, today)
  if #win < 3 then win, s.windowFallback = hist, true end
  s.windowCount = #win

  local lo, hi, sum = math.huge, 0, 0
  for _, e in ipairs(win) do
    lo, hi, sum = math.min(lo, e.low), math.max(hi, e.low), sum + e.low
  end
  s.low, s.high = lo, hi
  local mean = sum / #win
  local sq = 0
  for _, e in ipairs(win) do sq = sq + (e.low - mean) ^ 2 end
  s.volatility = (#win > 1 and mean > 0) and (math.sqrt(sq / (#win - 1)) / mean) or nil

  s.fit = ns.FitTrend(win)
  if s.fit then
    s.fit.name, s.fit.short, s.fit.kind = "Linear trend (log)", "Linear", "linear"
  end
  local model
  if modelName == "arima" and ns.GetARIMA then
    model, s.modelNote = ns.GetARIMA(win, hist)
  end
  s.model = model or s.fit
  if s.model then
    s.forecastDay = today + ns.FORECAST_DAYS
    s.forecast, s.forecastLo, s.forecastHi = s.model.Predict(s.forecastDay)
  end
  if s.fit then
    local w = s.fit.weeklyPct
    if w > 0.03 then s.trendLabel = "Rising"
    elseif w < -0.03 then s.trendLabel = "Falling"
    else s.trendLabel = "Flat" end
    if s.fit.r2 and s.fit.r2 < 0.3 and s.trendLabel ~= "Flat" then
      s.trendLabel = s.trendLabel .. " (weak)"
    end
  end
  return s
end

function ns.Analyze(hist, window, modelName)
  if #hist == 0 then return nil end
  return ns.Memo(hist, "an" .. tostring(window) .. (modelName or "linear") .. ns.Today(), AnalyzeRaw, hist, window, modelName)
end

---------------------------------------------------------------------------
-- ARIMA(p,d,q) on log prices, auto-selected (similar in spirit to R's auto.arima)
--   d chosen by a KPSS stationarity test, then p in 0..2, q in 0..1, with or
--   without mean/drift, fitted by conditional sum of squares (Nelder-Mead)
--   and picked by AICc. Prediction intervals come from the psi-weights.
---------------------------------------------------------------------------
ns.ARIMA_MIN_DAYS = 14
ns.ARIMA_MAX_DAYS = 120 -- older data adds little to a 7-day forecast and slows the fit

-- Daily series from first to last scan; gaps filled by interpolation in log space
function ns.RegularSeries(entries)
  local ys, filled, j = {}, 0, 1
  local first, last = entries[1].day, entries[#entries].day
  for d = first, last do
    while entries[j + 1] and entries[j + 1].day <= d do j = j + 1 end
    local e, nxt = entries[j], entries[j + 1]
    if e.day == d or not nxt then
      ys[#ys + 1] = math.log(e.low)
    else
      local t = (d - e.day) / (nxt.day - e.day)
      ys[#ys + 1] = (1 - t) * math.log(e.low) + t * math.log(nxt.low)
      filled = filled + 1
    end
  end
  return ys, first, filled
end

local function KPSS(y)
  local n = #y
  local m = 0
  for i = 1, n do m = m + y[i] end
  m = m / n
  local e, S, sumS2, s2 = {}, 0, 0, 0
  for i = 1, n do
    e[i] = y[i] - m
    S = S + e[i]
    sumS2 = sumS2 + S * S
    s2 = s2 + e[i] * e[i]
  end
  s2 = s2 / n
  local l = math.floor(4 * (n / 100) ^ 0.25)
  for k = 1, l do
    local g = 0
    for i = k + 1, n do g = g + e[i] * e[i - k] end
    s2 = s2 + 2 * (1 - k / (l + 1)) * g / n
  end
  if s2 <= 1e-12 then return 0 end
  return sumS2 / (n * n * s2)
end
ns.KPSS = KPSS

local function NelderMead(f, x0, iters)
  local n = #x0
  local function copy(x) local y = {} for i = 1, n do y[i] = x[i] end return y end
  local simplex = { { x = copy(x0), f = f(x0) } }
  for i = 1, n do
    local x = copy(x0)
    x[i] = x[i] + (x[i] ~= 0 and 0.1 * math.abs(x[i]) + 0.05 or 0.1)
    simplex[i + 1] = { x = x, f = f(x) }
  end
  local function byF(a, b) return a.f < b.f end
  -- scratch vectors reused every iteration (no garbage inside the loop)
  local c, xr, xe, xc = {}, {}, {}, {}
  local function towards(out, worst, a)
    for i = 1, n do out[i] = c[i] + a * (worst.x[i] - c[i]) end
    return out
  end
  local function take(worst, src, fv)
    for i = 1, n do worst.x[i] = src[i] end
    worst.f = fv
  end
  for _ = 1, iters do
    table.sort(simplex, byF)
    if math.abs(simplex[n + 1].f - simplex[1].f) < 1e-10 then break end
    for i = 1, n do
      local s = 0
      for k = 1, n do s = s + simplex[k].x[i] end
      c[i] = s / n
    end
    local worst = simplex[n + 1]
    towards(xr, worst, -1)
    local fr = f(xr)
    if fr < simplex[1].f then
      towards(xe, worst, -2)
      local fe = f(xe)
      if fe < fr then take(worst, xe, fe) else take(worst, xr, fr) end
    elseif fr < simplex[n].f then
      take(worst, xr, fr)
    else
      towards(xc, worst, (fr < worst.f) and -0.5 or 0.5)
      local fc = f(xc)
      if fc < math.min(fr, worst.f) then
        take(worst, xc, fc)
      else
        local best = simplex[1].x
        for k = 2, n + 1 do
          for i = 1, n do simplex[k].x[i] = best[i] + 0.5 * (simplex[k].x[i] - best[i]) end
          simplex[k].f = f(simplex[k].x)
        end
      end
    end
  end
  table.sort(simplex, byF)
  return simplex[1].x, simplex[1].f
end

local function Admissible(par, p, q)
  if p == 1 and math.abs(par[1]) >= 0.98 then return false end
  if p == 2 then
    local a, b = par[1], par[2]
    if a + b >= 0.98 or b - a >= 0.98 or math.abs(b) >= 0.98 then return false end
  end
  if q == 1 and math.abs(par[p + 1]) >= 0.98 then return false end
  return true
end

-- Conditional sum of squares for ARMA(p,q) on series w with optional mean.
-- Residuals go into a reusable scratch array; pass keep=true to get a copy.
local cssE = {}
local function CSS(w, p, q, withMean, par, keep)
  local mu = withMean and par[p + q + 1] or 0
  local e, ss = cssE, 0
  for t = 1, #w do
    local pred = mu
    for i = 1, p do
      if t - i >= 1 then pred = pred + par[i] * (w[t - i] - mu) end
    end
    for j = 1, q do
      if t - j >= 1 then pred = pred + par[p + j] * e[t - j] end
    end
    local r = w[t] - pred
    e[t] = r
    if t > p then ss = ss + r * r end
  end
  if not keep then return ss end
  local copy, phi, theta = {}, {}, {}
  for t = 1, #w do copy[t] = e[t] end
  for i = 1, p do phi[i] = par[i] end
  for j = 1, q do theta[j] = par[p + j] end
  return ss, copy, phi, theta, mu
end

local function FitOne(w, p, q, withMean)
  local n = #w
  local neff = n - p
  local k = p + q + (withMean and 1 or 0)
  if neff - k - 2 < 4 then return nil end
  local mean = 0
  for i = 1, n do mean = mean + w[i] end
  mean = mean / n
  local x0 = {}
  for i = 1, p + q do x0[i] = 0.1 end
  if withMean then x0[#x0 + 1] = mean end
  local par, ss
  if #x0 == 0 then
    par = {}
    ss = CSS(w, 0, 0, false, par)
  else
    par, ss = NelderMead(function(x)
      if not Admissible(x, p, q) then return 1e30 end
      return CSS(w, p, q, withMean, x)
    end, x0, 400)
  end
  if ss >= 1e29 then return nil end
  local _, e, phi, theta, mu = CSS(w, p, q, withMean, par, true)
  local sigma2 = math.max(ss / neff, 1e-12)
  local kk = k + 1 -- + variance
  local aicc = neff * math.log(sigma2) + 2 * kk + (2 * kk * (kk + 1)) / math.max(neff - kk - 1, 1)
  return { p = p, q = q, withMean = withMean, phi = phi, theta = theta, mu = mu,
           e = e, sigma2 = sigma2, aicc = aicc }
end

function ns.FitARIMA(entries)
  if #entries < 3 then return nil, "not enough data" end
  local y, firstDay, filled = ns.RegularSeries(entries)
  local n = #y
  if n < ns.ARIMA_MIN_DAYS then return nil, "needs " .. ns.ARIMA_MIN_DAYS .. "+ days" end

  local d = (KPSS(y) > 0.463) and 1 or 0
  local w = y
  if d == 1 then
    w = {}
    for t = 2, n do w[t - 1] = y[t] - y[t - 1] end
  end

  local best
  for p = 0, 2 do
    for q = 0, 1 do
      for _, withMean in ipairs(d == 0 and { true } or { true, false }) do
        local m = FitOne(w, p, q, withMean)
        if m and (not best or m.aicc < best.aicc) then best = m end
      end
    end
  end
  if not best then return nil, "fit failed" end

  -- forecast differenced series h steps ahead, then integrate
  local H = 60
  local wf, ef = {}, {}
  for t = 1, #w do wf[t], ef[t] = w[t], best.e[t] end
  for t = #w + 1, #w + H do
    local pred = best.mu
    for i = 1, best.p do pred = pred + best.phi[i] * (wf[t - i] - best.mu) end
    for j = 1, best.q do pred = pred + best.theta[j] * (ef[t - j] or 0) end
    wf[t], ef[t] = pred, 0
  end
  local mean = { [0] = y[n] }
  for h = 1, H do
    if d == 1 then mean[h] = mean[h - 1] + wf[#w + h] else mean[h] = wf[#w + h] end
  end

  -- psi weights of the model in levels: phi*(B) = phi(B)(1-B)^d
  local phiStar = {}
  if d == 1 then
    for i = 1, best.p + 1 do
      phiStar[i] = (best.phi[i] or 0) - (best.phi[i - 1] or (i == 1 and -1 or 0))
    end
  else
    for i = 1, best.p do phiStar[i] = best.phi[i] end
  end
  local psi, cum = { [0] = 1 }, { [0] = 0 }
  for j = 1, H do
    local v = best.theta[j] or 0
    for i = 1, math.min(j, #phiStar) do v = v + phiStar[i] * psi[j - i] end
    psi[j] = v
  end
  for h = 1, H do cum[h] = cum[h - 1] + psi[h - 1] ^ 2 end

  local lastDay = firstDay + n - 1
  local name = string.format("ARIMA(%d,%d,%d)", best.p, d, best.q)
  if best.withMean then name = name .. (d == 1 and " +drift" or " +mean") end
  local model = {
    name = name, short = name, kind = "arima", d = d, p = best.p, q = best.q,
    sigma2 = best.sigma2, lastDay = lastDay, n = n, filled = filled,
  }
  function model.Predict(day)
    local h = math.max(0, math.min(H, day - lastDay))
    local se = math.sqrt(best.sigma2 * cum[h])
    local mu = mean[h]
    return math.exp(mu), math.exp(mu - 1.96 * se), math.exp(mu + 1.96 * se)
  end
  return model
end

local arimaCache, arimaN, ARIMA_CACHE_MAX = {}, 0, 4
function ns.GetARIMA(win, hist)
  local entries, note = win, nil
  if #win < ns.ARIMA_MIN_DAYS then entries, note = hist, "fitted on all data" end
  local lastDay = entries[#entries].day
  if lastDay - entries[1].day + 1 > ns.ARIMA_MAX_DAYS then
    local recent = {}
    for _, e in ipairs(entries) do
      if e.day > lastDay - ns.ARIMA_MAX_DAYS then recent[#recent + 1] = e end
    end
    entries = recent
    note = note or ("fitted on last " .. ns.ARIMA_MAX_DAYS .. " days")
  end
  local last = entries[#entries]
  local key = table.concat({ #entries, entries[1].day, last.day, last.low }, ":")
  local c = arimaCache[key]
  if not c then
    local t0 = debugprofilestop and debugprofilestop()
    local m, err = ns.FitARIMA(entries)
    if t0 then ns.perf.arima = debugprofilestop() - t0 end
    c = { model = m, err = err }
    arimaN = arimaN + 1
    if arimaN > ARIMA_CACHE_MAX then wipe(arimaCache); arimaN = 1 end
    arimaCache[key] = c
  end
  if not c.model then return nil, "ARIMA " .. (c.err or "failed") .. ", using linear" end
  return c.model, note
end

---------------------------------------------------------------------------
-- Where the current price sits in its history
---------------------------------------------------------------------------
-- Recent direction: a straight line through log(lowest buyout) over the last `days` days.
-- Returns the fitted change across the whole window (-0.18 = down 18%) and how well the
-- line fits (r², 0..1), or nil without enough scans. Reads from parallel arrays.
ns.TREND_MOVE, ns.TREND_FIT = 0.08, 0.30 -- "falling"/"rising": 8%+ over 14 days, line fits r² >= 0.3
ns.TREND_MOVE7 = 0.03                     -- "still falling" over the last 7 days
ns.TREND_DROP7 = 0.05                     -- a pricey item "starting to drop": 5%+ down this week
local function FitTrend(xs, ys, n, days)
  if n < 4 then return nil end
  local sx, sy = 0, 0
  for i = 1, n do sx, sy = sx + xs[i], sy + ys[i] end
  local mx, my = sx / n, sy / n
  local sxx, sxy, syy = 0, 0, 0
  for i = 1, n do
    local dx, dy = xs[i] - mx, ys[i] - my
    sxx, sxy, syy = sxx + dx * dx, sxy + dx * dy, syy + dy * dy
  end
  if sxx == 0 then return nil end
  local b = sxy / sxx
  local r2 = syy > 0 and (sxy * sxy) / (sxx * syy) or 1
  return math.exp(b * (days - 1)) - 1, r2
end

local tx, ty = {}, {}
-- trend from a history array ({day, low} entries, oldest first)
local function HistTrend(hist, days, today, minN)
  local n, cutoff, peak = 0, today - days, 0
  for i = #hist, 1, -1 do
    local e = hist[i]
    if e.day <= cutoff then break end
    if e.low and e.low > 0 then
      n = n + 1; tx[n], ty[n] = e.day, math.log(e.low)
      if e.low > peak then peak = e.low end
    end
  end
  if n < minN then return nil end
  local chg, r2 = FitTrend(tx, ty, n, days)
  return chg and { chg = chg, r2 = r2, n = n, peak = peak } or nil
end

local function Falling(t) return t and t.chg <= -ns.TREND_MOVE and t.r2 >= ns.TREND_FIT end
local function Rising(t) return t and t.chg >= ns.TREND_MOVE and t.r2 >= ns.TREND_FIT end
ns.Falling = Falling

-- level (vs 30-day average and rank among all days) plus direction (14- and 7-day trends)
function ns.Signal(vs30, percentile, n, t14, t7, price)
  if not (vs30 and percentile and n and n >= 5) then return nil end
  local down, up = Falling(t14), Rising(t14)
  if vs30 <= -0.10 and percentile <= 0.30 then
    if down then
      if t7 and t7.chg > -ns.TREND_MOVE7 then return "Cheap, may have bottomed", "ffa0e070" end
      return "Cheap, but falling: cautious", "ffffd100"
    end
    return "Cheap: good time to buy", "ff40ff40"
  end
  if vs30 >= 0.10 and percentile >= 0.70 then
    -- a clear fall this week counts too: after a spike the 14-day line can still look flat
    -- or the price is well off this week's peak (a 4-day slide after a spike nets out flat on a line)
    local drop7 = t7 and ((t7.chg <= -ns.TREND_DROP7 and t7.r2 >= ns.TREND_FIT)
      or (price and t7.peak and price <= t7.peak * (1 - ns.TREND_MOVE)))
    if down or drop7 then return "Pricey, starting to drop: sell now", "ffff9933" end
    if up then return "Pricey, still rising: sell or wait", "ffff9933" end
    return "Pricey: good time to sell", "ffff9933"
  end
  if down then return "Normal, trending down", "ffcccccc" end
  if up then return "Normal, trending up", "ffcccccc" end
  return "Around normal", "ffcccccc"
end

-- Where an arbitrary price (e.g. the live AH price) sits against the recorded history.
-- Returns share of recorded days cheaper than it, change vs 30-day average, signal text and colour.
function ns.PriceStanding(ins, price)
  if not ins or not price then return nil end
  if price == ins.current then return ins.percentile, ins.vs30, ins.signal, ins.signalColor end
  local lows, n = ins.sorted, ins.n
  -- binary search: number of days strictly cheaper, and how many equal
  local lo, hi = 1, n + 1
  while lo < hi do
    local mid = math.floor((lo + hi) / 2)
    if lows[mid] < price then lo = mid + 1 else hi = mid end
  end
  local below, j = lo - 1, lo
  while j <= n and lows[j] == price do j = j + 1 end
  local pct = (below + 0.5 * (j - lo)) / n
  local vs30 = ins.avg30 and (price - ins.avg30) / ins.avg30
  local sig, col = ns.Signal(vs30, pct, n, ins.t14, ins.t7, price)
  return pct, vs30, sig, col
end

local function InsightsRaw(hist)
  local n = #hist
  if n == 0 then return nil end
  local today = ns.Today()
  local ins = { current = hist[n].low }
  local lows = {}
  ins.allLow, ins.allHigh = hist[1], hist[1]
  local below, equal = 0, 0
  for _, e in ipairs(hist) do
    lows[#lows + 1] = e.low
    if e.low < ins.allLow.low then ins.allLow = e end
    if e.low > ins.allHigh.low then ins.allHigh = e end
    if e.low < ins.current then below = below + 1 elseif e.low == ins.current then equal = equal + 1 end
  end
  table.sort(lows)
  ins.median = (n % 2 == 1) and lows[(n + 1) / 2] or (lows[n / 2] + lows[n / 2 + 1]) / 2
  -- share of recorded days that were cheaper than today
  ins.percentile = (below + 0.5 * (equal - 1)) / math.max(n - 1, 1)
  if n == 1 then ins.percentile = nil end

  ins.avg30 = MeanRange(hist, today - 30, today)
  if ins.avg30 then ins.vs30 = (ins.current - ins.avg30) / ins.avg30 end

  ins.sorted, ins.n = lows, n
  ins.t14 = HistTrend(hist, 14, today, 5)
  ins.t7 = HistTrend(hist, 7, today, 4)
  ins.signal, ins.signalColor = ns.Signal(ins.vs30, ins.percentile, n, ins.t14, ins.t7, ins.current)

  local function AvailMean(fromExcl, toIncl)
    local s, c = 0, 0
    for _, e in ipairs(hist) do
      if e.available and e.day > fromExcl and e.day <= toIncl then s, c = s + e.available, c + 1 end
    end
    return c > 0 and s / c or nil
  end
  ins.supply7 = AvailMean(today - 7, today)
  ins.supplyPrev = AvailMean(today - 14, today - 7)
  if ins.supply7 and ins.supplyPrev and ins.supplyPrev > 0 then
    ins.supplyChg = (ins.supply7 - ins.supplyPrev) / ins.supplyPrev
  end
  return ins
end


---------------------------------------------------------------------------
-- Deal reference price: median lowest buyout over the last 14 days, read
-- straight from Auctionator's saved table into a reused scratch array.
-- Returns median, number of days; false if there isn't enough history.
---------------------------------------------------------------------------
local refScratch = {}
ns.DEAL_DAYS, ns.DEAL_MIN_DAYS = 14, 5

-- 14-day trend for a deal, read from Auctionator's table like DealReference.
-- Returns change (-0.18 = falling 18%) and fit, or false without 5+ scans in the window.
function ns.DealTrend(itemID, today)
  local raw = Auctionator and Auctionator.Database and Auctionator.Database.db
  local entry = type(raw) == "table" and raw[tostring(itemID)]
  local src = type(entry) == "table" and ((type(entry.l) == "table" and entry.l) or (type(entry.h) == "table" and entry.h))
  if not src then return false end
  local n, cutoff = 0, today - 14
  for k, v in pairs(src) do
    local d, p = tonumber(k), tonumber(v)
    if d and d > cutoff and p and p > 0 then n = n + 1; tx[n], ty[n] = d, math.log(p) end
  end
  if n < 5 then return false end
  local chg, r2 = FitTrend(tx, ty, n, 14)
  if not chg then return false end
  return chg, r2
end

function ns.DealReference(itemID, today)
  local raw = Auctionator and Auctionator.Database and Auctionator.Database.db
  if type(raw) ~= "table" then return nil end
  local entry = raw[tostring(itemID)]
  if type(entry) ~= "table" then return false end
  local src = (type(entry.l) == "table" and entry.l) or (type(entry.h) == "table" and entry.h)
  if not src then return false end
  local n, cutoff = 0, today - ns.DEAL_DAYS
  for k, v in pairs(src) do
    local d = tonumber(k)
    if d and d > cutoff then
      local p = tonumber(v)
      if p and p > 0 then n = n + 1; refScratch[n] = p end
    end
  end
  if n < ns.DEAL_MIN_DAYS then return false end
  for i = #refScratch, n + 1, -1 do refScratch[i] = nil end
  table.sort(refScratch)
  local med = (n % 2 == 1) and refScratch[(n + 1) / 2] or (refScratch[n / 2] + refScratch[n / 2 + 1]) / 2
  return med, n
end

function ns.Insights(hist)
  return ns.Memo(hist, "ins" .. ns.Today(), InsightsRaw, hist)
end

_G.AuctionatorPriceHistoryNS = ns
