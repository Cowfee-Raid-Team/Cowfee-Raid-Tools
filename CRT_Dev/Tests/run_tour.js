// The developer tour mode (CRT_Dev/Dev/Tour.lua, its Healer CDs scene in CRT_Dev/Dev/TourHealers.lua), with the whole
// addon loaded in the stand-in client (standin_client.js) on made-up saved data (fixtures/saved_s2_sample.lua):
//   - starting and ending the tour, and every step in between, leave CRTDB and CRTDBChar as they were (the whole of
//     each, written out with sorted keys, the way CRT_Dev/Tools/check-saved-data.js writes them);
//   - nothing is sent while it runs: Send to raid lead, Share note and the shared send queue, in a raid as its leader;
//   - each step reaches its state, Back included, and logs its caption and hotspot (CRT.Dev.TourLog, export);
//   - it refuses to start in combat, an encounter or a group, and ends itself when combat or an encounter starts;
//   - while it runs the main window stays hidden: /crt, the minimap button and the game menu's button open nothing;
//   - the made-up players carry no realm of yours, and your own name and realm show nowhere: labels, tooltips, export;
//   - an open pop-out goes to its default place for step 1 and back to its saved place after;
//   - CRTLootDB is compared with the others, and an edit after the tour reaches the saved data;
//   - every function and table it stood in for is the same one again after it ends, and the Timeline page, its
//     pop-out view and the main window are as they were;
//   - /crt dev tour isn't in a packaged build (the .toc's dev block and every do-not-package block cut).
// Usage: node run_tour.js <addon folder>
const fs = require('fs');
const path = require('path');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const { CLIENT, tocFiles } = require('./standin_client.js');

const root = process.argv[2];
if (!root) { console.error('usage: node run_tour.js <addon folder>'); process.exit(2); }

