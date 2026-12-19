// CRT_Modules/Markers/Bar.lua, Markers/BarTab.lua and Bindings.xml: the marker bar. Its buttons are the game's secure
// action buttons, made once out of combat with the attributes Blizzard's SecureTemplates.lua reads (raidtarget and
// worldmarker), and a stand-in of those two actions (the same lookups and branches, lines 582-621 on wow-ui-source live)
// shows what each click, right-click and Shift-click calls. The world markers map to the game's world marker numbers.
// The bar shows per Show when (leader or assist, any group, always), never while off; a secret or failing group read
// counts as no; it greys out in a raid without lead or assist; in combat nothing on the protected frame or its buttons
// is shown, hidden, moved, scaled, sized or given an attribute until PLAYER_REGEN_ENABLED, and a login in combat builds
// it after. The layouts (rows, one column each, one row, names on or off) hold every button inside the frame without
// overlap; Size scales it. Then the key bindings (Bindings.xml and their BINDING_ globals), the defaults, the .toc, the
// QoL tab's controls and what they save, and the What's on row.
// Usage: node run_marker_bar.js <addon folder>
const fs = require('fs');
const path = require('path');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const themeLua = require('./theme_stub');
const root = process.argv[2];
const read = (f) => fs.readFileSync(path.join(root, f), 'utf8');

