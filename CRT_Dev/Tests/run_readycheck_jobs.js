// Ready check reminders for players (#1332): CRT_Modules/ReadyCheck/Jobs.lua shows your ready check lines (#1331's
// note.ready, Parser.ReadyFor) big in the middle of the screen on a ready check, like a raid warning. The real note
// parser, data and engine (CRT_Modules/Notes) pick the note and your lines; the real theme helpers and marker text
// (theme_stub.js) colour them. Checked: READY_CHECK with lines shows them in order, each split at its first colon (the
// heading colour before it, the text colour after); no lines, Show my ready check reminders off or combat: nothing; a
// pull timer, combat starting or a right-click hides it (other buttons pass through to the world); a long line wraps at
// 70% of the screen's width; a font change redraws it; the What's on row (CRT_Core/UI/StartPage.lua) and its spot; it hides after its seconds; a second READY_CHECK starts it again;
// the note is the active one (Notes:Active, as the leader's view reads it); markers and spells become icons; the preview and /crt check reminders; the saved
// place (readycheck.jobs.point); the defaults; the Settings tab's "Ready check reminders" rows with their enabledIf.
// Usage: node run_readycheck_jobs.js <addon folder>
const fs = require('fs');
const path = require('path');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const W = process.argv[2];
if (!W) { console.error('usage: node run_readycheck_jobs.js <addon folder>'); process.exit(2); }
const read = (f) => fs.readFileSync(path.join(W, f), 'utf8');
const panel = read('CRT_Core/UI/Panel.lua');
// The shared fade, as it is in Panel.lua: from its "local fades" line to the function after UI.CancelFade.
const fadeStart = panel.indexOf('local fades = {}');
const fadeEnd = panel.indexOf('function UI.SetFrameTitle');
if (fadeStart < 0 || fadeEnd < fadeStart) { console.error('FAIL UI.FadeOut and UI.CancelFade not found in Panel.lua'); process.exit(1); }
const fade = 'local ADDON, CRT = ...\nlocal UI = CRT.UI\n' + panel.slice(fadeStart, fadeEnd);

