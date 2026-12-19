// The Team filter (CRT_Core/TeamFilter.lua) and the records it splits: the Late Tracker's nights (Late:Nights,
// Late:Totals, Late:TeamFilter) and the Timeline's saved pulls (Timeline:SavePull stamps each with its team and the
// recording character, numbers and trims per team; Timeline:Pulls and Timeline:TeamFilter filter them; a team merge
// restamps them). Loads the real Team.lua, TeamList.lua, TeamFilter.lua, Season Stats' Data.lua (the one InScope
// rule), Late/Data.lua and Timeline/Data.lua into one CRT. Tattlebot's filter is in run_tattle.js, the pages' in
// run_latepage.js, run_tattle.js and run_timeline_page.js.
// Usage: node run_team_filters.js <addon folder>
const fs = require('fs');
const path = require('path');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);
const harness = `
local teamSrc, listSrc, filterSrc, statsSrc, lateSrc, timelineSrc = ...
local fails, passes = 0, 0
local function check(ok, what) if ok then passes = passes + 1 else fails = fails + 1 print("FAIL " .. what) end end
local function eq(a, b, what) check(a == b, what .. " (got " .. tostring(a) .. ", want " .. tostring(b) .. ")") end
geterrorhandler = function() return function(e) print("ERROR " .. tostring(e)) fails = fails + 1 end end
issecretvalue = function(v) return v == "SECRET" end
format = string.format
date = os.date
local NOW = os.time({ year = 2026, month = 12, day = 18, hour = 20, min = 0, sec = 0 })
time = function(t) if t then return os.time(t) end return NOW end
GetTime = function() return 1000 end
C_Timer = { After = function() end, NewTicker = function() return { Cancel = function() end } end }
local function mock() return setmetatable({}, { __index = function() return function() end end }) end
CreateFrame = function() return mock() end
IsInGroup = function() return false end
IsInRaid = function() return false end
local playerName, playerRealm = "Moo", "Area 52"
UnitFullName = function(u) if u == "player" then return playerName, playerRealm end end
GetNormalizedRealmName = function() return "Area52" end

CRTDBChar = { team = { tonight = "Main Team" } }
local CRT = { db = {
  team = { list = { "Main Team", "Alt Guild" } },
  late = { days = {}, hour = 20, minute = 0, grace = 0, history = {}, nextId = 1, lastAuto = "" },
  timeline = { record = true, minPull = 15, keep = 10, bosses = {}, rows = {}, nextId = 1 },
  seasonStats = { bosses = {} },
} }
function CRT:Print() end
CRT.Groups = { OnChange = function() end }
CRT.defaults = { timeline = { keep = 10 } } -- CRT_Core/Core.lua's default, read by Timeline.KEEP
assert(load(teamSrc, "CRT_Core/Team.lua"))("CowfeeRaidTools", CRT)
assert(load(listSrc, "CRT_Core/TeamList.lua"))("CowfeeRaidTools", CRT)
assert(load(filterSrc, "CRT_Core/TeamFilter.lua"))("CowfeeRaidTools", CRT)
local Team = CRT.Team

-- 1. Without Season Stats' rule loaded, only All holds anything (never in the game: Season Stats always loads)
eq(Team.InFilter("all", true, "Main Team"), true, "no rule loaded: All holds every record")
eq(Team.InFilter("Main Team", true, "Main Team"), false, "and a team's scope nothing")
assert(load(statsSrc, "SeasonStats/Data.lua"))("CowfeeRaidTools", CRT)
local Stats = CRT.SeasonStats

-- 2. The rule is Season Stats' own: the same answer for every stamp and scope
do
  local stamps = { { nil, nil }, { true, nil }, { true, "Main Team" }, { true, "main-team" }, { true, "Gone Team" },
    { false, "Pug" }, { false, nil }, { true, "Alt Guild" }, { false, "pug" } }
  local same = true
  for _, scope in ipairs({ "all", "team", "Pug", "Main Team", "Alt Guild" }) do
    for _, st in ipairs(stamps) do
      if Team.InFilter(scope, st[1], st[2]) ~= (Stats.InScope(scope, st[1], st[2]) and true or false) then same = false end
    end
  end
  check(same, "Team.InFilter is Stats.InScope for every stamp and scope")
  eq(Team.FilterKeyOf(nil, nil), "team", "a record from before teams: Before teams")
  eq(Team.FilterKeyOf(true, "Gone Team"), "team", "a team removed since: Before teams")
  eq(Team.FilterKeyOf(true, "MAIN  team"), "Main Team", "a name in another spelling and case: that team (Team.MatchKey)")
  eq(Team.FilterKeyOf(false, "Pug"), "Pug", "a Pug record: Pug")
  eq(Team.FilterKeyOf(false, nil), nil, "not a team raid, no name (outside a raid group): All only")
end

-- 3. The entries, whether it shows, and the pick
do
  local recs = { { team = true, teamName = "Alt Guild" }, { team = false, teamName = "Pug" } }
  local function keys(list) local out = {} for _, o in ipairs(list) do out[#out + 1] = o.key .. "=" .. o.label end return table.concat(out, ", ") end
  eq(keys(Team:FilterOptions(recs)), "all=All, Pug=Pug, Alt Guild=Alt Guild", "All, then each team with a record in list order; no Before teams without one")
  recs[#recs + 1] = {} -- from before teams
  eq(keys(Team:FilterOptions(recs)), "all=All, team=Before teams, Pug=Pug, Alt Guild=Alt Guild", "Before teams while a record reads as it")
  eq(Team:FilterUseful(recs), true, "records of two scopes: it shows")
  eq(Team:FilterUseful({ { team = true, teamName = "Alt Guild" }, { team = true, teamName = "alt guild" } }), false, "one team in two spellings: nothing to split")
  eq(Team:FilterPick(nil, recs), "all", "none picked, tonight's team (Main Team) has none: All")
  recs[#recs + 1] = { team = true, teamName = "Main Team" }
  eq(Team:FilterPick(nil, recs), "Main Team", "none picked: tonight's team while it has records")
  eq(Team:FilterPick("altguild", recs), "Alt Guild", "a pick in any spelling reads as the team")
  eq(Team:FilterPick("team", recs), "team", "Before teams can be picked")
  eq(Team:FilterPick("all", recs), "all", "All can be picked")
  eq(Team:FilterPick("Nobody", recs), "Main Team", "a pick that isn't offered falls back to tonight's team")
  eq(Team:FilterPick("Alt Guild", { { team = true, teamName = "Alt Guild" } }), "all", "nothing to split: All, whatever is picked")
end

-- 4. The Late Tracker's nights by team
assert(load(lateSrc, "Late/Data.lua"))("CowfeeRaidTools", CRT)
local Late = CRT.Late
do
  local function night(id, team, name, players) return { id = id, startedAt = NOW - id * 86400, endedAt = NOW - id * 86400 + 3600, grace = 0, team = team, teamName = name, players = players } end
  local late = function(key) return { key = key, joinedAt = NOW + 999999 } end
  local onTime = function(key) return { key = key, joinedAt = NOW - 10 * 86400 } end
  CRT.db.late.history = {
    night(9, nil, nil, { late("Old-Realm") }),                           -- before team raids
    night(8, true, "Main Team", { late("Main-Realm"), onTime("Both-Realm") }),
    night(7, true, "main team", { late("Main-Realm") }),                 -- typed with other case
    night(6, true, "Alt Guild", { late("Both-Realm"), onTime("Alt-Realm") }),
    night(5, false, "Pug", { late("Pugger-Realm") }),
    night(4, false, nil, { late("Solo-Realm") }),                        -- outside a raid group
  }
  local function ids(list) local out = {} for _, n in ipairs(list) do out[#out + 1] = n.id end return table.concat(out, ",") end
  eq(ids(Late:Nights("Main Team")), "8,7", "a team's nights, spelled as saved or not")
  eq(ids(Late:Nights("Alt Guild")), "6", "another team's nights apart")
  eq(ids(Late:Nights("Pug")), "5", "Pug: the Pug nights")
  eq(ids(Late:Nights("team")), "9", "Before teams: the night from before team raids")
  eq(ids(Late:Nights("all")), "9,8,7,6,5,4", "All: every night, the one outside a raid group too")
  local function totals(scope) local out = {} for _, t in ipairs(Late:Totals(scope)) do out[t.key] = t end return out end
  local main = totals("Main Team")
  check(main["Main-Realm"] and main["Main-Realm"].late == 2 and main["Main-Realm"].nights == 2, "the totals add up only that team's nights")
  check(main["Both-Realm"] and main["Both-Realm"].late == 0 and main["Both-Realm"].nights == 1, "a raider in two teams is counted per team (main)")
  local alt = totals("Alt Guild")
  check(alt["Both-Realm"] and alt["Both-Realm"].late == 1 and alt["Both-Realm"].nights == 1 and not alt["Main-Realm"], "and per team (alt)")
  local scope, options, shown = Late:TeamFilter()
  eq(scope, "Main Team", "History's Team filter: tonight's team by default")
  eq(#options, 5, "All, Before teams, Pug, Main Team, Alt Guild")
  eq(shown, true, "and it shows")
end

-- 5. The Timeline's saved pulls: stamped, numbered and trimmed per team
assert(load(timelineSrc, "Timeline/Data.lua"))("CowfeeRaidTools", CRT)
local T = CRT.Timeline
do
  local atPull = { team = true, name = "Main Team" } -- the team check's snapshot at each pull's start
  local asked
  Team.PullIsTeam = function(_, enc, at) asked = { enc = enc, at = at } return atPull.team end
  Team.PullTeam = function() return atPull.name end
  local function save(enc, diff, at)
    local id = T:SavePull({ encounterID = enc, name = "Boss", difficultyID = diff, startedAt = at, length = 90, casts = {}, deaths = {} })
    return T:Pull(enc, id)
  end
  local p1 = save(7001, 16, NOW)
  eq(asked and asked.enc, 7001, "the team is asked for the pull's boss")
  eq(asked and asked.at, NOW, "and its start (the snapshot at ENCOUNTER_START)")
  eq(p1.team, true, "a pull is stamped a team raid")
  eq(p1.teamName, "Main Team", "with its team's name")
  eq(p1.recordedBy, "Moo-Area 52", "and the character that recorded it, Name-Realm")
  eq(T.KEEP, CRT.defaults.timeline.keep, "Timeline.KEEP is Core.lua's default, the one place the number is written")
  -- 12 Main Team pulls, then an alt's 3 Alt Guild pulls on the same boss and difficulty
  for i = 2, 12 do save(7001, 16, NOW + i) end
  eq(#T:Pulls(7001, "mythic"), 10, "Main Team: the newest 10 kept")
  atPull.name = "Alt Guild"
  playerName = "Altie"
  local a1 = save(7001, 16, NOW + 100)
  save(7001, 16, NOW + 101) save(7001, 16, NOW + 102)
  eq(#T:Pulls(7001, "mythic"), 13, "the alt's pulls push none of the main's out")
  eq(#T:Pulls(7001, "mythic", nil, "Main Team"), 10, "Main Team still has 10")
  eq(#T:Pulls(7001, "mythic", nil, "Alt Guild"), 3, "Alt Guild has 3")
  eq(a1.number, 1, "pull numbers count per team: the alt's first pull is Pull 1")
  eq(T:Pulls(7001, "mythic", nil, "Main Team")[1].number, 12, "the main's newest is still Pull 12")
  eq(a1.recordedBy, "Altie-Area 52", "the alt's pull is recorded by the alt")
  eq(T:PullCount(7001, "mythic"), 15, "the boss's counter still counts every pull")
  -- a team's name in another spelling counts and trims with that team
  atPull.name = "main-TEAM"
  local m13 = save(7001, 16, NOW + 200)
  eq(m13.number, 13, "a name in another spelling numbers on with the team")
  eq(#T:Pulls(7001, "mythic", nil, "Main Team"), 10, "and trims within it")
  eq(#T:Pulls(7001, "mythic", nil, "Alt Guild"), 3, "never the other team's")
  -- an old pull with no stamp: Before teams, kept and never trimmed by another team's pulls
  local boss = CRT.db.timeline.bosses[7001]
  table.insert(boss.pulls, 1, { id = 900, number = 4, difficultyID = 16, startedAt = NOW - 999, casts = {}, deaths = {} })
  atPull.name = "Main Team"
  save(7001, 16, NOW + 300)
  check(T:Pull(7001, 900) ~= nil, "an old pull is kept when another team's pull is trimmed")
  eq(#T:Pulls(7001, "mythic", nil, "team"), 1, "and listed under Before teams")
  eq(T:Pull(7001, 900).number, 4, "with its number as it was")
  -- Pug and outside a raid group
  atPull.team, atPull.name = false, "Pug"
  local pug = save(7001, 16, NOW + 400)
  eq(pug.team, false, "a Pug pull is stamped not a team raid")
  eq(pug.number, 1, "and numbered on its own")
  atPull.team, atPull.name = false, nil
  local solo = save(7001, 16, NOW + 401)
  eq(solo.teamName, nil, "a pull outside a raid group has no team's name")
  eq(#T:Pulls(7001, "mythic"), 16, "All: every pull")
  -- the filter's entries for the boss
  local scope, options, shown = T:TeamFilter(7001, "mythic", nil, nil)
  local labels = {} for _, o in ipairs(options) do labels[#labels + 1] = o.label end
  eq(table.concat(labels, ", "), "All, Before teams, Pug, Main Team, Alt Guild", "the Recent pulls filter's entries")
  eq(scope, "Main Team", "tonight's team by default")
  eq(shown, true, "and it shows")
  eq((T:TeamFilter(7001, "nh", nil, nil)), "all", "a difficulty with no pulls: All")
  -- a stamp a pull already has is kept (never asked again)
  asked = nil
  local given = T:SavePull({ encounterID = 7002, name = "B2", difficultyID = 16, startedAt = NOW, team = true, teamName = "Alt Guild", casts = {}, deaths = {} })
  eq(asked, nil, "a pull with a stamp keeps it")
  eq(T:Pull(7002, given).teamName, "Alt Guild", "as given")
  -- a secret name is never stored
  playerName = "SECRET"
  atPull.team, atPull.name = true, "Main Team"
  local sec = save(7003, 16, NOW)
  eq(sec.recordedBy, nil, "a secret name: no recordedBy")
  playerName = "Moo"
  -- a team check that fails: the pull is saved unstamped and numbered as before
  Team.PullIsTeam = function() error("broken") end
  local plain = save(7003, 16, NOW + 1)
  eq(plain.team, nil, "a failing check leaves no stamp")
  eq(plain.number, 2, "and the pull is numbered by the boss's counter, as before")
  -- pull numbers after the update (Alex, 2026-12-18): the first team stamped on a boss and group carries on from the
  -- pulls numbered before teams; a second team starts at 1
  Team.PullIsTeam = function() return atPull.team end
  atPull.team, atPull.name = true, "Main Team"
  CRT.db.timeline.bosses[7004] = { name = "Old Boss", pulls = { { id = 990, number = 37, difficultyID = 16, startedAt = NOW - 99, casts = {}, deaths = {} } }, counts = { mythic = 37, nh = 5 } }
  local c1 = save(7004, 16, NOW)
  eq(c1.number, 38, "the first team's first pull on a boss with 37 pulls is Pull 38")
  eq(save(7004, 16, NOW + 1).number, 39, "and it counts on from there")
  atPull.name = "Alt Guild"
  eq(save(7004, 16, NOW + 2).number, 1, "a second team starts at Pull 1")
  eq(save(7004, 15, NOW + 3).number, 6, "the other difficulty group carries on from its own count, first team there")
  atPull.name = "Main Team"
  eq(save(7004, 15, NOW + 4).number, 1, "and a second team there starts at 1")
  eq(save(7004, 16, NOW + 5).number, 40, "the first team keeps counting on")
  -- merging a team restamps its pulls (Team:Merge's owners)
  local summary = Team:Merge("Alt Guild", "Main Team")
  check(summary and summary.timelinePulls == 6, "a merge restamps the merged team's pulls: " .. tostring(summary and summary.timelinePulls))
  eq(#T:Pulls(7001, "mythic", nil, "Main Team"), 13, "they list under the team merged into")
end

print(string.format("%d passed, %d failed", passes, fails))
if fails > 0 then error("failures") end
`;
if (lauxlib.luaL_loadstring(L, to_luastring(harness)) !== lua.LUA_OK) { console.error(lua.lua_tojsstring(L, -1)); process.exit(1); }
const dir = process.argv[2];
const files = ['CRT_Core/Team.lua', 'CRT_Core/TeamList.lua', 'CRT_Core/TeamFilter.lua', 'CRT_Modules/SeasonStats/Data.lua', 'CRT_Modules/Late/Data.lua', 'CRT_Modules/Timeline/Data.lua'];
for (const f of files) {
  const p = path.join(dir, f);
  lua.lua_pushstring(L, to_luastring(fs.existsSync(p) ? fs.readFileSync(p, 'utf8') : 'error("missing ' + f + '")'));
}
if (lua.lua_pcall(L, files.length, 0, 0) !== lua.LUA_OK) { console.error('LUA ERROR:', lua.lua_tojsstring(L, -1)); process.exit(1); }
