-- Potion Belt look: one renderer for the on-screen list and the options preview.
-- Styles: "list" (icon, name, buff time, count) and "icons" (icon bar, count on the icon,
-- buff time below). Optional groups: flasks on top, a gold bar, then elixirs, potions & more.

local ADDON_NAME, ns = ...
local CM, L = ns.CM, ns.L

if GetLocale() == "deDE" then
  L["Flasks"] = "Fläschchen"
  L["Elixirs, potions & more"] = "Elixiere, Tränke & mehr"
  L["Flask of the Titans"] = "Fläschchen der Titanen"
  L["Flask of Supreme Power"] = "Fläschchen der höchsten Macht"
  L["Elixir of the Mongoose"] = "Elixier des Mungos"
  L["Elixir of Giants"] = "Elixier der Riesen"
  L["Major Healing Potion"] = "Erstklassiger Heiltrank"
  L["Greater Fire Protection Potion"] = "Großer Feuerschutztrank"
end

local Look = {}
ns.Look = Look

Look.PAD = 6
Look.BUFF_W = 46 -- list style: width of the buff time column ("59:59", "1h 00m")
local UNKNOWN_ICON = 134400
local TITLE_H = 14

---------------------------------------------------------------------------
-- Flasks: item subclass "Flask" or the word in the name; the player can override per item
---------------------------------------------------------------------------
local getInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local FLASK_WORDS = { "flask", "fläschchen", "ляг" } -- en, de, ru ("Фляга")
local autoCache = setmetatable({}, { __mode = "k" })

function Look.autoFlask(entry)
  local cached = autoCache[entry]
  if cached ~= nil then return cached end
  local yes = false
  if entry.id and getInfoInstant then
    local ok, _, _, _, _, _, classID, subClassID = pcall(getInfoInstant, entry.id)
    if ok and classID == 0 and subClassID == 3 then yes = true end -- Consumable > Flask
  end
  if not yes and type(entry.name) == "string" then
    local n = entry.name:lower()
    for _, w in ipairs(FLASK_WORDS) do
      if n:find(w, 1, true) then yes = true break end
    end
  end
  if entry.id or yes then autoCache[entry] = yes end -- decided once the item is known
  return yes
end

-- entry.flask: true/false set by the player, nil = automatic
function CM:IsFlask(entry)
  if entry.flask ~= nil then return entry.flask end
  return Look.autoFlask(entry)
end

