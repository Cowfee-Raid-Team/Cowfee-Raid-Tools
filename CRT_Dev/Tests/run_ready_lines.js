// A raid note's ready check lines (#1331): "tag:<who>;assign:<text>;" with no time:, what each player sees on a ready
// check. The real CRT_Modules/Notes/Parse.lua reads them into note.ready (never note.lines), Parser.ReadyFor picks a
// player's texts with the timers' tag matching (Notes/Engine.lua); the note editor (EditModel.lua) shows each as one
// plain row, never chips; the rendered note (Render.lua) draws none; Assign.lua never takes one for a block marker or a
// list row, and Make all makes the same blocks; the NSRT and MRT texts keep each line as written.
// The ready check lines (ready_check_lines.txt) are built around the four lines Alex pasted from his Ula'tek note
// (2026-12-17, job 20261217-rc-lines), inserted after the kick block of Alex's Coiled Altar note (coiled_altar_note.txt),
// where his note has them.
// Usage: node run_ready_lines.js <addon folder>
const fs = require('fs');
const path = require('path');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const L = lauxlib.luaL_newstate(); lualib.luaL_openlibs(L);
const harness = `
local sources = { ... }
local function mock()
  return setmetatable({}, { __index = function() return function() end end })
end
function CreateFrame() return mock() end
-- a font object for Core.lua's fonts (loaded for its defaults)
function CreateFont()
  return setmetatable({}, { __index = function(_, k)
    if k == "GetFont" then return function() return "f", 12, "" end end
    if k == "GetTextColor" then return function() return 1, 1, 1, 1 end end
    return function() end
  end })
end
function InCombatLockdown() return false end
C_Timer = { After = function() end }
function GetTime() return 1000 end
function issecretvalue(v) return v == "SECRET" end
local errors = {}
function geterrorhandler() return function(e) errors[#errors + 1] = tostring(e) end end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
format = string.format
function date() return "2026-12-17 12:00" end
-- you: Cheoeqar, a Holy Priest healer in a party (group 1)
local me = { name = "Cheoeqar", class = "PRIEST", role = "HEALER", spec = 257 }
function UnitName(u) if u == "player" then return me.name end local x = UNITS[u] return x and x[1] end
function UnitClass(u) if u == "player" then return "Priest", me.class end local x = UNITS[u] if x then return x[2], x[2] end end
function UnitGroupRolesAssigned(u) if u == nil or u == "player" then return me.role end local x = UNITS[u] return x and x[3] or "NONE" end
C_SpecializationInfo = { GetSpecialization = function() return 2 end,
  GetSpecializationInfo = function() return me.spec, "Holy", "", 0, me.role end }
local raid = false
function IsInRaid() return raid end
function IsInGroup() return raid end
function GetNumGroupMembers() return raid and 3 or 1 end
-- the raid's units for a who given as a unit token: raid1 is you, raid2 Bob (a Resto Druid healer, group 2), raid3 a
-- player whose name is secret
UNITS = { raid1 = { "Cheoeqar", "PRIEST", "HEALER", 1 }, raid2 = { "Bob", "DRUID", "HEALER", 2 }, raid3 = { "SECRET", "MAGE", "DAMAGER", 3 } }
function UnitIsUnit(a, b) return b == "player" and (a == "raid1" or a == "player") end
function GetRaidRosterInfo(i) local u = UNITS["raid" .. i] if u then return u[1], 0, u[4] end end
local CLASSES = { { "Warrior", "WARRIOR" }, { "Paladin", "PALADIN" }, { "Hunter", "HUNTER" }, { "Rogue", "ROGUE" },
  { "Priest", "PRIEST" }, { "Death Knight", "DEATHKNIGHT" }, { "Shaman", "SHAMAN" }, { "Mage", "MAGE" },
  { "Warlock", "WARLOCK" }, { "Monk", "MONK" }, { "Druid", "DRUID" }, { "Demon Hunter", "DEMONHUNTER" }, { "Evoker", "EVOKER" } }
function GetNumClasses() return #CLASSES end
function GetClassInfo(i) local c = CLASSES[i] if c then return c[1], c[2], i end end
RAID_CLASS_COLORS = { PRIEST = { colorStr = "ffffffff" }, WARRIOR = { colorStr = "ffc69b6d" } }
C_Spell = { GetSpellInfo = function(id) return { name = "Spell" .. id, iconID = 100000 + id } end }

local CRT = {
  db = { notes = { list = {}, nextId = 1, trustedOnly = true, alert = { enabled = true, seconds = 10 } } },
  UI = { RegisterLayer = function() end, RegisterPreview = function() end, OnTheme = function() end,
    HeadingText = function(s) return s end },
  Print = function() end,
  -- the alerts engine Notes/Engine.lua hooks into: no run, no rehearsal
  Alerts = { onPull = {}, OnChange = function() end, RegisterBlock = function() end },
  -- the roster spec words read (Notes/SpecWords.lua): you, and Bob the one Resto Druid
  AlertRoster = { Players = function() return { { key = "Cheoeqar-Area52", name = "Cheoeqar", class = "PRIEST" },
    { key = "Bob-Area52", name = "Bob", class = "DRUID" } } end,
    ClassOf = function(_, name) return (name == "Bob" or name == "Bob-Area52") and "DRUID" or nil end },
  Groups = { Normalize = function(n) return n:find("-", 1, true) and n or (n .. "-Area52") end,
    PlayerSpecID = function() return me.spec end,
    CachedSpec = function(key) return (key == "Bob-Area52" or key == "Bob") and 105 or nil end },
}
for i = 1, #sources, 2 do
  assert(load(sources[i + 1], "@" .. sources[i]))("CowfeeRaidTools", CRT)
end
local P, A, Model, Render, NSRT, MRT = CRT.NoteParser, CRT.NoteAssign, CRT.NoteEditModel, CRT.NoteRender, CRT.NSRT, CRT.MRTTarget
assert(P and A and Model and Render and NSRT and MRT and CRT.NoteEngine, "modules exist")

local failed = 0
local function check(name, fn)
  local ok, err = pcall(fn)
  if ok then print("ok " .. name) else print("FAIL " .. name .. ": " .. tostring(err)) failed = failed + 1 end
end
local function lines(text) local out = {} for l in (text .. "\\n"):gmatch("(.-)\\r?\\n") do out[#out + 1] = l end return out end
local function joined(list) return table.concat(list, "\\n") end

-- the ready check lines after the Coiled Altar note's kick block ("intend"), before the next heading
local READY = {}
for _, l in ipairs(lines(READY_TEXT)) do if l ~= "" then READY[#READY + 1] = l end end
local function withReady(text)
  local out = {}
  for _, l in ipairs(lines(text)) do
    out[#out + 1] = l
    if l == "intend" then for _, r in ipairs(READY) do out[#out + 1] = r end end
  end
  return joined(out)
end
local NOTE = withReady(COILED)
local function isReady(l) return l:lower():find("^tag:") ~= nil end

check("ready lines: the fixture is 21 lines after the kick block", function()
  assert(#READY == 21, #READY)
  assert(NOTE ~= COILED and #lines(NOTE) == #lines(COILED) + 21, "inserted")
end)

check("ready lines: Parser.ReadyLine reads tag: and assign: with no time:", function()
  local r = P.ReadyLine("tag:Lichkingstoy;assign:Pick up egg: Melee center;", 7)
  assert(r and #r.tags == 1 and r.tags[1] == "Lichkingstoy" and r.text == "Pick up egg: Melee center" and r.line == 7, "the first line")
  local r2 = P.ReadyLine("  TAG: Solex Thisisfartaa  Granddh ;Assign: {moon} Kick ;  ")
  assert(r2 and table.concat(r2.tags, ",") == "Solex,Thisisfartaa,Granddh" and r2.text == "{moon} Kick", "any case, trimmed")
  assert(P.ReadyLine("tag:Abu;assign:Soak;time:5;") == nil, "a time: makes it a timed line's")
  assert(P.ReadyLine("time:5;tag:Abu;assign:soaks/1/1;") == nil, "a timed line")
  assert(P.ReadyLine("tag:Abu;text:Soak;") == nil, "no assign:")
  assert(P.ReadyLine("Tag: Abu Cheo") == nil, "an assignment line labelled Tag")
  assert(P.ReadyLine("assign:soaks;name:Soaks;") == nil, "a block's heading")
end)

check("ready lines: Parse puts all 21 in note.ready, in order, and none in note.lines", function()
  local note = P.Parse(NOTE)
  assert(note.ready and #note.ready == 21, "ready: " .. tostring(note.ready and #note.ready))
  for _, l in ipairs(note.lines) do assert(not isReady(l), "a ready line in note.lines: " .. l) end
  local raw = P.SplitLines(NOTE)
  for i, r in ipairs(note.ready) do
    assert(raw[r.line] == READY[i], "line " .. i .. " by its number")
  end
  assert(note.ready[4].text == "{moon} Kick and mark add #1" and note.ready[3].tags[2] == "Skarghan", "texts and tags")
  -- everything else as before: the same timers, lines and invite list as the note without them
  local plain = P.Parse(COILED)
  assert(#plain.ready == 0 and #note.timers == #plain.timers and joined(note.lines) == joined(plain.lines), "the rest as before")
  assert(#note.invite == #plain.invite, "invite list")
end)

check("ready lines: a time: line with assign: is still a timed line with its marker", function()
  local note = P.Parse("tag:Abu;assign:Soak left;\\ntime:36;ph:1;tag:Abu;text:Soak;assign:feast/1/1;")
  assert(#note.timers == 1 and #note.ready == 1 and note.timers[1].line == 2, "one of each")
  assert(A.MarkerOf("time:36;ph:1;tag:Abu;text:Soak;assign:feast/1/1;") == "feast", "the timed line's marker")
end)

check("ready lines: ReadyFor gives Skarghan his 4 texts in order, a player not named none", function()
  local note = P.Parse(NOTE)
  local got = P.ReadyFor(note, "Skarghan")
  assert(table.concat(got, "|") == "Tentacle Soak: Left Soak #2 Eggs|Tentacle Soak: Left Soak #1 Eggs|Tentacle Soak: Right Soak #2 Eggs|Healthstone after the first egg", table.concat(got, "|"))
  assert(#P.ReadyFor(note, "Skarghan-Kel'Thuzad") == 4, "a name with its realm")
  assert(#P.ReadyFor(note, "Whitecrows") == 1, "Whitecrows")
  assert(#P.ReadyFor(note, "Nobody") == 0, "someone not named")
  -- you (no name given): Cheoeqar, on two lines
  assert(table.concat(P.ReadyFor(note), "|") == "Tentacle Soak: Right Soak #1 Eggs|Tentacle Soak: Backup", table.concat(P.ReadyFor(note), "|"))
  assert(#P.ReadyFor(nil) == 0 and #P.ReadyFor({}) == 0, "no note")
end)

check("ready lines: class, role, group and everyone words match as a timer's tags do", function()
  local note = P.Parse(joined({
    "tag:healer;assign:Healers: A;", "tag:Priest;assign:B;", "tag:Warrior;assign:Not me;", "tag:Group1;assign:D;",
    "tag:all;assign:E;", "tag:tank;assign:Not me either;", "tag:Demon Hunter;assign:Nor this;", "tag:ranged;assign:F;",
    "tag:Abu;assign:Not Abu;", "tag:Cheoeqar-Area52;assign:G;" }))
  assert(#note.ready == 10, #note.ready)
  assert(table.concat(P.ReadyFor(note), "|") == "Healers: A|B|D|E|F|G", table.concat(P.ReadyFor(note), "|"))
end)

check("ready lines: the note editor shows each as one plain row, never chips, the text as written", function()
  local s = Model.New(NOTE)
  local n = 0
  for _, row in ipairs(s.rows) do
    if isReady(row.raw) then
      n = n + 1
      assert(row.kind == "text" and row.ready and not row.field and not row.editable and not s:Editable(row.line), "a plain row: " .. row.raw)
    end
    assert(not (row.kind == "label" and row.label and row.label:lower() == "tag"), "a tag: label row")
  end
  assert(n == 21, n)
  local first, second
  for _, row in ipairs(s.rows) do
    if row.raw == READY[1] then first = row elseif row.raw == READY[2] then second = row end
  end
  assert(first.text == "Ready check: Lichkingstoy - Pick up egg: Melee center", first.text)
  assert(second.text == "Ready check: Solex, Thisisfartaa, Granddh - Pick up egg: Backup", second.text)
  -- the editor colours the names: a painter given each name
  local painted = Model.ReadyText(first.ready, function(name) return "<" .. name .. ">" end)
  assert(painted == "Ready check: <Lichkingstoy> - Pick up egg: Melee center", painted)
  -- names without their realms, a class name as one; no tag is everyone
  assert(Model.ReadyText(P.ReadyLine("tag:Abu-Sargeras Demon Hunter;assign:Soak;")) == "Ready check: Abu, Demon Hunter - Soak", "no realms")
  assert(Model.ReadyText(P.ReadyLine("tag:;assign:Use a potion;")) == "Ready check: Everyone - Use a potion", "everyone")
  assert(s:Text() == NOTE and not s:Dirty(), "the text as written")
end)

check("ready lines: the rendered note draws none of them", function()
  local rows = Render.Rows(NOTE, {})
  for _, row in ipairs(rows) do
    local m = Render.Markup(row)
    assert(not m:find("assign:", 1, true) and not m:find("Pick up egg", 1, true) and row.label ~= "tag", "drawn: " .. m)
  end
  assert(#rows == #Render.Rows(COILED, {}), "the same rows as without them")
end)

check("ready lines: never a block marker, never a list row; Make all makes the same blocks", function()
  for _, l in ipairs(READY) do assert(A.MarkerOf(l) == nil, "a marker: " .. l) end
  assert(#A.Candidates(NOTE) == #A.Candidates(COILED), "the same lists")
  local plain, madePlain = A.AdoptAll(COILED)
  local out, made = A.AdoptAll(NOTE)
  assert(#made == #madePlain, #made .. " blocks, " .. #madePlain .. " before")
  for i, x in ipairs(made) do assert(x.name == madePlain[i].name and x.lines == madePlain[i].lines, x.name) end
  -- the ready lines untouched, together and in order, and every other line as without them
  local rest, kept = {}, {}
  for _, l in ipairs(lines(out)) do if isReady(l) then kept[#kept + 1] = l else rest[#rest + 1] = l end end
  assert(joined(kept) == joined(READY), "the ready lines as written")
  assert(joined(rest) == plain, "every other line as Make all writes them without the ready lines")
  assert(out:find(joined(READY), 1, true), "still together")
end)

check("ready lines: the NSRT and MRT texts keep each line byte for byte", function()
  local extra = { "tag:Abu-Sargeras  North-East;assign:Soak: Abu-Sargeras Cheo;", "tag:Abu;assign:Pick up egg: death knight side;" }
  local text = NOTE .. "\\n" .. joined(extra)
  local known = { abu = "Abu-Sargeras", cheo = "Cheo-Sargeras" }
  -- NSRT: a known player's realm comes off the tag (no realm reaches NSRT), every other byte as written
  local nsrtWant = { "tag:Abu  North-East;assign:Soak: Abu-Sargeras Cheo;", extra[2] }
  for t, want in pairs({ [NSRT.ToNSRTText(text, known)] = nsrtWant, [MRT.ToMRTText(text)] = extra }) do
    local set = {}
    for _, l in ipairs(lines(t)) do set[l] = true end
    for _, l in ipairs(READY) do assert(set[l], "missing: " .. l) end
    for _, l in ipairs(want) do assert(set[l], "changed: " .. l) end
  end
end)

check("ready lines: who as a unit, a table, or your own name", function()
  local note = P.Parse(joined({ "tag:Cheoeqar;assign:Mine;", "tag:healer;assign:Healers;", "tag:Druid;assign:Druids;",
    "tag:G2;assign:Group 2;", "tag:Bob;assign:Bob's;", "tag:melee;assign:Melee;", "tag:RestoDruid;assign:Resto;", "tag:tank;assign:Tanks;" }))
  local function got(who) return table.concat(P.ReadyFor(note, who), "|") end
  local mine = got(nil)
  assert(mine == "Mine|Healers", mine)
  assert(got("Cheoeqar") == mine and got("Cheoeqar-Area52") == mine and got("cheoeqar") == mine, "your own name is you")
  assert(got({ name = "Cheoeqar" }) == mine, "a table with your name is you")
  -- a unit: its name, class, role, raid group and spec as last seen (Groups.CachedSpec: Bob's Resto, #1333 review)
  raid = true
  assert(got("raid1") == mine and got("player") == mine, "a unit that is you")
  assert(got("raid2") == "Healers|Druids|Group 2|Bob's|Resto", got("raid2"))
  assert(got("raid3") == "" and got("raid9") == "", "a secret or missing name: nothing")
  raid = false
  assert(got("party1") == "", "a party unit with no player")
  -- a table: each field it gives; missing ones match nothing
  assert(got({ name = "Bob", class = "DRUID", role = "HEALER", group = 2, spec = 105 }) == "Healers|Druids|Group 2|Bob's|Resto", "a full table")
  assert(got({ class = "Druid" }) == "Druids", "a class by its name")
  assert(got({ role = "TANK" }) == "Melee|Tanks", "a tank is melee")
  assert(got({ role = "DAMAGER" }) == "", "a dps with no spec: neither melee nor ranged")
  assert(got({ group = 2 }) == "Group 2" and got({}) == "", "a group; nothing")
  assert(got("Bob") == "Druids|Bob's|Resto", "a name: the roster's class and the spec last seen: " .. got("Bob"))
  assert(got(42) == "" and got("") == "" and got("SECRET") == "", "anything else: nothing")
end)

check("ready lines: a timer's spec slot still means its player when a ready line names another slot", function()
  -- Bob is the one Resto Druid; the timers name one slot (RestoDruid1), a ready line slot 2
  local note = P.Parse("time:20;ph:1;tag:RestoDruid1;text:Tranq;\\ntag:RestoDruid2;assign:Tranq on the second egg;")
  CRT.NoteSpecs.Reset()
  assert(note.specInfo.counts[105] == 1, "only the timers count: " .. tostring(note.specInfo.counts[105]))
  assert(note.ready[1].specInfo == note.specInfo, "the ready line has the note's table")
  assert(CRT.NoteEngine:TagsMatch(note.timers[1], "Bob"), "the single Resto Druid still gets the timer")
  assert(CRT.NoteEngine:TagsMatch(note.ready[1], "Bob"), "and the ready line (the one Resto Druid)")
end)

check("ready lines: the ready check reminders' settings have their defaults (Core.lua, for #1332 and #1333)", function()
  local j = CRT.defaults and CRT.defaults.readycheck and CRT.defaults.readycheck.jobs
  assert(j and j.call == true and j.seconds == 8 and j.size == 1 and j.point == nil and j.leader == false, "readycheck.jobs")
end)

check("no errors raised", function()
  assert(#errors == 0, tostring(errors[1]))
end)
if failed > 0 then error(failed .. " failed") end
`;
const W = process.argv[2];
if (!W) { console.error('usage: node run_ready_lines.js <addon folder>'); process.exit(2); }
const names = ['CRT_Core/Core.lua', 'CRT_Core/MarkerText.lua', 'CRT_Modules/Notes/Parse.lua', 'CRT_Modules/Notes/SpecWords.lua', 'CRT_Modules/Notes/Data.lua',
  'CRT_Modules/Notes/Engine.lua', 'CRT_Modules/Notes/Classes.lua', 'CRT_Core/Integrations/NoteTargets.lua', 'CRT_Core/Integrations/NSRT.lua',
  'CRT_Core/Integrations/MRT.lua', 'CRT_Modules/Notes/Render.lua', 'CRT_Modules/Notes/EditModel.lua', 'CRT_Modules/Notes/Links.lua',
  'CRT_Modules/Notes/MechNote.lua', 'CRT_Modules/Notes/Assign.lua'];
const read = (f) => fs.readFileSync(path.join(W, f), 'utf8').replace(/\r\n/g, '\n');
lua.lua_pushstring(L, to_luastring(read('CRT_Dev/Tests/coiled_altar_note.txt')));
lua.lua_setglobal(L, to_luastring('COILED'));
lua.lua_pushstring(L, to_luastring(read('CRT_Dev/Tests/ready_check_lines.txt')));
lua.lua_setglobal(L, to_luastring('READY_TEXT'));
if (lauxlib.luaL_loadstring(L, to_luastring(harness)) !== lua.LUA_OK) { console.error(lua.lua_tojsstring(L, -1)); process.exit(1); }
lua.lua_checkstack(L, names.length * 2 + 2);
for (const n of names) { lua.lua_pushstring(L, to_luastring(n)); lua.lua_pushstring(L, to_luastring(fs.readFileSync(path.join(W, n), 'utf8'))); }
if (lua.lua_pcall(L, names.length * 2, 0, 0) !== lua.LUA_OK) { console.log('FAIL ' + lua.lua_tojsstring(L, -1)); process.exit(1); }
