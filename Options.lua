-- Potion Belt options window, two columns:
--  left:  profile tabs, add items, item list (order, flask flag, remove), general settings
--  right: live preview (same renderer as the list, Look.lua) and all display options
-- Classic dialog look (marble + gold border), Escape handled by the window itself
-- (no UISpecialFrames, no StaticPopup: never write Blizzard tables).

local ADDON_NAME, ns = ...
local CM, L = ns.CM, ns.L

if GetLocale() == "deDE" then
  L["Add a consumable: type its name or item ID, shift-click an item, or drop it here."] =
    "Consumable hinzufügen: Name oder Item-ID eingeben, Item mit Shift-Klick einfügen oder hierher ziehen."
  L["Add"] = "Hinzufügen"
  L["Lock list (click-through)"] = "Liste sperren (klick-durchlässig)"
  L["Show items with 0"] = "Items mit 0 anzeigen"
  L["Click an item to use it (locked list)"] = "Item per Klick benutzen (gesperrte Liste)"
  L["Profile:"] = "Profil:"
  L["Show buffs (active + time left)"] = "Buffs anzeigen (aktiv + Restzeit)"
  L["Minimap button"] = "Minimap-Knopf"
  L["Switch automatically (solo / party / raid)"] = "Automatisch wechseln (Solo / Gruppe / Raid)"
  L["Profile button above the list"] = "Profil-Knopf über der Liste"
  L["Scale"] = "Größe"
  L["Background"] = "Hintergrund"
  L["Warn at"] = "Warnen ab"
  L["off"] = "aus"
  L["Icon size"] = "Icon-Größe"
  L["Font size"] = "Schrift"
  L["Spacing"] = "Abstand"
  L["Per line"] = "Pro Zeile"
  L["all"] = "alle"
  L["Reset position"] = "Position zurücksetzen"
  L["Close"] = "Schließen"
  L["Up"] = "Hoch"
  L["Down"] = "Runter"
  L["Remove"] = "Entfernen"
  L["Preview"] = "Vorschau"
  L["Display"] = "Darstellung"
  L["Style:"] = "Stil:"
  L["List"] = "Liste"
  L["Icon bar"] = "Icon-Leiste"
  L["Flasks on top, then a bar"] = "Fläschchen oben, darunter eine Trennlinie"
  L["Group titles"] = "Gruppen-Titel"
  L["Item names"] = "Item-Namen"
  L["Icon bar: icons per line before a new line starts (all = one line per group)."] =
    "Icon-Leiste: Icons pro Zeile, danach beginnt eine neue Zeile (alle = eine Zeile pro Gruppe)."
  L["Flask: yes (detected)"] = "Fläschchen: ja (erkannt)"
  L["Flask: no (detected)"] = "Fläschchen: nein (erkannt)"
  L["Flask: yes (set by you)"] = "Fläschchen: ja (von dir gesetzt)"
  L["Flask: no (set by you)"] = "Fläschchen: nein (von dir gesetzt)"
  L["Click: switch. Shift-click: back to automatic."] = "Klick: umschalten. Shift-Klick: wieder automatisch."
  L["General"] = "Allgemein"
  L["Shows your consumables with the count left in your bags. All settings are in Potion Belt's own window (also: /cm)."] =
    "Zeigt deine Consumables mit der Anzahl in deinen Taschen. Alle Einstellungen sind im eigenen Fenster von Potion Belt (auch: /cm)."
  L["Open Potion Belt"] = "Potion Belt öffnen"
end

local TEMPLATE = BackdropTemplateMixin and "BackdropTemplate" or nil
local UNKNOWN_ICON = 134400
local FLASK_ICON = "Interface\\Icons\\INV_Potion_62"
local ROW_H = 26
local LEFT_X, RIGHT_X = 24, 396 -- column starts
local f -- the window
local listRows = {}

