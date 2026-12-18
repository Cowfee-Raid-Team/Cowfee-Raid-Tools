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
// CRTDB.longTerm.progression with its Core.lua default; the .toc order. Since #1341: the staircase of actual bars from
// a real season's kills, the boss order (Up and Down, plan text v3), numbers only in the bars and above them, the
// Chart and First kills sub-tabs (switching while editing keeps what was typed), the first chart row inside the box,
// and the pop-out window (SeasonStats/ProgressionWindow.lua: UI.Window, its title, following the plan and the picks,
// its layout at several sizes and text sizes, its minimum size), drawn by the shared SeasonStats/ProgressionChart.lua.
// Usage: node run_season_progress.js <addon folder>
const fs = require('fs');
const path = require('path');
const themeLua = require('./theme_stub');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);
const harness = themeLua(process.argv.slice(2)) + `
local timelineSrc, registrySrc, lateSrc, tattleSrc, lootSrc, dataSrc, recapDataSrc, commSrc, progSrc, codeBoxSrc, exportSrc, recapPageSrc, progPageSrc, pageSrc, tocSrc, referenceSrc, abilityTipSrc, coreSrc, s2Src, s3Src, chartSrc, winSrc = ...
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
-- C_Timer.After keeps its callbacks in TIMERS (globals: the main chunk is at Lua's 200 locals): flushTimers() runs them
TIMERS = {}
function flushTimers() local list = TIMERS TIMERS = {} for _, fn in ipairs(list) do fn() end return #list end
C_Timer = { After = function(_, fn) TIMERS[#TIMERS + 1] = fn end, NewTicker = function() return { Cancel = function() end } end }
C_DateAndTime = { GetSecondsUntilWeeklyReset = function() return 3 * DAY end }
FormatShortDate = function(d, m, y) return string.format("%02d/%02d/%02d", m, d, y) end
-- the page's text face: its size follows TEXT_PT (the bar text steps down from it to fit)
CRTFontSmall = { GetFont = function() return "Fonts\\\\F.TTF", TEXT_PT or 12, "" end }
local region = 1
GetCurrentRegion = function() return region end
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
      GetStringWidth = function(self) return #plain(self.text or "") * 6 * (self.fontSize or 12) / 12 end,
      SetFont = function(self, path, size) self.fontSize = size end,
      GetStringHeight = function() return TEXT_H or 12 end,
      GetParent = function(self) return self.parent end,
      GetFrameLevel = function(self) return self.level or (self.parent and self.parent.GetFrameLevel and self.parent:GetFrameLevel() + 1) or 1 end,
      SetFrameLevel = function(self, n) self.level = n end,
    })[k]
    if m then return m end
    if type(k) == "string" and k:match("^%u") then return function() end end
    return nil
  end })
end
local made = {}
CreateFrame = function(kind, name, parent, template) local f = mock() f.kind, f.template = kind, template f.parent = parent f.name = name made[#made + 1] = f if parent and parent.kids then parent.kids[#parent.kids + 1] = f end return f end
UIParent = mock()

local helps, pages, dropdowns, sliders, buttons, fontHooks, windows = {}, {}, {}, {}, {}, {}, {}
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
  -- UI.Window: the frame, its content area (inset 8, a 30 title, 8 + a 16 grip under it) and title; a pop-out keeps
  -- its size within its minimums, as the helper's SetResizeBounds and Place do
  Window = function(name, opts) local f = mock() f.shown = false f.name, f.opts = name, opts windows[#windows + 1] = f
    f.content = CreateFrame("Frame", nil, f)
    f.strip = { SetTitle = function(_, t) f.title = t end, SetHelp = function() end }
    f.SetSize = function(self, w, h) if opts.kind == "popout" then w = math.max(opts.minWidth or 360, w) h = math.max(opts.minHeight or 220, h) end
      self.w, self.h = w, h self.content.w, self.content.h = w - 16, h - 30 - 8 - 16
      if self.scripts.OnSizeChanged then self.scripts.OnSizeChanged(self) end end
    f.Place = function(self) local s = opts.saved and opts.saved() or {} self:SetSize(s.width or opts.width or 640, s.height or opts.height or 420) end
    f:Place()
    return f end,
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
-- a plan saved before the difficulties (bosses on the plan, a start date) is the Mythic plan from week 1
-- v3 (#1341): each difficulty's boss order after its kills, empty for the route's
eq(textA, "v3;w16;n2;gnh:1;b;k;o;gmythic:1;b9101:45:65:2,9102:11:11:1;k;o", "the plan as text (v3): each difficulty, bosses in ID order")
local back = Prog.Parse(textA)
local backM = back and Prog.GroupPlan(back, "mythic")
check(back and back.weeks == 16 and back.perWeek == 2 and back.start == nil, "read back: weeks and nights; no start date in the plan")
check(backM and backM.startWeek == 1 and backM.bosses[9101].low == 45 and backM.bosses[9101].high == 65 and backM.bosses[9101].nights == 2 and backM.bosses[9102].high == 11, "and every boss")
eq(Prog.Serialise(back), textA, "a round trip gives the same text")
-- v1, as #1338 saved and sent it, still reads: the Mythic plan from week 1, its start date ignored
local v1 = Prog.Parse("v1;w16;n2;s2026-12-01;b9101:45:65:2")
local v1M, v1H = v1 and Prog.GroupPlan(v1, "mythic"), v1 and Prog.GroupPlan(v1, "nh")
check(v1M and v1M.startWeek == 1 and v1M.bosses[9101].high == 65, "a v1 plan is the Mythic plan from week 1")
check(v1H and next(v1H.bosses) == nil and v1H.startWeek == 1, "with no Normal/Heroic plan")
check(v1 and v1.start == nil, "its start date isn't kept")
-- both difficulties, start weeks and entered kills (pulls and nights optional)
local function killAt(k) return Prog.KillTime(k) end
local two = { weeks = 20, perWeek = 3, groups = {
  nh = { startWeek = 1, bosses = { [9101] = { low = 3, high = 5, nights = 1 } }, kills = { [9101] = { at = killAt("2026-08-20"), pulls = 4 } } },
  mythic = { startWeek = 3, bosses = { [9101] = { low = 40, high = 65, nights = 2 } }, kills = { [9101] = { at = killAt("2026-09-11"), pulls = 5, nights = 2 }, [9102] = { at = killAt("2026-09-12") } } } } }
local textB = Prog.Serialise(two)
eq(textB, "v3;w20;n3;gnh:1;b9101:3:5:1;k9101:2026-08-20:4:-;o;gmythic:3;b9101:40:65:2;k9101:2026-09-11:5:2,9102:2026-09-12:-:-;o", "both difficulties with their start weeks and kills")
-- v2, as #1340 sent it, still reads: no boss order
local v2B = Prog.Parse("v2;w20;n3;gnh:1;b9101:3:5:1;k9101:2026-08-20:4:-;gmythic:3;b9101:40:65:2;k9101:2026-09-11:5:2,9102:2026-09-12:-:-")
check(v2B and Prog.GroupPlan(v2B, "mythic").bosses[9101].high == 65 and Prog.GroupPlan(v2B, "nh").kills[9101].pulls == 4 and #Prog.GroupPlan(v2B, "mythic").order == 0, "a v2 plan still reads, with the route's order")
eq(Prog.Serialise(v2B), textB, "and writes back as v3")
-- the boss order round trip: kept, cleaned (each ID once), and a v2 text with an o part isn't a plan
local ordered = { weeks = 16, perWeek = 2, groups = { mythic = { startWeek = 3, bosses = {}, kills = {}, order = { 9103, 9101, 9103, 9102 } } } }
local textO = Prog.Serialise(ordered)
check(textO:find(";gmythic:3;b;k;o9103,9101,9102$") ~= nil, "the order in the text, each boss once (" .. textO .. ")")
local backO = Prog.Parse(textO)
eq(table.concat(Prog.GroupPlan(backO, "mythic").order, ","), "9103,9101,9102", "and read back")
eq(Prog.Serialise(backO), textO, "a v3 round trip with an order gives the same text")
eq((Prog.Parse("v2;w16;n2;gnh:1;b;k;o9101;gmythic:1;b;k;o")), nil, "a v2 text with an order part: not a plan")
local backB = Prog.Parse(textB)
local bH, bM = Prog.GroupPlan(backB, "nh"), Prog.GroupPlan(backB, "mythic")
check(bH.startWeek == 1 and bH.bosses[9101].high == 5 and bH.kills[9101].pulls == 4 and bH.kills[9101].nights == nil, "Normal/Heroic read back")
check(bM.startWeek == 3 and bM.kills[9101].at == killAt("2026-09-11") and bM.kills[9101].nights == 2 and bM.kills[9102].pulls == nil, "Mythic read back, kills at 20:00 on their day")
eq(os.date("%H", bM.kills[9101].at), "20", "an entered kill is at 20:00")
eq(Prog.Serialise(backB), textB, "a v2 round trip gives the same text")
eq((Prog.Parse(textB .. "x")), nil, "text after the groups: not a plan")
local odd = Prog.Parse("v2;w16;n2;graid:2;b9101:1:1:1;k;gmythic:2;b;k9101:2026-02-30:5:-")
check(odd and odd.groups.raid == nil and Prog.GroupPlan(odd, "mythic").kills[9101] == nil, "an unknown difficulty and a date that doesn't exist are left out")
-- received kills after today, or well before the season's start, are dropped; encounter IDs are 1 to 9 digits
local future = Prog.Parse("v2;w16;n2;gnh:1;b;k;gmythic:1;b;k9101:2999-01-01:-:-,9102:2026-12-18:5:-")
check(future and Prog.GroupPlan(future, "mythic").kills[9101] == nil and Prog.GroupPlan(future, "mythic").kills[9102] ~= nil, "a kill dated 2999 is dropped, today's kept")
local early = Prog.Parse("v2;w16;n2;gnh:1;b;k;gmythic:1;b;k9101:2026-08-01:-:-,9102:2026-08-12:-:-", "2026-08-18")
check(early and Prog.GroupPlan(early, "mythic").kills[9101] == nil and Prog.GroupPlan(early, "mythic").kills[9102] ~= nil, "with the season's start: a kill weeks before it dropped, a few days before kept")
-- received kills: a day of slack for a sender whose day has already rolled over
local tomorrowPlan = Prog.Parse("v2;w16;n2;gnh:1;b;k;gmythic:1;b;k9101:2026-12-19:-:-,9102:2026-12-20:-:-")
check(Prog.GroupPlan(tomorrowPlan, "mythic").kills[9101] ~= nil and Prog.GroupPlan(tomorrowPlan, "mythic").kills[9102] == nil, "received: tomorrow kept, the day after dropped")
local longID = Prog.Parse("v2;w16;n2;gnh:1;b;k;gmythic:1;b1234567890:1:1:1,123456789:1:1:1;k1234567890:2026-12-01:-:-")
local lm = longID and Prog.GroupPlan(longID, "mythic")
check(lm and lm.bosses[1234567890] == nil and lm.bosses[123456789] ~= nil and lm.kills[1234567890] == nil, "a 10-digit encounter ID is dropped, 9 digits kept")
local v1Long = Prog.Parse("v1;w16;n2;s2026-12-01;b99999999999:1:1:1")
check(v1Long and next(Prog.GroupPlan(v1Long, "mythic").bosses) == nil, "and in a v1 plan")
eq(Prog.Hash(textA), CRT.Comm.Fingerprint(textA), "the hash is the shared fingerprint")
check(Prog.Hash(textA) ~= Prog.Hash(textA:gsub("45", "46")), "a changed plan has another hash")
eq((Prog.Parse("v1;w16;n2;s2026-12-0")), nil, "a cut-off plan isn't read")
eq((Prog.Parse("v4;w16;n2;gmythic:1;b;k;o")), nil, "a newer version isn't read")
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

-- typed dates: the game's short date (month first here), m/d/yy, year first, day and month only; bad ones refused
eq(Prog.DateOrder(), "mdy", "the short date's order, read from FormatShortDate")
eq(Prog.ParseDate("9/25/26"), "2026-09-25", "m/d/yy")
eq(Prog.ParseDate(" 09/25/2026 "), "2026-09-25", "with a four-digit year and spaces")
eq(Prog.ParseDate("2026-09-25"), "2026-09-25", "year first")
eq(Prog.ParseDate("9/25"), "2026-09-25", "no year: this year")
eq(Prog.ParseDate("12/25"), "2025-12-25", "no year, ahead of today: last year")
for _, bad in ipairs({ "", "13/45/26", "2/30/26", "next week", "9/25/26/1", "9", "9/25/123" }) do
  eq(Prog.ParseDate(bad), nil, "not a date: '" .. bad .. "'")
end
local euDate = FormatShortDate
FormatShortDate = function(d, m, y) return string.format("%02d/%02d/%02d", d, m, y) end
eq(Prog.DateOrder() .. " " .. tostring(Prog.ParseDate("25/9/26")), "dmy 2026-09-25", "the European form: day first")
eq(Prog.ParseDate("9/25/26"), "2026-09-25", "and m/d/yy still reads when day first can't")
FormatShortDate = euDate
-- a first kill can't be after today, nor well before the season's start
local futureKey, why = Prog.ParseDate("12/19/26")
eq(tostring(futureKey) .. " " .. tostring(why), "nil future", "tomorrow: refused as after today")
eq(Prog.ParseDate("12/18/26"), "2026-12-18", "today reads")
local earlyKey, whyEarly = Prog.ParseDate("8/1/26", "2026-08-18")
eq(tostring(earlyKey) .. " " .. tostring(whyEarly), "nil early", "weeks before the season's start: refused")
eq(Prog.ParseDate("8/12/26", "2026-08-18"), "2026-08-12", "a few days before it reads")
eq(select(2, Prog.ParseDate("13/45/26")), "bad", "not a date at all")

-- the season's start: season data, by region (3 is Europe, any other the US); none without it
B:Season({ key = "test-s9", name = "Sample Season", order = 9, starts = { us = "2026-08-18", eu = "2026-08-19" }, raids = {} })
B:Season({ key = "test-s8", name = "Bad Start", order = 8, starts = { us = "Aug 18" }, raids = {} })
local function day(t) return t and os.date("%Y-%m-%d %H", t) or "nil" end
eq(day(B:SeasonStart("test-s9")), "2026-08-18 12", "the US start, at local noon")
region = 3
eq(day(B:SeasonStart("test-s9")), "2026-08-19 12", "Europe's start")
region = 2
eq(day(B:SeasonStart("test-s9")), "2026-08-18 12", "another region: the US date")
region = 1
eq(B:SeasonStart("test-s2"), nil, "a season with no start dates")
eq(B:SeasonStart("test-s8"), nil, "a start that isn't a date")
eq(B:SeasonStart("nope"), nil, "a season that isn't there")
local effS = Prog.Effective(nil, "test-s9", "Cowfee")
eq(effS.start .. " " .. effS.startFrom, "2026-08-18 season", "a plan's week 1 is the season's start")
check(s2Src:find('starts = { us = "2026-08-18", eu = "2026-08-19" }', 1, true) ~= nil, "Midnight Season 2 starts 2026-08-18 (EU the next day)")
check(s3Src:find('starts = { us = "2027-02-16", eu = "2027-02-17" }', 1, true) ~= nil and s3Src:find("TBD", 1, true) ~= nil, "Midnight Season 3's dates, marked TBD")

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
-- the staircase (#1341): each kill's bar ends on its night and starts the night after the kill before it; CRT's nights
-- with pulls no longer place it
check(g.actual.killed and g.actual.pulls == 5 and g.actual.nights == 2, "Gamma: killed, 5 pulls, 2 nights on the staircase")
eq(#g.actual.runs .. ":" .. g.actual.runs[1].from .. "-" .. g.actual.runs[1].to, "1:3-4", "one bar from the night after Delta's kill (3) to its own (4)")
check(d.actual.killed and d.actual.pulls == 2 and d.actual.nights == 2 and d.actual.from == 1 and d.actual.to == 2, "Delta: the first kill, from the start week's first night to night 2")
check(e.actual and not e.actual.killed and e.actual.pulls == 4 and e.actual.nights == 1 and e.actual.from == 5 and e.actual.to == 5, "Epsilon: in progress, 4 pulls so far, from the night after the last kill to its last pull night (5)")
eq(z.actual, nil, "Zeta: never pulled, no actual bar")
local scopeAll = Prog.Rows("test-s2", "mythic", "all", eff)
eq(scopeAll[1].counters.pulls, 7, "All counts the other team's pull too")

-- entered kills: one wins over what CRT recorded; nights its own, else CRT's up to the kill, else from the kill before
local withKills = { weeks = 16, perWeek = 2, groups = { mythic = { startWeek = 1, bosses = {}, kills = {
  [9101] = { at = Prog.KillTime(key(12, 8)), pulls = 40 },               -- CRT: 3 pulls 12-01, 1 on 12-08 (2 nights)
  [9103] = { at = Prog.KillTime(key(12, 17)), pulls = 60, nights = 3 },  -- its own nights
  [9104] = { at = Prog.KillTime(key(12, 22)) } } } } }                  -- never pulled, no pulls typed
local effK = Prog.Effective(withKills, "test-s2", "Cowfee")
local rk = Prog.Rows("test-s2", "mythic", "Cowfee", effK)
local gk, dk, ek, zk = rk[1].actual, rk[2].actual, rk[3].actual, rk[4].actual
check(gk.killed and gk.entered and gk.pulls == 40 and gk.killAt == Prog.KillTime(key(12, 8)), "an entered kill wins: its pulls and date over CRT's (5 pulls, 12-10)")
eq(gk.killIndex .. " " .. gk.nights .. " " .. gk.from .. "-" .. gk.to, "3 1 3-3", "the staircase: the night after Delta's kill (2) to its own (3)")
check(dk.killed and not dk.entered and dk.pulls == 2, "a boss with no entry keeps CRT's kill")
eq(ek.nights .. " " .. ek.from .. "-" .. ek.to .. " " .. ek.pulls, "3 4-6 60", "nights typed in: 3, the bar to the kill's night 6")
check(zk.killed and zk.pulls == nil, "a kill with no pulls typed and none recorded")
eq(zk.killIndex .. " " .. zk.nights .. " " .. zk.from .. "-" .. zk.to, "7 1 7-7", "from the night after the kill before (Epsilon, night 6)")
-- a kill far after the plan's start: nights never run past the plan's weeks * nights a week
local farEff = { weeks = 16, perWeek = 2, start = "2020-01-01" }
local far = Prog.Actual(nil, farEff, Prog.Slots(2, farEff.start), { at = Prog.KillTime(key(12, 15)) }, 0)
eq(far.nights .. " " .. #far.keys, "32 32", "nights clamped to the plan's 32")
local lonely = Prog.Actual(nil, effK, Prog.Slots(2, effK.start), { at = Prog.KillTime(key(12, 15)) }, 0)
eq(lonely.nights .. " " .. lonely.from, "5 1", "the first kill: every night from the plan's start up to it")
local sk = Prog.Summary(rk, effK, "mythic")
eq(sk.killed .. " " .. sk.pulls, "4 102", "the Killed card counts entered kills: 40 + 2 + 60 + none")
-- a plan per difficulty: Mythic from week 3, the weeks before it left out of Fits
local perGroup = { weeks = 16, perWeek = 2, groups = { nh = { startWeek = 1, bosses = { [9101] = { low = 5, high = 5, nights = 1 } } },
  mythic = { startWeek = 3, bosses = { [9101] = { low = 40, high = 65, nights = 2 }, [9102] = { low = 10, high = 10, nights = 1 } } } } }
local effG = Prog.Effective(perGroup, "test-s2", "Cowfee")
local rM, rH = Prog.Rows("test-s2", "mythic", "Cowfee", effG), Prog.Rows("test-s2", "nh", "Cowfee", effG)
eq(rM[1].plan.from .. "-" .. rM[1].plan.to .. " " .. rM[2].plan.from, "5-6 7", "Mythic's plan bars start on week 3's first night (5)")
eq(rH[1].plan.from .. " " .. tostring(rH[2].plan), "1 nil", "Normal/Heroic has its own plan from night 1")
local sG = Prog.Summary(rM, effG, "mythic")
eq(sG.total .. " " .. sG.startWeek .. " " .. sG.planned, "28 3 3", "Fits counts the nights from week 3 to the end: 14 weeks of 2")
eq(Prog.Summary(rH, effG, "nh").total, 32, "Normal/Heroic: all 32")
eq(Prog.GroupPlan({ groups = {} }, "mythic").startWeek .. Prog.GroupPlan({ groups = {} }, "nh").startWeek, "31", "new plans: Mythic starts week 3, Normal/Heroic week 1")
eq(Prog.GroupPlan({ weeks = 4, groups = { mythic = { startWeek = 9 } } }, "mythic").startWeek, 4, "a start week stays within the season")
-- editing an old plan moves its bosses into the Mythic plan from week 1
local old = { weeks = 16, start = key(12, 1), bosses = { [9101] = { low = 3, high = 6, nights = 2 } } }
local og = Prog.EditGroup(old, "nh")
check(og.startWeek == 1 and old.groups.mythic.startWeek == 1 and old.groups.mythic.bosses[9101].high == 6, "an old plan's bosses become Mythic's, from week 1")
check(old.bosses[9101] ~= nil and old.start == key(12, 1), "and its old fields are left as they were")
-- the First kills table: route order, # by kill order, the plan's last night, ahead or behind
local tk = Prog.Table(rk, effK, Prog.Slots(2, effK.start))
eq(tk[1].name .. tk[1].n .. " " .. tk[2].name .. tk[2].n .. " " .. tk[3].name .. tk[3].n .. " " .. tk[4].name .. tk[4].n, "Gamma2 Delta1 Epsilon3 Zeta4", "route order, numbered by kill order")
check(tk[1].entered and not tk[2].entered, "entered kills marked")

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

-- 5b. The staircase (#1341), from a real season's first kills: season start Tuesday 8/18, a Thursday and Friday
-- schedule, Mythic from week 3 (night 5). Each bar starts the night after the kill before it (the same night when both
-- fell on one night), ends on its own kill's night, and never starts before the one before it.
do
B:Season({ key = "test-s7", name = "Stair Season", order = 7, starts = { us = "2026-08-18", eu = "2026-08-19" },
  raids = { { key = "r7", name = "Raid Seven", bosses = { 9201, 9202, 9203, 9204, 9205, 9206, 9207 } } } })
for i, n in ipairs({ "One", "Two", "Three", "Four", "Five", "Six", "Seven" }) do B:Register({ encounterID = 9200 + i, name = n, season = "test-s7" }) end
local daysBefore = CRT.db.late.days
CRT.db.late.days = { [5] = true, [6] = true }
local stairKills = { [9201] = "2026-09-11", [9202] = "2026-09-12", [9203] = "2026-09-25", [9204] = "2026-10-02",
  [9205] = "2026-10-22", [9206] = "2026-11-12", [9207] = "2026-12-11" }
local function stairPlan(extra)
  local kills = {}
  for id, d in pairs(stairKills) do kills[id] = { at = Prog.KillTime(d) } end
  for id, k in pairs(extra or {}) do kills[id] = k end
  return { weeks = 20, perWeek = 2, groups = { mythic = { startWeek = 3, bosses = {}, kills = kills } } }
end
local effSt = Prog.Effective(stairPlan(), "test-s7", "Cowfee")
eq(effSt.start .. " " .. table.concat(Prog.Slots(2, effSt.start), ","), "2026-08-18 2,3", "the season's Tuesday start, Thursday and Friday nights")
local rSt = Prog.Rows("test-s7", "mythic", "Cowfee", effSt)
local spans = {}
for _, row in ipairs(rSt) do spans[#spans + 1] = row.actual.from .. "-" .. row.actual.to end
eq(table.concat(spans, " "), "5-8 8-8 9-12 13-14 15-19 20-25 26-34", "the staircase: Saturday's kill on Friday's night (8), so it starts there too")
for i = 2, #rSt do
  local a, b = rSt[i - 1].actual, rSt[i].actual
  check(b.from >= a.to and (b.from == a.to + 1 or b.from == a.to), "bar " .. i .. " starts the night after the one before ends, or on it (one night)")
end
eq(rSt[1].actual.nights .. " " .. rSt[2].actual.nights .. " " .. rSt[7].actual.nights, "4 1 9", "nights: the staircase's count")
check(rSt[5].actual.killIndex == 19 and rSt[7].actual.killIndex == 34, "each bar ends on its kill's night")
local tSt = Prog.Table(rSt, effSt, Prog.Slots(2, effSt.start))
eq(tSt[3].nights .. " " .. tSt[6].nights, "4 6", "the First kills table's Nights: the staircase's")
-- entered nights win, but never before the kill before it's night
local rN = Prog.Rows("test-s7", "mythic", "Cowfee", Prog.Effective(stairPlan({ [9203] = { at = Prog.KillTime("2026-09-25"), nights = 2 }, [9205] = { at = Prog.KillTime("2026-10-22"), nights = 10 } }), "test-s7", "Cowfee"))
eq(rN[3].actual.from .. "-" .. rN[3].actual.to .. " " .. rN[3].actual.nights, "11-12 2", "entered 2 nights: the bar's last 2 nights")
eq(rN[5].actual.from .. "-" .. rN[5].actual.to .. " " .. rN[5].actual.nights, "14-19 6", "entered 10: never before the kill before it's night (14); Nights shows the 6 drawn")
check(rN[3].actual.nightsEntered and not rN[5].actual.nightsEntered, "the entered count marked only where it is used as is")
local tN = Prog.Table(rN, Prog.Effective(stairPlan(), "test-s7", "Cowfee"), Prog.Slots(2, "2026-08-18"))
STAIR = { tN = tN, eff = effSt, slots = slSt } -- checked on the table's cells once the drawing is loaded (section 9)
-- a boss counted killed with no kill time: numbered after the dated kills, its tooltip says the date isn't known
local undated = { { encounterID = 1, name = "Undated", actual = { killed = true, pulls = 9, nights = 1 } },
  { encounterID = 2, name = "Dated", actual = { killed = true, pulls = 3, nights = 1, killAt = Prog.KillTime("2026-09-11") } } }
local ko = Prog.KillOrder(undated)
eq(ko[1].name .. ko[1].n .. " " .. ko[2].name .. ko[2].n, "Dated1 Undated2", "a kill with no date: numbered after the dated ones")
STAIR.undated = undated
-- a kill in the shaded weeks: starts and ends on the start week's first night
local rE = Prog.Rows("test-s7", "mythic", "Cowfee", Prog.Effective({ weeks = 20, perWeek = 2, groups = { mythic = { startWeek = 3, bosses = {}, kills = { [9201] = { at = Prog.KillTime("2026-08-20") } } } } }, "test-s7", "Cowfee"))
eq(rE[1].actual.from .. "-" .. rE[1].actual.to, "5-5", "a kill before the start week: on its first night, never in the shaded weeks")
-- in progress: from the night after the last kill to its last pulled night, or today's when none is known
local slSt = Prog.Slots(2, effSt.start)
local prog1 = Prog.Actual({ pulls = 9, nights = { ["2026-12-17"] = { pulls = 9 } } }, effSt, slSt, nil, 34, 4)
eq(prog1.from .. "-" .. prog1.to .. " " .. prog1.nights .. " " .. tostring(prog1.killed), "35-35 1 false", "in progress: the night after the last kill (34) to its last pull night")
local prog2 = Prog.Actual({ pulls = 3 }, effSt, slSt, nil, 34, 4)
eq(prog2.from .. "-" .. prog2.to, "35-36", "with no night known: to today's night (Friday 12/18)")
local prog3 = Prog.Actual({ pulls = 3, nights = { ["2026-09-01"] = { pulls = 3 } } }, effSt, slSt, nil, 8, 4)
eq(prog3.from .. "-" .. prog3.to, "9-9", "pulls before the last kill: at least one night, after it")
-- the boss order: Up and Down save it; the rows, the plan bars and the First kills table follow it
CRT.db.longTerm.progression = { own = {}, shared = {}, use = {} }
Prog:SetBoss("test-s7", "Cowfee", 9201, 10, 10, 2, "mythic")
Prog:SetBoss("test-s7", "Cowfee", 9203, 20, 20, 3, "mythic")
local ids = {}
for _, row in ipairs(Prog.Rows("test-s7", "mythic", "Cowfee", Prog.Effective(Prog:Own("test-s7", "Cowfee"), "test-s7", "Cowfee"))) do ids[#ids + 1] = row.encounterID end
eq(table.concat(ids, ","), "9201,9202,9203,9204,9205,9206,9207", "no order yet: the route's")
local moved = Prog:MoveBoss("test-s7", "Cowfee", "mythic", ids, 9203, -1)
moved = Prog:MoveBoss("test-s7", "Cowfee", "mythic", moved, 9203, -1)
eq(table.concat(Prog.GroupPlan(Prog:Own("test-s7", "Cowfee"), "mythic").order, ","), "9203,9201,9202,9204,9205,9206,9207", "Up twice: Three first, saved")
eq(table.concat(Prog:MoveBoss("test-s7", "Cowfee", "mythic", moved, 9203, -1), ","), table.concat(moved, ","), "Up on the first: no change")
check(#Prog.GroupPlan(Prog:Own("test-s7", "Cowfee"), "nh").order == 0, "Normal/Heroic keeps its own order")
local effO = Prog.Effective(Prog:Own("test-s7", "Cowfee"), "test-s7", "Cowfee")
local rO = Prog.Rows("test-s7", "mythic", "Cowfee", effO)
eq(rO[1].name .. " " .. rO[2].name, "Three One", "the rows follow the order")
eq(rO[1].plan.from .. "-" .. rO[1].plan.to .. " " .. rO[2].plan.from .. "-" .. rO[2].plan.to, "5-7 8-9", "and the plan bars, one after another in it")
eq(Prog.Table(rO, effO, Prog.Slots(2, effO.start))[1].name, "Three", "and the First kills table")
local wireO = Prog.Serialise(effO)
check(wireO:find(";o9203,9201,9202,9204,9205,9206,9207$") ~= nil, "the order goes with the plan (" .. wireO .. ")")
check(Prog.Parse(wireO) and Prog.GroupPlan(Prog.Parse(wireO), "mythic").order[1] == 9203, "and comes back")
CRT.db.late.days = daysBefore
CRT.db.longTerm.progression = { own = {}, shared = {}, use = {} }
end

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
local wire = "v3;w16;n2;gnh:1;b;k;o;gmythic:3;b9101:3:6:2,9102:11:11:1;k;o"
eq(m and m.text, "test-s2|Cowfee|" .. Prog.Hash(wire) .. "|1|1|" .. wire, "season, team, hash, part, parts, plan")
local ownPlan = Prog:Own("test-s2", "Cowfee")
check(ownPlan.start == nil and ownPlan.perWeek == 2, "the nights a week it was sent with are kept, no start date")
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
local gotM = got and Prog.GroupPlan(got.plan, "mythic")
check(gotM and gotM.bosses[8030] and gotM.bosses[8030].high == 40, "parts in any order make the plan")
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
assert(load(chartSrc, "SeasonStats/ProgressionChart.lua"))("CowfeeRaidTools", CRT)
assert(load(progPageSrc, "SeasonStats/ProgressionPage.lua"))("CowfeeRaidTools", CRT)
assert(load(winSrc, "SeasonStats/ProgressionWindow.lua"))("CowfeeRaidTools", CRT)
do
  local Dr = CRT.SeasonProgressChart
  eq(plain(Dr.TableCells(STAIR.tN[3]).nights) .. "|" .. plain(Dr.TableCells(STAIR.tN[5]).nights), "2 (entered)|6", "the Nights column: (entered) only when used as is")
  eq(Dr.TipLines(STAIR.undated[1], STAIR.eff, STAIR.slots)[2], "Killed, date not recorded", "a kill with no date: its tooltip says the date isn't known")
  eq(plain(Dr.TableCells({ name = "Undated", status = "killed", pulls = 9, nights = 1 }).kill), "Killed", "and its First kill cell says Killed")
end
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
-- the settings row: only in Edit plan, no Starts date row
check(not V.weeks.shown and not V.perWeek.shown and not V.startWeek.shown, "the settings row is hidden outside Edit plan")
check(V.earlier == nil and V.later == nil and V.startDate == nil, "no Starts date or -/+ steppers")
eq(V.weeks.opts.labelWidth .. " " .. V.perWeek.opts.labelWidth .. " " .. V.startWeek.opts.labelWidth, "116 116 116", "the sliders and the dropdown share one label width")
check(helps["Starts in week"] and helps["Starts in week"]:find("Difficulty", 1, true), "Starts in week's (?) says each difficulty has its own")
eq(V.weeks.opts.min .. "-" .. V.weeks.opts.max .. " " .. V.weeks.opts.get(), "4-40 16", "Weeks in season: 4 to 40, 16")
eq(V.perWeek.opts.get(), 2, "Raid nights a week: the schedule's two days")
check(helps["Raid nights a week"] and helps["Raid nights a week"]:find("Late Tracker", 1, true), "its (?) says where the number comes from")
eq(#V.perWeek.opts.options, 7, "1 to 7 nights")
eq(V.status.text, "No plan yet. Click Edit plan to make one.", "the status with no plan")
check(V.startHelp.shown and helps["Season start"]:find("first recorded pull night", 1, true), "no season start date: a (?) says week 1 is the first pull night")
-- the cards with no plan
eq(V.cards.plan.value.text .. " | " .. V.cards.plan.label.text, "No plan | Edit plan to make one", "the Plan card with no plan")
eq(V.cards.against.value.text, "-", "Against plan with no plan")
check(not V.use.shown, "Use only when both plans exist")
eq(#V.show.opts.options, 3, "Show: three choices")
eq(V.show.opts.options[1].label .. "|" .. V.show.opts.options[2].label .. "|" .. V.show.opts.options[3].label, "Plan and actual|Plan only|Actual only", "their labels")
-- the chart with no plan: actual bars only
local r1 = V.rows[1]
eq(r1.name.text, "Gamma", "the first row is the route's first boss")
check(not r1.plan.shown and r1.bar.shown, "no plan bar, the actual bar")
eq(r1.bar.color, "good", "killed: in the good colour")
eq(r1.actualText.text, "5", "its number only: no word, no nights (#1341)")
check(r1.actualText.inside and r1.actualText.point[1] == "CENTER" and r1.actualText.point[2] == r1.bar and r1.actualText.point[3] == "CENTER", "centred in its bar")
check(r1.bar.point[2] == 156 + 2 * V.nightW and r1.bar.w == 2 * V.nightW, "one bar from the night after Delta's kill (3) to its own (4)")
local r3, r4 = V.rows[3], V.rows[4]
eq(r3.bar.color, "warn", "in progress: warn")
eq(r3.actualText.text, "4 so far", "with so far")
check(not r4.plan.shown and not r4.actualText.shown and not r4.bar.shown, "never pulled: no bars")
-- the grid: a line per week, fainter lines between a week's raid nights, none shaded before week 1
eq(#V.grid .. " " .. #V.nightLines, "16 16", "16 week lines and a night line inside each week")
check(V.nightLines[1].colorTex[4] < V.grid[1].colorTex[4], "the night lines fainter than the week lines")
eq(V.nightLines[1].point[2], 156 + V.nightW, "between the first week's two nights")
-- Edit plan: the settings row shows above the edit table, for the difficulty the Difficulty dropdown shows
V.edit.scripts.OnClick(V.edit)
check(PP.state.editing and V.editor.shown and not V.chartBox.shown and not V.axis.shown, "Edit plan opens the table in the chart's place")
eq(V.edit.text, "Done", "the button says Done")
check(V.weeks.shown and V.perWeek.shown and V.startWeek.shown, "the settings row shows while editing")
check(V.status.point[3] < V.weeks.point[3] and V.editor.point[3] < V.status.point[3], "settings, then the status line, then the table")
eq(V.startWeek.opts.get(), 3, "a new plan: Mythic starts in week 3")
V.startWeek.opts.set(2)
eq(Prog.GroupPlan(Prog:Own("test-s2", "Cowfee"), "mythic").startWeek, 2, "Starts in week saves the difficulty's start week")
V.startWeek.opts.set(3)
local er = V.editor.rows[1]
eq(er.name.text .. " " .. tostring(er.low.numeric) .. " " .. er.low.maxLetters, "Gamma true 4", "a row per boss with number boxes")
check(er.killDate.numeric == false and er.killDate.maxLetters == 10 and er.killPulls.numeric and er.killNights.numeric, "then First kill (a date box), Pulls and Nights")
check(helps["First kill"] and helps["First kill"]:find("Clear the date", 1, true), "First kill's (?) says how")
local function typeIn(box, t) box:SetFocus() box:SetText(t) box:ClearFocus() end
local function mythic() return Prog.GroupPlan(Prog:Own("test-s2", "Cowfee"), "mythic") end
typeIn(er.low, "45")
eq(er.high.text .. " " .. er.nights.text, "45 1", "one number: a single estimate on one night")
typeIn(er.high, "30")
eq(er.low.text .. "-" .. er.high.text, "45-45", "high never under low")
typeIn(er.high, "65")
typeIn(er.nights, "2")
local mine = mythic().bosses[9101]
check(mine and mine.low == 45 and mine.high == 65 and mine.nights == 2, "saved in your own Mythic plan")
check(Prog.GroupPlan(Prog:Own("test-s2", "Cowfee"), "nh").bosses[9101] == nil, "not in Normal/Heroic's")
local er2 = V.editor.rows[2]
typeIn(er2.low, "11")
er2.low:SetFocus() er2.low:SetText("99") er2.low.scripts.OnEscapePressed(er2.low)
eq(er2.low.text, "11", "Escape puts the saved value back")
-- a first kill typed in: the date, then its pulls
typeIn(er.killDate, "12/8/26")
eq(mythic().kills[9101] and mythic().kills[9101].at, Prog.KillTime("2026-12-08"), "a typed date saves the kill, at 20:00")
eq(er.killDate.text, "12/08/26", "shown back in the game's short date")
typeIn(er.killPulls, "40")
eq(mythic().kills[9101].pulls, 40, "and its pulls")
typeIn(er2.killDate, "13/45/26")
check(er2.badDate and er2.killDate.badEdge.shown and mythic().kills[9102] == nil, "a date that doesn't read: the box red, nothing saved")
eq(er2.killDate.text, "13/45/26", "and what was typed stays")
er2.killDate.scripts.OnEnter(er2.killDate)
check(GameTooltip.lines[1] == "Not a date" and GameTooltip.lines[2]:find("Type a date like 12/18/26", 1, true), "its tooltip says what to type")
typeIn(er2.killDate, "")
check(not er2.badDate and not er2.killDate.badEdge.shown, "cleared: no longer red")
typeIn(er2.killDate, "12/3/26")
check(mythic().kills[9102] ~= nil, "a kill for Delta")
typeIn(er2.killDate, "")
eq(mythic().kills[9102], nil, "clearing First kill removes it")
-- a date after today: red, says why, not saved
typeIn(er2.killDate, "12/25/26")
check(er2.badDate and er2.killDate.badEdge.shown and mythic().kills[9102] == nil, "a date after today: red, not saved")
er2.killDate.scripts.OnEnter(er2.killDate)
check(GameTooltip.lines[2] and GameTooltip.lines[2]:find("after today", 1, true), "its tooltip says why (" .. tostring(GameTooltip.lines[2]) .. ")")
typeIn(er2.killDate, "")
-- pulls typed with no date: kept in the box, the date box marked until a date is typed
typeIn(er2.killPulls, "33")
eq(er2.killPulls.text, "33", "pulls with no date stay in the box")
check(er2.badDate and er2.killDate.badEdge.shown and mythic().kills[9102] == nil, "the date box marked, nothing saved")
er2.killDate.scripts.OnEnter(er2.killDate)
eq(GameTooltip.lines[2], "Type the first kill date.", "its tooltip asks for the date")
typeIn(er2.killDate, "12/3/26")
check(not er2.badDate and mythic().kills[9102] and mythic().kills[9102].pulls == 33, "the date typed: saved with the pulls")
typeIn(er2.killDate, "")
typeIn(er2.killPulls, "")
check(not er2.badDate and mythic().kills[9102] == nil, "all cleared: no kill, not marked")
-- the edit table scrolls inside the page
check(V.editor.box and V.editor.box.scroll.scripts.OnMouseWheel ~= nil, "the edit table is in a scroll box")
check(er.GetParent and er:GetParent() == V.editor.child, "its rows in the box")
check(V.editor.box.point[3] - V.editor.box.h >= -UI.PAGE_H and not V.cards.plan.shown, "the table inside the page, the cards on First kills (#1341)")
-- held kill boxes (pulls, no date) keep Done and Send to team from going on, with a chat line naming the boss
local function heroic() return Prog.GroupPlan(Prog:Own("test-s2", "Cowfee"), "nh") end
Prog:SetKill("test-s2", "Cowfee", "nh", 9102, Prog.KillTime("2026-12-02"), 7)
typeIn(er2.killPulls, "44")
check(er2.badDate == "noDate", "Delta's pulls held, no date")
printed = {}
V.edit.scripts.OnClick(V.edit)
check(PP.state.editing and V.editor.shown, "Done with a held row: the table stays open")
check(printed[1] and printed[1]:find("Delta", 1, true) and #printed == 1, "one chat line names the boss (" .. tostring(printed[1]) .. ")")
printed = {}
local sentBefore = #sent
V.send.scripts.OnClick(V.send)
check(#sent == sentBefore and printed[1] and printed[1]:find("Delta", 1, true), "Send to team doesn't send, and says why")
eq(er2.killPulls.text, "44", "the held pulls are still there")
-- another difficulty picked: the held state is the plan it was typed for, never carried to the next
V.group.opts.set("nh")
check(not er2.badDate and not er2.killDate.badEdge.shown, "Normal/Heroic's row isn't marked")
eq(er2.killPulls.text .. " " .. er2.killDate.text, "7 12/02/26", "and shows Normal/Heroic's kill")
typeIn(er2.low, "9")
check(heroic().kills[9102] and heroic().kills[9102].pulls == 7, "editing the row keeps Normal/Heroic's kill")
eq(er2.killPulls.text, "7", "its boxes still show it")
-- a Team change, then Edit plan again: the same
typeIn(er2.killPulls, "")
typeIn(er2.killDate, "")
typeIn(er2.killPulls, "12")
check(er2.badDate == "noDate", "held again, on Normal/Heroic")
Prog:SetKill("test-s2", "Cowfee", "mythic", 9102, Prog.KillTime("2026-12-03"), 30)
local otherTeam
for _, o in ipairs(V.scope.opts.options()) do if o.key ~= "Cowfee" and not otherTeam then otherTeam = o.key end end
V.scope.opts.set(otherTeam)
check(not PP.state.editing, "a Team change leaves the table")
V.group.opts.set("mythic")
V.scope.opts.set("Cowfee")
V.edit.scripts.OnClick(V.edit)
check(not er2.badDate, "Edit plan again: the row isn't marked")
eq(er2.killPulls.text, "30", "and shows Mythic's kill")
typeIn(er2.low, "11")
check(mythic().kills[9102] and mythic().kills[9102].pulls == 30, "editing the row keeps Mythic's kill")
Prog:SetKill("test-s2", "Cowfee", "mythic", 9102, nil)
Prog:SetKill("test-s2", "Cowfee", "nh", 9102, nil)
check(not er2.badDate and er2.killPulls.text == "", "back to no kill for Delta")
-- Tab runs on through the kill boxes to the next row
er.nights:SetFocus()
er.nights.scripts.OnTabPressed(er.nights)
check(er.killDate:HasFocus(), "Tab: Raid nights to First kill")
er.killDate.scripts.OnTabPressed(er.killDate)
er.killPulls.scripts.OnTabPressed(er.killPulls)
er.killNights.scripts.OnTabPressed(er.killNights)
check(er2.low:HasFocus(), "the row's last box to the next row's first")
er2.low:ClearFocus()
-- picking First kills while editing saves the rows as typed and keeps editing; Chart shows the table again (#1341)
do
  er.low:SetFocus() er.low:SetText("44")
  V.subTabs.kills.scripts.OnClick(V.subTabs.kills)
  eq(mythic().bosses[9101].low, 44, "First kills while typing: the typed number is saved first")
  check(PP.state.editing and not V.editor.shown and V.cards.plan.shown and V.table.box.shown and not er.low:HasFocus(), "still editing; the cards and the table show")
  check(not V.weeks.shown and not V.chartBox.shown, "the settings row and the chart stay off")
  eq(V.edit.text, "Done", "the button still says Done")
  V.subTabs.chart.scripts.OnClick(V.subTabs.chart)
  check(V.editor.shown and not V.chartBox.shown and V.weeks.shown and er.low.text == "44", "back on Chart: the edit table as it was")
  -- a held kill (pulls, no date yet) keeps what was typed across the switch
  typeIn(er2.killPulls, "21")
  V.subTabs.kills.scripts.OnClick(V.subTabs.kills)
  V.subTabs.chart.scripts.OnClick(V.subTabs.chart)
  check(er2.badDate == "noDate" and er2.killPulls.text == "21" and mythic().kills[9102] == nil, "a held kill's typed pulls are still there, not saved")
  typeIn(er2.killPulls, "")
  typeIn(er.low, "45")
  -- Up and Down: the boss order (#1341); the first row can't go up, the last can't go down
  local last = V.editor.rows[4]
  check(er.up and er.down and er.up.text == "Up" and er.down.text == "Down", "Up and Down on each row")
  check(er.up.enabled == false and er.down.enabled ~= false and last.down.enabled == false and last.up.enabled ~= false, "greyed at the ends")
  check(er.up.point[4] >= 790 and er.up.point[4] > er.killNights.point[4], "after the kill boxes")
  check(V.editor.heads.order and plain(V.editor.heads.order.text) == "Order" and helps["Order"] and helps["Order"]:find("First kills table", 1, true), "an Order heading with its (?)")
  er2.low:SetFocus() er2.low:SetText("12")
  er2.up.scripts.OnClick(er2.up)
  eq(mythic().bosses[9102].low, 12, "Up saves the row being typed first")
  eq(table.concat(mythic().order, ","), "9102,9101,9103,9104", "Up: Delta first, the order saved")
  eq(V.editor.rows[1].name.text .. " " .. V.editor.rows[2].name.text, "Delta Gamma", "the table follows it")
  eq(V.rows[1].name.text, "Delta", "and so does the chart")
  eq(V.editor.rows[1].low.text .. " " .. V.editor.rows[2].low.text, "12 45", "each row shows its boss's values")
  V.editor.rows[1].down.scripts.OnClick(V.editor.rows[1].down)
  eq(table.concat(mythic().order, ","), "9101,9102,9103,9104", "Down puts it back")
  typeIn(er2.low, "11")
  typeIn(er2.high, "11")
end
-- Edit plan from First kills opens on Chart
V.edit.scripts.OnClick(V.edit)
V.subTabs.kills.scripts.OnClick(V.subTabs.kills)
V.edit.scripts.OnClick(V.edit)
check(PP.state.editing and PP.state.sub == "chart" and V.editor.shown and V.subTabs.chart.selectedTab, "Edit plan on First kills: opens on Chart")
V.edit.scripts.OnClick(V.edit)
check(not PP.state.editing and V.chartBox.shown and not V.editor.shown, "Done closes the table")
check(not V.weeks.shown and not V.startWeek.shown, "and hides the settings row")
-- bars with the plan: Mythic's from week 3, the weeks before it shaded and named
local nightW = V.nightW
eq(r1.plan.shown and r1.planText.text, "45-65", "the plan bar's number only (#1341)")
eq(V.rows[2].planText.text, "11", "a single estimate")
eq(r1.plan.point[2], 156 + 4 * nightW, "the plan bar starts on week 3's first night")
eq(r1.plan.w, 2 * nightW, "two nights wide")
eq(V.rows[2].plan.point[2], 156 + 6 * nightW, "the next boss's plan starts after it")
check(V.shade.shown and V.shade.point[2] == 156 and V.shade.w == 4 * nightW, "weeks 1 and 2 shaded")
eq(V.startLabel.shown and V.startLabel.text, "Mythic starts W3", "and named")
local firstWeek = nil
for _, fs in ipairs(V.weekLabels) do if fs.shown and not firstWeek then firstWeek = fs.text end end
eq(firstWeek, "W3", "week labels from the start week")
check(r1.plan.fill.colorTex and math.abs(r1.plan.fill.colorTex[4] - 0.25) < 0.01, "the plan bar is see-through")
-- the actual bars on the staircase: Delta's kill (12-03) and Gamma's entered one (12-08) both fell in the shaded
-- weeks, so both are on the start week's first night (5), Gamma's sharing Delta's night; Epsilon after them
check(V.rows[2].bar.point[2] == 156 + 4 * nightW and V.rows[2].bar.w == nightW, "Delta's bar: night 5, never in the shaded weeks")
check(r1.bar.point[2] == 156 + 4 * nightW and r1.bar.w == nightW, "Gamma's bar: the same night as Delta's kill")
check(r3.bar.point[2] == 156 + 5 * nightW, "Epsilon, in progress: from the night after the last kill (6)")
eq(r1.actualText.text, "40", "the entered pulls")
check(r1.actualText.inside and r1.actualText.point[2] == r1.bar and r1.actualText:GetStringWidth() <= r1.bar.w - 8, "centred in its bar, inside its inset")
-- the numbers sit above the bars: a solid bar wide enough for its number never hides it (b03's Actual only)
check(r1.actualText.parent == r1.numbers and r1.numbers:GetFrameLevel() > r1.bar:GetFrameLevel() and r1.numbers:GetFrameLevel() > r1.plan:GetFrameLevel(), "the numbers on a frame above the bars")
-- a number shrinks a point or two to fit: 24 weeks make Gamma's plan bar 34 px, room for "45-65" at 10 pt
Prog:SetField("test-s2", "Cowfee", "weeks", 24)
check(r1.planText.inside and r1.planText.point[1] == "CENTER" and r1.planText.fitSize == 10, "45-65 shrinks to 10 pt to fit (" .. tostring(r1.planText.fitSize) .. ")")
-- one that doesn't fit even then: just right of its bar, at the page size, level with it
Prog:SetField("test-s2", "Cowfee", "weeks", 30)
check(not r1.planText.inside and r1.planText.point[1] == "LEFT" and r1.planText.point[4] == r1.plan.point[2] + r1.plan.w + 4, "45-65: right of its bar")
eq(r1.planText.fontSize, 12, "at the page's size")
eq(r1.planText.point[5], r1.plan.point[3] - r1.plan.h / 2, "level with its bar")
-- a bar too narrow to try: beside it at the page's size, not the size it last shrank to
Prog:SetField("test-s2", "Cowfee", "weeks", 24)
eq(r1.planText.fitSize, 10, "shrunk to 10 pt again")
Prog:SetField("test-s2", "Cowfee", "weeks", 40)
Prog:SetField("test-s2", "Cowfee", "perWeek", 7)
check(r1.plan.w <= 8 and not r1.planText.inside and r1.planText.fontSize == 12, "a bar narrower than its inset: the number beside it, back at the page's size")
Prog:SetField("test-s2", "Cowfee", "perWeek", 2)
-- every bar shows its number at every width, inside it only when it fits there
for _, weeks in ipairs({ 4, 8, 16, 24, 40 }) do
  Prog:SetField("test-s2", "Cowfee", "weeks", weeks)
  for i, row in ipairs(V.rows) do
    for _, pair in ipairs({ { row.plan, row.planText }, { row.bar, row.actualText } }) do
      if pair[1].shown then
        check(pair[2].shown and (pair[2].text or "") ~= "", weeks .. " weeks, row " .. i .. ": its bar shows a number")
        check(not pair[2].inside or pair[2]:GetStringWidth() <= pair[1].w - 8 + 0.01, weeks .. " weeks, row " .. i .. ": a number inside fits")
      end
    end
  end
end
Prog:SetField("test-s2", "Cowfee", "weeks", 16)
-- the chart's right edge: left of the bar instead
Prog:SetBoss("test-s2", "Cowfee", 9102, 11, 11, 25, "mythic")
Prog:SetBoss("test-s2", "Cowfee", 9104, 80, 120, 1, "mythic")
local z = V.rows[4]
eq(z.plan.point[2], 156 + 31 * nightW, "Zeta's plan on the last night")
check(not z.planText.inside and z.planText.point[4] == z.plan.point[2] - 4 - z.planText:GetStringWidth(), "near the right edge: left of its bar")
Prog:SetBoss("test-s2", "Cowfee", 9102, 11, 11, 1, "mythic")
Prog:SetBoss("test-s2", "Cowfee", 9104, nil, nil, nil, "mythic")
for i, row in ipairs(V.rows) do
  for _, part in ipairs({ row.plan, row.bar, row.planText, row.actualText }) do
    if part.shown and part.point and part.point[1] ~= "CENTER" then
      local x = type(part.point[4]) == "number" and part.point[4] or part.point[2]
      check(x >= 0 and x + (part.isText and part:GetStringWidth() or part.w or 0) <= V.chartW + 0.01, "row " .. i .. ": inside the chart")
    end
  end
end
-- the first row starts inside the box's scroll area, under its top padding, never cut off at the top (b03)
check(r1.point[3] < 0 and r1.point[3] == -PP.ChartPad(), "the first row starts " .. PP.ChartPad() .. " under the scroll area's top")
check(V.chartChild.h >= #V.rows * V.rowH + 2 * PP.ChartPad(), "the scroll area holds every row and the padding under the last")
-- the tooltip: pulls and nights in words here
r1.scripts.OnEnter(r1)
local tip = table.concat(GameTooltip.lines, "\\n")
eq(tip, "Gamma\\nFirst kill 12/08/26 on pull 40 (entered)\\nNights to kill: 1\\nPlan: 45-65 pulls · 2 nights\\nPlanned kill by 12/17/26", "a killed boss's tooltip")
r3.scripts.OnEnter(r3)
check(GameTooltip.lines[2] == "Not killed yet, 4 pulls so far" and GameTooltip.lines[3] == "Nights so far: 1", "in progress")
r4.scripts.OnEnter(r4)
eq(GameTooltip.lines[2] .. "|" .. GameTooltip.lines[3], "Not pulled yet|No plan for this boss.", "never pulled, no plan")
check(not tip:find("Stormrage", 1, true), "no realm")
-- Show: one bar a row, shorter rows
local bothH = V.rowH
V.show.opts.set("plan")
check(r1.plan.shown and not r1.bar.shown and not r1.actualText.shown, "Plan only")
eq(V.rowH, bothH - PP.BarHeight() - 2, "one bar: the row loses a bar and its gap")
V.show.opts.set("actual")
check(not r1.plan.shown and r1.bar.shown and r1.actualText.shown, "Actual only, with its numbers")
V.show.opts.set("both")
-- the sub-tab row on Chart: the summary line and Show; the cards and the table are on First kills
check(V.subTabs.chart and V.subTabs.kills and V.subTabs.chart.selectedTab and not V.subTabs.kills.selectedTab, "Chart and First kills, Chart picked")
eq(V.subTabs.chart.text.text .. "|" .. V.subTabs.kills.text.text, "Chart|First kills", "their labels")
check(V.subTabs.chart.point[5] == -68 and V.subTabs.chart.point[4] == 8, "under the main tab row, on the left")
eq(plain(V.summaryText.text), "Plan 3 of 28 nights · Killed 2 of 4 · 1 night ahead", "the summary line")
check(V.summaryText.shown and V.show.shown and V.summaryText.point[3] <= -68 and V.show.point[3] == -68, "on the sub-tab row, with Show")
check(V.summaryText.point[2] >= V.subTabs.kills.point[4] + V.subTabs.kills.w and V.summaryText.point[2] + V.summaryText.w <= V.show.point[2], "between the sub-tabs and Show")
check(V.chartBox.shown and not V.cards.plan.shown and not V.table.box.shown, "Chart: the chart only")
check(V.chartBox.point[3] - V.chartBoxH <= -UI.PAGE_H + 4 + 0.01 and V.chartBox.point[3] - V.chartBoxH >= -UI.PAGE_H, "down to the page's bottom")
V.subTabs.kills.scripts.OnClick(V.subTabs.kills)
check(PP.state.sub == "kills" and V.subTabs.kills.selectedTab and not V.subTabs.chart.selectedTab, "First kills picked")
check(not V.chartBox.shown and not V.axis.shown and V.cards.plan.shown and V.table.box.shown and not V.show.shown and not V.summaryText.shown, "First kills: the cards and the table, no chart, Show or summary")
-- the cards
eq(V.cards.plan.value.text .. " | " .. V.cards.plan.label.text, "Fits: 3 of 28 nights | Plan: 3 nights", "the Plan card counts from week 3: 28 nights")
eq(V.cards.killed.value.text .. " | " .. V.cards.killed.label.text, "2 of 4 | Killed: 2 nights, 46 pulls", "the Killed card with the entered kill (and Epsilon so far)")
eq(plain(V.cards.against.value.text), "1 night ahead", "Against plan: Gamma killed on night 5, planned by night 6")
check(V.cards.against.value.text:find("|c", 1, true), "in a status colour, with the word")
-- the First kills table: a row per boss in the boss order, # by kill order
local function cells(i) local c = V.table.rows[i].cells local out = {} for _, col in ipairs({ "n", "name", "kill", "pulls", "nights", "planned", "against" }) do out[#out + 1] = plain(c[col].text) end return table.concat(out, "|") end
eq(cells(1), "2|Gamma|12/08/26 (entered)|40|1|12/17/26|1 night ahead", "Gamma: second kill, entered")
eq(cells(2), "1|Delta|12/03/26|2|1|12/22/26|2 nights ahead", "Delta: first kill")
eq(cells(3), "|Epsilon|in progress|4|1|-|", "Epsilon: in progress")
eq(cells(4), "|Zeta|-|-|-|-|", "Zeta: not pulled")
check(V.table.rows[1].cells.kill.text:find("|c", 1, true), "the date in a status colour")
for _, key in ipairs({ "n", "name", "kill", "pulls", "nights", "planned", "against" }) do check(V.table.head[key].shown, "heading " .. key) end
eq(plain(V.table.head.planned.text), "Planned by", "the Planned by heading")
check(V.cards.plan.point[3] < -68 - 24 and V.table.box.point[3] < V.cards.plan.point[3] - 54, "the cards under the sub-tab row, the table under the cards")
check(V.table.box.point[3] - V.table.box.h >= -UI.PAGE_H and V.table.box.point[3] - V.table.box.h <= -UI.PAGE_H + 4 + 0.01, "and down to the page's bottom")
check(V.table.box.scroll.scripts.OnMouseWheel ~= nil and V.chartBox.scroll.scripts.OnMouseWheel ~= nil, "the mouse wheel scrolls the chart and the table")
V.subTabs.chart.scripts.OnClick(V.subTabs.chart)
-- status and sending from the tab: the settings summary ends the status line
eq(V.status.text, "Your plan, not sent yet. 16 weeks, 2 raid nights a week, from 12/01/26. Mythic starts W3.", "your plan, not sent, and its settings")
eq(V.send.enabled, false, "Send to team greyed out of a group")
check(V.send.why and V.send.why.shown and V.send.why.reason:find("group", 1, true), "with why")
grp.inGroup, grp.leaders.player = true, true
PP.Refresh()
eq(V.send.enabled, true, "the leader in a group can send")
sent = {}
V.send.scripts.OnClick(V.send)
eq(#sent, 1, "Send to team sends")
check(sent[1].text:find(";k9101:2026-12-08:40:-", 1, true) ~= nil, "with the entered kill")
check(V.status.text:find("^Sent to Cowfee at 12/18/26 20:00") ~= nil, "Sent to <team> at <time> (" .. tostring(V.status.text) .. ")")
grp.leaders.player = nil
PP.Refresh()
eq(V.edit.enabled, false, "a raider can't edit")
check(V.edit.why and V.edit.why.shown and V.edit.why.reason:find("raid leader or an assist", 1, true), "with why")
check(V.weeks.enabled == false and V.perWeek.enabled == false and V.startWeek.enabled == false, "nor change the settings")
-- a plan from the leader: read-only, Use shows
grp.leaders.Lead = true
hear(Prog.Messages("test-s2", "Cowfee", leadPlan)[1], "Lead-Realm")
check(V.status.text:find("^Plan from Lead on 12/18/26%.") ~= nil, "Plan from <leader> on <date>")
check(V.use.shown, "Use shows with both plans")
eq(V.use.opts.get(), "team", "on the team's plan")
eq(V.weeks.opts.get(), 20, "the team's weeks")
check(not V.shade.shown, "an old (v1) plan is Mythic from week 1: nothing shaded")
-- a received plan's kills show on the raider's chart and table
local leadKills = "v2;w16;n2;gnh:1;b;k;gmythic:1;b9103:20:30:2;k9103:2026-12-17:60:3"
hear(Prog.Messages("test-s2", "Cowfee", leadKills)[1], "Lead-Realm")
eq(V.rows[3].actualText.text, "60", "the leader's entered kill for Epsilon")
check(plain(V.table.rows[3].cells.kill.text):find("12/17/26 (entered)", 1, true), "in the table, marked entered")
V.rows[3].scripts.OnEnter(V.rows[3])
eq(GameTooltip.lines[2], "First kill 12/17/26 on pull 60 (entered)", "and in the tooltip")
hear(Prog.Messages("test-s2", "Cowfee", leadPlan)[1], "Lead-Realm")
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
eq(mythic().bosses[9103] and mythic().bosses[9103].low, 25, "Done keeps a number still being typed")
check(not erD.low:HasFocus(), "and lets go of the box")
grp.inGroup, grp.leaders.player = true, true
V.edit.scripts.OnClick(V.edit)
erD = V.editor.rows[4]
erD.low:SetFocus() erD.low:SetText("8")
sent = {}
V.send.scripts.OnClick(V.send)
eq(mythic().bosses[9104] and mythic().bosses[9104].low, 8, "Send to team keeps a number still being typed")
check(#sent == 1 and sent[1].text:find("9104:8:8:1", 1, true), "and sends it")
-- Tab moves on to the next box, then the next row
local erA, erB = V.editor.rows[1], V.editor.rows[2]
erA.low:SetFocus()
erA.low.scripts.OnTabPressed(erA.low)
check(erA.high:HasFocus() and not erA.low:HasFocus(), "Tab: low to high")
erA.high:ClearFocus()
-- another difficulty picked while editing: the typed number stays with Mythic, and the table shows Normal/Heroic's
erB.high:SetFocus() erB.high:SetText("15")
V.group.opts.set("nh")
eq(mythic().bosses[9102].high, 15, "another difficulty picked: the typed number is saved to the one it was typed for")
eq(V.startWeek.opts.get() .. " " .. V.editor.rows[1].low.text, "1 ", "Normal/Heroic's plan: week 1, empty")
V.group.opts.set("mythic")
-- a season picked while typing keeps the number for the season it was typed for
erB.high:SetFocus() erB.high:SetText("16")
V.season.opts.set("test-s1")
eq(mythic().bosses[9102].high, 16, "another season picked: the typed number is saved first")
V.season.opts.set("test-s2")
grp.inGroup, grp.leaders = false, {}
-- rows that hold text follow the text size: bars a line of text and padding, two to a row
TEXT_H, TEXT_PT = 12, 12
for _, fn in ipairs(UI.fontListeners) do fn() end
eq(PP.BarHeight() .. " " .. V.rowH .. " " .. V.tableRowH, "16 36 18", "12 pt: bars 12 + 4, a row of two bars 1 + 16 + 2 + 16 + 1, table rows 12 + 6")
check(V.contentH + 12 <= V.chartBoxH and V.chartChild.h == V.chartBoxH - 12, "every row shows: the chart doesn't scroll, its lines run the box's height")
for i = 2, #V.rows do check(V.rows[i].point[3] == V.rows[i - 1].point[3] - V.rowH, "row " .. i .. " right under the one before, never over it") end
TEXT_H, TEXT_PT = 22, 22
for _, fn in ipairs(UI.fontListeners) do fn() end
eq(PP.BarHeight() .. " " .. V.rowH .. " " .. V.tableRowH, "26 56 28", "22 pt: 26, 56 and 28")
TEXT_H, TEXT_PT = 40, 40
for _, fn in ipairs(UI.fontListeners) do fn() end
check(V.chartBoxH < V.contentH + 12 and V.chartChild.h == V.contentH, "rows that don't all fit: the chart scrolls (" .. V.chartBoxH .. " for " .. V.contentH .. ")")
check(V.table.box.h >= V.tableRowH and V.table.box.point[3] - V.table.box.h >= -UI.PAGE_H, "and the table still shows, inside the page")
V.edit.scripts.OnClick(V.edit)
check(V.editor.box.point[3] - V.editor.box.h >= -UI.PAGE_H and V.cards.plan.point[3] - 54 >= -UI.PAGE_H, "40 pt: the edit table and the cards stay inside the page")
eq(V.editor.box.h, V.editor.child.h + 12, "four rows fit at 40 pt: no scrolling")
TEXT_H, TEXT_PT = 80, 80
for _, fn in ipairs(UI.fontListeners) do fn() end
check(V.editor.box.h < V.editor.child.h + 12, "rows that don't fit: the edit table scrolls (" .. V.editor.box.h .. " for " .. V.editor.child.h .. ")")
check(V.editor.box.point[3] - V.editor.box.h >= -UI.PAGE_H and V.cards.plan.point[3] - 54 >= -UI.PAGE_H, "still inside the page")
TEXT_H, TEXT_PT = 40, 40
for _, fn in ipairs(UI.fontListeners) do fn() end
V.edit.scripts.OnClick(V.edit)
TEXT_H, TEXT_PT = 22, 22
for _, fn in ipairs(UI.fontListeners) do fn() end
V.edit.scripts.OnClick(V.edit)
eq(V.editRowH .. " " .. V.editor.rows[1].low.h, "34 30", "the edit table's rows and boxes at 22 pt")
V.edit.scripts.OnClick(V.edit)
TEXT_H, TEXT_PT = 12, 12
for _, fn in ipairs(UI.fontListeners) do fn() end
V.edit.scripts.OnClick(V.edit)
eq(V.editRowH .. " " .. V.editor.rows[1].low.h, "24 20", "and back at 12 pt")
V.edit.scripts.OnClick(V.edit)
-- the bar text's fit: a point at a time, at most 2 under the page's size, never under 10
local probe = pf:CreateFontString()
probe:SetText("12345678") -- 48 px at 12 pt
local okFit, size = PP.FitText(probe, 45)
check(okFit and size == 11, "shrinks a point to fit (" .. tostring(size) .. ")")
okFit, size = PP.FitText(probe, 30)
check(not okFit and probe.fontSize == 12, "too long even at 10 pt: back at the page's size, not fitted")
TEXT_PT = 22
okFit, size = PP.FitText(probe, 82)
check(okFit and size == 20, "at 22 pt it may go to 20 (" .. tostring(size) .. ")")
okFit = PP.FitText(probe, 70)
check(not okFit, "but no further")
TEXT_PT = 12
-- bars follow a theme change
local fill = V.rows[1].bar.fill
UI.SwitchTheme("midnight")
local good = CRT.PALETTE.good
check(fill.colorTex and math.abs(fill.colorTex[1] - good[1]) < 0.01 and math.abs(fill.colorTex[2] - good[2]) < 0.01, "a theme change repaints the actual bars")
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
eq(V.rows[1].actualText.text, "5", "your kills from all raids")
V.scope.opts.set("Cowfee")
check(V.scope.opts.get() == "Cowfee" and not V.status.text:find("all raids", 1, true), "back on your team")
-- a boss with pulls but no night known (no start time): in progress on the staircase, to today's night, no error
S:Record({ encounterID = 9104, name = "Zeta", difficultyID = 16, length = 100, kill = false, deaths = {} })
PP.Refresh()
local r4b = V.rows[4]
check(r4b.actualText.shown and r4b.actualText.text == "1 so far", "pulls with no night: the number shows (" .. tostring(r4b.actualText.text) .. ")")
check(r4b.bar.shown and r4b.bar.point[2] >= 156, "a bar on the staircase, in the chart")

-- The pop-out (#1341) -------------------------------------------------------------------------------------------------------
do
  check(V.pop.text == "Pop out" and V.pop.point[2] >= V.send.point[2] + V.send.w and V.pop.point[2] + V.pop.w <= UI.PAGE_W - 8, "Pop out after Send to team, inside the page")
  check(V.send.point[2] >= V.edit.point[2] + V.edit.w and V.edit.point[2] >= tabsRight, "Edit plan, Send to team, Pop out right of the tabs")
  V.pop.scripts.OnEnter(V.pop)
  eq(GameTooltip.lines[2], "Open the chart and table in their own window", "its tooltip")
  local before = #windows
  V.pop.scripts.OnClick(V.pop)
  local Wn = windows[#windows]
  check(#windows == before + 1 and Wn.shown, "Pop out opens a window")
  check(Wn.name == "CowfeeRaidToolsProgression" and Wn.opts.kind == "popout" and Wn.opts.layer == "popups", "made by UI.Window: a pop-out on the popups layer")
  check(Wn.opts.saved() == CRT.db.seasonStats.progressWindow, "its place and size kept by the helper in seasonStats.progressWindow")
  check(coreSrc:find("progressWindow = {},", 1, true) ~= nil, "with Core.lua's default")
  eq(Wn.title, "Progression: Test Season 2, Mythic, Cowfee", "its title: season, difficulty, team")
  V.pop.scripts.OnClick(V.pop)
  eq(#windows, before + 1, "a second click brings the same window")
  local WP = CRT.SeasonProgressWindow.parts
  local function sameRows(what)
    for i, row in ipairs(V.rows) do
      if row.shown then
        check(WP.rows[i] and WP.rows[i].name.text == row.name.text and WP.rows[i].actualText.text == row.actualText.text and WP.rows[i].planText.text == row.planText.text, what .. ": row " .. i .. " as on the tab")
      end
    end
  end
  sameRows("opened")
  eq(plain(WP.cards.killed.value.text), plain(V.cards.killed.value.text), "the cards as on the tab")
  eq(#WP.table.rows, #V.table.rows, "and the table")
  -- it follows the plan and the picks, with the tab hidden too
  Prog:SetBoss("test-s2", "Cowfee", 9101, 50, 70, 2, "mythic")
  eq(WP.rows[1].planText.text, "50-70", "a plan change shows in it")
  V.group.opts.set("nh")
  eq(Wn.title, "Progression: Test Season 2, Normal/Heroic, Cowfee", "a difficulty change: its title")
  sameRows("Normal/Heroic")
  V.group.opts.set("mythic")
  pf.shown = false
  Prog:SetBoss("test-s2", "Cowfee", 9101, 45, 65, 2, "mythic")
  eq(WP.rows[1].planText.text, "45-65", "it follows a plan change while the tab is hidden")
  pf.shown = true
  -- the Raid tab's Season and Difficulty are the same picks: the window follows them too
  S.view.season.opts.set("test-s1")
  eq(Wn.title, "Progression: Test Season 1, Mythic, Cowfee", "the Raid tab's Season: its title follows")
  eq(WP.rows[1].name.text, "Alpha", "and its rows")
  S.view.season.opts.set("test-s2")
  S.view.group.opts.set("nh")
  eq(Wn.title, "Progression: Test Season 2, Normal/Heroic, Cowfee", "the Raid tab's Difficulty: its title follows")
  eq(WP.rows[1].planText.shown, false, "and its rows (no Normal/Heroic plan for Gamma)")
  S.view.group.opts.set("mythic")
  eq(WP.rows[1].planText.text, "45-65", "back on Mythic")
  -- a corner drag redraws once a frame at most: one pending redraw, at the last size
  TIMERS = {}
  do
  local redraws = 0
  local realPaint = CRT.SeasonProgressChart.Paint
  CRT.SeasonProgressChart.Paint = function(...) redraws = redraws + 1 return realPaint(...) end
  Wn:SetSize(1100, 700) Wn:SetSize(1200, 720) Wn:SetSize(1300, 760)
  eq(redraws .. " " .. #TIMERS, "0 1", "three size changes: nothing drawn yet, one redraw waiting")
  flushTimers()
  CRT.SeasonProgressChart.Paint = realPaint
  check(redraws == 1 and WP.chartBox.w == 1300 - 16, "then one redraw, at the last size")
  end
  Wn:SetSize(1040, 680) flushTimers()
  -- Show is its own: Actual only in the window leaves the tab on both
  WP.show.opts.set("actual")
  check(not WP.rows[1].plan.shown and WP.rows[1].bar.shown and V.rows[1].plan.shown, "its own Show")
  WP.show.opts.set("both")
  -- laid out in its content area: Show, the chart, the cards, the table, nothing overlapping or outside
  local function laidOut(what)
    local cw, ch = Wn.content.w, Wn.content.h
    local showBottom = -32
    local axisTop = WP.axis.point[3]
    local boxTop, boxBottom = WP.chartBox.point[3], WP.chartBox.point[3] - WP.chartBox.h
    local cardTop = WP.cards.plan.point[3]
    local headTop = WP.table.head.n.point[3]
    local tTop, tBottom = WP.table.box.point[3], WP.table.box.point[3] - WP.table.box.h
    check(axisTop <= showBottom and boxTop <= axisTop - PP.TextHeight() and cardTop <= boxBottom and headTop <= cardTop - 54 and tTop < headTop and tBottom >= -ch - 0.01,
      what .. ": top to bottom without overlap (" .. table.concat({ axisTop, boxTop, boxBottom, cardTop, headTop, tTop, tBottom, -ch }, " ") .. ")")
    check(WP.chartBox.w <= cw + 0.01 and WP.table.box.w <= cw + 0.01 and WP.cards.against.point[2] + WP.cards.against.w <= cw + 0.01, what .. ": inside its width")
    check(WP.table.innerW - 680 >= 110 and WP.chartW == WP.chartBox.w - (UI.PAGE_W - 16 - V.chartW), what .. ": the last column has room, the chart is the box's width")
    for i, row in ipairs(WP.rows) do
      if row.shown then
        check(row.w == WP.chartW, what .. ": row " .. i .. " is the chart's width")
        for _, pair in ipairs({ { row.plan, row.planText }, { row.bar, row.actualText } }) do
          if pair[1].shown then check(pair[2].shown and (not pair[2].inside or pair[2]:GetStringWidth() <= pair[1].w - 8 + 0.01), what .. ": row " .. i .. "'s number shows and fits") end
        end
      end
    end
  end
  laidOut("its first size")
  eq(Wn.w .. "x" .. Wn.h, "1040x680", "first size 1040 x 680")
  check(WP.chartBoxH >= WP.contentH + 12, "every chart row shows at its first size")
  local narrowNight = WP.nightW
  Wn:SetSize(1500, 950) flushTimers()
  laidOut("1500 x 950")
  check(WP.nightW > narrowNight and WP.chartBox.w == 1500 - 16, "wider: the chart grows with it")
  check(WP.table.box.h > 200, "taller: the table takes the room")
  Wn:SetSize(200, 100) flushTimers()
  eq(Wn.w .. "x" .. Wn.h, "860x420", "never under its minimum size")
  laidOut("its minimum size")
  for _, size in ipairs({ 22, 12 }) do
    TEXT_H, TEXT_PT = size, size
    for _, fn in ipairs(UI.fontListeners) do fn() end
    laidOut(size .. " pt at the minimum size")
    eq(WP.rowH, PP.RowHeight(), size .. " pt: its rows as tall as the tab's")
    Wn:SetSize(1200, 800) flushTimers()
    laidOut(size .. " pt at 1200 x 800")
    Wn:SetSize(200, 100) flushTimers()
  end
  -- a theme change draws it again
  UI.SwitchTheme("midnight")
  local good = CRT.PALETTE.good
  local wf = WP.rows[1].bar.fill
  check(wf.colorTex and math.abs(wf.colorTex[1] - good[1]) < 0.01, "a theme change repaints its bars")
  UI.SwitchTheme("blizzard")
  -- read-only, and closing it changes nothing
  local function anyEdit(f) for _, k in ipairs(f.kids or {}) do if k.kind == "EditBox" or anyEdit(k) then return true end end return false end
  check(not anyEdit(Wn), "no boxes to type in")
  local planText = Prog.Serialise(Prog.Effective(Prog:Own("test-s2", "Cowfee"), "test-s2", "Cowfee"))
  Wn:Hide()
  eq(Prog.Serialise(Prog.Effective(Prog:Own("test-s2", "Cowfee"), "test-s2", "Cowfee")), planText, "closing it changes nothing")
  check(V.chartBox.shown and V.rows[1].plan.shown, "and the tab is as it was")
  Prog:SetBoss("test-s2", "Cowfee", 9101, 46, 65, 2, "mythic")
  eq(WP.rows[1].planText.text, "45-65", "closed: not drawn again")
  Prog:SetBoss("test-s2", "Cowfee", 9101, 45, 65, 2, "mythic")
end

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
  'CRT_Modules/Timeline/AbilityTip.lua', 'CRT_Core/Core.lua', 'CRT_Data/Seasons/Midnight-S2/Season.lua', 'CRT_Data/Seasons/Midnight-S3/Season.lua',
  'CRT_Modules/SeasonStats/ProgressionChart.lua', 'CRT_Modules/SeasonStats/ProgressionWindow.lua'];
lua.lua_checkstack(L, files.length + 2); // more arguments than Lua's default stack room
for (const f of files) {
  const p = path.join(dir, f);
  lua.lua_pushstring(L, to_luastring(fs.existsSync(p) ? fs.readFileSync(p, 'utf8') : 'error("missing ' + f + '")'));
}
if (lua.lua_pcall(L, files.length, 0, 0) !== lua.LUA_OK) { console.error('LUA ERROR:', lua.lua_tojsstring(L, -1)); process.exit(1); }
