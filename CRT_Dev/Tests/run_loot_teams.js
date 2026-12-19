// Loot History by team and by character (CRT_Modules/Loot/Store.lua, Capture.lua, RCLC.lua, Page.lua; job
// 20261218-loot-history-teams, #1350). With the real team check (CRT_Core/Team.lua, TeamList.lua) and Season Stats'
// scope rules (SeasonStats/Data.lua):
//   - a new record is stamped with the team the boss was pulled with (a later pick doesn't move it), the team now for
//     a boss with no pull seen, false outside a raid group, and the character that recorded it;
//   - the Team filter: All, Before teams (records from before stamps, a team removed since, RCLootCouncil's awards),
//     Pug and each team, one entry per team in any spelling (Team.MatchKey), nothing from outside a raid group;
//   - My characters: every character that recorded loot here, kept through a Compact;
//   - merging a team restamps its loot; saved data only grows (old records are left as they are).
// Usage: node run_loot_teams.js <addon folder>
const fs = require('fs');
const path = require('path');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);
const harness = `
local teamSrc, listSrc, statsSrc, storeSrc, captureSrc, rcSrc, pageSrc, namesSrc = ...
local fails, passes = 0, 0
local function check(ok, what) if ok then passes = passes + 1 else fails = fails + 1 print("FAIL " .. what) end end
local function eq(a, b, what) check(a == b, what .. " (got " .. tostring(a) .. ", want " .. tostring(b) .. ")") end
geterrorhandler = function() return function(e) print("ERROR " .. tostring(e)) fails = fails + 1 end end
issecretvalue = function(v) return v == "SECRET" end
format = string.format
date = os.date
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
local NOW = os.time({ year = 2026, month = 12, day = 18, hour = 20, min = 0, sec = 0 })
time = function(t) if t then return os.time(t) end return NOW end
GetTime = function() return 1000 end
C_Timer = { After = function() end, NewTicker = function() return { Cancel = function() end } end }
LE_PARTY_CATEGORY_INSTANCE = 2
local inRaid = false
IsInRaid = function() return inRaid end
IsInGroup = function(cat) return inRaid and cat ~= LE_PARTY_CATEGORY_INSTANCE end
InCombatLockdown = function() return false end
local me = "Solex"
UnitName = function() return me end
GetNormalizedRealmName = function() return "Silvermoon" end
GetRealmName = function() return "Silvermoon" end
UnitFactionGroup = function() return "Alliance" end
GetRaidRosterInfo = function(i)
  if not inRaid then return nil end
  if i == 1 then return me, 2, 1, 90, "P", "P", "Z", 1 end
end
UnitIsGroupLeader = function(unit) return unit == "raid1" end
local where = { "A Raid", "raid", 16 }
GetInstanceInfo = function() return where[1], where[2], where[3] end
GetNumClasses = function() return 0 end
Item = { CreateFromItemLink = function() return { IsItemEmpty = function() return false end,
  ContinueOnItemLoad = function(_, fn) fn() end, GetItemQuality = function() return 4 end } end }
C_AddOns = { IsAddOnLoaded = function(n) return n == "RCLootCouncil" end }
local loading
local METHODS = {
  RegisterEvent = function(self, e) rawget(self, "events")[e] = true end,
  UnregisterEvent = function(self, e) rawget(self, "events")[e] = nil end,
  SetScript = function(self, n, fn) rawget(self, "scripts")[n] = fn end,
}
local MT = { __index = function(_, k) return METHODS[k] or function() end end }
local frames = {}
CreateFrame = function() local f = setmetatable({ scripts = {}, events = {}, file = loading }, MT) frames[#frames + 1] = f return f end
-- an event to every frame of a file that listens for it
local function fire(file, event, ...)
  for _, f in ipairs(frames) do
    if f.file == file and f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
  end
end
CRTDBChar = {}
CRTLootDB = {}
local CRT = { db = { team = { list = { "Chaos Born", "Night Crew" }, popup = {} },
  seasonStats = { filled = true, scoped = true, bosses = {} },
  loot = { minQuality = 4, keepMonths = 0, rcEnrich = true } } }
function CRT:Print() end
CRT.Groups = { OnChange = function() end, Active = function() end }
local function run(src, file) loading = file assert(load(src, file))("CowfeeRaidTools", CRT) loading = nil end
run(namesSrc, "Names") run(teamSrc, "Team") run(listSrc, "TeamList") run(statsSrc, "Stats") run(storeSrc, "Store") run(captureSrc, "Capture")
local Team, Stats, Loot = CRT.Team, CRT.SeasonStats, CRT.Loot
local R = Loot.R
fire("Store", "ADDON_LOADED", "CowfeeRaidTools")

-- 1. Saved data from before: a record with no stamps loads as it was ---------------------------------------------------
eq(R.TEAM, 11, "the team stamp is a new field after the old ones")
eq(R.BY, 12, "and the recording character after it")
local old = Loot:Add({ time = NOW - 40 * 86400, encounterID = 3001, instance = "A Raid", difficultyID = 16, player = "Oldie-Silvermoon", itemString = "item:1001" })
eq(old[R.TEAM], nil, "a record with no team given has none (Before teams)")
eq(old[R.BY], nil, "and no recording character")
local t, n = Loot.TeamOf(old)
check(t == nil and n == nil, "TeamOf reads it as from before teams")
check(Loot.InTeam(Stats.TEAM, t, n), "in Before teams")
check(not Loot.InTeam("Chaos Born", t, n), "not in a team")
check(not Loot.InTeam(Stats.PUG, t, n), "not in Pug")
check(Loot.InTeam("", t, n), "in All")

-- 2. Stamping: the team the boss was pulled with ------------------------------------------------------------------------
local function link(id) return "|cffa335ee|Hitem:" .. id .. "::::::::90:102|h[Item " .. id .. "]|h|r" end
local function newest() local r Loot:Each(function(rec) if not r then r = rec end end) return r end
inRaid = true
Team.HandleEvent("GROUP_ROSTER_UPDATE")
check(Team:SetTonight("Chaos Born"), "tonight: Chaos Born")
Team.HandleEvent("ENCOUNTER_START", 3002)
check(Team:SetTonight("Pug"), "then Pug picked before the loot")
fire("Capture", "ENCOUNTER_LOOT_RECEIVED", 3002, 2001, link(2001), 1, "Halo", "PALADIN")
local r1 = newest()
eq(r1 and r1[R.ENC], 3002, "the item is recorded")
eq(r1 and r1[R.TEAM], "Chaos Born", "stamped with the team the boss was pulled with, not the pick since")
eq(r1 and Loot:Name("players", r1[R.BY]), "Solex-Silvermoon", "stamped with the recording character, Name-Realm")
t, n = Loot.TeamOf(r1)
check(t == true and n == "Chaos Born", "TeamOf: a team raid of Chaos Born")
-- a boss with no pull seen (a /reload after the kill): the team now
fire("Capture", "ENCOUNTER_LOOT_RECEIVED", 3003, 2002, link(2002), 1, "Halo", "PALADIN")
local r2 = newest()
eq(r2 and r2[R.TEAM], "Pug", "no pull seen: the team now (Pug)")
t, n = Loot.TeamOf(r2)
check(t == false and n == "Pug", "TeamOf: Pug is not a team raid")
check(Loot.InTeam(Stats.PUG, t, n), "Pug's loot in Pug")
check(not Loot.InTeam("Chaos Born", t, n), "and not in a team")
-- a roll result: LOOT_HISTORY_UPDATE_DROP adds its record stamped the same way
Team:SetTonight("Night Crew")
C_LootHistory = { GetSortedDropsForEncounter = function() return { { lootListID = 9, itemHyperlink = link(2003),
  winner = { playerName = "Arrowyn", playerClass = "HUNTER" }, rollInfos = {} } } end }
fire("Capture", "LOOT_HISTORY_UPDATE_DROP", 3004, 9)
local r3 = newest()
eq(r3 and r3[R.LIST], 9, "a roll's record")
eq(r3 and r3[R.TEAM], "Night Crew", "a roll's record is stamped too")
eq(r3 and Loot:Name("players", r3[R.BY]), "Solex-Silvermoon", "with the recording character")
-- outside a raid group (a dungeon with Dungeons ticked): no team
inRaid = false
Team.HandleEvent("GROUP_ROSTER_UPDATE")
CRT.db.loot.dungeons = true
where = { "A Dungeon", "party", 23 }
fire("Capture", "ENCOUNTER_LOOT_RECEIVED", 3005, 2004, link(2004), 1, "Solex", "PRIEST")
local r4 = newest()
eq(r4 and r4[R.ENC], 3005, "the dungeon item is recorded")
eq(r4 and r4[R.TEAM], false, "outside a raid group: stamped no team (false)")
t, n = Loot.TeamOf(r4)
check(t == false and n == nil, "TeamOf: no team")
check(Loot.InTeam("", t, n), "in All")
check(not Loot.InTeam(Stats.TEAM, t, n) and not Loot.InTeam(Stats.PUG, t, n) and not Loot.InTeam("Chaos Born", t, n), "in no team, not Before teams, not Pug")
-- an alt on the same account records the next
me = "Altoholic"
fire("Capture", "ENCOUNTER_LOOT_RECEIVED", 3006, 2005, link(2005), 1, "Altoholic", "MAGE")
eq(Loot:Name("players", newest()[R.BY]), "Altoholic-Silvermoon", "the alt stamps itself")
me = "Solex"
-- a secret name is never stamped
me = "SECRET"
local _, by = Loot:Stamp(3006)
eq(by, nil, "a secret name: no recording character")
me = "Solex"

-- 3. The Team filter's entries ------------------------------------------------------------------------------------------
local function stamps(list) local out = {} for _, rec in ipairs(list) do local a, b = Loot.TeamOf(rec) out[#out + 1] = { a, b } end return out end
local function keys(opts) local out = {} for _, o in ipairs(opts) do out[#out + 1] = o.key .. "=" .. o.label end return table.concat(out, "|") end
eq(keys(Loot.TeamChoices(stamps({ r1, r2, r3, r4 }), "")), "Pug=Pug|Chaos Born=Chaos Born|Night Crew=Night Crew", "each team with loot, in the list's order; nothing for outside a raid group")
eq(keys(Loot.TeamChoices(stamps({ old, r1 }), "")), "team=Before teams|Chaos Born=Chaos Born", "Before teams only while a record reads as it")
eq(keys(Loot.TeamChoices(stamps({ r1 }), "Night Crew")), "Chaos Born=Chaos Born|Night Crew=Night Crew", "the picked team stays listed with none")
eq(keys(Loot.TeamChoices({ { nil, nil } }, "")), "team=Before teams", "an RCLootCouncil award (no stamp) is Before teams")
-- MatchKey spelling: a stamp "ChaosBorn" (a push of another spelling) is Chaos Born
local spelled = Loot:Add({ time = NOW, encounterID = 3002, player = "Halo-Silvermoon", itemString = "item:2006", team = "chaos-born", by = "Solex-Silvermoon" })
t, n = Loot.TeamOf(spelled)
check(t == true and Loot.InTeam("Chaos Born", t, n), "a stamp in another spelling is in its team (Team.MatchKey)")
eq(keys(Loot.TeamChoices(stamps({ r1, spelled }), "")), "Chaos Born=Chaos Born", "and listed once")
-- a removed team's loot reads as Before teams
local gone = Loot:Add({ time = NOW, encounterID = 3002, player = "Halo-Silvermoon", itemString = "item:2007", team = "Old Guild", by = "Solex-Silvermoon" })
t, n = Loot.TeamOf(gone)
check(t == true and Loot.InTeam(Stats.TEAM, t, n), "a team no longer listed: Before teams")
check(Loot.TeamScopeValid("Chaos Born") and Loot.TeamScopeValid(Stats.TEAM) and Loot.TeamScopeValid(""), "All, Before teams and a listed team are valid picks")
check(not Loot.TeamScopeValid("Old Guild"), "a removed team is no longer a valid pick (the page goes back to All)")

-- 4. RCLootCouncil's awards (imports) have no team ----------------------------------------------------------------------
run(rcSrc, "RCLC")
RCLootCouncilLootDB = { factionrealm = { ["Alliance - Silvermoon"] = { ["Quickstab-Silvermoon"] = { {
  lootWon = link(9999), date = "2026/10/06", time = "20:16:00", response = "Need", responseID = 1, class = "ROGUE", boss = "Boss" } } } } }
CRT.LootRCLC:Scan()
local award = CRT.LootRCLC.unmatched[1]
check(award ~= nil, "an award CRT never recorded is listed on its own")
t, n = Loot.TeamOf(nil)
check(Loot.InTeam(Stats.TEAM, t, n) and not Loot.InTeam("Chaos Born", t, n), "an award counts as Before teams")

-- 5. My characters -----------------------------------------------------------------------------------------------------
eq(table.concat(Loot:Characters(), ","), "Altoholic-Silvermoon,Solex-Silvermoon", "every character that recorded loot, sorted")
-- a big delete drops the old record and its winner's name, renumbering the players; the stamps keep their names
Loot:DeleteBefore(Loot.MonthOf(NOW - 10 * 86400))
eq(Loot:Name("players", r1[R.BY]), "Solex-Silvermoon", "after a Compact the recording character still reads right")
eq(Loot:Name("players", r1[R.PLAYER]), "Halo-Silvermoon", "and the winner too")
eq(table.concat(Loot:Characters(), ","), "Altoholic-Silvermoon,Solex-Silvermoon", "My characters kept through it")
local names = {}
for _, nm in ipairs(CRTLootDB.players) do names[nm] = (names[nm] or 0) + 1 end
eq(names["Oldie-Silvermoon"], nil, "a name no record uses is dropped")
eq(names["Solex-Silvermoon"], 1, "a name used as winner and recorder is kept once")

-- 6. Merging a team restamps its loot ----------------------------------------------------------------------------------
local sum = Team:Merge("Night Crew", "Chaos Born")
check(type(sum) == "table", "merged")
eq(sum and sum.lootItems, 1, "the summary counts the loot restamped")
eq(r3[R.TEAM], "Chaos Born", "Night Crew's loot now Chaos Born's")
eq(r2[R.TEAM], "Pug", "Pug's untouched")
eq(r4[R.TEAM], false, "outside a raid group untouched")

-- 7. The page uses them ------------------------------------------------------------------------------------------------
check(pageSrc:find("Loot.InTeam(filters.team", 1, true) ~= nil, "the History filter checks the team scope")
check(pageSrc:find("Loot.TeamChoices(", 1, true) ~= nil, "the Team dropdown's entries come from the stamps")
check(pageSrc:find('filterDropdown(f, TEXT.team', 1, true) ~= nil, "a Team dropdown on the History tab (UI.Dropdown)")
check(pageSrc:find("mine = \\"My characters\\"", 1, true) ~= nil, "My characters in the page's TEXT")
check(pageSrc:find("Loot:Characters()", 1, true) ~= nil, "My characters from the recording characters")
check(pageSrc:find("CRT.ShortName(name)", 1, true) ~= nil and pageSrc:find("CRT.ShortName(f.by)", 1, true) ~= nil, "My characters and Recorded by without realms (CRT.ShortName, never Ambiguate, which can keep one)")

-- 8. The page, built: pick a team and My characters, count the rows shown ----------------------------------------------
Loot:Add({ time = NOW, encounterID = 3002, player = "Solex-Silvermoon", itemString = "item:2008", team = "Chaos Born", by = "Solex-Silvermoon" })
Loot:Add({ time = NOW, encounterID = 3007, player = "Farwalker-Stormrage", itemString = "item:2009", team = false, by = "Farwalker-Stormrage" })
local thing
thing = setmetatable({}, {
  __index = function(_, k) if type(k) == "string" then return thing end return nil end,
  __newindex = function() end, __call = function() return thing end,
  __add = function() return 0 end, __sub = function() return 0 end, __mul = function() return 0 end, __div = function() return 0 end,
  __unm = function() return 0 end, __len = function() return 0 end, __lt = function() return false end, __le = function() return false end,
  __concat = function(a, b) return (a == thing and "" or tostring(a)) .. (b == thing and "" or tostring(b)) end,
})
local function obj(t) return setmetatable(t, { __index = function(_, k) if type(k) == "string" then return thing end return nil end }) end
local dropdowns, providers, build = {}, {}, nil
CRT.UI = obj({ PAGE_W = 1026,
  Dropdown = function(_, label, opts) local row = obj({ Label = thing, opts = opts }) dropdowns[label] = row return row end,
  RegisterPage = function(_, key, _, fn) if key == "loot" then build = fn end end,
  OnFonts = function() end,
})
CreateFrame = function() return thing end
CreateDataProvider = function(list) providers[#providers + 1] = list return thing end
CreateScrollBoxListLinearView = function() return thing end
ScrollUtil, C_Item, GameTooltip = thing, thing, thing
Ambiguate = function(name) return name end -- the game's keeps another realm's name; the page must not need it for My characters
GetClassInfo = function() return nil end
GetDifficultyInfo = function() return nil end
run(pageSrc, "Page")
check(build ~= nil, "the page registers")
build(thing)
-- the History list is the provider before the Summary's in each rebuild
local function shown() return #providers[#providers - 1] end
local function pick(label, key) dropdowns[label].opts.set(key) return shown() end
local function opts(label) local out = {} for _, o in ipairs(dropdowns[label].opts.options()) do out[#out + 1] = o end return out end
eq(shown(), 10, "All: every record and the RCLootCouncil award")
eq(keys(opts("Team")), "=All|team=Before teams|Pug=Pug|Chaos Born=Chaos Born", "the Team dropdown: All, Before teams, Pug, Chaos Born (Night Crew merged)")
eq(pick("Team", "Chaos Born"), 4, "Team Chaos Born: its loot, the look-alike spelling's too")
eq(pick("Team", "team"), 2, "Before teams: the removed team's item and the award")
eq(pick("Team", "Pug"), 1, "Pug: Pug's item")
pick("Team", "")
local mineOpt
for _, o in ipairs(opts("Player")) do if o.key == "~mine~" then mineOpt = o end end
check(mineOpt ~= nil and mineOpt.label == "My characters", "Player: My characters is offered")
eq(mineOpt and mineOpt.tooltip, "Items your own characters got: Altoholic, Farwalker, Solex.", "its tooltip names them without realms")
eq(pick("Player", "~mine~"), 4, "My characters: what Solex, the alt and the other-realm alt got")
eq(pick("Team", "Chaos Born"), 1, "My characters in Chaos Born")
pick("Player", "") pick("Team", "")
eq(shown(), 10, "back to All")

print(string.format("%d passed, %d failed", passes, fails))
if fails > 0 then error("failures") end
`;
const dir = process.argv[2];
if (lauxlib.luaL_loadstring(L, to_luastring(harness)) !== lua.LUA_OK) { console.error(lua.lua_tojsstring(L, -1)); process.exit(1); }
const files = ['CRT_Core/Team.lua', 'CRT_Core/TeamList.lua', 'CRT_Modules/SeasonStats/Data.lua', 'CRT_Modules/Loot/Store.lua',
  'CRT_Modules/Loot/Capture.lua', 'CRT_Modules/Loot/RCLC.lua', 'CRT_Modules/Loot/Page.lua', 'CRT_Core/Names.lua'];
for (const f of files) {
  const p = path.join(dir, f);
  lua.lua_pushstring(L, to_luastring(fs.existsSync(p) ? fs.readFileSync(p, 'utf8') : 'error("missing ' + f + '")'));
}
if (lua.lua_pcall(L, files.length, 0, 0) !== lua.LUA_OK) { console.error('LUA ERROR:', lua.lua_tojsstring(L, -1)); process.exit(1); }
