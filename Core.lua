-- Potion Belt: a transparent on-screen list of consumables (icon, name, count in bags).
-- The player types item names (or shift-clicks / drops items); counts come from the bags.
-- Rules (shared with DotWatch): never write Blizzard globals or tables, own Escape handling,
-- classic Blizzard look, risky calls in pcall.

local ADDON_NAME, ns = ...

local CM = CreateFrame("Frame")
ns.CM = CM

---------------------------------------------------------------------------
-- Strings (English keys, German override)
---------------------------------------------------------------------------
local L = setmetatable({}, { __index = function(_, k) return k end })
ns.L = L
if GetLocale() == "deDE" then
  L["Move mode"] = "Verschiebemodus"
  L["Party"] = "Gruppe"
  L["Profile: %s"] = "Profil: %s"
  L["Unknown profile: %s (solo, party, raid)"] = "Unbekanntes Profil: %s (solo, gruppe, raid)"
  L["Nothing in this profile yet. Type /cm to add some."] = "Noch nichts in diesem Profil. Mit /cm hinzufügen."
  L["All used up."] = "Alles aufgebraucht."
  L["Switch profile"] = "Profil wechseln"
  L["Show list"] = "Liste zeigen"
  L["Hide list"] = "Liste verstecken"
  L["Options"] = "Optionen"
  L["Hide completely"] = "Komplett verstecken"
  L["Hey! Potion Belt hides completely until you type %s."] = "Hey! Potion Belt ist komplett versteckt, bis du %s eingibst."
  L["The list comes back after the fight."] = "Die Liste kommt nach dem Kampf zurück."
  L["Automatic profile switch: on"] = "Automatischer Profilwechsel: an"
  L["Automatic profile switch: off"] = "Automatischer Profilwechsel: aus"
  L["/cm auto [on/off] - switch the profile with your group type"] = "/cm auto [on/off] - Profil passend zur Gruppenart wechseln"
  L["/cm hide / show - hide or show the list"] = "/cm hide / show - Liste verstecken oder zeigen"
  L["/cm minimap - show or hide the minimap button"] = "/cm minimap - Minimap-Knopf zeigen oder verstecken"
  L["/cm profile <solo/party/raid> - switch the list"] = "/cm profil <solo/gruppe/raid> - Liste wechseln"
  L["Left-click: use"] = "Linksklick: benutzen"
  L["Left-click: apply to main hand"] = "Linksklick: auf die Waffenhand"
  L["Right-click: apply to off hand"] = "Rechtsklick: auf die Schildhand"
  L["Lock"] = "Sperren"
  L["No consumables yet. Type /cm to add some."] = "Noch keine Consumables. Mit /cm hinzufügen."
  L["Added: %s"] = "Hinzugefügt: %s"
  L["Already in the list: %s"] = "Schon in der Liste: %s"
  L["Removed: %s"] = "Entfernt: %s"
  L["Not in the list: %s"] = "Nicht in der Liste: %s"
  L["Tracked consumables:"] = "Verfolgte Consumables:"
  L["The list is empty."] = "Die Liste ist leer."
  L["Locked."] = "Gesperrt."
  L["Unlocked: drag the list to move it."] = "Entsperrt: Liste zum Verschieben ziehen."
  L["Position reset."] = "Position zurückgesetzt."
  L["Commands:"] = "Befehle:"
  L["/cm - open the options"] = "/cm - Optionen öffnen"
  L["/cm add <name> - track a consumable (name, item ID or shift-click)"] = "/cm add <Name> - Consumable verfolgen (Name, Item-ID oder Shift-Klick)"
  L["/cm remove <name/number> - stop tracking"] = "/cm remove <Name/Nummer> - nicht mehr verfolgen"
  L["/cm list - show the list in chat"] = "/cm list - Liste im Chat zeigen"
  L["/cm lock / unlock - lock or move the list"] = "/cm lock / unlock - Liste sperren oder verschieben"
  L["/cm reset - put the list back in the middle"] = "/cm reset - Liste zurück in die Mitte"
end

---------------------------------------------------------------------------
-- Saved settings
---------------------------------------------------------------------------
local DEFAULTS = {
  locked = false,
  scale = 1.0,
  bgAlpha = 0.35,   -- list background, 0 = fully transparent
  showEmpty = true, -- show items with a count of 0
  clickUse = true,  -- locked list: left-click a row uses the item (secure button)
  lowWarn = 3,      -- count at or below this turns yellow (0 = off)
  iconSize = 20,
  profileButton = true, -- profile button above the list
  autoProfile = true,   -- switch to the solo/party/raid profile when the group type changes
  collapsed = false,    -- list hidden with the hide button (button bar stays)
  hidden = false,       -- everything hidden with the X, minimap button too (until /pb show)
  showBuffs = true,     -- show whether the item's buff is active and the time left
  -- look (Look.lua)
  style = "list",       -- "list" or "icons" (icon bar)
  showNames = true,     -- list style: item names
  flaskSplit = true,    -- flasks on top, a gold bar, then elixirs, potions & more
  groupTitles = false,  -- small titles above the groups
  fontSize = 12,
  spacing = 2,          -- gap between rows / icons
  perRow = 0,           -- icon bar: icons per line (0 = all in one line per group)
}

