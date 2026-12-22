"""Buff timer and hide box checks: uv run --with lupa python tests/check.py

Runs the addon in Lua 5.1 against a small stub of the WoW API. The game has the last word.
"""
import pathlib
from lupa import lua51

ROOT = pathlib.Path(__file__).resolve().parent.parent
lua = lua51.LuaRuntime()
for f in ROOT.glob("*.lua"):
    lua.eval("function(s, n) assert(loadstring(s, n)) end")(f.read_text("utf-8"), f.name)

lua.execute(r"""
NOW, COMBAT, HIDDEN, AURA, TEXT = 100, false, false, nil, ""
GetTime = function() return NOW end
GetLocale = function() return "enUS" end
InCombatLockdown = function() return COMBAT end
wipe = function(t) for k in pairs(t) do t[k] = nil end end
C_Timer = { After = function(_, f) f() end }
C_Item = { GetItemSpell = function(id) return "Potion", id end,
  GetItemInfoInstant = function(id) return id, "", "", "", 1, 0, 1 end }
C_Spell = { GetSpellDescription = function() return TEXT end }
C_Secrets = { ShouldAurasBeSecret = function() return COMBAT or HIDDEN end }
-- as in the game: hidden buffs are "not found", not an error
C_UnitAuras = { GetPlayerAuraBySpellID = function() if not COMBAT and not HIDDEN then return AURA end end }
CreateFrame = function()
  EV = { RegisterEvent = function() end, RegisterUnitEvent = function() end,
    SetScript = function(self, k, f) self[k] = f end }
  return EV
end
ENTRY = { id = 1 }
CM = { db = { buffDur = {}, buffLink = {} }, bagIDs = {}, List = function() return { ENTRY } end,
  PaintBuffs = function() end }
ns = { CM = CM, L = {} }
""")
lua.eval("function(s) assert(loadstring(s, 'Buffs.lua'))('ConsumeManager', ns) end")((ROOT / "Buffs.lua").read_text("utf-8"))

parse = lua.eval("ns.Buffs.parseDuration")
for text, want in {
    "Increases Attack Power by 75 for 30 sec.": 30,
    "Absorbs 2600 fire damage.  Lasts 2 min.": 120,
    "Immune to physical attacks for the next 6 sec.": 6,
    "Increases armor by 1000 for 1.5 min.": 90,
    "While you are not moving for 3 sec, enemies may reveal a trail. Lasts for 1.5 min.": 90,
    "One dose is spread within 8 yds. Lasts up to 20 sec.": 20,
    "Erhöht die Angriffskraft 30\u00a0Sek. lang um 75.": 30,
    "Absorbiert 2600 Punkt(e) Feuerschaden. Hält 2 Min. lang an.": 120,
    "Erhöht die Rüstung 1,5 Min. lang um 1000.": 90,
    "Wenn Ihr Euch 3 Sek. lang nicht bewegt, ... Hält 1,5 Min. lang an.": 90,
    "Erhöht Eure Verständnisfähigkeit für 1 Std. um 15.": 3600,
    "Restores 1500 mana.": None,
}.items():
    assert parse(text) == want, (text, parse(text), want)

lua.execute(r"""
local B = ns.Buffs
local function left() local a = B.of(ENTRY) return a and a.expires - NOW end
TEXT = "Absorbs 2600 fire damage.  Lasts 2 min."
B.collect()

COMBAT = true -- potion in a fight: timer from the tooltip, kept by the rescans
EV:OnEvent("UNIT_SPELLCAST_SUCCEEDED", "player", nil, 1)
B.scan()
assert(left() == 120, "no timer in combat")

COMBAT, HIDDEN, NOW = false, true, 130 -- out of combat, encounter still running: buffs hidden
EV:OnEvent("PLAYER_REGEN_ENABLED")
assert(left() == 90, "timer lost while buffs are hidden")

HIDDEN, AURA = false, { duration = 120, expirationTime = 215 } -- readable: the real time
EV:OnEvent("ADDON_RESTRICTION_STATE_CHANGED", 1, 0)
assert(left() == 85 and CM.db.buffDur[1] == 120, "real time not read")

AURA = nil -- really gone
EV:OnEvent("UNIT_AURA", "player")
assert(left() == nil, "ended buff still shown")
""")

