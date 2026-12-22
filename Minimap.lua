-- Potion Belt minimap button (same look as DotWatch's): a potion icon in the classic
-- round tracking border, dragged around the minimap. Left-click: options, right-click: lock/unlock.

local ADDON_NAME, ns = ...
local CM, L = ns.CM, ns.L

if GetLocale() == "deDE" then
  L["Left-click: options"] = "Linksklick: Optionen"
  L["Right-click: lock / unlock the list"] = "Rechtsklick: Liste sperren / entsperren"
  L["Drag: move this button"] = "Ziehen: Knopf verschieben"
  L["Minimap button: on"] = "Minimap-Knopf: an"
  L["Minimap button: off (/cm minimap brings it back)"] = "Minimap-Knopf: aus (/cm minimap holt ihn zurück)"
end

local ICON = "Interface\\Icons\\INV_Potion_54"
local mm

local function place()
  local a = math.rad(CM.db.minimap.angle or 220)
  local r = (Minimap:GetWidth() / 2) + 10
  mm:ClearAllPoints()
  mm:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

local function create()
  if mm or not Minimap then return end
  mm = CreateFrame("Button", "ConsumeManagerMinimapButton", Minimap)
  mm:SetSize(31, 31)
  mm:SetFrameStrata("MEDIUM")
  mm:SetFrameLevel(8)
  mm:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  mm:RegisterForDrag("LeftButton")
  mm:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  local overlay = mm:CreateTexture(nil, "OVERLAY")
  overlay:SetSize(53, 53)
  overlay:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  overlay:SetPoint("TOPLEFT")
  local bg = mm:CreateTexture(nil, "BACKGROUND")
  bg:SetSize(20, 20)
  bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
  bg:SetPoint("TOPLEFT", 7, -5)
  local icon = mm:CreateTexture(nil, "ARTWORK")
  icon:SetSize(17, 17)
  icon:SetTexture(ICON)
  icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
  icon:SetPoint("TOPLEFT", 7, -6)
  mm.icon = icon

  mm:SetScript("OnClick", function(_, button)
    if button == "RightButton" then
      CM:SetLocked(not CM.db.locked)
      -- no chat print in a fight (chat fading there got blamed on DotWatch in dungeons)
      if not InCombatLockdown() then
        CM:Print(CM.db.locked and L["Locked."] or L["Unlocked: drag the list to move it."])
      end
    elseif ns.ToggleOptions then
      ns.ToggleOptions()
    end
  end)
  mm:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
      local mx, my = Minimap:GetCenter()
      local px, py = GetCursorPosition()
      local s = Minimap:GetEffectiveScale()
      CM.db.minimap.angle = math.deg(math.atan2(py / s - my, px / s - mx))
      place()
    end)
  end)
  mm:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  mm:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Potion Belt", 1, 0.82, 0)
    GameTooltip:AddLine(L["Left-click: options"], 1, 1, 1)
    GameTooltip:AddLine(L["Right-click: lock / unlock the list"], 1, 1, 1)
    GameTooltip:AddLine(L["Drag: move this button"], 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  mm:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- Shows or hides the button after the setting (called at login and from the options).
function ns.UpdateMinimapButton()
  local db = CM.db
  if not db then return end
  if type(db.minimap) ~= "table" then db.minimap = {} end
  if db.minimap.hide or db.hidden then
    if mm then mm:Hide() end
    return
  end
  pcall(create)
  if mm then
    place()
    mm:Show()
  end
end

function ns.SetMinimapButton(on)
  CM.db.minimap.hide = not on
  ns.UpdateMinimapButton()
  if ns.RefreshOptions then ns.RefreshOptions() end
end