-- Profiles: each has its own item list. Order = order in the menu and the options tabs.
CM.PROFILES = { "solo", "party", "raid" }
CM.PROFILE_NAMES = { solo = L["Solo"], party = L["Party"], raid = L["Raid"] }

local db   -- settings shared by all characters (ConsumeManagerDB)
local char -- this character's profiles: { profile = active key, profiles = { [key] = item list } }
-- The active profile's item list (never stored a second time in the SavedVariables).
local function list() return char.profiles[char.profile] end
function CM:List() return list() end

local function initDB()
  if type(ConsumeManagerDB) ~= "table" then ConsumeManagerDB = {} end
  db = ConsumeManagerDB
  for k, v in pairs(DEFAULTS) do
    if db[k] == nil then db[k] = v end
  end
  if type(ConsumeManagerCharDB) ~= "table" then ConsumeManagerCharDB = {} end
  char = ConsumeManagerCharDB
  if type(char.profiles) ~= "table" then char.profiles = {} end
  -- Up to 0.8.0 all characters shared db.profiles (0.1/0.2: one list, db.items). Each character
  -- starts with its own copy; the old lists stay for characters that haven't logged in yet.
  local shared = type(db.profiles) == "table" and db.profiles or {}
  for _, key in ipairs(CM.PROFILES) do
    if type(char.profiles[key]) ~= "table" then
      local t = {}
      for _, e in ipairs(shared[key] or db.items or {}) do t[#t + 1] = CopyTable(e) end
      char.profiles[key] = t
    end
  end
  if not CM.PROFILE_NAMES[char.profile] then
    char.profile = CM.PROFILE_NAMES[db.profile] and db.profile or "solo"
  end
  if type(db.pos) ~= "table" then db.pos = { "CENTER", "CENTER", 300, 0 } end
  if type(db.buffDur) ~= "table" then db.buffDur = {} end -- [spellID] = buff duration seen on a real aura
  if type(db.minimap) ~= "table" then db.minimap = {} end -- { angle = degrees, hide = bool }
  if type(db.buffLink) ~= "table" then db.buffLink = {} end -- [food use spellID] = learned buff spellID
  CM.db, CM.char = db, char
end

function CM:Print(msg)
  -- Chat prints only come from player commands (never in a fight by themselves).
  DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99Potion Belt|r: " .. tostring(msg))
end

---------------------------------------------------------------------------
-- Item API (modern C_ namespaces first, old globals as fallback)
---------------------------------------------------------------------------
local Container = C_Container
local ItemAPI = C_Item
local getNumSlots = (Container and Container.GetContainerNumSlots) or GetContainerNumSlots
local getItemInfo = (ItemAPI and ItemAPI.GetItemInfo) or GetItemInfo
local getItemIcon = (ItemAPI and ItemAPI.GetItemIconByID) or GetItemIcon
local getInfoInstant = (ItemAPI and ItemAPI.GetItemInfoInstant) or GetItemInfoInstant
local getItemCooldown = (Container and Container.GetItemCooldown) or GetItemCooldown
local LAST_BAG = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4

local function slotInfo(bag, slot)
  if Container and Container.GetContainerItemInfo then
    local info = Container.GetContainerItemInfo(bag, slot)
    if info then return info.iconFileID, info.stackCount, info.hyperlink, info.itemID end
    return
  end
  local icon, count, _, _, _, _, link, _, _, id = GetContainerItemInfo(bag, slot)
  return icon, count, link, id
end

local function trim(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Removes color codes and atlas icons (e.g. quality marks) from names and links.
local function stripMarkup(s)
  s = s:gsub("|A.-|a", "")
  s = s:gsub("|c%x%x%x%x%x%x%x%x", "")
  s = s:gsub("|cn.-:", "")
  s = s:gsub("|r", "")
  return trim(s)
end

local function normalize(s)
  if type(s) ~= "string" or s == "" then return nil end
  return stripMarkup(s):lower()
end

local function nameOf(id, link)
  local name = id and getItemInfo(id)
  if not name and link then name = link:match("%[(.-)%]") end
  return name and stripMarkup(name)
end

local function iconOf(id)
  if not id then return nil end
  local ok, icon = pcall(getItemIcon, id)
  return ok and icon or nil
end

-- Text from the input box or a command: item link, "item:123", a plain ID or a name.
local function parseInput(text)
  text = trim(text or "")
  if text == "" then return nil end
  local id = tonumber(text:match("|Hitem:(%d+)")) or tonumber(text:match("^item:(%d+)"))
    or tonumber(text:match("^(%d+)$"))
  local name
  if id then
    name = nameOf(id, text:find("|H", 1, true) and text or nil)
  else
    name = stripMarkup(text)
  end
  return name, id
end

---------------------------------------------------------------------------
-- Bag scan
---------------------------------------------------------------------------
local counts = {} -- [list index] = count, rebuilt on every refresh
local countOf = setmetatable({}, { __mode = "k" }) -- [entry table] = count (rows keep their entry in a fight)
CM.bagIDs = setmetatable({}, { __mode = "k" }) -- [entry table] = { [itemID] = true } of the stacks in the bags

local function scanBags()
  local byName, byID = {}, {}
  for bag = 0, LAST_BAG do
    local n = getNumSlots(bag) or 0
    for slot = 1, n do
      local icon, count, link, id = slotInfo(bag, slot)
      if id then
        count = count or 1
        byID[id] = (byID[id] or 0) + count
        local name = nameOf(id, link)
        local key = normalize(name)
        if key then
          local e = byName[key]
          if not e then
            e = { count = 0, icon = icon, id = id, name = name, ids = {} }
            byName[key] = e
          end
          e.count = e.count + count -- items with the same name (e.g. quality ranks) add up
          e.ids[id] = true
        end
      end
    end
  end
  return byName, byID
end

function CM:GetCount(i) return counts[i] or 0 end

function CM:Refresh()
  if not db then return end
  local ok, byName, byID = pcall(scanBags)
  if ok then
    wipe(counts)
    for i, entry in ipairs(list()) do
      if not entry.name and entry.id then entry.name = nameOf(entry.id) end
      local found = entry.name and byName[normalize(entry.name)]
      if found then
        counts[i] = found.count
        entry.name = found.name -- the game's spelling
        entry.icon = found.icon
        entry.id = entry.id or found.id
        CM.bagIDs[entry] = found.ids
      else
        counts[i] = (entry.id and byID[entry.id]) or 0
        if not entry.icon then entry.icon = iconOf(entry.id) end
        CM.bagIDs[entry] = nil
      end
      countOf[entry] = counts[i]
    end
  end
  if ns.Buffs then
    ns.Buffs.collect() -- item -> buff spell
    ns.Buffs.scan()    -- real buffs, out of combat only
  end
  self:UpdateDisplay()
  if ns.RefreshOptions then ns.RefreshOptions() end
end

local pending = false
function CM:RefreshSoon()
  if pending then return end
  pending = true
  C_Timer.After(0.2, function()
    pending = false
    CM:Refresh()
  end)
end

---------------------------------------------------------------------------
-- List editing (used by the options window and slash commands)
---------------------------------------------------------------------------
local function findIndex(name, id)
  local key = normalize(name)
  for i, e in ipairs(list()) do
    if (key and normalize(e.name) == key) or (id and e.id == id) then return i end
  end
end

function CM:AddItem(text)
  local name, id = parseInput(text)
  if not name and not id then return false end
  local label = name or ("#" .. id)
  if findIndex(name, id) then
    self:Print(L["Already in the list: %s"]:format(label))
    return false
  end
  local icon = iconOf(id)
  if not id and name then
    -- a name the client already knows (item in bags or cache) gives its ID and icon right away
    local ok, iid, _, _, _, iicon = pcall(getInfoInstant, name)
    if ok and iid then id, icon, name = iid, iicon, nameOf(iid) or name end
  end
  label = name or label
  table.insert(list(), { name = name, id = id, icon = icon })
  self:Print(L["Added: %s"]:format(label))
  self:Refresh()
  return true
end

function CM:RemoveItem(i)
  local e = list()[i]
  if not e then return end
  table.remove(list(), i)
  self:Print(L["Removed: %s"]:format(e.name or ("#" .. tostring(e.id))))
  self:Refresh()
end

function CM:RemoveByText(text)
  local n = tonumber(trim(text or ""))
  if n and list()[n] then return self:RemoveItem(n) end
  local name, id = parseInput(text)
  local i = findIndex(name, id)
  if i then self:RemoveItem(i) else self:Print(L["Not in the list: %s"]:format(text or "")) end
end

function CM:MoveItem(i, dir)
  local j = i + dir
  local items = list()
  if not items[i] or not items[j] then return end
  items[i], items[j] = items[j], items[i]
  self:Refresh()
end

---------------------------------------------------------------------------
-- On-screen list
---------------------------------------------------------------------------
local PAD = 6
local display, rows = nil, {}

local function savePosition()
  local p, _, rp, x, y = display:GetPoint()
  db.pos = { p, rp, x, y }
end

-- The rows are secure buttons, which makes the list protected: in a fight it can't be moved,
-- resized, shown or hidden. Layout waits for the fight to end; only text and icons change.
local layoutPending = false

function CM:PlaceDisplay()
  if InCombatLockdown() then layoutPending = true return end
  local p = db.pos
  display:ClearAllPoints()
  display:SetPoint(p[1] or "CENTER", UIParent, p[2] or "CENTER", p[3] or 0, p[4] or 0)
end

function CM:ResetPosition()
  db.pos = { "CENTER", "CENTER", 300, 0 }
  self:PlaceDisplay()
end

local function showRowTip(row)
  local e = row.entry
  if not e then return end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  if e.id then GameTooltip:SetItemByID(e.id) else GameTooltip:SetText(e.name or "?") end
  if ns.Buffs and ns.Buffs.enchantOf(e.id) then
    GameTooltip:AddLine(L["Left-click: apply to main hand"], 0.2, 1, 0.2)
    GameTooltip:AddLine(L["Right-click: apply to off hand"], 0.2, 1, 0.2)
  else
    GameTooltip:AddLine(L["Left-click: use"], 0.2, 1, 0.2)
  end
  GameTooltip:Show()
end

-- Only called out of combat (creating and setting up secure buttons).
local function createRow()
  local row = CreateFrame("Button", nil, display.body, "SecureActionButtonTemplate")
  pcall(row.RegisterForClicks, row, "AnyUp", "AnyDown")
  row:EnableMouse(false)
  row.hl = row:CreateTexture(nil, "HIGHLIGHT")
  row.hl:SetAllPoints()
  row.hl:SetColorTexture(1, 1, 1, 0.12)
  row:SetScript("OnEnter", showRowTip)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  ns.Look.decorate(row) -- icon, name, count, buff time, buff glow
  rows[#rows + 1] = row
  return row
end

-- The X above the list opens this box. All three buttons run secure code, so it works in a fight too.
local function createHideBox(ob)
  local box = CreateFrame("Frame", nil, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  box:SetSize(340, 130)
  box:SetPoint("CENTER", 0, 120)
  box:SetFrameStrata("DIALOG")
  box:EnableMouse(true)
  box:Hide()
  ns.dialogLook(box)
  local text = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  text:SetPoint("TOP", 0, -36)
  text:SetWidth(280)
  text:SetText(L["Hey! Potion Belt hides completely until you type %s."]:format("|cffffd100/pb show|r"))

  local function button(label, x, snippet)
    local b = CreateFrame("Button", nil, box, "SecureHandlerClickTemplate, UIPanelButtonTemplate")
    b:SetSize(120, 22)
    b:SetPoint("BOTTOM", x, 20)
    b:SetText(label)
    -- not b:SetFrameRef: UIPanelButtonTemplate's OnLoad replaces the one that adds it
    SecureHandlerSetFrameRef(b, "box", box)
    SecureHandlerSetFrameRef(b, "list", display)
    b:SetAttribute("_onclick", snippet)
    return b
  end
  box.accept = button(ACCEPT, -65, [[ self:GetFrameRef("list"):Hide() self:GetFrameRef("box"):Hide() ]])
  box.accept:HookScript("OnClick", function() CM:SetHidden(true) end)
  box.cancel = button(CANCEL, 65, [[ self:GetFrameRef("box"):Hide() ]])

  local xb = CreateFrame("Button", nil, display, "SecureHandlerClickTemplate, UIPanelCloseButtonNoScripts")
  xb:SetSize(18, 18)
  xb:SetPoint("LEFT", ob, "RIGHT", 4, 0)
  xb:SetFrameRef("box", box)
  xb:SetAttribute("_onclick", [[ self:GetFrameRef("box"):Show() ]])
  xb:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(L["Hide completely"])
    GameTooltip:Show()
  end)
  xb:SetScript("OnLeave", function() GameTooltip:Hide() end)
  display.closeBtn, display.hideBox = xb, box
end

local function createDisplay()
  display = CreateFrame("Frame", "ConsumeManagerDisplay", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  display:SetFrameStrata("MEDIUM")
  display:SetClampedToScreen(true)
  display:SetMovable(true)
  display:RegisterForDrag("LeftButton")
  display:SetScript("OnDragStart", function(self)
    if not db.locked and not InCombatLockdown() then self:StartMoving() end
  end)
  display:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    savePosition()
  end)

  -- Body = background + rows. The hide button shows/hides it with secure code, so that also
  -- works in a fight; the button bar above stays.
  display.body = CreateFrame("Frame", nil, display, "SecureFrameTemplate")
  display.body:SetAllPoints()
  display.bg = display.body:CreateTexture(nil, "BACKGROUND")
  display.bg:SetAllPoints()

  -- Move mode: gold edge + a tab with a Lock button, so the unlocked state is obvious.
  display.edge = CreateFrame("Frame", nil, display, BackdropTemplateMixin and "BackdropTemplate" or nil)
  display.edge:SetPoint("TOPLEFT", -3, 3)
  display.edge:SetPoint("BOTTOMRIGHT", 3, -3)
  if display.edge.SetBackdrop then
    display.edge:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12 })
    display.edge:SetBackdropBorderColor(1, 0.82, 0)
  end

  local tab = CreateFrame("Frame", nil, display, BackdropTemplateMixin and "BackdropTemplate" or nil)
  tab:SetHeight(24)
  tab:SetPoint("BOTTOMLEFT", display, "TOPLEFT", -3, 2)
  tab:EnableMouse(true)
  if tab.SetBackdrop then
    tab:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16, edgeSize = 12,
      insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    tab:SetBackdropColor(0.08, 0.06, 0.04, 0.95)
    tab:SetBackdropBorderColor(1, 0.82, 0)
  end
  tab.label = tab:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  tab.label:SetPoint("LEFT", 8, 0)
  tab.label:SetText(L["Move mode"])
  local lock = CreateFrame("Button", nil, tab, "UIPanelButtonTemplate")
  lock:SetSize(60, 18)
  lock:SetPoint("LEFT", tab.label, "RIGHT", 8, 0)
  lock:SetText(L["Lock"])
  lock:SetScript("OnClick", function() CM:SetLocked(true) end)
  tab:SetWidth(tab.label:GetStringWidth() + 60 + 24)
  display.tab = tab

  display.empty = display.body:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  display.empty:SetPoint("TOPLEFT", PAD, -PAD)
  display.empty:SetText(L["No consumables yet. Type /cm to add some."])

  -- Profile button above the list (plain button, works locked and in a fight)
  local pb = CreateFrame("Button", nil, display, BackdropTemplateMixin and "BackdropTemplate" or nil)
  pb:SetHeight(20)
  pb:SetPoint("BOTTOMLEFT", display, "TOPLEFT", 0, 2)
  if pb.SetBackdrop then
    pb:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16, edgeSize = 10,
      insets = { left = 2, right = 2, top = 2, bottom = 2 } })
    pb:SetBackdropColor(0.08, 0.06, 0.04, 0.85)
    pb:SetBackdropBorderColor(0.6, 0.5, 0.3)
  end
  pb.text = pb:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  pb.text:SetPoint("LEFT", 8, 0)
  pb.arrow = pb:CreateTexture(nil, "ARTWORK")
  pb.arrow:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
  pb.arrow:SetSize(12, 12)
  pb.arrow:SetPoint("RIGHT", -5, -2)
  local hl = pb:CreateTexture(nil, "HIGHLIGHT")
  hl:SetPoint("TOPLEFT", 3, -3)
  hl:SetPoint("BOTTOMRIGHT", -3, 3)
  hl:SetColorTexture(1, 0.82, 0, 0.15)
  pb:SetScript("OnClick", function(self) CM:ToggleProfileMenu(self) end)
  pb:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(L["Switch profile"])
    GameTooltip:Show()
  end)
  pb:SetScript("OnLeave", function() GameTooltip:Hide() end)
  display.profileBtn = pb

  -- Hide button: secure snippet shows/hides the body (allowed in a fight too)
  local hb = CreateFrame("Button", nil, display, "SecureHandlerClickTemplate")
  hb:SetSize(18, 18)
  hb.icon = hb:CreateTexture(nil, "ARTWORK")
  hb.icon:SetAllPoints()
  local hhl = hb:CreateTexture(nil, "HIGHLIGHT")
  hhl:SetAllPoints()
  hhl:SetTexture("Interface\\Buttons\\UI-PlusButton-Hilight")
  hhl:SetBlendMode("ADD")
  hb:SetFrameRef("body", display.body)
  hb:SetAttribute("_onclick", [[
    local body = self:GetFrameRef("body")
    if body:IsShown() then body:Hide() else body:Show() end
  ]])
  hb:HookScript("OnClick", function()
    db.collapsed = not display.body:IsShown()
    CM:PaintHideButton()
  end)
  hb:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(db.collapsed and L["Show list"] or L["Hide list"])
    GameTooltip:Show()
  end)
  hb:SetScript("OnLeave", function() GameTooltip:Hide() end)
  display.hideBtn = hb

  -- Options button: plain button, sits next to the hide button and moves with it
  local ob = CreateFrame("Button", nil, display)
  ob:SetSize(16, 16)
  ob:SetPoint("LEFT", hb, "RIGHT", 4, 0)
  local gear = ob:CreateTexture(nil, "ARTWORK")
  gear:SetAllPoints()
  gear:SetTexture("Interface\\Icons\\INV_Misc_Gear_01")
  gear:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  ob:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  ob:SetScript("OnClick", function() ns.ToggleOptions() end)
  ob:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(L["Options"])
    GameTooltip:Show()
  end)
  ob:SetScript("OnLeave", function() GameTooltip:Hide() end)
  createHideBox(ob)

  CM:PlaceDisplay()
