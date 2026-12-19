// The shared start of the Season Stats > Progression harnesses (run_season_progress.js, run_season_offnights.js): the
// game stand-ins (dates fixed at 2026-12-18 20:00, the group, addon messages, frames that keep where they were put, the
// UI helpers), the test seasons and bosses, the Late Tracker schedule (the first Tuesday's weekday and two days on), and
// CRT.SeasonProgress loaded. A harness passes its own checks (Lua, run after this start in one chunk, with check, eq,
// plain, key, at, S, Prog, B and the rest in scope). Each harness file is its own main chunk, so each stays under Lua's
// 200 locals.
const fs = require('fs');
const path = require('path');
const themeLua = require('./theme_stub');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');

const SETUP = `
local timelineSrc, registrySrc, lateSrc, tattleSrc, lootSrc, dataSrc, recapDataSrc, commSrc, progSrc, codeBoxSrc, exportSrc, recapPageSrc, progPageSrc, pageSrc, tocSrc, referenceSrc, abilityTipSrc, coreSrc, s2Src, s3Src, chartSrc, winSrc, recapProgSrc = ...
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
-- C_Timer.After keeps its callbacks in TIMERS: flushTimers() runs them
local TIMERS = {}
local function flushTimers() local list = TIMERS TIMERS = {} for _, fn in ipairs(list) do fn() end return #list end
C_Timer = { After = function(_, fn) TIMERS[#TIMERS + 1] = fn end, NewTicker = function() return { Cancel = function() end } end }
C_DateAndTime = { GetSecondsUntilWeeklyReset = function() return 3 * DAY end }
-- as the game's: with no year, the day and month only (SHORTDATENOYEAR)
FormatShortDate = function(d, m, y) if y == nil then return string.format("%02d/%02d", m, d) end return string.format("%02d/%02d/%02d", m, d, y) end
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
      CreateTexture = function(self, _, layer, _, sub) local x = mock() x.parent = self x.layer, x.sublevel = layer, sub self.kids[#self.kids + 1] = x return x end,
      SetGradient = function(self, o, a, b) self.gradient = { o, a, b } end,
      CreateLine = function(self) local x = mock() x.parent = self self.kids[#self.kids + 1] = x return x end,
      CreateFontString = function(self) local x = mock() x.parent = self x.isText = true self.kids[#self.kids + 1] = x return x end,
      GetStringWidth = function(self) return #plain(self.text or "") * 6 * (self.fontSize or 12) / 12 end,
      SetFont = function(self, path, size) self.fontSize = size end,
      SetJustifyH = function(self, v) self.justify = v end,
      SetAlpha = function(self, v) self.alpha = v end,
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
CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end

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
`;

const TAIL = `
print(string.format("%d passed, %d failed", passes, fails))
if fails > 0 then error("failures") end
`;

module.exports = function runProgress(tests) {
  const L = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(L);
  const harness = themeLua(process.argv.slice(2)) + SETUP + tests + TAIL;
  const dir = process.argv[2];
  if (lauxlib.luaL_loadstring(L, to_luastring(harness)) !== lua.LUA_OK) { console.error(lua.lua_tojsstring(L, -1)); process.exit(1); }
  const files = ['CRT_Modules/Timeline/Data.lua', 'CRT_Data/Bosses/Registry.lua', 'CRT_Modules/Late/Data.lua', 'CRT_Modules/Tattlebot/Data.lua',
    'CRT_Modules/Loot/Store.lua', 'CRT_Modules/SeasonStats/Data.lua', 'CRT_Modules/SeasonStats/RecapData.lua', 'CRT_Core/Comm.lua',
    'CRT_Modules/SeasonStats/Progression.lua', 'CRT_Core/UI/CodeBox.lua', 'CRT_Modules/SeasonStats/Export.lua', 'CRT_Modules/SeasonStats/RecapPage.lua',
    'CRT_Modules/SeasonStats/ProgressionPage.lua', 'CRT_Modules/SeasonStats/Page.lua', 'CowfeeRaidTools.toc', 'CRT_Modules/Timeline/Reference.lua',
    'CRT_Modules/Timeline/AbilityTip.lua', 'CRT_Core/Core.lua', 'CRT_Data/Seasons/Midnight-S2/Season.lua', 'CRT_Data/Seasons/Midnight-S3/Season.lua',
    'CRT_Modules/SeasonStats/ProgressionChart.lua', 'CRT_Modules/SeasonStats/ProgressionWindow.lua',
    'CRT_Modules/SeasonStats/ProgressionRecap.lua'];
  lua.lua_checkstack(L, files.length + 2); // more arguments than Lua's default stack room
  for (const f of files) {
    const p = path.join(dir, f);
    lua.lua_pushstring(L, to_luastring(fs.existsSync(p) ? fs.readFileSync(p, 'utf8') : 'error("missing ' + f + '")'));
  }
  if (lua.lua_pcall(L, files.length, 0, 0) !== lua.LUA_OK) { console.error('LUA ERROR:', lua.lua_tojsstring(L, -1)); process.exit(1); }
};