# X button: the whole addon in TOC order. The stub blocks insecure changes to protected frames in combat.
lua = lua51.LuaRuntime()
lua.execute(r"""
COMBAT, SECURE = false, false
local W = {}
local function guard(f)
  assert(SECURE or not COMBAT or not f.protected, "blocked: insecure change of a protected frame in combat")
end
function W:Show() guard(self) self.shown = true end
function W:Hide() guard(self) self.shown = false end
function W:SetShown(on) guard(self) self.shown = on and true or false end
function W:IsShown() return self.shown end
for _, k in ipairs({ "SetPoint", "ClearAllPoints", "SetSize", "SetScale", "SetAttribute", "EnableMouse" }) do
  W[k] = guard
end
function W:SetAttribute(k, v) guard(self) self.attr[k] = v end
function SecureHandlerSetFrameRef(self, k, f) guard(self) self.refs[k] = f end
function W:GetFrameRef(k) return self.refs[k] end
function W:SetScript(k, f) self.scripts[k] = f end
function W:HookScript(k, f)
  local old = self.scripts[k]
  self.scripts[k] = function(...) if old then old(...) end f(...) end
end
local zero = function() return 0 end
local meta = { __index = function(_, k) return W[k] or (type(k) == "string" and k:match("^%u") and zero) or nil end }
function CreateFrame(_, name, parent, template)
  local f = setmetatable({ shown = true, attr = {}, refs = {}, scripts = {}, parent = parent }, meta)
  if template and template:find("Secure") then
    local p = f
    while p do p.protected = true p = p.parent end
  end
  -- as in the game: UIPanelButtonTemplate's OnLoad replaces the one that adds SetFrameRef
  if template and template:find("SecureHandler") then
    f.SetFrameRef = not template:find("UIPanelButtonTemplate") and SecureHandlerSetFrameRef or false
  end
  if name then _G[name] = f end
  return f
end
function W:CreateTexture() return CreateFrame() end
W.CreateFontString = W.CreateTexture
function CLICK(b)
  if b.attr._onclick then
    SECURE = true
    assert(loadstring("local self = ... " .. b.attr._onclick))(b)
    SECURE = false
  end
  if b.scripts.OnClick then b.scripts.OnClick(b, "LeftButton") end
end
UIParent, Minimap, GameTooltip, DEFAULT_CHAT_FRAME = CreateFrame(), CreateFrame(), CreateFrame(), CreateFrame()
UIParent.parent, Minimap.parent = nil, nil
GetTime, GetLocale = zero, function() return "enUS" end
InCombatLockdown = function() return COMBAT end
wipe = function(t) for k in pairs(t) do t[k] = nil end end
CopyTable = function(t) return t end
CooldownFrame_Set = function() end
C_Timer = { After = function() end }
C_Container = { GetContainerNumSlots = zero, GetItemCooldown = zero }
C_Item = { GetItemInfo = function() end, GetItemIconByID = function() end, GetItemInfoInstant = function() end,
  GetItemSpell = function() end }
SlashCmdList, ACCEPT, CANCEL = {}, "Accept", "Cancel"
ns = {}
""")
load = lua.eval("function(s, n) assert(loadstring(s, n))('ConsumeManager', ns) end")
for line in (ROOT / "ConsumeManager.toc").read_text("utf-8").splitlines():
    if line.strip().endswith(".lua"):
        load((ROOT / line.strip()).read_text("utf-8"), line.strip())
lua.execute(r"""
local CM = ns.CM
local function event(e, a) CM.scripts.OnEvent(CM, e, a) end
event("ADDON_LOADED", "ConsumeManager")
local list, mm = ConsumeManagerDisplay, ConsumeManagerMinimapButton
local box = list.hideBox
local function state(l, b, m, what)
  assert(list.shown == l and box.shown == b and mm.shown == m, what)
end
state(true, false, true, "start")
CLICK(list.closeBtn) state(true, true, true, "X opens the box")
CLICK(box.cancel) state(true, false, true, "cancel changes nothing")
assert(not CM.db.hidden)
CLICK(list.closeBtn) CLICK(box.accept) state(false, false, false, "accept hides everything")
event("PLAYER_ENTERING_WORLD") state(false, false, false, "stays hidden")
SlashCmdList.CONSUMEMANAGER("show") state(true, false, true, "/pb show")

COMBAT = true
CLICK(list.closeBtn) CLICK(box.accept) state(false, false, false, "accept in combat")
SlashCmdList.CONSUMEMANAGER("show") state(false, false, true, "/pb show in combat waits")
COMBAT = false
event("PLAYER_REGEN_ENABLED") state(true, false, true, "back after the fight")
assert(SLASH_CONSUMEMANAGER3 == "/pb")
""")
print("ok")