const harness = themeLua(root) + require('./placement_stub')(root) + `
local barSrc, tabSrc, splitSrc = ...
local fails, passes = 0, 0
local function check(ok, what) if ok then passes = passes + 1 else fails = fails + 1 print("FAIL " .. what) end end

-- A secret: issecretvalue says so, and any comparison or truth-test use raises an error where it can.
local secretMeta = {}
local function boom() error("a secret value was compared") end
for _, k in ipairs({ "__lt", "__le", "__eq", "__add", "__concat", "__len" }) do secretMeta[k] = boom end
local function secret() return setmetatable({}, secretMeta) end
issecretvalue = function(v) return type(v) == "table" and getmetatable(v) == secretMeta end

local inCombat = false
InCombatLockdown = function() return inCombat end
-- every call that a protected frame refuses in combat, made on the bar or a secure button while in combat
local PROTECTED = { Show = true, Hide = true, SetShown = true, SetPoint = true, ClearAllPoints = true, SetScale = true,
  SetSize = true, SetWidth = true, SetHeight = true, SetAttribute = true, RegisterForClicks = true, EnableMouse = true }
local refused = {}

local made = {}
local mouseOver -- the frame the mouse is over (IsMouseOver)
local function region(kind, template, parent, name)
  local r = { kind = kind, template = template, parent = parent, name = name, shown = true, scripts = {}, attrs = {},
    pts = {}, w = 0, h = 0, scale = 1, children = {} }
  local m = {}
  function m.SetScript(self, k, fn) self.scripts[k] = fn end
  function m.GetScript(self, k) return self.scripts[k] end
  function m.HookScript(self, k, fn) local old = self.scripts[k] self.scripts[k] = function(...) if old then old(...) end fn(...) end end
  function m.Show(self) self.shown = true end
  function m.Hide(self) self.shown = false end
  function m.SetShown(self, v) self.shown = v and true or false end
  function m.IsShown(self) return self.shown end
  function m.IsVisible(self) local f = self while f do if not f.shown then return false end f = f.parent end return true end
  function m.SetPoint(self, p, rel, rp, x, y)
    if type(rel) == "number" then rel, rp, x, y = self.parent, p, rel, rp end
    self.pts[#self.pts + 1] = { point = p, rel = rel, rp = rp or p, x = x or 0, y = y or 0 }
  end
  function m.ClearAllPoints(self) self.pts = {} end
  function m.GetPoint(self) local p = self.pts[1] if p then return p.point, p.rel, p.rp, p.x, p.y end end
  function m.SetSize(self, w, h) self.w, self.h = w, h end
  function m.SetWidth(self, w) self.w = w end
  function m.SetHeight(self, h) self.h = h end
  function m.GetWidth(self) return self.w end
  function m.GetHeight(self) return self.h end
  function m.SetScale(self, s) self.scale = s end
  function m.GetScale(self) return self.scale end
  function m.GetEffectiveScale(self) return self.scale end
  function m.SetText(self, t) self.text = t end
  function m.GetText(self) return self.text end
  function m.GetStringWidth(self) return #(self.text or "") * 7 end
  function m.GetStringHeight(self) return 12 end
  function m.SetTexture(self, t) self.texture = t self.atlas = nil end
  function m.SetAtlas(self, a) self.atlas = a self.texture = nil end
  function m.SetDesaturated(self, v) self.desaturated = v and true or false end
  function m.SetAlpha(self, a) self.alpha = a end
  function m.GetAlpha(self) return self.alpha or 1 end
  function m.SetColorTexture(self, r, g, b, a) self.color = { r, g, b, a or 1 } end
  function m.SetBackdropColor(self, r, g, b, a) self.bgColor = { r, g, b, a or 1 } end
  function m.SetBackdropBorderColor(self, r, g, b, a) self.edgeColor = { r, g, b, a or 1 } end
  function m.IsMouseOver(self) return mouseOver == self end
  function m.SetAttribute(self, k, v) self.attrs[k] = v end
  -- Frame:GetAttribute(prefix, name, suffix) in the order warcraft.wiki.gg API_Frame_GetAttribute gives
  function m.GetAttribute(self, a, b, c)
    if b == nil then return self.attrs[a] end
    for _, key in ipairs({ a .. b .. c, "*" .. b .. c, a .. b .. "*", "*" .. b .. "*", b }) do
      if self.attrs[key] ~= nil then return self.attrs[key] end
    end
  end
  function m.RegisterForClicks(self, ...) self.clicks = { ... } end
  function m.RegisterEvent(self, e) self.events = self.events or {} self.events[e] = true end
  function m.CreateTexture(self) local t = region("Texture", nil, self) return t end
  function m.CreateFontString(self, _, _, tmpl) local t = region("FontString", tmpl, self) return t end
  function m.GetParent(self) return self.parent end
  function m.IsProtected(self) return self.protected and true or false end
  function m.GetFrameLevel() return 1 end
  local mt = { __index = function(t, k)
    local fn = m[k] or (type(k) == "string" and k:find("^%u") and function() end) or nil
    if fn and PROTECTED[k] and inCombat and rawget(t, "protected") then
      return function(self, ...) refused[#refused + 1] = (rawget(self, "name") or rawget(self, "kind")) .. ":" .. k return fn(self, ...) end
    end
    return fn
  end }
  return setmetatable(r, mt)
end
local created = 0
CreateFrame = function(kind, name, parent, template)
  local f = region(kind, template, parent, name)
  if inCombat and template and template:find("Secure") then created = created + 1 end
  if template and template:find("SecureActionButtonTemplate") then
    -- a secure button and every frame it sits in are protected (warcraft.wiki.gg SecureActionButtonTemplate)
    f.protected = true
    local p = parent
    while p and p ~= UIParent do rawset(p, "protected", true) p = p.parent end
  end
  made[#made + 1] = f
  if name then _G[name] = f end
  return f
end
UIParent = region("Frame")
UIParent.w, UIParent.h = 1920, 1080
GetCursorPosition = function() return 0, 0 end
C_Texture = { GetAtlasInfo = function(a) return a == "GM-raidMarker-remove" and { width = 32 } or nil end }

-- group state
local grouped, raid, leader, assist = false, false, false, false
IsInGroup = function() return grouped end
IsInRaid = function() return raid end
UnitIsGroupLeader = function(u) assert(u == "player") return leader end
UnitIsGroupAssistant = function(u) assert(u == "player") return assist end

-- the marking calls the secure actions make
local calls = {}
local targetMark -- the marker on your target
local function log(s) calls[#calls + 1] = s end
SetRaidTarget = function(unit, i) log("SetRaidTarget(" .. unit .. "," .. i .. ")") targetMark = i ~= 0 and i or nil end
GetRaidTargetIndex = function() return targetMark end
RemoveRaidTargets = function() log("RemoveRaidTargets()") end
PlaceRaidMarker = function(i) log("PlaceRaidMarker(" .. tostring(i) .. ")") end
ClearRaidMarker = function(i) log("ClearRaidMarker(" .. tostring(i) .. ")") end
-- the world markers on the ground: placing one makes it active, clearing takes it (or all of them) off
local active = {}
IsRaidMarkerActive = function(i) return active[i] == true end
local placeLog, clearLog = PlaceRaidMarker, ClearRaidMarker
PlaceRaidMarker = function(i) placeLog(i) active[i] = true end
ClearRaidMarker = function(i) clearLog(i) if i == nil then active = {} else active[i] = nil end end

-- A stand-in for SecureActionButton_OnClick reaching SECURE_ACTIONS.raidtarget and .worldmarker (Blizzard_FrameXML/
-- SecureTemplates.lua, wow-ui-source live): SecureButton_GetModifiedAttribute's prefix and suffix, the unit check, the
-- two actions' branches as written there.
local prefix = "" -- the modifiers held: alt-, ctrl-, shift-, in that order (SecureButton_GetModifierPrefix)
local function attr(b, name, button)
  local suffix = button == "LeftButton" and "1" or button == "RightButton" and "2" or ""
  local v = b:GetAttribute(prefix, name, suffix)
  return v
end
local function click(b, button)
  button = button or "LeftButton"
  local unit = attr(b, "unit", button)
  if unit and unit ~= "none" then return "no unit" end -- (a set unit that doesn't exist stops the click)
  local t = attr(b, "type", button)
  local marker = tonumber(attr(b, "marker", button))
  local action = attr(b, "action", button) or "toggle"
  if t == "raidtarget" then
    unit = unit or "target"
    marker = marker or 1
    if action == "set" and GetRaidTargetIndex(unit) ~= marker then SetRaidTarget(unit, marker)
    elseif action == "clear" then SetRaidTarget(unit, 0)
    elseif action == "clear-all" then RemoveRaidTargets()
    elseif action == "toggle" then
      if GetRaidTargetIndex(unit) == marker then SetRaidTarget(unit, 0) else SetRaidTarget(unit, marker) end
    end
  elseif t == "worldmarker" then
    if action == "set" then PlaceRaidMarker(marker or 1)
    elseif action == "clear" then ClearRaidMarker(marker)
    elseif action == "toggle" then marker = marker or 1 if IsRaidMarkerActive(marker) then ClearRaidMarker(marker) else PlaceRaidMarker(marker) end end
  end
end
-- mods: true for Shift, or the prefix itself ("ctrl-", "alt-ctrl-shift-")
local function clicked(b, button, mods)
  calls = {}
  prefix = mods == true and "shift-" or mods or ""
  click(b, button)
  prefix = ""
  return table.concat(calls, " ")
end

-- the tooltip
local tip = { lines = {} }
GameTooltip = setmetatable({}, { __index = function(_, k)
  if k == "SetText" then return function(_, t) tip.lines = { t } end end
  if k == "AddLine" then return function(_, t, r, g, b) tip.lines[#tip.lines + 1] = t tip.last = { r, g, b } end end
  return function() end
end })

local CRT = { db = { qol = { markerBar = { enabled = false, rows = "both", show = "lead", layout = "rows", size = 100, labels = true, locked = false, title = true, rowNames = "full", iconSize = 24, spacing = 2, clear = true, background = 75, border = true, iconFrames = false, fade = false, dimUnplaced = true } } } }
CRT.UI = {}
CRT_THEME(CRT, CRT.UI)
CRT_PLACEMENT(CRT)
local UI = CRT.UI
local previews, layers = {}, {}
function UI:RegisterLayer(key, f) layers[key] = f end
function UI:RegisterPreview(key, fn) previews[key] = fn end
function UI.ResetButton(parent) return region("Button", nil, parent) end
local fontFns = {}
function UI:OnFonts(fn) fontFns[#fontFns + 1] = fn end
local printed = {}
function CRT:Print(t) printed[#printed + 1] = t end
local s = CRT.db.qol.markerBar

-- loading sets the key binding names, and makes no frame but its event frame (nothing secure before PLAYER_LOGIN)
local before = #made
assert(load(barSrc, "Bar.lua"))("CowfeeRaidTools", CRT)
local Bar = CRT.MarkerBar
check(Bar ~= nil, "CRT.MarkerBar exists")
check(#made == before + 1, "loading makes only the event frame: " .. (#made - before))
local events = made[#made]
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED", "PLAYER_REGEN_ENABLED" }) do
  check(events.events and events.events[e], "it listens to " .. e)
end
local function fire(e) events.scripts.OnEvent(events, e) end
check(BINDING_HEADER_COWFEERAIDTOOLS == "Cowfee Raid Tools", "the key bindings section is named Cowfee Raid Tools")
check(_G["BINDING_NAME_CLICK CowfeeRaidToolsWorldMarker8:LeftButton"] == "World marker: Skull", "world marker 8's binding name: " .. tostring(_G["BINDING_NAME_CLICK CowfeeRaidToolsWorldMarker8:LeftButton"]))
check(_G["BINDING_NAME_CLICK CowfeeRaidToolsWorldMarkerClear:LeftButton"] == "Clear all world markers", "the clear-all binding's name")

-- a login in combat builds nothing secure; combat ending builds it
inCombat = true
fire("PLAYER_LOGIN")
check(created == 0 and Bar.Parts().frame == nil, "a login in combat makes no secure button")
check(Bar.Parts().pending, "it waits for combat to end")
inCombat = false
fire("PLAYER_REGEN_ENABLED")
local p = Bar.Parts()
local f = p.frame
check(f ~= nil, "combat ending builds the bar")
check(layers.markerbar == f, "the bar is on its own layer (UI:RegisterLayer)")
check(f.protected, "the bar is protected: it holds secure buttons")
-- a fresh profile (the defaults: off) has no bar on screen, whatever Show when and the group say, until it is turned on
s.show = "always"
grouped, leader = true, true
fire("GROUP_ROSTER_UPDATE")
check(not f.shown, "a fresh profile: no bar, even shown Always as a group leader")
s.show = "lead"
fire("PLAYER_ENTERING_WORLD")
check(not f.shown, "a fresh profile: no bar as a leader with Show when's default")
check(Bar:SetEnabled(true) and f.shown and s.enabled == true, "turned on, the leader's bar shows")
grouped, leader = false, false
fire("GROUP_ROSTER_UPDATE")

-- the buttons and their attributes ----------------------------------------------------------------------
local T, W = p.target.buttons, p.world.buttons
check(#T == 9 and #W == 9, "eight markers and a clear button in each row: " .. #T .. ", " .. #W)
local ICON_NAMES = { "Star", "Circle", "Diamond", "Triangle", "Moon", "Square", "Cross", "Skull" }
local WORLD = { 5, 6, 3, 2, 7, 1, 4, 8 } -- star 5, circle 6, diamond 3, triangle 2, moon 7, square 1, cross 4, skull 8
for _, b in ipairs(T) do
  check(b.template == "SecureActionButtonTemplate", "a target button is a secure action button")
  check(b.clicks and #b.clicks == 2, "a target button takes up and down clicks")
  check(b.scripts.OnClick == nil, "the template's OnClick is never replaced")
  check(b.attrs.unit == nil, "no unit attribute: the action marks your target, and clear-all needs none")
end
for i = 1, 8 do
  local b = T[i]
  check(b.icon.texture == 137000 + i, "target " .. i .. " shows raid target icon " .. (137000 + i))
  targetMark = nil
  check(clicked(b) == "SetRaidTarget(target," .. i .. ")", "click target " .. ICON_NAMES[i] .. ": on your target")
  check(clicked(b) == "SetRaidTarget(target,0)", "click it again: taken off")
  targetMark = i
  check(clicked(b, "RightButton") == "SetRaidTarget(target,0)", "right-click target " .. ICON_NAMES[i] .. ": taken off")
end
check(T[9].icon.atlas == "GM-raidMarker-remove", "the clear button shows the game's remove icon")
check(clicked(T[9]) == "SetRaidTarget(target,0)", "click target clear: your target's marker off")
check(clicked(T[9], "LeftButton", true) == "RemoveRaidTargets()", "Shift-click target clear: every target marker off")
check(clicked(T[9], "RightButton") == "SetRaidTarget(target,0)", "right-click target clear: your target's marker off")
for i = 1, 8 do
  local b = W[i]
  check(b.template == "SecureActionButtonTemplate" and b.scripts.OnClick == nil, "a world button is a secure action button")
  check(b.name == "CowfeeRaidToolsWorldMarker" .. i and _G[b.name] == b, "world button " .. i .. " has the binding's name")
  check(b.icon.texture == 137000 + i, "world " .. i .. " shows raid target icon " .. (137000 + i))
  check(clicked(b) == "PlaceRaidMarker(" .. WORLD[i] .. ")", "click world " .. ICON_NAMES[i] .. ": places world marker " .. WORLD[i] .. ": " .. clicked(b))
  check(clicked(b, "RightButton") == "ClearRaidMarker(" .. WORLD[i] .. ")", "right-click world " .. ICON_NAMES[i] .. ": removes it")
  check(clicked(b, "LeftButton", true) == "PlaceRaidMarker(" .. WORLD[i] .. ")", "Shift-click world " .. ICON_NAMES[i] .. " places it too")
end
check(W[9].name == "CowfeeRaidToolsWorldMarkerClear" and _G.CowfeeRaidToolsWorldMarkerClear == W[9], "the world clear button has the binding's name")
check(clicked(W[9]) == "ClearRaidMarker(nil)", "click world clear: ClearRaidMarker() clears them all")
check(clicked(W[9], "RightButton") == "ClearRaidMarker(nil)", "right-click world clear clears them all too")
-- Modifier keys: Ctrl, Alt (and a key binding on a modified key) do what a plain click does on every button; only
-- Shift-left on the target clear button is its own (exact match wins in Frame:GetAttribute's lookup)
for _, mods in ipairs({ "ctrl-", "alt-", "alt-ctrl-", "ctrl-shift-", "alt-ctrl-shift-" }) do
  for i = 1, 8 do
    targetMark = nil
    check(clicked(T[i], "LeftButton", mods) == "SetRaidTarget(target," .. i .. ")", mods .. "click target " .. ICON_NAMES[i] .. ": on your target")
    check(clicked(T[i], "RightButton", mods) == "SetRaidTarget(target,0)", mods .. "right-click target " .. ICON_NAMES[i] .. ": taken off, never toggled")
    targetMark = nil
    check(clicked(T[i], "RightButton", mods) == "SetRaidTarget(target,0)", mods .. "right-click target " .. ICON_NAMES[i] .. " with no mark: still only clears")
    active = { [WORLD[i]] = true } -- already placed
    local placed = clicked(W[i], "LeftButton", mods)
    check(placed == "PlaceRaidMarker(" .. WORLD[i] .. ")", mods .. "click world " .. ICON_NAMES[i] .. " already placed: placed again, never toggled off: " .. placed)
    active = {}
    check(clicked(W[i], "RightButton", mods) == "ClearRaidMarker(" .. WORLD[i] .. ")", mods .. "right-click world " .. ICON_NAMES[i] .. " not placed: only clears, never places")
  end
  targetMark = 3
  local c = clicked(T[9], "LeftButton", mods)
  check(c == "SetRaidTarget(target,0)", mods .. "click target clear: your target's marker off: " .. c)
  check(not c:find("SetRaidTarget(target,1)", 1, true), mods .. "click target clear never puts a Star on your target")
  check(clicked(T[9], "RightButton", mods) == "SetRaidTarget(target,0)", mods .. "right-click target clear: your target's marker off")
  active = { [1] = true, [5] = true }
  check(clicked(W[9], "LeftButton", mods) == "ClearRaidMarker(nil)" and next(active) == nil, mods .. "click world clear: all cleared")
  check(clicked(W[9], "RightButton", mods) == "ClearRaidMarker(nil)", mods .. "right-click world clear: all cleared")
end
check(clicked(T[9], "LeftButton", true) == "RemoveRaidTargets()", "Shift-click target clear still clears every target marker")
active = {}

-- tooltips
T[1].scripts.OnEnter(T[1])
local all = table.concat(tip.lines, " | ")
check(all:find("Star", 1, true) and all:find("take it off if it is already there", 1, true) and all:find("Right-click", 1, true), "target tooltip: " .. all)
T[9].scripts.OnEnter(T[9])
all = table.concat(tip.lines, " | ")
check(all:find("Shift-click", 1, true) and all:find("every target marker", 1, true), "target clear tooltip: " .. all)
W[8].scripts.OnEnter(W[8])
all = table.concat(tip.lines, " | ")
check(all:find("Skull world marker", 1, true) and all:find("click the ground", 1, true) and all:find("Right-click: remove", 1, true), "world tooltip: " .. all)
W[9].scripts.OnEnter(W[9])
all = table.concat(tip.lines, " | ")
check(all:find("every world marker", 1, true), "world clear tooltip: " .. all)

-- Show when ---------------------------------------------------------------------------------------------
local function shown() return f.shown end
local function group(g, r, l, a) grouped, raid, leader, assist = g, r, l, a fire("GROUP_ROSTER_UPDATE") end
s.show = "lead"
group(false, false, false, false)
check(not shown(), "lead: solo, hidden")
group(true, false, false, false)
check(not shown(), "lead: in a party, not leading, hidden")
group(true, false, true, false)
check(shown(), "lead: party leader, shown")
group(true, true, false, true)
check(shown(), "lead: raid assistant, shown")
group(true, true, false, false)
check(not shown(), "lead: raid member, hidden")
s.show = "group"
group(true, true, false, false)
check(shown(), "group: a raid member sees it")
group(false, false, false, false)
check(not shown(), "group: solo, hidden")
s.show = "always"
fire("PLAYER_ENTERING_WORLD")
check(shown(), "always: solo, shown")
s.enabled = false
Bar:Apply()
check(not shown(), "off: never shown")
check(Bar:SetEnabled(true) and shown() and s.enabled == true, "SetEnabled(true) saves and shows it")
-- a secret or failing read counts as no, with no error
s.show = "lead"
grouped = true
UnitIsGroupLeader = function() return secret() end
UnitIsGroupAssistant = function() error("no API") end
local ok, err = pcall(fire, "PARTY_LEADER_CHANGED")
check(ok and not shown(), "a secret leader answer and a failing assist read count as no: " .. tostring(err))
UnitIsGroupLeader = function() return leader end
UnitIsGroupAssistant = function() return assist end

-- greyed in a raid without lead or assist (the game's rule), textures only
s.show = "always"
group(true, true, false, false)
check(T[1].icon.desaturated and W[1].icon.desaturated and T[9].icon.desaturated, "a raid member: the icons are greyed")
T[1].scripts.OnEnter(T[1])
all = table.concat(tip.lines, " | ")
check(all:find("only the leader and assistants", 1, true), "the tooltip says why: " .. all)
group(true, false, false, false)
check(not T[1].icon.desaturated and not W[5].icon.desaturated, "a party member can mark: not greyed")
group(false, false, false, false)
check(not T[1].icon.desaturated, "solo: not greyed")

-- Combat ------------------------------------------------------------------------------------------------
s.show = "lead"
group(true, true, false, false)
check(not shown(), "before combat: hidden")
inCombat = true
refused = {}
group(true, true, true, false)
check(not shown(), "in combat, becoming leader doesn't show it yet")
check(not T[1].icon.desaturated, "in combat the icons still follow the game's rule (textures only)")
s.layout = "columns"
s.size = 150
check(Bar:Apply() == false, "Apply in combat waits and says so")
check(#refused == 0, "in combat nothing protected is touched: " .. table.concat(refused, ", "))
check(f.scale == 1, "in combat Size waits")
inCombat = false
fire("PLAYER_REGEN_ENABLED")
check(shown() and f.scale == 1.5, "combat ending shows it and scales it to 150%")
s.layout = "rows"
s.size = 100
-- previews in combat are refused with a line
inCombat = true
printed = {}
previews.markerbar(true)
check(#refused == 0 and #printed == 1 and not Bar.Parts().preview, "a preview in combat is refused with a line")
inCombat = false

-- Layout ------------------------------------------------------------------------------------------------
local function rect(r)
  local pt = r.pts[1]
  if not pt then return nil end
  assert(pt.rel == f, "anchored to the bar")
  local x, y = pt.x, pt.y
  if pt.point == "LEFT" then y = y + 6 end -- a 12 high label held by its left middle
  return x, -y, r.w, r.h
end
local function inside(list, what)
  local okAll = true
  for _, r in ipairs(list) do
    if r.shown then
      local x, y, w, h = rect(r)
      if r.kind == "FontString" then w, h = r:GetStringWidth(), 12 end
      if not x or x < 0 or y < 0 or x + w > f.w + 0.01 or y + h > f.h + 0.01 then okAll = false end
    end
  end
  check(okAll, what .. ": everything inside the bar (" .. f.w .. " x " .. f.h .. ")")
end
local function noOverlap(list, what)
  local okAll = true
  for i = 1, #list do for j = i + 1, #list do
    local a, b = list[i], list[j]
    if a.shown and b.shown then
      local ax, ay = rect(a) local bx, by = rect(b)
      if ax < bx + b.w and bx < ax + a.w and ay < by + b.h and by < ay + a.h then okAll = false end
    end
  end end
  check(okAll, what .. ": no two buttons overlap")
end
local function everything()
  local list = { p.title, p.target.label, p.world.label }
  for _, b in ipairs(T) do list[#list + 1] = b end
  for _, b in ipairs(W) do list[#list + 1] = b end
  return list
end
local function buttons() local l = {} for _, b in ipairs(T) do l[#l + 1] = b end for _, b in ipairs(W) do l[#l + 1] = b end return l end
s.show = "always"
s.rows, s.layout, s.title, s.rowNames = "both", "rows", true, "full"
Bar:Apply()
local B = Bar.BUTTON
check(B >= 20, "a button is at least 20 px: " .. B)
for _, b in ipairs(buttons()) do check(b.w == B and b.h == B and b.shown, "rows: every button shown at " .. B) end
inside(everything(), "rows with names")
noOverlap(buttons(), "rows with names")
check(p.title.shown and p.title.text == "Markers" and p.target.label.shown and p.target.label.text == "Target markers" and p.world.label.text == "World markers", "the title and row names show")
local _, ty = rect(T[1]) local _, wy = rect(W[1]) local tx9 = rect(T[9]) local tx1 = rect(T[1])
check(wy > ty and tx9 > tx1, "rows: target above world, left to right")
local wRows, hRows = f.w, f.h
s.title, s.rowNames = false, "none"
Bar:Apply()
check(not p.title.shown and not p.target.label.shown and not p.world.label.shown, "names off: no title or row names")
check(f.w < wRows and f.h < hRows, "names off: a smaller bar")
inside(everything(), "rows without names")
s.title, s.rowNames = true, "full"
s.layout = "columns"
Bar:Apply()
inside(everything(), "one column each")
noOverlap(buttons(), "one column each")
local cx1 = rect(T[1]) local cx2 = rect(W[1]) local _, cy1 = rect(T[1]) local _, cy9 = rect(T[9])
check(cx2 > cx1 and cy9 > cy1, "columns: target left of world, top to bottom")
check(f.h > f.w, "columns: taller than wide")
s.layout = "rows"
s.rows = "target"
Bar:Apply()
check(T[1].shown and not W[1].shown and not W[9].shown and not p.world.label.shown, "target only: no world row")
check(f.h < hRows, "one row: a shorter bar")
inside(everything(), "target only")
s.rows = "world"
Bar:Apply()
check(W[1].shown and not T[1].shown and not p.target.label.shown, "world only: no target row")
s.rows = "both"
s.size = 50
Bar:Apply()
check(f.scale == 0.5, "Size 50%: scale 0.5")
s.size = 999
Bar:Apply()
check(f.scale == 2, "Size is held to 200%")
s.size = 100
Bar:Apply()
-- a long name (a large text size) widens the bar rather than running out of it
local oldText = p.target.label.text
local wBefore = f.w
p.target.label.text = "A much longer row name than usual"
check(#fontFns == 1, "it listens for text size changes (UI:OnFonts)")
for _, fn in ipairs(fontFns) do fn() end
check(f.w > wBefore, "a text size change lays it out again: wider names, a wider bar")
inside(everything(), "a long row name")
p.target.label.text = oldText

-- The look (job 20261219-marker-bar-layout) ------------------------------------------------------------------
local function apply() return Bar:Apply() end
local function step(list) local a, b = rect(list[1]) local c = rect(list[2]) return c - a end
-- the defaults are the look from before: 24 px buttons 2 px apart, the title and full row names, both clear buttons,
-- a 75% background with its border, no icon frames, no fade; worked out: names 98 wide ("Target markers" at 7 px a
-- letter), 9 buttons and 8 gaps 232, the pads 4 and the name gap 6 -> 344; the title 12 + 4, two rows of 26 -> 74
s.rows, s.layout, s.size, s.show = "both", "rows", 100, "always"
for k, v in pairs({ title = true, rowNames = "full", iconSize = 24, spacing = 2, clear = true, background = 75, border = true, iconFrames = false, fade = false }) do s[k] = v end
apply()
check(f.w == 344 and f.h == 74, "the defaults keep the bar's size from before: " .. f.w .. " x " .. f.h)
check(T[1].w == 24 and step(T) == 26, "the defaults: 24 px buttons, 2 px apart")
check(T[9].shown and W[9].shown, "the defaults: both clear buttons")
check(f.bgColor and math.abs(f.bgColor[4] - 0.75) < 0.001, "the defaults: the background at 75%")
check(f.edgeColor and f.edgeColor[4] == 1, "the defaults: the border shows")
check(not T[1].back.shown and not T[1].edge.shown, "the defaults: no icon frames")
check(f:GetAlpha() == 1, "the defaults: not faded")
check(p.target.label.text == "Target markers" and p.world.label.text == "World markers", "the defaults: full row names")
-- Title
s.title = false
apply()
check(not p.title.shown and p.target.label.shown and p.world.label.shown, "Title off: the row names stay")
check(f.h == 74 - 16, "Title off: the bar loses the title's line: " .. f.h)
inside(everything(), "title off")
s.title = true
-- Row names
s.rowNames = "short"
apply()
check(p.target.label.text == "T" and p.world.label.text == "W" and p.target.label.shown, "Row names Short: T and W")
check(f.w < 344, "Short names: a narrower bar: " .. f.w)
inside(everything(), "short names")
noOverlap(buttons(), "short names")
s.layout = "columns"
apply()
inside(everything(), "short names, down")
s.layout = "rows"
s.rowNames = "none"
apply()
check(not p.target.label.shown and not p.world.label.shown and p.title.shown, "Row names None: no row names, the title stays")
check(rect(T[1]) == Bar.PAD, "Row names None: the buttons start at the edge")
s.rowNames = "full"
apply()
check(p.target.label.text == "Target markers", "Row names Full words: back to the full names")
-- Icon size
s.iconSize = 40
apply()
check(T[1].w == 40 and T[1].h == 40 and W[9].w == 40 and step(T) == 42, "Icon size 40: 40 px buttons")
inside(everything(), "icon size 40")
noOverlap(buttons(), "icon size 40")
s.iconSize = 99
apply()
check(T[1].w == 40, "Icon size is held to 40")
s.iconSize = 3
apply()
check(T[1].w == 16, "Icon size is held to 16 at least")
s.iconSize = 24
-- Spacing
s.spacing = 10
apply()
check(step(T) == 34, "Spacing 10: buttons 10 apart: " .. step(T))
noOverlap(buttons(), "spacing 10")
inside(everything(), "spacing 10")
s.spacing = 0
apply()
check(step(T) == 24, "Spacing 0: buttons touch")
noOverlap(buttons(), "spacing 0")
s.spacing = 50
apply()
check(step(T) == 34, "Spacing is held to 10")
s.spacing = 2
-- Clear buttons
s.clear = false
apply()
check(not T[9].shown and not W[9].shown and T[8].shown, "Clear buttons off: both clear buttons hidden")
check(f.w == 344 - 26, "Clear buttons off: one button and gap narrower: " .. f.w)
inside(everything(), "no clear buttons")
s.layout = "columns"
apply()
check(not T[9].shown and not W[9].shown, "Clear buttons off, down: hidden too")
inside(everything(), "no clear buttons, down")
s.layout = "rows"
s.clear = true
apply()
check(T[9].shown and W[9].shown, "Clear buttons on: back")
-- Background and Border
s.background = 0
apply()
check(f.bgColor[4] == 0, "Background 0%: no background")
s.background = 100
apply()
check(f.bgColor[4] == 1, "Background 100%: solid")
s.background = 75
s.border = false
apply()
check(f.edgeColor[4] == 0, "Border off: no border")
s.border = true
apply()
check(f.edgeColor[4] == 1, "Border on")
-- Icon frames: a square behind each icon, the icon inset in it
s.iconFrames = true
apply()
check(T[1].back.shown and T[1].edge.shown and W[9].back.shown, "Icon frames on: a frame behind every icon")
check(T[1].icon.pts[1] and T[1].icon.pts[1].x == Bar.ICON_INSET and T[1].icon.pts[2].x == -Bar.ICON_INSET, "Icon frames on: the icon sits inside its frame")
check(T[1].back.color and T[1].edge.color, "the icon frames take theme colours")
s.iconFrames = false
apply()
check(not T[1].back.shown and T[1].icon.pts[1].x == 0, "Icon frames off: none, the icon fills the button")
-- in combat the layout waits; the background and border don't (they are colours)
inCombat = true
refused = {}
s.iconSize, s.spacing, s.clear, s.background, s.border = 32, 6, false, 40, false
check(apply() == false, "in combat: a layout change waits")
check(#refused == 0, "in combat nothing protected is touched by a look change: " .. table.concat(refused, ", "))
check(T[1].w == 24 and T[9].shown and step(T) == 26, "in combat: Icon size, Spacing and Clear buttons wait")
check(math.abs(f.bgColor[4] - 0.4) < 0.001 and f.edgeColor[4] == 0, "in combat: Background and Border change at once (colours only)")
inCombat = false
fire("PLAYER_REGEN_ENABLED")
check(T[1].w == 32 and not T[9].shown and step(T) == 38, "combat ending lays the bar out")
s.iconSize, s.spacing, s.clear, s.background, s.border = 24, 2, true, 75, true
apply()

-- Fade until hovered: the bar's alpha only, in combat too (SetAlpha is no protected function)
local function tick() events.scripts.OnUpdate(events, 1) end
s.fade = true
s.dimUnplaced = false
apply()
check(events.scripts.OnUpdate ~= nil, "fade on and the bar shown: it watches for the mouse")
mouseOver = nil
tick()
check(f:GetAlpha() == Bar.FADED_ALPHA, "fade: faded while the mouse is away: " .. f:GetAlpha())
mouseOver = f
tick()
check(f:GetAlpha() == 1, "fade: full while the mouse is over the bar")
mouseOver = nil
tick()
check(f:GetAlpha() == Bar.FADED_ALPHA, "fade: faded again when it leaves")
T[1].scripts.OnEnter(T[1])
check(f:GetAlpha() == 1, "fade: hovering a button brings it back at once")
T[1].scripts.OnLeave(T[1])
check(f:GetAlpha() == Bar.FADED_ALPHA, "fade: leaving a button fades it at once")
inCombat = true
refused = {}
mouseOver = f
tick()
check(f:GetAlpha() == 1, "fade in combat: full while hovered")
mouseOver = nil
tick()
check(f:GetAlpha() == Bar.FADED_ALPHA and #refused == 0, "fade in combat: faded again, nothing protected touched")
inCombat = false
-- a secret answer counts as hovered: full, with no error
f.IsMouseOver = function() return secret() end
local okS = pcall(tick)
check(okS and f:GetAlpha() == 1, "a secret mouse answer: full, no error")
f.IsMouseOver = nil
previews.markerbar(true)
check(f:GetAlpha() == 1, "Previews: never faded")
previews.markerbar(false)
s.fade = false
apply()
check(f:GetAlpha() == 1, "fade off: full")
check(events.scripts.OnUpdate == nil, "fade and dim off: no watch")

-- Dim unplaced world markers: icon alpha only, in combat too
s.dimUnplaced = true
group(false, false, false, false)
active = {}
apply()
check(events.scripts.OnUpdate ~= nil, "dim on: it watches the world markers while the bar shows")
local dimOk = true
for i = 1, 8 do if W[i].icon.alpha ~= Bar.DIM_ALPHA then dimOk = false end end
check(dimOk, "no world marker placed: every world icon dimmed")
check(T[1].icon.alpha == 1 and W[9].icon.alpha == 1, "target icons and the clear button are never dimmed")
inCombat = true
refused = {}
active = { [5] = true } -- world marker 5 is the star, the first icon
tick()
check(W[1].icon.alpha == 1 and W[2].icon.alpha == Bar.DIM_ALPHA, "the star placed (in combat): its icon is full, the rest dimmed")
check(#refused == 0, "dimming touches nothing protected")
inCombat = false
active = {}
tick()
check(W[1].icon.alpha == Bar.DIM_ALPHA, "the star cleared: dimmed again")
-- a secret or failing answer leaves the icons full
local realActive = IsRaidMarkerActive
IsRaidMarkerActive = function() return secret() end
local okD = pcall(tick)
check(okD and W[1].icon.alpha == 1, "a secret answer: not dimmed, no error")
IsRaidMarkerActive = function() error("no API") end
okD = pcall(tick)
check(okD and W[1].icon.alpha == 1, "a failing read: not dimmed, no error")
IsRaidMarkerActive = realActive
-- with no right to mark as well, both apply
group(true, true, false, false)
check(math.abs(W[2].icon.alpha - 0.5 * Bar.DIM_ALPHA) < 0.001 and W[2].icon.desaturated, "greyed and unplaced: both")
group(false, false, false, false)
s.dimUnplaced = false
tick()
apply()
check(W[2].icon.alpha == 1, "dim off: full")
s.dimUnplaced = true
-- hidden: no watch
s.enabled = false
apply()
check(events.scripts.OnUpdate == nil, "the bar hidden: no watch")
s.enabled = true
apply()

-- The labels split (CRT.SplitMarkerBarLabels in Core.lua): labels off becomes Title off and Row names None, once
do
  local split = assert(load(splitSrc))
  local C = {}
  split(C)
  local db = { qol = { markerBar = { labels = false } } }
  C.SplitMarkerBarLabels(db)
  check(db.qol.markerBar.title == false and db.qol.markerBar.rowNames == "none" and db.qol.markerBar.labels == false, "labels off: Title off, Row names None, labels kept")
  db = { qol = { markerBar = { labels = true } } }
  C.SplitMarkerBarLabels(db)
  check(db.qol.markerBar.title == nil and db.qol.markerBar.rowNames == nil, "labels on: left to the defaults")
  db = { qol = { markerBar = { labels = false, title = true, rowNames = "short" } } }
  C.SplitMarkerBarLabels(db)
  check(db.qol.markerBar.title == true and db.qol.markerBar.rowNames == "short", "already split: never again")
  check(pcall(C.SplitMarkerBarLabels, {}) and pcall(C.SplitMarkerBarLabels, { qol = {} }), "no marker bar saved: nothing to do")
end

-- Previews and placing ------------------------------------------------------------------------------------
s.show = "lead"
group(false, false, false, false)
check(not shown(), "solo with lead: hidden")
previews.markerbar(true)
check(shown() and f.reset.shown and f.gear.shown, "Previews shows it, with Reset and the gear")
previews.markerbar(false)
check(not shown() and not f.reset.shown and not f.gear.shown, "Previews off: back as Show when says")
local el = UI.Placement.Find("markerbar")
check(el ~= nil and el.frame == f and el.handle == f, "placed by the shared helper, the bar its own drag box")
check(el.spec.canAnchor == false and el.spec.target == false and el.spec.protected == true, "it never anchors, nothing anchors to it, and it is protected")
s.locked = false
s.show = "always"
Bar:Apply()
check(el:Draggable(), "unlocked: a drag moves it")
s.locked = true
check(not el:Draggable(), "Lock position: no drag")
s.locked = false

-- The QoL tab -----------------------------------------------------------------------------------------------
local rowsMade = {}
local function controlRow(label, opts)
  local r = region("Frame") r.label, r.opts = label, opts r.refresh = function() end
  r.Label = region("FontString", nil, r) r.Label.text = label r.Label.w = opts.labelWidth
  function r.Label.SetWidth(self, w) self.w = w end
  rowsMade[label] = r
  return r
end
function UI.Dropdown(_, label, opts) local r = controlRow(label, opts) r.Dropdown = region("Frame", nil, r) return r end
function UI.Slider(_, label, opts) return controlRow(label, opts) end
local fitted = {}
function UI.FitDropdownLabel(row, minW, dropW) row.Label.w = minW fitted[#fitted + 1] = row return minW end
local helps = {}
function UI.HelpRight(target, title, text) helps[title] = text return region("Button") end
local previewKeys
function UI.PreviewButton(_, label, keys) previewKeys = keys return region("Button") end
local spots = {}
function UI:RegisterSpot(page, key, control) spots[page .. ":" .. key] = control end
CRTFontSmall, CRTFontDisableSmall = {}, {}
local pf = region("Frame")
local controls = {}
local refreshed = 0
assert(load(tabSrc, "BarTab.lua"))("CowfeeRaidTools", CRT)
CRT.MarkerBarTab.Build(pf, controls, function() refreshed = refreshed + 1 for _, c in ipairs(controls) do c.refresh() end end)
local checks = {}
for _, m in ipairs(made) do if m.kind == "CheckButton" then checks[#checks + 1] = m end end
local function checkLabelled(text) for _, c in ipairs(checks) do if c.label and c.label.text == text then return c end end end
local enable, titleCheck, lock = checkLabelled("Show marker bar"), checkLabelled("Title"), checkLabelled("Lock position")
local LOOK_CHECKS = { { "Clear buttons", "clear" }, { "Border", "border" }, { "Icon frames", "iconFrames" }, { "Fade until hovered", "fade" }, { "Dim unplaced world markers", "dimUnplaced" } }
check(enable and titleCheck and lock, "the tab has Show marker bar, Title and Lock position")
check(checkLabelled("Show the title and row names") == nil, "the joint names tick is gone")
for _, c in ipairs(LOOK_CHECKS) do check(checkLabelled(c[1]) ~= nil, "the tab has " .. c[1]) end
check(spots["qol:markerbar"] == enable, "Start here's link spotlights Show marker bar")
for _, k in ipairs({ "Rows", "Show when", "Direction", "Row names" }) do check(rowsMade[k] ~= nil and rowsMade[k].Dropdown ~= nil, "a " .. k .. " dropdown (UI.Dropdown)") end
for _, k in ipairs({ "Size", "Icon size", "Spacing", "Background" }) do check(rowsMade[k] ~= nil and rawget(rowsMade[k], "Dropdown") == nil and rowsMade[k].opts.onRelease, "a " .. k .. " slider, applied on release (UI.Slider)") end
check(rowsMade.Layout == nil, "Layout is named Direction now")
-- two columns, each laid out top to bottom from measured heights; one label width for every dropdown and slider
local LEFT = { enable, rowsMade.Rows, rowsMade["Show when"], rowsMade.Direction, rowsMade.Size, lock }
local RIGHT = { titleCheck, rowsMade["Row names"], rowsMade["Icon size"], rowsMade.Spacing, checkLabelled("Clear buttons"), rowsMade.Background, checkLabelled("Border"), checkLabelled("Icon frames"), checkLabelled("Fade until hovered"), checkLabelled("Dim unplaced world markers") }
local function columnOk(list)
  local ok, x = true, list[1].pts[1] and list[1].pts[1].x
  for i = 2, #list do
    local a, b = list[i - 1].pts[1], list[i].pts[1]
    if not (a and b and b.y < a.y and math.abs(b.x - a.x) <= 4) then ok = false end
  end
  return ok, x
end
do
  local okL, xl = columnOk(LEFT)
  local okR, xr = columnOk(RIGHT)
  check(okL, "the left column is stacked top to bottom")
  check(okR, "the right column is stacked top to bottom")
  check(xl and xr and xr > xl + 300, "the look is a second column, right of the first: " .. tostring(xl) .. ", " .. tostring(xr))
  check(RIGHT[1].pts[1].y == LEFT[1].pts[1].y, "both columns start on the same line")
  local w = rowsMade.Rows.Label.w
  local same = true
  for _, k in ipairs({ "Show when", "Direction", "Row names", "Size", "Icon size", "Spacing", "Background" }) do if rowsMade[k].Label.w ~= w then same = false end end
  check(#fitted == 4 and same, "the dropdown and slider labels share one width")
  for _, fn in ipairs(fontFns) do fn() end -- the tab listens too
  check(#fontFns >= 2, "the tab lays itself out again on a text size change")
end
check(rowsMade.Size.opts.min == 50 and rowsMade.Size.opts.max == 200, "Size: 50 to 200%")
check(rowsMade["Icon size"].opts.min == 16 and rowsMade["Icon size"].opts.max == 40, "Icon size: 16 to 40 px")
check(rowsMade.Spacing.opts.min == 0 and rowsMade.Spacing.opts.max == 10, "Spacing: 0 to 10 px")
check(rowsMade.Background.opts.min == 0 and rowsMade.Background.opts.max == 100 and rowsMade.Background.opts.format(75) == "75%", "Background: 0 to 100%")
check(previewKeys and previewKeys[1] == "markerbar", "a Preview marker bar button")
check(helps["Key bindings"] and helps["Key bindings"]:find("world marker", 1, true), "the key bindings line has a (?)")
check(helps["Fade until hovered"] and helps["Dim unplaced world markers"], "Fade until hovered and Dim unplaced world markers have a (?)")
local function keysOf(opts) local out = {} for _, o in ipairs(opts.options) do out[#out + 1] = o.key end return table.concat(out, ",") end
check(keysOf(rowsMade.Rows.opts) == "both,target,world", "Rows: Target and world, Target only, World only")
check(keysOf(rowsMade["Show when"].opts) == "lead,group,always" and rowsMade["Show when"].opts.options[1].label == "In a group, as leader or assist", "Show when: leader or assist first")
check(keysOf(rowsMade.Direction.opts) == "rows,columns" and rowsMade.Direction.opts.options[1].label == "Across (rows)" and rowsMade.Direction.opts.options[2].label == "Down (columns)", "Direction: Across (rows) or Down (columns)")
check(keysOf(rowsMade["Row names"].opts) == "full,short,none" and rowsMade["Row names"].opts.options[2].label == "Short (T / W)", "Row names: Full words, Short (T / W), None")
-- what each control saves, and the bar follows
rowsMade.Rows.opts.set("target")
check(s.rows == "target" and not W[1].shown, "Rows saves and the bar follows")
rowsMade.Rows.opts.set("both")
rowsMade.Direction.opts.set("columns")
check(s.layout == "columns" and f.h > f.w, "Direction saves and the bar follows")
rowsMade.Direction.opts.set("rows")
rowsMade.Size.opts.set(120)
check(s.size == 120 and f.scale == 1.2, "Size saves and scales the bar")
rowsMade["Show when"].opts.set("group")
check(s.show == "group", "Show when saves")
rowsMade["Row names"].opts.set("short")
check(s.rowNames == "short" and p.target.label.text == "T", "Row names saves and the bar follows")
rowsMade["Row names"].opts.set("full")
rowsMade["Icon size"].opts.set(32)
check(s.iconSize == 32 and T[1].w == 32, "Icon size saves and the bar follows")
rowsMade["Icon size"].opts.set(24)
rowsMade.Spacing.opts.set(6)
check(s.spacing == 6 and step(T) == 30, "Spacing saves and the bar follows")
rowsMade.Spacing.opts.set(2)
rowsMade.Background.opts.set(50)
check(s.background == 50 and math.abs(f.bgColor[4] - 0.5) < 0.001, "Background saves and the bar follows")
rowsMade.Background.opts.set(75)
titleCheck.GetChecked = function() return false end
titleCheck.scripts.OnClick(titleCheck)
check(s.title == false and not p.title.shown and p.target.label.shown, "unticking Title hides the title only")
titleCheck.GetChecked = function() return true end
titleCheck.scripts.OnClick(titleCheck)
for _, c in ipairs(LOOK_CHECKS) do
  local box = checkLabelled(c[1])
  local before = s[c[2]] and true or false
  box.GetChecked = function() return not before end
  box.scripts.OnClick(box)
  check(s[c[2]] == (not before), c[1] .. " saves")
  box.GetChecked = function() return before end
  box.scripts.OnClick(box)
end
local clearBox = checkLabelled("Clear buttons")
clearBox.GetChecked = function() return false end
clearBox.scripts.OnClick(clearBox)
check(not T[9].shown and not W[9].shown, "unticking Clear buttons hides them")
clearBox.GetChecked = function() return true end
clearBox.scripts.OnClick(clearBox)
check(T[9].shown, "ticking it shows them")
lock.GetChecked = function() return true end
lock.scripts.OnClick(lock)
check(s.locked == true, "Lock position saves")
enable.GetChecked = function() return false end
enable.scripts.OnClick(enable)
check(s.enabled == false and not shown(), "unticking Show marker bar hides it")
local okE, why = rowsMade.Rows.opts.enabledIf()
check(okE == false and why == "Tick Show marker bar first.", "greyed while off, and says why")
-- in combat a change is saved and waits, with a line
enable.GetChecked = function() return true end
inCombat = true
refused = {}
printed = {}
enable.scripts.OnClick(enable)
check(s.enabled == true and not shown() and #printed == 1 and #refused == 0, "in combat: saved, waits, says so")
grouped = true -- Show when is In a group now
inCombat = false
fire("PLAYER_REGEN_ENABLED")
check(shown(), "and shows when combat ends")

print(passes .. " passed, " .. fails .. " failed")
if fails > 0 then error(fails .. " marker bar checks failed") end
`;