const harness = `
local files, sources, fixture, release = ...
${CLIENT}
-- More of the game for the Timeline's views ------------------------------------------------------------------
local combat, encounter = false, false
stubs.InCombatLockdown = function() return combat end
stubs.IsEncounterInProgress = function() return encounter end
stubs.C_InstanceEncounter = { IsEncounterInProgress = function() return encounter end }
local SPEC_NAMES = { [65] = "Holy", [105] = "Restoration", [256] = "Discipline", [264] = "Restoration", [1468] = "Preservation" }
stubs.GetSpecializationInfoByID = function(id) return id, SPEC_NAMES[id] end
stubs.C_Spell = setmetatable({
  GetSpellName = function(id) return "Spell" .. tostring(id) end,
  GetSpellTexture = function(id) return 100000 + (tonumber(id) or 0) end,
}, { __index = function() return thing end })
stubs.GetPhysicalScreenSize = function() return 1920, 1080 end
-- the group: a raid you lead, switched on only while the sends are tried
local inRaid = false
stubs.IsInRaid = function() return inRaid end
stubs.IsInGroup = function(cat) if cat == 2 then return false end return inRaid end
stubs.UnitIsGroupLeader = function(u) return inRaid and u == "player" end
stubs.GetNumGroupMembers = function() return 0 end
-- the game's menus: each context menu's lines are kept, and the menu is a frame that can be placed
local menus = {}
local function desc(kind, text)
  local d = { kind = kind, text = text, items = {} }
  function d:CreateTitle(s) local x = desc("title", s) self.items[#self.items + 1] = x return x end
  function d:CreateButton(s, fn) local x = desc("button", s) x.fn = fn self.items[#self.items + 1] = x return x end
  function d:CreateCheckbox(s, isSel, set) local x = desc("checkbox", s) x.isSel, x.set = isSel, set self.items[#self.items + 1] = x return x end
  function d:CreateRadio(s) local x = desc("radio", s) self.items[#self.items + 1] = x return x end
  function d:CreateDivider() local x = desc("divider") self.items[#self.items + 1] = x return x end
  return setmetatable(d, { __index = function(_, k) if type(k) == "string" and k:match("^%u") then return function() end end end })
end
local menuCloses = 0
stubs.Menu = { GetManager = function() return { CloseMenus = function() menuCloses = menuCloses + 1 end } end }
stubs.MenuUtil = setmetatable({ CreateContextMenu = function(owner, gen)
  local r = desc("root")
  gen(owner, r)
  local m = stubs.CreateFrame("Frame", nil, stubs.UIParent)
  menus[#menus + 1] = { owner = owner, root = r, menu = m }
  return m
end }, { __index = function() return thing end })
-- frames keep their strata, and run OnShow and OnHide as the game does (the pages pick their tab there)
local plainFrame = stubs.CreateFrame
local function live(f)
  rawset(f, "Show", function(self) local was = self.shown self.shown = true if not was and self.scripts.OnShow then self.scripts.OnShow(self) end end)
  rawset(f, "Hide", function(self) local was = self.shown self.shown = false if was and self.scripts.OnHide then self.scripts.OnHide(self) end end)
  rawset(f, "SetShown", function(self, on) if on then self:Show() else self:Hide() end end)
  rawset(f, "IsVisible", function(self) local x = self while x do if rawget(x, "shown") == false then return false end x = rawget(x, "parent") end return true end)
  rawset(f, "SetFrameStrata", function(self, s) rawset(self, "strata", s) end)
  rawset(f, "GetFrameStrata", function(self) return rawget(self, "strata") or "MEDIUM" end)
  rawset(f, "SetFrameLevel", function(self, n) rawset(self, "level", n) end)
  rawset(f, "GetFrameLevel", function(self) return rawget(self, "level") or 1 end)
  rawset(f, "SetPoint", function(self, ...) local p = rawget(self, "pts") or {} p[#p + 1] = { ... } rawset(self, "pts", p) end)
  rawset(f, "ClearAllPoints", function(self) rawset(self, "pts", nil) end)
  -- a button's own textures and label, made on first ask
  for _, k in ipairs({ "HighlightTexture", "NormalTexture", "PushedTexture", "DisabledTexture", "CheckedTexture", "ThumbTexture", "FontString" }) do
    rawset(f, "Get" .. k, function(self) local t = rawget(self, "own" .. k) if not t then t = plainFrame(k == "FontString" and "FontString" or "Texture", nil, self) rawset(self, "own" .. k, t) end return t end)
  end
  return f
end
stubs.CreateFrame = function(...) return live(plainFrame(...)) end
live(stubs.UIParent)
-- every tooltip line, to look for names in
local tips = {}
for _, k in ipairs({ "SetText", "AddLine", "AddDoubleLine" }) do
  rawset(stubs.GameTooltip, k, function(_, a, b) tips[#tips + 1] = tostring(a) .. " " .. tostring(b or "") end)
end

-- Load the addon ----------------------------------------------------------------------------------------------
local CRT = {}
for i, file in ipairs(files) do
  loadingFile = file
  local fn, err = load(sources[i], "@" .. file, "t", env)
  if not fn then report(file, err) else
    local ok, e = pcall(fn, "CowfeeRaidTools", CRT)
    if not ok then report(file .. " (load)", e) end
  end
end
loadingFile = "(events)"
-- the saved data: made-up Season 2 data, and a character's own table
assert(load(fixture, "@saved_s2_sample.lua", "t", env))()
env.CRTDBChar = { profile = "Default", macros = { owned = {} }, notes = "kept" }
env.CRTLootDB = {}
local function fire(event, ...)
  for _, rec in ipairs(frames) do
    local f = rec.frame
    local fn = f.scripts.OnEvent
    if f.events[event] and fn then
      local ok, e = pcall(fn, f, event, ...)
      if not ok then report(rec.file .. " " .. event, e) end
    end
  end
end
local function runTimers()
  for _ = 1, 5 do
    local list = timers
    timers = {}
    for _, fn in ipairs(list) do
      local ok, e = pcall(fn)
      if not ok then report("timer", e) end
    end
    if #timers == 0 then break end
  end
end
fire("ADDON_LOADED", "CowfeeRaidTools")
fire("PLAYER_LOGIN")
fire("PLAYER_ENTERING_WORLD", true, false)
runTimers()

local fails, passes = 0, 0
local name = release and "release build" or "dev build"
local function check(ok, what) if ok then passes = passes + 1 else fails = fails + 1 print("FAIL " .. name .. ": " .. what) end end
local function slash(msg)
  local before = #printed
  local ok, e = pcall(env.SlashCmdList.COWFEERAIDTOOLS, msg)
  if not ok then report("/crt " .. msg, e) end
  return table.concat(printed, "\\n", before + 1)
end
for _, e in ipairs(errors) do check(false, "a Lua error loading the addon: " .. e) end
local errorsSeen = #errors
local function newErrors(where)
  for i = errorsSeen + 1, #errors do check(false, "a Lua error " .. where .. ": " .. errors[i]) end
  errorsSeen = #errors
end

-- A packaged build: no tour at all --------------------------------------------------------------------------
if release then
  check(CRT.TourDev == nil, "no tour in a packaged build")
  local out = slash("dev tour healers")
  check(out:find("Unknown command", 1, true) ~= nil, "/crt dev tour healers is an unknown command: " .. out)
  check(CRT.db == env.CRTDB, "and the saved data is the game's")
  newErrors("in the packaged build")
  print(passes .. " passed, " .. fails .. " failed")
  TOUR_FAILS = fails
  return
end

-- The saved data, written out as the game writes it: every key sorted, so two equal tables write the same text
local function serialize(v, depth)
  depth = depth or 0
  if type(v) ~= "table" then
    if type(v) == "string" then return string.format("%q", v) end
    return tostring(v)
  end
  if depth > 60 then return "<too deep>" end
  local keys = {}
  for k in pairs(v) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b)
    if type(a) ~= type(b) then return type(a) < type(b) end
    if type(a) == "boolean" then return (a and 1 or 0) < (b and 1 or 0) end
    return a < b
  end)
  local out = {}
  for _, k in ipairs(keys) do out[#out + 1] = "[" .. serialize(k) .. "]=" .. serialize(v[k], depth + 1) end
  return "{" .. table.concat(out, ",") .. "}"
end
local SAVED0, CHAR0, LOOT0 -- taken once the Timeline page is open, just before the tour is first asked for
local function savedSame(where)
  check(serialize(env.CRTDB) == SAVED0, "CRTDB is unchanged " .. where)
  check(serialize(env.CRTDBChar) == CHAR0, "CRTDBChar is unchanged " .. where)
  check(serialize(env.CRTLootDB) == LOOT0, "CRTLootDB is unchanged " .. where)
end

local T = CRT.TourDev
check(T ~= nil, "CRT.TourDev is there in a developer build")
if not T then print(passes .. " passed, " .. fails .. " failed") TOUR_FAILS = fails return end
local UI, TL, HV = CRT.UI, CRT.Timeline, CRT.TimelineHealerView
-- the skins reach into the game's templates, which these stand-ins don't have; the pages are built bare (as run_addon.js)
for _, k in ipairs({ "SkinTree", "SkinDropdown", "SkinButton", "SkinEditBox", "SkinCheckButton", "SkinScrollBar", "SkinCloseButton" }) do
  UI[k] = function() end
end

-- every function and table the tour may stand in for, as it is before
local function hooked()
  return {
    { "AlertRoster.Players", CRT.AlertRoster.Players }, { "Groups.ReadRoster", CRT.Groups.ReadRoster },
    { "HV.SelfKey", HV.SelfKey }, { "HV.PlayerSpec", HV.PlayerSpec }, { "HV.ShadowAt", HV.ShadowAt }, { "HV.Hover", HV.Hover },
    { "NoteShifts.Me", CRT.NoteShifts.Me }, { "Notes.CanEditRaid", CRT.Notes.CanEditRaid },
    { "NoteProposals.Send", CRT.NoteProposals.Send }, { "NoteProposals.list", CRT.NoteProposals.list },
    { "Comm.Send", CRT.Comm.Send }, { "NoteComm.Share", CRT.NoteComm.Share }, { "NoteTargets.Share", CRT.NoteTargets.Share }, { "HealerOrderShare.Push", CRT.HealerOrderShare.Push },
    { "UI.ContextMenu", rawget(UI, "ContextMenu") }, { "TimelineUndo.past", CRT.TimelineUndo.past },
    { "TimelineUndo.future", CRT.TimelineUndo.future }, { "CRT.db", CRT.db },
    { "UI.Show", rawget(UI, "Show") }, { "UI.Toggle", rawget(UI, "Toggle") },
  }
end
local BEFORE = hooked()
local function hooksBack(where)
  local now = hooked()
  for i, h in ipairs(BEFORE) do
    check(rawequal(now[i][2], h[2]), h[1] .. " is the same one again " .. where)
  end
  check(CRT.db == env.CRTDB, "CRT.db is the game's saved table again " .. where)
end

-- the Timeline page as it was: built, on the made-up data's last view, popped out at a place of the player's own
UI:Show("timeline")
local start = TL:PageState()
check(start and start.popped == false, "the Timeline page starts docked")
env.CRTDB.timeline.popout = { point = "TOPLEFT", relativePoint = "TOPLEFT", x = 123, y = -45 }
TL:SetPageState({ boss = start.boss, group = start.group, tab = "review", popped = true })
local PAGE0 = TL:PageState()
local POPVIEW0 = env.CRTDB.timeline.popView
local function placedAt(win)
  local p = win and rawget(win, "pts") and rawget(win, "pts")[1]
  return p and table.concat({ tostring(p[1]), tostring(p[3]), tostring(p[4]), tostring(p[5]) }, " ") or "none"
end
check(PAGE0.popped and placedAt(TL:PopoutParts().window) == "TOPLEFT TOPLEFT 123 -45", "popped out at its saved place: " .. placedAt(TL:PopoutParts().window))
UI.frame:Hide()
newErrors("opening the Timeline page")
SAVED0, CHAR0, LOOT0 = serialize(env.CRTDB), serialize(env.CRTDBChar), serialize(env.CRTLootDB)
check(#SAVED0 > 1000 and SAVED0:find("Soak", 1, true) ~= nil, "the made-up saved data loaded")

-- Refused in combat and during an encounter -----------------------------------------------------------------
combat = true
local out = slash("dev tour healers")
check(not T:IsActive() and out:find(T.TEXT.combat, 1, true) ~= nil, "it won't start in combat: " .. out)
combat, encounter = false, true
out = slash("dev tour healers")
check(not T:IsActive() and out:find(T.TEXT.combat, 1, true) ~= nil, "nor during a boss encounter: " .. out)
encounter = false
hooksBack("after a refused start")
savedSame("after a refused start")
inRaid = true
out = slash("dev tour healers")
check(not T:IsActive() and out:find(T.TEXT.inGroup, 1, true) ~= nil, "nor in a group, saying why: " .. out)
inRaid = false
out = slash("dev tour nosuch")
check(not T:IsActive() and out:find("healers", 1, true) ~= nil, "an unknown tour names the tours there are: " .. out)

-- The Healer CDs tour, step by step ------------------------------------------------------------------------
out = slash("dev tour healers")
runTimers()
newErrors("starting the tour")
check(T:IsActive(), "/crt dev tour healers starts it: " .. out)
check(CRT.db ~= env.CRTDB, "it runs on a copy of the saved data")
local backdrop, bar = T.backdrop, T.bar
check(backdrop and backdrop.shown and backdrop:GetFrameStrata() == "DIALOG", "the black backdrop shows, on DIALOG: " .. tostring(backdrop and backdrop:GetFrameStrata()))
check(bar and bar.shown, "the step bar shows")
-- CRT's windows draw above the backdrop: the main window and the Timeline window on FULLSCREEN, pop-ups higher,
-- menus on TOOLTIP (UI.MenuOnTop)
local RANK = {}
for i, s in ipairs(UI.STRATA) do RANK[s.key] = i end
for _, key in ipairs({ "panel", "timeline", "popups" }) do
  check(RANK[UI:Layer(key)] > RANK.DIALOG, "the " .. key .. " layer is above the backdrop: " .. tostring(UI:Layer(key)))
end
check(RANK[UI.MENU_STRATA] > RANK.DIALOG, "menus open above the backdrop")
check(RANK[bar:GetFrameStrata()] > RANK.DIALOG, "the step bar is above the backdrop: " .. tostring(bar:GetFrameStrata()))

local function parts() return TL:PopoutParts() end
local function view() return parts().view end
local function laneIndex(v, key) for i, l in ipairs(v.lanes or {}) do if l.key == key then return i end end end
local you = T.Scene().you
local youKey = "healers:" .. you.key:lower()
local function yourRow(v, spellID) return laneIndex(v, youKey .. ":" .. spellID) end
local function marksOn(v, row) local out = {} for _, m in ipairs(v.marks or {}) do if m.row == row then out[#out + 1] = m end end return out end
local DOT = " " .. string.char(194, 183) .. " "
-- Your own name ("Me" in the stand-in client) and realm ("Realm") appear in no text a step shows or a tooltip there says
local function words(v)
  local out = {}
  local function add(fs) if fs and fs.GetText then out[#out + 1] = fs:GetText() end end
  for i = #tips, 1, -1 do tips[i] = nil end
  for _, l in ipairs(v.labels or {}) do
    if l.shown then
      add(l.text)
      if l.scripts.OnEnter then pcall(l.scripts.OnEnter, l) end
    end
  end
  for _, f in ipairs(v.flags or {}) do
    if f.shown and f.scripts.OnEnter then pcall(f.scripts.OnEnter, f) end
  end
  add(v.hover) add(v.unknownText) add(bar.label)
  for _, fs in ipairs(v.hvMoveLabels or {}) do add(fs) end
  for _, f in ipairs({ v.hvBar, v.hvHead, v.hvProps and v.hvProps[1] }) do add(f and f.text) end
  for _, t in ipairs(tips) do out[#out + 1] = t end
  return out
end
local function noRealName(where, list)
  local bad = {}
  for _, t in ipairs(list) do
    if type(t) == "string" and (t:find("Realm", 1, true) or t:find("%f[%a]Me%f[%A]")) then bad[#bad + 1] = t end
  end
  check(#bad == 0, "no name or realm of yours " .. where .. ": " .. table.concat(bad, " | "))
end
local function stepIs(n, part, label)
  local st = T:Current()
  check(st and st.step == n and (st.part or 1) == (part or 1), "on step " .. n .. "." .. (part or 1) .. ": " .. tostring(st and st.step) .. "." .. tostring(st and st.part))
  local text = bar.label:GetText() or ""
  check(text:find("Step " .. n .. " of 8: ", 1, true) == 1, "the bar reads Step " .. n .. " of 8: " .. text)
  if label then check(text:find(label, 1, true) ~= nil, "the bar names the step: " .. text) end
end
local function logged(n, part)
  for _, e in ipairs(CRT.Dev.TourLog) do
    if e.tour == "healers" and e.step == n and e.part == (part or 1) then return e end
  end
end

-- 1: the Timeline open on the sample boss, popped out, on Abilities
stepIs(1)
local SCENE = T.Scene()
check(SCENE.encounterID and CRT.Bosses:Get(SCENE.encounterID) and CRT.Bosses:Get(SCENE.encounterID).season == "midnight-s2", "the boss is a Season 2 boss")
check(parts().window and parts().window.shown and TL:PageState().popped, "the Timeline is popped out")
check(view() and view():EncounterNumber() == SCENE.encounterID and view().mode == nil, "on the sample boss, Abilities")
check(placedAt(parts().window) == "CENTER nil nil nil", "the pop-out at its default place: " .. placedAt(parts().window))
check(SCENE.you.key == "Mochabrew-Tour", "the made-up players' realm is the tour's: " .. tostring(SCENE.you.key))
-- the rest of CRT can't be opened: the main window stays hidden
for _, open in ipairs({
  { "/crt", function() return slash("") end },
  { "the minimap button", function() local b = #printed env.CowfeeRaidTools_OnAddonCompartmentClick(nil, "LeftButton") return table.concat(printed, "\\n", b + 1) end },
  { "the minimap button's right-click", function() local b = #printed env.CowfeeRaidTools_OnAddonCompartmentClick(nil, "RightButton") return table.concat(printed, "\\n", b + 1) end },
  { "the game menu's button (UI:Show)", function() local b = #printed UI:Show() return table.concat(printed, "\\n", b + 1) end },
  { "/crt notes", function() return slash("notes") end },
}) do
  local said = open[2]()
  check(said:find(T.TEXT.endFirst, 1, true) ~= nil, open[1] .. " says to end the tour first: " .. said)
  check(not UI.frame.shown, open[1] .. " opens nothing")
end
UI.frame:Show()
check(not UI.frame.shown, "the main window shown any other way hides again")
check(parts().window.shown, "the Timeline window stays")
check(view().pull and view().pull.reference ~= nil, "with its shipped ability timeline")
check(not (UI.frame and UI.frame.shown), "the main window is out of the way")
local e1 = logged(1)
check(e1 and type(e1.caption) == "string" and e1.caption ~= "" and e1.hotspot and e1.hotspot.frame, "step 1 logged its caption and hotspot")
check(table.concat(printed, "\\n"):find(e1 and e1.caption or "?", 1, true) ~= nil, "and printed its caption")
savedSame("on step 1")

-- 2: Healer CDs
slash("dev tour next")
stepIs(2)
check(view().mode == "healers" and CRT.db.timeline.popView == "healers", "the toggle is on Healer CDs")
check(env.CRTDB.timeline.popView == POPVIEW0, "the saved view is untouched")
savedSame("on step 2")

-- 3: your rows, your spec, a red edge
slash("dev tour next")
stepIs(3)
local v = view()
local yi = laneIndex(v, youKey)
check(yi and v.lanes[yi].label == you.name .. DOT .. "Holy" .. DOT .. HV.TEXT.yours, "your name row with your spec: " .. tostring(yi and v.lanes[yi].label))
local count = 0
for _, l in ipairs(v.lanes) do if l.kind == "healer" then count = count + 1 end end
check(count == 5, "five healers: " .. count)
local soon = false
for _, m in ipairs(v.marks) do if m.tooSoon and m.hvLane and m.hvLane.player and m.hvLane.player.me then soon = true end end
check(soon, "a cast of yours is too soon: the red edge")
local other = 0
for _, l in ipairs(v.lanes) do if l.kind == "healer" and l.label:find(HV.TEXT.locked, 1, true) then other = other + 1 end end
check(other == 4, "the other healers' rows are locked for you: " .. other)
local said = words(v)
check(#tips > 10, "the rows' tooltips were read: " .. #tips)
noRealName("on step 3", said)
savedSame("on step 3")

-- 4: the hover shadow, then the placed cast
slash("dev tour next")
stepIs(4, 1)
v = view()
check(v.hvShadow and v.hvShadow.on, "the hover shadow shows")
check((v.hover:GetText() or ""):find("5:07 for " .. you.name, 1, true) ~= nil, "the hover readout names the time and you: " .. tostring(v.hover:GetText()))
HV.Hover(v, false) -- a frame with the cursor off the track
check(v.hvShadow.on, "and stays while the cursor is elsewhere")
local placedRow = SCENE.placeRow and yourRow(v, SCENE.placeRow)
check(placedRow and #marksOn(v, placedRow) == 0, "the row is empty before the click")
slash("dev tour next")
stepIs(4, 2)
v = view()
placedRow = yourRow(v, SCENE.placeRow)
local placed = marksOn(v, placedRow)
check(#placed == 1 and placed[1].kind == "mine" and math.abs(placed[1].t - SCENE.placeT) < 0.5, "the cast is placed, as your own reminder")
HV.Hover(v, false)
check(not (v.hvShadow and v.hvShadow.on), "the shadow goes with the click")
savedSame("on step 4")

-- 5: your moved cast, its ghost and label
slash("dev tour next")
stepIs(5)
v = view()
local moved
for _, m in ipairs(v.marks) do if m.moved then moved = m end end
check(moved and moved.raidT == SCENE.moveFrom and math.abs(moved.t - SCENE.moveTo) < 0.05, "your cast drawn at your time, the raid's kept for its ghost")
local lab = v.hvMoveLabels and v.hvMoveLabels[1]
check(lab and lab.shown and lab:GetText() == "2:51 to 3:05", "its label: " .. tostring(lab and lab:GetText()))
noRealName("on step 5", words(v))
savedSame("on step 5")

-- 6: the moved-casts bar; Send to raid lead sends nothing
slash("dev tour next")
stepIs(6)
v = view()
check(v.hvBar and v.hvBar.shown and (v.hvBar.text:GetText() or ""):find("You moved 1 cast", 1, true), "the moved-casts bar shows")
inRaid = true
local sentBefore = #sent
local blocked = #T.blocked
v.hvBar.buttons.send.scripts.OnClick(v.hvBar.buttons.send)
CRT.NoteComm:Share(SCENE.noteID)
CRT.Comm:Send("CRTPace1", { "x" }, "the pace plan")
runTimers()
check(#sent == sentBefore, "Send to raid lead, Share note and the send queue send nothing: " .. (#sent - sentBefore))
check(#T.blocked >= blocked + 3, "each is logged as not sent: " .. (#T.blocked - blocked))
inRaid = false
savedSame("after trying to send")

-- 7: the menu on your name, with a check box per spell
slash("dev tour next")
stepIs(7)
local m = menus[#menus]
local boxes = 0
for _, it in ipairs(m and m.root.items or {}) do if it.kind == "checkbox" then boxes = boxes + 1 end end
check(m and m.root.items[1] and m.root.items[1].text == you.name, "your name's menu opened: " .. tostring(m and m.root.items[1] and m.root.items[1].text))
check(boxes >= 3, "with a check box per spell: " .. boxes)
local menuText = {}
for _, it in ipairs(m and m.root.items or {}) do menuText[#menuText + 1] = it.text end
noRealName("in the menu", menuText)
local pt = m and rawget(m.menu, "pts") and rawget(m.menu, "pts")[1]
check(pt and pt[2] == v.labels[laneIndex(v, youKey)], "placed by your name, not at the cursor")
savedSame("on step 7")

-- 8: as the raid lead, the proposed change
local closes = menuCloses
slash("dev tour next")
stepIs(8)
check(menuCloses > closes, "the menu closes on the next step")
v = view()
check(v.hvHead and v.hvHead.shown and v.hvProps and v.hvProps[1] and v.hvProps[1].shown, "Proposed changes with a change")
local ptext = v.hvProps and v.hvProps[1] and v.hvProps[1].text:GetText() or ""
check(ptext:find(you.name, 1, true) == 1 and ptext:find("2:51 to 3:05", 1, true), "from you, 2:51 to 3:05: " .. ptext)
check(v.hvProps[1].buttons.accept:IsEnabled() and v.hvProps[1].buttons.show:IsEnabled(), "Accept and Show on Timeline can be clicked")
check(v.unknownText:GetText() == HV.TEXT.hint, "the raid lead's hint line")
check(CRT.TimelineHealerOrder.Healers(SCENE.encounterID) ~= nil, "with a healer order")
noRealName("on step 8", words(v))
savedSame("on step 8")
slash("dev tour next")
stepIs(8)

-- Back: each step puts its state back
slash("dev tour back")
slash("dev tour back")
slash("dev tour back")
slash("dev tour back")
stepIs(4, 2)
v = view()
moved = nil
for _, mk in ipairs(v.marks) do if mk.moved then moved = mk end end
check(moved == nil and #CRT.NoteProposals.list == 0, "back on step 4: no moved cast, no proposal")
check(laneIndex(v, youKey) and v.lanes[laneIndex(v, youKey)].label:find(HV.TEXT.yours, 1, true), "and you again")
slash("dev tour back")
stepIs(4, 1)
check(#marksOn(view(), yourRow(view(), SCENE.placeRow)) == 0, "back before the click: no placed cast")
for _ = 1, 5 do slash("dev tour back") end
stepIs(1)
check(view().mode == nil, "back on step 1: Abilities")
newErrors("stepping through the tour")

-- The log and its export
local n = 0
for _, e in ipairs(CRT.Dev.TourLog) do if e.tour == "healers" then n = n + 1 end end
check(n == 9, "nine logged states (step 4 has two): " .. n)
for _, e in ipairs(CRT.Dev.TourLog) do
  local h = e.hotspot or {}
  check(type(e.caption) == "string" and e.caption ~= "" and not e.caption:find("\\n", 1, true), "step " .. tostring(e.step) .. " has a one-line caption")
  check(type(h.frame) == "string" and type(h.x) == "number" and type(h.w) == "number", "step " .. tostring(e.step) .. " has a hotspot rect")
end
slash("dev tour export")
local json = T.exportWin and T.exportWin.box and T.exportWin.box.edit:GetText() or ""
check(json:sub(1, 1) == "[" and json:find('"caption"', 1, true) and json:find('"hotspot"', 1, true), "export: the steps as JSON in a copy box")
noRealName("in the export", { json })
check(T.exportWin.shown and RANK[UI:Layer("popups")] > RANK.DIALOG, "its window shows above the backdrop")

-- Off: everything as it was
local blockedLog = #T.blocked
out = slash("dev tour off")
runTimers()
newErrors("ending the tour")
check(not T:IsActive(), "/crt dev tour off ends it: " .. out)
check(not backdrop.shown and not bar.shown, "the backdrop and the bar go")
hooksBack("after /crt dev tour off")
savedSame("after /crt dev tour off")
local after = TL:PageState()
check(after.popped == PAGE0.popped and after.boss == PAGE0.boss and after.group == PAGE0.group and after.tab == PAGE0.tab, "the Timeline page is as it was")
check(parts().window and parts().window.shown, "still popped out, as it was")
check(placedAt(parts().window) == "TOPLEFT TOPLEFT 123 -45", "back at its saved place: " .. placedAt(parts().window))
check((view().mode == "healers") == (POPVIEW0 == "healers"), "on the saved view: " .. tostring(view().mode))
check(UI:Layer("timeline") == (env.CRTDB.ui.layers.timeline or "HIGH"), "the layers are the saved ones again")
check(not (UI.frame and UI.frame.shown), "the main window closed, as it was")
check(#CRT.NoteProposals.list == 0, "no sample proposal left")
check(CRT.Notes:Get(SCENE.noteID) == nil or CRT.Notes:Get(SCENE.noteID).raw ~= T.Scene().noteText, "no sample note left")
check(slash("dev tour next"):find(T.TEXT.notRunning, 1, true) ~= nil, "next with no tour says so")

-- Ended by Esc on the step bar
slash("dev tour healers")
slash("dev tour next")
check(T:IsActive(), "started again")
bar.scripts.OnHide(bar) -- the game hides it on Esc (UISpecialFrames)
bar.shown = false
runTimers()
check(not T:IsActive(), "Esc on the step bar ends it")
hooksBack("after Esc")
savedSame("after Esc")
-- the hide button keeps it running
slash("dev tour healers")
bar.hideButton.scripts.OnClick(bar.hideButton)
check(T:IsActive() and not bar.shown, "Hide keeps the bar out of the shot, the tour running")
slash("dev tour bar")
check(bar.shown, "/crt dev tour bar shows it again")

-- Combat or an encounter ends it
combat = true
T.events.scripts.OnEvent(T.events, "PLAYER_REGEN_DISABLED")
combat = false
runTimers()
check(not T:IsActive() and table.concat(printed, "\\n"):find(T.TEXT.endedCombat, 1, true) ~= nil, "combat starting ends it")
hooksBack("after combat ended it")
savedSame("after combat ended it")
slash("dev tour healers")
for _ = 1, 4 do slash("dev tour next") end
T.events.scripts.OnEvent(T.events, "ENCOUNTER_START", 3001, "Boss", 15, 20)
runTimers()
check(not T:IsActive(), "an encounter starting ends it")
hooksBack("after an encounter ended it")
savedSame("after an encounter ended it")
-- a logout or /reload mid-tour: the game writes the real saved data
slash("dev tour healers")
for _ = 1, 5 do slash("dev tour next") end
T.events.scripts.OnEvent(T.events, "PLAYER_LOGOUT")
check(not T:IsActive() and CRT.db == env.CRTDB, "a logout puts the saved data back before it is written")
hooksBack("after a logout")
savedSame("after a logout")
check(#sent == 0, "nothing was sent in the whole run: " .. #sent)
check(slash(""):find(T.TEXT.endFirst, 1, true) == nil, "after it, /crt works again")
newErrors("in the tour's other endings")

-- An edit after the tour reaches the saved data: CRT.db is CRTDB again and every page reads it
TL:SetPopView(POPVIEW0 == "healers" and "abilities" or "healers")
check(env.CRTDB.timeline.popView == (POPVIEW0 == "healers" and "abilities" or "healers"), "the Timeline's view picked after the tour is saved")
CRT.Notes:Set(nil, "autoAcceptCooldowns", not CRT.NoteProposals.AutoAccept())
check(env.CRTDB.notes.autoAcceptCooldowns == CRT.NoteProposals.AutoAccept(), "a note setting changed after the tour is saved")
CRT.Groups:SetHandRole("Someone-Realm", "HEALER")
check(env.CRTDB.groups.roles["someone-realm"] == "HEALER", "a role set after the tour is saved")
newErrors("editing after the tour")

print(passes .. " passed, " .. fails .. " failed")
TOUR_FAILS = fails
`;