local function dialogLook(frame)
  local base = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
  base:SetColorTexture(0.04, 0.03, 0.02, 1)
  base:SetPoint("TOPLEFT", 11, -12)
  base:SetPoint("BOTTOMRIGHT", -12, 11)
  local marble = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
  marble:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Background-Dark", "REPEAT", "REPEAT")
  pcall(marble.SetHorizTile, marble, true)
  pcall(marble.SetVertTile, marble, true)
  marble:SetPoint("TOPLEFT", 11, -12)
  marble:SetPoint("BOTTOMRIGHT", -12, 11)
  if frame.SetBackdrop then
    frame:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", edgeSize = 32,
      insets = { left = 11, right = 12, top = 12, bottom = 11 } })
  end
  local header = frame:CreateTexture(nil, "ARTWORK")
  header:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Header")
  header:SetSize(300, 64)
  header:SetPoint("TOP", 0, 12)
  local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOP", header, "TOP", 0, -14)
  title:SetText("Potion Belt")
end
ns.dialogLook = dialogLook -- also for the hide box (Core.lua)

local function insetLook(frame, alpha)
  if frame.SetBackdrop then
    frame:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16, edgeSize = 12,
      insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    frame:SetBackdropColor(0, 0, 0, alpha)
    frame:SetBackdropBorderColor(0.6, 0.5, 0.3)
  end
end

local function makeButton(parent, text, width, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width, 22)
  b:SetText(text)
  b:SetScript("OnClick", onClick)
  return b
end

local function tip(widget, text, text2)
  widget:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(type(text) == "function" and text() or text)
    if text2 then GameTooltip:AddLine(text2, 1, 1, 1, true) end
    GameTooltip:Show()
  end)
  widget:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function heading(parent, text, x, y)
  local h = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  h:SetPoint("TOPLEFT", x, y)
  h:SetText(text)
  return h
end

local function makeCheck(parent, text, onClick)
  local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  cb:SetSize(26, 26)
  cb.label = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  cb.label:SetPoint("LEFT", cb, "RIGHT", 2, 1)
  cb.label:SetText(text)
  cb:SetScript("OnClick", function(self) onClick(self:GetChecked() and true or false) end)
  -- grayed out while it has no effect (e.g. names in the icon bar)
  cb.setActive = function(on)
    cb:SetEnabled(on)
    if on then cb.label:SetTextColor(1, 1, 1) else cb.label:SetTextColor(0.5, 0.5, 0.5) end
  end
  return cb
end

-- one checkbox bound to a db key
local function boolOption(parent, text, key, x, y)
  local cb = makeCheck(parent, text, function(v)
    CM.db[key] = v
    CM:UpdateDisplay()
    ns.RefreshOptions()
  end)
  cb:SetPoint("TOPLEFT", x, y)
  cb.refresh = function() cb:SetChecked(CM.db[key]) end
  return cb
end

-- label  [-] value [+]
local function makeStepper(parent, text, format, step, min, max, key)
  local s = CreateFrame("Frame", nil, parent)
  s:SetSize(170, 24)
  s.label = s:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  s.label:SetPoint("LEFT", 0, 0)
  s.label:SetText(text)
  local plus = makeButton(s, "+", 24, nil)
  plus:SetPoint("RIGHT", 0, 0)
  s.value = s:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  s.value:SetPoint("RIGHT", plus, "LEFT", -4, 0)
  s.value:SetWidth(34)
  local minus = makeButton(s, "-", 24, nil)
  minus:SetPoint("RIGHT", s.value, "LEFT", -4, 0)
  local function change(dir)
    local v = CM.db[key] + dir * step
    v = math.floor(v / step + 0.5) * step -- no float drift
    CM.db[key] = math.min(max, math.max(min, v))
    CM:UpdateDisplay()
    s.refresh()
  end
  plus:SetScript("OnClick", function() change(1) end)
  minus:SetScript("OnClick", function() change(-1) end)
  s.refresh = function() s.value:SetText(format(CM.db[key])) end
  s.setActive = function(on)
    plus:SetEnabled(on)
    minus:SetEnabled(on)
    s.label:SetTextColor(on and 1 or 0.5, on and 1 or 0.5, on and 1 or 0.5)
  end
  return s
end

local function arrowButton(parent, dir)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(20, 20)
  local t = "Interface\\Buttons\\UI-ScrollBar-Scroll" .. dir .. "Button-"
  b:SetNormalTexture(t .. "Up")
  b:SetPushedTexture(t .. "Down")
  b:SetDisabledTexture(t .. "Disabled")
  b:SetHighlightTexture(t .. "Highlight", "ADD")
  return b