let srcFails = 0;
function fail(m) { console.log('FAIL ' + m); srcFails++; }
const exists = (f) => fs.existsSync(path.join(root, f));
for (const f of ['CRT_Modules/Markers/Bar.lua', 'CRT_Modules/Markers/BarTab.lua', 'Bindings.xml']) if (!exists(f)) fail(f + ' is missing');
if (srcFails) process.exit(1);
const barSrc = read('CRT_Modules/Markers/Bar.lua'), tabSrc = read('CRT_Modules/Markers/BarTab.lua');
// the labels split runs in Core.lua before the defaults: its function, loaded alone
const splitFn = (read('CRT_Core/Core.lua').match(/^function CRT\.SplitMarkerBarLabels\(db\)[\s\S]*?^end$/m) || [])[0];
if (!splitFn) fail('Core.lua lacks CRT.SplitMarkerBarLabels');
if (!/CRT\.SplitMarkerBarLabels\(CRTDB\)[^\n]*\n\s*copyDefaults\(defaults, CRTDB\)/.test(read('CRT_Core/Core.lua'))) fail('CRT.SplitMarkerBarLabels does not run just before the defaults');
const splitSrc = 'local CRT = ...\n' + (splitFn || '');
// Bindings.xml: a CLICK binding per world marker button and the clear-all, in the Cowfee Raid Tools section
const xml = read('Bindings.xml');
const names = [1, 2, 3, 4, 5, 6, 7, 8].map(i => 'CowfeeRaidToolsWorldMarker' + i).concat(['CowfeeRaidToolsWorldMarkerClear']);
for (const n of names) {
  if (!new RegExp('<Binding name="CLICK ' + n + ':LeftButton" category="BINDING_HEADER_COWFEERAIDTOOLS"\\s*/>').test(xml)) fail('Bindings.xml lacks the binding for ' + n);
}
if ((xml.match(/<Binding /g) || []).length !== 9) fail('Bindings.xml holds other bindings than the nine');
// the game loads Bindings.xml itself: never listed in the .toc (warcraft.wiki.gg Bindings.xml)
const toc = read('CowfeeRaidTools.toc');
if (/Bindings\.xml/.test(toc)) fail('the .toc lists Bindings.xml');
if (!/CRT_Modules\\Markers\\MacrosTab\.lua\r?\nCRT_Modules\\Markers\\Bar\.lua\r?\nCRT_Modules\\Markers\\BarTab\.lua/.test(toc)) fail('the .toc lacks Bar.lua and BarTab.lua after MacrosTab.lua');
if (toc.indexOf('CRT_Modules\\Markers\\BarTab.lua') > toc.indexOf('CRT_Modules\\QoL\\Page.lua')) fail('BarTab.lua loads after QoL\\Page.lua');
// the defaults
if (!/markerBar = \{ enabled = false, rows = "both", show = "lead", layout = "rows", size = 100, labels = true, locked = false, title = true, rowNames = "full", iconSize = 24, spacing = 2, clear = true, background = 75, border = true, iconFrames = false, fade = false, dimUnplaced = true \}/.test(read('CRT_Core/Core.lua'))) fail('Core.lua lacks the markerBar defaults');
// the QoL page: the tab, built by BarTab.lua
const page = read('CRT_Modules/QoL/Page.lua');
if (!/\{ key = "markerbar", label = "Marker bar" \}/.test(page)) fail('Quality of Life has no Marker bar tab');
if (!page.includes('CRT.MarkerBarTab.Build(tabFrames.markerbar, controls, refresh)')) fail('the Marker bar tab is not built by BarTab.lua');
// What's on (UX rule 3): a row for the bar
const start = read('CRT_Core/UI/StartPage.lua');
if (!/key = "markerBar", label = "Marker bar", path = "qol\.markerBar\.enabled", page = "qol", tab = "markerbar", spot = "markerbar"/.test(start)) fail("What's on has no Marker bar row");
// the layer
if (!/\{ key = "markerbar", label = "Marker bar", default = "MEDIUM" \}/.test(read('CRT_Core/UI/Panel.lua'))) fail('UI.LAYERS has no markerbar layer');
// wording in TEXT tables, and no other addon's name
for (const [f, src] of [['Bar.lua', barSrc], ['BarTab.lua', tabSrc]]) {
  if (!/^local TEXT = CRT\.Locale\("[^"]+", \{/m.test(src)) fail(f + ' has no TEXT table (through CRT.Locale)');
  if (/BigWigs|DBM|Northern Sky|NSRT|\bMRT\b|WeakAuras|Details!/i.test(src)) fail(f + ' names another addon');
}
// the protected functions are only reached through the secure templates: never called from CRT's code
const code = barSrc.split('\n').map(l => l.replace(/--.*/, '')).join('\n');
if (/\b(SetRaidTarget|PlaceRaidMarker|ClearRaidMarker|RemoveRaidTargets)\s*\(/.test(code)) fail('Bar.lua calls a protected marking function itself');
if (/SetScript\(\s*"(OnClick|PreClick|PostClick)"/.test(code)) fail('Bar.lua replaces a secure button\'s click script');

const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);
if (lauxlib.luaL_loadstring(L, to_luastring(harness)) !== lua.LUA_OK) { console.error(lua.lua_tojsstring(L, -1)); process.exit(1); }
lua.lua_pushstring(L, to_luastring(barSrc));
lua.lua_pushstring(L, to_luastring(tabSrc));
lua.lua_pushstring(L, to_luastring(splitSrc));
if (lua.lua_pcall(L, 3, 0, 0) !== lua.LUA_OK) { console.error('LUA ERROR:', lua.lua_tojsstring(L, -1)); process.exit(1); }
if (srcFails > 0) process.exit(1);
console.log('ok marker bar: secure buttons and their actions, Show when, combat, layouts, bindings and its tab');