const harness = require('./theme_stub')(W) + `
local SRC = ...
local fails, passes = 0, 0
local function check(ok, what) if ok then passes = passes + 1 else fails = fails + 1 print("FAIL " .. what) end end
format = string.format
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function date() return "2026-12-17 12:00" end
function time() return 1800000000 end
STANDARD_TEXT_FONT = "Fonts\\\\FRIZQT__.TTF"

-- frames ----------------------------------------------------------------------------------------------------------
local frames = {}
local function mock(kind, parent, template, name)
  local m = { kind = kind, parent = parent, template = template, name = name, shown = true, pts = {}, w = 0, h = 0,
    text = "", scripts = {}, alpha = 1, scale = 1 }
  frames[#frames + 1] = m
  local methods = {
    SetPoint = function(self, point, rel, rp, x, y)
      if type(rel) == "number" then rel, rp, x, y = nil, nil, rel, rp end
      if type(rp) == "number" then rp, x, y = nil, rp, x end
      table.insert(self.pts, { point = point, rel = rel, rp = rp or point, x = x or 0, y = y or 0 })
    end,
    ClearAllPoints = function(self) self.pts = {} end,
    GetPoint = function(self, i) local p = self.pts[i or 1] if p then return p.point, p.rel, p.rp, p.x, p.y end end,
    GetParent = function(self) return self.parent end,
    GetName = function(self) return self.name end,
    SetSize = function(self, w, h) self.w, self.h = w, h end,
    SetWidth = function(self, w) self.w = w end, SetHeight = function(self, h) self.h = h end,
    GetWidth = function(self) return self.w end, GetHeight = function(self) return self.h end,
    Show = function(self) if not self.shown then self.shown = true local s = self.scripts.OnShow if s then s(self) end end end,
    Hide = function(self) if self.shown then self.shown = false local s = self.scripts.OnHide if s then s(self) end end end,
    SetShown = function(self, on) if on then self:Show() else self:Hide() end end,
    IsShown = function(self) return self.shown end,
    IsVisible = function(self) local f = self while f do if not f.shown then return false end f = f.parent end return true end,
    SetScript = function(self, k, fn) self.scripts[k] = fn end,
    GetScript = function(self, k) return self.scripts[k] end,
    HookScript = function(self, k, fn) local old = self.scripts[k] self.scripts[k] = function(...) if old then old(...) end fn(...) end end,
    RegisterEvent = function(self, e) self.events = self.events or {} self.events[e] = true end,
    CreateTexture = function(self) return mock("Texture", self) end,
    CreateFontString = function(self, _, _, tpl) local fs = mock("FontString", self) fs.fontObject = tpl return fs end,
    SetText = function(self, t) self.text = t end, GetText = function(self) return self.text end,
    GetStringWidth = function(self) return #(self.text or "") * 6 end,
    GetUnboundedStringWidth = function(self) return #(self.text or "") * 6 end,
    -- wrapped at its width: a line per width of text
    GetStringHeight = function(self)
      local size, w, natural = self.fontSize or 12, self.w or 0, #(self.text or "") * 6
      if w > 0 and natural > w then return math.ceil(natural / w) * size end
      return size
    end,
    SetMouseMotionEnabled = function(self, on) self.motion = on and true or false end,
    SetPassThroughButtons = function(self, ...) self.passThrough = { ... } end,
    SetFont = function(self, face, size, flags) self.face, self.fontSize, self.flags = face, size, flags return true end,
    GetFont = function(self) return self.face or "f", self.fontSize or 12, self.flags or "" end,
    SetTextColor = function(self, r, g, b, a) self.rgb = { r, g, b, a or 1 } end,
    SetShadowOffset = function(self, x, y) self.shadow = { x, y } end,
    SetShadowColor = function() end,
    SetAlpha = function(self, a) self.alpha = a end, GetAlpha = function(self) return self.alpha end,
    SetScale = function(self, s) self.scale = s end, GetScale = function(self) return self.scale end,
    EnableMouse = function(self, on) self.mouse = on and true or false end,
    SetChecked = function(self, on) self.checked = on and true or false end,
    GetChecked = function(self) return self.checked == true end,
    SetEnabled = function(self, on) self.enabled = on and true or false end,
    HasFocus = function() return false end,
  }
  return setmetatable(m, { __index = function(_, k)
    if methods[k] then return methods[k] end
    if type(k) == "string" and k:find("^%u") then return function() end end
  end })
end
UIParent = mock("Frame", nil, nil, "UIParent")
UIParent:SetSize(1920, 1080)
function CreateFrame(kind, name, parent, template) local f = mock(kind, parent, template, name) if name then _G[name] = f end return f end
function CreateFont()
  return setmetatable({}, { __index = function(_, k)
    if k == "GetFont" then return function() return "f", 12, "" end end
    if k == "GetTextColor" then return function() return 1, 1, 1, 1 end end
    return function() end
  end })
end
local face = "Fonts\\\\CRT.TTF"
CRTFontLarge = { GetFont = function() return face, 16, "" end }
GameTooltip = mock("GameTooltip")

local inCombat = false
function InCombatLockdown() return inCombat end
local clock = 1000
function GetTime() return clock end
function issecretvalue() return false end
local errors = {}
function geterrorhandler() return function(e) errors[#errors + 1] = tostring(e) end end
C_Timer = { After = function() end }

-- you: Abu, a Warrior in a raid
local me = { name = "Abu", class = "WARRIOR", role = "DAMAGER", spec = 71 }
function UnitName(u) if u == "player" then return me.name end end
function UnitClass(u) if u == "player" then return "Warrior", me.class end end
function UnitGroupRolesAssigned() return me.role end
C_SpecializationInfo = { GetSpecialization = function() return 1 end,
  GetSpecializationInfo = function() return me.spec, "Arms", "", 0, me.role end }
function IsInRaid() return false end
function IsInGroup() return false end
function GetNumGroupMembers() return 1 end
local CLASSES = { { "Warrior", "WARRIOR" }, { "Priest", "PRIEST" } }
function GetNumClasses() return #CLASSES end
function GetClassInfo(i) local c = CLASSES[i] if c then return c[1], c[2], i end end
RAID_CLASS_COLORS = { PRIEST = { colorStr = "ffffffff" }, WARRIOR = { colorStr = "ffc69b6d" } }
C_Spell = { GetSpellInfo = function(id) return { name = "Spell" .. id, iconID = 100000 + id } end }

local function tick(seconds)
  local step = 0.05
  for _ = 1, math.floor(seconds / step + 0.5) do
    clock = clock + step
    for _, f in ipairs(frames) do
      local s = f.scripts.OnUpdate
      if s and f:IsVisible() then s(f, step) end
    end
  end
end
local function fire(event, ...)
  for _, f in ipairs(frames) do
    if f.events and f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
  end
end

-- a stand-in CRT ----------------------------------------------------------------------------------------------------
local previews, pages, helps, sliders, dropdowns, previewButtons, placements = {}, {}, {}, {}, {}, {}, {}
local UI = { PAGE_W = 1026, PAGE_H = 612, CONTROL_ROW_H = 32,
  Usable = function(f, ...) if not f then return true end local ok, why = f(...) if ok then return true end return false, why end,
  DisabledCover = function() return { Set = function(self, ok, why) self.ok, self.reason = ok, why end } end,
  DisabledReason = function() return true end,
  FitButton = function() end,
  TooltipOwner = function() end,
  LinkButton = function() end,
}
local CRT = { UI = UI, Print = function() end,
  -- the alerts engine Notes/Engine.lua hooks into: no run, no rehearsal
  Alerts = { onPull = {}, OnChange = function() end, RegisterBlock = function() end } }
CRT_THEME(CRT, UI)
assert(load(SRC.fade, "Fade"))("CowfeeRaidTools", CRT)
function UI:RegisterPreview(key, fn) previews[key] = fn end
function UI:RegisterLayer(key, f) f.layer = key end
function UI:RegisterThemed() end
local fontHooks, spots = {}, {}
function UI:OnFonts(fn) fontHooks[#fontHooks + 1] = fn end
function UI:RegisterSpot(page, key, control) spots[page .. ":" .. key] = control end
function UI:RegisterPage(key, title, build) pages[key] = build end
function UI:SetTabSelected() end
function UI:Show() end
function UI.ResetButton(parent) return mock("Button", parent) end
function UI.HelpRight(target, title, text) local b = mock("Button", target.parent) helps[#helps + 1] = { target = target, title = title, text = text, b = b } return b end
function UI.TabStrip(parent, tabs) local out = {} for _, t in ipairs(tabs) do out[t.key] = mock("Button", parent) end return out end
function UI.Slider(parent, text, opts)
  local r = mock("Frame", parent)
  r.opts, r.label = opts, text
  r:SetSize((opts.labelWidth or 140) + 5 + (opts.width or 200) + 44, 32)
  r.refresh = function() end
  sliders[text] = r
  return r
end
function UI.Dropdown(parent, text, opts) local r = mock("Frame", parent) r.label, r.opts = text, opts r.refresh = function() end dropdowns[text] = r return r end
function UI.PreviewButton(parent, label, keys, opts)
  local b = mock("Button", parent) b.label, b.keys, b.opts = label, keys, opts or {} b.refresh = function() end
  b:SetSize(#label * 6 + 28, 22)
  previewButtons[label] = b
  return b
end
UI.Placement = {
  GEAR_SIZE = 16, GEAR_GAP = 2,
  Define = function(key, spec)
    local el = { key = key, spec = spec, applied = 0 }
    function el:Attach(frame, handle, opts) self.frame, self.handle, self.opts = frame, handle, opts end
    function el:Apply() self.applied = self.applied + 1 end
    function el:Reset() self.reset = true end
    placements[key] = el
    return el
  end,
  FitHandle = function() end,
}
CRT.RaidReport = { CHECKS = {} }
CRT.Consumables = { LowMinutes = function() return 10 end }
CRT.ReadyCheckWindow = { Apply = function() end }

-- the real modules
for _, name in ipairs({ "CRT_Core/Locale.lua", "CRT_Core/Core.lua", "CRT_Modules/Notes/Parse.lua", "CRT_Modules/Notes/SpecWords.lua",
    "CRT_Modules/Notes/Data.lua", "CRT_Modules/Notes/Engine.lua" }) do
  assert(load(SRC.files[name], "@" .. name))("CowfeeRaidTools", CRT)
end
-- the saved data: Core.lua's defaults for the ready check reminders, and the notes
local function copy(t) if type(t) ~= "table" then return t end local o = {} for k, v in pairs(t) do o[k] = copy(v) end return o end
local defaults = CRT.defaults and CRT.defaults.readycheck and CRT.defaults.readycheck.jobs
check(defaults and defaults.call == true and defaults.seconds == 8 and defaults.size == 1 and defaults.point == nil,
  "defaults: readycheck.jobs { call = true, seconds = 8, size = 1 }, no point")
local jobs = copy(defaults or { call = true, seconds = 8, size = 1 })
CRT.db = { readycheck = { jobs = jobs, tab = "auto", include = {} }, consumables = {},
  notes = { list = {}, nextId = 10, trustedOnly = true, alert = { enabled = true, seconds = 10 } } }

-- the difficulty and the next boss on the route, which never change the note read (only the active note does)
local difficulty, difficultyID, nextBoss = "Mythic", 16, nil
CRT.AlertDraft = { CurrentDifficulty = function() return difficulty end, CurrentDifficultyID = function() return difficultyID end }
CRT.AlertCountdown = { NextBoss = function() return nextBoss end }

assert(load(SRC.files["CRT_Modules/ReadyCheck/Jobs.lua"], "@Jobs.lua"))("CowfeeRaidTools", CRT)
assert(load(SRC.files["CRT_Modules/ReadyCheck/Page.lua"], "@Page.lua"))("CowfeeRaidTools", CRT)
local Jobs = CRT.ReadyJobs
check(Jobs ~= nil, "CRT.ReadyJobs exists")
Jobs = Jobs or {}

local MINE = table.concat({
  "tag:Abu;assign:Pick up egg: Melee edge;",
  "tag:Abu Cheo;assign:Tentacle Soak: Left Soak #2 Eggs;",
  "tag:Cheo;assign:Not mine: at all;",
  "tag:Abu;assign:Pick up: Left side small eggs;",
  "tag:Abu;assign:{cross} Kick and mark add #1;",
}, "\\n")
local list = CRT.db.notes.list
list["1"] = { name = "Boss A", encounterID = 100, difficulty = "Heroic", raw = "tag:Abu;assign:Heroic: the active note;" }
list["2"] = { name = "Boss A", encounterID = 100, difficulty = "Mythic", raw = MINE }
list["3"] = { name = "Boss B", encounterID = 200, difficulty = "Mythic", raw = "tag:Abu;assign:Boss B: next on the route;" }
list["4"] = { name = "Loose", raw = "tag:Abu;assign:Loose: a note with no boss;" }
list["5"] = { name = "Boss C", encounterID = 300, difficulty = "Mythic", raw = "tag:Cheo;assign:Not for you;" }
CRT.db.notes.active = "1"

local function frame() return _G.CowfeeRaidToolsReadyJobs end
local function shown() local f = frame() return f ~= nil and f.shown end
local function texts()
  local f, out = frame(), {}
  for _, fs in ipairs(f and f.lineStrings or {}) do if fs.shown then out[#out + 1] = fs.text end end
  return out
end
local H = "|cff" .. UI.Hex("heading")
local function heading(s) return UI.HeadingText(s) end

-- which note ---------------------------------------------------------------------------------------------------------
-- the active note (Notes:Active), the one the raid note window shows and the leader's view reads (#1333), whatever
-- the difficulty or the route says, so both count the same lines
check(type(Jobs.NoteId) == "function" and Jobs.NoteId() == "1", "the active note: " .. tostring(Jobs.NoteId and Jobs.NoteId()))
difficulty = "Heroic"
check(Jobs.NoteId and Jobs.NoteId() == "1", "on any difficulty")
difficulty = "Mythic"
CRT.db.notes.active = "4"
check(Jobs.NoteId and Jobs.NoteId() == "4", "an active note with no boss")
CRT.db.notes.active = nil
nextBoss = 200
check(Jobs.NoteId and Jobs.NoteId() == nil, "no active note: none, even with a next boss on the route")
nextBoss = nil
CRT.db.notes.active = "2"
local lines = type(Jobs.Lines) == "function" and Jobs.Lines() or {}
check(table.concat(lines, "|") == "Pick up egg: Melee edge|Tentacle Soak: Left Soak #2 Eggs|Pick up: Left side small eggs|{cross} Kick and mark add #1",
  "your lines, in note order (Parser.ReadyFor): " .. table.concat(lines, "|"))

-- the markup ----------------------------------------------------------------------------------------------------------
if Jobs.Split then
  local a, b = Jobs.Split("Tentacle Soak: Left Soak #2 Eggs")
  check(a == "Tentacle Soak:" and b == " Left Soak #2 Eggs", "split at the first colon: " .. tostring(a) .. "/" .. tostring(b))
  a, b = Jobs.Split("A: b: c")
  check(a == "A:" and b == " b: c", "only the first colon")
  a, b = Jobs.Split("{cross} Kick and mark add #1")
  check(a == nil and b == "{cross} Kick and mark add #1", "no colon: no heading")
  a, b = Jobs.Split("{spell:8122} Fear: run")
  check(a == "{spell:8122} Fear:" and b == " run", "a colon inside braces is no split: " .. tostring(a))
  a, b = Jobs.Split(": nothing before")
  check(a == nil, "nothing before the colon: no heading")
else
  check(false, "Jobs.Split exists")
end
if Jobs.Markup then
  check(Jobs.Markup("Pick up egg: Melee edge") == heading("Pick up egg:") .. " Melee edge", "the heading part in the heading colour, the rest plain: " .. Jobs.Markup("Pick up egg: Melee edge"))
  local m = Jobs.Markup("{cross} Kick and mark add #1")
  check(m == CRT.MarkerText("{cross} Kick and mark add #1") and m:find("UI-RaidTargetingIcon_7", 1, true) and not m:find(H, 1, true),
    "a line with no colon: one colour, the marker an icon (CRT.MarkerText): " .. m)
  m = Jobs.Markup("{spell:8122} Fear: |cffff0000run|r")
  check(m:find("|T108122:0|t", 1, true) and not m:find("{spell", 1, true) and m:find("|cffff0000run|r", 1, true),
    "{spell:ID} as its icon, colour codes kept: " .. m)
  check(Jobs.Markup("{star} Soak: {moon} left"):find("UI-RaidTargetingIcon_5", 1, true) ~= nil, "markers after the colon too")
  m = Jobs.Markup("Pick |cffff0000up|r egg: Melee")
  check(m == H .. "Pick |cffff0000up|r egg:|r Melee", "a colour inside the heading part: the game's colour stack (since 9.0.1) returns to gold at its |r: " .. m)
  local _, opened = m:gsub("|c", "")
  local _, closed = m:gsub("|r", "")
  check(opened == closed, "as many |r as |c: nothing left open (" .. opened .. " and " .. closed .. ")")
else
  check(false, "Jobs.Markup exists")
end

-- built first in combat (Placement or a preview can build it): the pass-through buttons wait, as the game refuses them
-- in combat, and the first call out of combat sets them
inCombat = true
if placements.readyjobs then placements.readyjobs.spec.build() end
check(frame() and frame().passThrough == nil, "built in combat: no pass-through buttons yet")
inCombat = false

-- a ready check -------------------------------------------------------------------------------------------------------
fire("READY_CHECK", "Leader", 35)
check(shown(), "READY_CHECK with your lines shows the call")
check(frame() and frame().passThrough and frame().passThrough[1] == "LeftButton", "out of combat, the call sets the pass-through buttons")
local f = frame()
if f then
  check(f.layer ~= nil, "registered with a layer")
  check(f.title and f.title.text == "Ready check: your jobs", "the small title: " .. tostring(f.title and f.title.text))
  local got = texts()
  check(#got == 4, "four lines: " .. #got)
  check(got[1] == heading("Pick up egg:") .. " Melee edge" and got[2] == heading("Tentacle Soak:") .. " Left Soak #2 Eggs"
    and got[3] == heading("Pick up:") .. " Left side small eggs" and got[4] == CRT.MarkerText("{cross} Kick and mark add #1"),
    "in note order, each split at its first colon: " .. table.concat(got, " / "))
  local muted, text = { UI.Color("muted") }, { UI.Color("text") }
  check(f.title.rgb and f.title.rgb[1] == muted[1] and f.title.rgb[2] == muted[2], "the title in the muted colour")
  local l1 = f.lineStrings[1]
  check(l1.rgb and l1.rgb[1] == text[1] and l1.rgb[3] == text[3], "the lines in the text colour")
  check(l1.fontSize and l1.fontSize > (f.title.fontSize or 0) and l1.fontSize >= 20, "the lines big, the title small: " .. tostring(l1.fontSize))
  check(l1.flags and l1.flags:find("OUTLINE") and l1.shadow, "an outline and a shadow to read on anything")
  check(f.scale == 1, "size 1")
  check(f.alpha < 1, "it fades in")
  tick(0.5)
  check(f.alpha == 1, "faded in within half a second")
  check(placements.readyjobs and placements.readyjobs.handle and not (placements.readyjobs or { handle = {} }).handle.shown, "locked: no drag box")
end
tick(7)
check(shown(), "still up at 7.5 seconds")
tick(1.5)
check(not shown(), "gone after its 8 seconds and the fade")

-- a second ready check starts it again
fire("READY_CHECK", "Leader", 35)
tick(6)
fire("READY_CHECK", "Leader", 35)
tick(6)
check(shown(), "a second READY_CHECK starts its seconds again")
tick(3)
check(not shown(), "and it goes 8 seconds after that one")

-- its seconds and size
jobs.seconds, jobs.size = 4, 1.5
fire("READY_CHECK", "Leader", 35)
check((frame() or { scripts = {} }).scale == 1.5, "Size scales it")
tick(3.5)
check(shown(), "up at 3.5 of 4 seconds")
tick(1)
check(not shown(), "gone after 4 seconds")
jobs.seconds, jobs.size = 8, 1

-- what hides it early
fire("READY_CHECK", "Leader", 35)
tick(1)
fire("START_PLAYER_COUNTDOWN", "Leader", 10)
tick(0.6)
check(not shown(), "a pull timer hides it")
fire("READY_CHECK", "Leader", 35)
tick(1)
inCombat = true
fire("PLAYER_REGEN_DISABLED")
check(not shown(), "entering combat hides it at once")
fire("READY_CHECK", "Leader", 35)
check(not shown(), "never shows in combat")
inCombat = false
fire("READY_CHECK", "Leader", 35)
tick(1)
local up = (frame() or { scripts = {} }).scripts.OnMouseUp
local fr = frame() or {}
check(up ~= nil and fr.mouse == true and fr.motion == false, "it takes clicks, not hovering")
local through = table.concat(fr.passThrough or {}, ",")
check(through:find("LeftButton", 1, true) and not through:find("RightButton", 1, true), "a left click or drag passes through to the world: " .. through)
if up then up(fr, "LeftButton") end
tick(0.6)
check(shown(), "a left click leaves it")
if up then up(fr, "RightButton") end
tick(0.6)
check(not shown(), "a right-click hides it")

-- a long line wraps at 70% of the screen's width, at any Size
jobs.size = 2
list["6"] = { name = "Long", raw = "tag:Abu;assign:Long: " .. string.rep("word ", 120) .. ";" }
CRT.db.notes.active = "6"
fire("READY_CHECK", "Leader", 35)
fr = frame() or { lineStrings = {} }
local l = fr.lineStrings[1] or {}
check(fr.w * fr.scale <= 1920 * 0.7 + 1, "the call stays inside 70% of the screen: " .. tostring(fr.w * fr.scale))
check(l.w == fr.w and (l.GetStringHeight and l:GetStringHeight() or 0) > (l.fontSize or 0), "the long line wraps inside it")
check(fr.h >= (l.GetStringHeight and l:GetStringHeight() or 0), "and the call is as tall as the wrapped line")
-- a font change draws it again in the new font
face = "Fonts\\\\NEW.TTF"
for _, fn in ipairs(fontHooks) do fn() end
check(l.face == face, "a font change redraws a call on screen: " .. tostring(l.face))
if Jobs.Hide then Jobs:Hide() end
jobs.size = 1
CRT.db.notes.active = "2"

-- nothing to show
jobs.call = false
fire("READY_CHECK", "Leader", 35)
check(not shown(), "Show my ready check reminders off: nothing")
jobs.call = true
CRT.db.notes.active = "5"
fire("READY_CHECK", "Leader", 35)
check(not shown(), "no lines for you: nothing")
CRT.db.notes.active = "2"

-- a ready check reads the active note, here Boss A's Heroic one, even on Mythic
CRT.db.notes.active = "1"
fire("READY_CHECK", "Leader", 35)
check(texts()[1] == heading("Heroic:") .. " the active note", "the active note's lines: " .. tostring(texts()[1]))
if Jobs.Hide then Jobs:Hide() end
CRT.db.notes.active = "2"

-- the preview and /crt check reminders -----------------------------------------------------------------------------
check(previews.readyjobs ~= nil, "a preview key, readyjobs")
if previews.readyjobs then
  previews.readyjobs(true)
  check(shown() and #texts() == 4, "the preview shows your lines for the current note")
  check((placements.readyjobs or { handle = {} }).handle.shown, "unlocked: its drag box shows")
  tick(20)
  check(shown(), "a preview stays")
  local up2 = (frame() or { scripts = {} }).scripts.OnMouseUp
  if up2 then up2((frame() or {}), "RightButton") end
  tick(1)
  check(shown(), "a click doesn't hide the preview")
  previews.readyjobs(false)
  tick(1)
  check(not shown() and not (placements.readyjobs or { handle = {} }).handle.shown, "the preview off hides it")
  CRT.db.notes.active = "5"
  previews.readyjobs(true)
  check(shown() and texts()[1] == heading("Pick up egg:") .. " Melee edge" and #texts() == 1, "no lines of yours: the sample line")
  previews.readyjobs(false)
  CRT.db.notes.active = "2"
end
check(type(Jobs.Test) == "function", "Jobs:Test (/crt check reminders)")
if Jobs.Test then
  Jobs:Test()
  check(shown() and #texts() == 4 and not (placements.readyjobs or { handle = {} }).handle.shown, "/crt check reminders shows the call now, locked")
  tick(9)
  check(not shown(), "and goes after its seconds")
  inCombat = true
  Jobs:Test()
  check(not shown(), "never in combat")
  inCombat = false
end

-- the saved place ----------------------------------------------------------------------------------------------------
local el = placements.readyjobs
check(el ~= nil, "placed by the shared helper (UI.Placement.Define)")
if el then
  local s = el.spec.store()
  check(s.position == nil, "no place saved until it is moved")
  s.position = { point = "TOP", relativePoint = "TOP", x = 10, y = -150 }
  check(jobs.point and jobs.point.x == 10 and jobs.position == nil, "a place is saved as readycheck.jobs.point")
  check(el.spec.store().position == jobs.point, "and read back from it")
  s.position = nil
  check(jobs.point == nil, "a reset clears it")
  local d = type(el.spec.default) == "function" and el.spec.default() or el.spec.default
  -- the game's ready check dialog (ReadyCheckFrame) sits at CENTER, y -10, 112 high: its top at +46
  check(d and d.point == "BOTTOM" and d.relativePoint == "CENTER" and d.x == 0 and d.y * 0.6 > 46 and d.y < 200,
    "by default centred, its bottom above the ready check dialog even at Size 0.6 (offsets are in its scale)")
  check(el.spec.point == "BOTTOM", "held by its bottom, so it grows upward")
  check(el.spec.title == "Ready check reminders", "its title on the Placement panel: " .. tostring(el.spec.title))
end
check(SRC.profiles:find('"readycheck.jobs.point"', 1, true) ~= nil, "Profiles.POSITIONS has readycheck.jobs.point")

-- the Settings tab's group ------------------------------------------------------------------------------------------
local pf = mock("Frame", UIParent)
pf:SetSize(UI.PAGE_W, UI.PAGE_H)
pages.readycheck(pf)
pf.scripts.OnShow(pf)
local boxes = {}
for _, fr in ipairs(frames) do
  if fr.kind == "CheckButton" and fr.label then boxes[fr.label.text] = fr end
end
local box = boxes["Show my ready check reminders"]
local secs, size, prev = sliders["Seconds"], sliders["Size"], previewButtons["Preview"]
check(box and secs and size and prev, "the group's rows: Show my ready check reminders, Seconds, Size, Preview")
if box and secs and size and prev then
  check(box.checked == true, "the box shows the setting")
  box.checked = false box.scripts.OnClick(box)
  check(jobs.call == false, "unticking saves call = false")
  local ok, why = secs.opts.enabledIf()
  check(ok == false and type(why) == "string" and why ~= "", "Seconds greys out with a reason when it is off")
  ok = size.opts.enabledIf()
  check(ok == false, "Size greys out")
  ok = prev.opts.enabledIf and prev.opts.enabledIf()
  check(ok == false, "Preview greys out")
  box.checked = true box.scripts.OnClick(box)
  check(jobs.call == true and secs.opts.enabledIf() == true and size.opts.enabledIf() == true, "ticked again, usable")
  check(secs.opts.min == 3 and secs.opts.max == 20 and secs.opts.get() == 8, "Seconds 3 to 20, reads 8")
  secs.opts.set(12)
  check(jobs.seconds == 12, "Seconds saves")
  check(math.abs(size.opts.min - 0.6) < 1e-9 and math.abs(size.opts.max - 2) < 1e-9 and size.opts.get() == 1, "Size 0.6 to 2.0, reads 1")
  size.opts.set(1.3000000000000003)
  check(jobs.size == 1.3, "Size saves, rounded: " .. tostring(jobs.size))
  check(size.opts.format(1.3) == "130%", "Size reads as a percent: " .. tostring(size.opts.format(1.3)))
  jobs.seconds, jobs.size = 8, 1
  check(prev.keys and prev.keys[1] == "readyjobs" and #prev.keys == 1, "Preview previews readyjobs")
  local title
  for _, h in ipairs(helps) do if h.title == "Ready check reminders" then title = h end end
  local plain = title and (type(title.text) == "string" and title.text or CRT_HELP_PLAIN(title.text)) or ""
  check(title and plain:find("raid leader", 1, true) and plain:find("note", 1, true), "a (?) says what they are and that the raid leader's note sets them")
  -- in the right column's y -300 to -430, which the leader's tab (#1333) leaves free, inside the page's width
  for _, r in ipairs({ box, secs, size }) do
    local p = r.pts[1]
    check(p and p.x >= 0 and p.x + r.w <= UI.PAGE_W and p.y <= -300 and p.y - (r.h > 0 and r.h or 24) >= -430,
      "in its band: " .. tostring(r.label and (r.label.text or r.label)) .. " at " .. tostring(p and p.x) .. ", " .. tostring(p and p.y))
  end
  local tp
  for _, fr2 in ipairs(frames) do if fr2.kind == "FontString" and fr2.text == "Ready check reminders" and fr2.parent ~= UIParent and fr2.pts[1] and fr2.pts[1].point == "TOPLEFT" then tp = fr2.pts[1] end end
  check(tp and tp.y <= -310, "the group starts under the Early Pull Checker's Post to row (to -308): " .. tostring(tp and tp.y))
  check(spots["readycheck:jobs"] == box, "its switch is the readycheck jobs spot, for Start here's link")
  local hp = title and CRT_HELP_PLAIN(title.text) or ""
  check(hp:find("Right-click", 1, true) ~= nil, "the (?) says right-click hides them")
  local pp = prev.pts[1]
  check(pp and pp.rel == box.label and pp.point == "LEFT" and pp.rp == "RIGHT", "Preview sits beside the check box's label")
  check(box.pts[1].x + 26 + #box.label.text * 6 + 12 + prev.w <= UI.PAGE_W, "and inside the page's width")
end

-- /crt check reminders and the .toc ----------------------------------------------------------------------------------
check(SRC.slash:find('msg == "check reminders"', 1, true) ~= nil and SRC.slash:find("ReadyJobs:Test()", 1, true) ~= nil,
  "/crt check reminders runs CRT.ReadyJobs:Test()")
check(SRC.slash:find("/crt check reminders", 1, true) ~= nil, "/crt help all lists it")
check(SRC.start:find('key = "readyJobs", label = "Ready check reminders", path = "readycheck.jobs.call", page = "readycheck", tab = "auto", spot = "jobs"', 1, true) ~= nil,
  "Start here's What's on lists Ready check reminders, linked to its switch")
local pageAt = SRC.toc:find("CRT_Modules\\\\ReadyCheck\\\\Page.lua", 1, true)
local jobsAt = SRC.toc:find("CRT_Modules\\\\ReadyCheck\\\\Jobs.lua", 1, true)
check(pageAt and jobsAt and jobsAt > pageAt, "the .toc loads Jobs.lua after the other ReadyCheck files")

check(#errors == 0, "no errors raised: " .. tostring(errors[1]))
print(passes .. " passed, " .. fails .. " failed")
if fails > 0 then error(fails .. " ready check reminder checks failed") end
`;