end

local function percent(v) return ("%d%%"):format(v * 100 + 0.5) end

---------------------------------------------------------------------------
-- Adding items (typing, shift-click, drag and drop)
---------------------------------------------------------------------------
local function submitInput()
  if CM:AddItem(f.input:GetText()) then f.input:SetText("") end
end

local function acceptCursorItem()
  local kind, id, link = GetCursorInfo()
  if kind ~= "item" then return end
  ClearCursor()
  CM:AddItem(link or tostring(id))
end

local function insertLink(link)
  if f and f:IsShown() and f.input:HasFocus() and type(link) == "string" then
    f.input:SetText(link)
  end
end

local function hookShiftClick()
  -- hooksecurefunc only adds a post-hook; Blizzard's code stays untouched
  if ChatFrameUtil and ChatFrameUtil.InsertLink then
    pcall(hooksecurefunc, ChatFrameUtil, "InsertLink", insertLink)
  elseif ChatEdit_InsertLink then
    pcall(hooksecurefunc, "ChatEdit_InsertLink", insertLink)
  end
end

---------------------------------------------------------------------------
-- Item list in the window
---------------------------------------------------------------------------
local function flaskTip(entry)
  if entry.flask == nil then
    return CM:IsFlask(entry) and L["Flask: yes (detected)"] or L["Flask: no (detected)"]
  end
  return entry.flask and L["Flask: yes (set by you)"] or L["Flask: no (set by you)"]
end

local function getListRow(i)
  if listRows[i] then return listRows[i] end
  local content = f.content
  local row = CreateFrame("Frame", nil, content)
  row:SetSize(content:GetWidth(), ROW_H)
  row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)

  row.hl = row:CreateTexture(nil, "BACKGROUND")
  row.hl:SetAllPoints()
  row.hl:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.04 or 0)

  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(20, 20)
  row.icon:SetPoint("LEFT", 4, 0)
  row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

  row.del = CreateFrame("Button", nil, row, "UIPanelCloseButton")
  row.del:SetSize(24, 24)
  row.del:SetPoint("RIGHT", 0, 0)
  row.del:SetScript("OnClick", function() CM:RemoveItem(row.index) end)
  tip(row.del, L["Remove"])

  row.down = arrowButton(row, "Down")
  row.down:SetPoint("RIGHT", row.del, "LEFT", -2, 0)
  row.down:SetScript("OnClick", function() CM:MoveItem(row.index, 1) end)
  tip(row.down, L["Down"])

  row.up = arrowButton(row, "Up")
  row.up:SetPoint("RIGHT", row.down, "LEFT", -2, 0)
  row.up:SetScript("OnClick", function() CM:MoveItem(row.index, -1) end)
  tip(row.up, L["Up"])

  row.count = row:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  row.count:SetPoint("RIGHT", row.up, "LEFT", -6, 0)
  row.count:SetWidth(26)
  row.count:SetJustifyH("RIGHT")

  -- flask flag: bright = counts as a flask (top group), dim = elixirs, potions & more
  row.flask = CreateFrame("Button", nil, row)
  row.flask:SetSize(18, 18)
  row.flask:SetPoint("RIGHT", row.count, "LEFT", -6, 0)
  row.flask.tex = row.flask:CreateTexture(nil, "ARTWORK")
  row.flask.tex:SetAllPoints()
  row.flask.tex:SetTexture(FLASK_ICON)
  row.flask.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  row.flask:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  row.flask:SetScript("OnClick", function()
    local entry = CM:List()[row.index]
    if not entry then return end
    if IsShiftKeyDown() then entry.flask = nil else entry.flask = not CM:IsFlask(entry) end
    CM:Refresh()
  end)
  tip(row.flask, function()
    local entry = CM:List()[row.index]
    return entry and flaskTip(entry) or ""
  end, L["Click: switch. Shift-click: back to automatic."])

  row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
  row.name:SetPoint("RIGHT", row.flask, "LEFT", -6, 0)
  row.name:SetJustifyH("LEFT")
  row.name:SetWordWrap(false)

  listRows[i] = row
  return row