end

-- Minus = list shown (click hides), plus = hidden (click shows). Texture only: fine in a fight.
function CM:PaintHideButton()
  local shown = display.body:IsShown()
  display.hideBtn.icon:SetTexture(shown and "Interface\\Buttons\\UI-MinusButton-Up"
    or "Interface\\Buttons\\UI-PlusButton-Up")
end

function CM:SetCollapsed(on)
  db.collapsed = on and true or false
  self:UpdateDisplay()
end

-- Everything off the screen, minimap button too. In a fight the list follows afterwards
-- (the box hides it right away with secure code).
function CM:SetHidden(on)
  db.hidden = on and true or false
  if ns.UpdateMinimapButton then ns.UpdateMinimapButton() end
  self:UpdateDisplay()
end

---------------------------------------------------------------------------
-- Profiles
---------------------------------------------------------------------------
local shownProfile -- profile the rows were last laid out for (differs while a switch waits for the fight to end)
local menu

local function buildMenu()
  menu = CreateFrame("Frame", nil, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  menu:SetFrameStrata("DIALOG")
  menu:SetClampedToScreen(true)
  menu:EnableMouse(true)
  menu:Hide()
  if menu.SetBackdrop then
    menu:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16, edgeSize = 12,
      insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    menu:SetBackdropColor(0.08, 0.06, 0.04, 0.95)
    menu:SetBackdropBorderColor(1, 0.82, 0)
  end
  local title = menu:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  title:SetPoint("TOPLEFT", 10, -8)
  title:SetText(L["Switch profile"])
  menu.buttons = {}
  for i, key in ipairs(CM.PROFILES) do
    local b = CreateFrame("Button", nil, menu)
    b:SetSize(140, 20)
    b:SetPoint("TOPLEFT", 6, -22 - (i - 1) * 20)
    b.check = b:CreateTexture(nil, "ARTWORK")
    b.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    b.check:SetSize(16, 16)
    b.check:SetPoint("LEFT", 2, 0)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    b.text:SetPoint("LEFT", 22, 0)
    b.text:SetText(CM.PROFILE_NAMES[key])
    b.count = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    b.count:SetPoint("RIGHT", -6, 0)
    b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    b:SetScript("OnClick", function()
      menu:Hide()
      CM:SetProfile(key)
    end)
    b.key = key
    menu.buttons[i] = b
  end
  menu:SetSize(152, 22 + #CM.PROFILES * 20 + 8)
  -- closes by itself once the mouse has left menu and button for a second
  menu:SetScript("OnUpdate", function(self, elapsed)
    if self:IsMouseOver() or (self.owner and self.owner:IsMouseOver()) then
      self.away = 0
    else
      self.away = (self.away or 0) + elapsed
      if self.away > 1 then self:Hide() end
    end
  end)
end

function CM:ToggleProfileMenu(owner)
  if not menu then buildMenu() end
  if menu:IsShown() then menu:Hide() return end
  for _, b in ipairs(menu.buttons) do
    b.check:SetShown(b.key == char.profile)
    b.count:SetText(#char.profiles[b.key])
  end
  menu.owner, menu.away = owner, 0
  menu:ClearAllPoints()
  menu:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -2)
  menu:Show()
end

function CM:SetProfile(key)
  if not db or not self.PROFILE_NAMES[key] then return false end
  char.profile = key
  self:Refresh()
  return true
end

-- Automatic switch: only when the group type changes, so a manual pick stays until then.
local lastGroup
local function groupType()
  if IsInRaid and IsInRaid() then return "raid" end
  if IsInGroup and IsInGroup() then return "party" end
  return "solo"
end

function CM:CheckGroup(force)
  if not db or not db.autoProfile then
    lastGroup = nil
    return
  end
  local ok, g = pcall(groupType)
  if not ok then return end
  if force or g ~= lastGroup then
    lastGroup = g
    if char.profile ~= g then self:SetProfile(g) end
  end
end

function CM:SetAutoProfile(on)
  db.autoProfile = on and true or false
  self:CheckGroup(true)
  if ns.RefreshOptions then ns.RefreshOptions() end
end

-- Name on the profile button; orange while the switch waits for the end of a fight.
local function paintProfileButton()
  local pb = display.profileBtn
  pb.text:SetText(CM.PROFILE_NAMES[char.profile])
  if shownProfile and shownProfile ~= char.profile then
    pb.text:SetTextColor(1, 0.5, 0.1)
  else
    pb.text:SetTextColor(1, 0.82, 0)
  end
end

local function entryInfo(entry)
  return countOf[entry] or 0, ns.Buffs and ns.Buffs.of(entry) or nil
end

-- Text, colors and icon of a row: allowed in combat too.
local function paintRow(row)
  local c, buff = entryInfo(row.entry)
  ns.Look.paint(row, row.entry, c, buff)
end

-- Buff times only (4x per second from Buffs.lua; fine in a fight).
function CM:PaintBuffs()
  if not display or not ns.Buffs then return end
  for _, row in ipairs(rows) do
    if row.entry and row:IsShown() then ns.Look.paintBuff(row, ns.Buffs.of(row.entry)) end
  end
end

-- The game takes one click per use and addons can't queue it, so a click during the global cooldown
-- is lost: show when an item is ready again (the item cooldown includes the GCD; fine in a fight).
local function paintCooldown(row)
  local id = row.entry.id
  if id then ns.Look.paintCooldown(row, getItemCooldown(id)) else ns.Look.paintCooldown(row) end
end

function CM:PaintCooldowns()
  for _, row in ipairs(rows) do
    if row.entry then pcall(paintCooldown, row) end
  end
end

-- Secure action of a row (out of combat only). By name, so every quality rank is found.
local function setRowAction(row, on)
  local entry = row.entry
  local item = entry and (entry.name or (entry.id and ("item:" .. entry.id)))
  if on and item then
    row:SetAttribute("type1", "item")
    row:SetAttribute("item1", item)
  else
    row:SetAttribute("type1", nil)
    row:SetAttribute("item1", nil)
  end
  -- Oils, poisons ...: the game's button code then clicks the weapon for us ("target-slot").
  local weapon = on and item and ns.Buffs and ns.Buffs.enchantOf(entry.id)
  row:SetAttribute("target-slot1", weapon and INVSLOT_MAINHAND or nil)
  row:SetAttribute("type2", weapon and "item" or nil)
  row:SetAttribute("item2", weapon and item or nil)
  row:SetAttribute("target-slot2", weapon and INVSLOT_OFFHAND or nil)
  row:EnableMouse(on and item and true or false)
end

local liveCanvas -- the on-screen list for ns.Look.layout (rows = the secure buttons)

function CM:UpdateDisplay()
  if not display then return end
  if InCombatLockdown() then
    layoutPending = true
    for _, row in ipairs(rows) do
      if row.entry and row:IsShown() then paintRow(row) end
    end
    paintProfileButton()
    if ns.RefreshPreview then ns.RefreshPreview() end -- plain frames: fine in a fight
    return
  end
  layoutPending = false
  shownProfile = char.profile
  local unlocked = not db.locked
  local clickable = db.locked and db.clickUse
  display:SetScale(db.scale)
  display.bg:SetColorTexture(0, 0, 0, db.bgAlpha)
  display:EnableMouse(unlocked) -- locked = click-through (except the rows when click-to-use is on)
  display.edge:SetShown(unlocked)
  display.tab:SetShown(unlocked)

  -- Button bar: [profile v] [-] [options] [x]
  local pb, hb = display.profileBtn, display.hideBtn
  pb:SetShown(db.profileButton)
  paintProfileButton()
  pb:SetWidth(pb.text:GetStringWidth() + 32)
  hb:ClearAllPoints()
  display.tab:ClearAllPoints()
  if db.profileButton then
    hb:SetPoint("LEFT", pb, "RIGHT", 3, 0)
    display.tab:SetPoint("BOTTOMLEFT", pb, "TOPLEFT", -3, 2)
  else
    hb:SetPoint("BOTTOMLEFT", display, "TOPLEFT", 0, 3)
    display.tab:SetPoint("BOTTOMLEFT", hb, "TOPLEFT", -3, 2)
  end
  display.body:SetShown(not db.collapsed)
  self:PaintHideButton()

  local visible = {}
  for i, entry in ipairs(list()) do
    if db.showEmpty or (counts[i] or 0) > 0 then visible[#visible + 1] = entry end
  end
  liveCanvas = liveCanvas or { frame = display.body, rows = rows, newRow = createRow, seps = {}, titles = {} }
  local w, h, used = ns.Look.layout(liveCanvas, visible, entryInfo)
  for i = 1, #rows do setRowAction(rows[i], i <= used and clickable) end
  self:PaintCooldowns() -- rows may show another item now

  if used == 0 then
    -- the list always stays (button bar = the way back); the hide button gets it out of the way
    display.empty:SetText(#list() > 0 and L["All used up."]
      or L["Nothing in this profile yet. Type /cm to add some."])
    display.empty:Show()
    display:SetSize(display.empty:GetStringWidth() + 2 * PAD, display.empty:GetStringHeight() + 2 * PAD)
  else
    display.empty:Hide()
    display:SetSize(math.max(w, 80), h)
  end
  display:SetShown(not db.hidden)
  if ns.RefreshPreview then ns.RefreshPreview() end
end

function CM:SetLocked(on)
  db.locked = on and true or false
  self:UpdateDisplay()
  if ns.RefreshOptions then ns.RefreshOptions() end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
CM:RegisterEvent("ADDON_LOADED")
CM:SetScript("OnEvent", function(self, event, arg1)
  if event == "ADDON_LOADED" then
    if arg1 ~= ADDON_NAME then return end
    self:UnregisterEvent("ADDON_LOADED")
    initDB()
    createDisplay()
    self:RegisterEvent("PLAYER_ENTERING_WORLD")
    self:RegisterEvent("BAG_UPDATE_DELAYED")
    self:RegisterEvent("BAG_UPDATE_COOLDOWN")
    self:RegisterEvent("SPELL_UPDATE_COOLDOWN")
    self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    self:RegisterEvent("PLAYER_REGEN_ENABLED")
    self:RegisterEvent("GROUP_ROSTER_UPDATE")
    if ns.InitOptions then pcall(ns.InitOptions) end
    if ns.UpdateMinimapButton then ns.UpdateMinimapButton() end
    self:Refresh()
  elseif event == "BAG_UPDATE_COOLDOWN" or event == "SPELL_UPDATE_COOLDOWN" then
    self:PaintCooldowns()
  elseif event == "GROUP_ROSTER_UPDATE" then
    self:CheckGroup()
  elseif event == "PLAYER_ENTERING_WORLD" then
    self:CheckGroup() -- first time after login/reload: pick the profile for the current group
    self:Refresh()
  elseif event == "GET_ITEM_INFO_RECEIVED" then
    self:RefreshSoon() -- item names/icons that were not cached yet
  elseif event == "PLAYER_REGEN_ENABLED" then
    if layoutPending then
      self:PlaceDisplay()
      self:UpdateDisplay()
    end
  else
    self:Refresh()
  end
end)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
SLASH_CONSUMEMANAGER1 = "/cm"
SLASH_CONSUMEMANAGER2 = "/consumemanager"
SLASH_CONSUMEMANAGER3 = "/pb"
SlashCmdList.CONSUMEMANAGER = function(msg)
  if not db then return end
  local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
  cmd = (cmd or ""):lower()
  if cmd == "" or cmd == "options" or cmd == "config" then
    if ns.ToggleOptions then ns.ToggleOptions() end
  elseif cmd == "add" then
    CM:AddItem(rest)
  elseif cmd == "remove" or cmd == "del" then
    CM:RemoveByText(rest)
  elseif cmd == "profile" or cmd == "profil" then
    local aliases = { solo = "solo", party = "party", group = "party", gruppe = "party", raid = "raid" }
    local arg = rest:lower()
    if arg ~= "" then
      local key = aliases[arg]
      if not key then CM:Print(L["Unknown profile: %s (solo, party, raid)"]:format(rest)) return end
      CM:SetProfile(key)
    end
    CM:Print(L["Profile: %s"]:format(CM.PROFILE_NAMES[char.profile]))
  elseif cmd == "list" then
    CM:Print(L["Profile: %s"]:format(CM.PROFILE_NAMES[char.profile]))
    if #list() == 0 then CM:Print(L["The list is empty."]) return end
    CM:Print(L["Tracked consumables:"])
    for i, e in ipairs(list()) do
      CM:Print(("%d. %s: %d"):format(i, e.name or ("#" .. tostring(e.id)), counts[i] or 0))
    end
  elseif cmd == "minimap" then
    if ns.SetMinimapButton then
      ns.SetMinimapButton(db.minimap.hide and true or false)
      CM:Print(db.minimap.hide and L["Minimap button: off (/cm minimap brings it back)"] or L["Minimap button: on"])
    end
  elseif cmd == "hide" then
    CM:SetCollapsed(true)
  elseif cmd == "show" then
    db.collapsed = false
    CM:SetHidden(false)
    if InCombatLockdown() then CM:Print(L["The list comes back after the fight."]) end
  elseif cmd == "auto" then
    local arg = rest:lower()
    CM:SetAutoProfile(arg == "on" or (arg ~= "off" and not db.autoProfile))
    CM:Print(db.autoProfile and L["Automatic profile switch: on"] or L["Automatic profile switch: off"])
  elseif cmd == "lock" then
    CM:SetLocked(true)
    CM:Print(L["Locked."])
  elseif cmd == "unlock" then
    CM:SetLocked(false)
    CM:Print(L["Unlocked: drag the list to move it."])
  elseif cmd == "reset" then
    CM:ResetPosition()
    CM:Print(L["Position reset."])
  else
    CM:Print(L["Commands:"])
    CM:Print(L["/cm - open the options"])
    CM:Print(L["/cm add <name> - track a consumable (name, item ID or shift-click)"])
    CM:Print(L["/cm remove <name/number> - stop tracking"])
    CM:Print(L["/cm profile <solo/party/raid> - switch the list"])
    CM:Print(L["/cm auto [on/off] - switch the profile with your group type"])
    CM:Print(L["/cm hide / show - hide or show the list"])
    CM:Print(L["/cm minimap - show or hide the minimap button"])
    CM:Print(L["/cm list - show the list in chat"])
    CM:Print(L["/cm lock / unlock - lock or move the list"])
    CM:Print(L["/cm reset - put the list back in the middle"])
  end
end