function run(code, arg) {
  const L = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(L);
  if (lauxlib.luaL_loadstring(L, to_luastring(code)) !== lua.LUA_OK) { console.error(lua.lua_tojsstring(L, -1)); process.exit(1); }
  arg(L);
  if (lua.lua_pcall(L, 1, 0, 0) !== lua.LUA_OK) { console.log('FAIL ' + lua.lua_tojsstring(L, -1)); process.exit(1); }
}

const files = ['CRT_Core/Locale.lua', 'CRT_Core/Core.lua', 'CRT_Modules/Notes/Parse.lua', 'CRT_Modules/Notes/SpecWords.lua',
  'CRT_Modules/Notes/Data.lua', 'CRT_Modules/Notes/Engine.lua', 'CRT_Modules/ReadyCheck/Page.lua'];
const jobsPath = path.join(W, 'CRT_Modules/ReadyCheck/Jobs.lua');
run(harness, (L) => {
  lua.lua_newtable(L);
  const set = (k, v) => { lua.lua_pushstring(L, to_luastring(v)); lua.lua_setfield(L, -2, to_luastring(k)); };
  set('fade', fade);
  set('profiles', read('CRT_Core/Profiles.lua'));
  set('slash', read('CRT_Core/Slash.lua'));
  set('start', read('CRT_Core/UI/StartPage.lua'));
  set('toc', read('CowfeeRaidTools.toc'));
  lua.lua_newtable(L);
  for (const f of files) set(f, read(f));
  set('CRT_Modules/ReadyCheck/Jobs.lua', fs.existsSync(jobsPath) ? fs.readFileSync(jobsPath, 'utf8') : 'return');
  lua.lua_setfield(L, -2, to_luastring('files'));
});
console.log('ok ready check reminders: the call on a ready check, the note it reads, the preview, the settings group');