end

function ns.RefreshPreview()
  if not f or not f:IsShown() then return end
  ns.Look.drawPreview(f.preview)
end

function ns.RefreshOptions()
  if not f or not f:IsShown() then return end
  local items = CM:List()
  for i, entry in ipairs(items) do
    local row = getListRow(i)
    row.index = i
    row.icon:SetTexture(entry.icon or UNKNOWN_ICON)
    row.name:SetText(entry.name or ("#" .. tostring(entry.id)))
    row.count:SetText(CM:GetCount(i))
    local isFlask = CM:IsFlask(entry)
    row.flask.tex:SetDesaturated(not isFlask)
    row.flask:SetAlpha(isFlask and 1 or 0.35)
    row.up:SetEnabled(i > 1)
    row.down:SetEnabled(i < #items)
    row:Show()
  end
  for i = #items + 1, #listRows do listRows[i]:Hide() end
  f.content:SetHeight(math.max(1, #items * ROW_H))
  for _, c in ipairs(f.controls) do c.refresh() end
  ns.RefreshPreview()
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local function buildLeftColumn()
  local c = f.controls

  -- Profile tabs: pick the profile to edit (it becomes the active one on screen too)
  local plabel = heading(f, L["Profile:"], LEFT_X, -40)
  local tabs = CreateFrame("Frame", nil, f)
  tabs:SetSize(1, 1)
  tabs.buttons = {}
  local prev
  for _, key in ipairs(CM.PROFILES) do
    local b = makeButton(f, CM.PROFILE_NAMES[key], 92, function() CM:SetProfile(key) end)
    if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("LEFT", plabel, "RIGHT", 10, 0) end
    b.key = key
    tabs.buttons[#tabs.buttons + 1] = b
    prev = b
  end
  tabs.refresh = function()
    for _, b in ipairs(tabs.buttons) do
      b:SetText(("%s (%d)"):format(CM.PROFILE_NAMES[b.key], #CM.char.profiles[b.key]))
      if b.key == CM.char.profile then b:LockHighlight() else b:UnlockHighlight() end
    end
  end
  c[#c + 1] = tabs

  local auto = makeCheck(f, L["Switch automatically (solo / party / raid)"], function(v) CM:SetAutoProfile(v) end)
  auto:SetPoint("TOPLEFT", LEFT_X - 4, -60)
  auto.refresh = function() auto:SetChecked(CM.db.autoProfile) end
  c[#c + 1] = auto

  -- Add row
  local help = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  help:SetPoint("TOPLEFT", LEFT_X, -92)
  help:SetWidth(340)
  help:SetJustifyH("LEFT")
  help:SetText(L["Add a consumable: type its name or item ID, shift-click an item, or drop it here."])

  f.input = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
  f.input:SetSize(236, 22)
  f.input:SetPoint("TOPLEFT", LEFT_X + 6, -122)
  f.input:SetAutoFocus(false)
  f.input:SetScript("OnEnterPressed", submitInput)
  f.input:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  f.input:SetScript("OnReceiveDrag", acceptCursorItem)
  f.input:HookScript("OnMouseDown", acceptCursorItem)
  local add = makeButton(f, L["Add"], 96, submitInput)
  add:SetPoint("LEFT", f.input, "RIGHT", 8, 0)

  -- List (dark inset + scroll frame)
  local inset = CreateFrame("Frame", nil, f, TEMPLATE)
  inset:SetPoint("TOPLEFT", LEFT_X - 4, -152)
  inset:SetSize(352, 270)
  insetLook(inset, 0.6)
  inset:EnableMouse(true)
  inset:SetScript("OnReceiveDrag", acceptCursorItem)
  inset:SetScript("OnMouseUp", acceptCursorItem)
  local scroll = CreateFrame("ScrollFrame", nil, inset, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 6, -6)
  scroll:SetPoint("BOTTOMRIGHT", -28, 6)
  f.content = CreateFrame("Frame", nil, scroll)
  f.content:SetSize(316, 1)
  scroll:SetScrollChild(f.content)

  -- General
  heading(f, L["General"], LEFT_X, -430)
  local lock = makeCheck(f, L["Lock list (click-through)"], function(v) CM:SetLocked(v) end)
  lock:SetPoint("TOPLEFT", LEFT_X - 4, -448)
  lock.refresh = function() lock:SetChecked(CM.db.locked) end
  c[#c + 1] = lock
  c[#c + 1] = boolOption(f, L["Click an item to use it (locked list)"], "clickUse", LEFT_X - 4, -472)
  c[#c + 1] = boolOption(f, L["Profile button above the list"], "profileButton", LEFT_X - 4, -496)
  local mmb = makeCheck(f, L["Minimap button"], function(v) ns.SetMinimapButton(v) end)
  mmb:SetPoint("TOPLEFT", LEFT_X - 4, -520)
  mmb.refresh = function() mmb:SetChecked(not CM.db.minimap.hide) end
  c[#c + 1] = mmb

  local reset = makeButton(f, L["Reset position"], 160, function() CM:ResetPosition() end)
  reset:SetPoint("BOTTOMLEFT", LEFT_X - 2, 18)
end

local function buildRightColumn()
  local c = f.controls

  -- Live preview: same renderer as the list, sample items in every state
  heading(f, L["Preview"], RIGHT_X, -40)
  local box = CreateFrame("Frame", nil, f, TEMPLATE)
  box:SetPoint("TOPLEFT", RIGHT_X - 4, -58)
  box:SetSize(346, 204)
  insetLook(box, 0.25)
  pcall(box.SetClipsChildren, box, true)
  f.preview = ns.Look.newPreview(box)
  f.preview.frame:SetPoint("TOPLEFT", box, "TOPLEFT", 10, -10)

  heading(f, L["Display"], RIGHT_X, -272)

  -- Style: two radio-like checkboxes
  local slabel = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  slabel:SetPoint("TOPLEFT", RIGHT_X, -296)
  slabel:SetText(L["Style:"])
  local styles = { { "list", L["List"] }, { "icons", L["Icon bar"] } }
  local x = RIGHT_X + 50
  for _, s in ipairs(styles) do
    local key = s[1]
    local rb = makeCheck(f, s[2], function()
      CM.db.style = key
      CM:UpdateDisplay()
      ns.RefreshOptions()
    end)
    rb:SetPoint("TOPLEFT", x, -290)
    rb.refresh = function() rb:SetChecked(CM.db.style == key) end
    c[#c + 1] = rb
    x = x + 120
  end

  local split = boolOption(f, L["Flasks on top, then a bar"], "flaskSplit", RIGHT_X - 4, -316)
  local titles = boolOption(f, L["Group titles"], "groupTitles", RIGHT_X + 20, -340)
  local titlesRefresh = titles.refresh
  titles.refresh = function()
    titlesRefresh()
    titles.setActive(CM.db.flaskSplit)
  end
  local names = boolOption(f, L["Item names"], "showNames", RIGHT_X + 180, -340)
  local namesRefresh = names.refresh
  names.refresh = function()
    namesRefresh()
    names.setActive(CM.db.style ~= "icons")
  end
  local buffs = boolOption(f, L["Show buffs (active + time left)"], "showBuffs", RIGHT_X - 4, -364)
  local empty = boolOption(f, L["Show items with 0"], "showEmpty", RIGHT_X - 4, -388)
  for _, w in ipairs({ split, titles, names, buffs, empty }) do c[#c + 1] = w end

  -- Steppers, two columns
  local col1, col2 = RIGHT_X, RIGHT_X + 178
  local steppers = {
    { L["Scale"], percent, 0.1, 0.5, 2.0, "scale", col1, -420 },
    { L["Background"], percent, 0.05, 0, 1, "bgAlpha", col1, -448 },
    { L["Icon size"], tostring, 2, 12, 48, "iconSize", col1, -476 },
    { L["Warn at"], function(v) return v > 0 and tostring(v) or L["off"] end, 1, 0, 100, "lowWarn", col1, -504 },
    { L["Font size"], tostring, 1, 8, 20, "fontSize", col2, -420 },
    { L["Spacing"], tostring, 1, 0, 12, "spacing", col2, -448 },
    { L["Per line"], function(v) return v > 0 and tostring(v) or L["all"] end, 1, 0, 20, "perRow", col2, -476 },
  }
  for _, s in ipairs(steppers) do
    local st = makeStepper(f, s[1], s[2], s[3], s[4], s[5], s[6])
    st:SetPoint("TOPLEFT", s[7], s[8])
    if s[6] == "perRow" then
      local r = st.refresh
      st.refresh = function()
        r()
        st.setActive(CM.db.style == "icons")
      end
      tip(st, L["Per line"], L["Icon bar: icons per line before a new line starts (all = one line per group)."])
    end
    c[#c + 1] = st
  end

  local done = makeButton(f, L["Close"], 110, function() f:Hide() end)
  done:SetPoint("BOTTOMRIGHT", -24, 18)
end

local function buildWindow()
  f = CreateFrame("Frame", "ConsumeManagerOptions", UIParent, TEMPLATE)
  f:SetSize(770, 600)
  f:SetPoint("CENTER")
  f:SetFrameStrata("DIALOG")
  f:EnableMouse(true)
  f:SetMovable(true)
  f:SetClampedToScreen(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  f:SetScript("OnReceiveDrag", acceptCursorItem)
  f:SetScript("OnMouseUp", acceptCursorItem)
  f:Hide()
  dialogLook(f)

  -- Escape closes the window; in combat every key goes through (propagation is blocked there).
  f:EnableKeyboard(true)
  f:SetScript("OnKeyDown", function(self, key)
    if InCombatLockdown() then return end
    if key == "ESCAPE" then
      self:SetPropagateKeyboardInput(false)
      self:Hide()
    else
      self:SetPropagateKeyboardInput(true)
    end
  end)
  f:RegisterEvent("PLAYER_REGEN_DISABLED")
  f:RegisterEvent("PLAYER_REGEN_ENABLED")
  f:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_REGEN_DISABLED" then
      self:EnableKeyboard(false)
    elseif self:IsShown() then
      self:EnableKeyboard(true)
      self:SetPropagateKeyboardInput(true)
    end
  end)
  f:SetScript("OnShow", function(self)
    if not InCombatLockdown() then
      self:EnableKeyboard(true)
      self:SetPropagateKeyboardInput(true)
    end
    ns.RefreshOptions()
  end)

  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -6, -6)
  close:SetScript("OnClick", function() f:Hide() end)

  -- thin gold line between the columns
  local divider = f:CreateTexture(nil, "ARTWORK")
  divider:SetColorTexture(1, 0.82, 0, 0.25)
  divider:SetPoint("TOPLEFT", RIGHT_X - 18, -40)
  divider:SetSize(1, 520)

  f.controls = {}
  buildLeftColumn()
  buildRightColumn()
  hookShiftClick()
end

function ns.ToggleOptions()
  if not f then buildWindow() end
  if f:IsShown() then f:Hide() else f:Show() f:Raise() end
end

---------------------------------------------------------------------------
-- Entry in the game's AddOns settings (small panel with a button)
---------------------------------------------------------------------------
function ns.InitOptions()
  local p = CreateFrame("Frame")
  p.name = "Potion Belt"
  local logo = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  logo:SetPoint("TOPLEFT", 16, -16)
  logo:SetText("Potion Belt")
  local text = p:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  text:SetPoint("TOPLEFT", logo, "BOTTOMLEFT", 0, -16)
  text:SetWidth(520)
  text:SetJustifyH("LEFT")
  text:SetText(L["Shows your consumables with the count left in your bags. All settings are in Potion Belt's own window (also: /cm)."])
  local open = makeButton(p, L["Open Potion Belt"], 200, function()
    if not f then buildWindow() end
    f:Show()
    f:Raise()
  end)
  open:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -16)
  if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
    pcall(function()
      local cat = Settings.RegisterCanvasLayoutCategory(p, "Potion Belt")
      Settings.RegisterAddOnCategory(cat)
    end)
  elseif InterfaceOptions_AddCategory then
    pcall(InterfaceOptions_AddCategory, p)
  end
end