// A release build: the .toc's dev block left out, and every Lua do-not-package block cut, as the packager does
function build(release) {
  const files = tocFiles(root, release).filter(f => fs.existsSync(path.join(root, f)) || f !== 'CRT_Dev/Dev/Build.lua');
  const sources = files.map(f => {
    const text = fs.readFileSync(path.join(root, f), 'utf8');
    return release ? text.replace(/--@do-not-package@[\s\S]*?--@end-do-not-package@/g, '') : text;
  });
  return { files, sources };
}
const fixture = fs.readFileSync(path.join(root, 'CRT_Dev/Tests/fixtures/saved_s2_sample.lua'), 'utf8');

let failed = 0;
for (const release of [false, true]) {
  const L = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(L);
  if (lauxlib.luaL_loadstring(L, to_luastring(harness)) !== lua.LUA_OK) { console.error(lua.lua_tojsstring(L, -1)); process.exit(1); }
  const { files, sources } = build(release);
  for (const list of [files, sources]) {
    lua.lua_createtable(L, list.length, 0);
    list.forEach((s, i) => { lua.lua_pushstring(L, to_luastring(s)); lua.lua_rawseti(L, -2, i + 1); });
  }
  lua.lua_pushstring(L, to_luastring(fixture));
  lua.lua_pushboolean(L, release);
  if (lua.lua_pcall(L, 4, 0, 0) !== lua.LUA_OK) { console.error('LUA ERROR (' + (release ? 'release' : 'dev') + '):', lua.lua_tojsstring(L, -1)); process.exit(1); }
  lua.lua_getglobal(L, to_luastring('TOUR_FAILS'));
  if (lua.lua_tonumber(L, -1) > 0) failed++;
}

