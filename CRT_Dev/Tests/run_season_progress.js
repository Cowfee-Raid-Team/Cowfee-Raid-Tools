// Season Stats > Progression (CRT_Modules/SeasonStats/Progression.lua, ProgressionPage.lua, and the tab in Page.lua):
// the plan's text round trip and its hash; the defaults (weeks, nights a week from the Late Tracker schedule, the first
// raid night from the team's first pull, else the season's, else today); nights on the axis (on the schedule, off it,
// before Starts, spread when the count isn't the schedule's); the rows' plan bars one after another and actual bars on
// the nights they happened (killed, in progress, never pulled, pulls after the kill left out); Against plan ahead and
// behind; the tooltip lines; the First kills list in kill order; sending (leader and assists only, in a group, out of
// combat, a team picked) and receiving (from the leader or an assist only, parts in any order, a damaged plan dropped,
// your own messages ignored), the received plan read-only and shown until you pick your own; the tab (third, the Raid
// tab's picks, Edit plan and Send to team on the tab row inside the page and no Export there, the settings row's
// controls with one label width, the edit table's number boxes, Show, the cards and the list); saved data under
// CRTDB.longTerm.progression with its Core.lua default; the .toc order.
// Usage: node run_season_progress.js <addon folder>
const fs = require('fs');
const path = require('path');
const themeLua = require('./theme_stub');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);
const harness = themeLua(process.argv.slice(2)) + `
local timelineSrc, registrySrc, lateSrc, tattleSrc, lootSrc, dataSrc, recapDataSrc, commSrc, progSrc, codeBoxSrc, exportSrc, recapPageSrc, progPageSrc, pageSrc, tocSrc, referenceSrc, abilityTipSrc, coreSrc = ...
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
time = function(t) if t then return os.time(t) end return NOW end
GetServerTime = function() return NOW end
GetTime = function() return 1000 end
C_Timer = { After = function() end, NewTicker = function() return { Cancel = function() end } end }
C_DateAndTime = { GetSecondsUntilWeeklyReset = function() return 3 * DAY end }
FormatShortDate = function(d, m, y) return string.format("%02d/%02d/%02d", m, d, y) end
local me = { name = "Cowfee", realm = "Stormrage" }
UnitName = function(u) if u == "player" then return me.name end return nil end
GetNormalizedRealmName = function() return me.realm end
Ambiguate = function(name) return (tostring(name):match("^[^-]+")) end
local combat = false
InCombatLockdown = function() return combat end
-- the group: in it or not, who leads and who assists (names without realm, and "player" for you)
local grp = { inGroup = false, leaders = {}, assists = {} }
LE_PARTY_CATEGORY_INSTANCE = 2
IsInGroup = function(cat) if cat == 2 then return false end return grp.inGroup end
IsInRaid = function() return grp.inGroup end
UnitIsGroupLeader = function(u) return grp.leaders[u] == true end
UnitIsGroupAssistant = function(u) return grp.assists[u] == true end
Enum = { SendAddonMessageResult = { Success = 0, AddonMessageThrottle = 3, AddOnMessageLockdown = 11 } }
local prefixes, sent = {}, {}
C_ChatInfo = { RegisterAddonMessagePrefix = function(p) prefixes[p] = true end,
  SendAddonMessage = function(prefix, text, ch) sent[#sent + 1] = { prefix = prefix, text = text, ch = ch } return 0 end }
GameTooltip = { SetOwner = function(self, o) self.owner = o self.lines = {} end, SetText = function(self, t) self.lines = { t } end,
  AddLine = function(self, t) self.lines[#self.lines + 1] = t end, Show = function(self) self.shown = true end, Hide = function(self) self.shown = false end,
  ClearAllPoints = function() end, SetPoint = function() end }
C_Item = { GetItemInfoInstant = function() return nil end, GetItemInfo = function() return nil end, RequestLoadItemDataByID = function() end }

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
      SetEnabled = function(self, v) self.enabled = v and true or false end,
      IsEnabled = function(self) return self.enabled ~= false end,
      SetFocus = function(self) self.focused = true end,
      HasFocus = function(self) return self.focused == true end,
      ClearFocus = function(self) if self.focused then self.focused = false if self.scripts.OnEditFocusLost then self.scripts.OnEditFocusLost(self) end end end,
      HighlightText = function(self) self.highlighted = true end,
      SetNumeric = function(self, v) self.numeric = v end,
      SetMaxLetters = function(self, n) self.maxLetters = n end,
      CreateTexture = function(self) local x = mock() x.parent = self self.kids[#self.kids + 1] = x return x end,
      CreateLine = function(self) local x = mock() x.parent = self self.kids[#self.kids + 1] = x return x end,
      CreateFontString = function(self) local x = mock() x.parent = self x.isText = true self.kids[#self.kids + 1] = x return x end,
      GetStringWidth = function(self) return #plain(self.text or "") * 6 end,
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
CreateFrame = function(kind, name, parent, template) local f = mock() f.kind, f.template = kind, template f.parent = parent f.name = name made[#made + 1] = f if parent and parent.kids then parent.kids[#parent.kids + 1] = f end return f end
UIParent = mock()

local helps, pages, dropdowns, sliders, buttons, fontHooks = {}, {}, {}, {}, {}, {}
local UI
UI = {
  PAGE_W = 1026, PAGE_H = 560, pages = pages,
  RegisterPage = function(_, key, title, build) pages[key] = { title = title, build = build } end,
  SetTabSelected = function(_, b, on) b.selectedTab = on end, SkinScrollBar = function() end, ScrollGutter = function() return 16 end,
  SkinEditBox = function() end,
  OnFonts = function(_, fn) fontHooks[#fontHooks + 1] = fn end,
  HelpRight = function(target, title, text) if type(text) == "table" then text = CRT_HELP_PLAIN(text) end helps[title] = text local h = mock() h.target = target h.w = 20 return h end,
  Dropdown = function(parent, label, opts) local row = CreateFrame("Frame", nil, parent) row.label, row.opts = label, opts
    row.w = (opts.labelWidth or 140) + 5 + (opts.width or 200) row.h = 32
    row.refresh = function() row.refreshed = (row.refreshed or 0) + 1 if opts.enabledIf then row.enabled, row.reason = UI.Usable(opts.enabledIf) end end
    dropdowns[#dropdowns + 1] = row return row end,
  Slider = function(parent, label, opts) local row = CreateFrame("Frame", nil, parent) row.label, row.opts = label, opts
    row.w = (opts.labelWidth or 140) + 5 + (opts.width or 200) + 44 row.h = 32
    row.refresh = function() row.value = opts.get() if opts.enabledIf then row.enabled, row.reason = UI.Usable(opts.enabledIf) end end
    sliders[#sliders + 1] = row return row end,
  SortHeaders = function(parent, cols, opts) local s = { cols = cols, opts = opts } s.refresh = function() end return s end,
  IsModern = function() return true end,
  Window = function(name, opts) local f = mock() f.shown = false f.content = CreateFrame("Frame", nil, f) f.strip = { SetTitle = function() end, SetHelp = function() end } return f end,
  Confirm = function() return true end, UndoToast = function(o) return o end,
}
function UI.PanelButton(parent, label, h, onClick)
  local b = CreateFrame("Button", nil, parent)
  b.fs = b:CreateFontString()
  b.GetFontString = function(self) return self.fs end
  b.SetText = function(self, v) self.text = v self.fs:SetText(v) end
  b:SetText(label)
  b:SetSize(UI.PanelButtonWidth(#label * 6), h)
  UI.FitButton(b)
  b:SetScript("OnClick", onClick)
  buttons[#buttons + 1] = b
  return b
end
local CRT = { UI = UI, db = {
  season = {}, ui = {}, loot = { minQuality = 4 },
  timeline = { record = true, minPull = 15, keep = 10, bosses = {}, rows = {}, nextId = 1 },
  late = { days = {}, hour = 20, minute = 0, grace = 0, history = {}, nextId = 1, lastAuto = "" },
  tattle = { enabled = true, raidsOnly = true, avoidable = false, custom = {}, season = "Season 1", history = {}, nextId = 1 },
  seasonStats = { filled = true, scoped = true, bosses = {} },
  longTerm = {},
} }
local printed = {}
function CRT:Print(t) printed[#printed + 1] = t end
CRT.Groups = { OnChange = function() end, ClassColor = function() return 1, 1, 1 end, ReportName = function(k) return k end }
CRT_THEME(CRT, UI)
CRT.Alerts = { running = false, OnChange = function() end, Phases = function() return {} end, PhaseStart = function() end, CustomColors = function() return false end }

assert(load(timelineSrc, "Timeline/Data.lua"))("CowfeeRaidTools", CRT)
assert(load(registrySrc, "Registry.lua"))("CowfeeRaidTools", CRT)
local B = CRT.Bosses
B:Season({ key = "test-s1", name = "Test Season 1", order = 1, raids = { { key = "r1", name = "Raid One", bosses = { 9001 } } } })
B:Season({ key = "test-s2", name = "Test Season 2", order = 2, current = true, raids = { { key = "r2", name = "Raid Two", bosses = { 9101, 9102, 9103, 9104 } } } })
B:Register({ encounterID = 9001, name = "Alpha", season = "test-s1" })
B:Register({ encounterID = 9101, name = "Gamma", season = "test-s2" })
B:Register({ encounterID = 9102, name = "Delta", season = "test-s2" })
B:Register({ encounterID = 9103, name = "Epsilon", season = "test-s2" })
B:Register({ encounterID = 9104, name = "Zeta", season = "test-s2" })
assert(load(lateSrc, "Late/Data.lua"))("CowfeeRaidTools", CRT)
CRT.TattleDB = { bosses = {} }
assert(load(tattleSrc, "Tattlebot/Data.lua"))("CowfeeRaidTools", CRT)
assert(load(lootSrc, "Loot/Store.lua"))("CowfeeRaidTools", CRT)
CRTLootDB = {}
CRT.Loot:Migrate()
local teamAnswer = "Cowfee"
CRT.Team = { LIST_TEXT = { before = "Before teams" }, PullTeam = function() return teamAnswer end, Resolve = function(n) return n end,
  Names = function() return { "Team", "Pug", "Cowfee", "Alt Team", "Chaos Born" } end, Tonight = function() return "Cowfee" end,
  MAX_NAME = 24, RESERVED = { all = true, team = true }, TEAM = "Team" }
-- the team list's matching (CRT_Core/TeamList.lua): trimmed, no | or control characters, look-alikes by MatchKey
function CRT.Team.Clean(n) if type(n) ~= "string" then return nil end n = n:gsub("^%s+", ""):gsub("%s+$", "") if n == "" or n:find("[|%c]") or #n > 24 then return nil end return n end
function CRT.Team.MatchKey(n) return type(n) == "string" and (n:lower():gsub("[%s%p]", "")) or nil end
function CRT.Team:Find(n) local k = CRT.Team.MatchKey(n) for _, t in ipairs(self:Names()) do if CRT.Team.MatchKey(t) == k then return t end end return nil end
assert(load(dataSrc, "SeasonStats/Data.lua"))("CowfeeRaidTools", CRT)
assert(load(recapDataSrc, "SeasonStats/RecapData.lua"))("CowfeeRaidTools", CRT)
assert(load(commSrc, "CRT_Core/Comm.lua"))("CowfeeRaidTools", CRT)
assert(load(progSrc, "SeasonStats/Progression.lua"))("CowfeeRaidTools", CRT)
local S, Prog = CRT.SeasonStats, CRT.SeasonProgress
check(Prog ~= nil, "CRT.SeasonProgress")
check(prefixes.CRTProg1, "the CRTProg1 prefix is registered")
check(Prog.events and Prog.events.events.CHAT_MSG_ADDON, "it listens for addon messages")

-- dates: night keys and their weekdays; the schedule's raid days are the first Tuesday's weekday and two days on
local function key(m, d) return string.format("2026-%02d-%02d", m, d) end
local function at(m, d, h) return os.time({ year = 2026, month = m, day = d, hour = h or 20, min = 0, sec = 0 }) end
local W0 = os.date("*t", at(12, 1, 12)).wday
local W2 = (W0 + 1) % 7 + 1
CRT.db.late.days = { [W0] = true, [W2] = true }

-- 1. Saved data and its defaults ---------------------------------------------------------------------------------------
local db = Prog.DB()
check(type(db.own) == "table" and type(db.shared) == "table" and type(db.use) == "table", "an empty longTerm gets own, shared and use")
check(CRT.db.longTerm.progression == db, "under CRTDB.longTerm.progression")
check(coreSrc:find("\\n    longTerm = {", 1, true) ~= nil and coreSrc:find("progression = { own = {}, shared = {}, use = {} }", 1, true) ~= nil, "Core.lua's default for it")
check(coreSrc:find("longTerm.progression", 1, true) ~= nil, "and Core.lua's store list names it")
check(not progSrc:find("DeclareStore", 1, true) and not progSrc:find("DeclareField", 1, true), "never declared for the season purge")
eq(Prog.WEEKS .. "/" .. Prog.WEEKS_MIN .. "/" .. Prog.WEEKS_MAX, "16/4/40", "weeks: 16 by default, 4 to 40")
eq(Prog.DefaultPerWeek(), 2, "nights a week: the schedule's ticked days")
CRT.db.late.days[(W0 + 4) % 7 + 1] = true
eq(Prog.DefaultPerWeek(), 3, "three ticked: three")
CRT.db.late.days = {}
eq(Prog.DefaultPerWeek(), 2, "none ticked: 2")
CRT.db.late.days = { [W0] = true, [W2] = true }

-- 2. The plan's text and its hash -------------------------------------------------------------------------------------
local plan = { weeks = 16, perWeek = 2, start = key(12, 1), bosses = { [9102] = { low = 11, high = 11, nights = 1 }, [9101] = { low = 45, high = 65, nights = 2 } } }
local textA = Prog.Serialise(plan)
eq(textA, "v1;w16;n2;s2026-12-01;b9101:45:65:2,9102:11:11:1", "the plan as text, bosses in ID order")
local back = Prog.Parse(textA)
check(back and back.weeks == 16 and back.perWeek == 2 and back.start == "2026-12-01", "read back: weeks, nights, start")
check(back and back.bosses[9101].low == 45 and back.bosses[9101].high == 65 and back.bosses[9101].nights == 2 and back.bosses[9102].high == 11, "and every boss")
eq(Prog.Serialise(back), textA, "a round trip gives the same text")
eq(Prog.Hash(textA), CRT.Comm.Fingerprint(textA), "the hash is the shared fingerprint")
check(Prog.Hash(textA) ~= Prog.Hash(textA:gsub("45", "46")), "a changed plan has another hash")
eq((Prog.Parse("v1;w16;n2;s2026-12-0")), nil, "a cut-off plan isn't read")
eq((Prog.Parse("v2;w16;n2;s2026-12-01;b")), nil, "a newer version isn't read")
local clamped = Prog.Parse("v1;w99;n9;s2026-12-01;b9101:9:3:0")
check(clamped and clamped.weeks == 40 and clamped.perWeek == 7, "weeks and nights kept in range")
check(clamped and clamped.bosses[9101].low == 9 and clamped.bosses[9101].high == 9 and clamped.bosses[9101].nights == 1, "high at least low, nights at least 1")
local v = Prog.BossValues("12", "", "")
check(v and v.low == 12 and v.high == 12 and v.nights == 1, "one number is a single estimate, one night")
eq(Prog.BossValues("", "", "3"), nil, "no pulls: no plan for the boss")
v = Prog.BossValues("0", "5", "2")
check(v and v.low == 1 and v.high == 5, "pulls at least 1")

-- 3. Nights on the axis ----------------------------------------------------------------------------------------------
local eff = { weeks = 16, perWeek = 2, start = key(12, 1), bosses = {} }
local slots = Prog.Slots(2, key(12, 1))
eq(table.concat(slots, ","), "0,2", "the schedule's two days, from Starts' weekday")
eq(Prog.NightIndex(key(12, 1), eff, slots), 1, "Starts is night 1")
eq(Prog.NightIndex(key(12, 3), eff, slots), 2, "the week's second raid day is night 2")
eq(Prog.NightIndex(key(12, 8), eff, slots), 3, "next week's first is night 3")
eq(Prog.NightIndex(key(12, 15), eff, slots), 5, "two weeks on: night 5")
eq(Prog.NightIndex(key(12, 2), eff, slots), 1, "off the schedule, halfway: the earlier night")
eq(Prog.NightIndex(key(12, 6), eff, slots), 2, "off the schedule: the nearest night")
eq(Prog.NightIndex(key(11, 28), eff, slots), 1, "before Starts: night 1")
eq(os.date("%Y-%m-%d", Prog.NightTime(4, eff, slots)), key(12, 10), "night 4's date")
eq(table.concat(Prog.Slots(3, key(12, 1)), ","), "0,2,4", "three nights with a two-day schedule: spread over the week")
eq(Prog.DayDiff(key(12, 1), key(11, 28)), -3, "days between dates")
eq(Prog.AddDays(key(12, 31), 1), "2027-01-01", "a day on, into the new year")

-- 4. The team's pulls: Gamma killed on its fifth pull on the third night (after Delta), Delta on its second, Epsilon
-- pulled but not killed, Zeta never pulled; a pull after Gamma's kill doesn't count
local function rec(enc, name, when, kill) S:Record({ encounterID = enc, name = name, difficultyID = 16, startedAt = when, length = 200, kill = kill, deaths = {} }) end
for i = 1, 3 do rec(9101, "Gamma", at(12, 1) + i * 600, false) end
rec(9101, "Gamma", at(12, 8), false)
rec(9101, "Gamma", at(12, 10), true)
rec(9101, "Gamma", at(12, 15), false)
rec(9102, "Delta", at(12, 3), false)
rec(9102, "Delta", at(12, 3) + 600, true)
for i = 1, 4 do rec(9103, "Epsilon", at(12, 15) + i * 600, false) end
teamAnswer = "Pug"
rec(9101, "Gamma", at(11, 20), false) -- another team's earlier pull: in All only
teamAnswer = "Cowfee"
S:SetScope("Cowfee")

-- defaults: the team's first pull night, else the season's first pull, else today
eq(Prog.DefaultStart("test-s2", "Cowfee"), key(12, 1), "Starts: the team's first pull night")
eq(Prog.DefaultStart("test-s2", "Alt Team"), key(11, 20), "a team with no pulls: the season's first pull")
eq(Prog.DefaultStart("test-s1", "Cowfee"), os.date("%Y-%m-%d", NOW), "no pulls at all: today")

local own = { weeks = 16, bosses = { [9101] = { low = 3, high = 6, nights = 2 }, [9102] = { low = 11, high = 11, nights = 1 }, [9103] = { low = 20, high = 30, nights = 2 } } }
eff = Prog.Effective(own, "test-s2", "Cowfee")
eq(eff.perWeek .. " " .. eff.start, "2 " .. key(12, 1), "the plan's missing fields take the defaults")
local rows = Prog.Rows("test-s2", "mythic", "Cowfee", eff)
eq(#rows, 4, "a row per boss in route order")
eq(rows[1].name .. rows[2].name .. rows[3].name .. rows[4].name, "GammaDeltaEpsilonZeta", "route order")
local g, d, e, z = rows[1], rows[2], rows[3], rows[4]
eq(g.plan.from .. "-" .. g.plan.to .. " " .. d.plan.from .. "-" .. d.plan.to .. " " .. e.plan.from .. "-" .. e.plan.to, "1-2 3-3 4-5", "plan bars one after another from night 1")
eq(z.plan, nil, "a boss with no plan values: no plan bar")
check(g.actual.killed and g.actual.pulls == 5 and g.actual.nights == 3, "Gamma: killed, 5 pulls, 3 nights (the pull after the kill left out)")
eq(#g.actual.runs .. ":" .. g.actual.runs[1].from .. "-" .. g.actual.runs[1].to .. "," .. g.actual.runs[2].from .. "-" .. g.actual.runs[2].to, "2:1-1,3-4", "on the nights it happened: 1, then 3 and 4")
check(d.actual.killed and d.actual.pulls == 2 and d.actual.nights == 1 and d.actual.from == 2, "Delta: killed on night 2, before Gamma")
check(e.actual and not e.actual.killed and e.actual.pulls == 4 and e.actual.nights == 1 and e.actual.from == 5, "Epsilon: in progress, 4 pulls so far, night 5")
eq(z.actual, nil, "Zeta: never pulled, no actual bar")
local scopeAll = Prog.Rows("test-s2", "mythic", "all", eff)
eq(scopeAll[1].counters.pulls, 7, "All counts the other team's pull too")

-- 5. The summary and Against plan ---------------------------------------------------------------------------------------
local s = Prog.Summary(rows, eff)
eq(s.planned .. "/" .. s.total .. "/" .. s.over, "5/32/0", "5 nights planned of 32, fits")
eq(s.killed .. "/" .. s.bosses .. " " .. s.nights .. " " .. s.pulls, "2/4 5 11", "killed 2 of 4, 5 nights, 11 pulls up to first kills (Gamma's pull after its kill left out)")
check(s.against and s.against.name == "Gamma" and s.against.delta == -2, "behind: the latest kill (Gamma, night 4) against its planned night 2")
own.bosses[9101].nights = 5
eff = Prog.Effective(own, "test-s2", "Cowfee")
rows = Prog.Rows("test-s2", "mythic", "Cowfee", eff)
s = Prog.Summary(rows, eff)
check(s.against and s.against.delta == 1, "ahead: planned to night 5, killed on night 4")
own.weeks = 4
own.bosses[9103].nights = 3
eff = Prog.Effective(own, "test-s2", "Cowfee")
s = Prog.Summary(Prog.Rows("test-s2", "mythic", "Cowfee", eff), eff)
eq(s.over, 1, "9 nights planned in 4 weeks of 2: over by 1")

-- The Killed card counts up to first kill: no farm pulls or nights, a night two bosses share counts once
local fake = {
    { actual = { killed = true, pulls = 4, nights = 2, keys = { "2026-12-01", "2026-12-03" } }, counters = { pulls = 9, nights = { ["2026-12-01"] = 1, ["2026-12-03"] = 1, ["2026-12-08"] = 1 } } },
    { actual = { killed = false, pulls = 6, nights = 2, keys = { "2026-12-03", "2026-12-10" } }, counters = { pulls = 6 } },
    { counters = nil },
}
local fs = Prog.Summary(fake, eff)
eq(fs.pulls .. "/" .. fs.nights .. "/" .. fs.killed, "10/3/1", "Killed card: first-kill pulls, in-progress pulls, 3 distinct nights, farm night 12-08 left out")

-- 6. The First kills list -------------------------------------------------------------------------------------------------
local list = Prog.KillOrder(rows)
eq(list[1].name .. list[1].n .. " " .. list[2].name .. list[2].n, "Delta1 Gamma2", "kill order, numbered")
eq(list[3].name .. ":" .. list[3].status .. " " .. list[4].name .. ":" .. list[4].status, "Epsilon:progress Zeta:none", "then the rest: in progress or -")

-- 7. Sending -------------------------------------------------------------------------------------------------------------
local ok, why = Prog:CanSend("test-s2", "Cowfee")
check(not ok and why:find("group", 1, true), "out of a group: can't send, and why (" .. tostring(why) .. ")")
check(Prog.CanEdit(), "out of a group anyone edits their own copy")
grp.inGroup = true
ok, why = Prog:CanSend("test-s2", "Cowfee")
check(not ok and why:find("raid leader or an assist", 1, true), "a raider can't send")
local canEdit, editWhy = Prog.CanEdit()
check(not canEdit and editWhy:find("raid leader or an assist", 1, true), "nor edit, with why")
grp.assists.player = true
check(Prog.CanEdit(), "an assist edits")
ok, why = Prog:CanSend("test-s2", "Cowfee")
check(not ok and why:find("Edit plan first", 1, true), "nothing to send yet")
Prog:SetBoss("test-s2", "Cowfee", 9101, 3, 6, 2)
Prog:SetBoss("test-s2", "Cowfee", 9102, 11, nil, nil)
check(Prog:Own("test-s2", "Cowfee") ~= nil, "editing makes your own plan")
eq(Prog:SentState("test-s2", "Cowfee"), "new", "not sent yet")
combat = true
ok, why = Prog:CanSend("test-s2", "Cowfee")
check(not ok and why:find("combat", 1, true), "not in combat")
combat = false
ok, why = Prog:CanSend("test-s2", "all")
check(not ok and why:find("Pick a team", 1, true), "All isn't a team to send to")
check(Prog:CanSend("test-s2", "Cowfee"), "an assist in a group can send")
sent = {}
check(Prog:Send("test-s2", "Cowfee", "Cowfee"), "Send queues the plan")
eq(#sent, 1, "one message")
local m = sent[1]
eq(m and m.prefix .. " " .. m.ch, "CRTProg1 RAID", "under CRTProg1 on the raid channel")
local wire = "v1;w16;n2;s2026-12-01;b9101:3:6:2,9102:11:11:1"
eq(m and m.text, "test-s2|Cowfee|" .. Prog.Hash(wire) .. "|1|1|" .. wire, "season, team, hash, part, parts, plan")
local ownPlan = Prog:Own("test-s2", "Cowfee")
check(ownPlan.start == key(12, 1) and ownPlan.perWeek == 2, "the defaults it was sent with are kept")
eq(Prog:SentState("test-s2", "Cowfee"), "sent", "sent")
Prog:SetField("test-s2", "Cowfee", "weeks", 18)
eq(Prog:SentState("test-s2", "Cowfee"), "changed", "changed since it was sent")
Prog:SetField("test-s2", "Cowfee", "weeks", 16)

-- 8. Receiving -------------------------------------------------------------------------------------------------------------
grp.assists.player = nil
grp.leaders.Lead = true
local function hear(text, sender) return Prog.events.scripts.OnEvent(Prog.events, "CHAT_MSG_ADDON", "CRTProg1", text, "RAID", sender) end
local leadPlan = "v1;w20;n3;s2026-12-02;b9101:40:60:3"
local msgs = Prog.Messages("test-s2", "Cowfee", leadPlan)
printed = {}
Prog:Hear("CRTProg1", msgs[1], "Random-Realm")
eq(Prog:Shared("test-s2", "Cowfee"), nil, "a raider's plan is dropped")
Prog:Hear("CRTProg1", msgs[1], "Cowfee-Stormrage")
eq(Prog:Shared("test-s2", "Cowfee"), nil, "your own message is ignored")
Prog:Hear("OtherPrefix", msgs[1], "Lead-Realm")
eq(Prog:Shared("test-s2", "Cowfee"), nil, "another prefix is ignored")
hear(msgs[1], "Lead-Realm")
local got = Prog:Shared("test-s2", "Cowfee")
check(got and got.from == "Lead" and got.at == NOW and got.plan.weeks == 20 and got.plan.bosses[9101].high == 60, "the leader's plan is kept, from Lead without realm")
check(printed[#printed] and printed[#printed]:find("Lead sent the progression plan for Cowfee, Test Season 2", 1, true), "and a chat line says so (" .. tostring(printed[#printed]) .. ")")
local shown, source = Prog:InUse("test-s2", "Cowfee")
eq(source, "team", "the team's plan is shown over your own")
check(shown == got.plan, "the received plan")
Prog:SetUse("test-s2", "Cowfee", "own")
shown, source = Prog:InUse("test-s2", "Cowfee")
eq(source, "own", "My plan picks your own")
grp.assists.Helper = true
hear(msgs[1], "Helper-Realm")
shown, source = Prog:InUse("test-s2", "Cowfee")
eq(source .. " " .. Prog:Shared("test-s2", "Cowfee").from, "team Helper", "an assist's plan is taken too, and shows again")
-- many bosses: several parts, in any order; a damaged one is dropped
local big = { weeks = 16, perWeek = 2, start = key(12, 1), bosses = {} }
for i = 1, 30 do big.bosses[8000 + i] = { low = i, high = i + 10, nights = 1 + i % 3 } end
local bigText = Prog.Serialise(big)
local parts = Prog.Messages("test-s2", "Alt Team", bigText)
check(#parts >= 3, "a long plan goes in parts (" .. #parts .. ")")
for i = #parts, 1, -1 do hear(parts[i], "Lead-Realm") end
got = Prog:Shared("test-s2", "Alt Team")
check(got and got.plan.bosses[8030] and got.plan.bosses[8030].high == 40, "parts in any order make the plan")
local bad = Prog.Messages("test-s2", "Pug", bigText)
bad[2] = bad[2]:gsub("8%d%d%d:", "7777:", 1)
printed = {}
for _, p in ipairs(bad) do hear(p, "Lead-Realm") end
eq(Prog:Shared("test-s2", "Pug"), nil, "a damaged plan is dropped")
check(printed[1] and printed[1]:find("arrived damaged", 1, true), "and the chat says so")
hear("test-s2|Pug|zz|1|1|x", "Lead-Realm")
hear("test-s2|Pug|abc|3|2|x", "Lead-Realm")
eq(Prog:Shared("test-s2", "Pug"), nil, "malformed messages are dropped")
issecretvalue = function(v) return v == "SECRET" end
hear("SECRET", "Lead-Realm")
check(true, "a secret message is skipped without an error")
-- the same plan again with another count of parts: the old parts are let go, so it still arrives
local one = Prog.Messages("test-s2", "Pug", leadPlan)[1]
local hash1 = one:match("^[^|]+|[^|]+|(%x+)|")
hear("test-s2|Pug|" .. hash1 .. "|1|3|v1;w2", "Lead-Realm")
hear(one, "Lead-Realm")
check(Prog:Shared("test-s2", "Pug") ~= nil, "a part count that changes starts the plan again")
-- the team's name: a look-alike lands on your team, one you don't have keeps its name, a bad one is refused
eq(Prog.TeamKey("ChaosBorn"), "Chaos Born", "ChaosBorn is your Chaos Born")
eq(Prog.TeamKey("Night Shift"), "Night Shift", "a team you don't have keeps its name")
for _, badName in ipairs({ "all", "ALL", "Team", "te am", "a\\1b", string.rep("x", 25), "" }) do
  eq(Prog.TeamKey(badName), nil, "refused as a team: " .. badName)
end
hear(Prog.Messages("test-s2", "ChaosBorn", leadPlan)[1], "Lead-Realm")
check(Prog:Shared("test-s2", "Chaos Born") ~= nil and Prog:Shared("test-s2", "ChaosBorn") == nil, "a plan for ChaosBorn is kept under Chaos Born")
hear(Prog.Messages("test-s2", "all", leadPlan)[1], "Lead-Realm")
eq(Prog:Shared("test-s2", "all"), nil, "a plan for All is refused")
hear(Prog.Messages("test-s2", "Night Shift", leadPlan)[1], "Lead-Realm")
check(Prog:Shared("test-s2", "Night Shift") ~= nil, "a plan for a team you don't have is kept under its name")
eq(Prog.KnownTeam("Night Shift"), false, "and it isn't one of your teams")
check(Prog.KnownTeam("Chaos Born") and Prog.KnownTeam("all") and Prog.KnownTeam("team"), "yours, All and Before teams are")
grp.leaders.player = true
local okT, whyT = Prog:CanSend("test-s2", "team")
check(not okT and whyT:find("Pick a team", 1, true), "Before teams isn't a team to send to")
grp.leaders.player = nil

-- 9. The tab ----------------------------------------------------------------------------------------------------------------
-- start clean for the page: your own plan only, out of a group
CRT.db.longTerm.progression = { own = {}, shared = {}, use = {} }
grp.inGroup, grp.leaders, grp.assists = false, {}, {}
assert(load(codeBoxSrc, "UI/CodeBox.lua"))("CowfeeRaidTools", CRT)
assert(load(referenceSrc, "Timeline/Reference.lua"))("CowfeeRaidTools", CRT)
assert(load(abilityTipSrc, "Timeline/AbilityTip.lua"))("CowfeeRaidTools", CRT)
assert(load(exportSrc, "SeasonStats/Export.lua"))("CowfeeRaidTools", CRT)
assert(load(recapPageSrc, "SeasonStats/RecapPage.lua"))("CowfeeRaidTools", CRT)
assert(load(progPageSrc, "SeasonStats/ProgressionPage.lua"))("CowfeeRaidTools", CRT)
assert(load(pageSrc, "SeasonStats/Page.lua"))("CowfeeRaidTools", CRT)
local PP = CRT.SeasonProgressPage
local pf = mock()
pages.seasonstats.build(pf)
local T = S.tabs
check(T.buttons.raid and T.buttons.season and T.buttons.progress, "three tabs")
local tabText = T.buttons.progress.text
eq(type(tabText) == "table" and tabText.text or tabText, "Progression", "the third is Progression")
check(PP.view == nil, "built the first time it opens")
S.view.group.opts.set("mythic")
T.buttons.progress.scripts.OnClick(T.buttons.progress)
local V = PP.view
check(V ~= nil and T.frames.progress.shown and not T.frames.raid.shown, "Progression shows on its tab")
eq(V.season.opts.get() .. "/" .. V.group.opts.get() .. "/" .. V.scope.opts.get(), "test-s2/mythic/Cowfee", "the Raid tab's season and difficulty, the page's team")
V.group.opts.set("nh")
eq(S.view.group.opts.get(), "nh", "one pick for both tabs")
V.group.opts.set("mythic")
-- the title row and the buttons
for _, dd in ipairs({ V.season, V.group, V.scope }) do check(dd.point and dd.point[3] == -2, dd.label .. " on the title row") end
local tabsRight, tabTop = S.TabRow()
check(V.edit.text == "Edit plan" and V.send.text == "Send to team", "Edit plan and Send to team")
check(V.edit.point[2] >= tabsRight and V.send.point[2] + V.send.w <= UI.PAGE_W - 8 and V.edit.point[2] + V.edit.w <= V.send.point[2], "right of the tabs, inside the page")
local function anyText(frame, want) for _, k in ipairs(frame.kids) do if k.text == want or (k.fs and k.fs.text == want) then return true end end return false end
check(not anyText(T.frames.progress, "Export") and not anyText(T.frames.progress, "Delete season"), "no Export or Delete season on Progression")
-- the settings row
eq(V.weeks.opts.labelWidth .. " " .. V.perWeek.opts.labelWidth, "116 116", "the slider and the dropdown share one label width")
eq(V.weeks.opts.min .. "-" .. V.weeks.opts.max .. " " .. V.weeks.opts.get(), "4-40 16", "Weeks in season: 4 to 40, 16")
eq(V.perWeek.opts.get(), 2, "Raid nights a week: the schedule's two days")
check(helps["Raid nights a week"] and helps["Raid nights a week"]:find("Late Tracker", 1, true), "its (?) says where the number comes from")
eq(#V.perWeek.opts.options, 7, "1 to 7 nights")
eq(V.startDate.text, "12/01/26", "Starts: the team's first pull night, in the game's short date")
check(not V.earlier.shown and not V.later.shown, "its steppers only while editing")
local rowRight = V.later.point and 0
eq(V.status.text, "No plan yet. Click Edit plan to make one.", "the status with no plan")
check(not V.use.shown, "Use only when both plans exist")
eq(#V.show.opts.options, 3, "Show: three choices")
eq(V.show.opts.options[1].label .. "|" .. V.show.opts.options[2].label .. "|" .. V.show.opts.options[3].label, "Plan and actual|Plan only|Actual only", "their labels")
-- the chart with no plan: actual bars only
local r1 = V.rows[1]
eq(r1.name.text, "Gamma", "the first row is the route's first boss")
check(not r1.plan.shown and r1.segs[1].shown, "no plan bar, the actual bar on its nights")
eq(r1.segs[1].color .. "," .. r1.segs[2].color, "good,good", "killed: in the good colour")
eq(r1.actualText.text, "5 pulls · 3 nights", "its text")
local r3, r4 = V.rows[3], V.rows[4]
eq(r3.segs[1].color, "warn", "in progress: warn")
eq(r3.actualText.text, "4 pulls · 1 night so far", "with so far")
check(not r4.plan.shown and not r4.actualText.shown and not (r4.segs[1] and r4.segs[1].shown), "never pulled: no bars")
-- Edit plan
V.edit.scripts.OnClick(V.edit)
check(PP.state.editing and V.editor.shown and not V.chart.shown, "Edit plan opens the table in the chart's place")
eq(V.edit.text, "Done", "the button says Done")
check(V.earlier.shown and V.later.shown, "Starts' steppers show")
local er = V.editor.rows[1]
eq(er.name.text .. " " .. tostring(er.low.numeric) .. " " .. er.low.maxLetters, "Gamma true 4", "a row per boss with number boxes")
local function typeIn(box, t) box:SetFocus() box:SetText(t) box:ClearFocus() end
typeIn(er.low, "45")
eq(er.high.text .. " " .. er.nights.text, "45 1", "one number: a single estimate on one night")
typeIn(er.high, "30")
eq(er.low.text .. "-" .. er.high.text, "45-45", "high never under low")
typeIn(er.high, "65")
typeIn(er.nights, "2")
local mine = Prog:Own("test-s2", "Cowfee")
check(mine and mine.bosses[9101].low == 45 and mine.bosses[9101].high == 65 and mine.bosses[9101].nights == 2, "saved in your own plan")
local er2 = V.editor.rows[2]
typeIn(er2.low, "11")
er2.low:SetFocus() er2.low:SetText("99") er2.low.scripts.OnEscapePressed(er2.low)
eq(er2.low.text, "11", "Escape puts the saved value back")
V.later.scripts.OnClick(V.later)
eq(Prog:Own("test-s2", "Cowfee").start, key(12, 2), "+ moves Starts a day on")
V.earlier.scripts.OnClick(V.earlier)
eq(Prog:Own("test-s2", "Cowfee").start, key(12, 1), "- a day back")
V.edit.scripts.OnClick(V.edit)
check(not PP.state.editing and V.chart.shown and not V.editor.shown, "Done closes the table")
-- bars with the plan
eq(r1.plan.shown and r1.planText.text, "45-65 pulls · 2 nights", "the plan bar's text")
eq(V.rows[2].planText.text, "11 pulls · 1 night", "a single estimate")
local nightW = V.nightW
eq(r1.plan.point[2], 150 + 6 + 0, "the plan bar starts on night 1")
eq(r1.plan.w, 2 * nightW, "two nights wide")
eq(V.rows[2].plan.point[2], 156 + 2 * nightW, "the next boss's plan starts after it")
eq(r1.segs[2].point[2], 156 + 2 * nightW, "the actual bar's second part sits on night 3")
check(r1.plan.fill.colorTex and math.abs(r1.plan.fill.colorTex[4] - 0.25) < 0.01, "the plan bar is see-through")
for i, row in ipairs(V.rows) do
  for _, part in ipairs({ row.plan, row.planText, row.actualText }) do
    if part.shown and part.point and type(part.point[2]) == "number" then
      local x = (type(part.point[4]) == "number" and part.point[4] or part.point[2]) + 8
      check(x + (part.w or part:GetStringWidth() or 0) <= UI.PAGE_W, "row " .. i .. ": inside the page")
    end
  end
end
-- the tooltip
r1.scripts.OnEnter(r1)
local tip = table.concat(GameTooltip.lines, "\\n")
eq(tip, "Gamma\\nFirst kill 12/10/26 on pull 5\\nNights to kill: 3\\nPlan: 45-65 pulls · 2 nights\\nPlanned kill by 12/03/26", "a killed boss's tooltip")
r3.scripts.OnEnter(r3)
check(GameTooltip.lines[2] == "Not killed yet, 4 pulls so far" and GameTooltip.lines[3] == "Nights so far: 1", "in progress")
r4.scripts.OnEnter(r4)
eq(GameTooltip.lines[2] .. "|" .. GameTooltip.lines[3], "Not pulled yet|No plan for this boss.", "never pulled, no plan")
check(not tip:find("Stormrage", 1, true), "no realm")
-- Show
V.show.opts.set("plan")
check(r1.plan.shown and not r1.segs[1].shown and not r1.actualText.shown, "Plan only")
V.show.opts.set("actual")
check(not r1.plan.shown and r1.segs[1].shown, "Actual only")
V.show.opts.set("both")
-- the cards
eq(V.cards.plan.value.text .. " | " .. V.cards.plan.label.text, "Fits: 3 of 32 nights | Plan: 3 nights", "the Plan card")
eq(V.cards.killed.value.text .. " | " .. V.cards.killed.label.text, "2 of 4 | Killed: 5 nights, 11 pulls", "the Killed card")
eq(plain(V.cards.against.value.text), "2 nights behind", "Against plan: Gamma killed on night 4, planned by night 2")
check(V.cards.against.value.text:find("|c", 1, true), "in a status colour, with the word")
-- the First kills list
local lines = {}
for _, fs in ipairs(V.list) do if fs.shown then lines[#lines + 1] = fs.text end end
eq(table.concat(lines, " / "), "1. Delta: 12/03/26, 2 pulls, 1 night / 2. Gamma: 12/10/26, 5 pulls, 3 nights / Epsilon: in progress / Zeta: -", "the First kills list")
for _, fs in ipairs(V.list) do if fs.shown then check(fs.point[2] + fs.w <= UI.PAGE_W - 8 and fs.point[3] > -UI.PAGE_H, "list line inside the page") end end
-- status and sending from the tab
eq(V.status.text, "Your plan, not sent yet.", "your plan, not sent")
eq(V.send.enabled, false, "Send to team greyed out of a group")
check(V.send.why and V.send.why.shown and V.send.why.reason:find("group", 1, true), "with why")
grp.inGroup, grp.leaders.player = true, true
PP.Refresh()
eq(V.send.enabled, true, "the leader in a group can send")
sent = {}
V.send.scripts.OnClick(V.send)
eq(#sent, 1, "Send to team sends")
check(V.status.text:find("^Sent to Cowfee at 12/18/26 20:00") ~= nil, "Sent to <team> at <time> (" .. tostring(V.status.text) .. ")")
grp.leaders.player = nil
PP.Refresh()
eq(V.edit.enabled, false, "a raider can't edit")
check(V.edit.why and V.edit.why.shown and V.edit.why.reason:find("raid leader or an assist", 1, true), "with why")
check(V.weeks.enabled == false and V.perWeek.enabled == false, "nor change the settings")
-- a plan from the leader: read-only, Use shows
grp.leaders.Lead = true
hear(Prog.Messages("test-s2", "Cowfee", leadPlan)[1], "Lead-Realm")
eq(V.status.text, "Plan from Lead on 12/18/26.", "Plan from <leader> on <date>")
check(V.use.shown, "Use shows with both plans")
eq(V.use.opts.get(), "team", "on the team's plan")
eq(V.weeks.opts.get(), 20, "the team's weeks")
grp.inGroup = false
PP.Refresh()
check(V.weeks.enabled == false and V.weeks.reason:find("team's plan", 1, true), "the team's plan can't be changed, and says why")
V.use.opts.set("own")
eq(V.weeks.opts.get(), 16, "My plan shows yours")
check(V.weeks.enabled, "and yours can be changed")
V.use.opts.set("team")
-- Team: a team with a plan is in the list even with no pulls
local opts = V.scope.opts.options()
local has = false
for _, o in ipairs(opts) do if o.key == "Cowfee" then has = true end end
check(has, "the team is in the Team list")

-- typing then leaving the box focused: Done and Send to team keep it
grp.inGroup, grp.leaders, grp.assists = false, {}, {}
V.use.opts.set("own")
PP.Refresh()
V.edit.scripts.OnClick(V.edit)
local erD = V.editor.rows[3]
erD.low:SetFocus() erD.low:SetText("25")
V.edit.scripts.OnClick(V.edit)
check(not PP.state.editing, "Done leaves the table")
eq(Prog:Own("test-s2", "Cowfee").bosses[9103] and Prog:Own("test-s2", "Cowfee").bosses[9103].low, 25, "Done keeps a number still being typed")
check(not erD.low:HasFocus(), "and lets go of the box")
grp.inGroup, grp.leaders.player = true, true
V.edit.scripts.OnClick(V.edit)
erD = V.editor.rows[4]
erD.low:SetFocus() erD.low:SetText("8")
sent = {}
V.send.scripts.OnClick(V.send)
eq(Prog:Own("test-s2", "Cowfee").bosses[9104] and Prog:Own("test-s2", "Cowfee").bosses[9104].low, 8, "Send to team keeps a number still being typed")
check(#sent == 1 and sent[1].text:find("9104:8:8:1", 1, true), "and sends it")
-- Tab moves on to the next box, then the next row
local erA, erB = V.editor.rows[1], V.editor.rows[2]
erA.low:SetFocus()
erA.low.scripts.OnTabPressed(erA.low)
check(erA.high:HasFocus() and not erA.low:HasFocus(), "Tab: low to high")
erA.high.scripts.OnTabPressed(erA.high)
erA.nights.scripts.OnTabPressed(erA.nights)
check(erB.low:HasFocus(), "the last box of a row to the next row's first")
erB.low:ClearFocus()
-- a season picked while typing keeps the number for the season it was typed for
erB.high:SetFocus() erB.high:SetText("15")
V.season.opts.set("test-s1")
eq(Prog:Own("test-s2", "Cowfee").bosses[9102].high, 15, "another season picked: the typed number is saved first")
V.season.opts.set("test-s2")
grp.inGroup, grp.leaders = false, {}
-- rows that hold text follow the text size
TEXT_H = 12
for _, fn in ipairs(UI.fontListeners) do fn() end
local function lineGap() local a1, a2 for _, fs in ipairs(V.list) do if fs.shown and fs.entry then if not a1 then a1 = fs.point[3] elseif not a2 then a2 = fs.point[3] end end end return a1 and a2 and (a1 - a2) end
eq(lineGap(), 16, "the First kills lines at 12 pt text: 12 + 4")
TEXT_H = 22
for _, fn in ipairs(UI.fontListeners) do fn() end
eq(lineGap(), 26, "and at 22 pt: 22 + 4")
check(V.rowH >= 24, "a chart row is never under its text (" .. V.rowH .. ")")
V.edit.scripts.OnClick(V.edit)
eq(V.editRowH .. " " .. V.editor.rows[1].low.h, "34 30", "the edit table's rows and boxes at 22 pt")
V.edit.scripts.OnClick(V.edit)
TEXT_H = 12
for _, fn in ipairs(UI.fontListeners) do fn() end
V.edit.scripts.OnClick(V.edit)
eq(V.editRowH .. " " .. V.editor.rows[1].low.h, "24 20", "and back at 12 pt")
V.edit.scripts.OnClick(V.edit)
-- bars follow a theme change
local seg = V.rows[1].segs[1]
UI.SwitchTheme("midnight")
local good = CRT.PALETTE.good
check(seg.colorTex and math.abs(seg.colorTex[1] - good[1]) < 0.01 and math.abs(seg.colorTex[2] - good[2]) < 0.01, "a theme change repaints the actual bars")
UI.SwitchTheme("blizzard")
-- a plan for a team you don't have: picked, shown beside your kills from all raids
grp.leaders.Lead = true
hear(Prog.Messages("test-s2", "Night Shift", leadPlan)[1], "Lead-Realm")
grp.leaders.Lead = nil
local nsOpt = false
for _, o in ipairs(V.scope.opts.options()) do if o.key == "Night Shift" then nsOpt = true end end
check(nsOpt, "a team you don't have is in the Team list when it has a plan")
local scopeBefore = S:Scope()
V.scope.opts.set("Night Shift")
eq(V.scope.opts.get(), "Night Shift", "picking it shows it")
eq(S:Scope(), scopeBefore, "and leaves the Team filter as it was, not Before teams")
check(V.status.text:find("Your kills from all raids: you don't have the team Night Shift.", 1, true), "the status says the kills are from all raids (" .. tostring(V.status.text) .. ")")
eq(V.weeks.opts.get(), 20, "its plan")
eq(V.rows[1].actualText.text, "5 pulls · 4 nights", "your kills from all raids (the other team's night counted)")
V.scope.opts.set("Cowfee")
check(V.scope.opts.get() == "Cowfee" and not V.status.text:find("all raids", 1, true), "back on your team")
-- a boss with pulls but no night known (no start time): its text after the name column, no error
S:Record({ encounterID = 9104, name = "Zeta", difficultyID = 16, length = 100, kill = false, deaths = {} })
PP.Refresh()
local r4b = V.rows[4]
check(r4b.actualText.shown and r4b.actualText.text == "1 pull · 0 nights so far", "pulls with no night: the text shows (" .. tostring(r4b.actualText.text) .. ")")
check(r4b.actualText.point and r4b.actualText.point[4] >= 150, "after the name column")

-- 10. The .toc and the help -----------------------------------------------------------------------------------------------
local iP, iD, iC = tocSrc:find("SeasonStats\\\\Progression.lua", 1, true), tocSrc:find("SeasonStats\\\\Data.lua", 1, true), tocSrc:find("CRT_Core\\\\Comm.lua", 1, true)
local iPP, iPage = tocSrc:find("SeasonStats\\\\ProgressionPage.lua", 1, true), tocSrc:find("SeasonStats\\\\Page.lua", 1, true)
check(iP and iD and iC and iP > iD and iP > iC, "Progression.lua after the counters and CRT.Comm")
check(iPP and iPage and iPP < iPage and iPP > iP, "ProgressionPage.lua before Page.lua")
check((helps["Season Stats"] or ""):find("Progression", 1, true), "the page's (?) explains Progression")
for _, src in ipairs({ progSrc, progPageSrc }) do
  check(src:find("local TEXT = CRT.Locale", 1, true) ~= nil, "wording in a TEXT table")
  check(not src:find("%x%x%x%x%x%x\\"") , "no colours of its own")
  for _, name in ipairs({ "Nek", "Midnight", "Explorers" }) do check(not src:find(name, 1, true), "no season facts: " .. name) end
end

print(string.format("%d passed, %d failed", passes, fails))
if fails > 0 then error("failures") end
`;
const dir = process.argv[2];
if (lauxlib.luaL_loadstring(L, to_luastring(harness)) !== lua.LUA_OK) { console.error(lua.lua_tojsstring(L, -1)); process.exit(1); }
const files = ['CRT_Modules/Timeline/Data.lua', 'CRT_Data/Bosses/Registry.lua', 'CRT_Modules/Late/Data.lua', 'CRT_Modules/Tattlebot/Data.lua',
  'CRT_Modules/Loot/Store.lua', 'CRT_Modules/SeasonStats/Data.lua', 'CRT_Modules/SeasonStats/RecapData.lua', 'CRT_Core/Comm.lua',
  'CRT_Modules/SeasonStats/Progression.lua', 'CRT_Core/UI/CodeBox.lua', 'CRT_Modules/SeasonStats/Export.lua', 'CRT_Modules/SeasonStats/RecapPage.lua',
  'CRT_Modules/SeasonStats/ProgressionPage.lua', 'CRT_Modules/SeasonStats/Page.lua', 'CowfeeRaidTools.toc', 'CRT_Modules/Timeline/Reference.lua',
  'CRT_Modules/Timeline/AbilityTip.lua', 'CRT_Core/Core.lua'];
for (const f of files) {
  const p = path.join(dir, f);
  lua.lua_pushstring(L, to_luastring(fs.existsSync(p) ? fs.readFileSync(p, 'utf8') : 'error("missing ' + f + '")'));
}
if (lua.lua_pcall(L, files.length, 0, 0) !== lua.LUA_OK) { console.error('LUA ERROR:', lua.lua_tojsstring(L, -1)); process.exit(1); }
