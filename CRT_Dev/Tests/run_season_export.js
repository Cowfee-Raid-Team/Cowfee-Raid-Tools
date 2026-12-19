// Season Stats' Export and Delete season, on both tabs (CRT_Modules/SeasonStats/Export.lua, Page.lua, RecapPage.lua,
// Data.lua's TakeSeason/RestoreSeason, RecapData.lua's TakeSeason/RestoreSeason): the plain comma-separated text for the
// season shown (Raid: the route's bosses and the cards for the picked difficulty and team; Your season: the picked
// character's weeks and summary), an empty season's "No data recorded.", names without realms, a field with a comma
// quoted; the export window (UI.Window, a read-only UI.CodeBox, the hint, Close); Delete season greyed with its reason on
// the season still recorded and on one with nothing to delete, enabled on others, archived ones too; the confirm (danger,
// Delete, Keep it), then deleting exactly that season (Raid: every boss of it, both scopes; Your season: one character's
// season) and nothing else; Undo putting it back byte for byte; the dev command's ClearSeason still working; the buttons
// on the title row right of the dropdowns, inside the page; the .toc order.
// Usage: node run_season_export.js <addon folder>
const fs = require('fs');
const path = require('path');
const themeLua = require('./theme_stub');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);
const harness = themeLua(process.argv.slice(2)) + `
local timelineSrc, registrySrc, lateSrc, tattleSrc, lootSrc, dataSrc, recapDataSrc, codeBoxSrc, exportSrc, recapPageSrc, pageSrc, tocSrc, referenceSrc, abilityTipSrc = ...
local fails, passes = 0, 0
local function check(ok, what) if ok then passes = passes + 1 else fails = fails + 1 print("FAIL " .. what) end end
local function eq(a, b, what) check(a == b, what .. " (got " .. tostring(a) .. ", want " .. tostring(b) .. ")") end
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
local me = { name = "Cowfee", realm = "Stormrage" }
UnitName = function() return me.name end
GetNormalizedRealmName = function() return me.realm end
InCombatLockdown = function() return false end
local NAMES = { [5001] = "Fang Necklace", [5002] = "Vault Cloak" }
C_Item = { GetItemInfoInstant = function(id) return id, "Armor", "Plate", "INVTYPE_HEAD", 9000 + (tonumber(id) or 0) end,
  GetItemInfo = function(s) local id = tonumber(tostring(s):match("item:(%d+)")) return NAMES[id] end, RequestLoadItemDataByID = function() end }
GameTooltip = { SetOwner = function(self, o) self.owner = o self.lines = {} end, SetText = function(self, t) self.lines = { t } end,
  AddLine = function(self, t) self.lines[#self.lines + 1] = t end, Show = function(self) self.shown = true end, Hide = function(self) self.shown = false end,
  ClearAllPoints = function() end, SetPoint = function() end }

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
      HighlightText = function(self) self.highlighted = true end,
      CreateTexture = function(self) local x = mock() x.parent = self self.kids[#self.kids + 1] = x return x end,
      CreateLine = function(self) local x = mock() x.parent = self self.kids[#self.kids + 1] = x return x end,
      CreateFontString = function(self) local x = mock() x.parent = self x.isText = true self.kids[#self.kids + 1] = x return x end,
      GetStringWidth = function(self) return #(self.text or "") * 6 end,
      GetStringHeight = function() return 12 end,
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

-- the UI helpers the tabs use, recorded: buttons (real UI.FitButton, theme_stub.js), the window, the confirm, the toast
local helps, pages, dropdowns, buttons, windows, confirms, toasts = {}, {}, {}, {}, {}, {}, {}
local UI = {
  PAGE_W = 1026, PAGE_H = 560, pages = pages,
  RegisterPage = function(_, key, title, build) pages[key] = { title = title, build = build } end,
  SetTabSelected = function(_, b, on) b.selectedTab = on end, SkinScrollBar = function() end, ScrollGutter = function() return 16 end,
  HelpRight = function(target, title, text) if type(text) == "table" then text = CRT_HELP_PLAIN(text) end helps[title] = text local h = mock() h.target = target return h end,
  Dropdown = function(parent, label, opts) local row = CreateFrame("Frame", nil, parent) row.label, row.opts = label, opts
    row.w = (opts.labelWidth or 140) + 5 + (opts.width or 200) row.h = 32
    row.refresh = function() row.refreshed = (row.refreshed or 0) + 1 end
    dropdowns[#dropdowns + 1] = row return row end,
  SortHeaders = function(parent, cols, opts) local s = { cols = cols, opts = opts } s.refresh = function() end return s end,
  IsModern = function() return true end,
  Window = function(name, opts) local f = mock() f.shown = false f.name, f.opts = name, opts f.w, f.h = opts.width, opts.height
    f.content = CreateFrame("Frame", nil, f) f.content.w, f.content.h = opts.width - 16, opts.height - 38
    f.strip = { SetTitle = function(self, t) self.title = t end, SetHelp = function() end } f.strip:SetTitle(opts.title)
    windows[#windows + 1] = f return f end,
  Confirm = function(o) confirms[#confirms + 1] = o return true end,
  UndoToast = function(o) toasts[#toasts + 1] = o return o end,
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
} }
function CRT:Print() end
CRT.Groups = { OnChange = function() end, ClassColor = function() return 1, 1, 1 end, ReportName = function(k) return k end }
CRT_THEME(CRT, UI)
CRT.Alerts = { running = false, OnChange = function() end, Phases = function() return {} end, PhaseStart = function() end, CustomColors = function() return false end }

assert(load(timelineSrc, "Timeline/Data.lua"))("CowfeeRaidTools", CRT)
assert(load(registrySrc, "Registry.lua"))("CowfeeRaidTools", CRT)
local B = CRT.Bosses
-- Season 1 has a boss named only in its route (no boss file): 9003; Season 3 is newer than the default
B:Season({ key = "test-s1", name = "Test Season 1", order = 1, raids = { { key = "r1", name = "Raid One", bosses = { 9002, 9001, { id = 9003, name = "Route Only" } } } } })
B:Season({ key = "test-s2", name = "Test Season 2", order = 2, current = true, raids = { { key = "r2", name = "Raid Two", bosses = { 9101 } } } })
B:Season({ key = "test-s3", name = "Test Season 3", order = 3, raids = {} })
B:Register({ encounterID = 9001, name = "Alpha", season = "test-s1" })
B:Register({ encounterID = 9002, name = "Beta, the Second", season = "test-s1" })
B:Register({ encounterID = 9101, name = "Gamma", season = "test-s2" })
assert(load(lateSrc, "Late/Data.lua"))("CowfeeRaidTools", CRT)
CRT.TattleDB = { bosses = {} }
assert(load(tattleSrc, "Tattlebot/Data.lua"))("CowfeeRaidTools", CRT)
assert(load(lootSrc, "Loot/Store.lua"))("CowfeeRaidTools", CRT)
CRTLootDB = {}
CRT.Loot:Migrate()
assert(load(dataSrc, "SeasonStats/Data.lua"))("CowfeeRaidTools", CRT)
assert(load(recapDataSrc, "SeasonStats/RecapData.lua"))("CowfeeRaidTools", CRT)
local S, R = CRT.SeasonStats, CRT.SeasonRecap

-- a saved table as text, keys sorted, to compare before and after
local function ser(v)
  if type(v) == "table" then
    local keys = {} for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    local out = {}
    for _, k in ipairs(keys) do out[#out + 1] = "[" .. (type(k) == "string" and string.format("%q", k) or tostring(k)) .. "]=" .. ser(v[k]) end
    return "{" .. table.concat(out, ",") .. "}"
  elseif type(v) == "string" then return string.format("%q", v) end
  return tostring(v)
end

-- The raid's counters: Season 1 Alpha (Normal/Heroic, a kill on the third pull) and Beta (one wipe), on Team; Alpha
-- and the route-only boss on a named team too (Cowfee, boss.teams); Season 2 Gamma
local teamAnswer = "Team"
CRT.Team = { LIST_TEXT = { before = "Before teams" }, PullTeam = function() return teamAnswer end, Resolve = function(n) return n end,
  Names = function() return { "Team", "Pug", "Cowfee" } end }
local A1 = os.time({ year = 2026, month = 9, day = 15, hour = 20 })
local function rec(enc, name, diff, at, length, kill) S:Record({ encounterID = enc, name = name, difficultyID = diff, startedAt = at, length = length, kill = kill, deaths = {} }) end
rec(9001, "Alpha", 14, A1, 100, false)
rec(9001, "Alpha", 14, A1 + 600, 200, false)
rec(9001, "Alpha", 14, A1 + 1200, 272, true)
rec(9002, "Beta, the Second", 14, A1 + 1800, 90, false)
rec(9101, "Gamma", 16, NOW - DAY, 300, false)
S:AddRepair(S:Boss(9001, "nh", "team"), 25000)
teamAnswer = "Cowfee"
rec(9001, "Alpha", 16, A1 + 3 * DAY, 150, false)
rec(9003, "Route Only", 14, A1 + 3 * DAY + 600, 80, false)
teamAnswer = "Team"
check(CRT.db.seasonStats.bosses[9001].all ~= nil, "the counters fill both scopes")
check(CRT.db.seasonStats.bosses[9001].teams.Cowfee.mythic.pulls == 1 and CRT.db.seasonStats.bosses[9003].teams.Cowfee.nh.pulls == 1, "and a named team's")
eq(S:SeasonCount("test-s1"), 3, "SeasonCount: the season's bosses, the route-only one too")
eq(S.SeasonName("test-s1") .. "|" .. S.SeasonName("nope"), "Test Season 1|nope", "the shared season name")

-- Delete season's rule, the same for both tabs: only a season that is over (older than the default, not the pick)
eq(S.SeasonOver("test-s2"), false, "the shipped default isn't over")
eq(S.SeasonOver("test-s3"), false, "a newer season isn't over")
eq(S.SeasonOver("test-s1"), true, "an older season is over")
eq(S.SeasonOver("nope"), false, "a season no pack describes: not over")
CRT.db.season = { active = "test-s1", pickedUnder = "test-s2" }
eq(B:Current().key, "test-s1", "Season 1 picked on Start here")
eq(S.SeasonOver("test-s1"), false, "the picked season isn't over")
CRT.db.season = {}
B.seasons["test-s1"].archived = true
eq(S.SeasonOver("test-s1"), true, "an archived older season is over")
B.seasons["test-s1"].archived = nil

-- Your season: Cowfee has Season 1 (two weeks) and Season 2; Alty has Season 1
local W1 = NOW - 20 * DAY
CRTRecapDB = { version = 1, chars = {
  ["Cowfee-Stormrage"] = { slots = {}, recv = {}, seasons = {
    ["test-s1"] = { seen = { ["5001:610"] = true }, weeks = {
      [W1] = { ilvlStart = 600, ilvl = 604, items = { { t = W1 - 100, slot = 2, item = "item:5001", ilvl = 610, prev = 590, source = "drop", from = "Alpha" } },
        kills = { [15] = 2 }, killList = {}, bossDrops = 1, dungeons = { runs = 3, keys = 2, best = 12, drops = 1 }, vault = 0 },
      [W1 + 7 * DAY] = { ilvlStart = 604, ilvl = 608, items = { { t = W1 + 6 * DAY, slot = 15, item = "item:5002", ilvl = 615, prev = 600, source = "vault" } },
        kills = {}, killList = {}, bossDrops = 0, dungeons = { runs = 0, keys = 0, best = 0, drops = 0 }, vault = 1 },
    } },
    ["test-s2"] = { seen = {}, weeks = { [NOW + 3 * DAY] = { ilvlStart = 620, ilvl = 621, items = {}, kills = {}, killList = {}, bossDrops = 0, dungeons = { runs = 0, keys = 0, best = 0, drops = 0 }, vault = 0 } } },
  } },
  ["Alty-Stormrage"] = { slots = {}, recv = {}, seasons = {
    ["test-s1"] = { seen = {}, weeks = { [W1] = { ilvlStart = 500, ilvl = 510, items = {}, kills = {}, killList = {}, bossDrops = 0, dungeons = { runs = 0, keys = 0, best = 0, drops = 0 }, vault = 0 } } },
  } },
} }
R:Migrate()

-- the page and both tabs
assert(load(codeBoxSrc, "UI/CodeBox.lua"))("CowfeeRaidTools", CRT)
assert(load(referenceSrc, "Timeline/Reference.lua"))("CowfeeRaidTools", CRT)
assert(load(abilityTipSrc, "Timeline/AbilityTip.lua"))("CowfeeRaidTools", CRT)
assert(load(exportSrc, "SeasonStats/Export.lua"))("CowfeeRaidTools", CRT)
assert(load(recapPageSrc, "SeasonStats/RecapPage.lua"))("CowfeeRaidTools", CRT)
assert(load(pageSrc, "SeasonStats/Page.lua"))("CowfeeRaidTools", CRT)
local E = CRT.SeasonExport
check(E ~= nil, "CRT.SeasonExport")
local ok1, why1 = E.CanDelete("test-s1", false)
check(not ok1 and tostring(why1):find("Nothing recorded", 1, true), "over but empty: greyed, nothing to delete")
local ok2, why2 = E.CanDelete("test-s3", true)
check(not ok2 and tostring(why2):find("isn't over yet", 1, true), "not over: greyed, with why")
eq((E.CanDelete("test-s1", true)), true, "over with data: usable")
local pf = mock()
pages.seasonstats.build(pf)
local V = S.view
local function find(label, list) for _, d in ipairs(list or dropdowns) do if d.label == label and d.parent == V.page then return d end end end

-- 1. A field with a comma or a quote is quoted ---------------------------------------------------------------------
eq(E.Field("Beta, the Second"), '"Beta, the Second"', "a comma: quoted")
eq(E.Field('Say "hi"'), '"Say ""hi"""', "a quote: doubled and quoted")
eq(E.Field(12), "12", "a number as it is")
eq(E.Line({ "a", 1, "b,c" }), 'a,1,"b,c"', "a line: fields joined by commas")

-- 2. The Raid tab: buttons, greyed rule ----------------------------------------------------------------------------
local act = V.actions
check(act and act.export and act.delete, "Raid: Export and Delete season")
eq(act.export.text .. "|" .. act.delete.text, "Export|Delete season", "their labels")
local scope = find("Team")
eq(find("Season").point[2] .. "/" .. find("Season").opts.width .. " " .. find("Difficulty").point[2] .. "/" .. find("Difficulty").opts.width
  .. " " .. scope.point[2] .. "/" .. scope.opts.width, "190/200 470/130 690/130", "the dropdowns keep their places and widths")
local tabsRight, tabTop, tabH = S.TabRow()
check(tabsRight > 8 and tabsRight < 400, "the tab row's right edge (" .. tabsRight .. ")")
check(act.export.point[2] >= tabsRight + 10, "Export right of the tabs (" .. act.export.point[2] .. " >= " .. tabsRight .. ")")
eq(act.export.point[3], tabTop - (tabH - 22) / 2, "level with the tabs, on the tab row")
check(act.export.point[2] + act.export.w <= act.delete.point[2], "Delete season right of Export")
check(act.delete.point[2] + act.delete.w <= UI.PAGE_W - 8, "inside the page (" .. (act.delete.point[2] + act.delete.w) .. ")")
eq(act.delete.point[3], act.export.point[3], "on one row")
eq(V.season.opts.get(), "test-s2", "the page opens on the current season")
eq(act.delete.enabled, false, "Delete season greyed on the season being recorded")
check(act.delete.why and act.delete.why.shown and tostring(act.delete.why.reason):find("isn't over yet", 1, true), "with its reason (" .. tostring(act.delete.why and act.delete.why.reason) .. ")")
V.season.opts.set("test-s3")
eq(act.delete.enabled, false, "greyed on a newer season")
CRT.db.season = { active = "test-s1", pickedUnder = "test-s2" }
V.season.opts.set("test-s1")
eq(act.delete.enabled, false, "greyed on the season picked on Start here, older or not")
CRT.db.season = {}
V.season.opts.set("test-s1")
V.group.opts.set("nh")
eq(act.delete.enabled, true, "enabled on another season")
check(not act.delete.why.shown, "and the reason goes")

-- 3. The Raid tab's export --------------------------------------------------------------------------------------------
act.export.scripts.OnClick(act.export)
local win = windows[1]
check(win ~= nil and win.shown, "Export opens a window")
eq(win.strip.title, "Export: Test Season 1, Raid", "its title")
local code = win.code and win.code.edit
local text = code and code.text or ""
check(code and code.focused and code.highlighted, "the text selected on open")
check(text:find("^Cowfee Raid Tools %- Season Stats\\n") ~= nil, "the heading first (" .. text:sub(1, 60) .. ")")
check(text:find("\\nTest Season 1\\n", 1, true) ~= nil, "the season")
check(text:find("Difficulty: Normal/Heroic, Team: ", 1, true) ~= nil, "the difficulty and team")
check(text:find("Exported " .. date("%Y-%m-%d", NOW), 1, true) ~= nil, "the date")
check(text:find("Boss,Pulls,Wipes,Kills,Pulls to first kill,Best kill,First kill", 1, true) ~= nil, "the columns")
local i2, i1 = text:find('"Beta, the Second",1,1,0', 1, true), text:find("Alpha,3,2,1,3,4:32," .. date("%Y-%m-%d", A1 + 1200), 1, true)
check(i1 and i2 and i2 < i1, "one line per boss in route order, a comma in a name quoted:\\n" .. text)
check(text:find("Bosses killed,1 / 3", 1, true) and text:find("Pulls,4", 1, true) and text:find("Your repairs,2g 50s", 1, true), "the cards' totals")
check(not text:find("|c", 1, true) and not text:find("|T", 1, true), "plain text: no colours or icons")
check(win.hint and win.hint.text == "Ctrl+C to copy. Paste it into a doc or a spreadsheet.", "the hint")
check(win.close and win.close.text == "Close", "a Close button")
code.text = "typed over"
code.scripts.OnTextChanged(code, true)
eq(code.text, text, "read-only: typing puts the text back")
win.close.scripts.OnClick(win.close)
eq(win.shown, false, "Close hides it")
-- the text matches what the tab shows
local card = S:Cards("test-s1", "nh")
eq(tostring(card.pulls), V.cards.pulls.value.text, "the cards and the export read the same counters")
-- an empty difficulty: the heading and No data recorded
V.group.opts.set("mythic")
act.export.scripts.OnClick(act.export)
check(win.code.edit.text:find("Difficulty: Mythic", 1, true) and win.code.edit.text:find("\\nNo data recorded.", 1, true) and not win.code.edit.text:find("Boss,Pulls", 1, true), "an empty difficulty: No data recorded.")
eq(#windows, 1, "one export window, reused")
V.group.opts.set("nh")

-- 4. Delete season on the Raid tab, then Undo ---------------------------------------------------------------------
local before = ser(CRT.db.seasonStats)
local gamma = ser(CRT.db.seasonStats.bosses[9101])
act.delete.scripts.OnClick(act.delete)
local c = confirms[#confirms]
check(c ~= nil, "Delete season asks first")
eq(c.text, "Delete Test Season 1 from Season Stats?", "the question")
check(c.detail and c.detail:find("all teams and difficulties", 1, true) and c.detail:find("Export first", 1, true), "what goes with it")
eq(c.danger, true, "a danger confirm")
eq(c.accept .. "|" .. c.cancel, "Delete|Keep it", "Delete or Keep it")
eq(ser(CRT.db.seasonStats), before, "nothing goes before the click")
c.onAccept()
local bosses = CRT.db.seasonStats.bosses
check(bosses[9001] == nil and bosses[9002] == nil and bosses[9003] == nil, "every boss of the season goes, the route-only one and every scope too")
eq(ser(bosses[9101]), gamma, "the other season stays")
eq(V.cards.pulls.value.text, "0", "the page refreshes")
local t = toasts[#toasts]
check(t and t.onUndo and t.text == "Deleted Test Season 1 from Season Stats.", "an Undo toast (" .. tostring(t and t.text) .. ")")
eq(t.owner, act.delete, "over the tab's window")
eq(act.delete.enabled, false, "nothing left to delete: greyed")
check(tostring(act.delete.why.reason):find("Nothing", 1, true), "and says why")
t.onUndo()
eq(ser(CRT.db.seasonStats), before, "Undo puts it back exactly")
eq(V.cards.pulls.value.text, "4", "and the page shows it again")
-- archived: still exportable and deletable
B.seasons["test-s1"].archived = true
V.refresh()
eq(act.delete.enabled, true, "an archived season can be deleted")
act.export.scripts.OnClick(act.export)
check(win.code.edit.text:find("Alpha,3,2,1", 1, true) ~= nil, "and exported")
act.delete.scripts.OnClick(act.delete)
confirms[#confirms].onAccept()
check(bosses[9001] == nil and bosses[9002] == nil, "an archived season's counters are deleted")
toasts[#toasts].onUndo()
eq(ser(CRT.db.seasonStats), before, "and put back")
B.seasons["test-s1"].archived = nil
-- a pull counted on the season's boss while Undo shows: Undo keeps both
act.delete.scripts.OnClick(act.delete)
confirms[#confirms].onAccept()
rec(9001, "Alpha", 14, NOW, 50, false)
teamAnswer = "Cowfee"
rec(9001, "Alpha", 16, NOW + 60, 50, false)
teamAnswer = "Team"
toasts[#toasts].onUndo()
eq(S:Boss(9001, "nh", "all").pulls, 4, "a pull counted since is kept with the restored ones")
eq(S:Boss(9001, "mythic", "Cowfee").pulls, 2, "one in a team's scope too")
eq(S:Boss(9003, "nh", "Cowfee").pulls, 1, "and the route-only boss's team counters are back")
-- the dev command's clear still works
eq(S:ClearSeason("test-s1"), 3, "ClearSeason: the season's three bosses, the route-only one too")
check(bosses[9001] == nil and bosses[9101] ~= nil, "only that season")
eq(S:ClearSeason("test-s1"), 0, "nothing left: none")

-- 5. Your season: buttons and the greyed rule ------------------------------------------------------------------------
S:SetScope("all") -- Your season follows the page's Team filter: All, the whole season (a team's: run_season_recap_teams.js)
S.tabs.buttons.season.scripts.OnClick(S.tabs.buttons.season)
local P = CRT.SeasonRecapPage.view
local ra = P.actions
check(ra and ra.export and ra.delete, "Your season: Export and Delete season")
local ps = P.season
eq(ra.export.point[2] .. "," .. ra.export.point[3] .. " " .. ra.delete.point[2], act.export.point[2] .. "," .. act.export.point[3] .. " " .. act.delete.point[2], "where the Raid tab has them, on the tab row")
check(ra.delete.point[2] + ra.delete.w <= UI.PAGE_W - 8, "inside the page")
eq(P.char.opts.get() .. "/" .. P.season.opts.get(), "Cowfee-Stormrage/test-s2", "on you and the season recorded now")
eq(ra.delete.enabled, false, "greyed on the season it records under")
check(tostring(ra.delete.why.reason):find("isn't over yet", 1, true), "with its reason")
P.season.opts.set("test-s1")
eq(ra.delete.enabled, true, "enabled on another season")

-- 6. Your season's export ----------------------------------------------------------------------------------------------
ra.export.scripts.OnClick(ra.export)
eq(win.strip.title, "Export: Test Season 1, Cowfee", "its title, no realm")
text = win.code.edit.text
check(text:find("^Cowfee Raid Tools %- Season Stats\\nTest Season 1\\nCharacter: Cowfee, Team: All\\nExported ") ~= nil, "the heading, season, character, team and date (" .. text:sub(1, 120) .. ")")
check(text:find("Week,Ends,Item level,Change,Gear gained,Bosses,Keystones,Best key,Dungeons finished,Drops,Great Vault", 1, true) ~= nil, "the columns")
check(text:find("Week 1," .. date("%Y-%m-%d", W1) .. ',604.0,+4.0,"Fang Necklace 610 (Drops, Alpha)",2 H,2,+12,3,2,0', 1, true) ~= nil, "week 1's line:\\n" .. text)
check(text:find("Week 2," .. date("%Y-%m-%d", W1 + 7 * DAY) .. ",608.0,+4.0,Vault Cloak 615 (Vault),-,0,-,0,0,1", 1, true) ~= nil, "week 2's line")
check(text:find("Item level now,608.0", 1, true) and text:find("Raid bosses,2", 1, true) and text:find("Luck in raids,-", 1, true), "the effort and luck summary")
check(not text:find("Stormrage", 1, true), "no realm anywhere")
-- an empty season for the character
local view = R:View("Cowfee-Stormrage", "no-such")
eq(view, nil, "no weeks: no view")
check(CRT.SeasonRecapPage.ExportText("Cowfee-Stormrage", "no-such"):find("\\nNo data recorded.", 1, true) ~= nil, "Your season with nothing: No data recorded.")

-- 7. Delete season on Your season, then Undo ------------------------------------------------------------------------------
local recapBefore = ser(CRTRecapDB)
local alty = ser(CRTRecapDB.chars["Alty-Stormrage"])
local cowS2 = ser(CRTRecapDB.chars["Cowfee-Stormrage"].seasons["test-s2"])
ra.delete.scripts.OnClick(ra.delete)
c = confirms[#confirms]
eq(c.text, "Delete Test Season 1 for Cowfee?", "the question")
eq(c.danger, true, "a danger confirm")
eq(c.accept .. "|" .. c.cancel, "Delete|Keep it", "Delete or Keep it")
c.onAccept()
eq(CRTRecapDB.chars["Cowfee-Stormrage"].seasons["test-s1"], nil, "that character's season goes")
eq(ser(CRTRecapDB.chars["Cowfee-Stormrage"].seasons["test-s2"]), cowS2, "its other season stays")
eq(ser(CRTRecapDB.chars["Alty-Stormrage"]), alty, "another character's same season stays")
t = toasts[#toasts]
eq(t.text, "Deleted Test Season 1 for Cowfee.", "an Undo toast")
eq(P.season.opts.get(), "test-s2", "the tab moves to a season that is left")
t.onUndo()
eq(ser(CRTRecapDB), recapBefore, "Undo puts it back exactly")
eq(P.char.opts.get() .. "/" .. P.season.opts.get(), "Cowfee-Stormrage/test-s1", "and the tab shows it again")
-- the only season of a character: the character goes from the list, and Undo brings it back
P.char.opts.set("Alty-Stormrage")
eq(P.season.opts.get(), "test-s1", "Alty's season")
ra.delete.scripts.OnClick(ra.delete)
confirms[#confirms].onAccept()
eq(#R:Characters(), 1, "a character with no season left leaves the list")
toasts[#toasts].onUndo()
eq(ser(CRTRecapDB), recapBefore, "and is back after Undo")

-- 8. The (?) and the .toc --------------------------------------------------------------------------------------------------
local help = helps["Season Stats"] or ""
check(help:find("Export", 1, true) and help:find("Delete season", 1, true), "the page's (?) explains Export and Delete season")
local iE, iP = tocSrc:find("SeasonStats\\\\Export.lua", 1, true), tocSrc:find("SeasonStats\\\\RecapPage.lua", 1, true)
check(iE and iP and iE < iP and tocSrc:find("SeasonStats\\\\RecapData.lua", 1, true) < iE, "Export.lua in the .toc, after the data, before the tabs")
for _, name in ipairs({ "Midnight", "Season 1", "Gamma" }) do
  check(not exportSrc:find(name, 1, true), "no season fact in Export.lua: " .. name)
end
check(not exportSrc:find("CRTDB", 1, true) and not exportSrc:find("CRTRecapDB", 1, true), "Export.lua saves nothing of its own")

print(string.format("%d passed, %d failed", passes, fails))
if fails > 0 then error("failures") end
`;
const dir = process.argv[2];
if (lauxlib.luaL_loadstring(L, to_luastring(harness)) !== lua.LUA_OK) { console.error(lua.lua_tojsstring(L, -1)); process.exit(1); }
const files = ['CRT_Modules/Timeline/Data.lua', 'CRT_Data/Bosses/Registry.lua', 'CRT_Modules/Late/Data.lua', 'CRT_Modules/Tattlebot/Data.lua',
  'CRT_Modules/Loot/Store.lua', 'CRT_Modules/SeasonStats/Data.lua', 'CRT_Modules/SeasonStats/RecapData.lua',
  'CRT_Core/UI/CodeBox.lua', 'CRT_Modules/SeasonStats/Export.lua', 'CRT_Modules/SeasonStats/RecapPage.lua', 'CRT_Modules/SeasonStats/Page.lua',
  'CowfeeRaidTools.toc', 'CRT_Modules/Timeline/Reference.lua', 'CRT_Modules/Timeline/AbilityTip.lua'];
for (const f of files) {
  const p = path.join(dir, f);
  lua.lua_pushstring(L, to_luastring(fs.existsSync(p) ? fs.readFileSync(p, 'utf8') : 'error("missing ' + f + '")'));
}
if (lua.lua_pcall(L, files.length, 0, 0) !== lua.LUA_OK) { console.error('LUA ERROR:', lua.lua_tojsstring(L, -1)); process.exit(1); }
