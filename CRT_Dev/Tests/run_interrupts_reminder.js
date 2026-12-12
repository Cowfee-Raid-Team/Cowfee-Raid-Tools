// Interrupts' countdown (CRT_Modules/Interrupts/Reminder.lua) with a mocked clock and timers: one timer per wave
// from the pull, a counted anchor moving its wave's timer, the reminder shown at the lead with "Kick #3 Left" and
// the seconds left, a reminder already on screen moved to the new end, hidden at 0 with the chosen sound (none for
// "none"), no timers without a number or with the reminder off, Preview's one 5 second countdown, the size, the
// icon by spec, then class, then the game's kick icon, and the placement (Previews, saved per character).
// Usage: node run_interrupts_reminder.js <addon folder>
const fs = require('fs');
const path = require('path');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);
const harness = `
local registrySrc, seasonSrc, bossSrc, commSrc, latticeSrc, setupSrc, dataSrc, anchorSrc, reminderSrc, markerTextSrc = ...
local fails, passes = 0, 0
local function check(ok, what) if ok then passes = passes + 1 else fails = fails + 1 print("FAIL " .. what) end end
local function eq(a, b, what) check(a == b, what .. " (got " .. tostring(a) .. ", want " .. tostring(b) .. ")") end
time = function() return 1790000000 end
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
STANDARD_TEXT_FONT = "Fonts\\\\FRIZQT__.TTF"
local clock = 1000
GetTime = function() return clock end
-- live timers, earliest first; advance(to) runs them in order up to the time given
local timers = {}
local function sortTimers() table.sort(timers, function(a, b) return a.at < b.at end) end
C_Timer = {
  NewTimer = function(s, fn)
    local t = { at = clock + s, fn = fn }
    function t:Cancel() for i, x in ipairs(timers) do if x == self then table.remove(timers, i) break end end self.cancelled = true end
    function t:IsCancelled() return self.cancelled == true end
    timers[#timers + 1] = t sortTimers() return t
  end,
  After = function(s, fn) C_Timer.NewTimer(s, fn) end,
}
local updating = {}
local function advance(to)
  while true do
    sortTimers()
    local t = timers[1]
    if not t or t.at > to then break end
    table.remove(timers, 1)
    clock = t.at
    t.fn()
  end
  clock = to
  for f, fn in pairs(updating) do fn(f, 0.1) end
end
local function region(kind)
  local r = { kind = kind, shown = true, points = {}, scripts = {} }
  function r:SetShown(v) self.shown = v and true or false end
  function r:Show() self.shown = true end
  function r:Hide() self.shown = false end
  function r:IsShown() return self.shown end
  function r:SetPoint(...) self.points[#self.points + 1] = { ... } end
  function r:ClearAllPoints() self.points = {} end
  function r:SetAllPoints() end
  function r:SetSize(w, h) self.w, self.h = w, h end
  function r:SetWidth(w) self.w = w end
  function r:SetHeight(h) self.h = h end
  function r:GetWidth() return self.w or 0 end
  function r:GetHeight() return self.h or 0 end
  function r:SetColorTexture(...) self.color = { ... } end
  function r:SetTexture(t) self.texture = t end
  function r:SetTexCoord() end
  function r:SetFont(f, s, o) self.font = { f, s, o } return true end
  function r:SetFontObject(o) self.fontObject = o end
  function r:SetText(t) self.text = t end
  function r:GetText() return self.text end
  function r:SetTextColor(...) self.textColor = { ... } end
  function r:SetJustifyH(j) self.justify = j end
  function r:SetWordWrap() end
  function r:SetFrameLevel(l) self.level = l end
  function r:GetFrameLevel() return self.level or 1 end
  function r:SetReverse(v) self.reverse = v end
  function r:SetHideCountdownNumbers(v) self.hideNumbers = v end
  function r:SetDrawEdge() end
  function r:SetCooldown(s, d) self.cooldown = { s, d } end
  function r:Clear() self.cooldown = nil end
  function r:EnableMouse() end
  function r:SetScript(k, fn) self.scripts[k] = fn if k == "OnUpdate" then updating[self] = fn end end
  function r:CreateTexture() return region("Texture") end
  function r:CreateFontString() return region("FontString") end
  -- anything else the code sets (a backdrop, a strata, clamping): taken and ignored
  return setmetatable(r, { __index = function(_, k) if type(k) == "string" and k:match("^%u") then return function() end end end })
end
CreateFrame = function(kind, name, parent, template)
  local f = region(kind or "Frame")
  f.template = template
  f.events = {}
  function f:RegisterEvent(e) self.events[e] = true end
  function f:UnregisterEvent(e) self.events[e] = nil end
  return f
end
UIParent = region("Frame")
issecretvalue = function() return false end
UnitName = function() return "Solex" end
local classFile, specID = "WARRIOR", nil
UnitClass = function() return "Warrior", classFile end
local textures = { [6552] = 132938, [187707] = 1376045, [96231] = 523893 }
C_Spell = { GetSpellTexture = function(id) return textures[id] end }
CRTDBChar = nil

local CRT = { db = { interrupts = { enabled = false, own = {}, shared = {}, use = {}, accept = true, test = false,
  plates = {}, reminder = { on = true, sound = "none", size = 48 } } } }
-- the UI pieces the reminder uses: the window helper, the placement helper, Previews
local windowOpts, placed, previews = nil, nil, {}
CRT.UI = {
  Window = function(name, opts) windowOpts = opts local f = region("Frame") f.content = f f.name = name f:Hide() return f end,
  RegisterPreview = function(_, key, fn) previews[key] = fn end,
  Placement = { Define = function(key, spec) placed = { key = key, spec = spec } return { Attach = function(_, f, h) placed.frame, placed.handle = f, h end, Reset = function() placed.reset = true end, Apply = function() end } end,
    FitHandle = function() end },
  ResetButton = function() return region("Button") end,
  RegisterThemed = function() end,
  RegisterLayer = function() end,
}
local played = {}
CRT.Sound = { Play = function(_, key) played[#played + 1] = key return 1 end }
CRT.Groups = { PlayerSpecID = function() return specID end }
local printed = {}
function CRT:Print(m) printed[#printed + 1] = m end
for _, src in ipairs({ markerTextSrc, registrySrc, seasonSrc, bossSrc, commSrc, latticeSrc, setupSrc, dataSrc }) do assert(load(src))("CowfeeRaidTools", CRT) end
CRT.Bosses:Get(3470).interrupts = { { difficulty = 16, label = "Kick", groups = { { key = "left", label = "Left", slots = 5 }, { key = "right", label = "Right", slots = 5 } },
  timing = { anchor = { unit = "boss2", cycle = 7, ordinal = 5, times = { 33, 94, 188, 249, 343, 404 } },
  firstCast = 4.5, spacing = 1.0, tolerance = 0.3, adds = 10, perNumber = 2, window = 25 } } }
-- the class interrupts as the season's game IDs carry them
CRT.Bosses:SeasonData("sample", "gameIDs", { kicks = { classes = { WARRIOR = 6552, HUNTER = 147362, PALADIN = 96231 }, specs = { [255] = 187707, [65] = false } } })
for _, src in ipairs({ anchorSrc, reminderSrc }) do assert(load(src))("CowfeeRaidTools", CRT) end
local I, A, R = CRT.Interrupts, CRT.InterruptAnchor, CRT.InterruptReminder
check(R ~= nil, "CRT.InterruptReminder is made")
eq(R.LEAD, 5, "the lead is 5 seconds")
local mine = nil
I.Mine = function() return mine, mine and "Left" or nil end
I:SetEnabled(true)
local function arm(at) clock = at A:HandleEvent("ENCOUNTER_START", 3470, "Boss", 16) end
local function waveFired(wave, at) clock = at R:Resync(wave, at) end
local function frame() return R.frame end
local function shownFrame() return R.frame ~= nil and R.frame:IsShown() end

eq(windowOpts and windowOpts.kind, "overlay", "window: an overlay made by UI.Window")
check(placed and placed.key == "kickreminder", "placement: defined with the helper")
CRTDBChar = {}
local store = placed.spec.store()
check(CRTDBChar.interrupts and CRTDBChar.interrupts.reminder == store, "placement: saved per character, in CRTDBChar.interrupts.reminder")
check(previews["interrupts-reminder"] ~= nil, "preview: registered")

mine = 3; arm(1000)
eq(#timers, 6, "schedule: one timer per wave")
eq(timers[1] and timers[1].at, 1000 + 33 + 8.5 - 5, "schedule: wave 1 at pull + 33 + 8.5 - 5")
eq(timers[6] and timers[6].at, 1000 + 404 + 8.5 - 5, "schedule: wave 6")
waveFired(1, 1033.4)
eq(#timers, 6, "resync: still six")
eq(timers[1] and timers[1].at, 1033.4 + 8.5 - 5, "resync: wave 1 moved to the real anchor")
advance(timers[1].at); check(shownFrame(), "show: visible at the lead")
eq(R.label:GetText(), "Kick #3 Left", "show: text from the label, number and group")
eq(R.count:GetText(), "5", "show: 5 seconds left")
check(R.cooldown.reverse == true and R.cooldown.hideNumbers == true, "show: a reversed swipe without the game's numbers")
eq(R.cooldown.cooldown and R.cooldown.cooldown[2], 5, "show: a 5 second swipe")
advance(1033.4 + 8.5 - 2.5); eq(R.count:GetText(), "3", "show: the seconds left, rounded up")
-- the anchor of the wave on screen comes late: the end moves
R:Resync(1, 1034)
advance(1033.4 + 8.5 + 0.1)
check(shownFrame(), "resync: a reminder on screen moved to the new end")
advance(1034 + 8.5); check(not shownFrame(), "end: hidden at 0")
eq(#played, 0, "end: no sound when none")
-- with a sound
CRT.db.interrupts.reminder.sound = "kit:8960"
advance(timers[1].at)
check(shownFrame(), "wave 2: shown")
advance(1000 + 94 + 8.5)
check(not shownFrame(), "wave 2: hidden")
eq(played[1], "kit:8960", "end: the chosen sound")
-- an anchor counted for a wave long gone changes nothing
local n = #timers
R:Resync(1, 1033); eq(#timers, n, "resync: a wave already shown is left alone")
A:HandleEvent("ENCOUNTER_END")
eq(#timers, 0, "stop: the pull's end cancels the rest")
check(not shownFrame(), "stop: nothing on screen")

mine = nil; arm(2000)
eq(#timers, 0, "schedule: no number, no timers")
A:HandleEvent("ENCOUNTER_END")
CRT.db.interrupts.reminder.on = false; mine = 3; arm(3000)
eq(#timers, 0, "schedule: reminder off, no timers")
A:HandleEvent("ENCOUNTER_END")
CRT.db.interrupts.reminder.on = true
CRT.db.interrupts.test = true; A:StartTest()
eq(#timers, 0, "schedule: Test on trash has no pull, no timers")
A:StopTest()
-- an anchor counted after its reminder's lead began: shown at once, with the seconds left
arm(4000)
clock = 4000 + 33 + 8.5 - 5 - 1 -- the fallback's timer for wave 1 is a second away
R:Resync(1, 4000 + 30) -- but the real anchor was 3 s early: its lead began 2 s ago
check(shownFrame(), "late: shown at once")
eq(R.count:GetText(), "3", "late: with the seconds left")
advance(4000 + 30 + 8.5)
check(not shownFrame(), "late: hidden at 0")
A:HandleEvent("ENCOUNTER_END")

-- a counted wave the fallback table has no timer for (a seventh wave): its reminder starts from the counted anchor
arm(6000)
local before7 = #timers
clock = 6450; R:Resync(7, 6450)
eq(#timers, before7 + 1, "counted: a wave with no fallback timer gets one")
check(timers[#timers].at == 6450 + 8.5 - 5 or timers[1].at == 6450 + 8.5 - 5 or (function() for _, t in ipairs(timers) do if t.at == 6450 + 8.5 - 5 then return true end end end)(), "counted: at the counted anchor + 8.5 - 5")
advance(6450 + 8.5 - 5); check(shownFrame(), "counted: shown")
advance(6450 + 8.5)
local after7 = #timers
R:Resync(7, 6450); eq(#timers, after7, "counted: a wave already shown is not shown again")
check(not shownFrame(), "counted: and not on screen again")
A:HandleEvent("ENCOUNTER_END")

-- Test reminder: one 5 second countdown, with the sound
played = {}
CRT.db.interrupts.reminder.sound = "kit:8960"
clock = 5000; R:Preview()
check(shownFrame(), "preview: shown")
eq(R.label:GetText(), "Kick #3 Left", "preview: your kick")
eq(R.count:GetText(), "5", "preview: from 5")
advance(5005)
check(not shownFrame(), "preview: gone at 0")
eq(played[1], "kit:8960", "preview: with the sound")
mine = nil; R:Preview()
eq(R.label:GetText(), "Kick #1 Left", "preview: a sample kick when you have none")
advance(5011)

-- size
CRT.db.interrupts.reminder.size = 80; R:Refresh()
eq(R.icon.w, 80, "size: the icon follows the size")

-- Previews: the drag box and a still sample, kept up while placing
previews["interrupts-reminder"](true)
check(shownFrame() and placed.handle:IsShown(), "previews: shown with its drag box")
advance(5030)
check(shownFrame(), "previews: stays while placing")
previews["interrupts-reminder"](false)
check(not shownFrame() and not placed.handle:IsShown(), "previews: hidden after")
I:SetEnabled(false)
previews["interrupts-reminder"](true)
check(not shownFrame(), "previews: not while the module is off")
previews["interrupts-reminder"](false)
I:SetEnabled(true)

-- an untimed setup: no countdown; a heads-up when the cast before yours starts, Kick now when yours does
CRT.Bosses:Get(3470).interrupts[2] = { difficulty = 15, groups = { { key = "skull", label = "Skull add", marker = 8, slots = 4 },
  { key = "cross", label = "Cross add", marker = 7, slots = 4 } } }
I:ClearCache()
local myGroup = 2
I.Mine = function() return mine, mine and "Cross add" or nil, mine and myGroup or nil end
mine = 2; played = {}
clock = 7000; A:HandleEvent("ENCOUNTER_START", 3470, "Boss", 15)
eq(#timers, 0, "untimed: nothing scheduled")
R:OnTurn(2, 3); check(not shownFrame(), "untimed: another number, nothing")
R:OnTurn(1, 1); check(not shownFrame(), "untimed: the number before mine on another group's add, nothing")
R:OnTurn(2, 1)
check(shownFrame(), "untimed: the cast before mine started on my group's add")
eq(R.label:GetText(), "Your kick next: Cross add #2", "untimed: the heads-up")
eq(R.count:GetText(), "", "untimed: no seconds")
eq(#played, 0, "untimed: no sound for the heads-up")
R:OnTurn(2, 2)
check(shownFrame(), "untimed: my cast started")
eq(R.label:GetText(), "Kick now: Cross add #2", "untimed: Kick now")
eq(played[1], "kit:8960", "untimed: the sound with Kick now")
advance(7001); check(shownFrame(), "untimed: stays a moment")
R:OnTurn(2, 3); check(not shownFrame(), "untimed: hidden when the add moves past me")
R:OnTurn(2, 2); advance(7001 + R.HOLD + 0.1)
check(not shownFrame(), "untimed: hidden after HOLD seconds")
check(R.HOLD >= 5 and R.HOLD <= 20, "untimed: a named hold (" .. tostring(R.HOLD) .. ")")
mine = 1; R:OnTurn(2, 4)
eq(R.label:GetText(), "Your kick next: Cross add #1", "untimed: kick #1's heads-up is the group's last number")
advance(clock + R.HOLD + 1)
mine = 2
CRT.db.interrupts.reminder.on = false; R:OnTurn(2, 2); check(not shownFrame(), "untimed: reminder off, nothing")
CRT.db.interrupts.reminder.on = true
R:OnTurn(2, 2); A:HandleEvent("ENCOUNTER_END"); check(not shownFrame(), "untimed: the pull's end hides it")
R:OnTurn(2, 2); check(not shownFrame(), "untimed: nothing while disarmed")
CRT.Bosses:Get(3470).interrupts[2] = nil
I:ClearCache()

-- Text align (interrupts.reminder.align, Alex 2026-12-12): just under the icon, centred under it (as before), its left
-- edge on the icon's left edge (Left) or its right edge on the icon's right edge (Right), at any icon size; the icon
-- never moves
do
  local Lb, Ic, F = R.label, R.icon, R.frame
  local sets = 0
  local setPoint = Lb.SetPoint
  Lb.SetPoint = function(self, ...) sets = sets + 1 return setPoint(self, ...) end
  local iconAt = Ic.points[1]
  local function placed(point, rel, justify)
    local p = Lb.points
    return #p == 1 and p[1][1] == point and p[1][2] == Ic and p[1][3] == rel and p[1][4] == 0 and p[1][5] == -4 and Lb.justify == justify
  end
  local function iconStays() return #Ic.points == 1 and Ic.points[1] == iconAt and iconAt[1] == "TOP" end
  -- where the label's edge lands, across the frame: the icon is centred at its top (TOP), the label held by the icon
  local function labelEdgeX()
    local p, iconLeft = Lb.points[1], (F.w - Ic.w) / 2
    local at = { BOTTOMLEFT = iconLeft, BOTTOM = iconLeft + Ic.w / 2, BOTTOMRIGHT = iconLeft + Ic.w }
    return at[p[3]] + p[4], iconLeft
  end
  local sizeWas = CRT.db.interrupts.reminder.size
  for _, size in ipairs({ 16, 48, 128 }) do
    CRT.db.interrupts.reminder.align, CRT.db.interrupts.reminder.size = nil, size
    R:Refresh()
    check(placed("TOP", "BOTTOM", "CENTER") and iconStays() and Ic.w == size, size .. ": nothing saved, centred under the icon as before")
    CRT.db.interrupts.reminder.align = "LEFT"; I:Fire("settings")
    local x, iconLeft = labelEdgeX()
    check(placed("TOPLEFT", "BOTTOMLEFT", "LEFT") and x == iconLeft and iconStays(), size .. ": Left, the label's left edge on the icon's")
    CRT.db.interrupts.reminder.align = "RIGHT"; I:Fire("settings")
    x, iconLeft = labelEdgeX()
    check(placed("TOPRIGHT", "BOTTOMRIGHT", "RIGHT") and x == iconLeft + size and iconStays(), size .. ": Right, the label's right edge on the icon's")
    CRT.db.interrupts.reminder.align = "CENTER"; I:Fire("settings")
    x, iconLeft = labelEdgeX()
    check(placed("TOP", "BOTTOM", "CENTER") and x == iconLeft + size / 2 and iconStays(), size .. ": Center, back under the icon's middle")
  end
  local n = sets
  R:Refresh() R:Refresh()
  eq(sets, n, "align: placed again only when it changes")
  CRT.db.interrupts.reminder.align = "MIDDLE"; R:Refresh()
  check(placed("TOP", "BOTTOM", "CENTER"), "align: an unknown value is Center")
  CRT.db.interrupts.reminder.align, CRT.db.interrupts.reminder.size = nil, sizeWas
  R:Refresh()
  Lb.SetPoint = setPoint
end

-- the icon: by spec, then class, then the game's kick icon
eq(R.KickIcon(), 132938, "icon: the class's interrupt")
classFile, specID = "HUNTER", 255
eq(R.KickIcon(), 1376045, "icon: the spec's own")
classFile, specID = "PALADIN", 65
eq(R.KickIcon(), "Interface\\\\Icons\\\\ability_kick", "icon: a spec with none falls back")
classFile, specID = "MAGE", 63
eq(R.KickIcon(), "Interface\\\\Icons\\\\ability_kick", "icon: a class not listed falls back")
C_Spell.GetSpellTexture = function() error("no") end
classFile, specID = "WARRIOR", nil
eq(R.KickIcon(), "Interface\\\\Icons\\\\ability_kick", "icon: a raising call falls back")

print(string.format("%d passed, %d failed", passes, fails))
if fails > 0 then error("failures") end
`;
const dir = process.argv[2];
if (lauxlib.luaL_loadstring(L, to_luastring(harness)) !== lua.LUA_OK) { console.error(lua.lua_tojsstring(L, -1)); process.exit(1); }
const FILES = ['CRT_Data/Bosses/Registry.lua', 'CRT_Dev/Tests/SamplePack/Season.lua', 'CRT_Dev/Tests/SamplePack/NekzaliTheSoulcoiler.lua',
  'CRT_Core/Comm.lua', 'CRT_Modules/Interrupts/Lattice.lua', 'CRT_Modules/Interrupts/Setup.lua', 'CRT_Modules/Interrupts/Data.lua', 'CRT_Modules/Interrupts/Anchor.lua',
  'CRT_Modules/Interrupts/Reminder.lua', 'CRT_Core/MarkerText.lua'];
for (const f of FILES) {
  const p = path.join(dir, f);
  lua.lua_pushstring(L, to_luastring(fs.existsSync(p) ? fs.readFileSync(p, 'utf8') : 'error("missing ' + f + '")'));
}
if (lua.lua_pcall(L, FILES.length, 0, 0) !== lua.LUA_OK) { console.error('LUA ERROR:', lua.lua_tojsstring(L, -1)); process.exit(1); }
