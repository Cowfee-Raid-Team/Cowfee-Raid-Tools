// Season Stats > Your season (CRT_Modules/SeasonStats/RecapData.lua, RecapRecord.lua, RecapPage.lua, and the tabs in
// Page.lua): each character's own season week by week in CRTRecapDB. The week's key from the game's weekly reset (rounded,
// and snapped to a saved week); the item level's first and last reading a week; new gear and its source from each event
// (a raid boss's drop, a keystone chest's loot toast, a Great Vault claim through the hooked ClaimReward, a crafted item
// string, the same item at a higher item level, anything else); swapping back to a worn piece adds nothing; raid kills by
// difficulty (a wipe, a dungeon boss and a secret value left out); keys with the best level (a practice run left out) and
// Dungeon Finder runs; luck from Loot History's records over the group's size, and "-" with the reason without records;
// two characters kept apart; a new week at the reset; the page's tabs (Raid unchanged and first, Your season second and
// built on first open); the cards, the chart's points, lines and bars, the week table's rows and their tooltips; the empty
// state; a theme switch repainting the chart; the saved data's round trip and the .toc's SavedVariables line.
// Usage: node run_season_recap.js <addon folder>
const fs = require('fs');
const path = require('path');
const themeLua = require('./theme_stub');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);
const harness = themeLua(process.argv.slice(2)) + `
local timelineSrc, registrySrc, lateSrc, tattleSrc, lootSrc, dataSrc, recapDataSrc, recapRecordSrc, codeBoxSrc, recapPageSrc, pageSrc, tocSrc, referenceSrc, abilityTipSrc = ...
local fails, passes = 0, 0
local function check(ok, what) if ok then passes = passes + 1 else fails = fails + 1 print("FAIL " .. what) end end
local function eq(a, b, what) check(a == b, what .. " (got " .. tostring(a) .. ", want " .. tostring(b) .. ")") end
local function plain(s) return (tostring(s):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
geterrorhandler = function() return function(e) print("ERROR " .. tostring(e)) fails = fails + 1 end end
issecretvalue = function(v) return v == "SECRET" end
format = string.format
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
date = os.date
local DAY = 86400
local NOW = os.time({ year = 2026, month = 12, day = 18, hour = 20, min = 0, sec = 0 })
local RESET = NOW + 4 * DAY + 11 * 3600 + 17 -- the game's next weekly reset, a few seconds off the minute
time = function(t) if t then return os.time(t) end return NOW - 7 end -- the PC's clock, a little off the server's
GetServerTime = function() return NOW end
local clock = 1000
GetTime = function() return clock end
C_Timer = { After = function(_, fn) fn() end, NewTicker = function() return { Cancel = function() end } end }
C_DateAndTime = { GetSecondsUntilWeeklyReset = function() return RESET - NOW end }
local me = { name = "Cowfee", realm = "Stormrage", class = "MAGE" }
UnitName = function() return me.name end
GetNormalizedRealmName = function() return me.realm end
UnitClass = function() return "Mage", me.class, 8 end
local avg = 600.25
GetAverageItemLevel = function() return 601, avg, 600 end
local inst = { "Raid One", "raid", 15 }
GetInstanceInfo = function() return inst[1], inst[2], inst[3] end
local combat = false
InCombatLockdown = function() return combat end
local completion = { level = 12, practiceRun = false }
C_ChallengeMode = { GetChallengeCompletionInfo = function() return completion end }
local NAMES = { [5001] = "Fang Necklace", [5002] = "Vault Cloak", [5003] = "Smithed Belt", [5004] = "Old Boots", [5005] = "Quest Ring", [5006] = "Key Gloves", [5007] = "Context Bracers" }
C_Item = { GetItemInfoInstant = function(id) return id, "Armor", "Plate", "INVTYPE_HEAD", 9000 + (tonumber(id) or 0) end,
  GetItemInfo = function(s) local id = tonumber(tostring(s):match("item:(%d+)")) return NAMES[id] end, RequestLoadItemDataByID = function() end }
-- items load at once; their quality and level by item ID (epic and the link's level unless set)
local QUALITY, ILVL = { [5010] = 3 }, { [5001] = 610 }
Item = { CreateFromItemLink = function(_, link) local id = tonumber(tostring(link):match("item:(%d+)"))
  return { IsItemEmpty = function() return id == nil end, ContinueOnItemLoad = function(_, fn) fn() end, GetItemQuality = function() return QUALITY[id] or 4 end } end }
C_Item.GetDetailedItemLevelInfo = function(link) return ILVL[tonumber(tostring(link):match("item:(%d+)"))] end
Enum = { CachedRewardType = { Item = 1, Currency = 2 } }
local activities = { { claimID = 7, rewards = { { type = 1, id = 5002, quantity = 1 }, { type = 2, id = 3008, quantity = 50 } } }, { claimID = 8, rewards = { { type = 1, id = 9999 } } } }
C_WeeklyRewards = { GetActivities = function() return activities end, ClaimReward = function() end }
GameTooltip = { SetOwner = function(self, o) self.owner = o self.lines = {} end, SetText = function(self, t) self.lines = { t } end,
  AddLine = function(self, t) self.lines[#self.lines + 1] = t end, Show = function(self) self.shown = true end, Hide = function(self) self.shown = false end,
  ClearAllPoints = function() end, SetPoint = function() end }
local function tipText() return table.concat(GameTooltip.lines or {}, "\\n") end

-- stand-in frames, keeping where they were put
local function mock()
  local o = { shown = true, scripts = {}, events = {}, kids = {} }
  return setmetatable(o, { __index = function(t, k)
    local m = ({
      SetText = function(self, v) self.text = v end,
      GetText = function(self) return self.text end,
      Show = function(self) self.shown = true if self.scripts.OnShow then self.scripts.OnShow(self) end end,
      Hide = function(self) self.shown = false end,
      IsShown = function(self) return self.shown end,
      IsVisible = function(self) return self.shown and (not self.parent or self.parent:IsVisible()) end,
      SetShown = function(self, v) self.shown = v and true or false end,
      SetScript = function(self, name, fn) self.scripts[name] = fn end,
      HookScript = function(self, name, fn) local old = self.scripts[name] self.scripts[name] = function(...) if old then old(...) end fn(...) end end,
      RegisterEvent = function(self, e) self.events[e] = true end,
      SetSize = function(self, w, h) self.w, self.h = w, h end,
      SetWidth = function(self, w) self.w = w end,
      SetHeight = function(self, h) self.h = h end,
      GetWidth = function(self) return self.w or 0 end,
      GetHeight = function(self) return self.h or 0 end,
      SetPoint = function(self, ...) self.point = { ... } end,
      ClearAllPoints = function(self) self.point = nil end,
      SetTextColor = function(self, r, g, b) self.color = { r, g, b } end,
      SetColorTexture = function(self, r, g, b, a) self.colorTex = { r, g, b, a } end,
      CreateTexture = function(self) local x = mock() x.parent = self self.kids[#self.kids + 1] = x return x end,
      CreateLine = function(self) local x = mock() x.parent = self x.isLine = true self.kids[#self.kids + 1] = x return x end,
      SetStartPoint = function(self, _, _, x, y) self.from = { x, y } end,
      SetEndPoint = function(self, _, _, x, y) self.to = { x, y } end,
      CreateFontString = function(self) local x = mock() x.parent = self x.isText = true self.kids[#self.kids + 1] = x return x end,
      GetStringWidth = function(self) return #(self.text or "") * 6 end,
      GetStringHeight = function() return TEXT_H or 12 end,
      GetParent = function(self) return self.parent end,
      GetFrameLevel = function() return 1 end,
    })[k]
    if m then return m end
    if type(k) == "string" and k:match("^%u") then return function() end end
    return nil
  end })
end
local made = {}
CreateFrame = function(_, name, parent) local f = mock() f.parent = parent f.name = name made[#made + 1] = f if parent and parent.kids then parent.kids[#parent.kids + 1] = f end return f end
UIParent = mock()

local helps, pages, dropdowns = {}, {}, {}
local UI = {
  PAGE_W = 1026, PAGE_H = 560, pages = pages,
  RegisterPage = function(_, key, title, build) pages[key] = { title = title, build = build } end,
  SetTabSelected = function(_, b, on) b.selectedTab = on end, SkinScrollBar = function() end, ScrollGutter = function() return 16 end,
  HelpRight = function(target, title, text) if type(text) == "table" then text = CRT_HELP_PLAIN(text) end helps[title] = text local h = mock() h.target = target return h end,
  Dropdown = function(parent, label, opts) local row = CreateFrame("Frame", nil, parent) row.label, row.opts = label, opts row.refresh = function() row.refreshed = (row.refreshed or 0) + 1 end
    dropdowns[#dropdowns + 1] = row return row end,
  SortHeaders = function(parent, cols, opts) local s = { cols = cols, opts = opts } s.refresh = function() end return s end,
  IsModern = function() return true end,
}
local CRT = { UI = UI, db = {
  season = { active = "test-s1", pickedUnder = "test-s2" }, -- Season 1 picked on Start here; Season 2 ships
  ui = {}, loot = { minQuality = 4 },
  timeline = { record = true, minPull = 15, keep = 10, bosses = {}, rows = {}, nextId = 1 },
  late = { days = {}, hour = 20, minute = 0, grace = 0, history = {}, nextId = 1, lastAuto = "" },
  tattle = { enabled = true, raidsOnly = true, avoidable = false, custom = {}, season = "Season 1", history = {}, nextId = 1 },
  seasonStats = { filled = true, bosses = {} },
} }
function CRT:Print() end
CRT.Groups = { OnChange = function() end, ClassColor = function() return 1, 1, 1 end, ReportName = function(k) return k end }
CRT_THEME(CRT, UI)
CRT.Alerts = { running = false, OnChange = function() end, Phases = function() return {} end, PhaseStart = function() end, CustomColors = function() return false end }
-- your gear, as the gear engine hands it out
local worn = {}
local gearListeners = {}
CRT.Gear = { TWO_HAND_LOCS = { INVTYPE_2HWEAPON = true }, EquipLoc = function(p) return p.id == 5011 and "INVTYPE_2HWEAPON" or "INVTYPE_HEAD" end, MineAll = function() local out = {} for _, p in pairs(worn) do out[#out + 1] = p end table.sort(out, function(a, b) return a.slot < b.slot end) return out end,
  OnChange = function(_, fn) gearListeners[#gearListeners + 1] = fn end }
local function wear(slot, id, ilvl, s) worn[slot] = { slot = slot, id = id, ilvl = ilvl, itemString = s or ("item:" .. id) } end
local function gearChanged() for _, fn in ipairs(gearListeners) do fn(1) end end

assert(load(timelineSrc, "Timeline/Data.lua"))("CowfeeRaidTools", CRT)
assert(load(registrySrc, "Registry.lua"))("CowfeeRaidTools", CRT)
local B = CRT.Bosses
B:Season({ key = "test-s1", name = "Test Season 1", order = 1, raids = { { key = "r1", name = "Raid One", bosses = { 9001 } } } })
B:Season({ key = "test-s2", name = "Test Season 2", order = 2, current = true, raids = { { key = "r2", name = "Raid Two", bosses = { 9101 } } } })
B:Register({ encounterID = 9001, name = "Alpha", season = "test-s1" })
B:Register({ encounterID = 9101, name = "Gamma", season = "test-s2" })
assert(load(lateSrc, "Late/Data.lua"))("CowfeeRaidTools", CRT)
CRT.TattleDB = { bosses = {} }
assert(load(tattleSrc, "Tattlebot/Data.lua"))("CowfeeRaidTools", CRT)
assert(load(lootSrc, "Loot/Store.lua"))("CowfeeRaidTools", CRT)
CRTLootDB = {}
CRT.Loot:Migrate()
assert(load(dataSrc, "SeasonStats/Data.lua"))("CowfeeRaidTools", CRT)
assert(load(recapDataSrc, "SeasonStats/RecapData.lua"))("CowfeeRaidTools", CRT)
assert(load(recapRecordSrc, "SeasonStats/RecapRecord.lua"))("CowfeeRaidTools", CRT)
local R = CRT.SeasonRecap
local Rec = R.Record
check(R ~= nil and Rec ~= nil, "CRT.SeasonRecap and its recorder")
local function fire(event, ...) Rec.frame.scripts.OnEvent(Rec.frame, event, ...) end
for _, e in ipairs({ "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_LOGOUT", "ENCOUNTER_END", "ENCOUNTER_LOOT_RECEIVED", "CHALLENGE_MODE_COMPLETED", "SHOW_LOOT_TOAST", "LFG_COMPLETION_REWARD" }) do
  check(Rec.frame.events[e], "the recorder listens to " .. e)
end
fire("ADDON_LOADED", "SomethingElse")
eq(CRTRecapDB, nil, "another addon's load leaves the store alone")
fire("ADDON_LOADED", "CowfeeRaidTools")
check(type(CRTRecapDB) == "table" and CRTRecapDB.version == 2 and type(CRTRecapDB.chars) == "table", "the store is made at load, version 2 (team stamps)")
local ME = "Cowfee-Stormrage"
eq(R.Me(), ME, "your character as Name-Realm")

-- 1. The week's key ------------------------------------------------------------------------------------------------
eq(R.WeekKey(NOW, RESET - NOW, {}), math.floor(RESET / 60 + 0.5) * 60, "the week's end: the reset, rounded to the minute")
eq(R.WeekKey(NOW, RESET - NOW + 100, { [RESET - 17] = {} }), RESET - 17, "a reading within a few minutes of a saved week's end is that week")
eq(R.WeekKey(NOW, RESET - NOW + 3 * DAY, { [RESET - 17] = {} }) ~= RESET - 17, true, "a later reset is another week")
local saveLeft = C_DateAndTime.GetSecondsUntilWeeklyReset
C_DateAndTime.GetSecondsUntilWeeklyReset = function() return "SECRET" end
eq(R:Week(true), nil, "no readable reset: nothing is recorded")
eq(next(CRTRecapDB.chars), nil, "and no character is made for it")
C_DateAndTime.GetSecondsUntilWeeklyReset = saveLeft

-- 2. Item level, first and last ---------------------------------------------------------------------------------------
fire("PLAYER_ENTERING_WORLD")
local w = R:Week()
check(w ~= nil, "entering the world reads this week")
eq(w and w.ilvlStart, 600.25, "the week's first reading")
avg = 603.5
fire("PLAYER_LOGOUT")
eq(w.ilvl, 603.5, "logout reads it again: the week's last")
eq(w.ilvlStart, 600.25, "the first stays")
eq(R:SetIlvl("SECRET"), false, "a secret item level is skipped")
eq(R:SetIlvl(0), false, "a zero item level is skipped")
local char = CRTRecapDB.chars[ME]
eq(char and char.class, "MAGE", "the class kept (UnitClass), for All characters' line colours")
eq(B:Current().key .. "/" .. R.SeasonKey(), "test-s1/test-s2", "recorded under CRT's shipped season, not the one picked on Start here")
check(char and char.seasons["test-s2"] and char.seasons["test-s2"].weeks[math.floor(RESET / 60 + 0.5) * 60] == w, "saved under the current season and the week's end")
combat = true
avg = 604
gearChanged()
eq(w.ilvl, 603.5, "in combat: not read")
combat = false
fire("PLAYER_REGEN_ENABLED")
eq(w.ilvl, 604, "after combat: read")

-- 3. New gear and where it came from ------------------------------------------------------------------------------------
wear(1, 4001, 590) wear(2, 4002, 590) wear(3, 4003, 590) wear(6, 4006, 590) wear(8, 5004, 590) wear(9, 4009, 590) wear(11, 4011, 590) wear(10, 4010, 590)
gearChanged()
eq(#w.items, 0, "the first read only remembers what is worn")
-- a raid boss's drop: the kill, then the loot for you (another player's loot is not yours)
inst = { "Raid Two", "raid", 15 }
fire("ENCOUNTER_START", 9101, "Gamma")
CRT.Loot:SetBoss(9101, "Gamma")
fire("ENCOUNTER_END", 9101, "Gamma", 15, 20, 1)
fire("ENCOUNTER_LOOT_RECEIVED", 9101, 7777, "|cffa335ee|Hitem:7777::::::::|h[x]|h|r", 1, "Someone-Stormrage", "WARRIOR")
fire("ENCOUNTER_LOOT_RECEIVED", 9101, 5001, "|cffa335ee|Hitem:5001::::::::|h[Fang Necklace]|h|r", 1, "Cowfee", "MAGE")
fire("ENCOUNTER_LOOT_RECEIVED", 9101, 5001, "|cffa335ee|Hitem:5001::::::::|h[Fang Necklace]|h|r", 1, "Cowfee", "MAGE")
fire("SHOW_LOOT_TOAST", "item", "|cffa335ee|Hitem:5001::::::::|h[Fang Necklace]|h|r", 1, 0, 2, true, 1, false, false, false)
local recvN, recvE = 0, nil
for _, e in ipairs(CRTRecapDB.chars[ME].recv) do if e.id == 5001 then recvN, recvE = recvN + 1, e end end
eq(recvN, 1, "the loot event and its toast are one received entry")
eq(recvE and (tostring(recvE.from) .. "@" .. tostring(recvE.ilvl)), "Gamma@610", "the one naming the boss, with its item level")
-- a rare from the boss: not a drop Loot History would keep, so not counted (still known as a drop)
fire("ENCOUNTER_LOOT_RECEIVED", 9101, 5010, "|cff0070dd|Hitem:5010::::::::|h[Blue]|h|r", 1, "Cowfee", "MAGE")
check(CRTRecapDB.chars[ME].recv[#CRTRecapDB.chars[ME].recv].id == 5010, "a rare is still remembered as a drop")
eq(w.bossDrops, 1, "your drop counts once (the same item twice in a moment is one drop)")
eq(w.killList[1] and w.killList[1].got, 1, "and for the kill it came from")
eq(w.killList[1] and w.killList[1].size, 20, "the kill keeps the group's size")
wear(2, 5001, 610)
gearChanged()
local last = w.items[#w.items]
eq(#w.items, 1, "a new piece is new gear")
eq(last.source .. "/" .. tostring(last.from), "drop/Gamma", "a boss drop, from the boss")
eq(last.prev .. ">" .. last.ilvl .. " slot " .. last.slot, "590>610 slot 2", "with the item level it replaced")
-- the Great Vault: Blizzard's ClaimReward, hooked
C_WeeklyRewards.ClaimReward(7)
eq(w.vault, 1, "a vault claim counts")
wear(15, 5002, 615) -- a new slot is only remembered
worn[3] = { slot = 3, id = 5002, ilvl = 615, itemString = "item:5002" }
gearChanged()
eq(w.items[#w.items].source, "vault", "the vault's item: Vault")
-- crafted: the crafter's GUID in the item string; or the TradeSkill item context
check(R.IsCrafted("item:5003::::::::80:250::13:2:1:2:0:0:0:0") == true, "item context 13: crafted")
check(R.IsCrafted("item:5003::::::::80:250::0:2:10:11:1:9:5::::Player-1234-0ABCDEF0") == true, "a crafter's GUID after the bonus IDs, modifiers and relics: crafted")
check(R.IsCrafted("item:5003::::::::80:250::0:2:10:11") == false, "neither: not crafted")
check(R.IsCrafted("SECRET") == false and R.IsCrafted(nil) == false, "a secret or nothing: not crafted")
wear(6, 5003, 612, "item:5003::::::::80:250::0:1:10:0::::Player-1234-0ABCDEF0")
gearChanged()
eq(w.items[#w.items].source, "crafted", "a crafted piece: Crafted")
wear(9, 5007, 612, "item:5007::::::::80:250::13")
gearChanged()
eq(w.items[#w.items].source, "crafted", "a TradeSkill context piece: Crafted")
-- an upgrade: the same item at a higher item level
wear(8, 5004, 606)
gearChanged()
eq(w.items[#w.items].source, "upgrade", "the same item higher: Upgrades")
-- anything else
wear(11, 5005, 608)
gearChanged()
eq(w.items[#w.items].source, "other", "a quest ring: Other")
-- a keystone's chest: the loot toast after the key
inst = { "A Dungeon", "party", 8 }
fire("CHALLENGE_MODE_COMPLETED")
fire("SHOW_LOOT_TOAST", "item", "|cffa335ee|Hitem:5006::::::::|h[Key Gloves]|h|r", 1, 0, 2, true, 1, false, false, false)
eq(w.dungeons.drops, 1, "the key's chest drop counts as a dungeon drop")
wear(10, 5006, 611)
gearChanged()
eq(w.items[#w.items].source .. "/" .. tostring(w.items[#w.items].from), "drop/+12", "a key's chest piece: Drops, from the key")
clock = clock + 600
fire("SHOW_LOOT_TOAST", "money", "", 500)
fire("SHOW_LOOT_TOAST", "item", "|cffa335ee|Hitem:5008::::::::|h[x]|h|r", 1)
eq(w.dungeons.drops, 1, "a toast long after the key isn't its chest's")
-- swapping back to a piece worn before adds nothing; nor does the same piece read again
local n = #w.items
wear(11, 4011, 590)
gearChanged()
wear(11, 5005, 608)
gearChanged()
eq(#w.items, n, "swapping back and forth adds nothing")
eq(#w.items, 7, "seven new pieces this week")

-- 4. Kills by difficulty ------------------------------------------------------------------------------------------------
inst = { "Raid Two", "raid", 16 }
fire("ENCOUNTER_END", 9101, "Gamma", 16, 20, 1)
fire("ENCOUNTER_END", 9101, "Gamma", 16, 20, 0)
fire("ENCOUNTER_END", "SECRET", "Gamma", 16, 20, 1)
inst = { "A Dungeon", "party", 8 }
fire("ENCOUNTER_END", 3333, "Dungeon Boss", 8, 5, 1)
eq(w.kills[15] .. "/" .. w.kills[16], "1/1", "kills by difficulty: a wipe, a secret ID and a dungeon boss left out")
eq(R.KillsText(w.kills, { [17] = "L", [14] = "N", [15] = "H", [16] = "M" }), "1 H, 1 M", "the kills as text, by difficulty")

-- 5. Keys with the best ---------------------------------------------------------------------------------------------------
completion = { level = 15 } fire("CHALLENGE_MODE_COMPLETED")
completion = { level = 9 } fire("CHALLENGE_MODE_COMPLETED")
completion = { level = 20, practiceRun = true } fire("CHALLENGE_MODE_COMPLETED")
completion = { level = "SECRET" } fire("CHALLENGE_MODE_COMPLETED")
fire("LFG_COMPLETION_REWARD")
eq(w.dungeons.keys .. "/" .. w.dungeons.best .. "/" .. w.dungeons.runs, "3/15/4", "three keys, best +15, four runs with a Dungeon Finder one")
inst = { "Raid Two", "raid", 14 }
fire("LFG_COMPLETION_REWARD")
eq(w.dungeons.runs, 4, "a Raid Finder wing isn't a dungeon run")

-- 6. Luck ----------------------------------------------------------------------------------------------------------------
local v = R:View(ME, "test-s2")
eq(v.luck.value, nil, "no Loot History records: no luck")
eq(v.luck.all, 2, "though there are kills")
-- Loot History saw the group get 4 items at the Heroic kill: a raider of 20 expects 0.2
for i = 1, 4 do CRT.Loot:Add({ time = NOW + 30, encounterID = 9101, difficultyID = 15, player = "P" .. i .. "-Stormrage", itemString = "item:" .. (6000 + i) }) end
CRT.Loot:Add({ time = NOW - 5 * DAY, encounterID = 9101, difficultyID = 15, player = "Old-Stormrage", itemString = "item:6100" })
CRT.Loot:Add({ time = NOW + 30, encounterID = 9101, difficultyID = 14, player = "N-Stormrage", itemString = "item:6101" })
v = R:View(ME, "test-s2")
eq(v.luck.kills, 1, "only the kill with records counts")
check(math.abs(v.luck.expected - 0.2) < 1e-9, "expected: 4 items over 20 raiders (" .. tostring(v.luck.expected) .. ")")
check(math.abs(v.luck.value - 5) < 1e-9, "luck: your 1 drop over 0.2 (" .. tostring(v.luck.value) .. ")")
eq(w.raidAvg, nil, "drawing saves nothing in the week")
check(math.abs((v.weeks[1].raidAvg or 0) - 0.2) < 1e-9, "the week's raid average, in memory")
check(not recapDataSrc:find("CRTLootDB", 1, true) and not recapRecordSrc:find("CRTLootDB", 1, true), "Loot History is read through its accessors only")

-- 7. A new week at the reset ------------------------------------------------------------------------------------------
local firstKey = next(CRTRecapDB.chars[ME].seasons["test-s2"].weeks)
NOW = RESET + 3600
RESET = RESET + 7 * DAY
avg = 612
fire("PLAYER_ENTERING_WORLD")
local w2 = R:Week()
check(w2 ~= nil and w2 ~= w, "after the reset, a new week")
eq(w2.ilvlStart, 612, "its own first reading")
wear(1, 5009, 625)
NAMES[5009] = "Second Helm"
gearChanged()
eq(#w2.items, 1, "its own new gear")
eq(#w.items, 7, "the week before keeps its own")
v = R:View(ME, "test-s2")
eq(#v.weeks, 2, "two weeks to show")
eq(v.weeks[1].n .. "," .. v.weeks[2].n, "1,2", "numbered from the first")
eq(v.weeks[2].base, 604, "week 2 starts where week 1 ended")
check(math.abs(v.weeks[2].gain - 8) < 1e-9, "and rose 8")
eq(v.now, 612, "item level now")
check(math.abs(v.since - (612 - 600.25)) < 1e-9, "since week 1's first reading")
eq(v.best.n, 2, "the best week")
eq(v.effort.bosses .. "/" .. v.effort.keys .. "/" .. v.effort.best .. "/" .. v.effort.vault, "2/3/15/1", "effort as counts")
local segs = R.BarSegments(v.weeks[1])
eq(#segs > 0 and segs[1].source, "drop", "week 1's bar starts with drops")
local top = segs[#segs]
check(math.abs(top.to - 604) < 1e-9 and math.abs(segs[1].from - 600.25) < 1e-9, "and runs from its first reading to its last")
local s2 = R.BarSegments(v.weeks[2])
eq(#s2 .. " " .. s2[1].source, "1 other", "week 2's bar: its quest-less helm is Other")

-- 8. Two characters apart -------------------------------------------------------------------------------------------------
me = { name = "Alty", realm = "Stormrage", class = "PRIEST" }
eq(R:View("Alty-Stormrage", "test-s2"), nil, "a new character has nothing yet")
avg = 500
fire("PLAYER_ENTERING_WORLD")
eq(R:View("Alty-Stormrage", "test-s2").now, 500, "its own reading")
eq(R:View(ME, "test-s2").now, 612, "the other character's stays")
local chars = R:Characters()
eq(chars[1] .. "," .. chars[2], "Alty-Stormrage,Cowfee-Stormrage", "the characters: you first")
me = { name = "Cowfee", realm = "Stormrage", class = "MAGE" }
eq(R:Characters()[1], ME, "logged back: you first again")

-- 9. The page: tabs, cards, chart, table, empty state --------------------------------------------------------------------
assert(load(codeBoxSrc, "UI/CodeBox.lua"))("CowfeeRaidTools", CRT)
assert(load(referenceSrc, "Timeline/Reference.lua"))("CowfeeRaidTools", CRT)
assert(load(abilityTipSrc, "Timeline/AbilityTip.lua"))("CowfeeRaidTools", CRT)
assert(load(recapPageSrc, "SeasonStats/RecapPage.lua"))("CowfeeRaidTools", CRT)
assert(load(pageSrc, "SeasonStats/Page.lua"))("CowfeeRaidTools", CRT)
local S = CRT.SeasonStats
local pf = mock()
pages.seasonstats.build(pf)
local T = S.tabs
check(T and T.buttons.raid and T.buttons.season, "two tabs")
eq(T.buttons.raid.text.text .. " | " .. T.buttons.season.text.text, "Raid | Your season", "Raid | Your season")
check(T.buttons.raid.point[4] < T.buttons.season.point[4], "Your season second")
eq(T.current, "raid", "the page opens on Raid")
check(T.frames.raid.shown and not T.frames.season.shown, "Raid shows")
check(S.view and S.view.cards and S.view.cards.killed and S.view.page == T.frames.raid, "Raid's page is the Season Stats page as before")
eq(CRT.SeasonRecapPage.view, nil, "Your season isn't built until it opens")
T.buttons.season.scripts.OnClick(T.buttons.season)
eq(T.current, "season", "Your season picked")
check(not T.frames.raid.shown and T.frames.season.shown, "and shows alone")
local V = CRT.SeasonRecapPage.view
check(V ~= nil, "built on first open")
eq(V.char.label .. "/" .. V.season.label, "Character/Season", "its dropdowns")
eq(V.char.opts.get() .. "/" .. V.season.opts.get(), ME .. "/test-s2", "on you and the current season")
local copts = V.char.opts.options()
eq(#copts .. " " .. copts[1].label, "2 Cowfee", "the characters, you first, without realms")
check(not V.empty.shown and V.body.shown, "with data: no empty line")
-- cards
eq(V.cards.now.value.text, "612.0", "card: item level now")
check(plain(V.cards.now.label.text):find("+11.8 since week 1", 1, true) ~= nil, "card: since week 1 (" .. plain(V.cards.now.label.text) .. ")")
eq(V.cards.effort.value.text, "2 bosses, 3 keys", "card: effort as counts")
eq(V.cards.effort.label.text, "Effort: best key +15, vault 1", "card: best key and vault")
eq(V.cards.luck.value.text, "5.0x", "card: luck")
eq(V.cards.best.value.text, "+8.0 (week 2)", "card: best week")
check(helps.Effort and helps.Effort:find("counts", 1, true), "Effort's (?)")
check(helps["Luck in raids"] and helps["Luck in raids"]:find("Loot History", 1, true) and helps["Luck in raids"]:find("1.0x", 1, true), "Luck's (?)")
V.cards.luck.scripts.OnEnter(V.cards.luck)
check(tipText():find("Your drops: 1, from 1 kills. An average raider in your group: 0.2.", 1, true) ~= nil, "Luck's tooltip (" .. tipText() .. ")")
check(tipText():find("Dungeon drops: 1 from 4 runs (" .. string.format("%.1f", 0.25) .. " a run).", 1, true) ~= nil, "and dungeon drops a run, with no comparison (" .. tipText() .. ")")
check(UI.StatCard ~= nil and V.cards.luck.value and V.cards.luck.label, "the cards are the shared UI.StatCard")
check(not recapPageSrc:find("card:SetBackdrop", 1, true) and not pageSrc:find("card:SetBackdrop", 1, true), "no card code of their own on either tab")
V.cards.effort.scripts.OnEnter(V.cards.effort)
check(tipText():find("Heroic: 1", 1, true) and tipText():find("Mythic: 1", 1, true), "Effort's tooltip by difficulty")
-- the chart
local C = V.chart
local function shownCount(list) local k = 0 for _, x in ipairs(list) do if x.shown then k = k + 1 end end return k end
eq(shownCount(C.points), 2, "a point per week")
eq(shownCount(C.lines), 1, "a line between them")
eq(shownCount(C.segs), #R.BarSegments(v.weeks[1]) + #R.BarSegments(v.weeks[2]), "a bar segment per source each week")
eq(shownCount(C.hits), 2, "a hover area per week")
check(C.points[2].point[3] > C.points[1].point[3], "the line rises with the item level")
eq(C.xLabels[1].text, "W1", "week labels")
check(C.yLabels[1].text ~= nil and C.yLabels[3].text ~= nil, "y axis labels")
local legend = {}
for _, src in ipairs(R.SOURCES) do legend[#legend + 1] = V.legend[src].label.text end
eq(table.concat(legend, ","), "Drops,Vault,Crafted,Upgrades,Other", "the legend")
C.hits[1].scripts.OnEnter(C.hits[1])
local t1 = plain(tipText())
check(t1:find("Week 1", 1, true) and t1:find("Item level: 604.0", 1, true) and t1:find("Drops: +", 1, true) and t1:find("Bosses: 1 H, 1 M", 1, true) and t1:find("Keystones: 3, best +15", 1, true), "a week's hover (" .. t1 .. ")")
-- the table, newest first
local rows = V.table.rows
eq(shownCount(rows), 2, "a row per week")
eq(rows[1].week.text .. "," .. rows[2].week.text, "2,1", "newest first")
eq(rows[2].bosses.text .. " | " .. rows[2].keys.text .. " | " .. rows[2].drops.text, "1 H, 1 M | 3, best +15 | 2", "week 1's row")
check(rows[2].ilvl.text == "604.0 (+3.8)", "the item level and its gain (" .. tostring(rows[2].ilvl.text) .. ")")
check(rows[2].gear.text:find("|T14001:14:14|t", 1, true) ~= nil, "the new gear with icons")
rows[2].scripts.OnEnter(rows[2])
local tt = plain(tipText())
check(tt:find("Fang Necklace (610) Drops, Gamma", 1, true) and tt:find("Vault Cloak (615) Vault", 1, true) and tt:find("Smithed Belt (612) Crafted", 1, true)
  and tt:find("Old Boots (606) Upgrades", 1, true) and tt:find("Quest Ring (608) Other", 1, true) and tt:find("Key Gloves (611) Drops, +12", 1, true), "the row's tooltip lists every piece and its source (" .. tt .. ")")
-- the theme follows a switch
UI.SwitchTheme("nitro")
local seg = C.segs[1]
local want = CRT.PALETTE[({ drop = "heading", vault = "accent", crafted = "good", upgrade = "warn", other = "muted" })[seg.source]]
check(math.abs(seg.colorTex[1] - want[1]) < 1e-6 and math.abs(seg.colorTex[3] - want[3]) < 1e-6, "a bar segment repaints on a theme switch")
UI.SwitchTheme("cowfee")
want = CRT.PALETTE.text
check(math.abs(C.points[1].colorTex[1] - want[1]) < 1e-6, "the line's points too")
-- another character, and the empty state
V.char.opts.set("Alty-Stormrage")
eq(shownCount(V.table.rows), 1, "the other character's one week")
V.char.opts.set("Nobody-Here")
eq(V.char.opts.get(), ME, "a pick with no data falls back to the first character")
me = { name = "Newbie", realm = "Stormrage", class = "ROGUE" }
CRTRecapDB.chars = {}
V.refresh()
check(V.empty.shown and not V.body.shown, "nothing recorded: the empty line alone")
eq(V.empty.text, "Your season starts counting this week.", "it says your season starts counting")
me = { name = "Cowfee", realm = "Stormrage", class = "MAGE" }
-- the Raid tab again
T.buttons.raid.scripts.OnClick(T.buttons.raid)
check(T.frames.raid.shown and not T.frames.season.shown, "back on Raid")
-- everything inside the page area
local outside = {}
local function walk(f, ox, oy)
  for _, k in ipairs(f.kids or {}) do
    local p = k.point
    if p and type(p[2]) == "number" and p[1] == "TOPLEFT" then
      local x, y = ox + p[2], oy + p[3]
      if x < 0 or x + (k.w or 0) > UI.PAGE_W + 0.01 or y > 0 or y - (k.h or 0) < -UI.PAGE_H then outside[#outside + 1] = tostring(k.text or k.name or "?") .. " at " .. x .. "," .. y end
      walk(k, x, y)
    end
  end
end
walk(pf, 0, 0)
check(#outside == 0, "nothing reaches outside the page area: " .. table.concat(outside, "; "))

-- the week table's rows follow a new text size
do
  V.char.opts.set(ME)
end

-- 9b. Received copies, upgrades and two-handers ---------------------------------------------------------------------
do
  CRTRecapDB.chars = {}
  worn = {}
  wear(2, 5001, 610) wear(16, 4016, 600)
  fire("PLAYER_ENTERING_WORLD")
  local c = CRTRecapDB.chars[ME]
  local wk = R:Week()
  -- an old report of the item already worn, left on the list: a later crest upgrade is an upgrade, not a drop
  table.insert(c.recv, { t = NOW - 1000, id = 5001, ilvl = 610, source = "drop", from = "Gamma" })
  wear(2, 5001, 616)
  gearChanged()
  eq(wk.items[#wk.items].source, "upgrade", "the same item higher with only an old report: Upgrades")
  -- a new copy at a higher level, received after the slot's last read
  NOW = NOW + 60
  R:Receive(5001, "drop", "Gamma", 623)
  wear(2, 5001, 623)
  gearChanged()
  eq(wk.items[#wk.items].source .. "/" .. tostring(wk.items[#wk.items].from), "drop/Gamma", "a new copy received since: Drops")
  -- a two-hander with the off hand empty counts as two slots
  wear(16, 5011, 616)
  gearChanged()
  local it = wk.items[#wk.items]
  eq(it.two, true, "a two-hander with no off hand is marked")
  check(math.abs(R.PieceGain(it) - 32 / 16) < 1e-9, "and its gain counts twice")
  check(math.abs(R.PieceGain({ ilvl = 616, prev = 600 }) - 1) < 1e-9, "a one-hand piece once")
  -- the table's rows take their height from their text
  V.refresh()
  local rows = V.table.rows
  eq(rows[1].h, 18, "rows at the normal text size")
  TEXT_H = 20
  for _, fn in ipairs(UI.fontListeners or {}) do fn() end
  eq(rows[1].h, 26, "a larger text size: taller rows")
  TEXT_H = nil
  for _, fn in ipairs(UI.fontListeners or {}) do fn() end
  eq(rows[1].h, 18, "and back")
end

-- 9c. Weeks by the season's calendar (R:WeekNumber): week 1 is the reset week the season started in ------------------
do
  -- week ends near each region's reset (local hours: the rounding to whole weeks absorbs the time zone)
  local function at(m, d, h) return os.time({ year = 2026, month = m, day = d, hour = h, min = 0, sec = 0 }) end
  local US22, EU23 = at(12, 22, 15), at(12, 23, 4)
  local def = B.seasons["test-s2"]
  eq(R:WeekNumber("test-s2", US22), 1, "no start date: a week alone is week 1")
  eq(R:WeekNumber("test-s2", US22, US22 - 7 * DAY), 2, "no start date: numbered from the first week with data")
  def.starts = { us = "2026-08-18", eu = "2026-08-19" }
  eq(R:WeekNumber("test-s2", US22), 18, "US: the week ending 2026-12-22 is week 18")
  eq(R:WeekNumber("test-s2", at(8, 25, 15)), 1, "US: the week ending a week after the start is week 1")
  eq(R:WeekNumber("test-s2", US22, at(9, 1, 15)), 18, "the first week with data doesn't move a calendar number")
  GetCurrentRegion = function() return 3 end
  eq(R:WeekNumber("test-s2", EU23), 18, "EU: the week ending 2026-12-23 is week 18")
  def.starts = { us = "2026-08-18" }
  eq(R:WeekNumber("test-s2", EU23, EU23 - 7 * DAY), 2, "EU with only a US date: numbered from the first week with data")
  GetCurrentRegion = nil
  def.starts = { us = "2026-08-18", eu = "2026-08-19" }
  local before = at(8, 11, 15)
  eq(R:WeekNumber("test-s2", before, before), 1, "data from before the season: numbered from it")
  eq(R:WeekNumber("test-s2", US22, before), 20, "and the weeks after it too, so they keep their order")
  -- the page: one week of data, in week 18
  CRTRecapDB.chars = { [ME] = { slots = {}, recv = {}, seasons = { ["test-s2"] = { seen = {}, weeks = {
    [US22] = { ilvlStart = 700, ilvl = 700.8, items = {}, kills = {}, killList = {}, dropList = {}, bossDrops = 0, dungeons = { runs = 0, keys = 0, best = 0, drops = 0 }, vault = 0 } } } } } }
  local cv = R:View(ME, "test-s2")
  eq(cv.weeks[1].n, 18, "the view's week is week 18")
  V.char.opts.set(ME)
  V.refresh()
  eq(plain(V.cards.now.label.text), "Item level now, +0.8 since week 18", "the card: the gain since week 18, the first week with data")
  V.cards.now.scripts.OnEnter(V.cards.now)
  check(plain(tipText()):find("It started at 700.0 in week 18.", 1, true) ~= nil, "its tooltip names week 18 (" .. plain(tipText()) .. ")")
  eq(V.cards.best.value.text, "+0.8 (week 18)", "the best week card")
  local labels = {}
  for _, l in ipairs(V.chart.xLabels) do if l.shown then labels[#labels + 1] = l.text end end
  eq(table.concat(labels, ","), "W18,W19,W20,W21,W22,W23", "the graph starts at week 18, no blank weeks before it, six weeks wide")
  check(math.abs(V.chart.points[1].point[2] + 3 - (46 + 0.5 * V.chart.colW)) < 1e-6, "week 18's point in the first column")
  eq(V.table.rows[1].week.text, "18", "the table's Week column")
  V.chart.hits[1].scripts.OnEnter(V.chart.hits[1])
  check(plain(tipText()):find("Week 18, ends", 1, true) ~= nil, "the week's hover (" .. plain(tipText()) .. ")")
  -- two weeks: week 17 and 18
  CRTRecapDB.chars[ME].seasons["test-s2"].weeks[US22 - 7 * DAY] = { ilvlStart = 699, ilvl = 700, items = {} }
  V.refresh()
  labels = {}
  for _, l in ipairs(V.chart.xLabels) do if l.shown then labels[#labels + 1] = l.text end end
  eq(labels[1] .. ".." .. labels[#labels], "W17..W22", "from the first week with data")
  eq(plain(V.cards.now.label.text), "Item level now, +1.8 since week 17", "the gain since week 17")
  def.starts = nil
  V.refresh()
  eq(plain(V.cards.now.label.text), "Item level now, +1.8 since week 1", "no start date: week 1 as before")
end

-- 10. Saved data and the .toc ------------------------------------------------------------------------------------------
local function ser(v, ind)
  if type(v) == "table" then
    local keys = {} for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    local out = {}
    for _, k in ipairs(keys) do out[#out + 1] = "[" .. (type(k) == "string" and string.format("%q", k) or tostring(k)) .. "]=" .. ser(v[k]) end
    return "{" .. table.concat(out, ",") .. "}"
  elseif type(v) == "string" then return string.format("%q", v) end
  return tostring(v)
end
CRTRecapDB = nil
R:Migrate()
fire("PLAYER_ENTERING_WORLD")
local before = ser(CRTRecapDB)
CRTRecapDB = assert(load("return " .. before))()
R:Migrate()
eq(ser(CRTRecapDB), before, "saved data reads back the same")
CRTRecapDB = { version = 1, chars = { ["Old-Realm"] = { seasons = { ["test-s1"] = { weeks = { [NOW] = { ilvl = 500 } } } } } } }
R:Migrate()
local ov = R:View("Old-Realm", "test-s1")
check(ov and ov.now == 500 and #ov.weeks == 1 and ov.weeks[1].drops == 0, "a sparse old week still reads")
local svLine = tocSrc:match("## SavedVariables:([^\\r\\n]*)")
eq(svLine, " CRTDB, CRTLootDB, CRTRecapDB", "the SavedVariables line keeps CRTDB and CRTLootDB and adds CRTRecapDB")
local i1, i2, i3, i4 = tocSrc:find("SeasonStats\\\\RecapData.lua", 1, true), tocSrc:find("SeasonStats\\\\RecapRecord.lua", 1, true), tocSrc:find("SeasonStats\\\\RecapPage.lua", 1, true), tocSrc:find("SeasonStats\\\\Page.lua", 1, true)
check(i1 and i2 and i3 and i4 and i1 < i2 and i2 < i3 and i3 < i4 and tocSrc:find("Loot\\\\Store.lua", 1, true) < i1, "the files in the .toc, after Loot History, before the page")
for _, name in ipairs({ "Midnight", "Gamma", "Season 1" }) do
  check(not recapDataSrc:find(name, 1, true) and not recapRecordSrc:find(name, 1, true) and not recapPageSrc:find(name, 1, true), "no season fact in the feature code: " .. name)
end

print(string.format("%d passed, %d failed", passes, fails))
if fails > 0 then error("failures") end
`;
const dir = process.argv[2];
if (lauxlib.luaL_loadstring(L, to_luastring(harness)) !== lua.LUA_OK) { console.error(lua.lua_tojsstring(L, -1)); process.exit(1); }
const files = ['CRT_Modules/Timeline/Data.lua', 'CRT_Data/Bosses/Registry.lua', 'CRT_Modules/Late/Data.lua', 'CRT_Modules/Tattlebot/Data.lua',
  'CRT_Modules/Loot/Store.lua', 'CRT_Modules/SeasonStats/Data.lua', 'CRT_Modules/SeasonStats/RecapData.lua', 'CRT_Modules/SeasonStats/RecapRecord.lua',
  'CRT_Core/UI/CodeBox.lua', 'CRT_Modules/SeasonStats/RecapPage.lua', 'CRT_Modules/SeasonStats/Page.lua', 'CowfeeRaidTools.toc',
  'CRT_Modules/Timeline/Reference.lua', 'CRT_Modules/Timeline/AbilityTip.lua'];
for (const f of files) {
  const p = path.join(dir, f);
  lua.lua_pushstring(L, to_luastring(fs.existsSync(p) ? fs.readFileSync(p, 'utf8') : 'error("missing ' + f + '")'));
}
if (lua.lua_pcall(L, files.length, 0, 0) !== lua.LUA_OK) { console.error('LUA ERROR:', lua.lua_tojsstring(L, -1)); process.exit(1); }
