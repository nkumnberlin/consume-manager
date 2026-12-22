-- Potion Belt: is the item's buff active, and for how long?
-- Forever blocks aura reading for addons in combat (see DotWatch AGENTS.md), so:
--  * out of combat: read the real buff (exact time left), learn its duration
--  * in combat: start our own timer from the player's own cast (UNIT_SPELLCAST_SUCCEEDED,
--    readable in combat) with the learned duration, else the one in the spell's tooltip
--  * after combat: read the real buffs again (corrects early removal or a wrong guess)
-- Item -> buff: the item's use spell (C_Item.GetItemSpell).
-- Food: the use spell is only the eating aura; the buff ("Well Fed") is another spell. Eating
-- happens out of combat, so auras are readable: on the first meal we watch for a new long buff
-- (name "Well Fed"/"Satt"/... or the duration from the food's tooltip) and store the link
-- food spell -> buff spell (db.buffLink). From then on the food shows that buff.
-- Oils, sharpening stones, poisons ...: not an aura but an enchant on the weapon (ENCHANTS below).

local ADDON_NAME, ns = ...
local CM, L = ns.CM, ns.L

if GetLocale() == "deDE" then
  L["on"] = "an"
end

local B = {}
ns.Buffs = B

local getItemSpell = (C_Item and C_Item.GetItemSpell) or GetItemSpell
local Auras = C_UnitAuras

local active = {}    -- [spellID or "e" .. enchantID] = { expires = GetTime() time (0 = no end), duration = sec }
local tracked = {}   -- [buff spellID] = spell name for a by-name lookup (true = by ID only)
local castInfo = {}  -- [item use spellID] = { food = bool }: own casts we react to
local spellsOf = setmetatable({}, { __mode = "k" }) -- [entry] = { key in active, ... }

-- [item use spellID] = weapon enchant ID: oils, stones, poisons, Spellstone/Firestone, imbue scrolls,
-- fishing lures. All item spells with effect 54 or 360 in the client table SpellEffect (wago.tools,
-- build 1.60.1.71542); items new in a later build need a line here.
local ENCHANTS = {
  [758] = 1803, [2823] = 7, [2824] = 8, [2826] = 10, [2827] = 11, [2828] = 40, [2829] = 13,
  [2830] = 14, [3112] = 19, [3113] = 20, [3114] = 21, [3408] = 22, [3594] = 25, [3595] = 26,
  [5761] = 35, [6650] = 42, [8087] = 263, [8088] = 264, [8089] = 266, [8090] = 265, [8532] = 264,
  [8679] = 323, [8686] = 324, [8688] = 325, [8693] = 23, [9092] = 265, [9900] = 483, [9903] = 484,
  [11202] = 603, [11338] = 623, [11339] = 624, [11340] = 625, [11355] = 626, [11356] = 627,
  [11399] = 643, [13219] = 703, [13225] = 704, [13226] = 705, [13227] = 706, [16138] = 1643,
  [16622] = 1703, [17945] = 1823, [17947] = 1824, [17949] = 1825, [22756] = 2506, [25117] = 2623,
  [25118] = 2624, [25119] = 2626, [25120] = 2625, [25121] = 2627, [25122] = 2628, [25123] = 2629,
  [25351] = 2630, [28891] = 2684, [28898] = 2685, [430392] = 7098, [439462] = 7254,
  [439464] = 7255, [439465] = 7256, [458821] = 7542, [463868] = 7602, [471401] = 7644,
  [1214171] = 7651, [1237152] = 8059, [1237156] = 8060, [1237159] = 8061, [1265220] = 263,
  [1295720] = 8700, [1296225] = 8698, [1302217] = 8708, [1302219] = 8706, [1302227] = 8707,
  [1302283] = 8709, [1302284] = 8710, [1302304] = 8713, [1302305] = 8714, [1302306] = 8711,
  [1302307] = 8712, [1302308] = 8715, [1302310] = 8718, [1302311] = 8716, [1302312] = 8717,
  [1331725] = 8773,
}

local getInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant

local function itemSpell(id)
  if not id then return end
  local ok, name, spellID = pcall(getItemSpell, id)
  if ok and spellID then return spellID, name end
end

-- The weapon enchant an item applies, or nil.
function B.enchantOf(itemID)
  return ENCHANTS[itemSpell(itemID) or 0]
end

local function describe(spellID)
  if C_Spell and C_Spell.GetSpellDescription then return C_Spell.GetSpellDescription(spellID) end
  if GetSpellDescription then return GetSpellDescription(spellID) end
end

-- Food: item subclass "Food & Drink" or a "well fed" text in the use spell's tooltip.
local FOOD_WORDS = { "well fed", "wohlgenährt", "satt ", "сытост" }
local foodCache = {}
function B.isFood(itemID, spellID)
  if foodCache[itemID] ~= nil then return foodCache[itemID] end
  local ok, _, _, _, _, _, classID, subClassID = pcall(getInfoInstant, itemID)
  if ok and classID == 0 and subClassID == 5 then
    foodCache[itemID] = true
    return true
  end
  local okd, text = pcall(describe, spellID)
  if okd and type(text) == "string" and text ~= "" then
    text = text:lower()
    for _, w in ipairs(FOOD_WORDS) do
      if text:find(w, 1, true) then
        foodCache[itemID] = true
        return true
      end
    end
    foodCache[itemID] = false -- tooltip loaded and no hint: decided
  end
  return false
end

-- Called by Core:Refresh: which spells belong to the active profile's items.
function B.collect()
  wipe(tracked)
  wipe(castInfo)
  local links = CM.db.buffLink
  for _, entry in ipairs(CM:List()) do
    local list, seen = {}, {}
    local function addBuff(s, name)
      if s and not seen[s] then
        seen[s] = true
        list[#list + 1] = s
        if tracked[s] == nil or tracked[s] == true then tracked[s] = name or true end
      end
    end
    local function addItem(id)
      local s, name = itemSpell(id)
      if not s then return end
      if ENCHANTS[s] then
        list[#list + 1] = "e" .. ENCHANTS[s]
        return
      end
      local food = B.isFood(id, s)
      castInfo[s] = { food = food }
      if not food then addBuff(s, name) end -- food's own aura is just "eating"
      if links[s] then addBuff(links[s]) end -- learned buff (by ID only)
    end
    addItem(entry.id)
    local ids = CM.bagIDs[entry]
    if ids then for id in pairs(ids) do addItem(id) end end -- quality ranks may have their own spells
    spellsOf[entry] = list
  end
end

---------------------------------------------------------------------------
-- Duration from the spell tooltip ("for 1 hour", "Lasts 2 min", "30 Sek. lang")
---------------------------------------------------------------------------
local UNITS = {
  sec = 1, secs = 1, second = 1, seconds = 1, sek = 1, sekunde = 1, sekunden = 1,
  min = 60, mins = 60, minute = 60, minutes = 60, minuten = 60,
  hour = 3600, hours = 3600, hr = 3600, hrs = 3600, std = 3600, stunde = 3600, stunden = 3600,
}

-- In this order: "While you are not moving for 3 sec, ... Lasts for 1.5 min" lasts 90 seconds.
local N = "(%d+[.,]?%d*) (%a+)"
local DURATIONS = {
  "lasts for " .. N, "lasts up to " .. N, "lasts " .. N, "for the next " .. N, "for " .. N,
  -- "hält bis zu", "hält", "für": lower() may change the bytes of an umlaut
  "h[\128-\255]+lt bis zu " .. N, "h[\128-\255]+lt " .. N, N .. "%.? lang", "f[\128-\255]+r " .. N,
}

function B.parseDuration(text)
  if type(text) ~= "string" then return end
  text = text:gsub("\194\160", " "):lower() -- non-breaking spaces
  for _, pattern in ipairs(DURATIONS) do
    local n, unit = text:match(pattern)
    local mult = unit and UNITS[unit]
    if mult then return tonumber((n:gsub(",", "."))) * mult end
  end
end

local function durationOf(spellID)
  local learned = CM.db.buffDur[spellID]
  if learned then return learned end
  local ok, text = pcall(describe, spellID)
  if ok then return B.parseDuration(text) end
end

---------------------------------------------------------------------------
-- Real buffs (out of combat only)
---------------------------------------------------------------------------
-- Hidden in a fight, but also out of combat during a boss encounter or a battleground. A lookup
-- then finds nothing, which must not count as "buff gone".
local function aurasHidden()
  return InCombatLockdown() or (C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret())
end

local function auraFor(spellID)
  if not Auras then return end
  local a
  if Auras.GetPlayerAuraBySpellID then a = Auras.GetPlayerAuraBySpellID(spellID) end
  local name = tracked[spellID]
  if not a and Auras.GetAuraDataBySpellName and type(name) == "string" then
    a = Auras.GetAuraDataBySpellName("player", name, "HELPFUL")
  end
  return a
end

local function readOne(spellID)
  local a = auraFor(spellID)
  if a then
    local dur, exp = a.duration or 0, a.expirationTime or 0
    active[spellID] = { expires = exp, duration = dur }
    if dur > 0 then CM.db.buffDur[spellID] = dur end
  else
    active[spellID] = nil
  end
end

function B.scan()
  B.readWeapons()
  if aurasHidden() or not Auras then return end
  for spellID in pairs(tracked) do pcall(readOne, spellID) end
end

---------------------------------------------------------------------------
-- Weapon enchants: read from the weapons, so one applied earlier shows too. Not marked secret,
-- so also in combat.
---------------------------------------------------------------------------
local getEnchants = C_Item and C_Item.GetWeaponEnchantInfo

function B.readWeapons()
  if not getEnchants then return end
  local now, found = GetTime(), {}
  local ok = pcall(function()
    for _, slot in pairs(Enum.WeaponSlot) do
      for _, e in ipairs(getEnchants(slot) or {}) do
        if e.hasEnchant and e.enchantType ~= Enum.ItemEnchantType.Permanent then
          local key, left = "e" .. e.enchantID, e.timeLeft or 0 -- milliseconds
          local expires = left > 0 and now + left / 1000 or 0
          -- same enchant on both weapons: what ends first
          if not found[key] or expires < found[key].expires then found[key] = { expires = expires } end
        end
      end
    end
  end)
  if not ok then return end -- hidden after all: the timers keep running
  for key in pairs(active) do
    if type(key) == "string" then active[key] = nil end
  end
  for key, a in pairs(found) do active[key] = a end
end

---------------------------------------------------------------------------
-- Learning a food's buff (out of combat: eating is never in a fight)
---------------------------------------------------------------------------
local WELL_FED = { ["well fed"] = true, ["wohlgenährt"] = true, ["satt"] = true, ["сытость"] = true,
  ["进食充分"] = true, ["吃飽喝足"] = true }
local learn -- { spell = food use spell, untilT, before = { [spellID] = expirationTime }, want = sec }

local function eachHelpful(fn)
  if not (Auras and Auras.GetAuraDataByIndex) then return end
  for i = 1, 80 do
    local a = Auras.GetAuraDataByIndex("player", i, "HELPFUL")
    if not a then break end
    fn(a)
  end
end

function B.startLearning(spellID)
  if aurasHidden() or CM.db.buffLink[spellID] then return end
  local before = {}
  pcall(eachHelpful, function(a) before[a.spellId] = a.expirationTime or 0 end)
  local okd, text = pcall(describe, spellID)
  learn = { spell = spellID, untilT = GetTime() + 45, before = before,
    want = okd and B.parseDuration(text) or nil }
end

-- A new (or refreshed) long buff after the meal: by its name, or by the duration in the tooltip.
local function learnStep()
  if not learn then return end
  if GetTime() > learn.untilT then learn = nil return end
  local db = CM.db
  local known = type(db.wellFedName) == "string" and db.wellFedName:lower() or nil
  local found
  eachHelpful(function(a)
    if found or a.spellId == learn.spell then return end
    local old = learn.before[a.spellId]
    if old and (a.expirationTime or 0) <= old + 5 then return end -- was there already, not refreshed
    local dur = a.duration or 0
    if dur < 60 then return end
    local name = type(a.name) == "string" and a.name:lower() or ""
    local byName = (known and name == known) or WELL_FED[name]
    local byDur = learn.want and math.abs(dur - learn.want) <= 2
    if byName or byDur then found = a end
  end)
  if not found then return end
  db.buffLink[learn.spell] = found.spellId
  if type(found.name) == "string" then db.wellFedName = found.name end
  db.buffDur[found.spellId] = found.duration
  learn = nil
  CM:Refresh() -- collect() picks up the link, scan() reads the buff
end

function B.learnStep()
  if aurasHidden() then return end
  pcall(learnStep)
end

-- Own cast of a listed item's spell: start the timer (in combat this is the only source).
-- Food: no timer (the buff comes after 10 s of eating); learn its buff if still unknown.
function B.onCast(spellID)
  local info = castInfo[spellID]
  if not info then return end
  if info.food then
    B.startLearning(spellID)
    return
  end
  local dur = durationOf(spellID)
  if not dur or dur <= 0 then return end -- no buff (e.g. a healing potion)
  active[spellID] = { expires = GetTime() + dur, duration = dur }
  CM:PaintBuffs()
end

-- The running buff of a list entry (the one that lasts longest), or nil.
function B.of(entry)
  local list = spellsOf[entry]
  if not list then return end
  local now, best = GetTime(), nil
  for _, s in ipairs(list) do
    local a = active[s]
    if a then
      if a.expires == 0 then return a end
      if a.expires > now and (not best or a.expires > best.expires) then best = a end
    end
  end
  return best
end

-- Drawing lives in Look.lua (shared with the options preview).
function B.format(left) return ns.Look.format(left) end

---------------------------------------------------------------------------
-- Events and the 4-per-second time update
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
local scanPending = false
local function scanSoon()
  if scanPending then return end
  scanPending = true
  C_Timer.After(0.2, function()
    scanPending = false
    if not CM.db then return end
    B.learnStep() -- a food buff that just appeared
    B.scan()
    CM:PaintBuffs()
  end)
end

ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self, event, unit, _, spellID)
  if event == "PLAYER_LOGIN" then
    if self.RegisterUnitEvent then
      self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
      self:RegisterUnitEvent("UNIT_AURA", "player")
    else
      self:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
      self:RegisterEvent("UNIT_AURA")
    end
    self:RegisterEvent("PLAYER_REGEN_ENABLED")
    if C_Secrets then self:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED") end
    if getEnchants then
      self:RegisterEvent("WEAPON_ENCHANT_CHANGED")
      self:RegisterEvent("WEAPON_SLOT_CHANGED")
    end
    scanSoon()
  elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
    if unit == "player" and CM.db then pcall(B.onCast, spellID) end
  elseif event == "WEAPON_ENCHANT_CHANGED" or event == "WEAPON_SLOT_CHANGED" then
    if CM.db then
      B.readWeapons()
      CM:PaintBuffs()
    end
  elseif event == "UNIT_AURA" then
    -- the payload is secret in combat; out of combat a change means: read the buffs again
    if unit == "player" and not InCombatLockdown() then scanSoon() end
  else -- fight over or buffs readable again: correct the guesses made meanwhile
    scanSoon()
  end
end)

local acc = 0
ev:SetScript("OnUpdate", function(_, elapsed)
  acc = acc + elapsed
  if acc < 0.25 then return end
  acc = 0
  if CM.db and CM.db.showBuffs then CM:PaintBuffs() end
end)
