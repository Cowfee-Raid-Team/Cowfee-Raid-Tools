// Your season split by team (CRT_Modules/SeasonStats/RecapData.lua, RecapRecord.lua, RecapPage.lua): recording stamps
// the team (CRT.Team's at the pull) on each kill, raid drop, received item and the piece worn from it, and notes the
// week's teams (a pull too); a drop outside a raid group or from a dungeon has no team; an old CRTRecapDB migrates to
// version 2 untouched and its entries count as Before teams; All reads the same numbers as before; a team's view has
// only its weeks (numbered as the season's), kills, raid drops, pieces, bars and luck; keystones, dungeons and the
// Great Vault read "Not tied to a team: see All"; a team never raided with shows the empty state; the tab's Team
// dropdown is the page's filter; the export follows the view and names it; two characters with two teams apart.
// Usage: node run_season_recap_teams.js <addon folder>
const fs = require('fs');
const path = require('path');
const themeLua = require('./theme_stub');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);
const harness = themeLua(process.argv.slice(2)) + `
local timelineSrc, registrySrc, lateSrc, tattleSrc, lootSrc, dataSrc, recapDataSrc, recapRecordSrc, codeBoxSrc, exportSrc, recapPageSrc, pageSrc, referenceSrc, abilityTipSrc = ...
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

-- 1. An old CRTRecapDB (version 1, no team anywhere) migrates untouched ----------------------------------------------
CRTRecapDB = { version = 1, chars = { [ME] = { slots = {}, recv = { { t = NOW - 60, id = 5004, source = "drop", from = "Gamma" } }, seasons = { ["test-s2"] = {
  seen = {}, weeks = { [OLD] = { ilvlStart = 590, ilvl = 596, kills = { [15] = 2, [16] = 1 },
    killList = { { t = OLD - 3 * DAY, enc = 9101, diff = 15, size = 20, got = 1 }, { t = OLD - 3 * DAY + 600, enc = 9101, diff = 15, size = 20, got = 0 } },
    bossDrops = 1, items = { { t = OLD - 3 * DAY, slot = 2, item = "item:5004", ilvl = 600, prev = 584, source = "drop", from = "Gamma" },
      { t = OLD - 2 * DAY, slot = 15, item = "item:5002", ilvl = 604, prev = 588, source = "vault" } },
    dungeons = { runs = 4, keys = 3, best = 11, drops = 2 }, vault = 1 } } } } } } }
local oldChars = ser(CRTRecapDB.chars)
R:Migrate()
eq(CRTRecapDB.version, 2, "an old store migrates to version 2")
eq(ser(CRTRecapDB.chars), oldChars, "and keeps every entry as it was, with no team")
local allOld = R:View(ME, "test-s2")
eq(allOld.effort.bosses .. "/" .. allOld.effort.keys .. "/" .. allOld.effort.drops .. "/" .. allOld.effort.vault, "3/3/3/1", "All on old data: the same numbers as before (bosses, keys, drops, vault)")
eq(ser(R:View(ME, "test-s2", "all").effort), ser(allOld.effort), "All picked reads the same as no pick")
local before = R:View(ME, "test-s2", "team")
check(before and #before.weeks == 1 and before.split, "Before teams: the old week")
eq(before.effort.bosses .. " " .. R.KillsText(before.effort.kills, { [15] = "H", [16] = "M" }), "3 2 H, 1 M", "its kills, the sparse one counted from the week's count too")
eq(before.effort.drops, 1, "its raid drops, dungeon drops left out")
eq(#before.weeks[1].items .. " " .. before.weeks[1].items[1].item, "1 item:5004", "only the dropped piece")
eq(before.effort.keys .. "/" .. before.effort.vault, "0/0", "no keys or vault counted in a team's view")
eq(R:View(ME, "test-s2", "Cowfee"), nil, "a team never raided with: nothing to show")

-- 2. Recording stamps the team ---------------------------------------------------------------------------------------
R:SetIlvl(600)
R:Scan({ { slot = 2, id = 5004, ilvl = 594, itemString = "item:5004" }, { slot = 9, id = 4009, ilvl = 590 }, { slot = 15, id = 4015, ilvl = 590 } })
local w = R:Week()
local fired = 0
R:OnChange(function() fired = fired + 1 end)
fire("ENCOUNTER_START", 9101, "Gamma", 15, 20)
eq(w.teams and w.teams.Cowfee, true, "a raid pull notes the team raided with this week")
eq(fired, 0, "a pull's start redraws nothing (it is in combat; the next change shows it)")
fire("ENCOUNTER_END", 9101, "Gamma", 15, 20, 1)
eq(w.killList[1].team, "Cowfee", "a kill carries its team")
CRT.Loot:SetBoss(9101, "Gamma")
fire("ENCOUNTER_LOOT_RECEIVED", 9101, 5001, "|cffa335ee|Hitem:5001::::::::|h[Fang Necklace]|h|r", 1, "Cowfee", "MAGE")
eq(#w.dropList .. " " .. tostring(w.dropList[1].team), "1 Cowfee", "a raid drop carries its kill's team")
eq(w.killList[1].got, 1, "and still counts for the kill")
local recv = CRTRecapDB.chars[ME].recv
eq(recv[#recv].team, "Cowfee", "the received item too")
fire("SHOW_LOOT_TOAST", "item", "|cffa335ee|Hitem:5001::::::::|h[Fang Necklace]|h|r", 1)
eq(recv[#recv].team, "Cowfee", "its loot toast keeps the team")
-- another team, the same week
tonight = "Alt Guild"
fire("ENCOUNTER_END", 9101, "Gamma", 16, 20, 1)
fire("ENCOUNTER_LOOT_RECEIVED", 9101, 5003, "|cffa335ee|Hitem:5003::::::::|h[Alt Bracers]|h|r", 1, "Cowfee", "MAGE")
eq(w.killList[2].team .. "/" .. w.dropList[2].team, "Alt Guild/Alt Guild", "a kill and drop with another team")
eq(w.teams["Alt Guild"], true, "both teams noted on the week")
-- out of a raid group (Raid Finder): no team
inRaid = false
inst = { "Raid Two", "raid", 17 }
fire("ENCOUNTER_END", 9101, "Gamma", 17, 25, 1)
eq(w.killList[3].team, false, "a Raid Finder kill has no team (false)")
-- a dungeon's drop: no team
inst = { "A Dungeon", "party", 8 }
fire("ENCOUNTER_LOOT_RECEIVED", 3333, 5006, "|cffa335ee|Hitem:5006::::::::|h[x]|h|r", 1, "Cowfee", "MAGE")
eq(recv[#recv].team, false, "a dungeon drop has no team")
R:AddRun(10)
R:AddVault({ 5002 })
-- the pieces worn take their received entry's team
R:Scan({ { slot = 2, id = 5001, ilvl = 610, itemString = "item:5001" }, { slot = 9, id = 5003, ilvl = 612, itemString = "item:5003" }, { slot = 15, id = 5002, ilvl = 614, itemString = "item:5002" } })
R:SetIlvl(603)
local byId = {}
for _, it in ipairs(w.items) do byId[it.item] = it end
eq(tostring(byId["item:5001"].team) .. "/" .. tostring(byId["item:5003"].team) .. "/" .. tostring(byId["item:5002"].team), "Cowfee/Alt Guild/nil", "pieces: each drop's team, the vault's none")
eq(w.bossDrops .. "/" .. (w.kills[15] or 0) .. "/" .. (w.kills[16] or 0) .. "/" .. (w.kills[17] or 0), "2/1/1/1", "every kill and drop still counted for All")

-- 3. A team's view, everything split ---------------------------------------------------------------------------------
local all = R:View(ME, "test-s2")
eq(#all.weeks .. " " .. all.weeks[2].n, "2 3", "All: both weeks, this one week 3")
eq(all.effort.bosses .. "/" .. all.effort.keys .. "/" .. all.effort.vault .. "/" .. all.effort.drops, "6/4/2/6", "All: every kill, key, vault and drop")
local cf = R:View(ME, "test-s2", "Cowfee")
eq(#cf.weeks .. " " .. cf.weeks[1].n, "1 3", "Cowfee: only the week raided with it, numbered as the season's")
eq(cf.effort.bosses .. " " .. R.KillsText(cf.effort.kills, { [17] = "L", [14] = "N", [15] = "H", [16] = "M" }) .. " " .. cf.effort.drops, "1 1 H 1", "its kill and raid drop")
eq(cf.effort.keys .. "/" .. cf.effort.runs .. "/" .. cf.effort.vault, "0/0/0", "no keys, dungeons or vault")
eq(#cf.weeks[1].items .. " " .. cf.weeks[1].items[1].item, "1 item:5001", "only its dropped piece")
local segs = R.BarSegments(cf.weeks[1])
eq(#segs .. " " .. segs[1].source, "1 drop", "its bar: only its drops, no Other for the rest")
check(math.abs((segs[1].to - segs[1].from) - 16 / 16) < 1e-9, "the piece's share of the item level (" .. (segs[1].to - segs[1].from) .. ")")
check(math.abs(cf.since - 16 / 16) < 1e-9 and cf.best == cf.weeks[1], "what its drops added, and its best week")
eq(cf.luck.all, 1, "luck from its kill only")
local ag = R:View(ME, "test-s2", "Alt Guild")
eq(ag.effort.bosses .. " " .. R.KillsText(ag.effort.kills, { [17] = "L", [14] = "N", [15] = "H", [16] = "M" }) .. " " .. ag.weeks[1].items[1].item, "1 1 M item:5003", "the other team's kill and piece")
before = R:View(ME, "test-s2", "team")
eq(#before.weeks .. " " .. before.effort.bosses, "1 3", "Before teams: still only the old week, the Raid Finder kill not in it")
eq(R:View(ME, "test-s2", "Pug"), nil, "Pug, never raided with: nothing")
check(R.InScope("team", "Gone") and not R.InScope("Cowfee", "Gone") and not R.InScope("Cowfee", false) and R.InScope("all", false), "a team removed since reads as Before teams; no team is All only")
local teams = R:TeamsOf(ME, "test-s2")
eq(table.concat(teams, ","), "Alt Guild,Cowfee", "the teams this character raided with")

-- 4. Two characters, two teams ----------------------------------------------------------------------------------------
me = { name = "Alty", realm = "Stormrage" }
inRaid, tonight = true, "Alt Guild"
inst = { "Raid Two", "raid", 14 }
fire("ENCOUNTER_START", 9101, "Gamma", 14, 20)
fire("ENCOUNTER_END", 9101, "Gamma", 14, 20, 1)
eq(R:View("Alty-Stormrage", "test-s2", "Cowfee"), nil, "the alt never raided with Cowfee")
eq(R:View("Alty-Stormrage", "test-s2", "Alt Guild").effort.bosses, 1, "its own kill with its team")
eq(R:View(ME, "test-s2", "Alt Guild").effort.bosses, 1, "the main's view of that team keeps its own")
me = { name = "Cowfee", realm = "Stormrage" }

-- 5. The tab follows the page's Team filter ----------------------------------------------------------------------------
assert(load(codeBoxSrc, "UI/CodeBox.lua"))("CowfeeRaidTools", CRT)
assert(load(referenceSrc, "Timeline/Reference.lua"))("CowfeeRaidTools", CRT)
assert(load(abilityTipSrc, "Timeline/AbilityTip.lua"))("CowfeeRaidTools", CRT)
assert(load(exportSrc, "SeasonStats/Export.lua"))("CowfeeRaidTools", CRT)
assert(load(recapPageSrc, "SeasonStats/RecapPage.lua"))("CowfeeRaidTools", CRT)
assert(load(pageSrc, "SeasonStats/Page.lua"))("CowfeeRaidTools", CRT)
local pf = mock()
pages.seasonstats.build(pf)
S:SetScope("Cowfee") -- the Raid tab's filter on a team: Your season keeps its own pick
S.tabs.buttons.season.scripts.OnClick(S.tabs.buttons.season)
local P = CRT.SeasonRecapPage
local V = P.view
check(V.scope and V.scope.label == "Team", "Your season has the Team dropdown")
eq(V.scope.opts.get(), "all", "Your season opens on All, whatever the Raid tab's filter")
eq(CRT.db.seasonStats.yourSeasonTeam, nil, "nothing saved until it is picked")
V.scope.opts.set("Cowfee")
eq(V.scope.opts.get() .. "/" .. tostring(CRT.db.seasonStats.yourSeasonTeam), "Cowfee/Cowfee", "its own pick, saved")
local ok = {}
for _, o in ipairs(V.scope.opts.options()) do ok[#ok + 1] = o.key end
eq(table.concat(ok, ","), "all,Cowfee,Alt Guild,team", "All, then the teams: the Raid tab's, the ones this character raided with, and Before teams for its old week")
check(V.char.point[2] + V.char.w <= V.season.point[2] and V.season.point[2] + V.season.w <= V.scope.point[2] and V.scope.point[2] + V.scope.w <= UI.PAGE_W - 30, "Character, Season and Team side by side, inside the page")
eq(V.scope.point[2], S.view.scope.point[2], "where the Raid tab has its Team filter")
check((helps.Team or ""):find("Keystones, dungeons and the Great Vault", 1, true) and (helps.Team or ""):find("All shows your whole season", 1, true), "the (?) explains the split")
check(V.body.shown and not V.empty.shown, "Cowfee's week shows")
eq(V.cards.effort.value.text, "1 bosses, 1 drops", "effort: its bosses and raid drops")
eq(plain(V.cards.effort.label.text), "Keys and vault: see All", "keys and vault: see All")
check(V.cards.effort.label.text:find("|c", 1, true) ~= nil, "muted")
V.cards.effort.scripts.OnEnter(V.cards.effort)
check(plain(table.concat(GameTooltip.lines, "\\n")):find("Not tied to a team: see All", 1, true) ~= nil, "the effort tooltip says why")
local row = V.table.rows[1]
eq(row.week.text .. " " .. plain(row.keys.text) .. " " .. row.drops.text, "3 See All 1", "the week's row: week 3, keys see All, its drop")
row.scripts.OnEnter(row)
local tip = plain(table.concat(GameTooltip.lines, "\\n"))
check(tip:find("Not tied to a team: see All", 1, true) and tip:find("Fang Necklace", 1, true) and not tip:find("Alt Bracers", 1, true), "the row's tooltip: its piece only, and the not tied line (" .. tip .. ")")
S:SetScope("Alt Guild")
eq(V.scope.opts.get(), "Cowfee", "the Raid tab's filter changing leaves Your season's pick")
check(V.cards.effort.value.text == "1 bosses, 1 drops", "and its view")
-- a team never raided with
V.scope.opts.set("Pug")
eq(S:Scope(), "Alt Guild", "picking here leaves the Raid tab's filter")
check(V.empty.shown and not V.body.shown, "Pug: the empty state")
eq(V.empty.text, "Nothing recorded with Pug for this character yet.", "naming the team")
check(V.emptyAll and V.emptyAll.shown and plain(V.emptyAll.label.text) == "Pick All in Team to see your whole season.", "a second line: pick All")
check(V.emptyAll.label.text:find("|c", 1, true) ~= nil, "muted")
check(V.emptyAll.arrow and V.emptyAll.arrow.shown, "with data under All it is a link")
V.emptyAll.scripts.OnClick(V.emptyAll)
eq(V.scope.opts.get() .. "/" .. S:Scope(), "all/Alt Guild", "a click picks All here only")
check(V.body.shown and not V.empty.shown and not V.emptyAll.shown, "and shows the whole season")
V.scope.opts.set("Pug")
-- a character with nothing at all: no link
me = { name = "Newbie", realm = "Stormrage" }
V.char.opts.set("Newbie-Stormrage")
local saveChars = CRTRecapDB.chars
CRTRecapDB.chars = {}
V.refresh()
check(V.empty.shown and not V.emptyAll.shown, "nothing recorded at all: no Pick All line")
CRTRecapDB.chars = saveChars
me = { name = "Cowfee", realm = "Stormrage" }
V.char.opts.set(ME)
-- All again: everything, as before
V.scope.opts.set("all")
eq(V.cards.effort.value.text, "6 bosses, 4 keys", "All: every boss and key")
eq(plain(V.table.rows[1].keys.text), "1, best +10", "All: keys in the row")

-- 6. Export follows the view ------------------------------------------------------------------------------------------
local text = P.ExportText(ME, "test-s2", "Cowfee")
check(text:find("Character: Cowfee, Team: Cowfee", 1, true) ~= nil, "the heading names the team (" .. text:sub(1, 120) .. ")")
check(text:find("Week 3,", 1, true) and not text:find("Week 1,", 1, true), "only its week, numbered as the season's")
check(text:find("See All,See All,See All,1,See All", 1, true) ~= nil, "keys, best key, dungeons and vault: see All; its drop:\\n" .. text)
check(text:find("Keystones,Not tied to a team: see All", 1, true) and text:find("Great Vault rewards,Not tied to a team: see All", 1, true), "the summary says not tied")
check(text:find("From this team's drops,+1.0", 1, true) ~= nil, "what its drops added")
check(not text:find("Alt Bracers", 1, true), "the other team's piece left out")
text = P.ExportText(ME, "test-s2", "all")
check(text:find("Character: Cowfee, Team: All", 1, true) and text:find("Week 1,", 1, true) and text:find("Keystones,4", 1, true), "All: the heading says All, every week and key")
text = P.ExportText(ME, "test-s2", "team")
check(text:find("Team: Before teams", 1, true) and text:find("Week 1,", 1, true) and not text:find("Week 3,", 1, true), "Before teams: the old week")
V.scope.opts.set("Alt Guild")
eq(P.ExportText(ME, "test-s2"), P.ExportText(ME, "test-s2", "Alt Guild"), "by default the page's pick")

-- 7. Saved data reads back ---------------------------------------------------------------------------------------------
local saved = ser(CRTRecapDB)
CRTRecapDB = assert(load("return " .. saved))()
R:Migrate()
eq(ser(CRTRecapDB), saved, "the team stamps read back the same")

print(string.format("%d passed, %d failed", passes, fails))
if fails > 0 then error("failures") end
`;
const dir = process.argv[2];
if (lauxlib.luaL_loadstring(L, to_luastring(harness)) !== lua.LUA_OK) { console.error(lua.lua_tojsstring(L, -1)); process.exit(1); }
const files = ['CRT_Modules/Timeline/Data.lua', 'CRT_Data/Bosses/Registry.lua', 'CRT_Modules/Late/Data.lua', 'CRT_Modules/Tattlebot/Data.lua',
  'CRT_Modules/Loot/Store.lua', 'CRT_Modules/SeasonStats/Data.lua', 'CRT_Modules/SeasonStats/RecapData.lua', 'CRT_Modules/SeasonStats/RecapRecord.lua',
  'CRT_Core/UI/CodeBox.lua', 'CRT_Modules/SeasonStats/Export.lua', 'CRT_Modules/SeasonStats/RecapPage.lua', 'CRT_Modules/SeasonStats/Page.lua',
  'CRT_Modules/Timeline/Reference.lua', 'CRT_Modules/Timeline/AbilityTip.lua'];
for (const f of files) {
  const p = path.join(dir, f);
  lua.lua_pushstring(L, to_luastring(fs.existsSync(p) ? fs.readFileSync(p, 'utf8') : 'error("missing ' + f + '")'));
}
if (lua.lua_pcall(L, files.length, 0, 0) !== lua.LUA_OK) { console.error('LUA ERROR:', lua.lua_tojsstring(L, -1)); process.exit(1); }
