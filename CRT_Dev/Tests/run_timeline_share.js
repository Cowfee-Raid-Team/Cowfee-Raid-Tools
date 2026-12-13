// Share reminders (#1328): CRT_Modules/Timeline/ExportReminders.lua, ShareReminders.lua and ExportTab.lua, over the real
// reminders, importer (ImportReminders.lua), share engine (CRT_Core/Share.lua, Alerts/Share.lua) and send queue
// (CRT_Core/Comm.lua), on mock frames. Export: only your Only me reminders (never one for someone else or on a Raid
// note), ones that follow a boss ability left out and counted, the header and difficulty groups, route order, and a
// round trip through Import.Parse/Plan/Apply that gives back every time, phase, text, spell, Show from, colour and speech
// setting. The name swap: whole words, any case, no realm, never inside another word. Send: whispered to one member in
// parts with a hash, refused in combat or to someone outside the group, the status line through got/yes/no and no
// answer. Receive: the parts put together, a bad hash, a timeout, a sender outside the group, a send for someone else and
// a group channel ignored; the popup held through combat, one at a time, a newer one from the same player in its place;
// Accept merges (new and replaces yours, a Raid note one never touched) and says so; Decline and Escape answer no.
// The Export tab: its dropdowns, box, status lines and Send button.
// Usage: node run_timeline_share.js <addon folder>
const fs = require('fs');
const themeLua = require('./theme_stub');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const L = lauxlib.luaL_newstate(); lualib.luaL_openlibs(L);
const FILES = [
  'CRT_Modules/Timeline/Data.lua', 'CRT_Modules/Timeline/Database.lua', 'CRT_Modules/Timeline/Reference.lua', 'CRT_Modules/Timeline/Lanes.lua',
  'CRT_Modules/Alerts/Rules.lua', 'CRT_Modules/Alerts/Engine.lua', 'CRT_Modules/Alerts/Speech.lua',
  'CRT_Modules/Notes/Parse.lua', 'CRT_Modules/Notes/SpecWords.lua', 'CRT_Modules/Notes/Data.lua', 'CRT_Modules/Notes/Engine.lua',
  'CRT_Modules/Alerts/Reminders.lua', 'CRT_Modules/Alerts/Special.lua', 'CRT_Modules/Alerts/Draft.lua',
  'CRT_Core/Share.lua', 'CRT_Core/Comm.lua', 'CRT_Modules/Alerts/Share.lua',
  'CRT_Core/UI/CodeBox.lua', 'CRT_Modules/Timeline/ImportReminders.lua', 'CRT_Modules/Timeline/ExportReminders.lua',
  'CRT_Modules/Timeline/ImportWindow.lua', 'CRT_Modules/Timeline/ExportTab.lua',
  // the last two are loaded by hand: the comm file (its event frame) and the registry
  'CRT_Modules/Timeline/ShareReminders.lua', 'CRT_Data/Bosses/Registry.lua',
];
const d = process.argv[2];
const harness = themeLua(d) + `
local sources = { ... }
local registry = table.remove(sources)
local shareSrc = table.remove(sources)
local function mock(kind, parent, template)
  local m = { kind = kind, parent = parent, template = template, shown = true, enabled = true, checked = false, text = "", pts = {}, w = 0, h = 0 }
  return setmetatable(m, { __index = function(t, k)
    if type(k) ~= "string" or not k:find("^%u") then return nil end
    if k == "CreateFontString" then return function(self, _, _, font) local f = mock("FontString", self) rawset(f, "font", font) return f end end
    if k == "CreateTexture" then return function(self) return mock("Texture", self) end end
    if k == "SetScript" then return function(self, n, fn) rawset(self, n, fn) end end
    if k == "Show" then return function(self) self.shown = true end end
    if k == "Hide" then return function(self) self.shown = false end end
    if k == "SetShown" then return function(self, on) self.shown = on and true or false end end
    if k == "IsShown" then return function(self) return self.shown end end
    if k == "SetFocus" then return function(self) rawset(self, "focused", true) end end
    if k == "ClearFocus" then return function(self) rawset(self, "focused", false) end end
    if k == "HighlightText" then return function(self) rawset(self, "highlighted", true) end end
    if k == "SetText" then return function(self, s)
      rawset(self, "text", s) rawset(self, "highlighted", false)
      if self.kind == "EditBox" and rawget(self, "OnTextChanged") then self.OnTextChanged(self, false) end end end
    if k == "GetText" then return function(self) return self.text end end
    if k == "SetChecked" then return function(self, on) rawset(self, "checked", on and true or false) end end
    if k == "GetChecked" then return function(self) return self.checked end end
    if k == "SetEnabled" then return function(self, on) rawset(self, "enabled", on and true or false) end end
    if k == "IsEnabled" then return function(self) return self.enabled end end
    if k == "SetWidth" then return function(self, w) rawset(self, "w", w) end end
    if k == "SetHeight" then return function(self, h) rawset(self, "h", h) end end
    if k == "SetSize" then return function(self, w, h) rawset(self, "w", w) rawset(self, "h", h) end end
    if k == "GetWidth" then return function(self) return self.w end end
    if k == "GetHeight" then return function(self) return self.h end end
    if k == "SetPoint" then return function(self, ...) table.insert(self.pts, { ... }) end end
    if k == "ClearAllPoints" then return function(self) self.pts = {} end end
    if k == "GetParent" then return function(self) return self.parent end end
    if k == "SetScrollChild" then return function(self, c) rawset(self, "scrollChild", c) end end
    if k == "GetFontString" then return function(self) return { GetStringWidth = function() return #(self.text or "") * 6 end } end end
    if k == "GetStringWidth" then return function(self) return #(self.text or "") * 6 end end
    if k == "SetColorTexture" then return function(self, r, g, b, a) rawset(self, "color", { r, g, b, a }) end end
    if k == "RegisterEvent" then return function(self, e) rawset(self, "events", rawget(self, "events") or {}) self.events[e] = true end end
    return function() end end })
end
UIParent = mock("Frame")
UISpecialFrames = {}
tinsert = table.insert
function CreateFrame(kind, name, parent, template) return mock(kind, parent, template) end
local combat = false
function InCombatLockdown() return combat end
local CLOCK = 100
function GetTime() return CLOCK end
local timers = {}
C_Timer = { After = function(s, fn) timers[#timers + 1] = { at = CLOCK + s, fn = fn } end }
local function advance(s)
  local target = CLOCK + s
  while true do
    table.sort(timers, function(a, b) return a.at < b.at end)
    local t = timers[1]
    if not t or t.at > target then break end
    table.remove(timers, 1)
    CLOCK = t.at
    t.fn()
  end
  CLOCK = target
end
function issecretvalue() return false end
local errors = {}
function geterrorhandler() return function(e) errors[#errors + 1] = e end end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
format = string.format
function date(f) return "2026-12-12" end
SOUNDKIT = { RAID_WARNING = 8959 }
C_TTSSettings = { GetVoiceOptionID = function() return 1 end }
C_VoiceChat = { SpeakText = function() end }
C_Spell = { GetSpellName = function(id) if id ~= 1 then return "Spell" .. id end end, GetSpellTexture = function(id) return "tex" .. id end }
Enum = { CompressionMethod = { Deflate = 0, Zlib = 1 }, SendAddonMessageResult = { Success = 0, AddonMessageThrottle = 3, AddOnMessageLockdown = 11 } }
function GetDifficultyInfo(id) return ({ [16] = "Mythic", [15] = "Heroic" })[id] end
CRTFontNormal, CRTFontSmall, CRTFontEdit, CRTFontEditSmall = {}, {}, {}, {}
GameTooltip = { SetText = function() end, AddLine = function() end, Show = function() end, Hide = function() end }

-- who you are and your group: me is your name (realm Area52); group is the others, { name, realm }
local me, myRealm, raid = "Solex", "Area52", false
local group = { { "Bram" }, { "Tess", "Stormrage" } }
local CLASSES = { [11] = { "Druid", "DRUID" } }
function GetNumClasses() return 13 end
function GetClassInfo(id) local c = CLASSES[id] if c then return c[1], c[2], id end end
function UnitClass() return "Druid", "DRUID", 11 end
function UnitGroupRolesAssigned() return "DAMAGER" end
function GetNormalizedRealmName() return myRealm end
function GetSpecializationInfoByID(id) if id == 102 then return 102, "Balance", "", 1, "DAMAGER" end end
function IsInRaid() return raid end
function IsInGroup() return #group > 0 end
function GetNumGroupMembers() return #group > 0 and #group + 1 or 0 end
local function unitIndex(u) return tonumber(u:match("^party(%d+)$") or u:match("^raid(%d+)$")) end
function UnitName(u)
  if u == "player" then return me end
  local i = unitIndex(u or "")
  if raid and i == #group + 1 then return me end
  local g = i and group[i]
  if g then return g[1], g[2] end
end
function UnitIsUnit(a, b) return b == "player" and (a == "player" or (raid and unitIndex(a) == #group + 1)) end
function Ambiguate(name, ctx) local n, r = name:match("^([^%-]+)%-(.+)$") if n and r == myRealm then return n end return name end
-- the messages sent: { prefix, text, channel, target }
local sent = {}
-- results: a scripted result per call (0 when it runs out); throttle: the instance rule (warcraft.wiki.gg: each prefix
-- 10 at once, then one a second, whispers too); net: when set, every message sent is put on it to deliver
local results, throttle, net = {}, nil, nil
C_ChatInfo = { RegisterAddonMessagePrefix = function(p) assert(#p <= 16, "a prefix of 16 at most") end,
  SendAddonMessage = function(prefix, text, channel, target)
    assert(#text <= 255, "a message under 255: " .. #text)
    if throttle then
      throttle.allowance = math.min(10, throttle.allowance + (CLOCK - throttle.at))
      throttle.at = CLOCK
      if throttle.allowance < 1 then return 3 end
      throttle.allowance = throttle.allowance - 1
    end
    local r = table.remove(results, 1) or 0
    if r ~= 0 then return r end
    sent[#sent + 1] = { prefix = prefix, text = text, channel = channel, target = target, at = CLOCK }
    if net then net[#net + 1] = sent[#sent] end
    return 0
  end }
-- the game's popups
StaticPopupDialogs = {}
local popup = { shown = false }
function StaticPopup_Show(key, text, _, data)
  local frame = { key = key, text = text, data = data }
  popup.frame, popup.shown, popup.count = frame, true, (popup.count or 0) + 1
  return frame
end
function StaticPopup_Hide(key) popup.shown = false end
local function clickPopup(which, reason)
  local d = StaticPopupDialogs[popup.frame.key]
  popup.shown = false
  if which == "accept" then d.OnAccept(popup.frame, popup.frame.data) else d.OnCancel(popup.frame, popup.frame.data, reason) end
end

-- The stand-in encoder (as run_share.js) ----------------------------------------------------------
local function ser(v, out)
  local t = type(v)
  if t == "number" then out[#out + 1] = "n" .. string.format("%.17g", v) .. ";"
  elseif t == "string" then out[#out + 1] = "s" .. #v .. ":" .. v
  elseif t == "boolean" then out[#out + 1] = v and "T" or "F"
  elseif t == "table" then out[#out + 1] = "{" for k, x in pairs(v) do ser(k, out) ser(x, out) end out[#out + 1] = "}"
  else error("can't serialize " .. t) end
end
local function des(s, i)
  local c = s:sub(i, i)
  if c == "n" then local j = s:find(";", i, true) return assert(tonumber(s:sub(i + 1, j - 1))), j + 1
  elseif c == "s" then local j = s:find(":", i, true) local n = tonumber(s:sub(i + 1, j - 1)) if j + n > #s then error("cut") end return s:sub(j + 1, j + n), j + n + 1
  elseif c == "T" then return true, i + 1 elseif c == "F" then return false, i + 1
  elseif c == "{" then local t = {} i = i + 1
    while s:sub(i, i) ~= "}" do if i > #s then error("cut table") end local k, x k, i = des(s, i) x, i = des(s, i) t[k] = x end
    return t, i + 1
  else error("bad byte " .. c) end
end
local function sum(s) local a = 0 for i = 1, #s do a = (a * 31 + s:byte(i)) % 1000003 end return a end
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local function b64(s)
  local out = {}
  for i = 1, #s, 3 do
    local a, b, c = s:byte(i, i + 2)
    local n = a * 65536 + (b or 0) * 256 + (c or 0)
    local q = { math.floor(n / 262144) % 64, math.floor(n / 4096) % 64, math.floor(n / 64) % 64, n % 64 }
    out[#out + 1] = B64:sub(q[1] + 1, q[1] + 1) .. B64:sub(q[2] + 1, q[2] + 1) .. (b and B64:sub(q[3] + 1, q[3] + 1) or "=") .. (c and B64:sub(q[4] + 1, q[4] + 1) or "=")
  end
  return table.concat(out)
end
local function unb64(s)
  if #s % 4 ~= 0 or s:find("[^%w%+/=]") then error("bad base64") end
  local out = {}
  for i = 1, #s, 4 do
    local n, pad = 0, 0
    for j = 0, 3 do local ch = s:sub(i + j, i + j) local v if ch == "=" then v = 0 pad = pad + 1 else v = B64:find(ch, 1, true) - 1 end n = n * 64 + v end
    out[#out + 1] = string.char(math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256):sub(1, 3 - pad)
  end
  return table.concat(out)
end
C_EncodingUtil = {
  SerializeCBOR = function(v) local out = {} ser(v, out) return table.concat(out) end,
  DeserializeCBOR = function(s) local v, i = des(s, 1) if i ~= #s + 1 then error("trailing") end return v end,
  CompressString = function(s) return "Z" .. sum(s) .. ":" .. s end,
  DecompressString = function(s) local c, body = s:match("^Z(%d+):(.*)$") if not c or tonumber(c) ~= sum(body) then error("checksum") end return body end,
  EncodeBase64 = b64, DecodeBase64 = unb64,
}

-- CRT.UI: the helpers the window uses, recorded ----------------------------------------------------
local windows, dropdowns, helps = {}, {}, {}
local UI = { pages = {}, WINDOW_DEFAULTS = { inset = 8, titleHeight = 26 }, CONTROL_ROW_H = 32,
  RegisterLayer = function() end,
  ScrollGutter = function() return 14 end,
  SkinScrollBar = function() end, SkinCheckButton = function() end, TooltipOwner = function() end,
  PanelButtonWidth = function(w) return math.max(40, math.ceil(w or 0) + 28) end,
}
function UI.HelpRight(target, title, text) helps[title] = type(text) == "table" and CRT_HELP_PLAIN(text) or text return mock("Button", target) end
function UI.PanelButton(parent, label, height, onClick)
  local b = mock("Button", parent, "UIPanelButtonTemplate")
  rawset(b, "text", label) rawset(b, "OnClick", onClick)
  b:SetSize(UI.PanelButtonWidth(#label * 6), height)
  return b
end
function UI.Dropdown(parent, label, opts)
  local r = mock("Row", parent) rawset(r, "label", label) rawset(r, "opts", opts)
  r:SetWidth(opts.labelWidth + 5 + opts.width)
  rawset(r, "refresh", function() rawset(r, "value", opts.get()) end)
  dropdowns[label] = r
  return r
end
function UI.Window(name, opts)
  local f = mock("Frame", UIParent)
  f.shown = false
  rawset(f, "w", opts.width) rawset(f, "h", opts.height)
  f.content = mock("Frame", f)
  rawset(f.content, "w", opts.width - 16) rawset(f.content, "h", opts.height - 30 - 8)
  f.strip = { SetHelp = function(_, title, text) helps[name] = { title = title, text = text } end }
  windows[name] = { frame = f, opts = opts }
  return f
end
local printed = {}
local CRT = {
  version = "1.1.4",
  db = {
    timeline = { references = {}, nextRef = 1, record = true, rows = {}, bosses = {} },
    notes = { list = {}, nextId = 1, alert = { enabled = true } },
    alerts = { bars = { shown = true }, reminders = {}, phases = {}, overrides = {}, nextId = 1, special = {} },
  },
  UI = UI,
  PlaySound = function() return 1 end,
}
function CRT:Print(m) printed[#printed + 1] = m end
CRT_THEME(CRT, UI)
CRT.TimelineJournal = { Rows = function() return {} end, IsHidden = function() return false end }
CRT.Groups = { PlayerSpecID = function() return 102 end, SpecInfo = function() return "Balance" end }
for i, src in ipairs(sources) do
  assert(load(src, "src" .. i))("CowfeeRaidTools", CRT)
end
local events
do
  local realCF = CreateFrame
  CreateFrame = function(...) local f = realCF(...) events = events or f return f end
  assert(load(shareSrc, "CRT_Modules/Timeline/ShareReminders.lua"))("CowfeeRaidTools", CRT)
  CreateFrame = realCF
end
local handler
do
  local realCF = CreateFrame
  CreateFrame = function() return { RegisterEvent = function() end, UnregisterEvent = function() end,
    SetScript = function(_, n, fn) if n == "OnEvent" then handler = fn end end } end
  assert(load(registry, "CRT_Data/Bosses/Registry.lua"))("CowfeeRaidTools", CRT)
  CreateFrame = realCF
end
local B, R, I, E, S, AS, Win, Tab = CRT.Bosses, CRT.AlertReminders, CRT.TimelineImport, CRT.TimelineExport, CRT.ReminderShare, CRT.AlertShare, CRT.TimelineImportWindow, CRT.TimelineExportTab
B:Season({ key = "T", name = "Test season", current = true, raids = { { key = "r", name = "Raid", bosses = { 3492, 3429, 3455 } } } })
B:Register({ encounterID = 3492, name = "Ula'tek", season = "T" })
B:Register({ encounterID = 3429, name = "The Coiled Altar", season = "T" })
B:Register({ encounterID = 3455, name = "Vashnik the Malignant", season = "T" })
handler({ UnregisterEvent = function() end }, "ADDON_LOADED", "CowfeeRaidTools")

local ok_, fail = 0, 0
local function check(name, fn)
  local ok, err = pcall(fn)
  if ok then ok_ = ok_ + 1 print("ok " .. name) else fail = fail + 1 print("FAIL " .. name .. ": " .. tostring(err)) end
end
local function near(a, b) return type(a) == "number" and type(b) == "number" and math.abs(a - b) < 1e-4 end
local function strip(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function fresh()
  CRT.db.alerts.reminders = {} CRT.db.alerts.nextId = 1 combat = false
  me, raid = "Solex", false
  group = { { "Bram" }, { "Tess", "Stormrage" } }
end
local function save(enc, r) return R:Save(enc, nil, r) end
local function lines(text) local out = {} for l in (text .. "\\n"):gmatch("([^\\n]*)\\n") do out[#out + 1] = l end return out end
-- the reminders a text gives on import, as you (tag everyone: all yours), by boss
local function reimport(text)
  local plan = I.Plan(I.Parse(text), I.Me())
  return plan
end

-- Which reminders ---------------------------------------------------------------------------------------------

check("export: only your Only me reminders; one for someone else or on a Raid note is never written", function()
  fresh()
  save(3492, { text = "Mine", times = "P1 0:30", group = "mythic" })
  save(3492, { text = "For Bob", times = "P1 0:40", group = "mythic", import = { source = I.SOURCE, forOther = true, tag = "Bob" } })
  save(3492, { text = "On the note", times = "P1 0:50", group = "mythic", raidNote = { tag = "Solex", key = "x" } })
  save(3492, { text = "Imported for me", times = "P1 1:00", group = "mythic", import = { source = I.SOURCE, tag = "everyone" } })
  local text, info = E.Text({ difficulty = "mythic" })
  assert(text:find("text:Mine;", 1, true) and text:find("text:Imported for me;", 1, true), text)
  assert(not text:find("For Bob", 1, true) and not text:find("On the note", 1, true), "never another's or a Raid note one: " .. text)
  assert(info.reminders == 2 and info.bosses == 1 and info.leftOut == 0, "2 written")
  assert(E.Shareable({ text = "x" }) and not E.Shareable({ import = { forOther = true } }) and not E.Shareable({ raidNote = {} }), "the rule")
end)

check("export: the header, the difficulty groups, route order and a blank line between bosses", function()
  fresh()
  save(3429, { text = "Altar NH", times = "P1 0:10", group = "nh" })
  save(3492, { text = "Ula M", times = "P1 0:20", group = "mythic" })
  save(3492, { text = "Ula NH", times = "P1 0:25", group = "nh" })
  save(3492, { text = "Ula any", times = "P1 0:27" }) -- an older one, on any difficulty
  local text, info = E.Text({ difficulty = "both" })
  local l = lines(text)
  assert(l[1] == "EncounterID:3492;Difficulty:Heroic;Name:Ula'tek", l[1])
  assert(text:find("EncounterID:3492;Difficulty:Mythic;Name:Ula'tek", 1, true) and text:find("EncounterID:3429;Difficulty:Heroic;Name:The Coiled Altar", 1, true), text)
  assert(text:find("Ula'tek\\n", 1, true) and select(2, text:gsub("\\n\\nEncounterID", "")) == 2, "a blank line before each next boss: " .. text)
  assert(text:find("Ula'tek", 1, true) < text:find("Coiled Altar", 1, true), "route order")
  -- the any one is written in both groups, and counted once
  assert(info.reminders == 4 and info.lines == 5 and info.bosses == 2, "each reminder once: " .. info.reminders)
  save(3492, { text = "Twice", times = "P1 0:40, 0:50", group = "mythic" })
  local _, twice = E.Text({ difficulty = "mythic", boss = 3492 })
  assert(twice.reminders == 3 and twice.lines == 4, "two times, one reminder: " .. twice.reminders)
  local m = E.Text({ difficulty = "mythic" })
  assert(m:find("Ula M", 1, true) and m:find("Ula any", 1, true) and not m:find("Ula NH", 1, true) and not m:find("Altar", 1, true), "Mythic only: " .. m)
  local one = E.Text({ difficulty = "nh", boss = 3429 })
  assert(lines(one)[1] == "EncounterID:3429;Difficulty:Heroic;Name:The Coiled Altar" and #lines(one) == 2, "one boss: " .. one)
  local none, ni = E.Text({ difficulty = "mythic", boss = 3455 })
  assert(none == "" and ni.reminders == 0 and ni.bosses == 0, "nothing for a boss with none")
end)

check("export: a reminder that follows a boss ability is left out and counted; Send keeps it", function()
  fresh()
  local Ref = CRT.TimelineReference
  local key = assert(Ref:Add("Boss: Ula'tek\\nDifficulty: Mythic\\nEncounter: 3492\\nSoak: 6:40, 7:50"), "the ability timeline")
  save(3492, { text = "Soak", group = "mythic" })
  save(3492, { text = "Typed", times = "P1 1:00", group = "mythic" })
  assert(R.FollowsCasts(3492, R:List(3492)[1].r, nil, "mythic"), "Soak follows its row")
  local text, info = E.Text({ difficulty = "mythic" })
  assert(info.reminders == 1 and info.leftOut == 1 and info.noTime == 0 and not text:find("Soak", 1, true), "left out: " .. text)
  -- no time, or typed times that don't read: counted apart (#1328 review)
  save(3492, { text = "Untimed", group = "mythic" })
  save(3492, { text = "Garbled", times = "P1 soon", group = "mythic" })
  text, info = E.Text({ difficulty = "mythic" })
  assert(info.reminders == 1 and info.leftOut == 1 and info.noTime == 2, "no time: " .. info.noTime .. ", ability: " .. info.leftOut)
  R:Delete(3492, R:List(3492)[3].id) R:Delete(3492, R:List(3492)[3].id)
  local code, pinfo = E.Payload({ difficulty = "mythic" })
  assert(code and pinfo.reminders == 2 and pinfo.bosses == 1 and pinfo.groups.mythic, "Send keeps both")
  local read = AS:Read(code, { defs = false })
  local names = {}
  for _, it in ipairs(read.items) do names[it.value.text] = true end
  assert(names.Soak and names.Typed, "both in the code")
  Ref:Delete(key)
end)

-- The format, as Import reads it -------------------------------------------------------------------------------

local KINDS = {
  { text = "Damage Amp", times = "P1 2:15.5", group = "mythic", warn = 10 },
  { text = "Soak", times = "P1 6:47.5", group = "mythic", warn = 20, color = { 1, 0.0745, 0.1529, 1 } },
  { text = "Last Chance", times = "P2 +0:48.1", group = "mythic" },
  { text = "Personal CDs", times = "P3 +2:41.9", group = "mythic", outputs = { speech = false } },
  { spellID = 383410, text = "Spell383410", times = "P1 0:34.4", group = "mythic", warn = 8, speech = "textcount", countFrom = 5, outputs = { circle = true, alert = true, bar = true, speech = true } },
  { spellID = 22812, text = "Bark now", times = "P1 1:00.2", group = "mythic", speech = "text", speakAt = "before", outputs = { text = true, alert = true, bar = true, speech = true } },
  { text = "Help!", times = "P1 1:28.5", group = "mythic", speech = "text", speakText = "Testing", speakAt = "before", speakBefore = 4.5 },
  { text = "At zero", times = "P1 1:40", group = "mythic", speech = "text", speakAt = "zero" },
  { text = "Count only", times = "P1 1:50", group = "mythic", speech = "count", countFrom = 7 },
  { text = "Semi; colon", times = "P1 2:00", group = "mythic" },
}

check("export: each line as the sample writes it", function()
  fresh()
  for _, r in ipairs(KINDS) do save(3492, r) end
  local text = E.Text({ difficulty = "mythic" })
  local l = lines(text)
  assert(l[2] == "ph:1;time:135.5;tag:everyone;dur:10;text:Damage Amp;TTS:true;", l[2])
  assert(l[3] == "ph:1;time:407.5;tag:everyone;dur:20;text:Soak;colors:1.0000 0.0745 0.1529 1;TTS:true;", l[3])
  assert(l[4] == "ph:2;time:48.1;tag:everyone;dur:5;text:Last Chance;TTS:true;", l[4])
  assert(l[5] == "ph:3;time:161.9;tag:everyone;dur:5;text:Personal CDs;", "silent: no TTS: " .. l[5])
  assert(l[6] == "ph:1;time:34.4;tag:everyone;dur:8;text:Spell383410;spellid:383410;TTS:true;countdown:5;DisplayType:Circle;", l[6])
  assert(l[7] == "ph:1;time:60.2;tag:everyone;dur:5;text:Bark now;spellid:22812;TTS:true;TTSTimer:3;DisplayType:Text;", l[7])
  assert(l[8] == "ph:1;time:88.5;tag:everyone;dur:5;text:Help!;TTS:Testing;TTSTimer:4.5;", l[8])
  assert(l[9] == "ph:1;time:100.0;tag:everyone;dur:5;text:At zero;TTS:true;TTSTimer:0;", l[9])
  assert(l[10] == "ph:1;time:110.0;tag:everyone;dur:5;text:Count only;countdown:7;", l[10])
  assert(l[11] == "ph:1;time:120.0;tag:everyone;dur:5;text:Semi, colon;TTS:true;", "a ; can't break the line: " .. l[11])
end)

check("export: the round trip through Import gives back every reminder", function()
  fresh()
  for _, r in ipairs(KINDS) do save(3492, r) end
  local originals = {}
  for _, e in ipairs(R:List(3492)) do originals[#originals + 1] = e.r end
  local plan = reimport(E.Text({ difficulty = "mythic" }))
  local b = plan.bosses[1]
  assert(b.encounterID == 3492 and b.group == "mythic" and #b.reminders == #originals and #b.skipped == 0, "every line yours: " .. #b.reminders)
  for i, o in ipairs(originals) do
    local r = b.reminders[i]
    local want, got = R.ParseTimes(o.times), R.ParseTimes(r.times)
    assert(#got == 1 and got[1].ph == want[1].ph and near(got[1].t, want[1].t), i .. ": the time " .. tostring(r.times) .. " for " .. o.times)
    assert(r.text == (o.text:gsub(";", ",")) and r.spellID == o.spellID and r.warn == o.warn, i .. ": text, spell, Show from: " .. tostring(r.text))
    assert((o.color == nil) == (r.color == nil), i .. ": a colour or none")
    if o.color then for k = 1, 3 do assert(near(r.color[k], o.color[k]), i .. ": the colour") end end
    assert(r.outputs.speech == o.outputs.speech and (not o.outputs.speech or r.speech == o.speech), i .. ": speech " .. tostring(r.speech) .. " for " .. tostring(o.speech))
    assert(r.speakAt == o.speakAt and R.SpeakBefore(r) == R.SpeakBefore(o) and R.CountFrom(r) == R.CountFrom(o), i .. ": when it speaks")
    assert(r.speakText == o.speakText, i .. ": the Say instead words")
    assert((r.outputs.circle and true or false) == (o.outputs.circle and true or false) and (r.outputs.text and true or false) == (o.outputs.text and true or false), i .. ": Show as")
  end
  -- pasted back into the same reminders (Replace off): every one already there, but the one whose ";" became ","
  local res = I.Apply(plan, { replace = false })
  assert(res.added == 1 and res.duplicates == #originals - 1, "already had all: " .. res.added .. " added, " .. res.duplicates)
end)

-- Names -----------------------------------------------------------------------------------------------------------

check("names: whole word, any case, no realm, never inside another word", function()
  local function rn(t) return (E.Rename(t, "Solex", "Bram")) end
  assert(rn("Solex soak") == "Bram soak" and rn("soak SOLEX") == "soak Bram" and rn("solex") == "Bram", "any case")
  assert(rn("Solex's beam") == "Bram's beam" and rn("(Solex)") == "(Bram)" and rn("Solex, Solex") == "Bram, Bram", "next to punctuation, twice")
  assert(rn("Solexx") == "Solexx" and rn("xSolex") == "xSolex" and rn("Solex2") == "Solex2", "never inside a word")
  assert(rn("Sol\\195\\169x Solex\\195\\169") == "Sol\\195\\169x Solex\\195\\169", "a non-ASCII letter is part of the word")
  assert((E.Rename("Solex soak", "Solex-Area52", "Bram-Stormrage")) == "Bram soak", "no realm on either side")
  -- a "-Realm" after the name goes with it only when it is your realm (Area52), however it is spelt (#1328 review 2)
  assert(rn("Solex-Area52 soak") == "Bram soak" and rn("Solex-area 52") == "Bram" and rn("Solex-Area52") == "Bram", "your realm goes with the name")
  assert(rn("Solex-Tess soak") == "Bram-Tess soak", "another word after a hyphen stays")
  assert(rn("on Solex-Kil'jaeden.") == "on Bram-Kil'jaeden." and rn("Solex-Kiljaeden") == "Bram-Kiljaeden" and rn("Solex-\\208\\146\\208\\181 x") == "Bram-\\208\\146\\208\\181 x", "another realm stays")
  -- with your realm Kil'jaeden, written any way
  assert((E.Rename("on Solex-Kiljaeden.", "Solex", "Bram", "Kil'jaeden")) == "on Bram." and (E.Rename("Solex-Kil'jaeden", "Solex", "Bram", "Kil'jaeden")) == "Bram", "an apostrophe realm")
  assert((E.Rename("Solex-Azjol-Nerub soak", "Solex", "Bram", "AzjolNerub")) == "Bram soak", "a hyphen realm")
  assert(rn("Solex-side") == "Bram-side" and rn("Solex - go") == "Bram - go", "a lower-case word after a hyphen is not a realm")
  local _, n = E.Rename("Tess and Solex", "Solex", "Bram")
  assert(n == 1 and rn("Tess") == "Tess", "nothing else renamed")
  assert(E.Rename(nil, "Solex", "Bram") == nil and rn("") == "", "nothing in, nothing out")
end)

check("names: For a member writes their tag and their name in the text and the words", function()
  fresh()
  save(3492, { text = "Solex soak left", times = "P1 0:30", group = "mythic", speech = "text", speakText = "solex go" })
  save(3492, { text = "Tess helps", times = "P1 0:40", group = "mythic" })
  local text = E.Text({ difficulty = "mythic", tag = "Bram", from = "Solex", to = "Bram" })
  local l = lines(text)
  assert(l[2] == "ph:1;time:30.0;tag:Bram;dur:5;text:Bram soak left;TTS:Bram go;", l[2])
  assert(l[3] == "ph:1;time:40.0;tag:Bram;dur:5;text:Tess helps;TTS:true;", l[3])
  -- Bram imports them as his own
  me = "Bram"
  local plan = reimport(text)
  assert(plan.count == 2 and plan.bosses[1].reminders[1].text == "Bram soak left", "Bram's lines")
  me = "Solex"
  -- your own reminders are unchanged
  assert(R:List(3492)[1].r.text == "Solex soak left", "yours stay as they are")
end)

-- Sending ------------------------------------------------------------------------------------------------------

-- every part sent since n, put back together: the whole text
local function whole(from)
  local parts = {}
  for i = from + 1, #sent do
    local _, p, _, data = sent[i].text:match("^(%x+)|(%d+)|(%d+)|(.*)$")
    if p then parts[tonumber(p)] = data end
  end
  return table.concat(parts)
end

check("realm: read on each call; with none from GetNormalizedRealmName, UnitFullName's", function()
  local real = GetNormalizedRealmName
  GetNormalizedRealmName = function() return "" end
  UnitFullName = function(u) if u == "player" then return "Solex", "Area52" end end
  assert(E.MyRealm() == "Area52" and S.Key("Bram") == S.Key("Bram-Area52"), "UnitFullName's realm")
  GetNormalizedRealmName = function() return nil end
  assert(E.MyRealm() == "Area52", "nil too")
  GetNormalizedRealmName = function() return "Stormrage" end
  assert(E.MyRealm() == "Stormrage", "read again each call")
  GetNormalizedRealmName, UnitFullName = real, nil
  assert(E.MyRealm() == "Area52", "back")
end)

check("members: your group but you, by name, the realm only to send to", function()
  fresh()
  local m = S.Members()
  assert(#m == 2 and m[1].name == "Bram" and m[1].full == "Bram" and m[2].name == "Tess" and m[2].full == "Tess-Stormrage", "Bram and Tess")
  raid = true
  m = S.Members()
  assert(#m == 2 and m[1].name == "Bram", "in a raid, you are left out")
  raid = false
  assert(S.Member("Tess-Stormrage").name == "Tess" and S.Member("Bram-Area52").name == "Bram" and S.Member("Bob") == nil and S.Member("Solex") == nil, "a sender's name")
  -- realms: compared normalized (no spaces or hyphens, apostrophes aside), sent to in the normalized form
  group = { { "Bram" }, { "Tess", "Azjol-Nerub" }, { "Rook", "Kil'jaeden" } }
  local tess = S.Member("Tess-AzjolNerub")
  assert(tess and tess.full == "Tess-AzjolNerub", "a hyphen realm: " .. tostring(tess and tess.full))
  assert(S.Member("Tess-Azjol-Nerub").full == tess.full and S.Member("tess-azjolnerub").full == tess.full, "any spelling of it")
  assert(S.Member("Rook-Kil'jaeden").name == "Rook" and S.Member("Rook-Kiljaeden").name == "Rook", "an apostrophe realm")
  assert(S.Member("Bram-Area52").name == "Bram" and S.Member("Bram-Stormrage") == nil, "your realm by default; another Bram is not him")
  assert(S.Key("Bram") == S.Key("Bram-Area52") and S.Key("Bram-Area 52") == S.Key("Bram"), "one key")
  group = {}
  assert(#S.Members() == 0, "none out of a group")
end)

check("send: refused in combat, and to someone not in your group", function()
  fresh()
  save(3492, { text = "Go", times = "P1 0:30", group = "mythic" })
  local n = #sent
  combat = true
  local ok, why = S.Send("Bram", { difficulty = "mythic" })
  combat = false
  assert(not ok and why == S.TEXT.busy and #sent == n and S.Status() == S.TEXT.busy, "combat: " .. tostring(why))
  ok, why = S.Send("Bob", { difficulty = "mythic" })
  assert(not ok and why == S.TEXT.noMember and #sent == n, "not in the group")
  ok, why = S.Send("Bram", { difficulty = "nh" })
  assert(not ok and why == E.TEXT.nothing and #sent == n, "nothing to send: " .. tostring(why))
end)

check("send: whispered to them in parts with a hash; your name becomes theirs; the status line", function()
  fresh()
  for i = 1, 12 do save(3492, { text = "Solex soak number " .. i .. " with a longer text so it takes parts", times = "P1 " .. i .. ":00", group = "mythic" }) end
  save(3429, { text = "Altar", times = "P1 0:10", group = "nh" })
  local n = #sent
  assert(S.Send("Tess-Stormrage", { difficulty = "both" }), "sent")
  assert(#sent - n > 1, "in parts: " .. (#sent - n))
  for i = n + 1, #sent do
    assert(sent[i].prefix == S.PREFIX and sent[i].channel == "WHISPER" and sent[i].target == "Tess-Stormrage", "whispered to Tess")
  end
  local text = whole(n)
  local hash = sent[n + 1].text:match("^(%x+)|")
  assert(CRT.Comm.Fingerprint(text) == hash, "the hash")
  local to, code = text:match("^([^\\n]*)\\n(.*)$")
  assert(to == "Tess", "addressed to Tess")
  local info = AS:Read(code, { defs = false })
  assert(info.kinds.reminder == 13 and info.kinds.special == 0, "every reminder, no special alerts")
  for _, it in ipairs(info.items) do assert(not it.value.text:find("Solex", 1, true), "renamed: " .. it.value.text) end
  assert(info.from == "Solex", "from you")
  assert(strip(S.Status()) == "Sent to Tess: 13 reminders. Waiting for an answer...", strip(S.Status()))
  assert(R:List(3492)[1].r.text:find("Solex", 1, true), "your own reminders keep your name")
  -- Tess answers, so this send's wait ends here
  events.OnEvent(events, "CHAT_MSG_ADDON", S.PREFIX, "A|" .. hash .. "|no", "WHISPER", "Tess-Stormrage")
  assert(S.Status() == "Tess declined.", S.Status())
end)

check("send: accepted, declined, and no answer after 20 s; a got answer stops the wait", function()
  fresh()
  save(3492, { text = "Go", times = "P1 0:30", group = "mythic" })
  local function sendOne()
    local n = #sent
    assert(S.Send("Bram", { difficulty = "mythic" }), "sent")
    return sent[n + 1].text:match("^(%x+)|")
  end
  local h = sendOne()
  events.OnEvent(events, "CHAT_MSG_ADDON", S.PREFIX, "A|" .. h .. "|yes", "WHISPER", "Bram-Area52")
  assert(S.Status() == "Bram accepted.", S.Status())
  h = sendOne()
  -- an answer from someone else, or on the group channel, is not theirs
  events.OnEvent(events, "CHAT_MSG_ADDON", S.PREFIX, "A|" .. h .. "|no", "WHISPER", "Tess-Stormrage")
  events.OnEvent(events, "CHAT_MSG_ADDON", S.PREFIX, "A|" .. h .. "|no", "PARTY", "Bram-Area52")
  assert(strip(S.Status()):find("Waiting", 1, true), "still waiting")
  events.OnEvent(events, "CHAT_MSG_ADDON", S.PREFIX, "A|" .. h .. "|no", "WHISPER", "Bram-Area52")
  assert(S.Status() == "Bram declined.", S.Status())
  h = sendOne()
  advance(S.ANSWER_WAIT)
  assert(S.Status() == "No answer from Bram. They may have an older CRT.", S.Status())
  h = sendOne()
  events.OnEvent(events, "CHAT_MSG_ADDON", S.PREFIX, "A|" .. h .. "|got", "WHISPER", "Bram-Area52")
  advance(S.ANSWER_WAIT + 5)
  assert(strip(S.Status()):find("Waiting", 1, true), "their CRT has them: still waiting for the click: " .. S.Status())
  events.OnEvent(events, "CHAT_MSG_ADDON", S.PREFIX, "A|" .. h .. "|yes", "WHISPER", "Bram-Area52")
  assert(S.Status() == "Bram accepted.", S.Status())
end)

check("send: a receiver that can't read it answers bad; a dropped answer never touches your own sends", function()
  fresh()
  save(3492, { text = "Go", times = "P1 0:30", group = "mythic" })
  local n = #sent
  assert(S.Send("Bram", { difficulty = "mythic" }), "sent")
  local h = sent[n + 1].text:match("^(%x+)|")
  events.OnEvent(events, "CHAT_MSG_ADDON", S.PREFIX, "A|" .. h .. "|bad", "WHISPER", "Bram-Area52")
  assert(S.Status() == "Bram couldn't read it.", S.Status())
  -- a send waits; an answer of yours to someone else is dropped (an encounter's lockdown): the send still waits
  n = #sent
  assert(S.Send("Bram", { difficulty = "mythic" }), "sent again")
  h = sent[n + 1].text:match("^(%x+)|")
  me = "Bram" group = { { "Solex" } }
  local before = #printed
  results = { 11 }
  -- Bram's CRT gets a code that doesn't read from Solex: it answers bad, and that answer is dropped
  local body = "Bram\\n!CRT:alerts:1:junk"
  for _, m in ipairs(S.Pack(body)) do events.OnEvent(events, "CHAT_MSG_ADDON", S.PREFIX, m, "WHISPER", "Solex-Area52") end
  me = "Solex" group = { { "Bram" }, { "Tess", "Stormrage" } }
  assert(#printed > before and strip(S.Status()):find("Waiting", 1, true), "the send still waits: " .. strip(S.Status()))
  events.OnEvent(events, "CHAT_MSG_ADDON", S.PREFIX, "A|" .. h .. "|yes", "WHISPER", "Bram-Area52")
  assert(S.Status() == "Bram accepted.", "its answer still counts: " .. S.Status())
  -- a code with no reminders answers bad too
  me = "Bram" group = { { "Solex" } }
  local code = CRT.Share.Encode(AS.KIND, AS.VERSION, { v = 1, from = "Solex", boss = {} })
  n = #sent
  for _, m in ipairs(S.Pack("Bram\\n" .. code)) do events.OnEvent(events, "CHAT_MSG_ADDON", S.PREFIX, m, "WHISPER", "Solex-Area52") end
  assert(sent[n + 1] and sent[n + 1].text:find("|bad$") and not popup.shown, "nothing in it: bad")
  fresh()
end)

check("send: 80 parts under the instance throttle arrive, and no 'No answer' shows before the answer", function()
  fresh()
  local dbs = { Solex = CRT.db.alerts, Bram = { bars = { shown = true }, reminders = {}, phases = {}, overrides = {}, nextId = 1, special = {} } }
  local function as(name)
    me = name
    group = name == "Solex" and { { "Bram" } } or { { "Solex" } }
    CRT.db.alerts = dbs[name]
  end
  as("Solex")
  -- reminders until the send is close to the most parts
  local i = 0
  repeat
    i = i + 1
    save(3492, { text = ("Solex reminder %d "):format(i) .. string.rep("x", 180), times = "P1 " .. (i % 50) .. ":" .. ("%02d"):format(i % 60), group = "mythic" })
    local code = E.Payload({ difficulty = "mythic", from = "Solex", to = "Bram" })
  until #S.Pack("Bram\\n" .. code) >= S.MAX_PARTS - 4
  local total = #S.Pack("Bram\\n" .. E.Payload({ difficulty = "mythic", from = "Solex", to = "Bram" }))
  assert(total > 40 and total <= S.MAX_PARTS, "a long send: " .. total)
  throttle, net = { allowance = 10, at = CLOCK }, {}
  local start = CLOCK
  assert(S.Send("Bram", { difficulty = "mythic" }), "sent")
  local noAnswer, delivered = false, 0
  for _ = 1, 200 do
    -- every message on the line reaches its player
    while #net > 0 do
      local m = table.remove(net, 1)
      local from = m.target == "Bram" and "Solex" or "Bram"
      as(m.target)
      events.OnEvent(events, "CHAT_MSG_ADDON", m.prefix, m.text, m.channel, from .. "-Area52")
      if m.target == "Bram" then delivered = delivered + 1 end
      as("Solex")
    end
    if S.Status():find("No answer", 1, true) then noAnswer = true end
    if popup.shown then break end
    advance(1)
  end
  assert(delivered == total, "every part went: " .. delivered .. " of " .. total)
  assert(CLOCK - start >= total - 11, "it took the throttle's time: " .. (CLOCK - start))
  assert(popup.shown, "Bram's popup shows")
  as("Bram")
  clickPopup("accept")
  assert(#R:List(3492) == i, "Bram has them all: " .. #R:List(3492))
  as("Solex")
  for _ = 1, 5 do
    while #net > 0 do
      local m = table.remove(net, 1)
      as(m.target)
      events.OnEvent(events, "CHAT_MSG_ADDON", m.prefix, m.text, m.channel, (m.target == "Bram" and "Solex" or "Bram") .. "-Area52")
      as("Solex")
    end
    if S.Status():find("No answer", 1, true) then noAnswer = true end
    advance(1)
  end
  assert(not noAnswer, "no 'No answer' before the answer")
  assert(S.Status() == "Bram accepted.", S.Status())
  -- the waits grow with the parts
  assert(S.AnswerWait(80) == S.ANSWER_WAIT + 70 and S.AnswerWait(3) == S.ANSWER_WAIT and S.PartsWait(80) == S.TIMEOUT + 80, "the waits")
  throttle, net = nil, nil
  fresh()
end)

-- Receiving -------------------------------------------------------------------------------------------------------

-- Solex's send to Bram, as its messages: { text }, and the hash
local function sendFromSolex(build)
  fresh()
  build()
  local n = #sent
  assert(S.Send("Bram", { difficulty = "both" }), "Solex sent")
  local out = {}
  for i = n + 1, #sent do out[#out + 1] = sent[i].text end
  return out, out[1]:match("^(%x+)|")
end
-- you become Bram, with your own reminders, in Solex's group
local function becomeBram(mine)
  me = "Bram"
  group = { { "Solex" }, { "Tess", "Stormrage" } }
  CRT.db.alerts.reminders = {} CRT.db.alerts.nextId = 1
  for _, r in ipairs(mine or {}) do save(r.enc, r) end
  popup.shown = false
  local offers = S.Offers()
  wipe(offers)
end
local function deliver(messages, sender, channel)
  for _, m in ipairs(messages) do events.OnEvent(events, "CHAT_MSG_ADDON", S.PREFIX, m, channel or "WHISPER", sender or "Solex-Area52") end
end
local function solexSet()
  save(3492, { text = "Solex soak", times = "P1 0:30", group = "mythic" })
  save(3492, { text = "Beam", spellID = 22812, times = "P1 0:50", group = "mythic", warn = 8 })
  save(3429, { text = "Altar", times = "P1 0:10", group = "mythic" })
end

check("receive: the popup asks, its text says who, how many, for how many bosses and which difficulty", function()
  local messages = sendFromSolex(solexSet)
  becomeBram()
  local n = #sent
  deliver(messages)
  assert(popup.shown, "the popup shows")
  local text = strip(popup.frame.text)
  assert(text:find("Solex sent you 3 reminders for 2 bosses (Mythic).", 1, true), text)
  assert(text:find("Solex in their text becomes your name. They go on your Personal notes row.", 1, true), text)
  local d = StaticPopupDialogs[S.POPUP]
  assert(d.button1 == "Accept" and d.button2 == "Decline" and d.hideOnEscape and d.timeout == 0, "Accept and Decline")
  assert(sent[n + 1] and sent[n + 1].text:match("^A|%x+|got$") and sent[n + 1].target == "Solex", "their CRT says it has them")
  assert(#R:List(3492) == 0, "nothing added before Accept")
end)

check("receive: Accept merges: new ones added, one for the same ability or text replaces yours, the rest stay", function()
  local messages, hash = sendFromSolex(solexSet)
  becomeBram({
    { enc = 3492, text = "Old beam", spellID = 22812, times = "P1 0:45", group = "mythic" },
    { enc = 3492, text = "My own", times = "P1 2:00", group = "mythic" },
    { enc = 3492, text = "Bram soak", times = "P1 0:31", group = "mythic", raidNote = { tag = "Bram", key = "k" } },
  })
  deliver(messages)
  local n = #sent
  clickPopup("accept")
  local texts = {}
  for _, e in ipairs(R:List(3492)) do texts[#texts + 1] = e.r.text .. "@" .. e.r.times end
  table.sort(texts)
  -- Alex, 2026-12-12: one that matches a Raid note reminder of yours is skipped (your raid note line stays your
  -- alert, no double alert), and counted in the chat line
  assert(table.concat(texts, ",") == "Beam@P1 0:50,Bram soak@P1 0:31,My own@P1 2:00", table.concat(texts, ","))
  local note
  for _, e in ipairs(R:List(3492)) do if e.r.raidNote then note = e.r end end
  assert(note and note.times == "P1 0:31", "the Raid note one is never changed")
  assert(#R:List(3429) == 1, "the other boss")
  assert(printed[#printed] == "Added 2 reminders from Solex (1 replaced, 1 kept: your raid note covers them).", printed[#printed])
  assert(sent[n + 1].text == "A|" .. hash .. "|yes" and sent[n + 1].target == "Solex", "answers yes")
  assert(not popup.shown and #S.Offers() == 0, "done")
end)

check("receive: with no Raid note match, the chat line has no kept part", function()
  local messages = sendFromSolex(solexSet)
  becomeBram({ { enc = 3492, text = "Old beam", spellID = 22812, times = "P1 0:45", group = "mythic" } })
  deliver(messages)
  clickPopup("accept")
  assert(#R:List(3492) == 2 and printed[#printed] == "Added 3 reminders from Solex (1 replaced).", printed[#printed])
end)

check("receive: Decline and Escape answer no and add nothing", function()
  local messages, hash = sendFromSolex(solexSet)
  becomeBram()
  deliver(messages)
  local n = #sent
  clickPopup("cancel", "clicked")
  assert(#R:List(3492) == 0 and sent[n + 1].text == "A|" .. hash .. "|no", "declined")
  -- the game hiding it for another popup is no answer: it is asked again
  deliver(messages)
  n = #sent
  local shown = popup.count
  clickPopup("cancel", "override")
  assert(#sent == n + 0 or not sent[n + 1].text:find("|no$"), "no answer sent")
  advance(2)
  assert(popup.shown and popup.count == shown + 1, "asked again")
end)

check("receive: held during combat, shown when it ends", function()
  local messages = sendFromSolex(solexSet)
  becomeBram()
  combat = true
  deliver(messages)
  assert(not popup.shown and #S.Offers() == 1, "held")
  combat = false
  events.OnEvent(events, "PLAYER_REGEN_ENABLED")
  assert(popup.shown, "shown after combat")
  -- Accept clicked once combat started again: held again
  combat = true
  local before = #printed
  clickPopup("accept")
  assert(#R:List(3492) == 0 and printed[#printed] == S.TEXT.combat and #S.Offers() == 1, "held again: " .. tostring(printed[#printed]))
  combat = false
  events.OnEvent(events, "PLAYER_REGEN_ENABLED")
  clickPopup("accept")
  assert(#R:List(3492) == 2, "added after combat")
end)

check("receive: one at a time; a newer send from the same player takes the place of the waiting one", function()
  local first = sendFromSolex(solexSet)
  local second = sendFromSolex(function() save(3492, { text = "Only this", times = "P1 0:05", group = "mythic" }) end)
  becomeBram()
  combat = true
  deliver(first)
  deliver(second)
  local offers = S.Offers()
  assert(#offers == 1 and #offers[1].info.items == 1, "one waiting, the newer: " .. #offers)
  -- Tess's send waits behind it
  me = "Tess"
  group = { { "Solex" }, { "Bram" } }
  CRT.db.alerts.reminders = {}
  save(3455, { text = "From Tess", times = "P1 0:15", group = "mythic" })
  local n = #sent
  combat = false -- Tess is out of combat; Bram (you) in it again below
  local sentOk, why = S.Send("Bram", { difficulty = "mythic" })
  combat = true
  assert(sentOk, "Tess sent: " .. tostring(why))
  local tess = {}
  for i = n + 1, #sent do tess[#tess + 1] = sent[i].text end
  me = "Bram"
  group = { { "Solex" }, { "Tess", "Stormrage" } }
  CRT.db.alerts.reminders = {}
  deliver(tess, "Tess-Stormrage")
  assert(#S.Offers() == 2, "two waiting")
  combat = false
  events.OnEvent(events, "PLAYER_REGEN_ENABLED")
  assert(popup.shown and strip(popup.frame.text):find("^Solex sent you 1 reminder for 1 boss"), strip(popup.frame.text))
  -- a newer one from Solex while his shows: it shows in its place
  deliver(first)
  assert(popup.shown and strip(popup.frame.text):find("^Solex sent you 3 reminders"), strip(popup.frame.text))
  clickPopup("cancel", "clicked")
  assert(popup.shown and strip(popup.frame.text):find("^Tess sent you 1 reminder for 1 boss", 1) , "then Tess's: " .. strip(popup.frame.text))
  clickPopup("accept")
  assert(#R:List(3455) == 1, "Tess's added")
end)

check("receive: a bad hash, a part missing for 30 s, a sender outside the group, another's send and the group channel are ignored", function()
  local messages = sendFromSolex(solexSet)
  becomeBram()
  -- a damaged part
  local bad = {}
  for i, m in ipairs(messages) do bad[i] = m end
  bad[#bad] = bad[#bad]:sub(1, -2) .. (bad[#bad]:sub(-1) == "A" and "B" or "A")
  deliver(bad)
  assert(not popup.shown and #S.Offers() == 0, "a bad hash")
  -- the last part 31 s late
  if #messages > 1 then
    for i = 1, #messages - 1 do deliver({ messages[i] }) end
    -- the wait is TIMEOUT plus one second a part, from the first part
    advance(S.PartsWait(#messages) - 1)
    assert(not popup.shown, "still in time")
    advance(2)
    deliver({ messages[#messages] })
    assert(not popup.shown, "too late")
  end
  -- not from your group
  deliver(messages, "Bob-Area52")
  assert(not popup.shown, "not from your group")
  -- the group channel
  deliver(messages, "Solex-Area52", "PARTY")
  assert(not popup.shown, "not a whisper")
  -- addressed to someone else (Tess's copy, whispered to you)
  me = "Tess"
  deliver(messages)
  assert(not popup.shown and #S.Offers() == 0, "not for you")
  me = "Bram"
  -- whole and in time: it shows
  deliver(messages)
  local o, sh = S.Offers()
  assert(popup.shown, "then it reads: " .. #o .. " " .. tostring(sh) .. " " .. tostring(printed[#printed]))
end)

-- The Export tab --------------------------------------------------------------------------------------------------

check("tab: the Export tab's rows, box and status lines", function()
  fresh()
  save(3492, { text = "Solex soak", times = "P1 0:30", group = "mythic" })
  save(3429, { text = "Altar", times = "P1 0:10", group = "nh" })
  save(3492, { text = "Soak", group = "mythic" })
  local Ref = CRT.TimelineReference
  local key = assert(Ref:Add("Boss: Ula'tek\\nDifficulty: Mythic\\nEncounter: 3492\\nSoak: 6:40, 7:50"), "the ability timeline")
  local win = Win.Open("export")
  local tab = win.exportTab
  assert(win.panes.export.shown and not win.panes.import.shown, "opens on Export when asked")
  local boss, diff, who, to = dropdowns.Boss, dropdowns.Difficulty, dropdowns.For, dropdowns["Send to"]
  assert(boss and diff and who and to, "four dropdowns")
  assert(boss.opts.labelWidth == diff.opts.labelWidth and diff.opts.labelWidth == who.opts.labelWidth and who.opts.labelWidth == to.opts.labelWidth, "one label width")
  local labels = {}
  for _, o in ipairs(boss.opts.options()) do labels[#labels + 1] = o.label end
  assert(labels[1] == "All bosses" and table.concat(labels, ","):find("Ula'tek,The Coiled Altar", 1, true), table.concat(labels, ","))
  local dl = {}
  for _, o in ipairs(diff.opts.options()) do dl[#dl + 1] = o.label end
  assert(table.concat(dl, ",") == "Normal/Heroic,Mythic,Both", table.concat(dl, ","))
  local wl = {}
  for _, o in ipairs(who.opts.options()) do wl[#wl + 1] = o.label end
  assert(table.concat(wl, ",") == "Anyone,Bram,Tess", "no realm: " .. table.concat(wl, ","))
  -- Both: the two bosses, the ability one left out
  local edit = tab.code.edit
  -- opening the tab, or a theme switch, never takes the keyboard; a choice the player changes selects the text
  -- opening the tab selects the text for Ctrl+C; a theme switch never takes the keyboard (#1328 review 2)
  assert(edit.text == E.Text({ difficulty = "both" }) and edit.focused and edit.highlighted, "the box holds the text, selected on open")
  edit.focused, edit.highlighted = false, false
  win.refresh()
  assert(not edit.focused and not edit.highlighted, "a theme switch takes no focus")
  Win.SelectTab("import")
  Win.SelectTab("export")
  assert(edit.focused and edit.highlighted, "a click on the Export tab selects it")
  edit.focused, edit.highlighted = false, false
  diff.opts.set("both")
  assert(edit.highlighted and edit.focused, "a choice selects it for Ctrl+C")
  assert(strip(tab.status.text) == "2 reminders, 2 bosses. Press Ctrl+C to copy. 1 left out: they follow a boss ability (Send keeps them).", strip(tab.status.text))
  save(3455, { text = "Untimed", group = "mythic" })
  diff.opts.set("both")
  assert(strip(tab.status.text) == "2 reminders, 2 bosses. Press Ctrl+C to copy. 1 left out: they follow a boss ability (Send keeps them). 1 left out: no time.", strip(tab.status.text))
  R:Delete(3455, R:List(3455)[1].id)
  -- hidden (the Import tab on show): a change selects nothing
  Win.SelectTab("import")
  edit.focused = false
  Tab.Refresh(true)
  assert(not edit.focused, "not while the tab is hidden")
  Win.SelectTab("export")
  -- read-only: typing puts it back
  edit.text = "junk" edit.OnTextChanged(edit, true)
  assert(edit.text == E.Text({ difficulty = "both" }), "read-only")
  diff.opts.set("nh")
  assert(strip(tab.status.text) == "1 reminder, 1 boss. Press Ctrl+C to copy.", strip(tab.status.text))
  boss.opts.set(3455)
  assert(edit.text == "" and strip(tab.status.text) == Tab.TEXT.none, "nothing: " .. strip(tab.status.text))
  boss.opts.set("all")
  diff.opts.set("mythic")
  who.opts.set("Tess-Stormrage")
  assert(edit.text:find("tag:Tess;dur:5;text:Tess soak;", 1, true), "For Tess: " .. edit.text)
  who.opts.set("all")
  assert(edit.text:find("tag:everyone;dur:5;text:Solex soak;", 1, true), "Anyone again")
  assert(helps.For and helps.Send, "For and Send have a (?)")
  -- Send: off until a member is picked; then sends the Boss and Difficulty picked
  assert(not tab.sendBtn.enabled, "nobody picked")
  to.opts.set("Bram")
  assert(tab.sendBtn.enabled, "Bram picked")
  local n = #sent
  tab.sendBtn.OnClick(tab.sendBtn)
  assert(#sent > n and sent[n + 1].target == "Bram", "sent to Bram")
  assert(strip(tab.sendStatus.text) == "Sent to Bram: 2 reminders. Waiting for an answer...", strip(tab.sendStatus.text))
  combat = true
  tab.sendBtn.OnClick(tab.sendBtn)
  combat = false
  assert(strip(tab.sendStatus.text) == S.TEXT.busy, "refused with a line")
  -- a member who left is no longer picked
  group = { { "Tess", "Stormrage" } }
  Tab.Refresh()
  assert(not tab.sendBtn.enabled and Tab.State().sendTo == nil, "Bram left")
  group = {}
  local only = {}
  for _, o in ipairs(to.opts.options()) do only[#only + 1] = o end
  assert(#only == 1 and only[1].disabled and only[1].label == Tab.TEXT.noMembers, "no one in your group")
  Ref:Delete(key)
  win:Hide()
end)

check("tab: everything sits inside the window", function()
  local Lw, Tl = Win.L, Tab.L
  local win = Win.Window()
  local paneH = win.content.h - Lw.top
  assert(win.exportTab.bottom + Lw.buttonH + Tl.gap <= paneH, "fits: " .. win.exportTab.bottom .. " of " .. paneH)
  local row = dropdowns["Send to"]
  assert(row.w + Tl.buttonGap + win.exportTab.sendBtn.w + 24 <= win.content.w, "Send and its (?) fit beside Send to")
end)

check("no errors raised", function()
  assert(#errors == 0, tostring(errors[1]))
end)

print(ok_ .. " passed, " .. fail .. " failed")
if fail > 0 then error(fail .. " failed") end
`;
if (lauxlib.luaL_loadstring(L, to_luastring(harness)) !== lua.LUA_OK) { console.error(lua.lua_tojsstring(L, -1)); process.exit(1); }
lua.lua_checkstack(L, FILES.length + 5);
for (const p of FILES) lua.lua_pushstring(L, to_luastring(fs.readFileSync(d + '/' + p, 'utf8')));
if (lua.lua_pcall(L, FILES.length, 0, 0) !== lua.LUA_OK) { console.error('LUA ERROR:', lua.lua_tojsstring(L, -1)); process.exit(1); }
