// Raider Score by team (CRT_Modules/LootMaster/Score.lua): the score reads the Late Tracker's nights of one Team filter
// scope (Late:Nights, CRT_Core/TeamFilter.lua, Season Stats' InScope rule). A raider in two teams scores per team; All is
// the score as it always was (every team raid night); Before teams holds the nights from before teams; with no scope
// given (a live loot session) the score is tonight's team's while it has nights, else All; the scores are kept per scope.
// Loads the real Team.lua, TeamList.lua, TeamFilter.lua, Season Stats' Data.lua, Late/Data.lua, LootMaster/Data.lua and
// Score.lua into one CRT. Usage: node run_lootmaster_score_teams.js <addon folder>
const fs = require('fs');
const path = require('path');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);
const harness = `
local teamSrc, listSrc, filterSrc, statsSrc, lateSrc, dataSrc, scoreSrc = ...
local fails, passes = 0, 0
local function check(ok, what) if ok then passes = passes + 1 else fails = fails + 1 print("FAIL " .. what) end end
local function eq(a, b, what) check(a == b, what .. " (got " .. tostring(a) .. ", want " .. tostring(b) .. ")") end
geterrorhandler = function() return function(e) print("ERROR " .. tostring(e)) fails = fails + 1 end end
issecretvalue = function(v) return v == "SECRET" end
format = string.format
date = os.date
local WEEK = 7 * 86400
local NOW = 1790000000
time = function(t) if t then return os.time(t) end return NOW end
GetTime = function() return 1000 end
C_Timer = { After = function() end, NewTicker = function() return { Cancel = function() end } end }
local function mock() return setmetatable({}, { __index = function() return function() end end }) end
CreateFrame = function() return mock() end
IsInGroup = function() return false end
IsInRaid = function() return false end
UnitFullName = function(u) if u == "player" then return "Moo", "Area 52" end end
GetNormalizedRealmName = function() return "Area52" end
Ambiguate = function(k) return k end

CRTDBChar = { team = { tonight = "Main Team" } }
local CRT = { db = {
  team = { list = { "Main Team", "Alt Guild", "Third" } },
  late = { days = {}, hour = 20, minute = 0, grace = 0, history = {}, nextId = 1, lastAuto = "" },
  seasonStats = { bosses = {} },
  lootmaster = { score = { show = true, late = 5, per10 = 1, noShow = 15, recover = 5, weeks = 8 } },
} }
function CRT:Print() end
CRT.Groups = { OnChange = function() end }
assert(load(teamSrc, "CRT_Core/Team.lua"))("CowfeeRaidTools", CRT)
assert(load(listSrc, "CRT_Core/TeamList.lua"))("CowfeeRaidTools", CRT)
assert(load(filterSrc, "CRT_Core/TeamFilter.lua"))("CowfeeRaidTools", CRT)
assert(load(statsSrc, "SeasonStats/Data.lua"))("CowfeeRaidTools", CRT)
assert(load(lateSrc, "Late/Data.lua"))("CowfeeRaidTools", CRT)
assert(load(dataSrc, "LootMaster/Data.lua"))("CowfeeRaidTools", CRT)
assert(load(scoreSrc, "LootMaster/Score.lua"))("CowfeeRaidTools", CRT)
local LM, Late = CRT.LootMaster, CRT.Late
local function changed() for _, fn in ipairs(Late.listeners) do fn() end end

-- { key, minutes late } ; { key, nil, true } on time ; { key } never came
local history = CRT.db.late.history
local function night(weeksAgo, team, name, players)
  local start = NOW - weeksAgo * WEEK - #history * 3600
  local n = { id = #history + 1, startedAt = start, endedAt = start + 3 * 3600, grace = 0, team = team, teamName = name, players = {} }
  for _, p in ipairs(players) do
    n.players[#n.players + 1] = { key = p[1], joinedAt = p[2] and (start + p[2] * 60) or (p[3] and start or nil), never = p[2] == nil and not p[3] or nil }
  end
  history[#history + 1] = n
end
night(0, true, "Main Team", { { "Both-Realm" }, { "Main-Realm", nil, true } })          -- Both: a no-show for Main Team
night(0, true, "main  TEAM", { { "Main-Realm", nil, true } })                           -- typed in another spelling
night(0, true, "Alt Guild", { { "Both-Realm", nil, true }, { "Alt-Realm", 25 } })      -- Both on time for Alt Guild
night(0, nil, nil, { { "Old-Realm" }, { "Both-Realm", 25 } })                          -- from before team raids
night(0, false, "Pug", { { "Both-Realm" }, { "Pugger-Realm" } })                       -- a Pug night: never counted
night(0, false, nil, { { "Both-Realm" } })                                             -- outside a raid group: never counted
night(10, true, "Third", { { "Gone-Realm" } })                                         -- older than the 8 weeks counted

-- 1. All is the score as it always was: every team raid night in the window, whatever its team
eq(LM.Score("Both-Realm", "all"), 78, "All: Both's Main Team no-show (15) and the old night's 25 minutes (5 + 2)")
eq(LM.Score("Main-Realm", "all"), 100, "All: Main always on time")
eq(LM.Score("Alt-Realm", "all"), 93, "All: Alt late 25 minutes")
eq(LM.Score("Old-Realm", "all"), 85, "All: Old's no-show from before teams")
eq(LM.Score("Pugger-Realm", "all"), nil, "All: a Pug night still costs nothing (not a team raid)")
eq(LM.Score("Gone-Realm", "all"), nil, "All: only nights in the window count")
eq(LM.ScoreDetails("Both-Realm", "all").nights, 3, "All: Both expected on three team raid nights")

-- 2. A raider in two teams scores per team
eq(LM.Score("Both-Realm", "Main Team"), 85, "Main Team: Both's no-show there")
eq(LM.ScoreDetails("Both-Realm", "Main Team").nights, 1, "Main Team: one night for Both")
eq(LM.ScoreDetails("Main-Realm", "Main Team").nights, 2, "Main Team: a night saved in another spelling counts (Team.MatchKey)")
eq(LM.Score("Both-Realm", "Alt Guild"), 100, "Alt Guild: Both on time there")
eq(LM.Score("Alt-Realm", "Alt Guild"), 93, "Alt Guild: Alt late")
eq(LM.Score("Alt-Realm", "Main Team"), nil, "Main Team: Alt never raided with it, no score")
eq(LM.Score("both-realm", "main team"), 85, "names and a team's name match without case")
local list = LM.ScoreList("Alt Guild")
eq(#list, 2, "Alt Guild's list: only its raiders")
eq(list[1] and list[1].name, "Alt-Realm", "lowest first")

-- 3. Before teams: the nights from before teams only
eq(LM.Score("Old-Realm", "team"), 85, "Before teams: Old's no-show")
eq(LM.Score("Both-Realm", "team"), 93, "Before teams: Both's late night")
eq(LM.Score("Main-Realm", "team"), nil, "Before teams: no team night in it")

-- 4. The Raider Score tab's Team filter: over the nights the score counts (team raids in the window)
do
  local scope, options, shown = LM.ScoreFilter()
  eq(scope, "Main Team", "none picked: tonight's team while it has nights")
  local keys = {}
  for _, o in ipairs(options) do keys[#keys + 1] = o.key .. "=" .. o.label end
  eq(table.concat(keys, ", "), "all=All, team=Before teams, Main Team=Main Team, Alt Guild=Alt Guild",
    "All, Before teams, then each team with a night counted (no Pug: its nights never count; no Third: too old)")
  eq(shown, true, "nights of two teams: the filter shows")
  eq((LM.ScoreFilter("altguild")), "Alt Guild", "a pick in any spelling reads as the team")
  eq((LM.ScoreFilter("all")), "all", "All can be picked")
  eq((LM.ScoreFilter("Third")), "Main Team", "a team not offered falls back to tonight's")
end

-- 5. A live loot session (no scope given) scores by tonight's team
eq(LM.Score("Both-Realm"), 85, "tonight Main Team: Both's Main Team score")
eq(LM.ScoreDetails("Both-Realm").nights, 1, "and its details")
eq(#LM.ScoreList(), 2, "the list too: Main Team's raiders (Both and Main)")
CRTDBChar.team.tonight = "Alt Guild"
eq(LM.Score("Both-Realm"), 100, "tonight Alt Guild: Both's Alt Guild score, without a change event")
CRTDBChar.team.tonight = "Pug"
eq(LM.Score("Both-Realm"), 78, "tonight Pug, with no night counted: All")
CRTDBChar.team.tonight = "Main Team"
CRT.db.lootmaster.score.show = false
LM.ScoreChanged()
eq(LM.Score("Both-Realm"), nil, "the score turned off: none")
eq(LM.Score("Both-Realm", "all"), nil, "in any scope")
CRT.db.lootmaster.score.show = true
LM.ScoreChanged()

-- 6. The scores are kept per scope: switching teams doesn't work them out again
do
  local real, calls = Late.Nights, {}
  Late.Nights = function(self, scope) calls[scope or "nil"] = (calls[scope or "nil"] or 0) + 1 return real(self, scope) end
  LM.ScoreChanged()
  LM.ScoreList("Main Team") LM.ScoreList("Main Team") LM.Score("Both-Realm", "Main Team")
  eq(calls["Main Team"], 1, "a scope's scores are worked out once")
  LM.ScoreList("Alt Guild")
  LM.ScoreList("Main Team")
  eq(calls["Alt Guild"], 1, "another scope's once too")
  eq(calls["Main Team"], 1, "and switching back reads the kept scores")
  LM.Score("Both-Realm")
  eq(calls["Main Team"], 1, "a live session (tonight's team) shares them")
  changed()
  LM.ScoreList("Main Team")
  eq(calls["Main Team"], 2, "a Late Tracker change works them out again")
  LM.ScoreList("Alt Guild")
  eq(calls["Alt Guild"], 2, "every scope's")
  -- a team removed from the list: its nights read as Before teams, at once
  CRT.db.team.list = { "Main Team", "Third" }
  eq(LM.Score("Alt-Realm", "team"), 93, "a removed team's nights move to Before teams")
  eq(LM.Score("Alt-Realm", "Alt Guild"), nil, "and leave the removed team")
  CRT.db.team.list = { "Main Team", "Alt Guild", "Third" }
  eq(LM.Score("Alt-Realm", "Alt Guild"), 93, "back on the list: its own again")
  Late.Nights = real
end

-- 7. A new night is picked up per team
night(0, true, "Alt Guild", { { "Both-Realm" } })
changed()
eq(LM.Score("Both-Realm", "Alt Guild"), 85, "a new Alt Guild no-show")
eq(LM.Score("Both-Realm", "Main Team"), 85, "Main Team's score unchanged")
eq(LM.Score("Both-Realm", "all"), 63, "All adds it up: 15 + 7 + 15")

-- 8. Only one scope with nights: no filter, All in use
do
  for i = #history, 1, -1 do history[i] = nil end
  night(0, true, "Main Team", { { "Both-Realm" } })
  night(0, false, "Pug", { { "Both-Realm" } })
  changed()
  local scope, _, shown = LM.ScoreFilter("Main Team")
  eq(shown, false, "one team's nights only: no Team filter")
  eq(scope, "all", "and All in use")
  eq(LM.Score("Both-Realm"), 85, "the live score: that team's nights")
end
print(string.format("%d passed, %d failed", passes, fails))
if fails > 0 then error("failures") end
`;
const dir = process.argv[2];
if (lauxlib.luaL_loadstring(L, to_luastring(harness)) !== lua.LUA_OK) { console.error(lua.lua_tojsstring(L, -1)); process.exit(1); }
const files = ['CRT_Core/Team.lua', 'CRT_Core/TeamList.lua', 'CRT_Core/TeamFilter.lua', 'CRT_Modules/SeasonStats/Data.lua',
  'CRT_Modules/Late/Data.lua', 'CRT_Modules/LootMaster/Data.lua', 'CRT_Modules/LootMaster/Score.lua'];
for (const f of files) {
  const p = path.join(dir, f);
  lua.lua_pushstring(L, to_luastring(fs.existsSync(p) ? fs.readFileSync(p, 'utf8') : 'error("missing ' + f + '")'));
}
if (lua.lua_pcall(L, files.length, 0, 0) !== lua.LUA_OK) { console.error('LUA ERROR:', lua.lua_tojsstring(L, -1)); process.exit(1); }
