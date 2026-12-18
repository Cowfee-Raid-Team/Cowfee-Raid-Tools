// The leader's Reminders tab (#1333, CRT_Modules/ReadyCheck/JobsTab.lua) on the Ready Check page (ReadyCheck/Page.lua):
// the tab shows only while CRTDB.readycheck.jobs.leader is on, Settings stays last, and its check box sits on the
// Settings tab with a (?). Its rows, for Alex's Ula'tek ready check lines (ready_check_lines.txt) and a fake raid:
// Skarghan's 4 lines as two and "+2", Whitecrows' one, a member with none "no reminders", a name the note holds who
// isn't in the raid "not in group". Its Shown column over the CRTReady addon message: J:4 from Skarghan is yes, J:2 is
// "2 of 4", J:off is off, nothing within 5 seconds is no CRT; a malformed J: or a secret sender is ignored. On
// READY_CHECK your CRT sends J:<your lines> (J:off with your reminders off) on the ready check window's prefix and
// channel, and the window (Window.lua) still answers Q with D: and W: and ignores J:.
// The real Notes Parse.lua, SpecWords.lua, Data.lua and Engine.lua read the note; the real colour, text-fit, tab strip
// and greyed-control helpers (theme_stub.js), the placement helper and CodeBox.lua's UI.ScrollBox draw the page.
// Usage: node run_readycheck_jobsleader.js <addon folder>
const fs = require('fs');
const path = require('path');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const themeLua = require('./theme_stub');
const placementLua = require('./placement_stub');

const root = process.argv[2];
if (!root) { console.error('usage: node run_readycheck_jobsleader.js <addon folder>'); process.exit(2); }
const read = (f) => fs.readFileSync(path.join(root, f), 'utf8').replace(/\r\n/g, '\n');
const panel = read('CRT_Core/UI/Panel.lua');
function slice(from, to) {
  const a = panel.indexOf(from), b = panel.indexOf(to);
  if (a < 0 || b < a) { console.error('FAIL ' + from + ' not found in Panel.lua'); process.exit(1); }
  return 'local ADDON, CRT = ...\nlocal UI = CRT.UI\n' + panel.slice(a, b);
}

