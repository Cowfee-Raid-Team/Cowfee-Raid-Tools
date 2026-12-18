// The pop-out note editor: the real CRT_Modules/Notes/Parse.lua, Data.lua, Engine.lua, EditModel.lua, Render.lua,
// EditorWindow.lua, Settings.lua and Page.lua on mock frames.
//   The model: a note opened and saved with no edit gives the text back byte for byte (CRLF, spacing, unknown
//   fields, the invite list, no newline at the end); timed lines shown only, never rewritten, drops on them
//   refused; add, move and remove on label lines and the invite list change only the names (the invite list
//   players only, its slots kept); names with realms; palette tokens the alerts understand; Quick fill; a drag
//   and its cancel; read-only.
//   The window: the Pop out editor buttons, timers dimmed under their heading, rows and palette chips, a drag
//   with the mouse handlers and Escape,
//   Quick fill, the raw text, Save through Notes:UpdateRaw, the unsaved warning, the permission gate and the
//   personal note. Players from: the current group, the note's invite list or a saved Raid Groups layout (the
//   linked one first, picked when solo), class colours, search, the tokens written, and when the list redraws.
//   Timer lines that follow an assignment line (Links.lua, EditorLinks.lua): the Link banner, Link, the one obvious
//   fix, the row tags and the hover, a row change rewriting the lines that follow it, Not now, read-only.
// Usage: node run_notes_editor.js <Parse.lua> <Data.lua> <Engine.lua> <EditModel.lua> <Render.lua> <EditorWindow.lua> <Settings.lua> <Page.lua> <Links.lua> <EditorLinks.lua> <Palette.lua> <MechNote.lua> <Assign.lua> <AssignBlock.lua> <AssignTab.lua> <EditorAssign.lua> <Interrupts/NoteBlock.lua> <Check.lua> <EditorCheck.lua>
const fs = require('fs');
const themeLua = require('./theme_stub');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const L = lauxlib.luaL_newstate(); lualib.luaL_openlibs(L);
const harness = themeLua(process.argv.slice(2)) + `
local parseSrc, dataSrc, engineSrc, modelSrc, renderSrc, windowSrc, settingsSrc, pageSrc, linksSrc, editorLinksSrc, paletteSrc, mechNoteSrc, assignSrc, assignBlockSrc, assignTabSrc, editorAssignSrc = ...
local edits, buttons, frames, scrolls, events, checks = {}, {}, {}, {}, {}, {}
local focused
local cursor = { 0, 0 }
local function mock(kind, name)
  local m = { shown = true, kind = kind, name = name, scripts = {} }
  return setmetatable(m, { __index = function(t, k)
    if k == "CreateFontString" then return function(self, _, _, font) local f = mock("FontString") rawset(f, "font", font) rawset(f, "parent", self) return f end end
    if k == "CreateTexture" then return function(self) local f = mock("Texture") rawset(f, "parent", self) return f end end
    if k == "SetText" then return function(self, s) rawset(self, "text", s) end end
    if k == "GetText" then return function(self) return rawget(self, "text") or "" end end
    if k == "Show" then return function(self) self.shown = true if self.scripts.OnShow then self.scripts.OnShow(self) end end end
    if k == "Hide" then return function(self) local was = self.shown self.shown = false if was and self.scripts.OnHide then self.scripts.OnHide(self) end end end
    if k == "SetShown" then return function(self, on) if on then self:Show() else self:Hide() end end end
    if k == "IsShown" then return function(self) return self.shown end end
    if k == "IsVisible" then return function(self) local f = self while f do if not f.shown then return false end f = rawget(f, "parent") end return true end end
    if k == "IsMouseOver" then return function(self) return rawget(self, "over") == true end end
    if k == "HasFocus" then return function(self) return focused == self end end
    if k == "SetFocus" then return function(self) if focused and focused ~= self then focused:ClearFocus() end focused = self end end
    if k == "ClearFocus" then return function(self) if focused == self then focused = nil if self.scripts.OnEditFocusLost then self.scripts.OnEditFocusLost(self) end end end end
    if k == "SetEnabled" then return function(self, on) rawset(self, "enabled", on and true or false) end end
    if k == "Enable" then return function(self) rawset(self, "enabled", true) end end
    if k == "Disable" then return function(self) rawset(self, "enabled", false) end end
    if k == "IsEnabled" then return function(self) return rawget(self, "enabled") ~= false end end
    if k == "SetChecked" then return function(self, on) rawset(self, "checked", on and true or false) end end
    if k == "GetChecked" then return function(self) return rawget(self, "checked") == true end end
    if k == "EnableMouse" then return function(self, on) rawset(self, "mouse", on and true or false) end end
    if k == "EnableKeyboard" then return function(self, on) rawset(self, "keyboard", on and true or false) end end
    if k == "SetMultiLine" then return function(self, v) rawset(self, "multi", v) end end
    if k == "SetTexture" then return function(self, v) rawset(self, "texture", v) end end
    if k == "SetAtlas" then return function(self, v) rawset(self, "atlas", v) end end
    if k == "SetTextColor" then return function(self, r, g, b, a) rawset(self, "textColor", { r, g, b, a }) end end
    if k == "SetColorTexture" then return function(self, r, g, b, a) rawset(self, "color", { r, g, b, a }) end end
    if k == "SetBackdropBorderColor" then return function(self, r, g, b, a) rawset(self, "border", { r, g, b, a }) end end
    if k == "SetAlpha" then return function(self, a) rawset(self, "alpha", a) end end
    if k == "SetHeight" then return function(self, h) rawset(self, "height", h) end end
    if k == "SetWidth" then return function(self, w) rawset(self, "width", w) end end
    if k == "SetSize" then return function(self, w, h) rawset(self, "width", w) rawset(self, "height", h) end end
    if k == "GetHeight" then return function(self) return rawget(self, "height") or 400 end end
    if k == "GetWidth" then return function(self) return rawget(self, "width") or 600 end end
    if k == "GetStringHeight" then return function(self) return 12 end end
    if k == "GetStringWidth" then return function(self) return #(rawget(self, "text") or "") * 6 end end
    if k == "GetEffectiveScale" then return function() return 1 end end
    if k == "SetScript" then return function(self, n, fn) self.scripts[n] = fn end end
    if k == "GetScript" then return function(self, n) return self.scripts[n] end end
    if k == "GetParent" then return function(self) return rawget(self, "parent") end end
    if k == "HookScript" then return function(self, n, fn) local old = self.scripts[n] self.scripts[n] = function(...) if old then old(...) end fn(...) end end end
    if k == "RegisterEvent" then return function(self, e) events[e] = self end end
    return function() end end })
end
function CreateFrame(kind, name, parent, template)
  local m = mock(kind, name)
  rawset(m, "parent", parent)
  rawset(m, "template", template)
  if name then _G[name] = m end
  if kind == "EditBox" then edits[#edits + 1] = m elseif kind == "Button" then buttons[#buttons + 1] = m
  elseif kind == "CheckButton" then checks[#checks + 1] = m
  elseif kind == "ScrollFrame" then scrolls[#scrolls + 1] = m else frames[#frames + 1] = m end
  return m
end
format = string.format
date = os.date
strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
UIParent = mock()
UISpecialFrames = {}
tinsert = table.insert
CANCEL = "Cancel"
function GetCursorPosition() return cursor[1], cursor[2] end
local mouseDown = true -- the left button held; a test lets it go to check a press the chip never hears end
function IsMouseButtonDown(b) return b == "LeftButton" and mouseDown end
local lifted
-- a value the game hides: any string starting SECRET
function issecretvalue(v) return type(v) == "string" and v:find("^SECRET") ~= nil end
local inRaid, leader = false, false
local combat = false
function IsInGroup() return inRaid end
function IsInRaid() return inRaid end
function UnitIsGroupLeader() return leader end
function UnitIsGroupAssistant() return false end
local myName = "Gadios"
function UnitName(u) if u == "player" then return myName end end
function UnitClass(u) if u == "player" then return "Priest", "PRIEST" end end
function UnitGroupRolesAssigned() return "HEALER" end
function UnitIsUnit(a, b) return a == "raid1" and b == "player" end
function GetNumGroupMembers() return 1 end
function GetRaidRosterInfo(i) if i == 1 then return "Gadios", 2, 3 end end
function GetTime() return 100 end
function InCombatLockdown() return combat end
function Ambiguate(key, mode) return (key:gsub("%-Sargeras$", "")) end
local CLASSES = { { "Warrior", "WARRIOR" }, { "Priest", "PRIEST" }, { "Death Knight", "DEATHKNIGHT" }, { "SECRETname", "MAGE" }, { "Demon Hunter", "DEMONHUNTER" } }
function GetNumClasses() return #CLASSES end
function GetClassInfo(i) local c = CLASSES[i] return c[1], c[2], i end
function GetClassAtlas(file) return "classicon-" .. file end
local afters = {}
C_Timer = { After = function(_, fn) afters[#afters + 1] = fn end }
local function runTimers() local list = afters afters = {} for _, fn in ipairs(list) do fn() end end
C_ChatInfo = { RegisterAddonMessagePrefix = function() end, SendAddonMessage = function() return 0 end }
C_Spell = { GetSpellInfo = function(id) return { name = "Spell name " .. id, iconID = 1000 + id } end, RequestLoadSpellData = function() end }
-- not theme colours: the game's class colours
RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92, colorStr = "ff3fc7eb" }, PRIEST = { r = 1, g = 1, b = 1, colorStr = "ffffffff" },
  ROGUE = { r = 1, g = 0.96, b = 0.41, colorStr = "fffff468" }, WARRIOR = { r = 0.78, g = 0.61, b = 0.43, colorStr = "ffc69b6d" },
  DEATHKNIGHT = { r = 0.77, g = 0.12, b = 0.23, colorStr = "ffc41e3a" } }
local popups = {}
StaticPopupDialogs = {}
function StaticPopup_Show(key) popups[#popups + 1] = key return { key = key } end
function StaticPopup_Hide() end
local pages, printed = {}, {}
local CRT = {
  Bosses = { OnRouteChange = function() end, RouteIndex = function() end },
  db = { classCache = {}, notes = { list = {}, nextId = 1, trustedOnly = true, personalText = "", editor = {},
    window = { shown = true, locked = true, hidePassed = true, onlyMe = false, fontSize = 14, alpha = 100, bgAlpha = 50, font = "Friz Quadrata" },
    assignments = { shown = true, locked = true, fontSize = 14, alpha = 100, bgAlpha = 50 },
    alert = { enabled = true, seconds = 10, tts = true, ttsSeconds = 3, ttsVolume = 100 } } },
  UI = { PAGE_W = 1026, PAGE_H = 560, SkinScrollBar = function() end, ScrollGutter = function(w) return 6 + (w or 18) end,
    Help = function(parent, title, text) local m = mock() rawset(m, "helpTitle", title) rawset(m, "helpText", text) return m end,
    Dropdown = function(_, label, opts) local m = mock() rawset(m, "label", label) rawset(m, "opts", opts) rawset(m, "refresh", function() end) return m end,
    Slider = function() local m = mock() rawset(m, "refresh", function() end) return m end,
    RegisterLayer = function() end, RegisterPage = function(_, key, title, fn) pages[key] = fn end, Show = function() end,
    SetFrameTitle = function() end, RegisterTab = function() end, SetTabSelected = function() end, SkinTree = function() end,
    SkinButton = function() end, SkinCheckButton = function() end, PANEL_BUTTON_PAD = 14,
    SkinEditBox = function(_, e) rawset(e, "skinned", true) end, LiftOver = function(d) lifted = d end, ShownPopup = function(ret) return ret end,
    PanelButtonWidth = function(w) return math.max(40, math.ceil(w or 0) + 28) end },
  Alerts = { Settings = function() return { bars = {} } end, RegisterBlock = function() end, onPull = {}, OnChange = function() end,
    PeekNextPhase = function() return nil end },
  AlertRules = {},
  NoteReminders = { Build = function() end }, NotePhases = { Build = function() end },
  NoteAlertsTab = { Build = function() end, Select = function() end },
  NoteWindow = { FONTS = { { name = "Friz Quadrata" } }, Flash = function() end },
  NoteComm = { Sharing = function() return nil end, Share = function() end },
  NoteTargets = { List = function() return {} end, Get = function() return nil end },
  Groups = { NUM_SLOTS = 40, Normalize = function(n) if n ~= "" and not n:find("-", 1, true) then return n .. "-Sargeras" end return n end, CreatePreset = function() return "roster1" end, listeners = {} },
}
-- saved Raid Groups layouts: the note's imported invite list (roster1) and another, by name
local PRESETS = {
  { id = 7, name = "Alt team", slots = { "Zed-Sargeras", "Bob-Other", "", "Abu-Sargeras", "zed-sargeras", "Plain-Nowhere", "" } },
  { id = "roster1", name = "Nek'zali Mythic roster", slots = { "Abu-Sargeras", "Gadios-Sargeras", "Rixxy-Sargeras", "Kip-Sargeras", "" } },
}
function CRT.Groups:Presets() return PRESETS end
function CRT.Groups:Find(id) for i, p in ipairs(PRESETS) do if p.id == id then return p, i end end end
function CRT.Groups:OnChange(fn) self.listeners[#self.listeners + 1] = fn end
function CRT.Groups:Fire() for _, fn in ipairs(self.listeners) do fn() end end
CRT.db.roleCache = {}
function CRT.Groups.CachedRole(key) return key and CRT.db.roleCache[key:lower()] end
function CRT:Print(msg) printed[#printed + 1] = msg end
-- the window helper: a frame with content, Place and a strip with SetTitle
function CRT.UI.Window(name, opts)
  local f = CreateFrame("Frame", name, UIParent)
  rawset(f, "opts", opts)
  f.content = CreateFrame("Frame", nil, f)
  f.strip = { SetTitle = function(self, t) rawset(f, "title", t) end }
  rawset(f, "CloseButton", CreateFrame("Button", nil, f))
  f.Place = function() end
  f.shown = false
  if opts.escape ~= false and name then tinsert(UISpecialFrames, name) end
  return f
end
CRT_THEME(CRT, CRT.UI)
assert(load(parseSrc, "Parse.lua"))("CowfeeRaidTools", CRT)
assert(load(dataSrc, "Data.lua"))("CowfeeRaidTools", CRT)
assert(load(engineSrc, "Engine.lua"))("CowfeeRaidTools", CRT)
assert(load(modelSrc, "EditModel.lua"))("CowfeeRaidTools", CRT)
local Model, Notes, Parser, Engine = CRT.NoteEditModel, CRT.Notes, CRT.NoteParser, CRT.NoteEngine
assert(Model and Model.New and Model.Palette, "CRT.NoteEditModel with New and Palette")

local NOTE = table.concat({
  "EncounterID:3470;Difficulty:Mythic;Name:Nek'zali",
  "time:48;ph:1;tag:Abu Gadios;text:Group 1 go in;dur:8;colors:0 1 1 1;DisplayType:Text;",
  "  Time:34; ph:1 ;Tag: Cheoeqar  Abu-Sargeras ;spellid:64843;Custom:keep me;  ",
  "ph:1.5;time:5;spellid:99999;",
  "time:7",
  "time:2:10;ph:1;text:no time it can read;",
  "Melee: Cheoeqar, Abu",
  "Kicks G1:",
  "",
  "Kick order",
  "Something odd ; with: colons",
  "invitelist:Cheoeqar-Sargeras,Abu-Sargeras,,Gadios-Sargeras;",
}, "\\r\\n")
local function rowOf(s, kind, n)
  local k = 0
  for i, r in ipairs(s.rows) do if r.kind == kind then k = k + 1 if k == (n or 1) then return i, r end end end
end
local function lines(text) local out = {} for l in (text .. "\\n"):gmatch("(.-)\\n") do out[#out + 1] = l end return out end
-- every line but those listed is byte for byte the same
local function onlyChanged(before, after, changedLines)
  local a, b = lines(before), lines(after)
  assert(#a == #b, "same number of lines: " .. #a .. " vs " .. #b)
  local allowed = {}
  for _, n in ipairs(changedLines) do allowed[n] = true end
  for i = 1, #a do
    if not allowed[i] then assert(a[i] == b[i], "line " .. i .. " unchanged:\\n  " .. a[i] .. "\\n  " .. b[i]) end
  end
end

-- 1. Round trip: opened and saved with no edit, the text is the same, byte for byte
do
  local samples = { NOTE, NOTE .. "\\r\\n", (NOTE:gsub("\\r\\n", "\\n")), (NOTE:gsub("\\r\\n", "\\n")) .. "\\n\\n", "", "\\n",
    "time:1;tag:A;\\r\\ntime:2;tag:B;\\n  \\t\\nMixed: endings\\r\\n", "# Heading\\n- Abu: bullet\\n---\\n**Tanks**: Abu, Cheo\\nTanks: Abu",
    "  invitelist: A , B ,,C ;  \\ninvitelist:;\\ninvitelist:A" }
  for n, text in ipairs(samples) do
    for _, md in ipairs({ false, true }) do
      local s = Model.New(text, { markdown = md })
      assert(s:Text() == text, "sample " .. n .. " comes back as written")
      assert(not s:Dirty(), "sample " .. n .. " is not dirty")
    end
  end
  -- an add and its remove: the line is written exactly as it was
  local s = Model.New(NOTE)
  local i = rowOf(s, "label", 1)
  assert(s:Add(i, "Rixxy") and s:Dirty(), "an add makes it dirty")
  assert(s:Remove(i, #s:Names(i)) and s:Text() == NOTE and not s:Dirty(), "removing it again gives the text back")
  local inv = rowOf(s, "invite")
  assert(s:Remove(inv, 2) and s:Dirty(), "an invite list remove makes it dirty")
  assert(s:Add(inv, "Abu-Sargeras", "player") and s:Text() == NOTE and not s:Dirty(), "putting the player back gives the text back")
end
print("ok round trip: no edit gives the text back byte for byte, CRLF, spacing and unknown fields kept")

-- 2. Rows in the note's own order, by kind; only label lines and the invite list take names
do
  local s = Model.New(NOTE)
  local kinds = {}
  for i, r in ipairs(s.rows) do kinds[i] = r.kind end
  assert(table.concat(kinds, ",") == "header,timer,timer,timer,timer,unread,label,label,blank,heading,label,invite", table.concat(kinds, ","))
  local _, t = rowOf(s, "timer", 1)
  assert(t.time == "0:48" and t.ph == "1" and t.display == "Text" and t.timer.color, "a timer row: time, phase, display type, colour")
  assert(table.concat(t.tags, " ") == "Abu Gadios" and not t.editable, "a timer row shows its names, not editable")
  assert(s:Names(7)[2] == "Abu" and s.rows[7].label == "Melee", "a label row: its label and names")
  assert(table.concat(s:Names(12), " ") == "Cheoeqar-Sargeras Abu-Sargeras Gadios-Sargeras" and s.rows[12].editable, "the invite list: its players, editable")
  for _, i in ipairs({ 1, 2, 3, 4, 5, 6, 9, 10 }) do
    assert(not s:Add(i, "Abu"), "row " .. i .. " (" .. s.rows[i].kind .. ") takes no names")
  end
  assert(s:Text() == NOTE, "nothing changed")
end
print("ok rows in the note's order; header, timers, headings, text and unread lines take no names")

-- 3. Timed lines are never changed: no add, remove, move, drop, Quick fill or drag from them
do
  local s = Model.New(NOTE)
  for i = 2, 5 do
    assert(not s:Add(i, "Rixxy") and not s:Remove(i, 1) and not s:Move(i, 1, 7) and not s:Move(7, 1, i), "row " .. i .. " refuses edits")
    assert(not s:BeginDrag({ row = i, index = 1 }), "nothing to drag from row " .. i)
    assert(s:BeginDrag({ token = "Rixxy", kind = "player" }) and not s:Drop(i), "a drop on row " .. i .. " is refused")
  end
  s:SetQuickFill(true)
  assert(s:Select(2) == nil and not s:PaletteClick("tank", "general"), "a timer can't be selected for Quick fill")
  -- edits everywhere else leave every timed line byte for byte as written
  assert(s:Add(7, "Rixxy") and s:Remove(7, 1) and s:Add(8, "Zed") and s:Remove(12, 1) and s:Add(12, "Bob", "player"), "label and invite edits")
  local a, b = lines(NOTE:gsub("\\r", "")), lines(s:Text():gsub("\\r", ""))
  for i = 1, 6 do assert(a[i] == b[i], "line " .. i .. " untouched: " .. b[i]) end
  local note = Parser.Parse(s:Text())
  local byLine = {} for _, t in ipairs(note.timers) do byLine[t.line] = t end
  assert(#note.timers == 4 and table.concat(byLine[2].tags, " ") == "Abu Gadios" and #byLine[4].tags == 0, "the timers read the same")
  -- a duplicate, or not one word, is not added; no limit on how many names a line takes
  assert(not s:Add(7, "rixxy") and not s:Add(7, "two words") and not s:Add(7, "a;b") and not s:Add(7, "") and not s:Add(7, "SECRETx"), "duplicates and bad tokens refused")
  local many = Model.New("Soak:")
  for n = 1, 40 do assert(many:Add(1, "P" .. n)) end
  assert(#many:Names(1) == 40, "40 names on one line")
end
print("ok timed lines are shown only: drops, Quick fill and drags refused, never rewritten")

-- 4. Label lines: the names after the colon, separators as written
do
  local s = Model.New(NOTE)
  assert(s:Add(7, "Gadios") and s:LineText(7) == "Melee: Cheoeqar, Abu, Gadios", s:LineText(7))
  assert(s:Remove(7, 1) and s:LineText(7) == "Melee: Abu, Gadios", s:LineText(7))
  assert(s:Move(7, 1, 8) and s:LineText(8) == "Kicks G1: Abu" and s:LineText(7) == "Melee: Gadios", s:LineText(8) .. " / " .. s:LineText(7))
  assert(s:Add(8, "Rixxy-Sargeras") and s:LineText(8) == "Kicks G1: Abu, Rixxy-Sargeras", "a word naming no known player stays as written (#1280): " .. s:LineText(8))
  assert(s:Move(8, 2, 11) and s:LineText(11) == "Something odd ; with: colons, Rixxy-Sargeras", "moved to another label: " .. s:LineText(11))
  onlyChanged(NOTE:gsub("\\r", ""), s:Text():gsub("\\r", ""), { 7, 8, 11 })
  assert(select(2, s:Text():gsub("\\r\\n", "")) == select(2, NOTE:gsub("\\r\\n", "")), "every line end kept")
  local sp = Model.New("Soak:  Abu Cheo  \\nOther:   ")
  assert(sp:Add(1, "Gil") and sp:LineText(1) == "Soak:  Abu Cheo Gil  ", "a space-separated label keeps spaces: [" .. sp:LineText(1) .. "]")
  assert(sp:Add(2, "Gil") and sp:LineText(2) == "Other:   Gil", "an empty label keeps its spaces: [" .. sp:LineText(2) .. "]")
end
print("ok label lines: names after the colon, commas and spaces as written")

-- 5. The invite list: players only, slots kept, its own format
do
  local s = Model.New(NOTE)
  assert(s:Remove(12, 2) and s:LineText(12) == "invitelist:Cheoeqar-Sargeras,,,Gadios-Sargeras;", "a removed player leaves the slot empty: " .. s:LineText(12))
  assert(s:Add(12, "Rixxy-Sargeras", "player") and s:LineText(12) == "invitelist:Cheoeqar-Sargeras,Rixxy-Sargeras,,Gadios-Sargeras;", "a new one fills the first empty slot: " .. s:LineText(12))
  assert(s:Add(12, "Bob", "player") and s:Add(12, "Zed", "player"), "two more")
  assert(s:LineText(12) == "invitelist:Cheoeqar-Sargeras,Rixxy-Sargeras,Bob,Gadios-Sargeras,Zed;", "then on the end: " .. s:LineText(12))
  local inv = Parser.Parse(s:Text()).invite
  assert(#inv == 5 and inv[2] == "Rixxy-Sargeras" and inv[5] == "Zed", "the parser reads it")
  -- only players: General, Groups and Classes chips are refused, and so are such words from a row
  assert(not s:Add(12, "tank", "general") and not s:Add(12, "everyone", "general") and not s:Add(12, "Group2", "group"), "general and group chips refused")
  assert(not s:Add(12, "PRIEST", "class") and not s:Add(12, "DEATHKNIGHT") and not s:Add(12, "deathknight") and not s:Add(12, "G3") and not s:Add(12, "healer"), "class and role words refused")
  assert(not s:Add(12, "Gadios-sargeras", "player"), "a player already there is refused")
  assert(s:BeginDrag({ token = "Group4", kind = "group" }) and not s:Drop(12), "a dropped group does nothing")
  s:SetQuickFill(true)
  assert(s:Select(12) == 12 and not s:PaletteClick("PRIEST", "class") and s:PaletteClick("Kip", "player"), "Quick fill: players only")
  -- a player dragged out of it onto a label, and a label's player into it; a label's group word stays out
  assert(not s:Move(12, 1, 7) and #s:Names(7) == 2, "onto a label that has the name without the realm: refused, never twice (#1280)")
  assert(s:Move(12, 1, 8) and s:Names(8)[1] == "Cheoeqar" and s:LineText(12):find("^invitelist:,Rixxy"), "dragged out, no realm on the label: " .. s:LineText(12))
  assert(s:Move(7, 2, 12) and s:LineText(12):find("^invitelist:Abu,Rixxy"), "a label's player into the empty slot: " .. s:LineText(12))
  assert(s:Add(8, "Group2") and not s:Move(8, 2, 12) and s:Names(8)[2] == "Group2", "a label's group word can't go in")
  -- spaces in the slots, the closing ; and what follows stay as written
  local sp = Model.New("  invitelist: A , B ,,C ;  ")
  assert(sp:Remove(1, 2) and sp:Text() == "  invitelist: A ,  ,,C ;  ", "[" .. sp:Text() .. "]")
  assert(sp:Add(1, "D", "player") and sp:Text() == "  invitelist: A , D ,,C ;  ", "[" .. sp:Text() .. "]")
  local empty = Model.New("invitelist:;\\ninvitelist:A")
  assert(empty:Add(1, "A", "player") and empty:Add(2, "B", "player") and empty:Text() == "invitelist:A;\\ninvitelist:A,B", empty:Text())
end
print("ok the invite list: players only, a removed slot stays empty, separators and format as written")

-- 5b. A word no row can take is never lost; label punctuation kept; what counts as an assignment line
do
  local s = Model.New("invitelist:Two Words,A|x,Abu;\\nKicks: Cheo")
  assert(table.concat(s:Names(1), "/") == "Two Words/A|x/Abu", "the invite list's names as written")
  for k = 1, 2 do
    assert(not s:BeginDrag({ row = 1, index = k }), "a word no row can take is not picked up (" .. k .. ")")
    assert(not s:Move(1, k, 2), "and a move refuses it (" .. k .. ")")
  end
  assert(table.concat(s:Names(1), "/") == "Two Words/A|x/Abu" and not s:Dirty(), "nothing lost")
  assert(s:Move(1, 3, 2) and s:LineText(2) == "Kicks: Cheo, Abu" and s:LineText(1) == "invitelist:Two Words,A|x,;", "a good one still moves: " .. s:LineText(1))
  -- only spaces and commas separate a label's names: removing one keeps every other mark
  local p = Model.New("Soak: Abu (left), Cheo.\\nKicks: Abu, Cheo.")
  assert(table.concat(p:Names(1), "/") == "Abu/(left)/Cheo.", table.concat(p:Names(1), "/"))
  assert(p:Remove(1, 2) and p:LineText(1) == "Soak: Abu, Cheo.", "[" .. p:LineText(1) .. "]")
  assert(p:Remove(2, 1) and p:LineText(2) == "Kicks: Cheo.", "[" .. p:LineText(2) .. "]")
  -- a line is an assignment only when its label is short, plain and not a phase heading
  local kinds = Model.New(table.concat({ "Phase 2: kite adds left", "P1.5: run", "{time:1:30} Abu: soak", "|cffff0000Red|r: Abu",
    "Stack on the boss and then: spread", "Kick order: Abu", "Soak Circle G1: Cheo" }, "\\n"))
  local got = {}
  for i, r in ipairs(kinds.rows) do got[i] = r.kind end
  assert(table.concat(got, ",") == "text,text,text,text,text,label,label", table.concat(got, ","))
  assert(not kinds:Add(1, "Abu") and not kinds:Add(3, "Abu") and kinds:Add(6, "Cheo"), "only the real labels take names")
  -- raid marker codes in a label are no markup (Alex's Soak Ghosts note, 2026-10-31): start, middle, end, {rtN}, any
  -- case; other braces, |T icons and |c colours still are
  local MARKED = { "Soak Ghost at {cross}: Mesmertism", "{rt3} Soak: Abu", "Soak {Triangle} Ghost: Abu", "Soak at {SQUARE}: Abu",
    "{skull}: Abu", "{star}{rt2} Left Right: Abu", "Soak {orb}: Abu", "Soak {spell:1234}: Abu", "{rt9} Soak: Abu",
    "Soak |TInterface\\\\TargetingFrame\\\\UI-RaidTargetingIcon_7:0|t: Abu", "{cross} Stack on the boss then: Abu", "{cross" }
  local marked = Model.New(table.concat(MARKED, "\\n"))
  got = {}
  for i, r in ipairs(marked.rows) do got[i] = r.kind end
  assert(table.concat(got, ",") == "label,label,label,label,label,label,text,text,text,text,text,heading", table.concat(got, ","))
  assert(table.concat(marked:Names(1), "/") == "Mesmertism" and marked.rows[1].label == "Soak Ghost at {cross}", "the name after the colon: " .. table.concat(marked:Names(1), "/"))
  assert(Parser.LooksLikeLabel("{RT7} at {Cross}") and not Parser.LooksLikeLabel("{time") and not Parser.LooksLikeLabel("{}") and not Parser.LooksLikeLabel("{ cross }"), "the parser's own answer")
  assert(marked:BeginDrag({ token = "Rixxy", kind = "player" }) and marked:Drop(1) and marked:LineText(1) == "Soak Ghost at {cross}: Mesmertism, Rixxy", "a drop on it: " .. marked:LineText(1))
  assert(marked:BeginDrag({ row = 1, index = 1 }) and marked:Drop(2) and marked:LineText(2) == "{rt3} Soak: Abu, Mesmertism" and marked:LineText(1) == "Soak Ghost at {cross}: Rixxy", "a move off it: " .. marked:LineText(1))
  assert(marked:Remove(4, 1) and marked:LineText(4) == "Soak at {SQUARE}: ", "a removal keeps the code: [" .. marked:LineText(4) .. "]")
  assert(not marked:Add(7, "Abu") and not marked:Add(10, "Abu"), "the markup lines take no name")
  onlyChanged(table.concat(MARKED, "\\n"), marked:Text(), { 1, 2, 4 })
end
print("ok a word no row can take is never lost; label punctuation kept; phase headings and markup lines stay text")

-- 5c. A class name of two words is one name (Alex's Nymrissa note, 2026-10-21)
do
  local ORB = table.concat({ "Orb Soak 1: Demon Hunter Warlock Priest Monk", "Orb Soak 2: Shaman Monk Druid Rogue",
    "Orb Soak 3: Mage Warlock Death Knight Warrior", "Orb Soak 4: Hunter" }, "\\n")
  local s = Model.New(ORB)
  assert(table.concat(s:Names(1), "/") == "Demon Hunter/Warlock/Priest/Monk", table.concat(s:Names(1), "/"))
  assert(table.concat(s:Names(2), "/") == "Shaman/Monk/Druid/Rogue", table.concat(s:Names(2), "/"))
  assert(table.concat(s:Names(3), "/") == "Mage/Warlock/Death Knight/Warrior", table.concat(s:Names(3), "/"))
  assert(table.concat(s:Names(4), "/") == "Hunter", "Hunter on its own stays Hunter")
  assert(s:Text() == ORB and not s:Dirty(), "opened and read: as written")
  assert(s:Remove(1, 1) and s:LineText(1) == "Orb Soak 1: Warlock Priest Monk", "[" .. s:LineText(1) .. "]")
  assert(s:Remove(3, 3) and s:LineText(3) == "Orb Soak 3: Mage Warlock Warrior", "[" .. s:LineText(3) .. "]")
  onlyChanged(ORB, s:Text(), { 1, 3 })
  -- the one-word spellings in any case; a comma between the words keeps them apart; the spaces as written
  local o = Model.New("Soak: DemonHunter, DEMONHUNTER deathknight\\nSplit: Demon, Hunter\\nWide: Death   Knight, Abu\\nEnd: Abu demon HUNTER")
  assert(table.concat(o:Names(1), "/") == "DemonHunter/DEMONHUNTER/deathknight", table.concat(o:Names(1), "/"))
  assert(table.concat(o:Names(2), "/") == "Demon/Hunter", table.concat(o:Names(2), "/"))
  assert(table.concat(o:Names(3), "/") == "Death   Knight/Abu", table.concat(o:Names(3), "/"))
  assert(table.concat(o:Names(4), "/") == "Abu/demon HUNTER", table.concat(o:Names(4), "/"))
  assert(o:Remove(3, 1) and o:LineText(3) == "Wide: Abu", "[" .. o:LineText(3) .. "]")
  assert(o:Remove(4, 2) and o:LineText(4) == "End: Abu", "[" .. o:LineText(4) .. "]")
  -- dragged from the palette it writes the name as notes write it; moved as one; a second spelling is a duplicate
  local entry
  for _, e in ipairs(Model.Palette({})[4].entries) do if e.class == "DEMONHUNTER" then entry = e end end
  assert(entry and entry.token == "Demon Hunter" and entry.label == "Demon Hunter", "the palette's Demon Hunter")
  local m = Model.New("A: Abu\\nB: Cheo\\nC: DEMONHUNTER\\ninvitelist:Abu;")
  assert(m:BeginDrag({ token = entry.token, kind = "class" }) and m:Drop(1) and m:LineText(1) == "A: Abu, Demon Hunter", "[" .. m:LineText(1) .. "]")
  assert(m:BeginDrag({ token = "Death Knight", kind = "class" }) and m:Drop(2) and m:LineText(2) == "B: Cheo, Death Knight", "[" .. m:LineText(2) .. "]")
  assert(m:BeginDrag({ row = 1, index = 2 }) and m:Drop(2) and m:LineText(2) == "B: Cheo, Death Knight, Demon Hunter" and m:LineText(1) == "A: Abu", "moved as one")
  assert(not m:Move(2, 3, 3) and m:LineText(3) == "C: DEMONHUNTER", "the same class in another spelling is a duplicate")
  assert(not m:Move(2, 3, 4) and not m:Add(4, "Demon Hunter") and not m:Add(4, "DemonHunter", "player"), "never in the invite list")
  assert(m:LineText(4) == "invitelist:Abu;", m:LineText(4))
  assert(not m:Add(1, "Demon Hunters") and not m:Add(1, "Abu Cheo"), "only a class name may hold a space")
  assert(not m:Add(1, "Death\\tKnight") and not m:Add(1, " Death Knight") and not m:Add(1, "Death Knight "), "only spaces, inside it")
  local tab = Model.New("Soak: Demon\\tHunter")
  assert(table.concat(tab:Names(1), "/") == "Demon/Hunter", "a tab keeps two words apart")
  for _, w in ipairs({ "Demon Hunter", "DemonHunter", "DEMONHUNTER", "demon hunter", "Death Knight", "DeathKnight", "Hunter", "PRIEST" }) do
    assert(Model.NotPlayer(w), w .. " is not a player")
  end
  assert(not Model.NotPlayer("Demon") and not Model.NotPlayer("Knight") and not Model.NotPlayer("Abu"), "a word that is no class is a name")
end
print("ok two-word class names: one chip, removed whole, written with the space, the one-word spellings read")

-- 6. Palette tokens: the words the alerts understand
do
  local roster = {
    { key = "Zed-Sargeras", class = "WARRIOR", role = "DAMAGER", subgroup = 1 },
    { key = "Abu-Sargeras", class = "MAGE", role = "TANK", subgroup = 1 },
    { key = "Gadios-Sargeras", class = "PRIEST", role = "HEALER", subgroup = 3 },
    { key = "Bob-Other", class = "ROGUE", role = nil, subgroup = 2 },
    { key = "SECRETkey", class = "MAGE", role = "TANK" },
  }
  local sections = Model.Palette(roster)
  local keys, kinds = {}, {}
  for i, sec in ipairs(sections) do keys[i] = sec.key kinds[i] = sec.kind end
  assert(table.concat(keys, ",") == "players,general,groups,classes", table.concat(keys, ","))
  assert(table.concat(kinds, ",") == "player,general,group,class", "each section's chip kind")
  local p = sections[1].entries
  assert(#p == 4 and p[1].token == "Abu" and p[2].token == "Gadios" and p[3].token == "Zed" and p[4].token == "Bob" and p[4].label == "Bob", "players by role, no realm written (#1280), secret skipped")
  assert(p[4].full == "Bob-Other" and p[1].full == "Abu", "the name the invite list takes: the realm only for another realm")
  assert(p[1].class == "MAGE" and p[1].role == "TANK", "a player's class and role")
  local g = {}
  for _, e in ipairs(sections[2].entries) do g[#g + 1] = e.token end
  assert(table.concat(g, ",") == "everyone,tank,healer,dps,melee,ranged", table.concat(g, ","))
  assert(#sections[3].entries == 8 and sections[3].entries[1].token == "Group1" and sections[3].entries[8].token == "Group8", "Group1..Group8")
  local c = sections[4].entries
  assert(#c == 4 and c[3].token == "Death Knight" and c[3].label == "Death Knight" and c[3].class == "DEATHKNIGHT", "classes by name as notes write them, a hidden class name skipped")
  assert(c[1].token == "Warrior" and c[4].token == "Demon Hunter" and c[4].class == "DEMONHUNTER", "Demon Hunter with its space")
  -- each token is one the alerts read: the player here is a healer priest in raid group 3
  local function mine(word) return Engine:IsMine({ tags = { word } }) end
  inRaid = true
  assert(mine("everyone") and mine("healer") and mine("Group3") and mine("PRIEST") and mine("Gadios"), "everyone, role, group, class and name match")
  assert(not mine("tank") and not mine("dps") and not mine("Group1") and not mine("WARRIOR") and not mine("melee"), "others don't")
  assert(mine("ranged"), "a healer has a position too: a priest is ranged")
  inRaid = false
  local found = Model.Palette(roster, "gro")
  assert(#found[3].entries == 8 and #found[1].entries == 0 and #found[2].entries == 0, "search keeps Group1..8 for 'gro'")
  found = Model.Palette(roster, "death")
  assert(#found[4].entries == 1 and found[4].entries[1].token == "Death Knight", "search finds a class by its name")
end
print("ok palette: players by role, general, Group1..8 and classes, each token one the alerts read; search")

-- 6b. #1280: no realm in the note's text (it breaks NSRT's matching): a chip, a row rewritten, a kick row, the tag lines
-- that follow; the invite list keeps the realm (it invites by it); the alerts still match the plain name
do
  local chip = Model.Palette({ { key = "Abu-Elsewhere", class = "MAGE", role = "TANK" } })[1].entries[1]
  assert(chip.token == "Abu" and chip.full == "Abu-Elsewhere", "a chip of another realm writes the plain name")
  -- the known players (Parse.lua's Players): Abu is in the group; Zed-Realm and the compass words are no one's
  local s = Model.New("Left: Abu-Elsewhere, Cheo\\nNote: re-check the half-way point\\ninvitelist:Kip;\\nSpread: North-East, South-West\\nOff: Zed-Realm",
    { players = { abu = "Abu-Elsewhere" } })
  assert(not s:Add(1, "Abu", "player"), "the plain name is the same player: not added twice")
  assert(s:Add(1, "Zed-Elsewhere", "player") and s:LineText(1) == "Left: Abu, Cheo, Zed", "a row rewritten has no realm: " .. s:LineText(1))
  assert(s:Add(2, "Zed") and s:LineText(2) == "Note: re-check the half-way point Zed", "a sentence keeps its hyphens: " .. s:LineText(2))
  assert(s:Add(4, "Kip", "player") and s:LineText(4) == "Spread: North-East, South-West, Kip", "words naming no player stay: " .. s:LineText(4))
  assert(s:Add(5, "Kip", "player") and s:LineText(5) == "Off: Zed-Realm, Kip", "a player not in the group keeps the word: " .. s:LineText(5))
  assert(s:Move(4, 1, 5) and s:Names(5)[3] == "North-East", "a moved word that names no player keeps its hyphen")
  -- the invite list: a drop of the chip takes its full name, a click too
  assert(s:BeginDrag({ token = chip.token, kind = "player", full = chip.full }) and s:Drop(3), "dropped on the invite list")
  assert(s:LineText(3) == "invitelist:Kip,Abu-Elsewhere;", "the invite list keeps the realm: " .. s:LineText(3))
  s:SetQuickFill(true)
  s:Select(1)
  assert(s:PaletteClick("Rixxy", "player", "Rixxy-Elsewhere") and s:LineText(1) == "Left: Abu, Cheo, Zed, Rixxy", "Quick fill on a row: no realm: " .. s:LineText(1))
  s:Select(3)
  assert(s:PaletteClick("Rixxy", "player", "Rixxy-Elsewhere") and s:LineText(3) == "invitelist:Kip,Abu-Elsewhere,Rixxy-Elsewhere;", "on the invite list: " .. s:LineText(3))
  -- a timed line's tag written from a row has no realm
  local t = Model.New("Left: Abu\\ntime:10;ph:1;tag:Abu;text:Soak;", { players = { abu = "Abu-Elsewhere" } })
  assert(t:SetTimerNames(2, { "Abu-Elsewhere", "Cheo", "Zed-Realm" }) and t:LineText(2) == "time:10;ph:1;tag:Abu Cheo Zed-Realm;text:Soak;", "a tag: " .. t:LineText(2))
  -- a known player moved from a row into the invite list goes by their full name (review round 1)
  local m = Model.New("Left: Abu, Cheo\\ninvitelist:Kip;", { players = { abu = "Abu-Elsewhere" } })
  assert(m:Move(1, 1, 2) and m:LineText(2) == "invitelist:Kip,Abu-Elsewhere;", "the invite list takes the realm: " .. m:LineText(2))
  assert(m:Move(1, 1, 2) and m:LineText(2) == "invitelist:Kip,Abu-Elsewhere,Cheo;", "an unknown one as written: " .. m:LineText(2))
  -- the alerts: a player of another realm (UnitName gives the name alone) matches a line naming them plainly
  local was = myName
  myName = "Abu"
  Engine:ResetTokens()
  assert(Engine:IsMine({ tags = { "Abu" } }) and Engine:IsMine({ tags = { "Abu-Elsewhere" } }), "Abu of another realm matches Abu")
  myName = was
  Engine:ResetTokens()
  -- a timed line written by FormatLine (an alert, a block, a Mech Alert) has no realm either
  local line = Parser.FormatLine({ time = 10, ph = 1, tags = { "Abu-Elsewhere", "healer" }, text = "Soak" })
  assert(line == "time:10;ph:1;tag:Abu healer;text:Soak;", "FormatLine: " .. line)
end
print("ok #1280: no realm written: chips, rows rewritten, tags, FormatLine; the invite list keeps it; Abu still matches")

-- 7. Quick fill, drag and cancel, read-only
do
  local s = Model.New(NOTE)
  assert(not s:PaletteClick("tank", "general"), "Quick fill off: a click adds nothing")
  s:SetQuickFill(true)
  assert(s:Select(10) == nil and s:Select(4) == nil, "a heading or a timer can't be selected")
  assert(s:Select(8) == 8, "a label row is selected")
  assert(s:PaletteClick("tank", "general") and s:PaletteClick("Group2", "group") and table.concat(s:Names(8), " ") == "tank Group2", "clicks add to it")
  s:SetQuickFill(false)
  assert(s.selected == nil and not s:PaletteClick("dps", "general"), "off again: nothing selected")
  assert(s:BeginDrag({ token = "Rixxy", kind = "player" }) and s:Drop(7) and s:Names(7)[3] == "Rixxy", "palette chip dropped on a label")
  assert(s:BeginDrag({ row = 7, index = 3 }) and s:Drop(11) and s:Names(11)[2] == "Rixxy" and #s:Names(7) == 2, "row chip moved to another label")
  local before = s:Text()
  assert(s:BeginDrag({ token = "Nobody", kind = "player" }))
  s:CancelDrag()
  assert(not s:Drop(7) and s:Text() == before, "a cancelled drag drops nothing")
  assert(s:BeginDrag({ token = "Nobody" }) and not s:Drop(nil) and s.drag == nil and s:Text() == before, "dropped outside every row: nothing")
  assert(s:BeginDrag({ row = 7, index = 1 }) and not s:Drop(7) and s:Text() == before, "dropped on its own row: nothing")
  assert(not s:BeginDrag({ row = 10, index = 1 }), "a heading has nothing to drag")
  local r = Model.New(NOTE, { readOnly = true })
  r:SetQuickFill(true)
  assert(not r:Add(7, "X") and not r:Remove(7, 1) and not r:Move(7, 1, 8) and not r:BeginDrag({ token = "X" }) and r:Select(7) == nil, "read-only refuses every edit")
  assert(not r:Remove(12, 1) and r:Text() == NOTE, "and the text is as written")
end
print("ok Quick fill, drag, drag cancel and read-only")

-- The window --------------------------------------------------------------------------------------------------
if not windowSrc then return end
CRT.UI.PanelButton = function(parent, label, h, fn)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate") b:SetText(label) b:SetScript("OnClick", fn) return b
end
-- the title bar's History button (run_notes_history.js tests it)
CRT.UI.HeaderButton = function(parent, label, fn, opts)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate") b:SetText(label) b:SetScript("OnClick", fn)
  b.SetLabel = function(self, t) self:SetText(t) end
  -- as the real one: its tooltip from opts, read at each hover
  if opts and opts.tipTitle then
    b:SetScript("OnEnter", function() GameTooltip:SetText(opts.tipTitle) GameTooltip:AddLine(opts.tipText) end)
  end
  return b
end
assert(load(renderSrc, "Render.lua"))("CowfeeRaidTools", CRT)
assert(load(linksSrc, "Links.lua"))("CowfeeRaidTools", CRT)
assert(load(mechNoteSrc, "MechNote.lua"))("CowfeeRaidTools", CRT)
assert(load(assignSrc, "Assign.lua"))("CowfeeRaidTools", CRT)
assert(load(paletteSrc, "Palette.lua"))("CowfeeRaidTools", CRT)
assert(load(assignBlockSrc, "AssignBlock.lua"))("CowfeeRaidTools", CRT)
assert(load(assignTabSrc, "AssignTab.lua"))("CowfeeRaidTools", CRT)
assert(load(windowSrc, "EditorWindow.lua"))("CowfeeRaidTools", CRT)
assert(load(editorLinksSrc, "EditorLinks.lua"))("CowfeeRaidTools", CRT)
assert(load(editorAssignSrc, "EditorAssign.lua"))("CowfeeRaidTools", CRT)
local checkSrc, editorCheckSrc, editorLinesSrc = select(18, ...)
if checkSrc then
  assert(load(checkSrc, "Check.lua"))("CowfeeRaidTools", CRT)
  assert(load(editorCheckSrc, "EditorCheck.lua"))("CowfeeRaidTools", CRT)
end
if editorLinesSrc then
  assert(load(editorLinesSrc, "EditorLines.lua"))("CowfeeRaidTools", CRT)
end
local editorUndoSrc = select(21, ...)
if editorUndoSrc then
  assert(load(editorUndoSrc, "EditorUndo.lua"))("CowfeeRaidTools", CRT)
end
assert(load(settingsSrc, "Settings.lua"))("CowfeeRaidTools", CRT)
assert(load(pageSrc, "Page.lua"))("CowfeeRaidTools", CRT)
local Editor = CRT.NoteEditor
assert(Editor and Editor.Open and Editor.state, "CRT.NoteEditor with Open")
CRT.Groups.ReadRoster = function() return { { key = "Abu-Sargeras", class = "MAGE", role = "TANK" }, { key = "Gadios-Sargeras", class = "PRIEST", role = "HEALER" },
  { key = "Rixxy-Sargeras", class = "ROGUE", role = "DAMAGER" }, { key = "Kip-Sargeras", class = "WARRIOR", role = "DAMAGER" } } end
local id = Notes:Import(NOTE)
Notes:SetActive(id)
local pf = mock()
pages.notes(pf)
pf:Show()
CRT.NotesPage.Open("notes")
local function redraw() for _, fn in ipairs(Notes.listeners) do fn() end end
local function button(text) for _, b in ipairs(buttons) do if rawget(b, "text") == text then return b end end end
local W = Editor.state
local function paletteChip(token) for _, c in ipairs(W.paletteChips) do if c.shown and c.token == token then return c end end end
local function shownRows() local n = 0 for _, f in ipairs(W.rowFrames) do if f.shown then n = n + 1 end end return n end
local function chipsShown(f) local n = 0 for _, c in ipairs(f.chips) do if c.shown then n = n + 1 end end return n end
-- a press on a chip, the mouse moved and over row rowIndex (nil: over no row), then let go
local function drag(chip, rowIndex)
  cursor = { 100, 100 }
  chip.scripts.OnMouseDown(chip, "LeftButton")
  cursor = { 130, 140 }
  if W.driver.shown then W.driver.scripts.OnUpdate(W.driver) end
  for i, f in ipairs(W.rowFrames) do rawset(f, "over", i == rowIndex) end
  rawset(W.rowsScroll, "over", rowIndex ~= nil)
  if W.driver.shown then W.driver.scripts.OnUpdate(W.driver) end
  chip.scripts.OnMouseUp(chip, "LeftButton")
  for _, f in ipairs(W.rowFrames) do rawset(f, "over", false) end
end
local function click(chip) cursor = { 50, 50 } chip.scripts.OnMouseDown(chip, "LeftButton") if W.driver.shown then W.driver.scripts.OnUpdate(W.driver) end chip.scripts.OnMouseUp(chip, "LeftButton") end

-- 8. Pop out editor: rows, timers dimmed and shown only, the palette, a drag adds and moves, x removes
do
  local pop = button("Pop out editor")
  assert(pop and pop:IsEnabled(), "a Pop out editor button by the Note text")
  assert(button("Pop out"), "and one by the Personal note")
  pop.scripts.OnClick(pop)
  -- a roomy window, so every banner shows in full (section 12d tests a small one)
  rawset(W.left, "height", 900)
  Editor.Refresh()
  assert(W.window.shown and W.session and W.session.base == NOTE and not W.session.readOnly, "it opens the selected note, editable")
  assert(rawget(W.window, "title"):find("Nek'zali", 1, true), "titled with the note")
  assert(W.window.opts.kind == "popout" and W.window.opts.layer == "popups" and W.window.opts.saved() == CRT.db.notes.editor, "a pop-out on the popups layer, its place saved in notes.editor")
  assert(shownRows() == #W.session.rows, "a row per line")
  -- timed lines: under the Timers heading, dimmed, their names as text, no chips, no mouse
  assert(W.timerHeading.shown and W.timerHeading:GetText():find("right-click one to delete it", 1, true), "the Timers heading")
  for i = 2, 5 do
    local f = W.rowFrames[i]
    assert(rawget(f, "alpha") == 0.5, "timer row " .. i .. " dimmed")
    -- (it takes clicks to be selected or deleted, #1294; never a drop: below)
    assert(chipsShown(f) == 0 and rawget(f, "mouse") == (CRT.NoteEditorLines ~= nil), "timer row " .. i .. ": no chips")
  end
  assert(W.rowFrames[2].info:GetText():find("Abu, Gadios", 1, true), "a timer's names shown as text: " .. W.rowFrames[2].info:GetText())
  local chips = W.rowFrames[7].chips
  assert(chips[1].shown and chips[1].text:GetText() == "Cheoeqar" and chips[2].text:GetText() == "Abu" and chips[1].remove.shown, "row 7's names as removable chips")
  assert(chips[2].text.textColor[1] == RAID_CLASS_COLORS.MAGE.r, "a chip in its class colour")
  assert(chipsShown(W.rowFrames[12]) == 3 and W.rowFrames[12].label:GetText() == "Invite list (3):", "the invite list as player chips")
  for _, token in ipairs({ "Abu", "Gadios", "Rixxy", "everyone", "tank", "Group1", "Group8", "Warrior", "Death Knight" }) do
    assert(paletteChip(token), "a palette chip for " .. token)
  end
  assert(rawget(paletteChip("Abu").icon, "atlas") == "classicon-MAGE" and paletteChip("Abu").icon.shown, "a player's class icon")
  assert(paletteChip("Death Knight").text:GetText() == "Death Knight", "a class by its name")
  -- a drop on a timer is refused
  drag(paletteChip("Rixxy"), 4)
  assert(not W.session:Dirty() and not W.ghost.shown, "a drop on a timed line does nothing")
  -- onto an assignment line
  drag(paletteChip("Rixxy"), 8)
  assert(table.concat(W.session:Names(8), " ") == "Rixxy", "dropped on row 8")
  assert(W.raw:GetText():find("Kicks G1: Rixxy\\r\\n", 1, true), "the raw text follows at once")
  assert(W.save:IsEnabled() and W.status:GetText():find("Unsaved", 1, true), "Save on, unsaved changes said")
  -- a row's chip dragged onto another row moves it
  drag(W.rowFrames[7].chips[2], 11)
  assert(table.concat(W.session:Names(11), " ") == "colons Abu" and table.concat(W.session:Names(7), " ") == "Cheoeqar", "Abu moved from row 7 to row 11")
  -- the invite list: a General chip is refused, a player goes in
  local before = W.session:Text()
  drag(paletteChip("tank"), 12)
  drag(paletteChip("Group1"), 12)
  drag(paletteChip("Warrior"), 12)
  assert(W.session:Text() == before, "only players go in the invite list")
  drag(paletteChip("Kip"), 12)
  assert(W.session:LineText(12) == "invitelist:Cheoeqar-Sargeras,Abu-Sargeras,Kip,Gadios-Sargeras;", W.session:LineText(12))
  drag(paletteChip("tank"), nil)
  assert(not W.ghost.shown, "a drop outside the rows does nothing")
  -- x removes, from a label and from the invite list
  local x = W.rowFrames[7].chips[1].remove
  x.scripts.OnClick(x)
  assert(#W.session:Names(7) == 0, "x removes Cheoeqar")
  x = W.rowFrames[12].chips[1].remove
  x.scripts.OnClick(x)
  assert(W.session:LineText(12) == "invitelist:,Abu-Sargeras,Kip,Gadios-Sargeras;", "x empties the invite slot: " .. W.session:LineText(12))
end
print("ok the window: timers dimmed and shown only, chips, drag adds and moves, the invite list takes players only, x removes")

-- 9. Escape cancels a drag; a press that doesn't move is a click; Quick fill
do
  local before = W.session:Text()
  local chip = paletteChip("healer")
  cursor = { 10, 10 }
  chip.scripts.OnMouseDown(chip, "LeftButton")
  cursor = { 60, 10 }
  W.driver.scripts.OnUpdate(W.driver)
  assert(W.ghost.shown and W.session.drag and rawget(W.driver, "keyboard"), "dragging, with the keys caught for Escape")
  rawset(W.rowFrames[8], "over", true) rawset(W.rowsScroll, "over", true)
  W.driver.scripts.OnKeyDown(W.driver, "ESCAPE")
  assert(not W.ghost.shown and not W.driver.shown and W.session.drag == nil and not rawget(W.driver, "keyboard"), "Escape ends it")
  chip.scripts.OnMouseUp(chip, "LeftButton")
  rawset(W.rowFrames[8], "over", false)
  assert(W.session:Text() == before, "and the button let go drops nothing")
  click(paletteChip("Group2"))
  assert(W.session:Text() == before, "a click without Quick fill adds nothing")
  W.quick:SetChecked(true)
  W.quick.scripts.OnClick(W.quick)
  assert(W.session.quickFill, "Quick fill on")
  W.rowFrames[3].scripts.OnMouseDown(W.rowFrames[3])
  assert(W.session.selected == nil, "a timer can't be selected")
  W.rowFrames[8].scripts.OnMouseDown(W.rowFrames[8])
  assert(W.session.selected == 8, "a click on a line selects it")
  click(paletteChip("Group2"))
  click(paletteChip("Abu"))
  assert(table.concat(W.session:Names(8), " ") == "Rixxy Group2 Abu", "clicks fill it: " .. table.concat(W.session:Names(8), " "))
  assert(W.raw:GetText():find("Kicks G1: Rixxy, Group2, Abu", 1, true), "the raw text: " .. W.raw:GetText())
  W.rowFrames[12].scripts.OnMouseDown(W.rowFrames[12])
  click(paletteChip("Group2"))
  click(paletteChip("Rixxy"))
  assert(W.session:LineText(12) == "invitelist:Rixxy,Abu-Sargeras,Kip,Gadios-Sargeras;", "Quick fill on the invite list: players only: " .. W.session:LineText(12))
  W.quick:SetChecked(false)
  W.quick.scripts.OnClick(W.quick)
  local text = W.raw:GetText()
  W.raw:SetText("typed")
  W.raw.scripts.OnTextChanged(W.raw, true)
  assert(W.raw:GetText() == text, "typing in the raw text is undone")
  assert(not W.rawBox.shown and rawget(W.rawButton, "text") == "Raw text", "the raw text hidden at first")
  W.rawButton.scripts.OnClick(W.rawButton)
  assert(W.rawBox.shown and rawget(W.rawButton, "text") == "Hide raw text", "Raw text shows it")
end
print("ok Escape cancels a drag, a click is not a drag, Quick fill, the raw text read-only")

-- 10. Save: through Notes:UpdateRaw, only the names changed, timers untouched
do
  local expected = W.session:Text()
  W.save.scripts.OnClick(W.save)
  local saved = Notes:Get(id).raw
  assert(saved == expected, "the note holds the editor's text")
  -- line 3 listed Melee's players (Cheoeqar, Abu), so it followed Abu's move: only its names changed
  onlyChanged(NOTE:gsub("\\r", ""), saved:gsub("\\r", ""), { 3, 7, 8, 11, 12 })
  local line3 = lines((saved:gsub("\\r", "")))[3]
  assert(line3 == "  Time:34; ph:1 ;Tag: Cheoeqar ;spellid:64843;Custom:keep me;  ", "line 3 follows Melee: " .. line3)
  assert(select(2, saved:gsub("\\r\\n", "")) == select(2, NOTE:gsub("\\r\\n", "")), "line ends kept")
  assert(not W.session:Dirty() and W.session.base == saved and not W.save:IsEnabled(), "a clean session after Save")
  local parsed = Notes:Parsed(id)
  assert(parsed.invite[1] == "Rixxy" and parsed.invite[3] == "Kip", "the stored invite list has the new players")
  assert(CRT.NoteRender.views.Text.text == saved, "the page's rendered note shows it")
end
print("ok Save writes the raw text through Notes:UpdateRaw; only names changed, timers untouched")

-- 11. Unsaved changes warn on close; a clean close doesn't
do
  local kept = Notes:Get(id).raw
  W.window:Hide()
  assert(#popups == 0, "a clean close asks nothing")
  local pop = button("Pop out editor")
  pop.scripts.OnClick(pop)
  drag(paletteChip("Gadios"), 8)
  assert(W.session:Dirty(), "an unsaved change")
  W.window:Hide()
  runTimers()
  assert(popups[#popups] == "COWFEE_RAID_TOOLS_NOTE_EDITOR_UNSAVED", "closing asks")
  assert(lifted and lifted.key == "COWFEE_RAID_TOOLS_NOTE_EDITOR_UNSAVED", "the question is lifted over the editor")
  assert(W.window.shown and W.session:Dirty(), "the editor stays up with the change")
  assert(not Editor.Open({ personal = true }), "the personal note waits")
  StaticPopupDialogs.COWFEE_RAID_TOOLS_NOTE_EDITOR_UNSAVED.OnAccept()
  assert(not W.window.shown and W.session == nil, "Discard closes it")
  runTimers()
  assert(not W.window.shown, "and it stays closed")
  assert(Notes:Get(id).raw == kept, "nothing saved")
end
print("ok unsaved changes warn on close")

-- 12. Following changes from elsewhere; a note changed under unsaved edits is not overwritten
do
  local pop = button("Pop out editor")
  pop.scripts.OnClick(pop)
  local newer = Notes:Get(id).raw .. "\\r\\nHealers: Gadios"
  Notes:UpdateRaw(id, newer)
  assert(W.session.base == newer and W.session.rows[#W.session.rows].label == "Healers", "a clean editor follows a change")
  drag(paletteChip("Abu"), #W.session.rows)
  Notes:UpdateRaw(id, newer .. "\\r\\nShared: by someone")
  assert(W.session:Dirty() and W.session.base == newer, "unsaved edits are kept")
  W.save.scripts.OnClick(W.save)
  assert(Notes:Get(id).raw == newer .. "\\r\\nShared: by someone", "Save doesn't overwrite the newer note")
  assert(W.status:GetText():find("changed since you opened it", 1, true), "and says why")
  StaticPopupDialogs.COWFEE_RAID_TOOLS_NOTE_EDITOR_UNSAVED.OnAccept()
end
print("ok a clean editor follows changes; a note changed under unsaved edits is not overwritten")

-- 13. A raider who can't change the raid note: read-only
do
  inRaid, leader = true, false
  redraw()
  local pop = button("Pop out editor")
  pop.scripts.OnClick(pop)
  assert(W.window.shown and W.session.readOnly, "it opens read-only")
  assert(not W.save:IsEnabled() and not W.quick:IsEnabled(), "Save and Quick fill greyed")
  assert(not W.rowFrames[12].chips[1].remove.shown, "no x on the chips")
  assert(W.status:GetText():find("Only the raid leader", 1, true), "the status says why")
  local before = Notes:Get(id).raw
  drag(paletteChip("Gadios"), 7)
  assert(not W.session:Dirty() and not W.driver.shown, "a drag doesn't start")
  assert(not Editor.Save() and Notes:Get(id).raw == before, "Save writes nothing")
  leader = true
  redraw()
  assert(not W.session.readOnly and W.quick:IsEnabled(), "a promotion unlocks it")
  drag(paletteChip("Gadios"), 7)
  assert(W.session:Dirty(), "an edit")
  leader = false
  assert(not Editor.Save() and Notes:Get(id).raw == before, "Save asks CanEditRaid again")
  StaticPopupDialogs.COWFEE_RAID_TOOLS_NOTE_EDITOR_UNSAVED.OnAccept()
  inRaid, leader = false, false
  redraw()
end
print("ok read-only for a raider who can't change the raid note; Save asks again")

-- 14. The personal note: its own editor, saved with Notes:SetPersonal, timers and markdown lines as written
do
  Notes:SetPersonal("# Mine\\nTanks: Abu\\n- Gadios: a bullet\\ntime:10;ph:1;spellid:64843;")
  inRaid, leader = true, false -- a personal note is yours, whatever your rank
  local pp = button("Pop out")
  pp.scripts.OnClick(pp)
  assert(W.window.shown and W.source.personal and not W.session.readOnly, "the personal note opens, editable")
  assert(rawget(W.window, "title") == "Personal note editor", "titled")
  assert(W.session.rows[1].kind == "heading" and W.session.rows[3].kind == "text" and W.session.rows[2].kind == "label", "# heading and - bullet as written, a label takes names")
  drag(paletteChip("dps"), 4)
  assert(not W.session:Dirty(), "its timed line refuses a drop")
  drag(paletteChip("Gadios"), 2)
  W.save.scripts.OnClick(W.save)
  assert(Notes:Personal() == "# Mine\\nTanks: Abu, Gadios\\n- Gadios: a bullet\\ntime:10;ph:1;spellid:64843;", "saved: " .. Notes:Personal())
  assert(not W.session:Dirty(), "clean after Save")
  W.window:Hide()
  inRaid, leader = false, false
end
print("ok the personal note: opened, edited and saved with only names changed")

-- 15. A theme switch repaints the open editor
do
  local pop = button("Pop out editor")
  pop.scripts.OnClick(pop)
  CRT.UI.SwitchTheme("nitro")
  local chip = paletteChip("Abu")
  local b = CRT.PALETTE.border
  local got = rawget(chip, "border")
  assert(got and got[1] == b[1] and got[2] == b[2] and got[3] == b[3], "a chip's edge in the theme's border colour")
  CRT.UI.SwitchTheme("cowfee")
  b = CRT.PALETTE.border
  got = rawget(chip, "border")
  assert(got[1] == b[1] and got[2] == b[2], "and again after another switch")
  W.window:Hide()
end
print("ok a theme switch repaints the editor")

-- 16. A ghost never sticks: the button let go unheard ends the press; a redraw under a press ends it
do
  local pop = button("Pop out editor")
  pop.scripts.OnClick(pop)
  assert(W.search.skinned, "the Search box is skinned")
  W.from.opts.set("group") -- the palette lists the group, so a roster change redraws it
  local before = W.session:Text()
  local chip = paletteChip("Gadios")
  cursor = { 10, 10 }
  chip.scripts.OnMouseDown(chip, "LeftButton")
  cursor = { 80, 10 }
  W.driver.scripts.OnUpdate(W.driver)
  assert(W.ghost.shown, "dragging")
  mouseDown = false -- let go where the chip never heard it
  W.driver.scripts.OnUpdate(W.driver)
  mouseDown = true
  assert(not W.ghost.shown and not W.driver.shown and W.press == nil and W.session.drag == nil, "the press ends, the ghost goes")
  assert(W.session:Text() == before, "and nothing is dropped")
  -- a roster change redraws the palette under a press: the press ends
  chip = paletteChip("Gadios")
  chip.scripts.OnMouseDown(chip, "LeftButton")
  cursor = { 150, 10 }
  W.driver.scripts.OnUpdate(W.driver)
  assert(W.ghost.shown, "dragging again")
  W.window.scripts.OnEvent(W.window, "GROUP_ROSTER_UPDATE")
  assert(not W.ghost.shown and W.press == nil, "a redraw ends it")
  chip.scripts.OnMouseUp(chip, "LeftButton")
  assert(W.session:Text() == before, "the late button up drops nothing")
  -- a refused drop still redraws: the rows drawn again
  local draws = 0
  local old = Editor.DrawRows
  Editor.DrawRows = function() draws = draws + 1 return old() end
  drag(paletteChip("tank"), 12)
  Editor.DrawRows = old
  assert(draws > 0 and W.session:Text() == before, "a refused drop redraws, changes nothing")
  W.window:Hide()
end
print("ok a ghost never sticks: a button let go unheard or a redraw ends the press; a refused drop redraws")

-- 17. A promotion unlocks a clean read-only editor on the roster event alone
do
  inRaid, leader = true, false
  local pop = button("Pop out editor")
  pop.scripts.OnClick(pop)
  assert(W.session.readOnly, "read-only")
  leader = true
  W.window.scripts.OnEvent(W.window, "GROUP_ROSTER_UPDATE")
  assert(not W.session.readOnly and W.quick:IsEnabled(), "unlocked by GROUP_ROSTER_UPDATE")
  W.window:Hide()
  inRaid, leader = false, false
end
print("ok a promotion unlocks the editor on GROUP_ROSTER_UPDATE")

-- 18. Changed while open or typed: the editor's personal Save and the page's raw Saves never write over it
do
  Notes:SetPersonal("Tanks: Abu")
  local pp = button("Pop out")
  pp.scripts.OnClick(pp)
  drag(paletteChip("Gadios"), 1)
  Notes:SetPersonal("Tanks: Abu\\nNew: line")
  W.save.scripts.OnClick(W.save)
  assert(Notes:Personal() == "Tanks: Abu\\nNew: line" and W.status:GetText():find("changed since you opened it", 1, true), "the editor's personal Save refuses")
  StaticPopupDialogs.COWFEE_RAID_TOOLS_NOTE_EDITOR_UNSAVED.OnAccept()
  -- the page's Note text: typed, then the note changes underneath
  local editor, personal
  for _, e in ipairs(edits) do if rawget(e, "multi") then if not editor then editor = e elseif not personal then personal = e end end end
  redraw()
  local current = Notes:Get(id).raw
  editor:SetText(current .. "\\r\\nTyped: here")
  Notes:UpdateRaw(id, current .. "\\r\\nShared: meanwhile")
  local save = button("Save text changes")
  save.scripts.OnClick(save)
  assert(Notes:Get(id).raw == current .. "\\r\\nShared: meanwhile", "the first Save doesn't write over the change")
  assert(printed[#printed]:find("changed while you were typing", 1, true), "and says so")
  save.scripts.OnClick(save)
  assert(Notes:Get(id).raw == current .. "\\r\\nTyped: here", "a second Save replaces it, by choice")
  -- the personal box: the same
  redraw()
  personal:SetText(Notes:Personal() .. "\\nMine: typed")
  Notes:SetPersonal("Other: text")
  local psave = button("Save personal note")
  psave.scripts.OnClick(psave)
  assert(Notes:Personal() == "Other: text" and printed[#printed]:find("changed in the note editor", 1, true), "the personal Save refuses first")
  psave.scripts.OnClick(psave)
  assert(Notes:Personal():find("Mine: typed", 1, true), "then replaces it")
end
print("ok a note changed while open or typed is never written over without a second Save")

-- 19. Players from: the current group, the note's invite list or a saved Raid Groups layout
do
  -- the model: the choices (the linked layout first), the default, a roster from names
  local function keysOf(list) local out = {} for i, o in ipairs(list) do out[i] = tostring(o.key) end return table.concat(out, ",") end
  assert(keysOf(Model.Sources(PRESETS)) == "group,invite,7,roster1", keysOf(Model.Sources(PRESETS)))
  local src = Model.Sources(PRESETS, "roster1")
  assert(keysOf(src) == "group,invite,roster1,7" and src[1].label == "Current group" and src[2].label == "This note's invite list"
    and src[3].label == "Nek'zali Mythic roster", "the linked layout listed first: " .. keysOf(src))
  assert(Model.DefaultSource(7, false) == 7 and Model.DefaultSource(7, true) == "group" and Model.DefaultSource(nil, false) == "group", "the default")
  local r = Model.Roster({ "A-X", "", "a-x", "B", "SECRETz" }, function(n) return n == "B" and "MAGE" or nil end, function() return "TANK" end)
  assert(#r == 2 and r[1].key == "A-X" and r[1].class == nil and r[2].class == "MAGE" and r[2].role == "TANK", "each name once, class and role")

  -- the window: solo, a note linked to a layout opens on that layout
  inRaid, leader = false, false
  local id2 = Notes:Import("EncounterID:3471;Difficulty:Heroic;Name:Other\\ninvitelist:Abu-Sargeras,Kip-Sargeras,Wren-Elsewhere;\\nSoak: Abu")
  Notes:Get(id2).presetId = 7
  CRT.db.classCache["zed-sargeras"] = "WARRIOR"
  CRT.db.classCache["bob-other"] = "ROGUE" -- known only from the stored class
  CRT.db.classCache["abu-sargeras"] = nil -- known only from the group
  CRT.db.roleCache["abu-sargeras"] = "TANK"
  CRT.db.roleCache["zed-sargeras"] = "DAMAGER"
  assert(Editor.Open({ id = id2 }), "opens")
  assert(W.from.label == "Players from", "the Players from dropdown")
  assert(W.from.opts.get() == 7 and W.playersFrom == 7, "the linked layout picked when solo")
  assert(keysOf(W.from.opts.options()) == "group,invite,7,roster1", "the linked layout listed first")
  local function players()
    local out = {}
    for _, c in ipairs(W.paletteChips) do if c.shown and c.source and c.source.kind == "player" then out[#out + 1] = c.token end end
    return table.concat(out, ",")
  end
  assert(players() == "Abu,Zed,Bob,Plain", "the layout's players by role then name, no realm: " .. players())
  local function colour(token) return paletteChip(token).text.textColor end
  assert(colour("Zed")[1] == RAID_CLASS_COLORS.WARRIOR.r and colour("Bob")[1] == RAID_CLASS_COLORS.ROGUE.r, "class colours from the stored class")
  assert(colour("Abu")[1] == RAID_CLASS_COLORS.MAGE.r and rawget(paletteChip("Abu").icon, "atlas") == "classicon-MAGE", "else the shared lookup, with the class icon")
  assert(not paletteChip("Plain").icon.shown and colour("Plain")[1] == CRT.PALETTE.text[1], "else plain")
  assert(not paletteChip("Gadios"), "not the group's players")
  -- search
  W.search:SetText("ze")
  W.search.scripts.OnTextChanged(W.search, true)
  assert(players() == "Zed", "search filters them: " .. players())
  W.search:SetText("")
  W.search.scripts.OnTextChanged(W.search, true)
  -- the names written as the note's token rules say
  drag(paletteChip("Zed"), 3)
  drag(paletteChip("Bob"), 3)
  assert(W.session:LineText(3) == "Soak: Abu, Zed, Bob", W.session:LineText(3))
  drag(paletteChip("Zed"), 2)
  assert(W.session:LineText(2) == "invitelist:Abu-Sargeras,Kip-Sargeras,Wren-Elsewhere,Zed;", W.session:LineText(2))

  -- the invite list as it is now, edits included
  W.from.opts.set("invite")
  assert(W.playersFrom == "invite" and players() == "Abu,Zed,Kip,Wren", "the invite list's players: " .. players())
  assert(colour("Kip")[1] == RAID_CLASS_COLORS.WARRIOR.r, "a class from the group")
  local x = W.rowFrames[2].chips[2].remove
  x.scripts.OnClick(x)
  assert(players() == "Abu,Zed,Wren", "follows an edit: " .. players())
  local paints = 0
  local oldDraw = Editor.DrawPalette
  Editor.DrawPalette = function() paints = paints + 1 return oldDraw() end
  Editor.Refresh()
  Editor.DrawPalette = oldDraw
  assert(paints == 0, "Refresh itself never draws the palette; its callers do")
  -- the choice is kept for this note
  W.save.scripts.OnClick(W.save)
  W.window:Hide()
  assert(Editor.Open({ id = id2 }) and W.playersFrom == "invite", "remembered on reopening")
  -- the current group
  W.from.opts.set("group")
  assert(players() == "Abu,Gadios,Kip,Rixxy", "the group's players: " .. players())

  -- the roster event redraws only when the group is listed
  local draws = 0
  local old = Editor.DrawPalette
  Editor.DrawPalette = function() draws = draws + 1 return old() end
  W.window.scripts.OnEvent(W.window, "GROUP_ROSTER_UPDATE")
  assert(draws == 1, "group picked: redrawn")
  W.from.opts.set(7)
  draws = 0
  W.window.scripts.OnEvent(W.window, "GROUP_ROSTER_UPDATE")
  assert(draws == 0, "a layout picked: not redrawn")
  Editor.DrawPalette = old
  -- a layout changed, renamed, then deleted
  PRESETS[1].slots[3] = "Newbie-Sargeras"
  PRESETS[1].name = "Alt team B"
  CRT.Groups:Fire()
  assert(paletteChip("Newbie") and players():find("Newbie", 1, true), "a changed layout redraws: " .. players())
  assert(W.from.opts.options()[3].label == "Alt team B", "renamed in the dropdown")
  local alt = table.remove(PRESETS, 1)
  CRT.Groups:Fire()
  assert(W.playersFrom == "group" and keysOf(W.from.opts.options()) == "group,invite,roster1", "a deleted layout falls back to the group")
  assert(players() == "Abu,Gadios,Kip,Rixxy", "and the palette follows: " .. players())
  table.insert(PRESETS, 1, alt)
  W.window:Hide()

  -- in a group, a note opens on the current group (nothing picked for it yet)
  W.picked[id2] = nil
  inRaid, leader = true, true
  assert(Editor.Open({ id = id2 }) and W.playersFrom == "group", "in a group: the current group")
  W.window:Hide()
  inRaid, leader = false, false
  W.picked[id2] = nil
  assert(Editor.Open({ id = id2 }) and W.playersFrom == 7, "solo again: the linked layout")
  -- worked out once on opening: joining a group and an unrelated layout edit leave it
  inRaid = true
  PRESETS[2].name = "Renamed roster"
  CRT.Groups:Fire()
  assert(W.playersFrom == 7, "a layout edit doesn't recompute the default")
  inRaid = false
  W.window:Hide()
  -- the personal note has no invite list to pick
  assert(keysOf(Model.Sources(PRESETS, nil, true)) == "group,7,roster1", "noInvite")
  assert(Editor.Open({ personal = true }) and keysOf(W.from.opts.options()) == "group,7,roster1" and W.playersFrom == "group", "the personal note's choices")
  W.window:Hide()
  -- a note shared to you: its layout is the sender's ("<name> (from <sender>)", Notes:RosterLayout), listed first and
  -- picked when solo; with none from them, none is linked
  PRESETS[#PRESETS + 1] = { id = 9, from = "Kip-Sargeras", name = "Main (from Kip)", slots = { "Kip-Sargeras" } }
  local rid = Notes:Import("EncounterID:3472;Difficulty:Heroic;Name:Shared One\\ninvitelist:Abu-Sargeras;\\nSoak: Abu", "Kip")
  assert(Notes:Get(rid).presetId == nil, "a shared note: no invite-list layout")
  assert(Editor.Open({ id = rid }) and W.playersFrom == 9, "a shared note solo: the sender's layout picked: " .. tostring(W.playersFrom))
  assert(keysOf(W.from.opts.options()) == "group,invite,9,7,roster1", "the sender's layout listed first: " .. keysOf(W.from.opts.options()))
  W.window:Hide()
  table.remove(PRESETS)
  W.picked[rid] = nil
  assert(Editor.Open({ id = rid }) and W.playersFrom == "group", "no layout from the sender: the current group")
  W.window:Hide()
  W.picked[rid] = nil
end
print("ok Players from: the group, the invite list or a layout (linked one first and picked when solo), class colours, search, tokens, refresh")

-- 19b. #1316: a name alone never takes a stored class through your own realm when the shared lookup says the name
-- means players of two classes, or the group's player has another class; a stored class for a name with a realm stays
do
  local Palette = CRT.NotePalette
  local cache = CRT.db.classCache
  cache["saikotic-sargeras"], cache["saikotic-illidan"] = "DRUID", "MAGE"
  local lookup = CRT.NoteRender.ClassLookup({ {}, { { key = "Saikotic-Sargeras", class = "DRUID" } },
    { { key = "saikotic-illidan", class = "MAGE" }, { key = "saikotic-sargeras", class = "DRUID" } } })
  assert(Palette.PlayerClass("Saikotic", lookup) == nil, "two classes: no class, got " .. tostring(Palette.PlayerClass("Saikotic", lookup)))
  local inGroup = CRT.NoteRender.ClassLookup({ { { key = "Saikotic-Illidan", class = "MAGE" } }, { { key = "Saikotic-Sargeras", class = "DRUID" } } })
  assert(Palette.PlayerClass("Saikotic", inGroup) == "MAGE", "the group's player: " .. tostring(Palette.PlayerClass("Saikotic", inGroup)))
  assert(Palette.PlayerClass("Saikotic-Sargeras", lookup) == "DRUID" and Palette.PlayerClass("Saikotic-Illidan", inGroup) == "MAGE",
    "a name with a realm keeps its stored class")
  -- one player of that name: the stored class through your realm still colours, the lookup or none
  cache["solo-sargeras"] = "PALADIN"
  assert(Palette.PlayerClass("Solo", CRT.NoteRender.ClassLookup({ {}, {}, {} })) == "PALADIN", "a stored class the lookup doesn't know")
  assert(Palette.PlayerClass("Solo", nil) == "PALADIN", "no lookup: the stored class")
  cache["saikotic-sargeras"], cache["saikotic-illidan"], cache["solo-sargeras"] = nil, nil, nil
end
print("ok #1316: a name of two classes takes no stored class through your realm; a name with a realm keeps it")

-- 20. Timer lines that follow an assignment line: the Link banner, Link, the fix, row tags, hover, the rewrite, Not now
do
  local EL = CRT.NoteEditorLinks
  local tips = {}
  GameTooltip = { SetOwner = function() end, ClearAllPoints = function() end, SetPoint = function() end, ClearLines = function() end,
    SetText = function(_, t) tips = { t } end, AddLine = function(_, t) tips[#tips + 1] = t end, Show = function() end, Hide = function() tips = {} end }
  local LEFT = "Solex Rixxy Xuelan Crazyoio Sixz Gadios"
  local RIGHT = "Dotsanhots Sarrantha Durayn Abu Granddh Dyspepsia"
  local CENTER = "Cheoeqar Thisisfartaa Skarghan Balevolence Lichkingstoy Djaztech"
  local ls = { "EncounterID:9999;Difficulty:Heroic;Name:Links boss", "Ravenous Feast and Tainted Blood Groups",
    "Left: " .. LEFT:gsub(" ", ", "), "Right: " .. RIGHT:gsub(" ", ", "), "Center: " .. CENTER:gsub(" ", ", ") }
  for _, t in ipairs({ 61, 122, 216, 277, 371, 432 }) do
    ls[#ls + 1] = "time:" .. t .. ";ph:1;tag:" .. LEFT .. ";text:Soak First, Knock Left;DisplayType:Text;"
    ls[#ls + 1] = "time:" .. (t + 2) .. ";ph:1;tag:" .. RIGHT .. ";text:Soak Second, Knock Right;DisplayType:Text;"
    ls[#ls + 1] = "time:" .. (t + 4) .. ";ph:1;tag:Notkvr " .. CENTER .. ";text:Soak Third, Knock Center;DisplayType:Text;"
  end
  local TEXT2 = table.concat(ls, "\\n")
  local nid = Notes:Import(TEXT2)
  assert(Editor.Open({ id = nid }) and W.session.base == TEXT2 and not W.session.readOnly, "the note opens, editable")
  local B = W.banner
  local function bannerText() local out = {} for _, fs in ipairs(B.lines) do if fs.shown then out[#out + 1] = fs:GetText() end end return table.concat(out, "\\n") end
  assert(B.shown, "the banner shows")
  assert(B.title:GetText() == "18 timer lines list the same players as a group row. Link them so they follow the row?", B.title:GetText())
  local body = bannerText()
  assert(body:find("6 lines match Left", 1, true) and body:find("6 lines match Right", 1, true), body)
  assert(body:find("6 lines are close to Center but list Notkvr, who isn't in that row", 1, true), body)
  assert(B.link.shown and B.link:GetText() == "Link 12", "Link 12")
  assert(B.fix.shown and B.fix:GetText() == "Add Notkvr to Center and link all 18", tostring(B.fix:GetText()))
  assert(B.later.shown and B.later:GetText() == "Not now", "Not now")
  -- hover: a Left line says what it follows; a Center line follows nothing
  local leftLine, centerLine = W.rowFrames[6], W.rowFrames[8]
  assert(leftLine.scripts.OnEnter, "a following timer line has a hover")
  leftLine.scripts.OnEnter(leftLine)
  assert(tips[1] == "Follows Left (Ravenous Feast and Tainted Blood Groups)", tostring(tips[1]))
  tips = {}
  if centerLine.scripts.OnEnter then centerLine.scripts.OnEnter(centerLine) end
  assert(tips[1] == nil, "a Center line follows nothing yet")
  -- (a timed line takes clicks to be selected or deleted, #1294, never a drop)
  assert(rawget(leftLine, "mouse") == (CRT.NoteEditorLines ~= nil), "clicks only to select or delete")
  -- Link 12
  B.link.scripts.OnClick(B.link)
  local saved = CRT.NoteLinks.Saved(nid)
  assert(#saved == 2 and saved[1].row == "Left" and #saved[1].sigs == 6 and saved[2].row == "Right", "two links saved")
  assert(CRT.db.notes.links[nid], "under the note's id")
  assert(B.shown and B.title:GetText() == "6 timer lines are close to a group row." and not B.link.shown, "only the near-misses left: " .. B.title:GetText())
  assert(B.fix:GetText() == "Add Notkvr to Center and link all 6", tostring(B.fix:GetText()))
  assert(not W.session:Dirty(), "linking changes no text")
  -- the row tags
  local leftRow = W.rowFrames[3]
  assert(EL.Tag(leftRow) and EL.Tag(leftRow).shown and EL.Tag(leftRow).text:GetText() == "6 lines", "Left's tag")
  assert(not (EL.Tag(W.rowFrames[5]) and EL.Tag(W.rowFrames[5]).shown), "no tag on Center yet")
  EL.Tag(leftRow).scripts.OnEnter(EL.Tag(leftRow))
  assert(tips[1] == "Timer lines that follow Left" and tips[2] == "1:01 P1  Soak First, Knock Left" and #tips == 7, table.concat(tips, " / "))
  -- the fix: Notkvr joins Center and all 18 follow
  B.fix.scripts.OnClick(B.fix)
  assert(table.concat(W.session:Names(5), " ") == CENTER .. " Notkvr", "Notkvr at the end of Center")
  assert(not B.shown, "nothing left to ask")
  assert(#CRT.NoteLinks.Saved(nid) == 3, "three links")
  for _, i in ipairs({ 3, 4, 5 }) do assert(EL.Tag(W.rowFrames[i]).shown and EL.Tag(W.rowFrames[i]).text:GetText() == "6 lines", "row " .. i .. " has 6 lines") end
  assert(W.session:Dirty() and W.save:IsEnabled(), "the row change waits for Save")
  -- move Skarghan from Center to Left: every Left and Center line follows
  drag(W.rowFrames[5].chips[3], 3)
  assert(table.concat(W.session:Names(3), " ") == LEFT .. " Skarghan", "Skarghan on Left")
  local raw = W.raw:GetText()
  local n = 0
  for line in (raw .. "\\n"):gmatch("(.-)\\n") do
    if line:find("Knock Left", 1, true) then n = n + 1 assert(line:find("tag:" .. LEFT .. " Skarghan;text:Soak First, Knock Left;DisplayType:Text;", 1, true), line) end
    if line:find("Knock Center", 1, true) then n = n + 1 assert(line:find(";tag:Cheoeqar Thisisfartaa Balevolence Lichkingstoy Djaztech Notkvr;text:Soak Third, Knock Center;DisplayType:Text;", 1, true), line) end
    if line:find("Knock Right", 1, true) then assert(line:find("tag:" .. RIGHT .. ";", 1, true), "Right untouched") end
  end
  assert(n == 12, "12 lines rewritten")
  W.save.scripts.OnClick(W.save)
  local stored = Notes:Get(nid).raw
  local parsed = CRT.NoteParser.Parse(stored)
  assert(#parsed.timers == 18 and parsed.timers[1].time == 61 and parsed.timers[1].text == "Soak First, Knock Left", "the saved note reads as before")
  assert(table.concat(parsed.timers[1].tags, " ") == LEFT .. " Skarghan", "with the new names")
  assert(not W.banner.shown and EL.Tag(W.rowFrames[3]).text:GetText() == "6 lines", "still linked after Save")
  W.window:Hide()

  -- implicit links on a note shared from someone else: no saved data, Not now hides the banner until the text changes
  local other = Notes:Import((TEXT2:gsub("Heroic", "Normal")))
  assert(other ~= nid and #CRT.NoteLinks.Saved(other) == 0, "a second note, nothing saved")
  assert(Editor.Open({ id = other }) and B.shown, "the banner again")
  local tag = EL.Tag(W.rowFrames[3])
  assert(tag.shown and tag.text:GetText() == "6 lines", "implicit links: Left's 6 lines follow it")
  B.later.scripts.OnClick(B.later)
  assert(not B.shown and CRT.db.notes.links[other].dismissed, "Not now hides it")
  Editor.Refresh()
  assert(not B.shown, "and it stays hidden")
  W.window:Hide()
  assert(Editor.Open({ id = other }) and not B.shown, "reopened: still hidden")
  drag(W.rowFrames[4].chips[1], 3)
  assert(B.shown, "the text changed: it shows again")
  assert(W.raw:GetText():find("tag:" .. LEFT .. " Dotsanhots;", 1, true), "an implicit link followed the move")
  W.session = nil
  W.window:Hide()

  -- a raider who can't change the note: no banner, the tags and hover still say what follows what
  inRaid, leader = true, false
  assert(Editor.Open({ id = nid }) and W.session.readOnly, "read-only")
  assert(not B.shown, "no banner")
  assert(EL.Tag(W.rowFrames[3]).shown, "the tags still show")
  inRaid = false
  W.window:Hide()
end
print("ok timer lines follow their assignment line: the Link banner, Link, the fix, tags, hover, the rewrite, Not now")

-- Assignments (Notes/Assign.lua): the note editor's Add assignment (Notes/EditorAssign.lua), a pasted group list made a
-- block, and the Mech Alerts Assign tab (Notes/AssignTab.lua), both through the block editor (Notes/AssignBlock.lua) and
-- the editor's own palette (Notes/Palette.lua). The ability timeline and the alerts' times are stand-ins here: one
-- mechanic, Ravenous Feast (spell 1234), cast at 0:36, 1:36 and 2:36.
local FEAST = { { ph = 1, t = 36 }, { ph = 1, t = 96 }, { ph = 1, t = 156 } }
local busy = false
local realBusy = Notes.Busy
Notes.Busy = function() return busy end
local savedReminders = {}
CRT.TimelineReference = {
  ForBoss = function() return { { ref = { difficulty = "Mythic", rows = { { name = "Ravenous Feast", spellID = 1234 }, { name = "No casts", spellID = 99 } } } } } end,
  ForGroup = function(_, entries) return entries end,
}
CRT.AlertReminders = {
  Times = function(_, enc, r) if r.spellID == 1234 then return FEAST, "reference" end return {}, "none" end,
  ParseTimes = function(text)
    local out = {}
    for m, s in text:gmatch("(%d+):(%d+)") do out[#out + 1] = { ph = 1, t = tonumber(m) * 60 + tonumber(s) } end
    if #out == 0 then return nil, "bad time '" .. text .. "'" end
    return out
  end,
  FormatTimes = function(list) local o = {} for i, e in ipairs(list) do o[i] = string.format("%d:%02d", math.floor(e.t / 60), e.t % 60) end return "P1 " .. table.concat(o, ", ") end,
  Get = function(_, enc, id) return savedReminders[id] end,
  Save = function(_, enc, id, r) id = id or (#savedReminders + 1) savedReminders[id] = r return id end,
}
local function deep(v) if type(v) ~= "table" then return v end local o = {} for k, x in pairs(v) do o[k] = deep(x) end return o end
CRT.AlertDraft = { trim = strtrim, copy = deep,
  CanEditRaid = function() local ok, why = Notes:CanEditRaid() if ok then return true end return false, why end }
-- the game's confirmation: kept, so a test accepts it (or not)
local confirm
function StaticPopup_ShowCustomGenericConfirmation(info) confirm = info return { info = info } end
local EA, Block, Tab, Assign = CRT.NoteEditorAssign, CRT.NoteAssignBlock, CRT.NoteAssignTab, CRT.NoteAssign
assert(EA and Block and Tab and Assign, "the assignment modules")
local function lineCount(text, pattern) return select(2, text:gsub(pattern, "")) end
-- a press on a chip, moved over block row r (nil: over none), let go: drops on a block editor's rows (state: its palette's)
local function blockDrag(state, ui, chip, r)
  assert(chip, "a chip to drag")
  cursor = { 100, 100 }
  chip.scripts.OnMouseDown(chip, "LeftButton")
  cursor = { 130, 140 }
  if state.driver.shown then state.driver.scripts.OnUpdate(state.driver) end
  for i, f in ipairs(ui.rowFrames) do rawset(f, "over", i == r) end
  rawset(ui.scroll, "over", r ~= nil)
  if state.driver.shown then state.driver.scripts.OnUpdate(state.driver) end
  chip.scripts.OnMouseUp(chip, "LeftButton")
  for _, f in ipairs(ui.rowFrames) do rawset(f, "over", false) end
  rawset(ui.scroll, "over", false)
end
local function typeInto(edit, text) edit:SetText(text) edit.scripts.OnTextChanged(edit, true) end
local function optionLabels(drop) local o = {} for i, e in ipairs(drop.opts.options()) do o[i] = e.label end return table.concat(o, ",") end
local function optionKeys(drop) local o = {} for i, e in ipairs(drop.opts.options()) do o[i] = tostring(e.key) end return table.concat(o, ",") end
local H1 = "assign:assignment 1;name:Assignment 1;"

-- 11. Note editor > Add assignment: a heading and rows of names, no timers or a mechanic's, into the session
do
  W.session = nil
  W.window:Hide()
  inRaid, leader = false, false
  local base = "EncounterID:3470;Difficulty:Mythic;Name:Nek'zali\\nIntro"
  local nid = Notes:Import(base)
  assert(Editor.Open({ id = nid }), "opened")
  local add = W.assignButton
  assert(add and add:GetText() == "Add assignment" and add:IsEnabled(), "Add assignment in the footer")
  assert(W.rawButton:IsEnabled(), "Raw text on with the rows")
  add.scripts.OnClick(add)
  local A, ui = EA.state, W.assignUI
  assert(W.assignOn and W.assignFrame.shown and not W.rowsScroll.shown and not W.rawBox.shown, "the block in place of the rows")
  assert(not W.rawButton:IsEnabled(), "Raw text greyed while Add assignment holds the left side")
  assert(ui.nameEdit:GetText() == "Assignment 1" and #A.block.rows == 1, "a new block, one row")
  assert(A.pick.opts.get() == "new" and optionKeys(A.pick):find("^new"), "Assignment: New, an option the list has")
  assert(optionLabels(A.timersDrop) == "None (names only),Typed times,Mechanics,Ravenous Feast", "Timers: " .. optionLabels(A.timersDrop))
  assert(ui.timesText:GetText():find("No timers", 1, true), "None: no timers")
  assert(rawget(ui.rowFrames[1].remove, "template") == "UIPanelButtonTemplate" and ui.rowFrames[1].remove:GetText() == "x", "the row's x is a panel button")
  -- a player from the editor's own palette onto Row 1: the heading and the row, no timer lines
  blockDrag(W, ui, paletteChip("Abu"), 1)
  assert(W.session:Text() == base .. "\\n\\n" .. H1 .. "\\nRow 1: Abu", "names only, after a blank line: " .. W.session:Text())
  assert(W.save:IsEnabled() and W.session:Dirty(), "unsaved until Save")
  assert(W.raw:GetText() == W.session:Text(), "Raw text follows")
  assert(A.pick.opts.get() == "b:assignment 1" and optionKeys(A.pick) == "new,b:assignment 1", "an untimed block is in the list: " .. optionKeys(A.pick))
  -- the row's label typed; + Row; another player
  typeInto(ui.rowFrames[1].labelEdit, "Left")
  ui:Flush()
  ui.addRow.scripts.OnClick(ui.addRow)
  blockDrag(W, ui, paletteChip("Gadios"), 2)
  assert(W.session:Text():find("\\nLeft: Abu\\nRow 2: Gadios$"), W.session:Text())
  assert(ui.rowFrames[1].textEdit.enabled == false, "no timers: no text to type")
  -- Timers from the mechanic: a timer line per row per cast, marked, its spell, the mechanic on the heading
  A.timersDrop.opts.set(1)
  local t = W.session:Text()
  assert(lineCount(t, "assign:assignment 1/") == 6 and lineCount(t, "spellid:1234;") == 6, "six timer lines: " .. t)
  assert(t:find("\\nassign:assignment 1;name:Assignment 1;for:1234;\\n", 1, true), "the mechanic on the heading")
  assert(t:find("time:36;ph:1;tag:Abu;spellid:1234;text:Left;assign:assignment 1/1/1;", 1, true), t)
  assert(ui.rowFrames[1].textEdit.enabled == true, "timers: the text can be typed")
  assert(ui.timesText:GetText():find("P1 0:36", 1, true), "the casts shown: " .. ui.timesText:GetText())
  assert(ui.rowFrames[1].tag.shown and ui.rowFrames[1].tag.text:GetText() == "3 lines", "the row's tag")
  -- On: Row 2 on cast 2 only
  ui.rowFrames[2].casts.opts.toggle(2)
  t = W.session:Text()
  assert(lineCount(t, "assign:assignment 1/2/") == 1 and t:find("time:96;ph:1;tag:Gadios;", 1, true), "Row 2 on cast 2 only")
  assert(ui.rowFrames[2].tag.text:GetText() == "1 line", "its tag")
  -- nothing linked before Save (the session's text isn't the note's)
  assert(#CRT.NoteLinks.Saved(nid) == 0, "no links saved for unsaved text")
  -- a name another block of the note has is refused, with the reason
  local before = W.session:Text()
  W.session = Model.New(before .. "\\nassign:taken;name:Taken;\\nX:", { base = W.session.base })
  typeInto(ui.nameEdit, "Taken")
  ui:Flush()
  assert(W.status:GetText():find("already has an assignment or a group list named Taken", 1, true), "refused: " .. W.status:GetText())
  assert(not W.session:Text():find("name:Taken;\\nLeft", 1, true) and lineCount(W.session:Text(), "assign:assignment 1/") == 4, "nothing written")
  W.session = Model.New(before, { base = W.session.base })
  typeInto(ui.nameEdit, "Assignment 1")
  ui:Flush()
  -- Done: the rows; Save links Left's lines to it, and a name change there rewrites them
  A.done.scripts.OnClick(A.done)
  assert(not W.assignOn and W.rowsScroll.shown and not W.assignFrame.shown and W.rawButton:IsEnabled(), "back to the rows")
  W.save.scripts.OnClick(W.save)
  local saved = Notes:Get(nid).raw
  assert(lineCount(saved, "assign:assignment 1/") == 4 and saved:find("Left: Abu", 1, true), "saved")
  assert(#CRT.NoteLinks.Saved(nid) == 2, "Save links the block's lines: " .. #CRT.NoteLinks.Saved(nid))
  local left
  for i, row in ipairs(W.session.rows) do if row.kind == "label" and row.label == "Left" then left = i end end
  local EL = CRT.NoteEditorLinks
  assert(left and EL.Tag(W.rowFrames[left]).shown and EL.Tag(W.rowFrames[left]).text:GetText() == "3 lines", "Left's 3 lines follow it")
  drag(paletteChip("Rixxy"), left)
  assert(lineCount(W.session:Text(), "tag:Abu Rixxy;") == 3, "a name change on the row rewrites its lines")
  W.save.scripts.OnClick(W.save)
  -- Add assignment on a row of the block edits that block
  W.session:SetQuickFill(true)
  W.session:Select(left)
  add.scripts.OnClick(add)
  assert(W.assignOn and ui.nameEdit:GetText() == "Assignment 1" and A.timers == 1, "the block of the row selected, with its mechanic")
  assert(table.concat(A.block.rows[1].tokens, ",") == "Abu,Rixxy" and type(A.block.rows[2].casts) == "table", "read back from the note")
  -- the block renamed: its lines follow
  typeInto(ui.nameEdit, "Feast soaks")
  ui:Flush()
  t = W.session:Text()
  assert(t:find("\\nassign:feast soaks;name:Feast soaks;for:1234;\\n", 1, true) and lineCount(t, "assign:feast soaks/") == 4
    and not t:find("Assignment 1", 1, true), "renamed in place")
  -- typed times stay with no players
  A.timersDrop.opts.set("typed")
  typeInto(ui.timesEdit, "0:20, 1:00")
  ui:Flush()
  for k = #A.block.rows[1].tokens, 1, -1 do local x = ui.rowFrames[1].chips[k].remove x.scripts.OnClick(x) end
  for k = #A.block.rows[2].tokens, 1, -1 do local x = ui.rowFrames[2].chips[k].remove x.scripts.OnClick(x) end
  t = W.session:Text()
  assert(t:find("name:Feast soaks;times:1@20,1@60;", 1, true) and lineCount(t, "assign:feast soaks/") == 0, "typed times on the heading: " .. t)
  EA.Refresh()
  assert(A.timers == "typed" and #A.block.times == 2, "read back with no one in a row")
  A.done.scripts.OnClick(A.done)
  W.session:SetQuickFill(false)
  W.session = nil
  W.window:Hide()
  -- read-only: no Add assignment
  inRaid, leader = true, false
  assert(Editor.Open({ id = nid }) and W.session.readOnly and not add:IsEnabled(), "read-only: Add assignment greyed")
  inRaid = false
  W.window:Hide()
end

-- 11b. Note editor > Add assignment > Remove assignment: the block, its timer lines and the blank line before it
do
  W.session = nil
  W.window:Hide()
  inRaid, leader = false, false
  local base = "EncounterID:3470;Difficulty:Mythic;Name:Nek'zali\\nIntro"
  local nid = Notes:Import(base)
  assert(Editor.Open({ id = nid }), "opened")
  local add = W.assignButton
  add.scripts.OnClick(add)
  local A, ui = EA.state, W.assignUI
  assert(A.remove and not A.remove.shown, "no Remove assignment for a new block")
  blockDrag(W, ui, paletteChip("Abu"), 1)
  local added = W.session:Text()
  assert(added ~= base and A.remove.shown and A.remove:IsEnabled(), "shown once it is in the note")
  assert(A.remove:GetText() == "Remove assignment", "its label")
  -- at the end: the note as it was before the add, no blank line left
  confirm = nil
  A.remove.scripts.OnClick(A.remove)
  assert(confirm and confirm.text == "Take the assignment 'Assignment 1' out of the note?" and confirm.acceptText == "Remove", "asked first")
  assert(W.session:Text() == added, "nothing changes until it is accepted")
  confirm.callback()
  assert(W.session:Text() == base, "byte for byte as before: " .. W.session:Text())
  assert(W.status:GetText():find("Removed Assignment 1.", 1, true), "said: " .. W.status:GetText())
  assert(W.assignOn and A.pick.opts.get() == "new" and not A.remove.shown, "back to New assignment")
  -- in the middle: one blank line between the neighbours
  blockDrag(W, ui, paletteChip("Abu"), 1)
  local block = W.session:Text():sub(#base + 1)
  local tail = "\\n\\nNext\\nZ: q"
  W.session = Model.New(base .. block .. tail, { base = W.session.base })
  A.pick.opts.set("b:assignment 1")
  assert(A.remove.shown, "shown for a block the note has")
  confirm = nil
  A.remove.scripts.OnClick(A.remove)
  confirm.callback()
  assert(W.session:Text() == base .. tail, "one blank line: " .. W.session:Text())
  -- read-only: greyed
  A.done.scripts.OnClick(A.done)
  W.session = nil
  W.window:Hide()
  local ro = Notes:Import(base .. block)
  inRaid, leader = true, false
  assert(Editor.Open({ id = ro }) and W.session.readOnly, "read-only")
  W.session.selected = nil
  EA.state.key = "assignment 1"
  W.assignOn = true
  Editor.Refresh()
  assert(A.remove.shown and not A.remove:IsEnabled(), "greyed out when read-only")
  W.assignOn = false
  A.key, A.block = nil, nil
  inRaid = false
  W.session = nil
  W.window:Hide()
end
print("ok Remove assignment: confirm, byte for byte at the end, one blank line in the middle, hidden for a new block, greyed read-only")
print("ok the note editor's Add assignment: names only, a mechanic's timers, On casts, a taken name refused, links on Save, the block of a row, rename, typed times")

-- 12. A pasted note's group list with its timer lines: a banner offers it, a confirmation says what changes
do
  local pasted = table.concat({ "EncounterID:3470;Difficulty:Mythic;Name:Nek'zali", "Orbs", "Odd: Abu, Cheo", "Even: Kip, Zed",
    "time:36;ph:1;tag:Abu Cheo;text:Orbs;colors:1 0 0 1;", "time:96;ph:1;tag:Kip Zed;text:Orbs;", "time:156;ph:1;tag:Abu Cheo;text:Orbs;", "Notes" }, "\\n")
  local pid = Notes:Import(pasted)
  assert(Editor.Open({ id = pid }), "opened")
  local A, ui = EA.state, W.assignUI
  local b = A.banner
  assert(b and b.shown and b.title:GetText():find("Orbs has timer lines", 1, true), "the banner on opening")
  -- Not now hides it until the text changes
  b.later.scripts.OnClick(b.later)
  assert(not b.shown, "Not now")
  W.session = nil
  W.window:Hide()
  assert(Editor.Open({ id = pid }) and not b.shown, "still hidden for the same text")
  A.dismissed = nil
  Editor.Refresh()
  assert(b.shown, "shown again")
  -- Make an Assign block: a confirmation first, nothing changes until it is accepted
  confirm = nil
  b.make.scripts.OnClick(b.make)
  assert(confirm and confirm.text:find("Make an Assign block from Orbs?", 1, true) and confirm.text:find("Its 3 timer lines", 1, true)
    and not confirm.text:find("colours", 1, true), "what changes: " .. tostring(confirm and confirm.text))
  assert(W.session:Text() == pasted, "nothing changed yet")
  confirm.callback()
  local t = W.session:Text()
  assert(W.assignOn and ui.nameEdit:GetText() == "Orbs" and A.block.rows[1].casts == "rotate" and A.block.rows[2].casts == "rotate", "Odd and Even rotate")
  assert(lineCount(t, "assign:orbs/") == 3 and t:find("\\nassign:orbs;name:Orbs;times:1@36,1@96,1@156;\\n", 1, true) and t:find("\\nNotes$"), t)
  assert(t:find("time:36;ph:1;tag:Abu Cheo;text:Orbs;colors:1 0 0 1;assign:orbs/1/1;", 1, true), "the line keeps its colour (#1288): " .. t)
  -- timers from the mechanic: the same casts, the rotation kept
  A.timersDrop.opts.set(1)
  t = W.session:Text()
  assert(lineCount(t, "assign:orbs/") == 3 and lineCount(t, "spellid:1234;") == 3 and A.block.rows[1].casts == "rotate", t)
  assert(optionLabels(A.pick) == "New assignment,Orbs", "now one of the note's blocks: " .. optionLabels(A.pick))
  A.done.scripts.OnClick(A.done)
  assert(not b.shown, "no banner: no list left to make a block")
  -- from the Assignment dropdown too, asked first; refused once: unchanged
  W.session = nil
  W.window:Hide()
  local p2 = Notes:Import((pasted:gsub("Nek'zali", "Second")))
  assert(Editor.Open({ id = p2 }))
  W.assignButton.scripts.OnClick(W.assignButton)
  confirm = nil
  A.pick.opts.set("c:2")
  assert(confirm and W.session:Text() == (pasted:gsub("Nek'zali", "Second")), "asked, nothing changed")
  A.done.scripts.OnClick(A.done)
  W.session = nil
  W.window:Hide()
end
print("ok a pasted group list: the banner, Not now, a confirmation that says what changes, then an Assign block")

-- 12b. #1275: a pasted group list named like a block the note has: Update block, never a copy "Orbs 2"
do
  W.session = nil
  W.window:Hide()
  local T3 = { { ph = 1, t = 36 }, { ph = 1, t = 96 }, { ph = 1, t = 156 } }
  local block = table.concat(Assign.Lines({ name = "Orbs", times = T3, rows = { { label = "Left", text = "", tokens = { "Kip" }, casts = "all" } } }, T3), "\\n")
  local list = table.concat({ "Orbs", "Odd: Abu, Cheo", "Even: Rixxy, Zed", "time:36;ph:1;tag:Abu Cheo;text:Orbs;",
    "time:96;ph:1;tag:Rixxy Zed;text:Orbs;", "time:156;ph:1;tag:Abu Cheo;text:Orbs;" }, "\\n")
  local note = "EncounterID:3470;Difficulty:Mythic;Name:Update One\\nIntro\\n" .. block .. "\\n" .. list .. "\\nNotes"
  local nid = Notes:Import(note)
  assert(Editor.Open({ id = nid }), "opened")
  local A, ui = EA.state, W.assignUI
  local b = A.banner
  assert(b.shown and b.title:GetText():find("Orbs has timer lines", 1, true), "the banner's wording stays")
  confirm = nil
  b.make.scripts.OnClick(b.make)
  assert(confirm and confirm.text:find('"Orbs" is already an assignment. Update it from this list?', 1, true)
    and confirm.text:find("Its 3 timer lines", 1, true) and confirm.acceptText == "Update block", "asks to update: " .. tostring(confirm and confirm.text))
  assert(W.session:Text() == note, "nothing changed yet")
  confirm.callback()
  local t = W.session:Text()
  assert(lineCount(t, "assign:orbs;") == 1 and not t:lower():find("orbs 2", 1, true), "one block, no copy: " .. t)
  assert(t:find("\\nIntro\\nassign:orbs;name:Orbs;times:1@36,1@96,1@156;\\nOdd: Abu Cheo\\nEven: Rixxy Zed\\n", 1, true), "in its place, the list's rows: " .. t)
  assert(lineCount(t, "assign:orbs/") == 3 and not t:find("Left: Kip", 1, true) and t:find("\\nNotes$") and #Assign.Candidates(t) == 0, "the list gone: " .. t)
  assert(W.assignOn and A.key == "orbs" and A.timers == "typed" and ui.nameEdit:GetText() == "Orbs", "the block opens, its typed times")
  assert(A.block.rows[1].label == "Odd" and A.block.rows[1].casts == "rotate", "with the list's rows")
  assert(W.status:GetText():find("Updated Orbs.", 1, true), "said: " .. W.status:GetText())
  A.done.scripts.OnClick(A.done)
  assert(not b.shown, "no banner left")
  W.session = nil
  W.window:Hide()
  -- from the Assignment dropdown: its own label; the block gone before Accept, nothing changes
  local first = "EncounterID:3470;Difficulty:Mythic;Name:Update Two\\n" .. list .. "\\nMiddle\\n" .. block
  local id2 = Notes:Import(first)
  assert(Editor.Open({ id = id2 }))
  W.assignButton.scripts.OnClick(W.assignButton)
  local labels = optionLabels(A.pick)
  assert(labels:find("Update Orbs from this list", 1, true) and not labels:find("Make an Assign block from Orbs", 1, true), "the dropdown: " .. labels)
  confirm = nil
  A.pick.opts.set("c:2")
  assert(confirm and confirm.acceptText == "Update block", "asked to update")
  local gone = Assign.Replace(W.session:Text(), "orbs", {})
  W.session = Model.New(gone, { base = W.session.base })
  W.notice = nil
  confirm.callback()
  assert(W.session:Text() == gone and not W.session:Text():find("assign:", 1, true), "nothing made: " .. W.session:Text())
  assert(W.status:GetText():find("that assignment isn't there any more", 1, true), "said: " .. W.status:GetText())
  -- with the block back, accepted: updated in place after the middle line, the list before it gone
  W.session = Model.New(first, { base = W.session.base })
  W.notice = nil
  confirm = nil
  A.pick.opts.set("c:2")
  confirm.callback()
  t = W.session:Text()
  assert(t:find("Update Two\\nMiddle\\nassign:orbs;name:Orbs;", 1, true) and lineCount(t, "assign:orbs;") == 1, "in place: " .. t)
  -- (a list named like no block still makes a new one: section 12 above)
  A.done.scripts.OnClick(A.done)
  W.session = nil
  W.window:Hide()
end
print("ok a group list named like a block: Update block in place, no copy, its own dropdown label, refused when the block went")

-- 12d. #1288: the note check's banner: double callouts, a line no row lists; Remove old lines (asked first, every line
-- listed, alike lines grouped), Not now; hidden read-only and while Add assignment is open; no warning for a block
-- cast with no lines (Alex, 2026-11-15)
do
  local EC = CRT.NoteEditorCheck
  assert(EC and EC.state, "CRT.NoteEditorCheck")
  W.session = nil
  W.window:Hide()
  local T4 = { { ph = 1, t = 30 }, { ph = 1, t = 90 }, { ph = 1, t = 150 }, { ph = 3, t = 20 } }
  local blk = table.concat(Assign.Lines({ name = "Orbs", times = T4, rows = { { label = "{cross} orb", text = "", tokens = { "Abu" }, casts = { 1, 2, 3 } } } }, T4), "\\n")
  local old = { "time:30;ph:1;tag:Abu;text:Grab {cross} orb;colors:1 0 0 1;", "time:90;ph:1;tag:Abu;text:Grab {cross} orb;colors:1 0 0 1;",
    "time:150;ph:1;tag:Abu;text:Grab {cross} orb;colors:1 0 0 1;", "time:20;ph:3;tag:Rixxy;text:Grab {cross} orb;" }
  local note = "EncounterID:3470;Difficulty:Mythic;Name:Check One\\n" .. blk .. "\\n" .. table.concat(old, "\\n")
    .. "\\ntime:60;ph:1;tag:Quinn;text:Use a defensive;"
  local nid = Notes:Import(note)
  assert(Editor.Open({ id = nid }), "opened")
  local b = EC.state.banner
  assert(b and b.shown and b.title:GetText() == "Note check", "the banner on opening")
  assert(b.doubles.text.shown and b.doubles.text:GetText():find("3 double callouts: a player gets two callouts at once.", 1, true), "doubles: " .. b.doubles.text:GetText())
  assert(b.orphans.text:GetText():find("1 line for a player no group row lists.", 1, true), "orphans")
  assert(rawget(b, "missing") == nil, "no missing casts line: the block's P3 cast with no lines is deliberate")
  assert(b.doubles.button.shown and b.doubles.button:GetText() == "Remove old lines" and b.orphans.button == nil, "Remove old lines; the orphans have no button")
  -- each (?) lists them; every old line, alike lines in one group
  local function tip(k) local t = rawget(k.help, "helpText") return CRT.UI.TooltipPlain(t) end
  local dt = tip(b.doubles)
  assert(dt:find("P1 0:30 Abu: ", 1, true) and dt:find("Remove old lines takes out these lines", 1, true), "doubles tip: " .. dt)
  assert(dt:find("Abu: [^\\n]*, 3 lines %(P1 0:30 to 2:30%)") and dt:find("Rixxy: [^\\n]*, 1 line %(P3 0:20%)"), "grouped: " .. dt)
  assert(tip(b.orphans):find("P1 1:00 Quinn: Use a defensive", 1, true), tip(b.orphans))
  -- Remove old lines: asked first with the same list, nothing changes until it is accepted
  confirm = nil
  b.doubles.button.scripts.OnClick(b.doubles.button)
  assert(confirm and confirm.text:find("Take 4 old lines out of the note? An Assign block replaced them:\\n", 1, true)
    and confirm.text:find("Abu: [^\\n]*, 3 lines %(P1 0:30 to 2:30%)") and confirm.text:find("Rixxy: [^\\n]*, 1 line %(P3 0:20%)")
    and confirm.acceptText == "Remove", "the confirm lists every line: " .. tostring(confirm and confirm.text))
  assert(W.session:Text() == note, "nothing changed yet")
  confirm.callback()
  local t = W.session:Text()
  assert(not t:find("Grab {cross} orb", 1, true) and t:find("Use a defensive", 1, true), "the old lines out: " .. t)
  assert(W.status:GetText():find("Removed 4 old lines.", 1, true) and W.save:IsEnabled(), "said, unsaved: " .. W.status:GetText())
  assert(b.shown and not b.doubles.text.shown and b.orphans.text.shown, "only the orphan line left")
  -- Not now: hidden until the text changes
  b.later.scripts.OnClick(b.later)
  assert(not b.shown, "Not now")
  EC.state.dismissed = nil
  Editor.Refresh()
  assert(b.shown, "shown again")
  -- Add assignment open: hidden
  W.assignButton.scripts.OnClick(W.assignButton)
  assert(W.assignOn and not b.shown, "hidden under Add assignment")
  EA.state.done.scripts.OnClick(EA.state.done)
  assert(b.shown, "back")
  -- three banners (Link, Make an Assign block, Note check) in the smallest window with Raw text open: the rows keep
  -- their room, the note check and the Link banner go short, then the lower banners wait
  Editor.Discard()
  local busy = Notes:Import(note .. "\\nSoaks\\nLeft: Kip Zed\\ntime:40;ph:1;tag:Kip Zed;text:Soak;\\ntime:70;ph:1;tag:Kip Zed;text:Soak;")
  assert(Editor.Open({ id = busy }), "opened")
  assert(W.banner.shown and EA.state.banner.shown and b.shown and b.title.shown, "roomy: all three, the check in full")
  local roomy = W.bannerH
  W.rawShown = true
  rawset(W.left, "height", 340)
  Editor.Refresh() -- the check worked out for this text
  -- every step down only draws again: the links and the group lists are worked out once per Refresh
  local L2, A2 = CRT.NoteLinks, Assign
  local match, cands = L2.Match, A2.Candidates
  local nMatch, nCands = 0, 0
  L2.Match = function(...) nMatch = nMatch + 1 return match(...) end
  A2.Candidates = function(...) nCands = nCands + 1 return cands(...) end
  Editor.Refresh()
  L2.Match, A2.Candidates = match, cands
  -- (the Link banner's match, and the one inside Candidates)
  assert(nCands == 1 and nMatch == 2, "once each: " .. nMatch .. " Match, " .. nCands .. " Candidates")
  local room = 340 - 66 - (150 + 6)
  assert(W.bannerH <= room and W.bannerH < roomy, "the banners fit over the rows: " .. W.bannerH .. " of " .. room)
  assert(W.banner.shown, "the Link banner always shows")
  assert(not b.shown or b.short.shown, "the note check short, or waiting")
  -- a bit more room: the check comes back short
  rawset(W.left, "height", 430)
  Editor.Refresh()
  assert(b.shown and b.short.shown and not b.title.shown and b.short:GetText():find("Note check: 3 double, 4 old, 1 no row.", 1, true),
    "short: " .. tostring(b.short:GetText()) .. " / " .. W.bannerH)
  assert(b.doubles.button.shown and not b.doubles.text.shown, "Remove old lines still there")
  assert(W.bannerH <= 430 - 66 - 156, "and it fits: " .. W.bannerH)
  rawset(W.left, "height", 900)
  W.rawShown = false
  Editor.Refresh()
  assert(b.title.shown and not b.short.shown, "full again")
  -- Link saves links: the check is run again, not taken from before
  local sig, before = EC.state.sig, EC.state.result
  W.banner.link.scripts.OnClick(W.banner.link)
  assert(EC.state.sig ~= sig and EC.state.result ~= before, "the check follows the saved links")
  -- a clean note: no banner, even with a block cast no row has a line for
  Editor.Discard()
  local quiet = table.concat(Assign.Lines({ name = "Quiet", times = T4, rows = { { label = "Left", text = "", tokens = { "Abu" }, casts = { 1 } } } }, T4), "\\n")
  local clean = Notes:Import("EncounterID:3470;Difficulty:Mythic;Name:Check Two\\n" .. quiet)
  assert(Editor.Open({ id = clean }) and not b.shown, "nothing to say: no banner")
  W.session = nil
  W.window:Hide()
end
print("ok the note check: the banner, its grouped list, Remove old lines asked first, Not now, hidden under Add assignment, short in a small window")

-- 12e. #1294: leftover lines deleted. The note check's stale lines with Remove stale lines; right-click a timed line
-- for Delete line or Delete all lines like it; click, Shift-click and Ctrl-click to select, Delete selected; every
-- confirm lists the lines grouped and warns about a block's lines; read-only greys it all. Make all in the Make an
-- Assign block banner: every list a block in the session at once, after one confirm, nothing saved until Save.
do
  local EC, ELn = CRT.NoteEditorCheck, CRT.NoteEditorLines
  assert(ELn and ELn.Click and ELn.Delete, "CRT.NoteEditorLines")
  W.session = nil
  W.window:Hide()
  rawset(W.left, "height", 4000)
  -- the menu: a stand-in for the game's (UI.ContextMenu), its items kept
  GameTooltip_AddNormalLine = GameTooltip_AddNormalLine or function() end
  local menu
  CRT.UI.ContextMenu = function(owner, fill)
    menu = { owner = owner, items = {} }
    local root = { CreateButton = function(_, label, fn)
      local d = { label = label, fn = fn, enabled = true }
      function d:SetEnabled(on) self.enabled = on and true or false end
      function d:SetTooltip(f) self.tip = f end
      menu.items[#menu.items + 1] = d
      return d
    end, CreateTitle = function() end }
    fill(root)
    return {}
  end
  local shiftDown, ctrlDown = false, false
  IsShiftKeyDown = function() return shiftDown end
  IsControlKeyDown = function() return ctrlDown end
  local function press(i, button) local f = W.rowFrames[i] assert(f and f.shown and f.index == i, "row " .. i .. " shown: " .. tostring(f and f.shown) .. " " .. tostring(f and f.index) .. " rows " .. #W.session.rows .. " " .. W.session:Text():sub(1, 60)) f.scripts.OnMouseDown(f, button or "LeftButton") end
  local function item(label) for _, d in ipairs(menu and menu.items or {}) do if d.label:find(label, 1, true) then return d end end end
  local function nLines(text) return #lines(text) end
  local cid = Notes:Import(COILED)
  local saved = Notes:Get(cid).raw
  assert(Editor.Open({ id = cid }), "opened Alex's note")
  local b = EC.state.banner
  local function tip(k) return CRT.UI.TooltipPlain(rawget(k.help, "helpText")) end

  -- the note check: 18 stale lines, listed grouped, Remove stale lines asked first
  assert(b.shown and b.stale.text.shown and b.stale.text:GetText():find("18 stale lines", 1, true), "stale: " .. tostring(b.stale.text:GetText()))
  assert(b.stale.button.shown and b.stale.button:GetText() == "Remove stale lines", "its button")
  local st = tip(b.stale)
  assert(st:find("Lichkingstoy: [^\\n]*, 6 lines %(P1 0:07 to 3:40%)") and st:find("Granddh: [^\\n]*, 6 lines %(P1 0:07 to 3:40%)")
    and st:find("Lulu: Grab side green orb, 6 lines %(P1 0:07 to 3:40%)"), "the (?) lists three groups: " .. st)
  confirm = nil
  b.stale.button.scripts.OnClick(b.stale.button)
  assert(confirm and confirm.text:find("Take 18 stale lines out of the note?", 1, true) and confirm.text:find("Lulu: Grab side green orb, 6 lines", 1, true),
    "the confirm lists them: " .. tostring(confirm and confirm.text))
  assert(W.session:Text() == saved, "nothing yet")
  confirm.callback()
  assert(nLines(W.session:Text()) == nLines(saved) - 18 and not W.session:Text():find("ph:1;tag:Lulu;text:Grab side green orb;", 1, true), "18 out")
  assert(W.status:GetText():find("Removed 18 stale lines.", 1, true), W.status:GetText())
  assert(Notes:Get(cid).raw == saved, "nothing saved")

  -- closed without Save (the editor has no undo), opened again: right-click a Lulu line
  Editor.Discard()
  assert(Editor.Open({ id = cid }) and W.session:Text() == saved, "as saved")
  press(48, "RightButton")
  assert(menu and menu.owner == W.rowFrames[48], "a menu on the row")
  local one, all = item("Delete line"), item("Delete all")
  assert(one and all and one.enabled and all.enabled, "two items")
  assert(all.label == 'Delete all "Grab side green orb" lines for Lulu', all.label)
  confirm = nil
  one.fn()
  assert(confirm == nil, "one line, no block's: no confirm")
  assert(nLines(W.session:Text()) == nLines(saved) - 1 and W.status:GetText():find("Deleted 1 line.", 1, true), "one gone")
  assert(select(2, W.session:Text():gsub("ph:1;tag:Lulu;text:Grab side green orb;", "")) == 5, "her other five stay")
  local kept = lines(saved)
  table.remove(kept, 48)
  assert(W.session:Text() == table.concat(kept, "\\n"), "every other line byte for byte")
  press(48, "RightButton")
  item("Delete all").fn()
  assert(confirm and confirm.text:find("Delete 5 lines from the note?", 1, true) and confirm.text:find("Lulu: Grab side green orb, 5 lines (P1 0:50 to 3:40)", 1, true)
    and confirm.acceptText == "Delete", "asked, listed: " .. tostring(confirm and confirm.text))
  confirm.callback()
  assert(not W.session:Text():find("ph:1;tag:Lulu;text:Grab side green orb;", 1, true) and W.session:Text():find("ph:1;tag:Granddh;text:Grab side green orb;", 1, true),
    "Lulu's gone, Granddh's stay")
  assert(W.status:GetText():find("Deleted 5 lines.", 1, true), W.status:GetText())
  -- a block's line: one line never asks (Alex, 2026-11-15)
  Editor.Discard()
  assert(Editor.Open({ id = cid }))
  press(60, "RightButton")
  confirm = nil
  item("Delete line").fn()
  assert(confirm == nil, "a block's single line: not asked")
  assert(nLines(W.session:Text()) == nLines(saved) - 1 and not W.session:Text():find("time:7;ph:1;tag:Sixz;text:{cross} purple orb;assign", 1, true), "gone from the block")
  -- the menu opened, then the note changed under it: Delete line does nothing
  Editor.Discard()
  assert(Editor.Open({ id = cid }))
  press(48, "RightButton")
  local stale = item("Delete line")
  press(36, "RightButton")
  item("Delete line").fn() -- line 36 goes; 48 is now another line
  local before = W.session:Text()
  stale.fn()
  assert(W.session:Text() == before, "a menu opened on a line that moved does nothing")
  -- one line selected: Delete selected doesn't ask either
  Editor.Discard()
  assert(Editor.Open({ id = cid }))
  press(42)
  confirm = nil
  W.deleteButton.scripts.OnClick(W.deleteButton)
  assert(confirm == nil and nLines(W.session:Text()) == nLines(saved) - 1, "one selected: not asked")
  -- a long text: the Delete all item cut short, never inside a marker code
  Editor.Discard()
  local long = "EncounterID:9001;Difficulty:Mythic;Name:Long\\nOrbs\\n{cross} orb: Abu\\n"
    .. "time:7;ph:1;tag:Abu;text:Grab {cross} orb;\\n"
    .. "time:9;ph:1;tag:Kip;text:Run to the far side of the room and wait there for the {skull} orb;\\n"
    .. "time:19;ph:1;tag:Kip;text:Run to the far side of the room and wait there for the {skull} orb;"
  local lid = Notes:Import(long)
  assert(Editor.Open({ id = lid }))
  press(5, "RightButton")
  local cutItem = item("Delete all")
  assert(cutItem and cutItem.label:find('"Run to the far side of the room and wait..."', 1, true) and cutItem.label:find("lines for Kip", 1, true),
    "cut short: " .. tostring(cutItem and cutItem.label))
  Editor.Discard()
  -- a spell line with no text: listed by the spell's name
  local sp = Notes:Import("EncounterID:9002;Difficulty:Mythic;Name:Spells\\ntime:10;ph:1;tag:Kip;spellid:740;\\ntime:20;ph:1;tag:Kip;spellid:740;")
  assert(Editor.Open({ id = sp }))
  press(2, "RightButton")
  assert(item("Delete all") and item("Delete all").label == 'Delete all "Spell name 740" lines for Kip', tostring(item("Delete all") and item("Delete all").label))
  confirm = nil
  item("Delete all").fn()
  assert(confirm and confirm.text:find("Kip: Spell name 740, 2 lines (P1 0:10 to 0:20)", 1, true), "no empty text: " .. tostring(confirm and confirm.text))
  Editor.Discard()

  -- select: click, Shift-click a range, Ctrl-click one out; Delete selected
  Editor.Discard()
  assert(Editor.Open({ id = cid }))
  local del = W.deleteButton
  assert(del and not del.shown, "no Delete selected with nothing selected")
  press(58) -- a row of the block: not a timed line
  assert(#ELn.Selected() == 0, "only timed lines select")
  press(60) -- the block's first line
  shiftDown = true
  press(64)
  shiftDown = false
  assert(table.concat(ELn.Selected(), ",") == "60,61,62,63,64", "a range: " .. table.concat(ELn.Selected(), ","))
  assert(rawget(W.rowFrames[62], "alpha") == 1 and rawget(W.rowFrames[65], "alpha") == 0.5, "selected at full strength")
  assert(del.shown and del:GetText() == "Delete selected (5)", "Delete selected: " .. tostring(del:GetText()))
  ctrlDown = true
  press(62)
  press(48)
  ctrlDown = false
  assert(table.concat(ELn.Selected(), ",") == "48,60,61,63,64", "Ctrl-click: one out, one in: " .. table.concat(ELn.Selected(), ","))
  confirm = nil
  del.scripts.OnClick(del)
  assert(confirm and confirm.text:find("Delete 5 lines from the note?", 1, true) and confirm.text:find("4 of these are in Orb Carriers P1.", 1, true)
    and confirm.text:find("Lulu: Grab side green orb, 1 line (P1 0:07)", 1, true), "asked: " .. tostring(confirm and confirm.text))
  confirm.callback()
  local want = lines(saved)
  for _, n in ipairs({ 64, 63, 61, 60, 48 }) do table.remove(want, n) end
  assert(W.session:Text() == table.concat(want, "\\n"), "exactly those")
  assert(#ELn.Selected() == 0 and not del.shown, "the selection goes")
  -- the selection goes with an edit, and on Save
  press(36)
  assert(#ELn.Selected() == 1 and del.shown, "one selected")
  drag(paletteChip("Rixxy"), rowOf(W.session, "label", 1))
  Editor.Refresh()
  assert(#ELn.Selected() == 0 and not del.shown, "an edit clears it")
  press(36)
  assert(Editor.Save() and #ELn.Selected() == 0 and not del.shown, "Save clears it")
  -- a plain click on the only selected line clears it
  press(37)
  press(37)
  assert(#ELn.Selected() == 0, "clicked again: none")
  Editor.Discard()
  Notes:UpdateRaw(cid, saved)

  -- read-only: no selection, the menu greyed with the reason, no Make all
  inRaid, leader = true, false
  assert(Editor.Open({ id = cid }) and W.session.readOnly, "read-only")
  press(48)
  assert(#ELn.Selected() == 0 and not W.deleteButton.shown, "no selection")
  press(48, "RightButton")
  assert(item("Delete line") and not item("Delete line").enabled and not item("Delete all").enabled and item("Delete line").tip, "greyed, with why")
  assert(not EA.state.banner.shown, "no Make an Assign block or Make all")
  assert(not ELn.Delete({ 48 }) and W.session:Text() == saved, "nothing deleted")
  Editor.Discard()
  inRaid, leader = false, false

  -- Make all: one confirm listing each list, the session only, one step, nothing saved until Save
  assert(Editor.Open({ id = cid }))
  local ab = EA.state.banner
  assert(ab.shown and ab.all and ab.all.shown and ab.all:GetText() == "Make all", "Make all in the banner")
  confirm = nil
  ab.all.scripts.OnClick(ab.all)
  assert(confirm and confirm.text:find("Make all 5 group lists Assign blocks?", 1, true) and confirm.text:find("Orb Carriers: 24 timer lines", 1, true)
    and confirm.text:find("Soak Ghosts: 4 timer lines", 1, true) and confirm.acceptText == "Make all", "asked: " .. tostring(confirm and confirm.text))
  assert(W.session:Text() == saved, "nothing yet")
  local applied, apply = 0, Editor.ApplyText
  Editor.ApplyText = function(...) applied = applied + 1 return apply(...) end
  confirm.callback()
  Editor.ApplyText = apply
  assert(applied == 1, "one step: " .. applied)
  local made = Assign.AdoptAll(saved, { saved = CRT.NoteLinks.Saved(cid) })
  assert(W.session:Text() == made and #Assign.Candidates(W.session:Text()) == 0, "every list a block")
  assert(W.status:GetText():find("Made 5 Assign blocks.", 1, true) and W.save:IsEnabled() and not W.assignOn, "said, unsaved, the view closed")
  assert(not ab.shown, "no list left: no banner")
  assert(Notes:Get(cid).raw == saved, "nothing saved yet")
  Editor.Discard()
  assert(Notes:Get(cid).raw == saved, "closed without Save: the note as it was")
  assert(Editor.Open({ id = cid }))
  ab.all.scripts.OnClick(ab.all)
  confirm.callback()
  assert(Editor.Save() and Notes:Get(cid).raw == made, "Save writes it")
  -- one list: no Make all
  Editor.Discard()
  local single = Notes:Import("EncounterID:3470;Difficulty:Mythic;Name:One List\\nOrbs\\nOdd: Abu, Cheo\\ntime:36;ph:1;tag:Abu Cheo;text:Orbs;")
  assert(Editor.Open({ id = single }) and ab.shown and not ab.all.shown, "one list: Make an Assign block only")
  Editor.Discard()
  rawset(W.left, "height", 900)
end
print("ok leftover lines: stale lines removed, right-click Delete line and Delete all, select and Delete selected, read-only greyed, Make all")

-- 12c. #1280: Make an Assign block and Update block from a list whose names carry realms write them without
do
  local list = "Orbs\\nOdd: Abu-Sargeras, Cheo-Elsewhere\\nEven: Kip\\ntime:36;ph:1;tag:Abu-Sargeras Cheo-Elsewhere;text:Orbs;\\ntime:96;ph:1;tag:Kip;text:Orbs;"
  local made = Assign.Adopt("EncounterID:3470;Name:Made\\n" .. list, 2, nil)
  assert(made and not made:find("Sargeras", 1, true) and not made:find("Elsewhere", 1, true), "Make: no realm: " .. tostring(made))
  assert(made:find("\\nOdd: Abu Cheo\\n", 1, true) and made:find("tag:Abu Cheo;", 1, true), "Make: the plain names: " .. made)
  local T2 = { { ph = 1, t = 36 }, { ph = 1, t = 96 } }
  local block = table.concat(Assign.Lines({ name = "Orbs", times = T2, rows = { { label = "Left", text = "", tokens = { "Zed" }, casts = "all" } } }, T2), "\\n")
  local note = "EncounterID:3470;Name:Upd\\n" .. block .. "\\n" .. list
  local heading
  for i, l in ipairs(lines(note)) do if l == "Orbs" then heading = i end end
  local updated = Assign.AdoptInto(note, heading, nil, "orbs")
  assert(updated and not updated:find("Sargeras", 1, true) and not updated:find("Elsewhere", 1, true), "Update: no realm: " .. tostring(updated))
  assert(updated:find("\\nOdd: Abu Cheo\\n", 1, true), "Update: the plain names: " .. updated)
end
print("ok #1280: Make an Assign block and Update block write names without realms")

-- 13. Mech Alerts > Assign: name, times, rows with the palette on the right, written into the boss's note
do
  local frame = mock("Frame")
  local notices = {}
  local cur = { enc = 4242, item = { ability = { name = "Ravenous Feast" }, spellID = 1234 }, bossName = "Test Boss",
    ref = { difficulty = "Mythic" }, group = "mythic", name = "Ravenous Feast", defaultTimeline = true }
  -- a raider's own "Ravenous Feast" list, typed in the note: never a block, and left byte for byte
  local typed = "EncounterID:4242;Difficulty:Mythic;Name:Test Boss\\nRavenous Feast\\nLeft: Zed, Cheo\\ntime:36;tag:Zed Cheo;text:Mine;"
  local noteID = Notes:Import(typed)
  local T = Tab.Build(frame, { x = 12, y = -100, width = 724, height = 282, current = function() return cur end,
    notice = function(m) notices[#notices + 1] = m or false end })
  local ui, S, P = Tab.ui, Tab.state, Tab.palette
  local function lastNotice() return notices[#notices] end
  -- the approved sizes: rows 484 wide, the palette 218 on the right, nothing past the panel (748 wide, 12 in)
  assert(rawget(ui.content, "width") == 484 and rawget(S.right, "width") == 218 and rawget(S.right, "height") == 282, "the columns")
  assert(12 + 484 + 22 == 12 + 724 - Tab.L.paletteW and 12 + 724 <= 748 - 12, "22 between them, inside the panel")
  frame.scripts.OnShow(frame)
  assert(Notes:Get(noteID).raw == typed, "picking the mechanic leaves the note byte for byte")
  assert(ui.nameEdit:GetText() == "Ravenous Feast 2", "the typed list's name is taken: the next free one: " .. ui.nameEdit:GetText())
  assert(S.pick.label == "Assignment" and S.pickHelp and S.pickHelp.helpText, "the picker has a label and a (?)")
  assert(ui.timesText.shown and ui.timesText:GetText() == "P1 0:36 · P1 1:36 · P1 2:36" and ui.timesHelp.shown and not ui.timesEdit.shown,
    "the casts, read only: " .. ui.timesText:GetText())
  assert(ui.status:GetText():find("Not in the raid note yet", 1, true), "not written yet")
  local function chip(token) for _, c in ipairs(P.paletteChips) do if c.shown and c.token == token then return c end end end
  for _, token in ipairs({ "Abu", "Gadios", "everyone", "Group1", "Warrior" }) do assert(chip(token), "the palette has " .. token) end
  assert(rawget(chip("Abu").icon, "atlas") == "classicon-MAGE", "with class icons")
  assert(P.from and P.from.label == "Players from" and P.search, "Search and Players from")
  assert(Tab.HasNames() == false and CRT.AlertSubTabs == nil, "no dot yet")
  -- naming it like the typed list is refused, with the reason
  typeInto(ui.nameEdit, "Ravenous Feast")
  ui:Flush()
  assert(lastNotice() == "The note already has an assignment or a group list named ravenous feast. Pick another name.", tostring(lastNotice()))
  assert(Notes:Get(noteID).raw == typed, "nothing written")
  typeInto(ui.nameEdit, "Feast soaks")
  ui:Flush()
  -- Left, Right, Center with players: the heading, the rows, a line per row per cast, after the typed list
  blockDrag(P, ui, chip("Abu"), 1)
  typeInto(ui.rowFrames[1].labelEdit, "Left")
  typeInto(ui.rowFrames[1].textEdit, "Soak left")
  ui:Flush()
  ui.addRow.scripts.OnClick(ui.addRow)
  ui.addRow.scripts.OnClick(ui.addRow)
  blockDrag(P, ui, chip("Gadios"), 2)
  blockDrag(P, ui, chip("Rixxy"), 3)
  typeInto(ui.rowFrames[2].labelEdit, "Right")
  typeInto(ui.rowFrames[3].labelEdit, "Center")
  ui:Flush()
  local raw = Notes:Get(noteID).raw
  assert(raw:sub(1, #typed) == typed, "the typed list untouched")
  assert(raw:find("\\nassign:feast soaks;name:Feast soaks;for:1234;\\nLeft: Abu\\nRight: Gadios\\nCenter: Rixxy", 1, true), "the heading and rows: " .. raw)
  assert(lineCount(raw, "assign:feast soaks/") == 9 and raw:find("tag:Abu;spellid:1234;text:Soak left;", 1, true), "nine timer lines")
  assert(ui.status:GetText():find("9 timer lines", 1, true), "the status: " .. ui.status:GetText())
  assert(Tab.HasNames() == true, "the dot")
  assert(#savedReminders == 0, "no reminder made to hold it")
  -- Center on cast 2 only, by its On ticks
  ui.rowFrames[3].casts.opts.toggle(2)
  raw = Notes:Get(noteID).raw
  assert(lineCount(raw, "assign:feast soaks/3/") == 1 and raw:find("time:96;ph:1;tag:Rixxy;", 1, true), "Center on cast 2 only")
  -- a player changed in Left: every line of that row changes
  local x = ui.rowFrames[1].chips[1].remove
  x.scripts.OnClick(x)
  blockDrag(P, ui, chip("Kip"), 1)
  raw = Notes:Get(noteID).raw
  assert(lineCount(raw, "tag:Kip;spellid:1234;text:Soak left;") == 3 and not raw:find("tag:Abu;", 1, true), "Left's lines all name Kip")
  -- a row's chip dragged to another row moves it
  blockDrag(P, ui, ui.rowFrames[1].chips[1], 2)
  raw = Notes:Get(noteID).raw
  assert(raw:find("Right: Gadios Kip", 1, true) and raw:find("\\nLeft:\\n", 1, true), "moved: " .. raw)
  -- refused while you may not change the raid note, with the reason; nothing written
  inRaid, leader = true, false
  local before = Notes:Get(noteID).raw
  T.Refresh()
  assert(ui.addRow.enabled == false and S.add.enabled == false, "read-only: + Row and + Assignment greyed")
  local block = S.blocks[S.index]
  Assign.AddToken(block, 2, "everyone")
  ui.opts.changed("rows")
  assert(lastNotice() == "Only the raid leader or assistants can change the raid note.", tostring(lastNotice()))
  assert(Notes:Get(noteID).raw == before, "nothing written")
  inRaid = false
  T.Refresh()
  -- in combat or a boss encounter your own change is refused too, with the reason
  busy = true
  block = S.blocks[S.index]
  Assign.AddToken(block, 2, "everyone")
  ui.opts.changed("rows")
  assert(lastNotice() == CRT.MechNote.TEXT.busy and Notes:Get(noteID).raw == before, "busy: " .. tostring(lastNotice()))
  busy = false
  -- the ability timeline moves a cast: written again when shown, never mid-pull, never on another ability timeline
  FEAST[2] = { ph = 1, t = 100 }
  busy = true
  S.sig = nil
  T.Refresh()
  assert(Notes:Get(noteID).raw:find("time:96;", 1, true), "busy: left as it was")
  busy = false
  cur.defaultTimeline = false
  S.sig = nil
  T.Refresh()
  assert(Notes:Get(noteID).raw:find("time:96;", 1, true), "another ability timeline on show: left as it was")
  cur.defaultTimeline = true
  S.sig = nil
  T.Refresh()
  raw = Notes:Get(noteID).raw
  assert(not raw:find("time:96;ph:1;tag:Gadios", 1, true) and raw:find("time:100;ph:1;tag:Gadios Kip;", 1, true), "moved with the cast")
  assert(raw:sub(1, #typed) == typed, "the typed list still untouched")
  -- + Assignment: a second block on the same mechanic, found by its heading's mechanic, no reminder made
  S.add.scripts.OnClick(S.add)
  assert(#S.blocks == 2 and ui.nameEdit:GetText() == "Ravenous Feast 2", "a second block: " .. ui.nameEdit:GetText())
  raw = Notes:Get(noteID).raw
  assert(raw:find("\\nassign:ravenous feast 2;name:Ravenous Feast 2;for:1234;\\nRow 1:", 1, true), "written")
  assert(#savedReminders == 0, "still no reminder")
  assert(optionLabels(S.pick) == "Feast soaks,Ravenous Feast 2", optionLabels(S.pick))
  S.sig = nil
  T.Refresh()
  assert(#S.blocks == 2, "both read back by their mechanic")
  -- Remove takes it out again
  S.index = 2
  confirm = nil
  S.remove.scripts.OnClick(S.remove)
  assert(confirm, "asked first")
  confirm.callback()
  raw = Notes:Get(noteID).raw
  assert(not raw:find("Ravenous Feast 2", 1, true) and #S.blocks == 1, "removed")
  assert(raw:find("name:Feast soaks;for:1234;\\nLeft:", 1, true) and raw:sub(1, #typed) == typed, "the first one and the typed list stay")
  -- shares never carry anything of it: no reminder holds it
  assert(next(savedReminders) == nil, "nothing for a share to send")
end
-- a second ability with the same name: its own block, its own key
do
  local frame = mock("Frame")
  local cur = { enc = 4242, item = { ability = { name = "Ravenous Feast" }, spellID = 5678 }, bossName = "Test Boss",
    ref = { difficulty = "Mythic" }, group = "mythic", name = "Ravenous Feast", defaultTimeline = true }
  Tab.Build(frame, { x = 12, y = -100, width = 724, height = 282, current = function() return cur end, notice = function() end })
  local ui, S, P = Tab.ui, Tab.state, Tab.palette
  frame.scripts.OnShow(frame)
  assert(#S.blocks == 1 and S.blocks[1].key == nil, "the other spell's blocks aren't this one's")
  local function chip(token) for _, c in ipairs(P.paletteChips) do if c.shown and c.token == token then return c end end end
  blockDrag(P, ui, chip("Abu"), 1)
  local raw = Notes:Get(Notes:FindExact(4242, "Mythic")).raw
  assert(S.blocks[1].key == "ravenous feast 2" and raw:find("assign:ravenous feast 2;name:Ravenous Feast 2;for:5678;", 1, true), "a key of its own")
end
-- a mechanic with no casts, or your own reminder: Times typed
do
  local frame = mock("Frame")
  local cur = { enc = 4343, item = { id = 99, r = { text = "Mine", times = "P1 0:10" } }, bossName = "Other Boss",
    ref = { difficulty = "Mythic" }, group = "mythic", name = "Mine", defaultTimeline = true }
  Tab.Build(frame, { x = 12, y = -100, width = 724, height = 282, current = function() return cur end, notice = function() end })
  local ui, P = Tab.ui, Tab.palette
  frame.scripts.OnShow(frame)
  assert(ui.timesEdit.shown and not ui.timesText.shown and ui.typedHelp.shown, "typed times, with their (?)")
  typeInto(ui.timesEdit, "P1 0:20, 1:00")
  ui:Flush()
  local function chip(token) for _, c in ipairs(P.paletteChips) do if c.shown and c.token == token then return c end end end
  blockDrag(P, ui, chip("Abu"), 1)
  local raw = Notes:Get(Notes:FindExact(4343, "Mythic")).raw
  assert(lineCount(raw, "assign:mine/1/") == 2 and raw:find("time:60;ph:1;tag:Abu;", 1, true) and raw:find("times:1@20,1@60;", 1, true), "the typed times' lines: " .. raw)
end
-- the pull reads another difficulty's note: the status says what to do first, never "not in the raid note yet"
do
  local frame = mock("Frame")
  Notes:Import("EncounterID:4545;Difficulty:Heroic;Name:Third Boss\\nHeroic")
  local cur = { enc = 4545, item = { ability = { name = "Ravenous Feast" }, spellID = 1234 }, bossName = "Third Boss",
    ref = { difficulty = "Mythic" }, group = "mythic", name = "Ravenous Feast", defaultTimeline = true }
  Tab.Build(frame, { x = 12, y = -100, width = 724, height = 282, current = function() return cur end, notice = function() end })
  frame.scripts.OnShow(frame)
  local st = Tab.ui.status:GetText()
  assert(st:find("The Mythic pull reads the Third Boss (Heroic) note. Make a Mythic note first (Raid Notes), then write.", 1, true)
    and not st:find("Not in the raid note yet", 1, true), "the reason: " .. st)
end
-- a block written before names went without realms and commas: opening the tab leaves it byte for byte (no History
-- version); a cast that really moved still writes it again
do
  local frame = mock("Frame")
  local function feastLine(t, c) return "time:" .. t .. ";ph:1;tag:Abu-Sargeras Cheo;spellid:1234;text:Left;assign:old soaks/1/" .. c .. ";" end
  local old = table.concat({ "EncounterID:4646;Difficulty:Mythic;Name:Old Boss", "assign:old soaks;name:Old Soaks;for:1234;",
    "Left: Abu-Sargeras, Cheo", feastLine(FEAST[1].t, 1), feastLine(FEAST[2].t, 2), feastLine(FEAST[3].t, 3) }, "\\n")
  local oid = Notes:Import(old)
  local versions = Notes:HistoryCount(oid)
  local cur = { enc = 4646, item = { ability = { name = "Ravenous Feast" }, spellID = 1234 }, bossName = "Old Boss",
    ref = { difficulty = "Mythic" }, group = "mythic", name = "Ravenous Feast", defaultTimeline = true }
  local T = Tab.Build(frame, { x = 12, y = -100, width = 724, height = 282, current = function() return cur end, notice = function() end })
  frame.scripts.OnShow(frame)
  assert(#Tab.state.blocks == 1 and Tab.state.blocks[1].key == "old soaks", "the old block read")
  assert(Notes:Get(oid).raw == old and Notes:HistoryCount(oid) == versions, "an old block's text is kept: " .. Notes:Get(oid).raw)
  Tab.state.sig = nil
  T.Refresh()
  assert(Notes:Get(oid).raw == old, "shown again: still kept")
  -- the ability timeline moved cast 2: written again, at the new time
  local was = FEAST[2]
  FEAST[2] = { ph = 1, t = was.t + 10 }
  Tab.state.sig = nil
  T.Refresh()
  local raw = Notes:Get(oid).raw
  assert(raw ~= old and raw:find("time:" .. (was.t + 10) .. ";ph:1;", 1, true) and not raw:find("time:" .. was.t .. ";", 1, true), "moved with the cast: " .. raw)
  FEAST[2] = was
end
-- Make an Assign block: the note changed before the click on Accept, so nothing is made; with no confirmation dialog
-- in the game, it is made at once
do
  local pasted = table.concat({ "EncounterID:3470;Difficulty:Mythic;Name:Third", "Orbs", "Odd: Abu, Cheo", "Even: Kip, Zed",
    "time:36;ph:1;tag:Abu Cheo;text:Orbs;", "time:96;ph:1;tag:Kip Zed;text:Orbs;" }, "\\n")
  local pid = Notes:Import(pasted)
  assert(Editor.Open({ id = pid }))
  confirm = nil
  assert(EA.AskAdopt(2) and confirm, "asked")
  -- meanwhile the list's heading changed (a share came in, say)
  W.session = Model.New((pasted:gsub("\\nOrbs\\n", "\\nSomething else\\n")), { base = W.session.base })
  confirm.callback()
  assert(W.session:Text() == (pasted:gsub("\\nOrbs\\n", "\\nSomething else\\n")) and not W.session:Text():find("assign:", 1, true), "nothing made")
  assert(W.status:GetText():find("that group list isn't there any more", 1, true), "said: " .. W.status:GetText())
  W.session = Model.New(pasted, { base = W.session.base })
  W.notice = nil
  local was = StaticPopup_ShowCustomGenericConfirmation
  StaticPopup_ShowCustomGenericConfirmation = nil
  assert(EA.AskAdopt(2), "no dialog: made at once")
  StaticPopup_ShowCustomGenericConfirmation = was
  assert(W.session:Text():find("assign:orbs;name:Orbs;", 1, true), "made: " .. W.session:Text())
  EA.Close()
  W.session = nil
  W.window:Hide()
end
Notes.Busy = realBusy
print("ok the Assign tab: sizes, the palette, a typed list left alone, a taken name refused, rows written with their lines, On casts, a player change, a move, refused (raid note, combat), follows the default timeline only, + Assignment and Remove with no reminder, two abilities of one name, typed times")

-- 12. The raid note's Kick order block (Interrupts/NoteBlock.lua, the real file, over a stand-in for the Interrupts
-- data): its groups as the editor's rows, chips numbered, a full group refuses saying why, a drop on a chip takes its
-- place, Save writes the block and Interrupts' lists follow, read-only with no drag and no x
do
  local kickSrc = select(17, ...)
  local DEF = { difficulty = 16, groups = { { key = "l", label = "Left", marker = 1, slots = 2 }, { key = "r", label = "Right", slots = 2 } } }
  local fired, own = {}, nil
  CRT.Interrupts = { listeners = {},
    Key = function(e, d) return e .. ":" .. d end,
    Def = function(_, key) return key == "4747:16" and DEF or nil end,
    Setups = function(_, e) return e == 4747 and { DEF } or {} end,
    Resolve = function(_, key) if key == "4747:16" then return key, DEF, 4747, 16 end end,
    SetOwn = function(_, key, list, quiet) own = { key = key, list = list, quiet = quiet } return true end,
    Fire = function(_, what) fired[#fired + 1] = what end,
    Shared = function() return nil end,
    SameList = function() return false end,
    ReceiveShared = function() fired[#fired + 1] = "raid" return true end,
    BossName = function() return "Kick Boss" end }
  CRT.InterruptSetup = { MarkerIcon = function(m) return "|TUI-RaidTargetingIcon_" .. m .. ":14|t" end }
  assert(load(kickSrc, "NoteBlock.lua"))("CowfeeRaidTools", CRT)
  inRaid, leader = true, true
  local kid = Notes:Import("EncounterID:4747;Difficulty:Mythic;Name:Kicks\\nintstart\\nAbu Gadios\\nintend\\n")
  assert(Editor.Open({ id = kid }) and not W.session.readOnly, "the note opens, editable")
  local s = W.session
  -- rows: 1 header, 2 heading, 3 Left, 4 intend, 5 the end; 6 Right (no line yet), shown before the end line
  assert(s.rows[3].kind == "kick" and s.rows[6].kind == "kick" and s.rows[6].label == "Right", "a row per group")
  assert(table.concat(s:Order(), ",") == "1,2,3,6,4,5", "Right before the end line: " .. table.concat(s:Order(), ","))
  local kh = W.kickHelps and W.kickHelps[W.rowFrames[2]]
  assert(kh and kh.shown and rawget(kh, "helpTitle") == "Kick order", "Kick order with its (?)")
  assert(not (W.kickHelps[W.rowFrames[1]] and W.kickHelps[W.rowFrames[1]].shown), "no (?) on another row")
  local left = W.rowFrames[3]
  assert(left.label:GetText():find("UI-RaidTargetingIcon_1", 1, true) and left.label:GetText():find("Left:", 1, true), "labelled with its marker: " .. left.label:GetText())
  assert(left.chips[1].text:GetText() == "1 Abu" and left.chips[2].text:GetText() == "2 Gadios" and left.chips[1].remove.shown, "numbered chips with x")
  assert(left.chips[1].token == "Abu", "the chip carries the name alone")
  assert(W.rowFrames[6].shown and W.rowFrames[6].label:GetText() == "Right:", "the Right row shows")
  -- a full group refuses, and says why
  drag(paletteChip("Rixxy"), 3)
  assert(table.concat(s:Names(3), " ") == "Abu Gadios", "Left is full")
  assert(W.status:GetText():find("Left takes 2 names at most.", 1, true), "the status says why: " .. W.status:GetText())
  -- onto Right, then a drop on Abu's chip puts Gadios first
  drag(paletteChip("Rixxy"), 6)
  assert(table.concat(s:Names(6), " ") == "Rixxy" and not W.status:GetText():find("at most", 1, true), "Rixxy on Right, the refusal gone")
  rawset(left.chips[1], "over", true)
  drag(left.chips[2], 3)
  rawset(left.chips[1], "over", false)
  -- (a kick block changed in place is a new session over its text: its line numbers match the text again, #1294)
  assert(W.session ~= s and W.session.rows[4].kind == "kick" and W.session.rows[4].label == "Right", "made again: Right is a line now")
  assert(table.concat(W.session:Names(3), " ") == "Gadios Abu", "reordered: " .. table.concat(W.session:Names(3), " "))
  assert(W.raw:GetText():find("intstart\\nGadios Abu\\nRixxy\\nintend\\n", 1, true), "the raw text: " .. W.raw:GetText())
  -- Save: the block written, Interrupts' lists follow
  assert(Editor.Save(), "saved")
  assert(Notes:Get(kid).raw == "EncounterID:4747;Difficulty:Mythic;Name:Kicks\\nintstart\\nGadios Abu\\nRixxy\\nintend\\n", "the note: " .. Notes:Get(kid).raw)
  assert(own and own.key == "4747:16" and own.quiet and table.concat(own.list[1], ",") == "Gadios,Abu" and table.concat(own.list[2], ",") == "Rixxy,", "your own list follows")
  assert(table.concat(fired, ",") == "list", "one change (Right is short of its slots, so the raid's list isn't read): " .. table.concat(fired, ","))
  -- read-only: no x, no drag
  leader = false
  Editor.Discard()
  assert(Editor.Open({ id = kid }) and W.session.readOnly, "read-only for a raider")
  left = W.rowFrames[3]
  assert(left.chips[1].shown and not left.chips[1].remove.shown, "no x")
  local before = W.session:Text()
  drag(left.chips[1], 6)
  assert(W.session:Text() == before, "no drag")
  Editor.Discard()
  inRaid = false
end
print("ok the Kick order block: rows per group, numbered chips, a full group refused, a drop on a chip, Save and the Interrupts lists, read-only")

-- 12f. #1294 review: a name dropped on a kick group with no line yet adds a line to the text; a timed line below the
-- block deleted afterwards is the one shown, never its neighbour
if CRT.NoteEditorLines then
  local ELn = CRT.NoteEditorLines
  inRaid, leader = true, true
  local kick2 = "EncounterID:4747;Difficulty:Mythic;Name:Kicks Two\\nintstart\\nAbu Gadios\\nintend\\ntime:10;ph:1;tag:Kip;text:First;\\ntime:20;ph:1;tag:Kip;text:Second;"
  local function rowWith(text) for i, r in ipairs(W.session.rows) do if r.kind == "timer" and r.timer.text == text then return i end end end
  local menu
  CRT.UI.ContextMenu = function(owner, fill)
    menu = {}
    fill({ CreateButton = function(_, label, fn) local d = { label = label, fn = fn } function d:SetEnabled() end function d:SetTooltip() end menu[#menu + 1] = d return d end })
    return {}
  end
  local k2 = Notes:Import(kick2)
  assert(Editor.Open({ id = k2 }))
  local right
  for i, r in ipairs(W.session.rows) do if r.kind == "kick" and r.label == "Right" then right = i end end
  assert(right and W.session.rows[right].virtual, "Right has no line yet")
  drag(paletteChip("Rixxy"), right)
  assert(W.session:Text():find("intstart\\nAbu Gadios\\nRixxy\\nintend\\n", 1, true), "Rixxy's line added: " .. W.session:Text())
  local second = rowWith("Second")
  local f = W.rowFrames[second]
  assert(f.shown and f.index == second and f.info:GetText():find("Second", 1, true), "the row shows Second")
  f.scripts.OnMouseDown(f, "RightButton")
  menu[1].fn()
  local t = W.session:Text()
  assert(not t:find("text:Second;", 1, true) and t:find("text:First;", 1, true) and t:find("\\nRixxy\\nintend\\n", 1, true), "Second gone, First and Rixxy stay: " .. t)
  -- an in-place kick change that skipped the editor's resync: the delete is refused, nothing lost, and works again
  Editor.Discard()
  assert(Editor.Open({ id = k2 }))
  local s2 = W.session
  for i, r in ipairs(s2.rows) do if r.kind == "kick" and r.label == "Right" then right = i end end
  assert(s2:Add(right, "Rixxy"), "added in place")
  local wrong = rowWith("Second")
  local text = s2:Text()
  assert(not ELn.Delete({ wrong }) and W.status:GetText():find("lines moved", 1, true), "refused: " .. W.status:GetText())
  assert(W.session:Text() == text and W.session ~= s2, "nothing deleted; the session made again")
  assert(ELn.Delete({ rowWith("Second") }) and not W.session:Text():find("text:Second;", 1, true) and W.session:Text():find("text:First;", 1, true), "then the right line")
  Editor.Discard()
  inRaid, leader = false, false
  print("ok a kick group's new line: a timed line deleted after it is the one shown")
end

-- 12g. #1294 review: Make all's confirm says which list updates a block and which becomes its own; a long list capped
do
  local T2 = { { ph = 1, t = 30 } }
  local blk = table.concat(Assign.Lines({ name = "Orbs", times = T2, rows = { { label = "Left", text = "", tokens = { "Kip", "Zed" }, casts = "all" } } }, T2), "\\n")
  local note = "EncounterID:9003;Difficulty:Mythic;Name:Twice\\n" .. blk
    .. "\\nOrbs\\nOdd: Abu, Cheo\\ntime:30;ph:1;tag:Abu Cheo;text:Orbs;\\n\\nOrbs\\nEven: Ned, Ola\\ntime:30;ph:1;tag:Ned Ola;text:Orbs;"
  local tid = Notes:Import(note)
  assert(Editor.Open({ id = tid }))
  confirm = nil
  EA.AskMakeAll()
  assert(confirm and confirm.text:find("Orbs: 1 timer line (updates that block)", 1, true)
    and confirm.text:find("Orbs: 1 timer line (a block of its own: another list updates that block)", 1, true), tostring(confirm and confirm.text))
  confirm.callback()
  assert(table.concat(Assign.Keys(W.session:Text()), ",") == "orbs,orbs 2", "as it said: " .. W.session:Text())
  Editor.Discard()
  local many = { "EncounterID:9004;Difficulty:Mythic;Name:Many" }
  for k = 1, 27 do
    many[#many + 1] = "List " .. k .. "\\nRow: Pa" .. k .. ", Pb" .. k .. "\\ntime:" .. (k * 10) .. ";ph:1;tag:Pa" .. k .. " Pb" .. k .. ";text:Go;\\n"
  end
  local mid = Notes:Import(table.concat(many, "\\n"))
  assert(Editor.Open({ id = mid }))
  confirm = nil
  EA.AskMakeAll()
  assert(confirm and confirm.text:find("Make all 27 group lists", 1, true) and confirm.text:find("List 25: 1 timer line", 1, true)
    and not confirm.text:find("List 26:", 1, true) and confirm.text:find("And 2 more lists, 2 timer lines.", 1, true), tostring(confirm and confirm.text))
  Editor.Discard()
end
print("ok Make all's confirm: an update once, the next list its own block; capped with a count")

-- 13. Add assignment on a note with a Kick order block (Alex, 2026-10-30): the new group after a blank line, its names
-- as the kick lines have them (no realm, spaces), the Raw text the same, and read as the other groups are
do
  inRaid, leader = true, true
  local roster = CRT.Groups.ReadRoster
  CRT.Groups.ReadRoster = function() local r = roster() r[#r + 1] = { key = "Whitecrows-Stormrage", class = "MAGE", role = "DAMAGER" } return r end
  local KICK = "EncounterID:4747;Difficulty:Mythic;Name:Kicks\\nintstart\\nAbu Gadios\\nRixxy\\nintend\\nSent by: Lulu-Kel'Thuzad"
  local kid = Notes:Import(KICK)
  assert(Editor.Open({ id = kid }) and not W.session.readOnly, "opened")
  W.assignButton.scripts.OnClick(W.assignButton)
  local ui = W.assignUI
  typeInto(ui.nameEdit, "Testing a new Assignment")
  ui:Flush()
  typeInto(ui.rowFrames[1].labelEdit, "Kill Group")
  ui:Flush()
  assert(paletteChip("Whitecrows"), "a player of another realm in the palette, without the realm")
  blockDrag(W, ui, paletteChip("Whitecrows"), 1)
  blockDrag(W, ui, paletteChip("Gadios"), 1)
  local t = W.session:Text()
  assert(t == KICK .. "\\n\\nassign:testing a new assignment;name:Testing a new Assignment;\\nKill Group: Whitecrows Gadios", "the new group: " .. t)
  EA.Close()
  assert(W.raw:GetText() == t, "Raw text shows the same")
  -- read as the Assignments window reads it (the kick block as its lines, then Parse's lines): the new group's line
  -- is like the kick groups'
  local shown = CRT.InterruptNote.Expand(t, Notes:Get(kid))
  local ls = Parser.Parse(shown).lines
  local kill, left
  for i, l in ipairs(ls) do
    if l:find("^Kill Group:") then kill = i end
    if l:find("Left:", 1, true) then left = l end
  end
  assert(left and left:find("Left: Abu Gadios$"), "a kick group's line: " .. tostring(left))
  assert(kill and ls[kill] == "Kill Group: Whitecrows Gadios" and ls[kill - 1] == "Testing a new Assignment" and ls[kill - 2] == "", "a blank line, the heading, the row: " .. shown)
  assert(Editor.Save() and Notes:Get(kid).raw == t, "saved as shown")
  CRT.Groups.ReadRoster = roster
  Editor.Discard()
  inRaid, leader = false, false
end
print("ok Add assignment keeps the note's format: a blank line before the new group, names as the kick lines have them")

-- 14. Push note: unsaved changes saved first, then the share Notes > Share to raid makes (one function, CRT.NotesPage.ShareNote);
-- greyed with the reason for a personal note, when you can't share, and in combat or a boss fight
do
  local shares, can, cannot = {}, true, "Only the raid leader or an assistant can share notes."
  local comm = { Sharing = CRT.NoteComm.Sharing, Share = CRT.NoteComm.Share, CanShare = CRT.NoteComm.CanShare }
  CRT.NoteComm.CanShare = function() if can then return true end return false, cannot end
  CRT.NoteComm.Share = function(_, nid) shares[#shares + 1] = { id = nid, raw = Notes:Get(nid) and Notes:Get(nid).raw } end
  local via = {}
  local realShare = CRT.NotesPage.ShareNote
  assert(type(realShare) == "function", "CRT.NotesPage.ShareNote")
  CRT.NotesPage.ShareNote = function(nid) via[#via + 1] = nid return realShare(nid) end
  local tips = {}
  GameTooltip = { SetOwner = function() end, ClearAllPoints = function() end, SetPoint = function() end, ClearLines = function() end,
    SetText = function(_, t) tips = { t } end, AddLine = function(_, t) tips[#tips + 1] = t end, Show = function() end, Hide = function() tips = {} end }
  inRaid, leader = true, true
  local base = "EncounterID:4800;Difficulty:Mythic;Name:Push Boss\\nSoak: Abu"
  local pid = Notes:Import(base)
  assert(Editor.Open({ id = pid }), "opened")
  local push = button("Push note")
  assert(push and W.push == push and push:IsEnabled(), "Push note in the footer, on")
  push.scripts.OnEnter(push)
  assert(tips[1] == "Push note" and tips[2]:find("Share to raid", 1, true), "its tooltip says what it does: " .. tostring(tips[2]))
  -- unsaved: saved first, then shared once
  local soak = rowOf(W.session, "label", 1)
  drag(paletteChip("Rixxy"), soak)
  assert(W.session:Dirty(), "a change")
  push.scripts.OnClick(push)
  assert(Notes:Get(pid).raw == base .. ", Rixxy" and not W.session:Dirty(), "saved: " .. Notes:Get(pid).raw)
  assert(#shares == 1 and shares[1].id == pid and shares[1].raw == base .. ", Rixxy", "shared once, the saved text")
  assert(#via == 1 and via[1] == pid, "through the one share function")
  -- nothing unsaved: shared again, nothing saved
  push.scripts.OnClick(push)
  assert(#shares == 2 and #via == 2, "shared again")
  -- Share to raid on the page goes through the same function
  for _, b in ipairs(buttons) do if rawget(b, "id") == pid and b.scripts.OnClick then b.scripts.OnClick(b) end end
  local shareButton = button("Share to raid")
  shareButton.scripts.OnClick(shareButton)
  assert(#via == 3 and via[3] == pid and #shares == 3 and shares[3].id == pid, "Share to raid: the same function, the same share")
  -- a refused save shares nothing: the note changed since it opened
  drag(paletteChip("Kip"), soak)
  Notes:UpdateRaw(pid, base .. ", Zed")
  push.scripts.OnClick(push)
  assert(#shares == 3 and #via == 3, "a refused save shares nothing")
  assert(W.status:GetText():find("changed since you opened", 1, true), "the status says why: " .. W.status:GetText())
  -- the status line cut off in a narrow window: its whole text on hover; not cut off: no tooltip
  rawset(W.status, "IsTruncated", function() return true end)
  W.statusHover.scripts.OnEnter(W.statusHover)
  assert(tips[1] == W.status:GetText(), "the whole status on hover: " .. tostring(tips[1]))
  rawset(W.status, "IsTruncated", function() return false end)
  tips = {}
  W.statusHover.scripts.OnEnter(W.statusHover)
  assert(tips[1] == nil, "not cut off: no tooltip")
  Editor.Discard()
  -- you can't share: greyed, the reason in its tooltip; a click anyway shares nothing
  assert(Editor.Open({ id = pid }), "opened again")
  can = false
  Editor.Refresh()
  assert(not push:IsEnabled(), "greyed when you can't share")
  push.scripts.OnEnter(push)
  assert(tips[2]:find(cannot, 1, true), "the reason in its tooltip: " .. tostring(tips[2]))
  push.scripts.OnClick(push)
  assert(#shares == 3, "nothing shared")
  can = true
  Editor.Refresh()
  assert(push:IsEnabled(), "on again")
  -- in combat: greyed from the moment combat starts, on again when it ends
  W.window.scripts.OnEvent(W.window, "PLAYER_REGEN_DISABLED")
  assert(not push:IsEnabled(), "greyed as combat starts")
  push.scripts.OnEnter(push)
  assert(tips[2]:find("combat", 1, true), "says why: " .. tostring(tips[2]))
  combat = true
  W.window.scripts.OnEvent(W.window, "PLAYER_REGEN_ENABLED")
  assert(not push:IsEnabled(), "still greyed while the game says combat")
  combat = false
  W.window.scripts.OnEvent(W.window, "PLAYER_REGEN_ENABLED")
  assert(push:IsEnabled(), "on once combat is over")
  W.window.scripts.OnEvent(W.window, "ENCOUNTER_START")
  assert(not push:IsEnabled(), "greyed as a boss fight starts")
  W.window.scripts.OnEvent(W.window, "ENCOUNTER_END")
  assert(push:IsEnabled(), "on when it ends")
  -- a share running: greyed, then on again when the share ends (the notes change)
  can, cannot = false, "A note is already being shared."
  Notes:Fire()
  assert(not push:IsEnabled(), "greyed while a share runs")
  can = true
  Notes:Fire()
  assert(push:IsEnabled(), "on when it ends")
  Editor.Discard()
  -- a note deleted while open: greyed, says so
  local gone = Notes:Import("EncounterID:4801;Difficulty:Mythic;Name:Gone Boss\\nSoak: Abu")
  assert(Editor.Open({ id = gone }), "opened")
  Notes:Delete(gone)
  Editor.Refresh()
  push.scripts.OnEnter(push)
  assert(not push:IsEnabled() and tips[2]:find("deleted, so there is nothing to share", 1, true), "deleted: " .. tostring(tips[2]))
  Editor.Discard()
  -- a personal note: greyed, says why
  local mine = Notes:MakePersonal(4800, "Mythic", "Push Boss")
  assert(Editor.Open({ id = mine }), "a personal note opened")
  assert(not push:IsEnabled(), "greyed on a personal note")
  push.scripts.OnEnter(push)
  assert(tips[2]:find("personal", 1, true), "says why: " .. tostring(tips[2]))
  Editor.Discard()
  assert(Editor.Open({ personal = true }) and not push:IsEnabled(), "and on the Personal note")
  push.scripts.OnClick(push)
  assert(#shares == 3, "nothing shared from a personal note")
  Editor.Discard()
  CRT.NotesPage.ShareNote = realShare
  CRT.NoteComm.Sharing, CRT.NoteComm.Share, CRT.NoteComm.CanShare = comm.Sharing, comm.Share, comm.CanShare
  inRaid, leader = false, false
end
print("ok Push note: saves, then shares once through Share to raid's function; a refused save shares nothing; greyed with the reason")

-- 15. Send my roster with the note: a tick box over Push note, on by default (CRTDB.notes.pushRoster). On, Push note
-- sends the roster after the note (CRT.RosterShare:Push) and the status line says whether it went and why not; off,
-- no roster goes. The note goes either way.
do
  local shares, pushes = {}, 0
  local comm = { Share = CRT.NoteComm.Share, CanShare = CRT.NoteComm.CanShare }
  CRT.NoteComm.CanShare = function() return true end
  CRT.NoteComm.Share = function(_, nid) shares[#shares + 1] = nid return true end -- started, so the roster follows
  local result = { true, "Roster 'Main' sent." }
  CRT.RosterShare = { Push = function()
    pushes = pushes + 1
    assert(#shares == pushes, "the note goes before the roster")
    return result[1], result[2]
  end }
  inRaid, leader = true, true
  assert(CRT.db.notes.pushRoster == nil, "no saved choice yet")
  local pid = Notes:Import("EncounterID:4802;Difficulty:Mythic;Name:Roster Boss\\nSoak: Abu")
  assert(Editor.Open({ id = pid }), "opened")
  local box = W.roster
  assert(box and box:GetChecked(), "the tick box, on by default")
  local push = button("Push note")
  push.scripts.OnClick(push)
  assert(#shares == 1 and pushes == 1, "on: the note, then the roster")
  assert(W.status:GetText():find("Roster 'Main' sent.", 1, true), "the status says it went: " .. W.status:GetText())
  -- no active layout: the note still goes, and the status says why the roster didn't
  result = { false, "Roster not sent: no Raid Groups layout is active." }
  push.scripts.OnClick(push)
  assert(#shares == 2 and pushes == 2, "no layout: the note still goes")
  assert(W.status:GetText():find("no Raid Groups layout is active", 1, true), "the status says why: " .. W.status:GetText())
  -- the roster goes from the one share function (CRT.NotesPage.ShareNote), never a second time from Push note
  local realShare = CRT.NotesPage.ShareNote
  CRT.NotesPage.ShareNote = function(nid) shares[#shares + 1] = nid return true, "Roster 'Shared' sent." end
  push.scripts.OnClick(push)
  assert(#shares == 3 and pushes == 2, "Push note sends no roster of its own")
  assert(W.status:GetText():find("Roster 'Shared' sent.", 1, true), "the status shows the share's roster line: " .. W.status:GetText())
  CRT.NotesPage.ShareNote = realShare
  shares[#shares] = nil
  -- an edit after it: Unsaved changes shows over it
  drag(paletteChip("Rixxy"), rowOf(W.session, "label", 1))
  assert(W.status:GetText():find("Unsaved", 1, true), "an edit shows unsaved: " .. W.status:GetText())
  -- off: kept, and Push note sends the note only
  box:SetChecked(false)
  box.scripts.OnClick(box)
  assert(CRT.db.notes.pushRoster == false, "off is saved")
  push.scripts.OnClick(push)
  assert(#shares == 3 and pushes == 2, "off: the note, no roster")
  assert(not W.status:GetText():find("Roster", 1, true), "off: no roster line: " .. W.status:GetText())
  Editor.Discard()
  assert(Editor.Open({ id = pid }) and not W.roster:GetChecked(), "off stays off when opened again")
  W.roster:SetChecked(true)
  W.roster.scripts.OnClick(W.roster)
  assert(CRT.db.notes.pushRoster == true, "on again")
  Editor.Discard()
  CRT.RosterShare = nil
  CRT.NoteComm.Share, CRT.NoteComm.CanShare = comm.Share, comm.CanShare
  inRaid, leader = false, false
end
print("ok Send my roster: on by default, Push note sends the roster after the note and says how it went; off sends none")

-- 16. #1309: Undo and Redo in the note editor, for every change before Save. Each change undone and redone gives the
-- text back exactly and the tooltip names it; typing in Add assignment is one step per burst; a change after an undo
-- drops the redo; past the cap the oldest step goes; Save, Push note, Close, Discard and another note clear it; History's
-- restore is one step; the buttons grey with their reasons; Ctrl+Z, Ctrl+Y and Ctrl+Shift+Z step, kept from the game only
-- when they act, never in combat, and in the editor's own boxes too.
do
  local U = CRT.NoteEditorUndo
  assert(U and U.Undo and U.Redo and U.state, "CRT.NoteEditorUndo")
  local S = U.state
  W.session = nil
  W.window:Hide()
  rawset(W.left, "height", 4000)
  local tips = {}
  GameTooltip = { SetOwner = function() end, ClearAllPoints = function() end, SetPoint = function() end, ClearLines = function() end,
    SetText = function(_, t) tips = { t } end, AddLine = function(_, t) tips[#tips + 1] = t end, Show = function() end, Hide = function() tips = {} end }
  local menu
  CRT.UI.ContextMenu = function(owner, fill)
    menu = { owner = owner, items = {} }
    fill({ CreateButton = function(_, label, fn)
      local d = { label = label, fn = fn }
      function d:SetEnabled() end
      function d:SetTooltip() end
      menu.items[#menu.items + 1] = d
      return d
    end, CreateTitle = function() end })
    return {}
  end
  local function item(label) for _, d in ipairs(menu and menu.items or {}) do if d.label:find(label, 1, true) then return d end end end
  local shiftDown, ctrlDown = false, false
  IsShiftKeyDown = function() return shiftDown end
  IsControlKeyDown = function() return ctrlDown end
  GetCurrentKeyBoardFocus = function() return focused end
  local clock = 500
  GetTime = function() return clock end
  local function press(i, b) local f = W.rowFrames[i] assert(f and f.shown and f.index == i, "row " .. i .. " shown") f.scripts.OnMouseDown(f, b or "LeftButton") end
  local undoB, redoB = W.undoButton, W.redoButton
  local function why(b) local c = rawget(b, "why") return (c and not c.ok) and c.reason or nil end
  local function tip(b) b.scripts.OnEnter(b) return tips[1] end
  local cid = Notes:Import(COILED)
  local saved = Notes:Get(cid).raw
  assert(Editor.Open({ id = cid }), "opened Alex's note")
  assert(undoB and redoB and undoB:GetText() == "Undo" and redoB:GetText() == "Redo", "Undo and Redo in the title strip")
  assert(rawget(undoB, "parent") == W.window.strip and rawget(redoB, "parent") == W.window.strip, "header buttons on the strip")
  assert(not undoB:IsEnabled() and why(undoB) == "Nothing to undo yet." and not redoB:IsEnabled() and why(redoB) == "Nothing to redo.",
    "greyed, saying why: " .. tostring(why(undoB)) .. " / " .. tostring(why(redoB)))

  -- one change, undone and redone: the text exactly as before and after, the step named, said on the status line;
  -- back: undone once more at the end, so the next change starts from the same text
  local function trip(what, want, act, back)
    local before = W.session:Text()
    act()
    local after = W.session:Text()
    assert(after ~= before, what .. ": a change")
    assert(undoB:IsEnabled() and why(undoB) == nil, what .. ": Undo on")
    local name = tip(undoB)
    assert(name == "Undo: " .. want, what .. ": the tooltip names it: " .. tostring(name))
    undoB.scripts.OnClick(undoB)
    assert(W.session:Text() == before, what .. ": undone exactly")
    assert(W.status:GetText():find("Undone: " .. want, 1, true), what .. ": said: " .. W.status:GetText())
    assert(redoB:IsEnabled() and tip(redoB) == "Redo: " .. want, what .. ": Redo names it")
    redoB.scripts.OnClick(redoB)
    assert(W.session:Text() == after, what .. ": redone exactly")
    assert(W.status:GetText():find("Redone: " .. want, 1, true), what .. ": said: " .. W.status:GetText())
    assert(not redoB:IsEnabled() and why(redoB) == "Nothing to redo.", what .. ": nothing left to redo")
    if back then
      undoB.scripts.OnClick(undoB)
      assert(W.session:Text() == before, what .. ": back")
    end
  end
  local curse, ghost
  for i, r in ipairs(W.session.rows) do
    if r.kind == "label" and r.label == "Curse Add" then curse = i end
    if r.kind == "label" and r.label == "Soak Ghost at {cross}" then ghost = i end
  end
  assert(curse and ghost, "the rows")
  -- Delete line, Delete all, Delete selected, Remove stale lines, Make all, Make an Assign block, each from the note as saved
  trip("Delete line", "Delete 1 line", function() press(48, "RightButton") item("Delete line").fn() end, true)
  trip("Delete all", "Delete 6 lines", function() press(48, "RightButton") item("Delete all").fn() confirm.callback() end, true)
  trip("Delete selected", "Delete 2 lines", function() press(36) ctrlDown = true press(37) ctrlDown = false
    W.deleteButton.scripts.OnClick(W.deleteButton) confirm.callback() end, true)
  local EC = CRT.NoteEditorCheck
  trip("Remove stale lines", "Remove 18 stale lines", function() local b = EC.state.banner.stale.button b.scripts.OnClick(b) confirm.callback() end, true)
  local ab = EA.state.banner
  trip("Make all", "Make all (5 blocks)", function() ab.all.scripts.OnClick(ab.all) confirm.callback() end, true)
  assert(ab.shown, "the lists back after Undo: the banner offers them again")
  trip("Make an Assign block", "Make an Assign block from Orb Carriers", function() ab.make.scripts.OnClick(ab.make) confirm.callback() end, true)
  EA.Close()
  assert(W.session:Text() == saved, "each one back")
  -- a chip dropped from the palette (the timer lines that follow the row change with it, and back)
  local follows = select(2, saved:gsub("tag:Durayn;", ""))
  trip("a drop", "Add Rixxy", function() drag(paletteChip("Rixxy"), curse) end)
  assert(follows > 0 and select(2, W.session:Text():gsub("tag:Durayn Rixxy;", "")) == follows, "the lines that follow it changed with it")
  -- a row's chip moved to another row
  trip("a move", "Move Rixxy", function() drag(W.rowFrames[curse].chips[2], ghost) end)
  -- x
  trip("x", "Remove Durayn", function() local x = W.rowFrames[curse].chips[1].remove x.scripts.OnClick(x) end)
  -- x on the invite list: the step names the player without the realm (names shown without realms, #1297)
  local invite = rowOf(W.session, "invite")
  trip("x on the invite list", "Remove Cheoeqar", function() local x = W.rowFrames[invite].chips[1].remove x.scripts.OnClick(x) end, true)
  -- Quick fill
  W.quick:SetChecked(true) W.quick.scripts.OnClick(W.quick)
  press(curse)
  trip("Quick fill", "Add Kip", function() click(paletteChip("Kip")) end)
  W.quick:SetChecked(false) W.quick.scripts.OnClick(W.quick)

  -- a new change after an undo drops the redo
  undoB.scripts.OnClick(undoB)
  assert(redoB:IsEnabled(), "something to redo")
  drag(paletteChip("Abu"), curse)
  assert(not redoB:IsEnabled() and why(redoB) == "Nothing to redo." and #S.future == 0, "a new change: nothing to redo")
  -- every step back, in order, gives the note as saved; Undo greys at the end
  local n = 0
  while undoB:IsEnabled() do undoB.scripts.OnClick(undoB) n = n + 1 assert(n < 100, "ends") end
  assert(W.session:Text() == saved and not W.session:Dirty() and not W.save:IsEnabled(), "all the way back: the saved text, " .. n .. " steps")
  assert(why(undoB) == "Nothing to undo yet.", "and Undo says why")
  -- every step forward again
  while redoB:IsEnabled() do redoB.scripts.OnClick(redoB) end
  assert(table.concat(W.session:Names(curse), " ") == "Abu" and W.session:Dirty(), "all the way forward: " .. table.concat(W.session:Names(curse), " "))

  -- Save clears it
  assert(Editor.Save() and #S.past == 0 and #S.future == 0 and not undoB:IsEnabled(), "Save: nothing to undo")
  -- History's restore, made while the editor shows the note clean: one step, the text before back unsaved
  local now = W.session:Text()
  Editor.Restoring(cid)
  assert(Notes:Restore(cid, 1), "restored")
  Editor.Restoring(nil)
  assert(W.session:Text() == saved and #S.past == 1 and tip(undoB) == "Undo: Restore from History", "the restore is one step")
  undoB.scripts.OnClick(undoB)
  assert(W.session:Text() == now and W.session:Dirty() and Notes:Get(cid).raw == saved, "undone: the text before, unsaved")
  redoB.scripts.OnClick(redoB)
  assert(W.session:Text() == saved and not W.session:Dirty(), "redone")
  Editor.Discard()
  assert(#S.past == 0 and #S.future == 0, "Discard: nothing to undo")
  -- a change from elsewhere (not a restore) is no step
  assert(Editor.Open({ id = cid }) and not undoB:IsEnabled(), "opened again: a fresh list")
  Notes:UpdateRaw(cid, now)
  assert(#S.past == 0 and W.session:Text() == now, "a change from elsewhere is no step")
  -- Close, clean: cleared; Close with changes asks and keeps them until Discard
  drag(paletteChip("Rixxy"), curse)
  undoB.scripts.OnClick(undoB)
  assert(#S.future == 1 and not W.session:Dirty(), "back at the saved text, one to redo")
  W.window:Hide()
  assert(#S.past == 0 and #S.future == 0, "closed: nothing to redo")
  assert(Editor.Open({ id = cid }))
  drag(paletteChip("Rixxy"), curse)
  W.window:Hide()
  runTimers()
  assert(#S.past == 1, "asked first: the step stays")
  Editor.Discard()
  assert(#S.past == 0, "discarded: gone")
  -- another note clears it
  local other = Notes:Import("EncounterID:4900;Difficulty:Mythic;Name:Other\\nSoak: Abu")
  assert(Editor.Open({ id = cid }))
  drag(paletteChip("Gadios"), curse)
  assert(Editor.Save() and #S.past == 0, "saved")
  drag(paletteChip("Kip"), curse)
  undoB.scripts.OnClick(undoB)
  assert(#S.future == 1 and W.window.shown, "one to redo, still open")
  assert(Editor.Open({ id = other }) and #S.past == 0 and #S.future == 0 and not redoB:IsEnabled(), "another note: a fresh list")
  Editor.Discard()

  -- the cap: the oldest step goes
  local cap = Notes:Import("EncounterID:4901;Difficulty:Mythic;Name:Cap\\nSoak:")
  assert(Editor.Open({ id = cap }))
  local soak = rowOf(W.session, "label", 1)
  for k = 1, U.MAX + 5 do
    Editor.Step("add", "P" .. k)
    assert(W.session:Add(soak, "P" .. k))
    Editor.Refresh()
  end
  assert(#S.past == U.MAX, "kept: " .. #S.past)
  for k = 1, U.MAX do undoB.scripts.OnClick(undoB) end
  assert(not undoB:IsEnabled() and W.session:LineText(soak) == "Soak: P1, P2, P3, P4, P5", "the oldest five went: " .. W.session:LineText(soak))
  Editor.Discard()

  -- typing in Add assignment: one step per burst
  assert(Editor.Open({ id = cap }))
  W.assignButton.scripts.OnClick(W.assignButton)
  local ui = W.assignUI
  blockDrag(W, ui, paletteChip("Abu"), 1)
  assert(#S.past == 1 and tip(undoB) == "Undo: Change Assignment 1", "a block's drop: " .. tostring(tip(undoB)))
  local written = W.session:Text()
  focused = nil
  ui.nameEdit:SetFocus()
  typeInto(ui.nameEdit, "Orbs")
  clock = clock + 0.3
  typeInto(ui.nameEdit, "Orbs A")
  ui:Flush() -- the pause
  assert(#S.past == 2 and tip(undoB) == "Undo: Typing in Orbs A", "typing: one step: " .. tostring(tip(undoB)))
  clock = clock + 0.8
  typeInto(ui.nameEdit, "Orbs AB")
  ui:Flush()
  assert(#S.past == 2, "a short pause: the same step")
  clock = clock + 2
  typeInto(ui.nameEdit, "Orbs ABC")
  ui:Flush()
  assert(#S.past == 3, "a long pause: a new step")
  clock = clock + 0.2
  typeInto(ui.nameEdit, "Orbs ABCD")
  ui.nameEdit:ClearFocus() -- the box lets go: written, and the step ends
  assert(#S.past == 3 and W.session:Text():find("name:Orbs ABCD;", 1, true), "joined, then ended")
  ui.nameEdit:SetFocus()
  clock = clock + 0.2
  typeInto(ui.nameEdit, "Orbs ABCDE")
  ui:Flush()
  assert(#S.past == 4, "after the box let go: a new step")
  -- Ctrl+Z in the box: its typing written (joining its burst) and ended, then that burst undone
  clock = clock + 0.2
  typeInto(ui.nameEdit, "Orbs ABCDEF")
  ctrlDown = true
  ui.nameEdit.scripts.OnKeyDown(ui.nameEdit, "Z")
  ctrlDown = false
  assert(not ui.nameEdit:HasFocus() and W.session:Text():find("name:Orbs ABCD;", 1, true) and ui.nameEdit:GetText() == "Orbs ABCD",
    "Ctrl+Z in the box: the burst undone: " .. ui.nameEdit:GetText())
  assert(#S.past == 3 and #S.future == 1, "one step undone")
  undoB.scripts.OnClick(undoB)
  assert(ui.nameEdit:GetText() == "Orbs AB" and W.session:Text():find("name:Orbs AB;", 1, true), "back a burst: " .. ui.nameEdit:GetText())
  undoB.scripts.OnClick(undoB)
  assert(W.session:Text() == written and ui.nameEdit:GetText() == "Assignment 1" and EA.state.key == "assignment 1", "back to the block before typing")
  undoB.scripts.OnClick(undoB)
  assert(not W.session:Dirty() and EA.state.key == nil and ui.nameEdit:GetText() == "Assignment 1", "back to a new block, not written yet")
  redoB.scripts.OnClick(redoB)
  assert(W.session:Text() == written and EA.state.key == "assignment 1" and table.concat(EA.state.block.rows[1].tokens, ",") == "Abu", "redone: the block shown again")
  -- + Row, Remove assignment
  trip("+ Row", "Change Assignment 1", function() ui.addRow.scripts.OnClick(ui.addRow) end)
  trip("Remove assignment", "Remove Assignment 1", function() EA.AskRemove() confirm.callback() end)
  EA.Close()
  Editor.Discard()

  -- the Link banner's fix
  local CENTER = "Cheoeqar Thisisfartaa Skarghan"
  local ls = { "EncounterID:9998;Difficulty:Heroic;Name:Fix boss", "Groups", "Center: " .. CENTER:gsub(" ", ", ") }
  for _, t in ipairs({ 61, 122, 216 }) do ls[#ls + 1] = "time:" .. t .. ";ph:1;tag:Notkvr " .. CENTER .. ";text:Soak;" end
  local fid = Notes:Import(table.concat(ls, "\\n"))
  assert(Editor.Open({ id = fid }) and W.banner.fix.shown, "the fix offered")
  trip("the fix", "Add Notkvr to Center", function() W.banner.fix.scripts.OnClick(W.banner.fix) end)
  Editor.Discard()
  -- Remove old lines
  local T4 = { { ph = 1, t = 30 }, { ph = 1, t = 90 } }
  local blk = table.concat(Assign.Lines({ name = "Orbs", times = T4, rows = { { label = "{cross} orb", text = "", tokens = { "Abu" }, casts = { 1, 2 } } } }, T4), "\\n")
  local oid = Notes:Import("EncounterID:3470;Difficulty:Mythic;Name:Old\\n" .. blk .. "\\ntime:30;ph:1;tag:Abu;text:Grab {cross} orb;\\ntime:90;ph:1;tag:Abu;text:Grab {cross} orb;")
  assert(Editor.Open({ id = oid }) and EC.state.banner.doubles.button.shown, "Remove old lines offered")
  trip("Remove old lines", "Remove 2 old lines", function() local b = EC.state.banner.doubles.button b.scripts.OnClick(b) confirm.callback() end)
  Editor.Discard()
  -- a kick block's drop (a new session over its text)
  inRaid, leader = true, true
  local kid = Notes:Import("EncounterID:4747;Difficulty:Mythic;Name:Kicks\\nintstart\\nAbu Gadios\\nintend\\n")
  assert(Editor.Open({ id = kid }))
  trip("a kick drop", "Add Rixxy", function() drag(paletteChip("Rixxy"), 6) end)
  -- Push note clears it
  local comm = { CanShare = CRT.NoteComm.CanShare, Share = CRT.NoteComm.Share }
  CRT.NoteComm.CanShare = function() return true end
  CRT.NoteComm.Share = function() return true end
  undoB.scripts.OnClick(undoB)
  assert(#S.future == 1 and not W.session:Dirty(), "nothing unsaved, one to redo")
  W.push.scripts.OnClick(W.push)
  assert(#S.past == 0 and #S.future == 0, "Push note: nothing to undo or redo")
  CRT.NoteComm.CanShare, CRT.NoteComm.Share = comm.CanShare, comm.Share
  Editor.Discard()
  -- read-only: greyed with the reason
  leader = false
  assert(Editor.Open({ id = kid }) and W.session.readOnly)
  local _, lockedWhy = Notes:CanEditRaid()
  assert(not undoB:IsEnabled() and why(undoB) == lockedWhy and why(redoB) == lockedWhy, "read-only: " .. tostring(why(undoB)))
  Editor.Discard()
  inRaid = false

  -- the keys: Ctrl+Z, Ctrl+Y and Ctrl+Shift+Z on the window, kept from the game only when they act
  local props = {}
  rawset(W.window, "SetPropagateKeyboardInput", function(_, on) props[#props + 1] = on end)
  assert(Editor.Open({ id = cap }), "opened")
  assert(rawget(W.window, "keyboard") == true and props[#props] == true, "the window takes the keys, passing them on")
  local text0 = W.session:Text()
  drag(paletteChip("Abu"), soak)
  local text1 = W.session:Text()
  props = {}
  W.window.scripts.OnKeyDown(W.window, "Z")
  assert(props[1] == true and W.session:Text() == text1, "Z alone: passed on, nothing undone")
  ctrlDown = true
  W.window.scripts.OnKeyDown(W.window, "Z")
  assert(props[2] == false and W.session:Text() == text0, "Ctrl+Z: kept, undone")
  runTimers()
  assert(props[3] == true, "then keys pass on again")
  W.window.scripts.OnKeyDown(W.window, "Z")
  assert(props[4] == true, "Ctrl+Z with nothing to undo: passed on")
  W.window.scripts.OnKeyDown(W.window, "Y")
  assert(props[5] == false and W.session:Text() == text1, "Ctrl+Y: redone")
  runTimers()
  W.window.scripts.OnKeyDown(W.window, "Z")
  shiftDown = true
  W.window.scripts.OnKeyDown(W.window, "Z")
  shiftDown = false
  assert(W.session:Text() == text1, "Ctrl+Shift+Z: redone")
  runTimers()
  -- a box with the keyboard: the window leaves the keys alone
  props = {}
  focused = ui.nameEdit
  W.window.scripts.OnKeyDown(W.window, "Z")
  focused = nil
  assert(props[1] == true and W.session:Text() == text1, "a box focused: passed on, nothing undone")
  -- Raw text: Ctrl+Z with nothing to undo leaves the box (its focus and selection) alone; with a step, it steps
  local saveU, saveR = S.past, S.future
  S.past, S.future = {}, {}
  W.raw:SetFocus()
  W.raw.scripts.OnKeyDown(W.raw, "Z")
  W.raw.scripts.OnKeyDown(W.raw, "Y")
  assert(W.raw:HasFocus(), "nothing to step: the box keeps the keyboard")
  S.past, S.future = saveU, saveR
  W.raw.scripts.OnKeyDown(W.raw, "A")
  assert(W.raw:HasFocus(), "another key: the box keeps it")
  W.raw.scripts.OnKeyDown(W.raw, "Z")
  assert(not W.raw:HasFocus() and W.session:Text() == text0, "Ctrl+Z in Raw text")
  -- combat: the keys let go as it starts, nothing kept or done, taken back after
  props = {}
  W.window.scripts.OnEvent(W.window, "PLAYER_REGEN_DISABLED")
  assert(rawget(W.window, "keyboard") == false, "combat: the window lets go of the keys")
  combat = true
  W.window.scripts.OnKeyDown(W.window, "Y")
  assert(#props == 0 and W.session:Text() == text0, "in combat: nothing called, nothing done")
  W.window.scripts.OnEvent(W.window, "PLAYER_REGEN_ENABLED")
  assert(rawget(W.window, "keyboard") == false, "still in combat: not taken")
  combat = false
  W.window.scripts.OnEvent(W.window, "PLAYER_REGEN_ENABLED")
  assert(rawget(W.window, "keyboard") == true, "after combat: taken back")
  ctrlDown = false
  W.window:Hide()
  assert(rawget(W.window, "keyboard") == false, "hidden: the keys go")
  rawset(W.window, "SetPropagateKeyboardInput", nil)
  Editor.Discard()
  rawset(W.left, "height", 900)
  GetTime = function() return 100 end
  GetCurrentKeyBoardFocus = nil
end
print("ok Undo and Redo: every change undone and redone exactly, named; typing bursts; redo dropped; the cap; cleared by Save, Push, Close, Discard and another note; History's restore one step; greyed with reasons; the keys")

-- A ready check line (#1331, Parse.lua's ReadyLine): one plain row, "Ready check: <names> - <text>", its names class
-- coloured, the muted colour, no chips and no drop; never a "tag:" row of chips. The text stays as written.
do
  local RTEXT = "EncounterID:9998;Difficulty:Mythic;Name:Ready boss\\ntag:Abu Kip;assign:Pick up egg: Melee center;\\nSoak: Abu"
  local id = Notes:Import(RTEXT)
  assert(Editor.Open({ id = id }), "opened")
  local f = W.rowFrames[2]
  assert(W.session.rows[2].ready and W.session.rows[2].kind == "text", "the ready check row")
  local shown = f.heading:GetText()
  assert(f.heading.shown and shown:find("^Ready check: ") and shown:find(" %- Pick up egg: Melee center$"), shown)
  assert(shown:find("|cff3fc7ebAbu|r, |cffc69b6dKip|r", 1, true), "each name in its class colour: " .. shown)
  assert(chipsShown(f) == 0 and rawget(f, "mouse") == false and not W.session:Editable(2), "no chips, no drop")
  assert(chipsShown(W.rowFrames[3]) == 1, "the label row under it still takes chips")
  assert(W.session:Text() == RTEXT and not W.session:Dirty(), "as written")
  W.window:Hide()
end
print("ok a ready check line: one plain row with class-coloured names, no chips")

-- Idle after the editor (#1315): open a note, make a change, Undo it (the button, then Ctrl+Z after a second change),
-- close the editor. Then nothing of the editor runs any more: no frame with an OnUpdate is visible, and no timer is
-- left that starts itself again.
do
  local id = Notes:Import(COILED)
  assert(Editor.Open({ id = id }), "opened")
  local before = W.session:Text()
  Editor.Step("delete", 1)
  Editor.ApplyText(before .. "\\nExtra line")
  Editor.Refresh()
  assert(W.undoButton:IsEnabled(), "a change to undo")
  W.undoButton.scripts.OnClick(W.undoButton)
  assert(W.session:Text() == before and not W.session:Dirty(), "undone: nothing unsaved")
  Editor.ApplyText(before .. "\\nAnother")
  Editor.Refresh()
  IsControlKeyDown = function() return true end
  W.window.scripts.OnKeyDown(W.window, "Z")
  IsControlKeyDown = function() return false end
  assert(W.session:Text() == before, "Ctrl+Z undid it")
  W.window:Hide()
  assert(not W.window:IsShown(), "the editor closed (nothing unsaved: no question)")
  local function visible(f) while f do if not rawget(f, "shown") then return false end f = rawget(f, "parent") end return true end
  local running = {}
  for _, list in ipairs({ frames, buttons, checks, edits, scrolls }) do
    for _, f in ipairs(list) do
      if f.scripts.OnUpdate and visible(f) then running[#running + 1] = tostring(rawget(f, "name") or rawget(f, "kind")) end
    end
  end
  assert(#running == 0, "no OnUpdate runs once the editor is closed: " .. table.concat(running, ", "))
  for _ = 1, 3 do runTimers() end
  assert(#afters == 0, "no timer keeps starting itself: " .. #afters .. " still waiting")
  Editor.Discard()
end
print("ok idle after the editor: no OnUpdate runs and no timer re-arms once it is closed")
`;
if (lauxlib.luaL_loadstring(L, to_luastring(harness)) !== lua.LUA_OK) { console.error(lua.lua_tojsstring(L, -1)); process.exit(1); }
const files = process.argv.slice(2, 23);
lua.lua_checkstack(L, files.length + 4);
// Alex's Coiled Altar note (#1288), for the note check and the line deletes (#1294)
lua.lua_pushstring(L, to_luastring(fs.readFileSync(require('path').join(__dirname, 'coiled_altar_note.txt'), 'utf8').replace(/\r\n/g, '\n')));
lua.lua_setglobal(L, to_luastring('COILED'));
for (const f of files) {
  let src; try { src = fs.readFileSync(f, 'utf8'); } catch (e) { console.error('cannot read ' + f); process.exit(1); }
  lua.lua_pushstring(L, to_luastring(src));
}
if (lua.lua_pcall(L, files.length, 0, 0) !== lua.LUA_OK) { console.error('LUA ERROR:', lua.lua_tojsstring(L, -1)); process.exit(1); }
