-- Auctionator Price History: options UI (load on demand).
-- Loaded the first time you open Options or the settings page, so none of this costs memory before then.
local ns = AuctionatorPriceHistoryNS
if not (ns and ns.ui) then return end
local ui = ns.ui
local db = AuctionatorPriceHistoryDB
local FlatButton, Fnt, FONT_SMALL, Looks = ui.FlatButton, ui.Fnt, ui.FONT_SMALL, ui.Looks
local COL, MA_COL, STYLE_PRESETS = ui.COL, ui.MA_COL, ui.STYLE_PRESETS
local ApplyStyle, PlaceFrame, SavePosition, MinimapButtonShown = ui.ApplyStyle, ui.PlaceFrame, ui.SavePosition, ui.MinimapButtonShown
local UpdateLaunchers, OptionsChanged = ui.UpdateLaunchers, ui.OptionsChanged

-- names for the font menu, built only when it opens
function Looks.FontList()
  local out, seen = { "game" }, { game = true }
  for _, f in ipairs(Looks.FONT_FILES) do out[#out + 1] = f[1]; seen[f[1]] = true end
  local lsm = Looks.LSM()
  if lsm then
    for _, n in ipairs(lsm:List("font")) do if not seen[n] then out[#out + 1] = n; seen[n] = true end end
  end
  return out
end
function Looks.FontName(n) return n == "game" and "Game default" or n end


Looks.COLOR_KEYS = {
  { "price", "Price line" }, { "forecast", "Forecast and range" }, { "buy", "Your purchases" },
  { "ma7", "7-day average" }, { "ma14", "14-day average" }, { "ma30", "30-day average" }, { "ma90", "90-day average" },
}
function Looks.CurrentColor(key)
  local span = tonumber(key:match("^ma(%d+)$"))
  local c = span and MA_COL[span] or COL[key]
  return c[1], c[2], c[3]
end

-- the game's colour picker (newer clients take one table; older ones read fields)
function Looks.PickColor(key, onChange)
  local r, g, b = Looks.CurrentColor(key)
  local before = db.colors[key]
  local pending
  local function Set(c)
    db.colors[key] = c
    if pending then return end -- the picker fires on every mouse move: one redraw per 0.1 s
    pending = true
    C_Timer.After(0.1, function() pending = false; onChange() end)
  end
  local function Changed() local nr, ng, nb = ColorPickerFrame:GetColorRGB(); Set({ nr, ng, nb }) end
  local function Cancel() Set(before) end
  if ColorPickerFrame.SetupColorPickerAndShow then
    ColorPickerFrame:SetupColorPickerAndShow({ r = r, g = g, b = b, hasOpacity = false,
      swatchFunc = Changed, cancelFunc = Cancel })
  else
    ColorPickerFrame.hasOpacity = false
    ColorPickerFrame.func, ColorPickerFrame.cancelFunc = Changed, Cancel
    ColorPickerFrame:SetColorRGB(r, g, b)
    ColorPickerFrame.previousValues = { r, g, b }
    ColorPickerFrame:Hide(); ColorPickerFrame:Show()
  end
end

local GENERAL_OPTIONS = {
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
  { key = "dock", label = "Dock beside the auction house", onChange = function() if ui.Frame() then PlaceFrame() end end },
  { key = "follow", label = "Follow the item I'm viewing" },
}

local WINDOW_OPTIONS = {
  { "-", "Window" },
  { key = "skin", label = "Skin", choices = { { "game", "Game" }, { "dark", "Dark" }, { "glass", "Glass" } },
    tip = "Game uses the game's own window frame. Dark is a flat, minimal panel. Glass is a see-through panel with a thin gold edge.",
    onChange = Looks.ApplySkin },
  { key = "bgAlpha", label = "Background", slider = { 0.2, 1, 0.05 },
    tip = "How solid the window and chart backgrounds are. Text and lines stay fully visible.",
    onChange = function() Looks.ApplySkin(); local f = ui.Frame(); if f and f:IsShown() and db.tab == 1 then ApplyStyle() end end },
  { key = "size", label = "Window size", choices = { { 0.8, "80%" }, { 1, "100%" }, { 1.15, "115%" }, { 1.3, "130%" } },
    tip = "Or drag the grip in the window's bottom-right corner for any size from 60% to 150%. When docked, the window never grows past the space beside the auction house.",
    onChange = function() if ui.Frame() then if not ui.Docked() then SavePosition() end; PlaceFrame(not ui.Docked()) end end },
  { key = "openRange", label = "Open chart on", choices = { { "last", "Last" }, { 7, "7D" }, { 14, "14D" }, { 30, "30D" }, { 90, "90D" } },
    tip = "The date range the chart shows each time the window opens. Last keeps whatever you used last." },
  { "-", "Minimap" },
  { key = "minimapButton", label = "Show minimap button", get = MinimapButtonShown,
    onChange = UpdateLaunchers },
  { key = "minimapIcon", label = "Icon", icons = Looks.MINIMAP_ICONS,
    onChange = function() if Looks.minimapIcon then Looks.minimapIcon:SetTexture(Looks.MinimapIconPath()) end end },
}

local TEXT_OPTIONS = {
  { "-", "Text" },
  { key = "font", label = "Font", list = Looks.FontList, name = Looks.FontName, fontPath = Looks.FontPath,
    tip = "The game's fonts and Liberation Sans. Fonts from SharedMedia appear here too if another addon provides them.",
    onChange = Looks.ApplyFonts },
  { key = "textSize", label = "Text size", choices = { { 0.9, "90%" }, { 1, "100%" }, { 1.1, "110%" }, { 1.2, "120%" } },
    tip = "Separate from the window size, so you can keep the window small and the numbers readable.",
    onChange = Looks.ApplyFonts },
  { skey = "font", label = "Chart labels", choices = { { "game", "Same" }, { "clean", "Clean" } },
    tip = "Same uses the font chosen above. Clean uses Liberation Sans (bundled; metrically compatible with Arial/Helvetica, the usual ggplot look)." },
  { "-", "Numbers and dates" },
  { key = "money", label = "Money", choices = { { "full", "12g 40s" }, { "short", "12.4g" }, { "icons", "Coins" } },
    onChange = function() ns.SetMoneyStyle(db.money) end },
  { key = "dateFmt", label = "Dates", choices = { { "mon", "Dec 28" }, { "us", "12/28" }, { "eu", "28/12" } },
    onChange = function() ns.SetDateStyle(db.dateFmt) end },
}

local CHART_OPTIONS = {
  { "-", "Chart appearance" },
  { preset = true, label = "Preset", choices = { { "game", "Game" }, { "scientific", "Scientific" } },
    tip = "Scientific is a dark take on R's ggplot2 theme_bw(): panel border, fine grid, point markers, " ..
          "colour-blind-safe colours, clean type, axis titles, caption and legend. Any change below makes it Custom." },
  { skey = "panel", label = "Background", choices = { { "black", "Black" }, { "dark", "Dark" }, { "charcoal", "Charcoal" } } },
  { skey = "grid", label = "Gridlines", choices = { { "none", "None" }, { "major", "Major" }, { "fine", "Fine" } } },
  { skey = "palette", label = "Colours", choices = { { "classic", "Classic" }, { "okabe", "Okabe-Ito" }, { "viridis", "Viridis" } },
    tip = "Okabe-Ito and Viridis are colour-blind-safe palettes widely used in scientific figures." },
  { colors = true, label = "Your colours",
    tip = "Click a swatch to pick its colour with the game's colour picker. Right-click a swatch to go back to the palette's colour." },
  { skey = "width", label = "Line width", choices = { { "thin", "Thin" }, { "normal", "Normal" }, { "thick", "Thick" } } },
  { skey = "points", label = "Data points", choices = { { "none", "None" }, { "circle", "Dot" }, { "ring", "Ring" }, { "triangle", "Tri" } } },
  { skey = "band", label = "Forecast range", choices = { { "shaded", "Shaded" }, { "lines", "Lines" } } },
  { skey = "legend", label = "Legend", choices = { { "off", "Off" }, { "left", "Left" }, { "right", "Right" } } },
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


local OPTION_SECTIONS = {
  { "General", GENERAL_OPTIONS }, { "Window", WINDOW_OPTIONS }, { "Text", TEXT_OPTIONS }, { "Chart", CHART_OPTIONS },
}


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

-- one shared font menu: 10 reused rows, each drawn in its own font, mouse wheel scrolls
local fontMenu
local function OpenFontMenu(anchor, o)
  if not fontMenu then
    local m = CreateFrame("Frame", nil, UIParent)
    m:SetFrameStrata("FULLSCREEN_DIALOG")
    m:SetSize(170, 10 * 18 + 8)
    m:EnableMouse(true)
    local edge = m:CreateTexture(nil, "BACKGROUND", nil, -8); edge:SetAllPoints(); edge:SetColorTexture(1, 0.82, 0.2, 0.35)
    local bg = m:CreateTexture(nil, "BACKGROUND", nil, -7)
    bg:SetPoint("TOPLEFT", 1, -1); bg:SetPoint("BOTTOMRIGHT", -1, 1); bg:SetColorTexture(0.06, 0.06, 0.08, 0.98)
    m.rows = {}
    for i = 1, 10 do
      local r = CreateFrame("Button", nil, m)
      r:SetSize(162, 18)
      r:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 18)
      r.hl = r:CreateTexture(nil, "BACKGROUND"); r.hl:SetAllPoints(); r.hl:SetColorTexture(1, 1, 1, 0.08); r.hl:Hide()
      r.text = r:CreateFontString(nil, "OVERLAY")
      r.text:SetPoint("LEFT", 6, 0)
      r:SetScript("OnEnter", function(self) self.hl:Show() end)
      r:SetScript("OnLeave", function(self) self.hl:Hide() end)
      m.rows[i] = r
    end
    m:EnableMouseWheel(true)
    m:SetScript("OnMouseWheel", function(self, d)
      self.offset = math.max(0, math.min(#self.list - 10, self.offset - d * 3)); self:Fill()
    end)
    function m:Fill()
      local o = self.o
      for i, r in ipairs(self.rows) do
        local name = self.list[self.offset + i]
        r:SetShown(name ~= nil)
        if name then
          local path = o.fontPath(name) or (_G.GameFontHighlight and _G.GameFontHighlight:GetFont())
          if not path or r.text:SetFont(path, 12, "") == false then r.text:SetFontObject(FONT_SMALL) end
          r.text:SetText((name == db[o.key] and "|cffffd100" or "") .. o.name(name))
          r:SetScript("OnClick", function()
            db[o.key] = name; m:Hide()
            if o.onChange then o.onChange() end
            OptionsChanged()
          end)
        end
      end
    end
    fontMenu = m
  end
  local m = fontMenu
  if m:IsShown() and m.o == o then m:Hide(); return end
  m.o, m.list, m.offset = o, o.list(), 0
  m:ClearAllPoints()
  m:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
  m:Fill()
  m:Show()
end

local function BuildOptions(parent, x, y, list)
  local rows = {}
  local first = true
  for _, o in ipairs(list) do
    if o[1] == "-" then
      y = y - (first and 0 or 8)
      local h = parent:CreateFontString(nil, "OVERLAY", Fnt("GameFontNormal"))
      h:SetPoint("TOPLEFT", x, y)
      h:SetText(o[2])
      y = y - 18
    elseif o.slider then
      local lbl = parent:CreateFontString(nil, "OVERLAY", Fnt("GameFontHighlightSmall"))
      lbl:SetPoint("TOPLEFT", x, y - 4)
      lbl:SetText(o.label)
      local lo, hi, step = o.slider[1], o.slider[2], o.slider[3]
      local sl = CreateFrame("Slider", nil, parent)
      sl:SetOrientation("HORIZONTAL")
      sl:SetSize(140, 16)
      sl:SetPoint("TOPLEFT", x + 92, y - 1)
      sl:SetMinMaxValues(lo, hi)
      sl:SetValueStep(step)
      if sl.SetObeyStepOnDrag then sl:SetObeyStepOnDrag(true) end
      local track = sl:CreateTexture(nil, "BACKGROUND")
      track:SetPoint("LEFT"); track:SetPoint("RIGHT"); track:SetHeight(4)
      track:SetColorTexture(1, 1, 1, 0.15)
      sl:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
      local val = parent:CreateFontString(nil, "OVERLAY", Fnt("GameFontHighlightSmall"))
      val:SetPoint("LEFT", sl, "RIGHT", 8, 0)
      sl:SetScript("OnValueChanged", function(self, v)
        v = math.floor(v / step + 0.5) * step
        val:SetText(math.floor(v * 100 + 0.5) .. "%")
        if self.syncing or db[o.key] == v then return end
        db[o.key] = v
        if o.onChange then o.onChange() end -- light: no full refresh while dragging
      end)
      AddTip(sl, o.label, o.tip)
      local row = {}
      function row:Sync()
        sl.syncing = true; sl:SetValue(db[o.key] or hi); sl.syncing = false
        val:SetText(math.floor((db[o.key] or hi) * 100 + 0.5) .. "%")
      end
      rows[#rows + 1] = row
      y = y - 22
    elseif o.list then
      local lbl = parent:CreateFontString(nil, "OVERLAY", Fnt("GameFontHighlightSmall"))
      lbl:SetPoint("TOPLEFT", x, y - 4)
      lbl:SetText(o.label)
      local b = FlatButton(parent, "", 150)
      b:SetPoint("TOPLEFT", x + 92, y - 1)
      b:SetScript("OnClick", function(self) OpenFontMenu(self, o) end)
      AddTip(b, o.label, o.tip)
      parent:HookScript("OnHide", function() if fontMenu and fontMenu.o == o then fontMenu:Hide() end end)
      local row = {}
      function row:Sync() b.label:SetText(o.name(db[o.key]) .. "  |cff808080v|r"); b:SetActive(false) end
      rows[#rows + 1] = row
      y = y - 22
    elseif o.icons then
      local lbl = parent:CreateFontString(nil, "OVERLAY", Fnt("GameFontHighlightSmall"))
      lbl:SetPoint("TOPLEFT", x, y - 6)
      lbl:SetText(o.label)
      local row = { buttons = {} }
      for i, ic in ipairs(o.icons) do
        local b = CreateFrame("Button", nil, parent)
        b:SetSize(22, 22)
        b:SetPoint("TOPLEFT", x + 92 + (i - 1) * 26, y)
        b.ring = b:CreateTexture(nil, "BACKGROUND"); b.ring:SetPoint("TOPLEFT", -2, 2); b.ring:SetPoint("BOTTOMRIGHT", 2, -2)
        b.ring:SetColorTexture(1, 0.82, 0.2, 0.9)
        local t = b:CreateTexture(nil, "ARTWORK"); t:SetAllPoints(); t:SetTexture(ic[2])
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        b:SetScript("OnClick", function()
          db[o.key] = ic[1]
          if o.onChange then o.onChange() end
          OptionsChanged()
        end)
        b.value = ic[1]
        row.buttons[i] = b
      end
      function row:Sync() for _, b in ipairs(self.buttons) do b.ring:SetShown(b.value == db[o.key]) end end
      rows[#rows + 1] = row
      y = y - 28
    elseif o.colors then
      local lbl = parent:CreateFontString(nil, "OVERLAY", Fnt("GameFontHighlightSmall"))
      lbl:SetPoint("TOPLEFT", x, y - 4)
      lbl:SetText(o.label)
      local row = { swatches = {} }
      local function Changed() ApplyStyle(); OptionsChanged() end
      for i, ck in ipairs(Looks.COLOR_KEYS) do
        local b = CreateFrame("Button", nil, parent)
        b:SetSize(16, 16)
        b:SetPoint("TOPLEFT", x + 92 + (i - 1) * 20, y - 1)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        local edge = b:CreateTexture(nil, "BACKGROUND"); edge:SetAllPoints(); edge:SetColorTexture(0, 0, 0, 1)
        b.fill = b:CreateTexture(nil, "ARTWORK"); b.fill:SetPoint("TOPLEFT", 1, -1); b.fill:SetPoint("BOTTOMRIGHT", -1, 1)
        b:SetScript("OnClick", function(_, button)
          if button == "RightButton" then db.colors[ck[1]] = nil; Changed()
          else Looks.PickColor(ck[1], Changed) end
        end)
        b:SetScript("OnEnter", function(self)
          GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
          GameTooltip:AddLine(ck[2], 1, 1, 1)
          GameTooltip:AddLine((db.colors[ck[1]] and "Your colour. " or "From the palette. ") ..
            "Click to pick, right-click for the palette's colour.", 0.8, 0.8, 0.8, true)
          GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row.swatches[i] = { b, ck[1] }
      end
      function row:Sync()
        if db then ApplyStyle() end -- so the swatches show the palette's colours too
        for _, sw in ipairs(self.swatches) do sw[1].fill:SetColorTexture(Looks.CurrentColor(sw[2])) end
      end
      rows[#rows + 1] = row
      y = y - 22
    elseif o.choices then
      local lbl = parent:CreateFontString(nil, "OVERLAY", Fnt("GameFontHighlightSmall"))
      lbl:SetPoint("TOPLEFT", x, y - 4)
      lbl:SetText(o.label)
      local row = { buttons = {} }
      local prev
      for i, ch in ipairs(o.choices) do
        local b = FlatButton(parent, ch[2], (#o.choices >= 5) and 38 or (#o.choices >= 4) and 44 or 60)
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
        text = cb:CreateFontString(nil, "OVERLAY", Fnt("GameFontHighlightSmall"))
        text:SetPoint("LEFT", cb, "RIGHT", 2, 0)
      end
      text:SetFontObject(Fnt("GameFontHighlightSmall"))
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


-- tabs for the option sections; each section's controls are made the first time it's opened
local function BuildSections(parent, x, y, onResize)
  local tabs, bodies = {}, {}
  local function Show(i)
    for j, t in ipairs(tabs) do t:SetActive(j == i) end
    for j, b in pairs(bodies) do b:SetShown(j == i) end
    if not bodies[i] then
      local body = CreateFrame("Frame", nil, parent)
      body:SetPoint("TOPLEFT", x, y - 26)
      body:SetSize(330, 10)
      local bottom = BuildOptions(body, 0, 0, OPTION_SECTIONS[i][2])
      body.height = -bottom
      body:SetHeight(body.height)
      bodies[i] = body
    end
    parent.section = i
    if onResize then onResize(26 + bodies[i].height) end
  end
  for i, sec in ipairs(OPTION_SECTIONS) do
    local t = FlatButton(parent, sec[1], 74)
    t:SetPoint("TOPLEFT", x + (i - 1) * 78, y)
    t:SetScript("OnClick", function() Show(i) end)
    tabs[i] = t
  end
  Show(parent.section or 1)
end


local function BuildOptionsPopup(anchor)
  local frame = ui.Frame()
  local pop = CreateFrame("Frame", nil, frame)
  pop:SetFrameStrata("DIALOG")
  pop:SetSize(350, 10)
  pop:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", 0, 6)
  pop:EnableMouse(true)
  local border = pop:CreateTexture(nil, "BACKGROUND", nil, -8)
  border:SetAllPoints()
  border:SetColorTexture(1, 0.82, 0.2, 0.35)
  local bg = pop:CreateTexture(nil, "BACKGROUND", nil, -7)
  bg:SetPoint("TOPLEFT", 1, -1)
  bg:SetPoint("BOTTOMRIGHT", -1, 1)
  bg:SetColorTexture(0.06, 0.06, 0.08, 0.97)
  BuildSections(pop, 12, -10, function(h) pop:SetHeight(h + 20) end)
  pop:Hide()
  frame:HookScript("OnHide", function() pop:Hide() end)
  return pop
end


ns.BuildOptionsPopup = BuildOptionsPopup
ns.BuildSettingsSections = function(panel) BuildSections(panel, 16, -60) end
ns.SyncOptionViews = function() for _, v in ipairs(optionViews) do v:Sync() end end