const harness = themeLua([root]) + placementLua([root]) + `
local SRC = ...
local fails, passes = 0, 0
local function check(ok, what) if ok then passes = passes + 1 else fails = fails + 1 print("FAIL " .. what) end end
format = string.format
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function date() return "2026-12-17 20:00" end

-- Mock frames ---------------------------------------------------------------------------------------------------
local frames = {}
local noop = function() end
local methods = {}
local MT = { __index = function(_, k) return methods[k] or (type(k) == "string" and k:find("^%u") and noop) or nil end }
local function mock(kind, parent, name)
  local m = setmetatable({ kind = kind, parent = parent, name = name, shown = true, pts = {}, scripts = {}, w = 10, h = 10 }, MT)
  frames[#frames + 1] = m
  return m
end
function methods.SetPoint(self, point, a, b, c, d) self.pts[#self.pts + 1] = { point, a, b, c, d } end
function methods.ClearAllPoints(self) self.pts = {} end
function methods.GetPoint(self, i) local p = self.pts[i or 1] if p then return unpack(p) end end
function methods.GetNumPoints(self) return #self.pts end
function methods.SetSize(self, w, h) self.w, self.h = w, h end
function methods.SetWidth(self, w) self.w = w end
function methods.SetHeight(self, h) self.h = h end
function methods.GetWidth(self) return self.w end
function methods.GetHeight(self) return self.h end
function methods.GetCenter() return 960, 540 end
function methods.GetEffectiveScale() return 1 end
function methods.GetScale(self) return self.scale or 1 end
function methods.SetScale(self, s) self.scale = s end
function methods.GetName(self) return self.name end
function methods.GetParent(self) return self.parent end
function methods.Show(self) if not self.shown then self.shown = true local s = self.scripts.OnShow if s then s(self) end end end
function methods.Hide(self) if self.shown then self.shown = false local s = self.scripts.OnHide if s then s(self) end end end
function methods.SetShown(self, on) if on then self:Show() else self:Hide() end end
function methods.IsShown(self) return self.shown end
function methods.IsVisible(self) local f = self while f do if not f.shown then return false end f = f.parent end return true end
function methods.SetScript(self, k, fn) self.scripts[k] = fn end
function methods.GetScript(self, k) return self.scripts[k] end
function methods.HookScript(self, k, fn) local old = self.scripts[k] self.scripts[k] = function(...) if old then old(...) end fn(...) end end
function methods.RegisterEvent(self, e) self.events = self.events or {} self.events[e] = true end
function methods.CreateTexture(self) return mock("Texture", self) end
function methods.CreateFontString(self, _, _, font) local fs = mock("FontString", self) fs.font = font return fs end
function methods.SetText(self, t) self.text = t end
function methods.GetText(self) return self.text end
function methods.SetTextColor(self, r, g, b) self.color = { r, g, b } end
function methods.GetStringWidth(self) return #(tostring(self.text or "")) * 6 end
function methods.GetUnboundedStringWidth(self) return #(tostring(self.text or "")) * 6 end
function methods.GetStringHeight(self) return fontHeight end
function methods.SetChecked(self, on) self.checked = on and true or false end
function methods.GetChecked(self) return self.checked == true end
function methods.SetEnabled(self, on) self.enabled = on and true or false end
function methods.IsEnabled(self) return self.enabled ~= false end
function methods.GetFrameLevel(self) return self.level or 1 end
function methods.HasFocus() return false end
function methods.SetScrollChild(self, c) self.child = c end
function methods.IsMouseOver() return false end
fontHeight = 12

UIParent = mock("Frame", nil, "UIParent")
function CreateFrame(kind, name, parent) local f = mock(kind, parent, name) if name then _G[name] = f end return f end

-- The game ----------------------------------------------------------------------------------------------------
local clock = 1000
function GetTime() return clock end
local SECRET = setmetatable({}, { __tostring = function() return "secret" end })
function issecretvalue(v) return rawequal(v, SECRET) end
function InCombatLockdown() return false end
local timers = {}
C_Timer = { After = function(delay, fn) timers[#timers + 1] = { at = clock + delay, fn = fn } end }
local function tick(seconds)
  clock = clock + seconds
  local i = 1
  while i <= #timers do
    local t = timers[i]
    if t.at <= clock then table.remove(timers, i) t.fn() else i = i + 1 end
  end
end
local function fire(event, ...)
  for _, f in ipairs(frames) do
    if f.events and f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
  end
end
local sent = {}
C_ChatInfo = { RegisterAddonMessagePrefix = function() end,
  SendAddonMessage = function(prefix, text, channel) sent[#sent + 1] = { prefix = prefix, text = text, channel = channel } end }
local tipLines = {}
GameTooltip = mock("GameTooltip")
function GameTooltip.SetText(_, t) tipLines = { t } end
function GameTooltip.AddLine(_, t) tipLines[#tipLines + 1] = t end
UIErrorsFrame = mock("Frame")

-- A raid of six: you (Cheoeqar, a Holy Priest), Skarghan (an Arms Warrior from another realm, spec seen), Whitecrows,
-- Bystander (named on no ready line, spec never seen), Lulu and Rest (a Resto Druid from another realm, spec seen).
local RAID = {
  { "Cheoeqar", "PRIEST", 1, "HEALER" }, { "Skarghan-Kel'Thuzad", "WARRIOR", 1, "DAMAGER" },
  { "Whitecrows", "PRIEST", 2, "HEALER" }, { "Bystander", "MAGE", 2, "DAMAGER" }, { "Lulu", "DRUID", 1, "HEALER" },
  { "Rest-Other", "DRUID", 2, "HEALER" },
}
-- specs as last seen (Groups.CachedSpec), by "Name-Realm"
local SPECS = { ["skarghan-kel'thuzad"] = 71, ["rest-other"] = 105 }
local function idx(unit) if unit == "player" then return 1 end return tonumber(type(unit) == "string" and unit:match("^raid(%d+)$") or "") end
function IsInRaid() return true end
LE_PARTY_CATEGORY_INSTANCE = 2
function IsInGroup(category) return category == nil end
function GetNumGroupMembers() return #RAID end
function GetNumSubgroupMembers() return 4 end
function GetRaidRosterInfo(i) local m = RAID[i] if m then return m[1], 0, m[3], 80, m[2], m[2] end end
function GetUnitName(unit) local m = RAID[idx(unit) or 0] return m and m[1] end
-- the game's UnitName: the name, and the realm for a player of another realm (nil for your own)
function UnitName(unit) local n = GetUnitName(unit) if n then return n:match("^[^-]+"), n:match("%-(.+)$") end end
function UnitFullName(unit) local n = GetUnitName(unit) if n then return n:match("^[^-]+"), n:match("%-(.+)$") end end
function UnitClass(unit) local m = RAID[idx(unit) or 0] if m then return m[2], m[2] end end
function UnitGroupRolesAssigned(unit) local m = RAID[idx(unit) or 0] return m and m[4] or "NONE" end
function UnitIsUnit(a, b) return idx(a) ~= nil and idx(a) == idx(b) end
function UnitIsGroupLeader(unit) return unit == "player" end
function UnitIsGroupAssistant() return false end
function Ambiguate(name) return (name:gsub("%-.*", "")) end
function GetNormalizedRealmName() return "Area52" end
function GetInventoryItemDurability() return 80, 100 end
function GetInventoryItemTexture() return 1 end
function GetNumClasses() return 13 end
local CLASSES = { { "Warrior", "WARRIOR" }, { "Paladin", "PALADIN" }, { "Hunter", "HUNTER" }, { "Rogue", "ROGUE" },
  { "Priest", "PRIEST" }, { "Death Knight", "DEATHKNIGHT" }, { "Shaman", "SHAMAN" }, { "Mage", "MAGE" },
  { "Warlock", "WARLOCK" }, { "Monk", "MONK" }, { "Druid", "DRUID" }, { "Demon Hunter", "DEMONHUNTER" }, { "Evoker", "EVOKER" } }
function GetClassInfo(i) local c = CLASSES[i] if c then return c[1], c[2], i end end
C_SpecializationInfo = { GetSpecialization = function() return 2 end,
  GetSpecializationInfo = function() return 257, "Holy", "", 0, "HEALER" end }
C_Spell = { GetSpellInfo = function(id) return { name = "Spell" .. id, iconID = id } end, GetSpellTexture = function() return 1 end,
  GetSpellName = function(id) return "Spell" .. id end }
RAID_CLASS_COLORS = { PRIEST = { r = 1, g = 1, b = 1 }, WARRIOR = { r = 0.78, g = 0.61, b = 0.43 }, MAGE = { r = 0.25, g = 0.78, b = 0.92 },
  DRUID = { r = 1, g = 0.49, b = 0.04 } }

-- A stand-in CRT ---------------------------------------------------------------------------------------------
local jobs = { call = true, seconds = 8, size = 1, leader = false }
local CRT = { db = {
  ui = {}, classCache = {},
  notes = { list = { [1] = { raw = READY_TEXT, name = "Ula'tek" } }, active = 1, nextId = 2, trustedOnly = true,
    alert = { enabled = true, seconds = 10 }, window = {} },
  consumables = { enabled = true, notStarter = false, lowMinutes = 10 },
  readycheck = { tab = "auto", auto = true, onPull = false, output = "self", raidsOnly = true, notLFR = true, include = {},
    buffLock = true, fadeOnPull = true, earlyPull = true, earlyPullOutput = "self", flaskWarn = 5, lowFlask = true, jobs = jobs,
    window = { enabled = false, leadOnly = true, seconds = 30, scale = 100, groupBuffsOnly = true, order = {}, sort = "group",
      classBars = true, locked = false, holdOnHover = true, opacity = 90, border = true, columns = {} } },
} }
function CRT:Print() end
CRT.Alerts = { onPull = {}, OnChange = function() end, RegisterBlock = function() end }
local pages, helps = {}, {}
local UI = { PAGE_W = 1026, PAGE_H = 560 }
CRT.UI = UI
function UI:RegisterLayer() end
function UI:SkinCloseButton() end
function UI:RegisterPreview() end
function UI:IsModern() return false end
function UI:RegisterPage(key, title, build) pages[key] = build end
function UI:SetTabSelected(b, on) b.selectedTab = on end
function UI:Show() end
function UI:SkinScrollBar() end
function UI.ScrollGutter() return 14 end
function UI.ResetButton(parent) return CreateFrame("Button", nil, parent) end
function UI.PreviewButton(parent) local b = CreateFrame("Button", nil, parent) b.refresh = noop return b end
function UI.HelpRight(target, title, text) helps[#helps + 1] = { target = target, title = title, text = text } return CreateFrame("Button", nil, target.parent) end
function UI.Slider(parent, text) local r = CreateFrame("Frame", nil, parent) r.label = text r.refresh = noop return r end
CRT.AlertAreas = { ALIGN_OPTIONS = {} }
function UI.Dropdown(parent, text) local r = CreateFrame("Frame", nil, parent) r.label = text r.refresh = noop return r end
assert(load(SRC.locale, "Locale"))("CowfeeRaidTools", CRT)
CRT_THEME(CRT, UI)
CRT_PLACEMENT(CRT)
CRT.RaidReport = { Buffs = function() return {} end, Buff = function() return nil end, CHECKS = {},
  ReadGroup = function() return {} end, Classes = function() return {} end, Cell = function() return {} end }
CRT.Consumables = { QUESTION_MARK = 1, LowMinutes = function() return 10 end, Entries = function() return {} end, ItemIcon = function() return 1 end }
CRT.ConsumablesBar = { LongTime = function() return "1m" end }
local function normalize(n) if type(n) ~= "string" or n == "" then return "" end return n:find("-", 1, true) and n or (n .. "-Area52") end
CRT.Groups = { CachedRole = function() return nil end, Normalize = normalize,
  CachedSpec = function(name) return SPECS[normalize(name):lower()] end,
  PlayerSpecID = function() return 257 end }
-- the roster spec words read (Notes/SpecWords.lua's Players)
CRT.AlertRoster = { ClassOf = function() return nil end, Players = function()
  local out = {}
  for _, m in ipairs(RAID) do out[#out + 1] = { key = normalize(m[1]), name = m[1]:match("^[^-]+"), class = m[2] } end
  return out
end }

for _, f in ipairs({ "fade", "themed", "codebox", "parse", "specwords", "data", "engine", "window", "page", "jobstab" }) do
  assert(load(SRC[f], f))("CowfeeRaidTools", CRT)
end
local Tab, Parser = CRT.ReadyJobsTab, CRT.NoteParser
check(Tab and type(Tab.Rows) == "function" and type(Tab.Build) == "function", "JobsTab.lua makes CRT.ReadyJobsTab")
fire("PLAYER_LOGIN")

-- The page and its tabs --------------------------------------------------------------------------------------
local page = CreateFrame("Frame", nil, UIParent)
page.shown = false
pages.readycheck(page)
page:Show()
local strip = {}
for _, f in ipairs(frames) do
  if f.kind == "Button" and f.parent == page and f.text and f.text.text then strip[#strip + 1] = f end
end
local function tabNamed(label) for _, b in ipairs(strip) do if b.text.text == label then return b end end end
local reminders, settingsTab = tabNamed("Reminders"), tabNamed("Settings")
check(reminders ~= nil and settingsTab ~= nil, "the page has a Reminders tab and a Settings tab")
check(strip[#strip] == settingsTab, "Settings is the last tab")
local function shownTabs() local out = {} for _, b in ipairs(strip) do if b:IsShown() then out[#out + 1] = b.text.text end end return table.concat(out, ",") end
check(reminders and not reminders:IsShown(), "leader view off (the default): no Reminders tab: " .. shownTabs())
-- the check box on the Settings tab
local leaderBox
for _, f in ipairs(frames) do
  if f.kind == "CheckButton" then
    for _, g in ipairs(frames) do
      if g.kind == "FontString" and g.parent == f.parent and g.text == "Leader view of ready check reminders" and g.pts[1] and g.pts[1][2] == f then leaderBox = f end
    end
  end
end
check(leaderBox ~= nil, "Settings has the Leader view of ready check reminders box")
local helped = false
for _, h in ipairs(helps) do if h.target == leaderBox and h.title == "Leader view of ready check reminders" then helped = true end end
check(helped, "the box has a (?)")
check(leaderBox and leaderBox.checked == false, "the box is off")
-- its group sits under Ready check reminders (#1332: its Size slider, a 32 high row, is the group's last), inside the tab
local sizeRow, leaderTitle
for _, f in ipairs(frames) do
  if f.label == "Size" and f.parent == leaderBox.parent then sizeRow = f end
  if f.kind == "FontString" and f.text == "Leader view" then leaderTitle = f end
end
local sizeY, titleY = sizeRow and sizeRow.pts[1][3], leaderTitle and leaderTitle.pts[1][3]
check(sizeY and titleY and titleY <= sizeY - (UI.CONTROL_ROW_H or 32) - 8, "Leader view sits below Ready check reminders: " .. tostring(titleY) .. " vs " .. tostring(sizeY))
check(leaderBox.pts[1][3] - 24 >= -(UI.PAGE_H - 66), "and inside the tab's height: " .. tostring(leaderBox.pts[1][3]))
-- the Reminders tab can't be picked while off
reminders.scripts.OnClick(reminders)
check(CRT.db.readycheck.tab ~= "jobs", "while off, Reminders can't be opened (falls back): " .. tostring(CRT.db.readycheck.tab))
settingsTab.scripts.OnClick(settingsTab)
-- turn it on
leaderBox.checked = true
leaderBox.scripts.OnClick(leaderBox)
check(jobs.leader == true, "ticking the box turns the leader view on")
check(reminders:IsShown(), "leader view on: the Reminders tab shows: " .. shownTabs())
check(strip[#strip] == settingsTab and settingsTab:IsShown(), "Settings is still last")
local rx, sx = reminders.pts[1] and reminders.pts[1][4], settingsTab.pts[1] and settingsTab.pts[1][4]
check(rx and sx and rx < sx, "Reminders sits before Settings")
-- open it
reminders.scripts.OnClick(reminders)
check(CRT.db.readycheck.tab == "jobs", "the Reminders tab opens")

-- Rows ---------------------------------------------------------------------------------------------------------
local function rowsDrawn()
  local out = {}
  for _, f in ipairs(frames) do
    if f.kind == "Frame" and f.data and f.nameText and f:IsShown() then out[f.data.name] = f end
  end
  return out
end
local rows = rowsDrawn()
local sk, wc, by = rows.Skarghan, rows.Whitecrows, rows.Bystander
check(sk and wc and by and rows.Cheoeqar and rows.Lulu and rows.Rest, "a row for every member")
check(sk and sk.nameText.text == "Skarghan", "names without realms")
check(sk and sk.nameText.color[1] == 0.78, "names in their class colour")
check(sk and #sk.data.texts == 4, "Skarghan has his 4 lines: " .. tostring(sk and #sk.data.texts))
check(sk and sk.jobText.text == "Tentacle Soak: Left Soak #2 Eggs, Tentacle Soak: Left Soak #1 Eggs, +2", "his first two, then +2: " .. tostring(sk and sk.jobText.text))
check(wc and wc.jobText.text == "Healer CD: Hymn on the second egg", "Whitecrows' one line: " .. tostring(wc and wc.jobText.text))
check(by and by.jobText.text:find("no reminders", 1, true) and by.jobText.text:find("|c", 1, true), "Bystander: no reminders, in the warn colour")
check(rows.Lichkingstoy and rows.Lichkingstoy.data.notInGroup and rows.Lichkingstoy.shownText.text:find("not in group", 1, true), "a name the note holds who isn't in the raid: not in group")
check(rows.Granddh and rows.Granddh.jobText.text:find("|T", 1, true), "markers drawn as icons: " .. tostring(rows.Granddh and rows.Granddh.jobText.text))
-- sorted by group, then name; not in group last
local order = {}
for _, r in pairs(rows) do order[#order + 1] = r end
table.sort(order, function(a, b) return a.pts[1][3] > b.pts[1][3] end)
local names, restOut = {}, true
for i = 1, 6 do names[i] = order[i].data.name end
for i = 7, #order do restOut = restOut and order[i].data.notInGroup == true end
check(table.concat(names, ",") == "Cheoeqar,Lulu,Skarghan,Bystander,Rest,Whitecrows" and restOut and #order > 6,
  "sorted by group then name, those not in the group after: " .. table.concat(names, ","))
-- the row's height follows its text, at two font sizes
check(sk.h == 12 + 6, "a row as tall as its text plus padding: " .. sk.h)
fontHeight = 20
for _, fn in ipairs(UI.fontListeners) do fn() end
check(sk.h == 20 + 6, "a bigger font: a taller row: " .. sk.h)
local skTop, byTop = -sk.pts[1][3], -rows.Bystander.pts[1][3]
check(byTop - skTop == 26, "the rows under it move down with it: " .. (byTop - skTop))
fontHeight = 12
for _, fn in ipairs(UI.fontListeners) do fn() end
check(sk.h == 18, "and back")
-- a theme switch repaints the headings
local headPlayer
for _, f in ipairs(frames) do if f.kind == "FontString" and f.label == "Player" then headPlayer = f end end
local before = headPlayer and headPlayer.text
UI.SwitchTheme("nitro")
check(headPlayer and headPlayer.text ~= before and headPlayer.text:find("Player", 1, true), "a theme switch repaints the headings")
UI.SwitchTheme("blizzard")
-- the tooltip lists every line
sk.scripts.OnEnter(sk)
check(#tipLines == 5 and tipLines[5] == "Healthstone after the first egg", "the row's tooltip has all 4 lines")
check(sk.shownText.text:find("-", 1, true), "before any ready check: -")

-- Comms --------------------------------------------------------------------------------------------------------
sent = {}
fire("READY_CHECK", "Cheoeqar", 35)
local j
for _, s in ipairs(sent) do if s.text:find("^J:") then j = s end end
check(j and j.prefix == "CRTReady" and j.channel == "RAID", "READY_CHECK sends a J: on CRTReady to the raid")
check(j and j.text == "J:" .. #Parser.ReadyFor(Parser.Parse(READY_TEXT)), "it carries your count: " .. tostring(j and j.text))
check(j and j.text == "J:2", "you (Cheoeqar) have 2 lines: " .. tostring(j and j.text))
rows = rowsDrawn()
check(rows.Cheoeqar.shownText.text:find("yes", 1, true), "your own row: yes at once")
check(rows.Skarghan.shownText.text:find("...", 1, true), "waiting for the others")
local function msg(text, sender) fire("CHAT_MSG_ADDON", "CRTReady", text, "RAID", sender) rows = rowsDrawn() end
msg("J:4", "Skarghan-Kel'Thuzad")
check(rows.Skarghan.shownText.text:find("yes", 1, true) and rows.Skarghan.shownText.text:find("|c", 1, true), "J:4 from Skarghan: yes")
msg("J:2", "Skarghan-Kel'Thuzad")
check(rows.Skarghan.shownText.text:find("2 of 4", 1, true), "J:2 from Skarghan: 2 of 4: " .. rows.Skarghan.shownText.text)
msg("J:off", "Whitecrows")
check(rows.Whitecrows.shownText.text:find("off", 1, true), "J:off: off")
-- malformed, other prefixes, secret senders: ignored
for _, bad in ipairs({ "J:", "J:x", "J:-1", "J:4:5", "J:100", "j:4", "J: 4", "J:off ", "J:4\\n" }) do
  msg(bad, "Bystander")
end
fire("CHAT_MSG_ADDON", "OtherPrefix", "J:0", "RAID", "Bystander")
fire("CHAT_MSG_ADDON", "CRTReady", "J:0", "RAID", SECRET)
fire("CHAT_MSG_ADDON", "CRTReady", SECRET, "RAID", "Bystander")
rows = rowsDrawn()
check(rows.Bystander.shownText.text:find("...", 1, true), "malformed J:, another prefix and a secret sender or text are ignored: " .. rows.Bystander.shownText.text)
tick(5)
rows = rowsDrawn()
check(rows.Bystander.shownText.text:find("no answer", 1, true), "nothing within 5 s: no answer")
check(rows.Lulu.shownText.text:find("no answer", 1, true), "Lulu too")
check(rows.Skarghan.shownText.text:find("2 of 4", 1, true), "answers stay")
rows.Bystander.scripts.OnEnter(rows.Bystander)
check(tipLines[#tipLines] == "No reply: no CRT, or the game held addon messages (for example during an encounter).", "no answer's tooltip says why: " .. tostring(tipLines[#tipLines]))
-- a second ready check within 5 s: the first one's timer gives no early no answer
fire("READY_CHECK", "Cheoeqar", 35)
tick(3)
fire("READY_CHECK", "Cheoeqar", 35)
tick(3) -- 6 s after the first, 3 after the second
rows = rowsDrawn()
check(rows.Bystander.shownText.text:find("...", 1, true), "3 s into a second ready check: still waiting: " .. rows.Bystander.shownText.text)
tick(2.5)
rows = rowsDrawn()
check(rows.Bystander.shownText.text:find("no answer", 1, true), "5 s after the second: no answer")
-- a new ready check starts again
fire("READY_CHECK", "Cheoeqar", 35)
rows = rowsDrawn()
check(rows.Skarghan.shownText.text:find("...", 1, true), "a new ready check forgets the last answers")
-- your reminders off: J:off
jobs.call = false
sent = {}
fire("READY_CHECK", "Cheoeqar", 35)
j = nil
for _, s in ipairs(sent) do if s.text:find("^J:") then j = s end end
check(j and j.text == "J:off", "with your reminders off you send J:off")
jobs.call = true
-- the note changes: the rows follow
CRT.db.notes.list[1].raw = "tag:Bystander;assign:Stand still;\\ntag:Group2;assign:Group two;\\ntag:healer;assign:Heal;"
CRT.Notes:Fire()
rows = rowsDrawn()
check(rows.Bystander.jobText.text == "Stand still, Group two" and rows.Skarghan.jobText.text:find("no reminders", 1, true), "a note change redraws the rows: " .. rows.Bystander.jobText.text)
-- each member is asked by unit, so group and role words count for them as their own CRT counts them
check(rows.Whitecrows.jobText.text == "Group two, Heal" and rows.Lulu.jobText.text == "Heal", "group and role words match each member: " .. rows.Whitecrows.jobText.text)
-- members asked by unit carry their realm and their spec as last seen, as their own CRT reads them
CRT.db.notes.list[1].raw = "tag:melee;assign:Melee stack;\\ntag:RestoDruid1;assign:Resto one;\\ntag:healer Bystander;assign:Heal or stand;"
CRT.Notes:Fire()
rows = rowsDrawn()
check(rows.Skarghan.jobText.text == "Melee stack", "a melee DPS with a spec seen matches tag:melee: " .. rows.Skarghan.jobText.text)
check(rows.Rest.jobText.text == "Resto one, Heal or stand", "a member of another realm matches a numbered spec word: " .. rows.Rest.jobText.text)
local inGroupRows = 0
for _, r in pairs(rows) do if r.data.notInGroup then inGroupRows = inGroupRows + 1 end end
check(inGroupRows == 0, "tag:healer, melee and spec words never make a not in group row: " .. inGroupRows)
-- Bystander's spec isn't known and the note uses spec and melee words: a count that differs is muted with a ?
fire("READY_CHECK", "Cheoeqar", 35)
msg("J:2", "Bystander")
check(rows.Bystander.shownText.text:find("2 of 1?", 1, true) and rows.Bystander.shownText.text:find(UI.Hex("muted"), 1, true), "unknown spec: 2 of 1? muted: " .. rows.Bystander.shownText.text)
msg("J:2", "Skarghan-Kel'Thuzad")
check(rows.Skarghan.shownText.text:find("2 of 1", 1, true) and not rows.Skarghan.shownText.text:find("?", 1, true) and rows.Skarghan.shownText.text:find(UI.Hex("warn"), 1, true), "spec known: 2 of 1 in warn")
-- no ready check lines, or no note: the message alone, no rows
CRT.db.notes.list[1].raw = "Just some text"
CRT.Notes:Fire()
local emptyText
for _, f in ipairs(frames) do if f.kind == "FontString" and f:IsShown() and type(f.text) == "string" and f.text:find("no ready check lines", 1, true) then emptyText = f end end
check(emptyText ~= nil and next(rowsDrawn()) == nil, "a note without ready check lines: the message and no rows")
CRT.db.notes.active = nil
CRT.Notes:Fire()
emptyText = nil
for _, f in ipairs(frames) do if f.kind == "FontString" and f:IsShown() and type(f.text) == "string" and f.text:find("No raid note in use.", 1, true) then emptyText = f end end
check(emptyText ~= nil and next(rowsDrawn()) == nil, "no note: the message and no rows")
CRT.db.notes.active = 1
CRT.db.notes.list[1].raw = READY_TEXT
CRT.Notes:Fire()
check(next(rowsDrawn()) ~= nil, "a note with lines again: rows")

-- one shared helper for the names on a line: Parse.lua's PlayerTags (Raid Notes' proposals read it too)
check(SRC.jobstab:find("PlayerTags(", 1, true) and not SRC.jobstab:find("ClassAt(", 1, true), "JobsTab reads names with Parser.PlayerTags")
check(table.concat(Parser.PlayerTags({ "Abu", "healer", "Demon", "Hunter", "G2", "Group", "3", "RestoDruid2" }, true), ",") == "Abu", "PlayerTags with spec words left out")
check(table.concat(Parser.PlayerTags({ "Abu", "healer", "RestoDruid2" }), ",") == "Abu,RestoDruid2", "PlayerTags keeps spec words unless asked")

-- The ready check window still reads D:, W: and Q, and ignores J: ----------------------------------------------
sent = {}
fire("CHAT_MSG_ADDON", "CRTReady", "J:3", "RAID", "Bystander")
check(#sent == 0, "the window sends nothing for a J:")
tick(6) -- past its once-in-5-seconds reply
fire("CHAT_MSG_ADDON", "CRTReady", "Q", "RAID", "Bystander")
local d, w = false, false
for _, s in ipairs(sent) do if s.text:find("^D:%d+$") then d = true end if s.text:find("^W:") then w = true end end
check(d and w, "Q is still answered with D: and W:")
local wsrc = SRC.window
check(wsrc:find('text:match("^D:(%d+)$")', 1, true) and wsrc:find('text:match("^W:([%dxn]+):([%dxn]+)$")', 1, true) and wsrc:find('if text == "Q" then', 1, true),
  "the window's handler still reads D:, W: and Q by their exact patterns")

-- turning it off hides the tab and leaves it
settingsTab.scripts.OnClick(settingsTab)
reminders.scripts.OnClick(reminders)
jobs.leader = false
page:Hide() page:Show()
check(not reminders:IsShown() and CRT.db.readycheck.tab ~= "jobs", "turned off: the tab hides and the page leaves it")

print(passes .. " passed, " .. fails .. " failed")
if fails > 0 then error(fails .. " leader view checks failed") end
`;

