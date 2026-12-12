// Builds the Raid Notes page (CRT_Modules/Notes/Settings.lua and CRT_Modules/Notes/Page.lua, with Parse.lua and Render.lua for the rendered note) on mock frames and switches tabs.
const fs = require('fs');
const path = require('path');
const themeLua = require('./theme_stub');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const L = lauxlib.luaL_newstate(); lualib.luaL_openlibs(L);
const harness = themeLua(process.argv.slice(2)) + `
local settingsSrc, pageSrc, parseSrc, renderSrc = ...
local created = 0
local allStrings = {} -- every font string, for where the headings sit
local function mock()
  local m = { shown = false }
  return setmetatable(m, { __index = function(t, k)
    if k == "CreateFontString" or k == "CreateTexture" then return function() created = created + 1 local s = mock() allStrings[#allStrings + 1] = s return s end end
    if k == "SetPoint" then return function(self, ...) rawset(self, "pt", { ... }) end end
    if k == "SetText" then return function(self, s) self.text = s end end
    if k == "GetText" then return function(self) return rawget(self, "typed") end end
    if k == "SetEnabled" then return function(self, on) rawset(self, "enabled", on) end end
    if k == "SetTextColor" then return function(self, r) rawset(self, "grey", r < 1) end end
    if k == "Show" then return function(self) self.shown = true if rawget(self, "OnShow") then self.OnShow(self) end end end
    if k == "Hide" then return function(self) self.shown = false end end
    if k == "SetShown" then return function(self, on) if on then self:Show() else self:Hide() end end end
    if k == "IsShown" then return function(self) return self.shown end end
    if k == "HasFocus" then return function() return false end end
    if k == "SetScript" then return function(self, name, fn) rawset(self, name, fn) end end
    return function() end end })
end
allFrames = {}
function CreateFrame(kind) created = created + 1 local f = mock() rawset(f, "kind", kind) allFrames[#allFrames+1] = f return f end
format = string.format
UIParent = mock()
UISpecialFrames = {}
tinsert = table.insert
CANCEL = "Cancel"
ChatFontNormal = {}
local pages = {}
local alertsDb = { bars = { shown = true, noteLines = true, cap = 5, ahead = 20, width = 240, height = 20 } }
local barRefreshes, barTests = 0, 0
local previewsOn = false
local sliderLabels = {}
local dropdowns = {} -- every UI.Dropdown made, in order: { label, opts, row }
local listeners = {}
local helps = {} -- every (?) made
local alertSettings = { enabled = true, seconds = 10, tts = true, ttsSeconds = 3, ttsVolume = 100 }
local win = { shown = true, locked = true, fontSize = 14, alpha = 100, bgAlpha = 50, font = "Friz Quadrata", hidePassed = true, onlyMe = false }
local CRT = {
  Bosses = { OnRouteChange = function() end, RouteIndex = function() end },
  UI = { PAGE_W = 1026, PAGE_H = 560, SkinScrollBar = function() end, ScrollGutter = function(w) return 6 + (w or 18) end, Help = function() local h = mock() helps[#helps + 1] = h return h end, Dropdown = function(_, t, o) local m = mock() dropdowns[#dropdowns + 1] = { label = t, opts = o, row = m } rawset(m, "refresh", function() if o.enabledIf then rawset(m, "enabled", o.enabledIf() and true or false) end end) return m end, Slider = function(_, t, o) sliderLabels[t] = o local m = mock() rawset(m, "refresh", function() if o.enabledIf then rawset(m, "enabled", o.enabledIf() and true or false) end end) return m end,  RegisterLayer = function() end, RegisterPage = function(_, key, title, fn) pages[key] = fn end, Show = function() end, SetFrameTitle = function() end, RegisterTab = function() end, SetPreviews = function(_, on) previewsOn = on end, SetTabSelected = function() end,
    -- CRT_Core/UI/Panel.lua's (run_previews.js tests it): a button that records its label and keys
    PreviewButton = function(_, label, keys, opts) local b = CreateFrame("Button") rawset(b, "text", label) rawset(b, "previewKeys", keys) rawset(b, "tip", opts and opts.tooltip) return b end },
  Notes = {
    CanEditRaid = function() return true end, -- CRT_Modules/Notes/Data.lua: solo, you may change the raid note
    WindowSettings = function() return win end, Alert = function() return alertSettings end, Set = function(_, k, f, v) print("Set", k, f, v); local t = k == "alert" and alertSettings or win; t[f] = v; for _, fn in ipairs(listeners) do fn() end end,
    TrustedOnly = function() return true end, ShowOutsideRaid = function() return true end, OnChange = function(_, fn) listeners[#listeners+1] = fn end,
    List = function() return {} end, ListStyle = function() return "grouped" end, ListDifficulty = function() return "All" end, ListFolded = function() return false end, SetListFolded = function() end, SetListDifficulty = function() end, SetListStyle = function() end, DifficultyGroup = function() return "Other" end, DIFFICULTIES = { "Mythic", "Heroic", "Normal" }, ShortName = function(n) return n end, ViaLabel = function(v) return v end, SourceLabel = function() return nil end, Active = function() return nil end, Get = function() return nil end, Personal = function() return "my note" end,
  },
  NoteEngine = { running = false, PeekNextPhase = function() return nil end },
  Alerts = { Settings = function() return alertsDb end },
  AlertBars = { Refresh = function() barRefreshes = barRefreshes + 1 end, Test = function() barTests = barTests + 1 end },
  NoteComm = { Sharing = function() return nil end },
  NoteWindow = { FONTS = { { name = "Friz Quadrata" } } },
  -- the shared Left / Center / Right choices (CRT_Modules/Alerts/Areas.lua)
  AlertAreas = { ALIGN_OPTIONS = { { key = "LEFT", label = "Left" }, { key = "CENTER", label = "Center" }, { key = "RIGHT", label = "Right" } } },
}
CRT_THEME(CRT, CRT.UI)
assert(load(settingsSrc, "Settings.lua"))("CowfeeRaidTools", CRT)
assert(load(pageSrc, "Page.lua"))("CowfeeRaidTools", CRT)
assert(load(parseSrc, "Parse.lua"))("CowfeeRaidTools", CRT)
assert(load(renderSrc, "Render.lua"))("CowfeeRaidTools", CRT)
local pf = mock()
pages.notes(pf)
pf:Show()
print("notes tab built, frames and strings so far: " .. created)
CRT.NotesPage.Open("settings")
print("settings tab built, total: " .. created)
-- The note callout's timing and voice moved to Alert settings > Configuration (CRT_Modules/Notes/Alert.lua), and the
-- switches and the alert areas to the Alerts tab: none of them is here.
for _, label in ipairs({ "Show it early by", "Count down seconds", "Speech volume", "Bars at once", "Show bars from", "Bar width", "Bar height" }) do
  assert(not sliderLabels[label], label .. " is not here")
end
for _, f in ipairs(allFrames) do
  assert(not (f.kind == "Button" and rawget(f, "text") == "Previews"), "no Previews button")
  assert(not (f.kind == "Button" and rawget(f, "text") == "Test bars"), "no Test bars button")
  assert(not (f.kind == "Button" and rawget(f, "text") == "Test speech"), "no Test speech button")
end
local checks = 0
for _, f in ipairs(allFrames) do if f.kind == "CheckButton" then checks = checks + 1 end end
-- 3 windows (Show, Locked) + Hide lines once passed + Show only me + the sharing switch
assert(checks == 15, "checkboxes (14 settings, and Display my notes first on the Notes tab): " .. checks)
print("ok the callout's settings are not here")
-- All note windows is the first section, at the top left; every other section starts under its check box
local function at(text)
  for _, s in ipairs(allStrings) do if rawget(s, "text") == text and rawget(s, "pt") then return s.pt end end
end
local function y(pt) return type(pt[3]) == "number" and pt[3] or pt[5] end
local all = at("All note windows")
assert(all and all[1] == "TOPLEFT" and all[2] == 8 and all[3] == -14, "All note windows: the first heading, at the top left")
local outside
for _, f in ipairs(allFrames) do if f.kind == "CheckButton" and rawget(f, "pt") and y(f.pt) == -34 then outside = f end end
assert(outside and outside.pt[2] == 4, "Show outside of raid: right under its heading, as in every section")
for _, heading in ipairs({ "Sharing", "Notes list" }) do
  local pt = at(heading)
  assert(pt and y(pt) <= -14 - 56, heading .. " starts under All note windows: " .. tostring(pt and y(pt)))
end
assert(not at("Alerts"), "no Alerts section")
assert(y(at("Sharing")) == -70 and y(at("Notes list")) == -162, "the fourth column starts with Sharing, then Notes list")
print("ok All note windows comes first")
-- Accept healers' cooldown changes automatically (CRT_Modules/Notes/Proposals.lua): under the sharing switch, with a (?)
local auto, autoLabel
for _, s in ipairs(allStrings) do if rawget(s, "text") == "Accept healers' cooldown changes automatically" then autoLabel = s end end
for _, f in ipairs(allFrames) do if f.kind == "CheckButton" and rawget(f, "label") == autoLabel then auto = f end end
assert(autoLabel and auto and y(auto.pt) == -70 - 56, "the auto-accept box, in Sharing under the trusted switch")
local help
for _, h in ipairs(helps) do if rawget(h, "helpTarget") == auto then help = h end end
assert(help, "with its (?)")
rawset(auto, "GetChecked", function() return true end)
auto.OnClick(auto)
assert(win.autoAcceptCooldowns == true, "ticking it sets notes.autoAcceptCooldowns")
print("ok the auto-accept box")
-- A hidden window's rows grey out and say why (UX rule 5): what to tick
do
  local was = win.shown
  win.shown = false
  local ok, why = sliderLabels["Font size"].enabledIf()
  assert(ok == false and why == "Tick Show this window above to change this.", "a hidden window's Font size says what to tick: " .. tostring(why))
  win.shown = true
  ok, why = sliderLabels["Font size"].enabledIf()
  assert(ok == true, "shown again, usable")
  win.shown = was
end
print("ok a hidden window's rows say why they are greyed")
-- The previews: one for all three windows beside Show outside of raid, and one under each window's column
local previewBtns = {}
for _, f in ipairs(allFrames) do if rawget(f, "previewKeys") then previewBtns[f.text] = f end end
local group = previewBtns["Preview note windows"]
assert(group and table.concat(group.previewKeys, ",") == "note-timers,note-assignments,note-personal", "Preview note windows takes all three")
assert(y(group.pt) == -34 and group.pt[2] > 4 + 222, "beside Show outside of raid, clear of its label")
local wantKeys = { ["Preview timers"] = "note-timers", ["Preview assignments"] = "note-assignments", ["Preview personal note"] = "note-personal" }
local rowY
for label, key in pairs(wantKeys) do
  local b = previewBtns[label]
  assert(b and #b.previewKeys == 1 and b.previewKeys[1] == key, label .. " takes " .. key)
  assert(b.tip and b.tip:find("window"), label .. ": its tooltip says what it shows")
  rowY = rowY or y(b.pt)
  assert(y(b.pt) == rowY, label .. " lines up with the others")
end
assert(rowY < -70 - 92 - 48 - 88, "the window buttons sit under the timers column's font list: " .. rowY)
print("ok the note window previews")
-- Align: one per window column, directly under its Font, as wide; the window's preview button under it
do
  local fonts, aligns = {}, {}
  for _, d in ipairs(dropdowns) do
    if d.label == "Font" then fonts[#fonts + 1] = d elseif d.label == "Align" then aligns[#aligns + 1] = d end
  end
  assert(#fonts == 3 and #aligns == 3, "an Align row in each of the three columns: " .. #aligns)
  for i = 1, 3 do
    local f, a = fonts[i], aligns[i]
    local fp, ap = f.row.pt, a.row.pt
    assert(ap[1] == "TOPLEFT" and ap[2] == fp[2] and ap[3] == fp[3] - 32, "Align " .. i .. ": directly under Font: " .. tostring(ap[3]) .. " vs " .. tostring(fp[3]))
    assert(a.opts.labelWidth == 40 and a.opts.width == f.opts.width, "Align " .. i .. ": as wide as Font")
    local opts = type(a.opts.options) == "function" and a.opts.options() or a.opts.options
    local keys = {}
    for j, o in ipairs(opts) do keys[j] = o.key .. "=" .. o.label end
    assert(table.concat(keys, ",") == "LEFT=Left,CENTER=Center,RIGHT=Right", "Align " .. i .. ": Left, Center, Right: " .. table.concat(keys, ","))
    assert(a.opts.enabledIf, "Align " .. i .. ": greys with its window hidden")
  end
  for _, b in pairs(previewBtns) do
    if #b.previewKeys == 1 then assert(y(b.pt) <= aligns[1].row.pt[3] - 32, b.text .. " sits under the Align rows") end
  end
  -- get: Left for nothing saved or an unknown value; set: saved on the window
  win.align = nil
  assert(aligns[1].opts.get() == "LEFT", "nothing saved reads Left")
  win.align = "MIDDLE"
  assert(aligns[1].opts.get() == "LEFT", "an unknown value reads Left")
  aligns[2].opts.set("RIGHT")
  assert(win.align == "RIGHT" and aligns[2].opts.get() == "RIGHT", "set saves the window's align")
  win.align = nil
end
print("ok Align under each window's Font")
`;
if (lauxlib.luaL_loadstring(L, to_luastring(harness)) !== lua.LUA_OK) { console.error(lua.lua_tojsstring(L, -1)); process.exit(1); }
lua.lua_pushstring(L, to_luastring(fs.readFileSync(process.argv[2], 'utf8')));
lua.lua_pushstring(L, to_luastring(fs.readFileSync(process.argv[3], 'utf8')));
lua.lua_pushstring(L, to_luastring(fs.readFileSync(process.argv[4], 'utf8')));
lua.lua_pushstring(L, to_luastring(fs.readFileSync(process.argv[5], 'utf8')));
if (lua.lua_pcall(L, 4, 0, 0) !== lua.LUA_OK) { console.error('LUA ERROR:', lua.lua_tojsstring(L, -1)); process.exit(1); }

