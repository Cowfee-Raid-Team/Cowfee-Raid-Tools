// Your season, All characters (CRT_Modules/SeasonStats/RecapData.lua's R:ViewAll, RecapAllPage.lua, RecapPage.lua's
// Character pick): every character's season in one, in the tab's Team pick. Sums kills, drops, dungeons, keys (the
// best is the highest), vault and luck across characters; item level never sums: the highest now and whose, one
// chart line per character in its class colour (a theme colour while its class isn't saved), a legend, hover bringing
// one character forward; the character table with an All characters row; a team's view; empty states; Delete season
// greyed; the export; the class kept when a character records; hovering a line; the legend and table laid out from
// their text at 12 and 22 pt with nothing overlapping.
// Usage: node run_season_recap_allchars.js <addon folder>
const fs = require('fs');
const path = require('path');
const themeLua = require('./theme_stub');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);
const harness = themeLua(process.argv.slice(2)) + `
local timelineSrc, registrySrc, lateSrc, tattleSrc, lootSrc, dataSrc, recapDataSrc, recapRecordSrc, codeBoxSrc, exportSrc, recapPageSrc, pageSrc, referenceSrc, abilityTipSrc, recapAllSrc, tocSrc = ...
FONT = 12 -- the text size the stand-in font strings measure at: a character FONT / 2 wide, FONT high
local function plain(s) return (tostring(s):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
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
      SetAlpha = function(self, a) self.alpha = a end,
      GetAlpha = function(self) return self.alpha or 1 end,
      SetDrawLayer = function(self, layer, sub) self.layer, self.sublevel = layer, sub end,
      SetEnabled = function(self, v) self.enabled = v and true or false end,
      IsEnabled = function(self) return self.enabled ~= false end,
      SetFocus = function(self) self.focused = true end,
      HighlightText = function(self) self.highlighted = true end,
      CreateTexture = function(self) local x = mock() x.parent = self self.kids[#self.kids + 1] = x return x end,
      CreateLine = function(self) local x = mock() x.parent = self self.kids[#self.kids + 1] = x return x end,
      CreateFontString = function(self) local x = mock() x.parent = self x.isText = true self.kids[#self.kids + 1] = x return x end,
      GetStringWidth = function(self) return #plain(self.text or "") * FONT / 2 end,
      GetUnboundedStringWidth = function(self) return #plain(self.text or "") * FONT / 2 end,
      GetStringHeight = function() return FONT end,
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
local inst = { "Raid Two", "raid", 15 }
GetInstanceInfo = function() return inst[1], inst[2], inst[3] end
GetAverageItemLevel = function() return 600, 600, 600 end
Item = { CreateFromItemLink = function(_, link) local id = tonumber(tostring(link):match("item:(%d+)"))
  return { IsItemEmpty = function() return id == nil end, ContinueOnItemLoad = function(_, fn) fn() end, GetItemQuality = function() return 4 end } end }
C_Item.GetDetailedItemLevelInfo = function() return nil end
NAMES[5003] = "Alt Bracers" NAMES[5004] = "Old Ring"

-- tonight's team, as CRT.Team answers it: in a raid group, or not (no team)
local tonight, inRaid = "Cowfee", true
local listed = { Team = "Team", Pug = "Pug", Cowfee = "Cowfee", ["Alt Guild"] = "Alt Guild" }
CRT.Team = { LIST_TEXT = { before = "Before teams" },
  PullTeam = function() return inRaid and tonight or nil end,
  TeamNow = function() return inRaid and tonight or nil end,
  Resolve = function(n) return listed[n] or "Team" end,
  Names = function() return { "Team", "Pug", "Cowfee", "Alt Guild" } end }

assert(load(timelineSrc, "Timeline/Data.lua"))("CowfeeRaidTools", CRT)
assert(load(registrySrc, "Registry.lua"))("CowfeeRaidTools", CRT)
local B = CRT.Bosses
B:Season({ key = "test-s2", name = "Test Season 2", order = 2, current = true, raids = { { key = "r2", name = "Raid Two", bosses = { 9101 } } } })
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
local S, R, Rec = CRT.SeasonStats, CRT.SeasonRecap, CRT.SeasonRecap.Record
local function fire(event, ...) Rec.OnEvent(event, ...) end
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
local ME = "Cowfee-Stormrage"
local THIS = math.floor((NOW + 3 * DAY) / 60 + 0.5) * 60 -- this week's end
local OLD = THIS - 14 * DAY -- week 1, two weeks back

local W1, W2, W3 = THIS - 14 * DAY, THIS - 7 * DAY, THIS
RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 }, WARRIOR = { r = 0.78, g = 0.61, b = 0.43 } }
local myClass = "MAGE"
UnitClass = function() return "Class", myClass, 8 end
local function week(t) t.items = t.items or {} t.kills = t.kills or {} t.killList = t.killList or {} t.dropList = t.dropList or {}
  t.bossDrops = t.bossDrops or 0 t.dungeons = t.dungeons or { runs = 0, keys = 0, best = 0, drops = 0 } t.vault = t.vault or 0 return t end
local ALTY = "Alty-Stormrage"
CRTRecapDB = { version = 2, chars = {
  [ME] = { class = "MAGE", slots = {}, recv = {}, seasons = { ["test-s2"] = { seen = {}, weeks = {
    [W2] = week({ ilvlStart = 600, ilvl = 606, kills = { [15] = 2 },
      killList = { { t = W2 - 3 * DAY, enc = 9101, diff = 15, size = 20, got = 1, team = "Cowfee" }, { t = W2 - 3 * DAY + 600, enc = 9101, diff = 15, size = 20, got = 0, team = "Cowfee" } },
      bossDrops = 1, dropList = { { t = W2 - 3 * DAY, enc = 9101, team = "Cowfee" } }, teams = { Cowfee = true },
      items = { { t = W2 - 3 * DAY, slot = 2, item = "item:5001", ilvl = 616, prev = 600, source = "drop", from = "Gamma", team = "Cowfee" } },
      dungeons = { runs = 3, keys = 2, best = 10, drops = 1 }, vault = 1 }),
    [W3] = week({ ilvlStart = 606, ilvl = 610, kills = { [16] = 1 },
      killList = { { t = W3 - 3 * DAY, enc = 9101, diff = 16, size = 20, got = 0, team = "Alt Guild" } }, teams = { ["Alt Guild"] = true } }),
  } } } },
  [ALTY] = { slots = {}, recv = {}, seasons = { ["test-s2"] = { seen = {}, weeks = {
    [W1] = week({ ilvlStart = 580, ilvl = 590, kills = { [14] = 3 },
      killList = { { t = W1 - 3 * DAY, enc = 9101, diff = 14, size = 20, got = 1, team = "Alt Guild" }, { t = W1 - 3 * DAY + 60, enc = 9101, diff = 14, size = 20, got = 1, team = "Alt Guild" },
        { t = W1 - 3 * DAY + 120, enc = 9101, diff = 14, size = 20, got = 0, team = "Alt Guild" } },
      bossDrops = 2, dropList = { { t = W1 - 3 * DAY, enc = 9101, team = "Alt Guild" }, { t = W1 - 3 * DAY + 60, enc = 9101, team = "Alt Guild" } }, teams = { ["Alt Guild"] = true },
      items = { { t = W1 - 3 * DAY, slot = 9, item = "item:5003", ilvl = 600, prev = 584, source = "drop", from = "Gamma", team = "Alt Guild" } },
      dungeons = { runs = 2, keys = 2, best = 12, drops = 0 } }),
    [W2] = week({ ilvlStart = 590, ilvl = 595 }),
  } } } },
} }
R:Migrate()

-- 1. The sums ------------------------------------------------------------------------------------------------------
eq(R.ALL_CHARS:find("-", 1, true), nil, "All characters' key can't be a character's (no realm dash)")
local v = R:ViewAll("test-s2")
check(v and v.all, "every character's season in one")
eq(#v.chars .. " " .. v.chars[1].key .. " " .. v.chars[2].key, "2 " .. ME .. " " .. ALTY, "both characters, you first")
eq(ser(R:View(R.ALL_CHARS, "test-s2", "all").effort), ser(v.effort), "R:View with All characters is R:ViewAll")
local e = v.effort
eq(e.bosses .. "/" .. R.KillsText(e.kills, { [17] = "L", [14] = "N", [15] = "H", [16] = "M" }), "6/3 N, 2 H, 1 M", "kills summed, by difficulty")
eq(e.keys .. "/" .. e.best .. "/" .. e.runs .. "/" .. e.vault, "4/12/5/1", "keys summed, the best key the highest, dungeons and vault summed")
eq(e.drops .. "/" .. e.dungeonDrops, "4/1", "drops summed (raid 3, dungeon 1)")
eq(v.luck.all .. "/" .. v.luck.got, "6/0", "luck over every character's kills (none with Loot History records here)")
eq(v.now .. " " .. v.nowChar.key, "610 " .. ME, "item level never sums: the highest now, and whose")
eq(v.chars[1].since .. "/" .. v.chars[2].since, "10/15", "since week 1 per character")
eq(v.best and (v.best.n .. " " .. v.bestChar.key .. " " .. v.bestGain), "1 " .. ALTY .. " 10", "the best week across characters, and whose")
eq(v.cols, 3, "three weeks in all")
local ns = {}
for _, ch in ipairs(v.chars) do local t = {} for _, row in ipairs(ch.view.weeks) do t[#t + 1] = row.n end ns[#ns + 1] = table.concat(t, ",") end
eq(table.concat(ns, " "), "2,3 1,2", "week 1 is the first week any character has, the same week on every line")
eq(#v.weeks, 4, "every character's rows for the chart")
local one = R:View(ME, "test-s2")
eq(one.weeks[1].n, 1, "a single character's view keeps its own week 1")
eq(table.concat(R:SeasonsOf(R.ALL_CHARS), ","), "test-s2", "All characters' seasons: any character's")
eq(table.concat(R:TeamsOf(R.ALL_CHARS, "test-s2"), ","), "Alt Guild,Cowfee", "All characters' teams: any character's")
eq(R:HasSeason(R.ALL_CHARS, "test-s2"), false, "All characters has no season of its own to delete")

-- 2. With a team -----------------------------------------------------------------------------------------------------
local ag = R:ViewAll("test-s2", "Alt Guild")
check(ag and ag.split, "a team's view is split")
eq(#ag.chars, 2, "both characters raided with Alt Guild")
eq(ag.effort.bosses .. "/" .. ag.effort.drops .. "/" .. ag.effort.keys .. "/" .. ag.effort.vault, "4/2/0/0", "that team's kills and drops across characters; no keys or vault")
local cfv = R:ViewAll("test-s2", "Cowfee")
eq(#cfv.chars .. " " .. cfv.chars[1].key .. " " .. cfv.effort.bosses, "1 " .. ME .. " 2", "Cowfee: only the character that raided with it")
eq(cfv.weeks[1].n, 1, "numbered from the first week in the view")
eq(R:ViewAll("test-s2", "Pug"), nil, "a team no character raided with: nothing")
eq(R:ViewAll("no-such"), nil, "a season no character has: nothing")

-- 3. The tab ---------------------------------------------------------------------------------------------------------
local fontHooks = {}
UI.OnFonts = function(_, fn) fontHooks[#fontHooks + 1] = fn end
assert(load(codeBoxSrc, "UI/CodeBox.lua"))("CowfeeRaidTools", CRT)
assert(load(referenceSrc, "Timeline/Reference.lua"))("CowfeeRaidTools", CRT)
assert(load(abilityTipSrc, "Timeline/AbilityTip.lua"))("CowfeeRaidTools", CRT)
assert(load(exportSrc, "SeasonStats/Export.lua"))("CowfeeRaidTools", CRT)
assert(load(recapPageSrc, "SeasonStats/RecapPage.lua"))("CowfeeRaidTools", CRT)
assert(load(recapAllSrc, "SeasonStats/RecapAllPage.lua"))("CowfeeRaidTools", CRT)
assert(load(pageSrc, "SeasonStats/Page.lua"))("CowfeeRaidTools", CRT)
local pf = mock()
pages.seasonstats.build(pf)
S.tabs.buttons.season.scripts.OnClick(S.tabs.buttons.season)
local P = CRT.SeasonRecapPage
local V = P.view
local labels = {}
for _, o in ipairs(V.char.opts.options()) do labels[#labels + 1] = o.label end
eq(table.concat(labels, ","), "Cowfee,All characters,Alty", "Character: you, All characters, then the others")
eq(V.char.opts.get(), ME, "opens on you")
check(V.body.shown and V.all and not V.all.body.shown, "your own season shows")
V.char.opts.set(R.ALL_CHARS)
eq(V.char.opts.get(), R.ALL_CHARS, "All characters picked")
check(V.all.body.shown and not V.body.shown and not V.empty.shown, "the All characters view shows instead")
local AV = V.all
local c = AV.cards
local mage = "40c7eb"
eq(c.now.value.text, "610.0", "Highest item level")
eq(plain(c.now.label.text), "Cowfee, +10.0 since week 2", "whose, and their gain since their own first week (week 2)")
check(c.now.label.text:lower():find("|cff" .. mage, 1, true) ~= nil, "the name in its class colour")
c.now.scripts.OnEnter(c.now)
local tip = plain(table.concat(GameTooltip.lines, "\\n"))
check(tip:find("Cowfee: 610.0, +10.0 since week 2", 1, true) and tip:find("Alty: 595.0, +15.0 since week 1", 1, true), "each character's gain since its own first week in its tooltip:\\n" .. tip)
check(not tip:find("Stormrage", 1, true), "names without realms")
eq(c.effort.value.text, "6 bosses, 5 dungeons", "effort: summed bosses and dungeons")
eq(plain(c.effort.label.text), "Effort, 2 characters, best key +12", "over two characters, the best key")
eq(c.luck.value.text, "-", "luck: no Loot History records to compare with")
eq(c.best.value.text, "+10.0 (week 1)", "best week")
eq(plain(c.best.label.text), "Best week: Alty", "and whose")
-- the chart: a line per character
local ch = AV.chart
local shownLines, shownPoints = {}, 0
for _, ln in ipairs(ch.lines) do if ln.shown then shownLines[#shownLines + 1] = ln end end
for _, pt in ipairs(ch.points) do if pt.shown then shownPoints = shownPoints + 1 end end
eq(#shownLines .. "/" .. shownPoints, "2/4", "one line per character (two weeks each), a point per week")
local function hex(t) return string.format("%02x%02x%02x", math.floor(t[1] * 255 + 0.5), math.floor(t[2] * 255 + 0.5), math.floor(t[3] * 255 + 0.5)) end
eq(shownLines[1].char .. " " .. hex(shownLines[1].colorTex), ME .. " " .. mage, "yours in its class colour")
local ar, ag2, ab = UI.Color("accent")
eq(hex(shownLines[2].colorTex), hex({ ar, ag2, ab }), "a character whose class isn't saved yet: a theme colour")
-- the legend
eq(#AV.legend .. " " .. plain(AV.legend[1].label.text) .. " / " .. plain(AV.legend[2].label.text), "2 Cowfee 610.0 / Alty 595.0", "the legend: each character's item level now")
local lastE = AV.legend[2]
check(lastE.point[2] + lastE.w <= UI.PAGE_W, "the legend inside the page")
-- the table
local rows = AV.table.rows
eq(plain(rows[1].char.text) .. "|" .. rows[1].ilvl.text .. "|" .. rows[1].since.text .. "|" .. rows[1].bosses.text .. "|" .. rows[1].drops.text .. "|" .. rows[1].runs.text .. "|" .. rows[1].best.text .. "|" .. rows[1].vault.text,
  "Cowfee|610.0|+10.0|3|1|3|+10|1", "your row")
eq(plain(rows[2].char.text) .. "|" .. rows[2].ilvl.text .. "|" .. rows[2].since.text .. "|" .. rows[2].bosses.text .. "|" .. rows[2].drops.text .. "|" .. rows[2].best.text,
  "Alty|595.0|+15.0|3|2|+12", "the alt's row")
eq(plain(rows[3].char.text) .. "|" .. rows[3].ilvl.text .. "|" .. rows[3].since.text .. "|" .. rows[3].bosses.text .. "|" .. rows[3].drops.text .. "|" .. rows[3].runs.text .. "|" .. rows[3].best.text .. "|" .. rows[3].vault.text,
  "All characters|610.0|-|6|3|5|+12|1", "the All characters row: the best item level, the sums, the best key")
-- hover brings one character forward
AV.legend[2].scripts.OnEnter(AV.legend[2])
eq(shownLines[1].alpha .. "/" .. shownLines[2].alpha .. "/" .. rows[1].alpha .. "/" .. rows[2].alpha .. "/" .. AV.legend[1].alpha, "0.25/1/0.25/1/0.25", "hovering Alty's legend entry dims the rest")
eq(shownLines[2].sublevel, 2, "and draws Alty's line on top")
AV.legend[2].scripts.OnLeave(AV.legend[2])
eq(shownLines[1].alpha .. "/" .. shownLines[2].alpha .. "/" .. rows[1].alpha, "1/1/1", "leaving shows them all again")
rows[1].scripts.OnEnter(rows[1])
eq(shownLines[1].alpha .. "/" .. shownLines[2].alpha, "1/0.25", "hovering a row brings its character forward")
tip = plain(table.concat(GameTooltip.lines, "\\n"))
check(tip:find("Heroic: 2", 1, true) and tip:find("Mythic: 1", 1, true), "its tooltip: kills by difficulty:\\n" .. tip)
rows[1].scripts.OnLeave(rows[1])
local altPoint
for _, pt in ipairs(ch.points) do if pt.shown and pt.char == ALTY and pt.row.n == 1 then altPoint = pt end end
altPoint.scripts.OnEnter(altPoint)
tip = plain(table.concat(GameTooltip.lines, "\\n"))
check(tip:find("^Alty, week 1") and tip:find("Item level: 590.0", 1, true), "a point's tooltip: that character's week:\\n" .. tip)
eq(shownLines[1].alpha, 0.25, "and its line forward")
altPoint.scripts.OnLeave(altPoint)
-- hovering a line brings its character forward: the nearest line within a few pixels
local altLine = shownLines[2]
local mx, my = (altLine.x1 + altLine.x2) / 2, (altLine.y1 + altLine.y2) / 2
eq(CRT.SeasonRecapAllPage.NearestChar(AV, mx, my + 3), ALTY, "a spot by Alty's line is Alty's")
eq(CRT.SeasonRecapAllPage.NearestChar(AV, mx, my + 40), nil, "far from every line: nobody")
ch.GetLeft, ch.GetTop, ch.GetEffectiveScale = function() return 100 end, function() return 700 end, function() return 1 end
GetCursorPosition = function() return 100 + mx, 700 + my - 2 end
ch.scripts.OnEnter(ch)
ch.scripts.OnUpdate(ch)
eq(shownLines[1].alpha .. "/" .. shownLines[2].alpha, "0.25/1", "hovering Alty's line on the chart brings it forward")
GetCursorPosition = function() return 100 + mx, 700 + my - 60 end
ch.scripts.OnUpdate(ch)
eq(shownLines[1].alpha .. "/" .. shownLines[2].alpha, "1/1", "moving off it shows them all")
ch.scripts.OnLeave(ch)
-- laid out from the text, at 12 and 22 pt: nothing overlaps
local function noOverlap(pt)
  local t, bad = AV.table, {}
  for i = 1, #t.colX - 1 do
    if t.colX[i] + t.colW[i] > t.colX[i + 1] then bad[#bad + 1] = "column " .. i .. " runs into the next" end
  end
  local last = #t.colX
  if t.colX[last] + t.colW[last] > t.innerW then bad[#bad + 1] = "the last column leaves the table" end
  for i, col in ipairs({ "char", "ilvl", "since", "bosses", "drops", "runs", "best", "vault" }) do
    local head = t.head[col]
    if head:GetUnboundedStringWidth() > head.w then bad[#bad + 1] = "heading " .. col .. " cut (" .. head:GetUnboundedStringWidth() .. " > " .. head.w .. ")" end
    for _, row in ipairs(t.rows) do
      if row.shown and row.data and i > 1 and row[col]:GetUnboundedStringWidth() > row[col].w then bad[#bad + 1] = "cell " .. col .. " cut" end
    end
  end
  local prevRight
  for i, e in ipairs(AV.legend) do
    if e.shown then
      if prevRight and e.point[2] < prevRight then bad[#bad + 1] = "legend entry " .. i .. " overlaps the one before" end
      prevRight = e.point[2] + e.w
      if prevRight > UI.PAGE_W then bad[#bad + 1] = "legend entry " .. i .. " leaves the page" end
      if e.h < e.label:GetStringHeight() then bad[#bad + 1] = "legend entry " .. i .. " shorter than its text" end
      if e.point[3] - e.h < t.top then bad[#bad + 1] = "the legend runs into the table's heading" end
    end
  end
  if t.headH < FONT then bad[#bad + 1] = "the heading row shorter than its text" end
  for _, row in ipairs(t.rows) do
    if row.shown and row.data and row.h < FONT then bad[#bad + 1] = "a row shorter than its text" end
  end
  check(#bad == 0, "at " .. pt .. " pt nothing overlaps: " .. table.concat(bad, "; "))
end
noOverlap(12)
eq(AV.table.top, -338, "at 12 pt the table sits where Your season's does")
FONT = 22
for _, fn in ipairs(fontHooks) do fn() end
noOverlap(22)
check(AV.table.top < -338 and AV.table.colW[3] > 12 * 6 + 16, "at 22 pt the table moves down under the taller legend, and Since week 1 widens")
FONT = 12
for _, fn in ipairs(fontHooks) do fn() end
eq(AV.table.top, -338, "back at 12 pt")
-- Delete season: one character at a time
local delOk, why = CRT.SeasonExport.CanDelete and V.actions and (function() V.actions.refresh() return V.actions.delete.enabled end)()
eq(delOk, false, "Delete season greyed for All characters")

-- 4. With a team, and the empty states --------------------------------------------------------------------------------
V.scope.opts.set("Alt Guild")
check(V.all.body.shown and not V.empty.shown, "All characters with Alt Guild")
eq(c.effort.value.text, "4 bosses, 2 drops", "that team's kills and raid drops across characters")
eq(plain(c.effort.label.text), "Effort, 2 characters", "no keys in a team's view")
eq(plain(rows[3].runs.text) .. "/" .. plain(rows[3].best.text) .. "/" .. plain(rows[3].vault.text), "See All/See All/See All", "dungeons, best key and vault: see All")
eq(plain(AV.table.head.since.text), "From team drops", "since: what the team's drops added")
local okeys = {}
for _, o in ipairs(V.scope.opts.options()) do okeys[#okeys + 1] = o.key end
check(table.concat(okeys, ","):find("Alt Guild", 1, true) and table.concat(okeys, ","):find("Cowfee", 1, true), "the Team list: every character's teams")
V.scope.opts.set("Pug")
check(V.empty.shown and not V.all.body.shown and not V.body.shown, "a team no character raided with: the empty state")
eq(V.empty.text, "Nothing recorded with Pug for your characters yet.", "naming the team")
check(V.emptyAll.shown, "with a link to All")
V.scope.opts.set("all")
check(V.all.body.shown, "All again")

-- 5. Export ----------------------------------------------------------------------------------------------------------
local text = P.ExportText(R.ALL_CHARS, "test-s2", "all")
check(text:find("Character: All characters, Team: All", 1, true) ~= nil, "the heading names the view:\\n" .. text)
check(text:find("\\nCowfee,610.0,+10.0,3,1,3,+10,1\\n", 1, true) and text:find("\\nAlty,595.0,+15.0,3,2,2,+12,0\\n", 1, true), "a line per character:\\n" .. text)
check(text:find("\\nAll characters,610.0,-,6,3,5,+12,1\\n", 1, true) ~= nil, "and the All characters line")
check(text:find("Item level by week\\nWeek,Ends,Cowfee,Alty\\n", 1, true) ~= nil, "each character's item level week by week")
check(text:find("\\nWeek 1," .. os.date("%Y-%m-%d", W1) .. ",-,590.0\\n", 1, true) and text:find("\\nWeek 2," .. os.date("%Y-%m-%d", W2) .. ",606.0,595.0\\n", 1, true)
  and text:find("\\nWeek 3," .. os.date("%Y-%m-%d", W3) .. ",610.0,-\\n", 1, true), "a column per character, - where it has no week")
check(text:find("Highest item level,610.0 (Cowfee)", 1, true) and text:find("Keystones,4", 1, true) and text:find("Best key,+12", 1, true), "the summary")
check(not text:find("Stormrage", 1, true) and not text:find("|c", 1, true), "plain names, no colours")
text = P.ExportText(R.ALL_CHARS, "test-s2", "Alt Guild")
check(text:find("Team: Alt Guild", 1, true) and text:find("From this team's drops", 1, true) and text:find(",See All,See All,See All", 1, true), "a team's export:\\n" .. text)
eq(P.ExportText(R.ALL_CHARS, "test-s2"), P.ExportText(R.ALL_CHARS, "test-s2", "all"), "by default the tab's pick")
check(P.ExportText(R.ALL_CHARS, "test-s2", "Pug"):find("\\nNo data recorded.", 1, true) ~= nil, "nothing in the view: No data recorded.")

-- 5b. Weeks by the season's calendar: with a start date 16 weeks before W1 ends, W1 is week 16 -------------------------
do
  local def = B.seasons["test-s2"]
  def.starts = { us = os.date("%Y-%m-%d", W1 - 16 * 7 * DAY) }
  local cv = R:ViewAll("test-s2")
  eq(cv.first .. ".." .. cv.cols, "16..18", "the first and last week by the calendar")
  local ns = {}
  for _, chv in ipairs(cv.chars) do local t = {} for _, row in ipairs(chv.view.weeks) do t[#t + 1] = row.n end ns[#ns + 1] = table.concat(t, ",") end
  eq(table.concat(ns, " "), "17,18 16,17", "every line by the calendar")
  V.refresh()
  eq(plain(c.now.label.text), "Cowfee, +10.0 since week 17", "the highest's gain since its own first week")
  c.now.scripts.OnEnter(c.now)
  local tip = plain(table.concat(GameTooltip.lines, "\\n"))
  check(tip:find("Cowfee: 610.0, +10.0 since week 17", 1, true) and tip:find("Alty: 595.0, +15.0 since week 16", 1, true), "each character's first week in the tooltip:\\n" .. tip)
  eq(c.best.value.text, "+10.0 (week 16)", "the best week")
  eq(plain(AV.table.head.since.text), "Since week 16", "the table's Since column")
  local labels = {}
  for _, l in ipairs(ch.xLabels) do if l.shown then labels[#labels + 1] = l.text end end
  eq(labels[1] .. ".." .. labels[#labels], "W16..W21", "the graph starts at week 16, six weeks wide")
  local ex = P.ExportText(R.ALL_CHARS, "test-s2", "all")
  check(ex:find("Character,Item level,Since week 16,", 1, true) and ex:find("\\nWeek 16," .. os.date("%Y-%m-%d", W1) .. ",-,590.0\\n", 1, true)
    and ex:find("\\nWeek 18,", 1, true) and not ex:find("\\nWeek 1,", 1, true), "the export by the calendar:\\n" .. ex)
  ex = P.ExportText(ME, "test-s2", "all")
  check(ex:find("\\nWeek 17,", 1, true) and ex:find("\\nSince week 17,+10.0", 1, true), "one character's export:\\n" .. ex)
  def.starts = nil
  V.refresh()
  eq(plain(c.now.label.text), "Cowfee, +10.0 since week 2", "no start date: numbered from the first week any character has, as before")
end

-- 6. The class is kept when a character records -----------------------------------------------------------------------
me = { name = "Alty", realm = "Stormrage" }
myClass = "WARRIOR"
R:SetIlvl(596)
eq(CRTRecapDB.chars[ALTY].class, "WARRIOR", "recording keeps the character's class")
me = { name = "Cowfee", realm = "Stormrage" }
V.refresh()
shownLines = {}
for _, ln in ipairs(ch.lines) do if ln.shown then shownLines[#shownLines + 1] = ln end end
eq(hex(shownLines[#shownLines].colorTex), "c79c6e", "and its line takes the class colour")
local saved = ser(CRTRecapDB)
CRTRecapDB = assert(load("return " .. saved))()
R:Migrate()
eq(ser(CRTRecapDB), saved, "the class reads back the same")

-- 7. One character: no All characters ---------------------------------------------------------------------------------
CRTRecapDB.chars[ALTY] = nil
labels = {}
for _, o in ipairs(V.char.opts.options()) do labels[#labels + 1] = o.label end
eq(table.concat(labels, ","), "Cowfee", "with one character, no All characters")
V.refresh()
eq(V.char.opts.get(), ME, "the pick goes back to you")
check(V.body.shown and not V.all.body.shown, "your own season shows")

-- 8. The .toc loads it after Your season's page ----------------------------------------------------------------------
local iP, iA = tocSrc:find("SeasonStats\\\\RecapPage.lua", 1, true), tocSrc:find("SeasonStats\\\\RecapAllPage.lua", 1, true)
check(iP and iA and iP < iA, "RecapAllPage.lua in the .toc, after RecapPage.lua")

print(string.format("%d passed, %d failed", passes, fails))
if fails > 0 then error("failures") end
`;
const dir = process.argv[2];
if (lauxlib.luaL_loadstring(L, to_luastring(harness)) !== lua.LUA_OK) { console.error(lua.lua_tojsstring(L, -1)); process.exit(1); }
const files = ['CRT_Modules/Timeline/Data.lua', 'CRT_Data/Bosses/Registry.lua', 'CRT_Modules/Late/Data.lua', 'CRT_Modules/Tattlebot/Data.lua',
  'CRT_Modules/Loot/Store.lua', 'CRT_Modules/SeasonStats/Data.lua', 'CRT_Modules/SeasonStats/RecapData.lua', 'CRT_Modules/SeasonStats/RecapRecord.lua',
  'CRT_Core/UI/CodeBox.lua', 'CRT_Modules/SeasonStats/Export.lua', 'CRT_Modules/SeasonStats/RecapPage.lua', 'CRT_Modules/SeasonStats/Page.lua',
  'CRT_Modules/Timeline/Reference.lua', 'CRT_Modules/Timeline/AbilityTip.lua', 'CRT_Modules/SeasonStats/RecapAllPage.lua', 'CowfeeRaidTools.toc'];
for (const f of files) {
  const p = path.join(dir, f);
  lua.lua_pushstring(L, to_luastring(fs.existsSync(p) ? fs.readFileSync(p, 'utf8') : 'error("missing ' + f + '")'));
}
if (lua.lua_pcall(L, files.length, 0, 0) !== lua.LUA_OK) { console.error('LUA ERROR:', lua.lua_tojsstring(L, -1)); process.exit(1); }