const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);
lua.lua_pushstring(L, to_luastring(read('CRT_Dev/Tests/ready_check_lines.txt')));
lua.lua_setglobal(L, to_luastring('READY_TEXT'));
if (lauxlib.luaL_loadstring(L, to_luastring(harness)) !== lua.LUA_OK) { console.error(lua.lua_tojsstring(L, -1)); process.exit(1); }
lua.lua_newtable(L);
const SRC = {
  fade: slice('local fades = {}', 'function UI.SetFrameTitle'),
  themed: slice('UI.themed = {}', "-- The game's grey stone"),
  locale: read('CRT_Core/Locale.lua'), codebox: read('CRT_Core/UI/CodeBox.lua'),
  parse: read('CRT_Modules/Notes/Parse.lua'), specwords: read('CRT_Modules/Notes/SpecWords.lua'),
  data: read('CRT_Modules/Notes/Data.lua'), engine: read('CRT_Modules/Notes/Engine.lua'),
  window: read('CRT_Modules/ReadyCheck/Window.lua'), page: read('CRT_Modules/ReadyCheck/Page.lua'),
  jobstab: read('CRT_Modules/ReadyCheck/JobsTab.lua'),
};
for (const [k, v] of Object.entries(SRC)) { lua.lua_pushstring(L, to_luastring(v)); lua.lua_setfield(L, -2, to_luastring(k)); }
if (lua.lua_pcall(L, 1, 0, 0) !== lua.LUA_OK) { console.log('LUA ERROR: ' + lua.lua_tojsstring(L, -1)); process.exit(1); }
console.log('ok ready check leader view: the Reminders tab, its rows and the J: answers');