// Never packaged: the tour's files sit in the .toc's do-not-package block, and the packager leaves CRT_Dev out
const toc = fs.readFileSync(path.join(root, 'CowfeeRaidTools.toc'), 'utf8');
const a = toc.indexOf('#@do-not-package@'), b = toc.indexOf('#@end-do-not-package@');
for (const f of ['CRT_Dev\\Dev\\Tour.lua', 'CRT_Dev\\Dev\\TourHealers.lua']) {
  const i = toc.indexOf(f);
  if (!(a >= 0 && i > a && i < b)) { console.log('FAIL ' + f + ' is not in the .toc do-not-package block'); failed++; }
}
const pkg = fs.readFileSync(path.join(root, '.pkgmeta'), 'utf8');
if (!/^\s*-\s*CRT_Dev\s*$/m.test(pkg)) { console.log('FAIL .pkgmeta does not leave CRT_Dev out'); failed++; }
const slashSrc = fs.readFileSync(path.join(root, 'CRT_Core/Slash.lua'), 'utf8');
const dev = (slashSrc.match(/--@do-not-package@[\s\S]*?--@end-do-not-package@/) || [''])[0];
if (!dev.includes('TourDev') || slashSrc.replace(dev, '').includes('TourDev')) { console.log('FAIL /crt dev tour is not inside Slash.lua\'s do-not-package block'); failed++; }
if (failed === 0) console.log('ok the tour: dev build and release build');
process.exit(failed > 0 ? 1 : 0);