function Look.groups(entries)
  if not CM.db.flaskSplit then return { { items = entries } } end
  local flasks, rest = {}, {}
  for _, e in ipairs(entries) do
    if CM:IsFlask(e) then flasks[#flasks + 1] = e else rest[#rest + 1] = e end
  end
  local groups = {}
  if #flasks > 0 then groups[#groups + 1] = { title = L["Flasks"], items = flasks } end
  if #rest > 0 then groups[#groups + 1] = { title = L["Elixirs, potions & more"], items = rest } end
  return groups
end

---------------------------------------------------------------------------
-- Row parts (the row frame itself comes from the caller: secure button or plain frame)
---------------------------------------------------------------------------
function Look.decorate(row)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  row.cd = CreateFrame("Cooldown", nil, row, "CooldownFrameTemplate") -- GCD / item cooldown sweep
  row.cd:SetAllPoints(row.icon)
  row.cd:SetHideCountdownNumbers(true) -- too big for these icons
  local top = CreateFrame("Frame", nil, row) -- keeps glow and texts above the sweep
  top:SetAllPoints()
  top:SetFrameLevel(row.cd:GetFrameLevel() + 1)
  row.glow = top:CreateTexture(nil, "OVERLAY")
  row.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
  row.glow:SetBlendMode("ADD")
  row.glow:SetVertexColor(0.3, 1, 0.3)
  row.glow:SetAlpha(0)
  row.count = top:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  row.time = top:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  row.name = top:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  row.name:SetJustifyH("LEFT")
  row.name:SetWordWrap(false)
  row.fonts = {
    name = { row.name:GetFont() }, time = { row.time:GetFont() }, count = { row.count:GetFont() },
  }
end

local function setFont(region, f, size)
  if f and f[1] then pcall(region.SetFont, region, f[1], size, f[3]) end
end

-- Positions of the parts for a style (out of combat only for the live list).
function Look.styleRow(row, style)
  local db = CM.db
  local size, fs = db.iconSize, db.fontSize
  setFont(row.name, row.fonts.name, fs)
  setFont(row.time, row.fonts.time, fs - 2)
  setFont(row.count, row.fonts.count, fs + 2)
  for _, r in ipairs({ row.icon, row.glow, row.count, row.time, row.name }) do r:ClearAllPoints() end
  row.icon:SetSize(size, size)
  row.glow:SetSize(size * 1.9, size * 1.9)
  row.glow:SetPoint("CENTER", row.icon, "CENTER", 0, 0)
  if style == "icons" then
    row.icon:SetPoint("TOP", row, "TOP", 0, 0)
    row.count:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", 2, -1)
    row.count:SetJustifyH("RIGHT")
    row.time:SetPoint("TOP", row.icon, "BOTTOM", 0, -1)
    row.time:SetWidth(size + 20)
    row.time:SetJustifyH("CENTER")
    row.name:Hide()
  else
    row.icon:SetPoint("LEFT", row, "LEFT", 0, 0)
    row.count:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    row.count:SetJustifyH("RIGHT")
    row.time:SetPoint("RIGHT", row.count, "LEFT", -6, 0)
    row.time:SetWidth(Look.BUFF_W)
    row.time:SetJustifyH("RIGHT")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetShown(db.showNames)
  end
end

---------------------------------------------------------------------------
-- Painting (text, colors, textures, alpha: fine in a fight)
---------------------------------------------------------------------------
function Look.countColor(c)
  if c <= 0 then return 1, 0.25, 0.25 end
  local warn = CM.db.lowWarn
  if warn > 0 and c <= warn then return 1, 0.82, 0 end
  return 1, 1, 1
end

function Look.format(left)
  left = math.floor(left + 0.5)
  if left >= 3600 then
    return ("%dh %02dm"):format(math.floor(left / 3600), math.floor((left % 3600) / 60))
  elseif left >= 60 then
    return ("%d:%02d"):format(math.floor(left / 60), left % 60)
  end
  return ("%ds"):format(left)
end

-- a = running buff { expires, duration } or nil
function Look.paintBuff(row, a)
  if not CM.db.showBuffs or not a then
    row.time:SetText("")
    row.glow:SetAlpha(0)
    return
  end
  row.glow:SetAlpha(1)
  if a.expires == 0 then
    row.time:SetText(L["on"])
    row.time:SetTextColor(0.3, 1, 0.3)
    return
  end
  local left = a.expires - GetTime()
  row.time:SetText(Look.format(left))
  if left <= 10 then
    row.time:SetTextColor(1, 0.25, 0.25)
  elseif left <= 60 then
    row.time:SetTextColor(1, 0.82, 0)
  else
    row.time:SetTextColor(0.3, 1, 0.3)
  end
end

-- Cooldown as in Blizzard's bags: sweep, or a dark icon while the cooldown waits to start (enable = 0).
function Look.paintCooldown(row, start, duration, enable)
  CooldownFrame_Set(row.cd, start, duration, enable)
  local v = (duration or 0) > 0 and enable == 0 and 0.4 or 1
  row.icon:SetVertexColor(v, v, v)
end

function Look.paint(row, entry, count, buff)
  local dim = count > 0 and 1 or 0.6
  row.icon:SetTexture(entry.icon or UNKNOWN_ICON)
  row.icon:SetDesaturated(count <= 0)
  row.name:SetText(entry.name or ("#" .. tostring(entry.id)))
  row.name:SetTextColor(dim, dim, dim)
  row.count:SetText(count)
  row.count:SetTextColor(Look.countColor(count))
  Look.paintBuff(row, buff)
end

---------------------------------------------------------------------------
-- Layout. canvas = { frame, rows, newRow(), seps, titles }; info(entry) -> count, buff.
-- Positions are our own numbers (top-left based). Returns width, height, rows used.
---------------------------------------------------------------------------
local function getSep(canvas, n)
  local s = canvas.seps[n]
  if not s then
    s = canvas.frame:CreateTexture(nil, "ARTWORK")
    s:SetColorTexture(1, 0.82, 0, 0.55)
    s:SetHeight(1)
    canvas.seps[n] = s
  end
  return s
end

local function getTitle(canvas, n)
  local t = canvas.titles[n]
  if not t then
    t = canvas.frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    t:SetJustifyH("LEFT")
    canvas.titles[n] = t
  end
  return t
end

function Look.layout(canvas, entries, info)
  local db = CM.db
  local style = db.style == "icons" and "icons" or "list"
  local PAD, gap, size = Look.PAD, db.spacing, db.iconSize
  local groups = Look.groups(entries)
  local showTitles = db.flaskSplit and db.groupTitles
  local nRow, nSep, nTitle = 0, 0, 0
  local y, titleW, lineW = -PAD, 0, 0
  local nameW, countW = 0, 22 -- room for 3 digits, counts can grow in a fight
  local cellW = db.showBuffs and math.max(size, 36) or size
  local cellH = size + (db.showBuffs and (db.fontSize + 2) or 0)

  for gi, g in ipairs(groups) do
    if gi > 1 then -- the bar between flasks and the rest
      nSep = nSep + 1
      local s = getSep(canvas, nSep)
      y = y - 4
      s:ClearAllPoints()
      s:SetPoint("TOPLEFT", canvas.frame, "TOPLEFT", PAD, y)
      s:Show()
      y = y - 5
    end
    if showTitles then
      nTitle = nTitle + 1
      local t = getTitle(canvas, nTitle)
      t:SetText(g.title)
      t:ClearAllPoints()
      t:SetPoint("TOPLEFT", canvas.frame, "TOPLEFT", PAD, y)
      t:Show()
      titleW = math.max(titleW, t:GetStringWidth())
      y = y - TITLE_H
    end
    local perRow = (style == "icons" and db.perRow > 0) and db.perRow or #g.items
    local col = 0
    for k, e in ipairs(g.items) do
      nRow = nRow + 1
      local row = canvas.rows[nRow] or canvas.newRow()
      row.entry = e
      Look.styleRow(row, style)
      local count, buff = info(e)
      Look.paint(row, e, count, buff)
      row:ClearAllPoints()
      if style == "icons" then
        if col == perRow then
          col = 0
          y = y - cellH - gap
        end
        row:SetSize(cellW, cellH)
        row:SetPoint("TOPLEFT", canvas.frame, "TOPLEFT", PAD + col * (cellW + gap), y)
        col = col + 1
        lineW = math.max(lineW, col * (cellW + gap) - gap)
      else
        row:SetHeight(size)
        row:SetPoint("TOPLEFT", canvas.frame, "TOPLEFT", PAD, y)
        y = y - size - gap
        if db.showNames then nameW = math.max(nameW, row.name:GetStringWidth()) end
        countW = math.max(countW, row.count:GetStringWidth())
      end
      row:Show()
    end
    if style == "icons" then
      if #g.items > 0 then y = y - cellH end
    else
      y = y + gap -- no gap after the last row
    end
  end

  local innerW
  if style == "icons" then
    innerW = lineW
  else
    innerW = size + 8 + (db.showNames and (nameW + 8) or 0)
      + (db.showBuffs and (Look.BUFF_W + 6) or 0) + countW
    for i = 1, nRow do canvas.rows[i]:SetWidth(innerW) end
  end
  innerW = math.max(innerW, titleW, 40)
  for i = 1, nSep do canvas.seps[i]:SetWidth(innerW) end
  for i = nSep + 1, #canvas.seps do canvas.seps[i]:Hide() end
  for i = nTitle + 1, #canvas.titles do canvas.titles[i]:Hide() end
  for i = nRow + 1, #canvas.rows do
    canvas.rows[i].entry = nil
    canvas.rows[i]:Hide()
  end
  return innerW + 2 * PAD, -y + PAD, nRow
end

---------------------------------------------------------------------------
-- Preview (options window): plain frames, sample items in every state
---------------------------------------------------------------------------
local SAMPLE = {
  { name = "Flask of the Titans", icon = "Interface\\Icons\\INV_Potion_62", flask = true, count = 2, left = 4920 },
  { name = "Flask of Supreme Power", icon = "Interface\\Icons\\INV_Potion_41", flask = true, count = 1 },
  { name = "Elixir of the Mongoose", icon = "Interface\\Icons\\INV_Potion_32", count = 4, left = 2530 },
  { name = "Elixir of Giants", icon = "Interface\\Icons\\INV_Potion_61", count = 3, left = 9 },
  { name = "Major Healing Potion", icon = "Interface\\Icons\\INV_Potion_54", count = 12 },
  { name = "Greater Fire Protection Potion", icon = "Interface\\Icons\\INV_Potion_24", count = 0 },
}

function Look.newPreview(parent)
  local canvas = { rows = {}, seps = {}, titles = {} }
  canvas.frame = CreateFrame("Frame", nil, parent)
  canvas.bg = canvas.frame:CreateTexture(nil, "BACKGROUND")
  canvas.bg:SetAllPoints()
  canvas.newRow = function()
    local r = CreateFrame("Frame", nil, canvas.frame)
    Look.decorate(r)
    canvas.rows[#canvas.rows + 1] = r
    return r
  end
  canvas.entries = {}
  for i, s in ipairs(SAMPLE) do
    canvas.entries[i] = { name = L[s.name], icon = s.icon, flask = s.flask or false, sample = s }
  end
  return canvas
end

function Look.drawPreview(canvas)
  local db = CM.db
  local now = GetTime()
  local shown = {}
  for _, e in ipairs(canvas.entries) do
    if db.showEmpty or e.sample.count > 0 then shown[#shown + 1] = e end
  end
  local w, h = Look.layout(canvas, shown, function(e)
    local s = e.sample
    return s.count, s.left and { expires = now + s.left, duration = s.left } or nil
  end)
  canvas.frame:SetSize(w, h)
  canvas.frame:SetScale(db.scale)
  canvas.bg:SetColorTexture(0, 0, 0, db.bgAlpha)
  return w, h
end
