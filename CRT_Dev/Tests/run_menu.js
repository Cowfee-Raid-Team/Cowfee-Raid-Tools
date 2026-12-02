// The main window's side menu (CRT_Core/UI/Panel.lua): UI.MENU_GROUPS's four groups and their labels, each
// page under its group's header, the headers in both looks (Default: Blizzard's Settings-menu header art,
// a Modern theme's small muted label over each box), no header over a page, its highlight or the divider,
// the menu fitting the main window, and the scroll path when the groups don't fit.
// Usage: node run_menu.js <addon folder>
const fs = require('fs');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const L = lauxlib.luaL_newstate(); lualib.luaL_openlibs(L);
const harness = `
local coreSrc, themesSrc, panelSrc, scrollSrc, profilesSrc = ...
local fails, passes = 0, 0
local function check(ok, what) if ok then passes = passes + 1 else fails = fails + 1 print("FAIL " .. what) end end
-- prints ok for a part of the test when it added no failure
local sectionFails = 0
local function section(what) if fails == sectionFails then print("ok menu: " .. what) end sectionFails = fails end
local function mock(kind)
  local m = { kind = kind, shown = true, pts = {}, regions = {}, children = {}, scripts = {} }
  return setmetatable(m, { __index = function(t, k)
    if k == "CreateFontString" then return function(self, _, layer, font)
      local fsx = mock("FontString") rawset(fsx, "font", font) rawset(fsx, "text", "") table.insert(self.regions, fsx) return fsx end end
    if k == "CreateTexture" then return function(self, _, layer) local tx = mock("Texture") rawset(tx, "layer", layer) table.insert(self.regions, tx) return tx end end
    if k == "GetRegions" then return function(self) return table.unpack(self.regions) end end
    if k == "GetChildren" then return function(self) return table.unpack(self.children) end end
    if k == "GetObjectType" then return function(self) return self.kind end end
    if k == "SetScript" then return function(self, n, fn) self.scripts[n] = fn end end
    if k == "GetScript" then return function(self, n) return self.scripts[n] end end
    if k == "HookScript" then return function(self, n, fn) local old = self.scripts[n] self.scripts[n] = function(...) if old then old(...) end fn(...) end end end
    if k == "Show" then return function(self) self.shown = true end end
    if k == "Hide" then return function(self) self.shown = false end end
    if k == "SetShown" then return function(self, on) self.shown = on and true or false end end
    if k == "IsShown" then return function(self) return self.shown end end
    if k == "SetSize" then return function(self, w, h) rawset(self, "w", w) rawset(self, "h", h) end end
    if k == "SetWidth" then return function(self, w) rawset(self, "w", w) end end
    if k == "SetHeight" then return function(self, h) rawset(self, "h", h) end end
    if k == "SetPoint" then return function(self, ...) table.insert(self.pts, { ... }) end end
    if k == "ClearAllPoints" then return function(self) self.pts = {} end end
    if k == "SetText" then return function(self, s) rawset(self, "text", s) end end
    if k == "GetText" then return function(self) return rawget(self, "text") end end
    if k == "GetStringWidth" then return function(self) return #(rawget(self, "text") or "") * 8 end end
    if k == "GetFont" then return function() return "f", 14, "" end end
    -- a string's height is its font object's size (CreateFontString's or SetFontObject's) per line, so it follows the
    -- text size; with a width set it wraps like the game: a glyph is about 0.55 of the size wide, a string wider than
    -- its width takes more lines (up to SetMaxLines), and one with SetWordWrap(false) stays on one line
    if k == "GetStringHeight" then return function(self)
      local fo = rawget(self, "font") if type(fo) == "string" then fo = _G[fo] end
      if not (type(fo) == "table" and fo.GetFont) then return nil end
      local _, size = fo:GetFont()
      local lines, w = 1, rawget(self, "w")
      if w and w > 0 and rawget(self, "wrap") ~= false then
        lines = math.max(1, math.ceil(#(rawget(self, "text") or "") * size * 0.55 / w))
        lines = math.min(lines, rawget(self, "maxLines") or lines)
      end
      return size * lines end end
    if k == "SetTexture" then return function(self, t) rawset(self, "texture", t) end end
    if k == "SetWordWrap" then return function(self, on) rawset(self, "wrap", on) end end
    if k == "SetMaxLines" then return function(self, n) rawset(self, "maxLines", n) end end
    if k == "SetColorTexture" then return function(self, r, g, b, a) rawset(self, "color", { r, g, b, a }) end end
    if k == "SetTextColor" then return function(self, r, g, b) rawset(self, "textColor", { r, g, b }) end end
    if k == "SetFontObject" then return function(self, o) rawset(self, "font", o) end end
    if k == "SetAtlas" then return function(self, a) rawset(self, "atlas", a) end end
    if k == "SetClipsChildren" then return function(self, on) rawset(self, "clips", on) end end
    if k == "EnableMouseWheel" then return function(self, on) rawset(self, "wheel", on) end end
    if k == "SetScrollChild" then return function(self, c) rawset(self, "child", c) end end
    if k == "IsMouseEnabled" then return function() return true end end
    if k == "GetFrameLevel" then return function() return 1 end end
    return function() end end })
end
function CreateFrame(kind, name, parent, template)
  local f = mock(kind) rawset(f, "parent", parent) rawset(f, "template", template)
  if parent and rawget(parent, "children") then table.insert(parent.children, f) end
  if template == "BasicFrameTemplateWithInset" then f:CreateTexture() rawset(f, "CloseButton", mock("Button")) end
  -- UIPanelScrollFrameTemplate's bar and its parts, as UI:SkinScrollBar finds them
  if template == "UIPanelScrollFrameTemplate" then
    local bar = mock("Slider")
    rawset(bar, "ThumbTexture", mock("Texture")) rawset(bar, "ScrollUpButton", mock("Button")) rawset(bar, "ScrollDownButton", mock("Button"))
    rawset(f, "ScrollBar", bar)
  end
  return f
end
function hooksecurefunc(t, name, hook) local old = t[name] rawset(t, name, function(...) old(...) hook(...) end) end
CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
date, time = os.date, os.time
UIParent = mock("UIParent") UISpecialFrames = {}
function tinsert(t, v) table.insert(t, v) end
format = string.format
InCombatLockdown = function() return false end
GetTime = function() return 0 end
C_AddOns = {}
local function fontObject(path, size, flags)
  local o = { path = path, size = size, flags = flags, color = { 1, 1, 1 } }
  function o:CopyFontObject(src) self.path, self.size, self.flags = src.path, src.size, src.flags end
  function o:GetFont() return self.path, self.size, self.flags end
  function o:SetFont(p, s, f) self.path, self.size, self.flags = p, s, f end
  function o:GetTextColor() return self.color[1], self.color[2], self.color[3] end
  function o:SetTextColor(r, g, b) self.color = { r, g, b } end
  return o
end
GameFontNormal = fontObject("Fonts/FRIZQT__.TTF", 12, "") GameFontHighlight = GameFontNormal GameFontDisable = GameFontNormal
GameFontHighlightSmall = fontObject("Fonts/FRIZQT__.TTF", 10, "") GameFontDisableSmall = GameFontHighlightSmall
GameFontNormalLarge = fontObject("Fonts/FRIZQT__.TTF", 16, "")
GameFontNormalSmall = fontObject("Fonts/FRIZQT__.TTF", 10, "") ChatFontNormal = fontObject("Fonts/ARIALN.TTF", 14, "")
LibStub = { GetLibrary = function() end }
function CreateFont(name) local o = fontObject() _G[name] = o return o end
local CRT = {}
local frames = {}
local rawCreate = CreateFrame
CreateFrame = function(...) local f = rawCreate(...) frames[#frames + 1] = f return f end
assert(load(coreSrc, "CRT_Core/Core.lua"))("CowfeeRaidTools", CRT)
assert(load(themesSrc, "CRT_Core/Themes.lua"))("CowfeeRaidTools", CRT)
assert(load(profilesSrc, "CRT_Core/Profiles.lua"))("CowfeeRaidTools", CRT)
CRTDB = {}
for _, f in ipairs(frames) do if f.scripts.OnEvent then f.scripts.OnEvent(f, "ADDON_LOADED", "CowfeeRaidTools") end end
CRT.db.ui.theme, CRT.db.ui.modern = "blizzard", false
CRT:UseTheme("blizzard")
assert(load(panelSrc, "CRT_Core/UI/Panel.lua"))("CowfeeRaidTools", CRT)
assert(load(scrollSrc, "CRT_Core/UI/ScrollBar.lua"))("CowfeeRaidTools", CRT)
local UI = CRT.UI

-- 1. The groups and their labels, in order.
local want = {
  -- Start here first: the home page (job 20261124-ux-welcome)
  { "General", "start", "settings", "qol" },
  { "Bosses", "timeline", "notes", "pace" },
  { "Raid Admin", "readycheck", "groups", "gearcheck", "late" },
  -- the optional modules first (Alex, 2026-11-11): interrupts only while Enable Interrupts is on; Modules was renamed
  -- Extras, as only Interrupts has a switch (job 20261124-ux-welcome)
  { "Extras", "interrupts", "lootmaster", "loot", "requests", "seasonstats", "tattle" },
}
check(#UI.MENU_GROUPS == #want, "four menu groups, got " .. #UI.MENU_GROUPS)
for i, w in ipairs(want) do
  local g = UI.MENU_GROUPS[i] or {}
  check(g.label == w[1], "group " .. i .. " is labelled " .. w[1] .. ", got " .. tostring(g.label))
  local keys = table.concat(g, " ")
  check(keys == table.concat(w, " ", 2), w[1] .. " holds " .. table.concat(w, " ", 2) .. ", got " .. keys)
end

section("the four groups, their labels and pages in order")
-- Every page, registered out of the menu's order (as the .toc loads them), plus the Development page,
-- hidden until /crt dev; it joins the last group.
local titles = { start = "Start here", settings = "General Settings", qol = "Quality of Life", readycheck = "Ready Check", groups = "Raid Groups",
  gearcheck = "Gear Checker", loot = "Loot History", timeline = "Timeline", notes = "Raid Notes", pace = "Pace",
  lootmaster = "Loot Master", requests = "Requests", seasonstats = "Season Stats", late = "Late Tracker", tattle = "Tattlebot", dev = "Development" }
for _, key in ipairs({ "settings", "start", "groups", "readycheck", "notes", "late", "tattle", "timeline", "pace", "gearcheck", "loot", "lootmaster", "requests", "seasonstats", "qol", "dev" }) do
  UI:RegisterPage(key, titles[key], function() end)
end
UI:SetPageHidden("dev", true)
local f = UI:Create()
local menu = f.menu
check(menu and menu.inner and menu.scroll, "the menu has its scroll frame and the frame it scrolls")
check(menu.scroll.ScrollBar.crtScroll ~= nil, "the menu's scroll bar goes through UI:SkinScrollBar")
check(menu.scroll.child == menu.inner, "the scroll frame scrolls menu.inner")

local W = UI.PAGE_W and (1200 - 8 - 8 - 8 - UI.PAGE_W) -- the menu's width
-- the height the groups have: the page height under the brand header (job 20261201-brand-header)
local function room() return UI.PAGE_H - (rawget(menu, "brandHeight") or 0) end
local function pointOf(frame) return frame.pts[1] or {} end
-- the y of a frame's TOPLEFT on menu.inner
local function topOf(frame) local p = pointOf(frame) return p[2] == menu.inner and p[5] or nil end

-- Checks one look: every group's header present with its label, its pages under it in order, and nothing
-- overlapping. Returns the layout.
local function checkLook(name, modern)
  local lay = menu.layout
  check(lay ~= nil, name .. ": UI:LayoutMenu keeps its layout")
  if not lay then return end
  local groups = UI.MenuGroups()
  check(#lay.headers == #groups, name .. ": one header per group shown")
  local pageAt = {}
  for _, p in ipairs(lay.pages) do pageAt[p.key] = p end
  local row = lay.row
  for i, item in ipairs(lay.headers) do
    local h = menu.headers[i]
    check(h and h.shown, name .. ": header " .. i .. " shows")
    check(h and h.label.text == item.label and item.label == groups[i].label, name .. ": header " .. i .. " reads " .. tostring(groups[i].label))
    check(h and topOf(h) == item.y and h.h == item.h and h.w == lay.width, name .. ": header " .. i .. " sits where the layout puts it")
    check(h and h.bar and h.bar.clips == true and h.bar.h == item.bar, name .. ": header " .. i .. " clips its art to its bar")
    check(h and item.h == item.bar + 2 * item.inset, name .. ": header " .. i .. " is its bar plus the border on both sides")
    local bottom = item.y - item.h
    local nextTop = lay.headers[i + 1] and lay.headers[i + 1].y or -math.huge
    for n, key in ipairs(groups[i].keys) do
      local p = pageAt[key]
      local b = UI.pages[key].button
      check(p ~= nil, name .. ": " .. key .. " is placed")
      if p then
        check(p.y <= bottom, name .. ": " .. key .. " is under its header, not over it (page top " .. p.y .. ", header bottom " .. bottom .. ")")
        check(p.y - row >= nextTop, name .. ": " .. key .. " ends above the next header")
        check(topOf(b) == p.y, name .. ": " .. key .. "'s button is at its place")
        check(b.h == lay.row, name .. ": " .. key .. "'s button is the look's row high")
        if n == 1 then check(p.y < bottom or (modern and p.y <= bottom), name .. ": " .. key .. " starts below the header, clear of its highlight") end
        local prev = groups[i].keys[n - 1]
        if prev then check(pageAt[prev] and pageAt[prev].y - row >= p.y, name .. ": " .. key .. " is below " .. prev .. " without overlapping") end
      end
    end
  end
  -- nothing reaches past the menu's right edge into the divider's gap
  check(lay.width <= W, name .. ": the headers are no wider than the menu (" .. lay.width .. " of " .. W .. ")")
  for _, p in ipairs(lay.pages) do check(p.left >= 0 and p.right >= 0, name .. ": " .. p.key .. " stays inside the menu") end
  return lay
end

-- 2. Default: Blizzard: the game's Settings-menu header bars.
UI:ApplyStyle()
local lay = checkLook("Classic", false)
if lay then
  local atlases = {}
  for i, item in ipairs(lay.headers) do
    local h = menu.headers[i]
    atlases[#atlases + 1] = h.art.atlas
    check(h.art.shown, "Classic: header " .. i .. " shows its art")
    check(h.label.font == "CRTFontLarge", "Classic: header " .. i .. " label one step bigger than the highlight font")
    local tc = h.label.textColor
    check(tc and tc[1] == 1 and tc[2] == 1 and tc[3] == 1, "Classic: header " .. i .. " label stays white")
    -- a bevel round the bar, 3 px: lit steel top and left, shaded steel bottom and right, a 1 px black outline outside
    local L = UI.MENU_LAYOUT.classic
    local fr, ol, lt, dk = L.frame, L.outline, CRT.PALETTE.steelLight, CRT.PALETTE.steelDark
    check(fr == 3 and ol == 1 and item.inset == fr + ol, "Classic: the bevel is 3 px with a 1 px outline, outside the bar")
    local function isColor(e, c) return e.color and math.abs(e.color[1] - c[1]) < 1e-6 and math.abs(e.color[2] - c[2]) < 1e-6 and math.abs(e.color[3] - c[3]) < 1e-6 end
    check(h.outline and #h.outline == 4 and h.bevel and #h.bevel == 4, "Classic: header " .. i .. " has an outline and a bevel of four edges")
    for n, e in ipairs(h.outline or {}) do
      check(e.shown and e.layer == "OVERLAY" and isColor(e, { 0, 0, 0 }), "Classic: header " .. i .. " outline " .. n .. " is black over the art")
      check((e.h == ol) ~= (e.w == ol), "Classic: header " .. i .. " outline " .. n .. " is 1 px thick")
    end
    local names = { "top", "left", "bottom", "right" }
    for n, e in ipairs(h.bevel or {}) do
      check(e.shown and e.layer == "OVERLAY", "Classic: header " .. i .. " bevel " .. names[n] .. " shows over the art")
      check(isColor(e, n <= 2 and lt or dk), "Classic: header " .. i .. " bevel " .. names[n] .. (n <= 2 and " is lit steel" or " is shaded steel"))
      check((e.h == fr) ~= (e.w == fr), "Classic: header " .. i .. " bevel " .. names[n] .. " is 3 px thick")
    end
    check(h.corners and #h.corners == 2 and h.corners[1].shown and h.corners[2].shown and h.corners[1].w == fr and h.corners[1].h == fr, "Classic: header " .. i .. " has its two mitred corners")
    for n, e in ipairs(h.corners or {}) do
      local c = e.color
      check(c and math.abs(c[1] - (lt[1] + dk[1]) / 2) < 1e-6 and math.abs(c[3] - (lt[3] + dk[3]) / 2) < 1e-6, "Classic: header " .. i .. " corner " .. n .. " is the mean of the steels")
    end
    check(h.bar.pts[1][1] == "TOPLEFT" and h.bar.pts[1][4] == item.inset and h.bar.pts[1][5] == -item.inset and h.bar.w == lay.width - 2 * item.inset, "Classic: header " .. i .. "'s bar sits inside the border")
    check(L.labelX > 0 and pointOf(h.label)[2] == h.bar, "Classic: the label sits on the bar, clear of the border")
    -- the art is the whole atlas scaled to the bar's width; the bar is the art's top 32 px
    local a = L.art
    local barW = lay.width - 2 * item.inset
    check(math.abs(h.art.w - barW) < 0.01 and math.abs(h.art.h - barW * a.h / a.w) < 0.01, "Classic: header " .. i .. " art keeps the atlas's shape")
    check(math.abs(item.bar - lay.width * a.bar / a.w) <= 0.5, "Classic: header " .. i .. " bar is the art's bar high, " .. item.bar)
    for _, k in ipairs({ "heading" }) do
      for _, e in ipairs(h.bevel) do check(not isColor(e, CRT.PALETTE[k]), "Classic: header " .. i .. " has no gold edge") end
    end
  end
  check(table.concat(atlases, " ") == "Options_CategoryHeader_1 Options_CategoryHeader_2 Options_CategoryHeader_3 Options_CategoryHeader_1",
    "Classic: the headers take the game's three header atlases in turn: " .. table.concat(atlases, " "))
  for _, bg in ipairs(menu.blocks) do check(not bg.shown, "Classic: no Modern boxes") end
  local b = UI.pages.settings.button
  check(pointOf(b.text)[1] == "LEFT", "Classic: page labels stay on the left")
  -- under the brand header, in the window made taller for it (job 20261201-brand-header), at the default text size
  check(not lay.scroll and lay.height <= room(), "Classic: the menu fits under the brand header without scrolling (" .. lay.height .. " of " .. room() .. ")")
end
section("Default: Blizzard: Settings-menu header bars, pages under them, no overlap, fits")
-- with the Development page shown too
UI:SetPageHidden("dev", false)
lay = checkLook("Classic with Development", false)
if lay then
  check(lay.pages[#lay.pages].key == "dev", "Development joins the last group")
  -- with Season Stats, Development no longer fits Classic's taller header bars: the menu scrolls (accepted by Alex,
  -- 2026-10-23, job 20261023-season-stats; only a developer build shows Development)
  check((lay.scroll or false) == (lay.height > room()), "Classic with Development scrolls only when it doesn't fit (" .. lay.height .. " of " .. room() .. ")")
  check(menu.scroll.wheel == lay.scroll and menu.inner.h == lay.height, "Classic with Development: the wheel follows, the inner frame is the groups' height")
end

section("Development joins the last group, scrolling if it doesn't fit")
-- the players' menu, without Development, must fit every look under the brand header at the default text size
UI:SetPageHidden("dev", true)
lay = menu.layout
check(lay and not lay.scroll and lay.height <= room() and menu.scroll.wheel == false, "Classic without Development fits (" .. tostring(lay and lay.height) .. " of " .. room() .. ")")
-- 3. Each Modern theme: a small label in the muted colour over each group's box.
for _, theme in ipairs({ "midnight", "nitro", "cowfee" }) do
  UI:SetTheme(theme)
  lay = checkLook(theme, true)
  if lay then
    check(#lay.boxes == #lay.headers, theme .. ": one box per group")
    for i, item in ipairs(lay.headers) do
      local h, box, bg = menu.headers[i], lay.boxes[i], menu.blocks[i]
      check(not h.art.shown, theme .. ": header " .. i .. " has no art")
      check(item.inset == 0 and item.bar == item.h, theme .. ": header " .. i .. " has no border room")
      for _, list in ipairs({ h.outline, h.bevel, h.corners }) do
        for n, e in ipairs(list) do check(not e.shown, theme .. ": header " .. i .. " border piece " .. n .. " hidden") end
      end
      check(h.label.font == "CRTFontSmall", theme .. ": header " .. i .. " label in the small font")
      local c, m = h.label.textColor, CRT.PALETTE.muted
      check(c and math.abs(c[1] - m[1]) < 0.003 and math.abs(c[2] - m[2]) < 0.003 and math.abs(c[3] - m[3]) < 0.003, theme .. ": header " .. i .. " label in the muted colour")
      check(box and box.y == item.y - item.h, theme .. ": header " .. i .. " sits right above its box")
      check(bg and bg.shown and topOf(bg) == box.y and bg.h == box.h, theme .. ": box " .. i .. " drawn where the layout puts it")
      local keys, at = UI.MenuGroups()[i].keys, {}
      for _, p in ipairs(lay.pages) do at[p.key] = p end
      local first, last = at[keys[1]], at[keys[#keys]]
      local pad = UI.MENU_LAYOUT.modern.pad
      check(first and box.y - first.y == pad, theme .. ": box " .. i .. " has pad above its first page")
      check(last and (last.y - lay.row) - (box.y - box.h) == pad, theme .. ": box " .. i .. " has the same pad below its last page")
    end
    check(not lay.scroll and lay.height <= room(), theme .. ": the menu fits under the brand header without scrolling (" .. lay.height .. " of " .. room() .. ")")
    check(pointOf(UI.pages.settings.button.text)[1] == "CENTER", theme .. ": page labels centred in their box")
    -- with Development shown it may scroll (a developer build only)
    UI:SetPageHidden("dev", false)
    local dev = checkLook(theme .. " with Development", true)
    check(dev and (dev.scroll or false) == (dev.height > room()) and menu.scroll.wheel == (dev.scroll or false), theme .. " with Development scrolls only when it doesn't fit")
    UI:SetPageHidden("dev", true)
  end
end
UI:SetTheme("blizzard")
check(menu.headers[1].art.shown and not menu.blocks[1].shown, "back to Default: Blizzard: header art again, no boxes")

section("each Modern theme: a muted small label over each box, fits")
-- 4. The scroll path: groups taller than the menu scroll, inside the menu, with the theme's bar.
do
  local groups = UI.MenuGroups()
  for _, modern in ipairs({ false, true }) do
    local name = modern and "Modern" or "Classic"
    local short = UI.MenuLayout(groups, modern, W, 300)
    check(short.scroll == true, name .. ": a 300 px menu scrolls")
    check(short.width == W - 10, name .. ": scrolling leaves room for the thin bar and its 2 px gap (" .. short.width .. ")")
    for _, p in ipairs(short.pages) do
      check(short.width - p.left - p.right >= W - 14, name .. ": a scrolling menu's " .. p.key .. " button is at least MENU_W - 14 wide (" .. (short.width - p.left - p.right) .. ")")
    end
    local tall = UI.MenuLayout(groups, modern, W, UI.PAGE_H)
    check(not tall.scroll and tall.width == W, name .. ": the full-height menu doesn't scroll")
    for i = 2, #short.pages do check(short.pages[i - 1].y - short.row >= short.pages[i].y, name .. ": scrolling pages don't overlap") end
  end
  -- many pages: the real menu scrolls
  local extra = {}
  for i = 1, 6 do extra[i] = "extra" .. i UI:RegisterPage(extra[i], "Extra " .. i, function() end) end
  -- a page registered after the window was made gets its button the way UI:Create makes them
  for _, key in ipairs(extra) do
    local b = CreateFrame("Button", nil, menu.inner)
    rawset(b, "sel", b:CreateTexture()) rawset(b, "bar", b:CreateTexture()) rawset(b, "text", b:CreateFontString())
    UI.pages[key].button = b
  end
  for _, theme in ipairs({ "blizzard", "cowfee" }) do
    UI:SetTheme(theme)
    lay = menu.layout
    check(lay.scroll == true and lay.height > room(), theme .. ": too many pages make the menu scroll")
    local p = menu.scroll.pts[2] or {}
    check(p[1] == "BOTTOMRIGHT" and p[2] == -10, theme .. ": the scroll frame leaves the thin bar's room inside the menu")
    local bar = menu.scroll.ScrollBar
    local at = bar.pts[1] or {}
    check(at[1] == "TOPLEFT" and at[2] == menu.scroll and at[3] == "TOPRIGHT" and at[4] == 2, theme .. ": the bar sits 2 px right of the menu's rows")
    check(UI.MENU_LAYOUT.modern.buttonRight == 3 and UI.MENU_LAYOUT.modern.boxRight == 2 and UI.MENU_LAYOUT.modern.buttonLeft == 1 and UI.MENU_LAYOUT.classic.textX == 8, theme .. ": the padding is thinned")
    check(menu.scroll.wheel == true, theme .. ": the wheel scrolls the menu")
    check(menu.inner.w == lay.width and menu.inner.h == lay.height, theme .. ": the scrolled frame is the groups' size")
    checkLook(theme .. " scrolling", theme ~= "blizzard")
  end
  for _, key in ipairs(extra) do UI:SetPageHidden(key, true) end
  lay = menu.layout
  check(not lay.scroll and menu.scroll.wheel == false, "hiding them again stops the scrolling and frees the wheel")
  local p = menu.scroll.pts[2] or {}
  check(p[1] == "BOTTOMRIGHT" and p[2] == 0, "the scroll frame fills the menu again")
end

section("the scroll path: too many pages scroll inside the menu with the theme's bar")
-- 5. The brand header (job 20261201-brand-header): the cup icon, "Cowfee" in the heading colour over "Raid Tools" in the
-- text colour, the version under them in the muted colour, a divider under it all; a click opens Start here; the groups
-- start under it at every text size and in every theme.
do
  local b = rawget(menu, "brand")
  check(b ~= nil and b.kind == "Button" and b.parent == menu, "the brand header is a button on the menu, so minimizing hides it with the menu")
  if b then
    local function near(c, key) local p = CRT.PALETTE[key] return c and math.abs(c[1] - p[1]) < 0.003 and math.abs(c[2] - p[2]) < 0.003 and math.abs(c[3] - p[3]) < 0.003 end
    local function topY(r) local p = r.pts[1] or {} return p[2] == b and p[5] or nil end
    local function checkBrand(name, modern)
      local L = (modern and UI.MENU_LAYOUT.modern or UI.MENU_LAYOUT.classic).brand
      check(L ~= nil, name .. ": MENU_LAYOUT holds the brand header's numbers")
      if not L then return end
      check(b.icon and b.icon.shown and b.icon.texture and b.icon.texture:sub(-#"CRT_Media\\\\Media\\\\Icon") == "CRT_Media\\\\Media\\\\Icon", name .. ": the header shows the addon's icon (" .. tostring(b.icon and b.icon.texture) .. ")")
      check(b.icon and b.icon.w == L.icon and b.icon.h == L.icon, name .. ": the icon is " .. L.icon .. " px")
      check(b.name and b.name.text == "Cowfee" and b.name.font == "CRTFontNormal" and near(b.name.textColor, "heading"), name .. ": \\"Cowfee\\" in the heading colour")
      check(b.sub and b.sub.text == "Raid Tools" and b.sub.font == "CRTFontNormal" and near(b.sub.textColor, "text"), name .. ": \\"Raid Tools\\" in the text colour")
      check(b.version and b.version.text == UI.VersionText() and b.version.font == "CRTFontDisableTiny" and near(b.version.textColor, "muted"), name .. ": the version in the muted colour, in the fine-print font")
      check(UI.frame == nil or rawget(UI.frame, "version") == nil, name .. ": the title bar carries no version text")
      check(b.version and b.version.wrap == false and b.version.maxLines == 1, name .. ": the version line stays one line and truncates")
      -- the text column right of the icon, inside the menu
      local textX = L.left + L.icon + L.iconGap
      local textW = W - textX
      for _, fs in ipairs({ b.name, b.sub, b.version }) do
        local p = fs and fs.pts[1] or {}
        check(p[1] == "TOPLEFT" and p[4] == textX and fs.w == textW, name .. ": " .. tostring(fs and fs.text) .. " sits in the column right of the icon, " .. textW .. " wide")
      end
      -- top to bottom: the lines don't overlap, and the divider is under the icon and the last line
      local function bottom(fs) return topY(fs) - fs:GetStringHeight() end
      check(topY(b.sub) <= bottom(b.name) and topY(b.version) <= bottom(b.sub), name .. ": the three lines don't overlap")
      local lineY = topY(b.line)
      check(b.line and b.line.shown and b.line.h == L.line and lineY ~= nil, name .. ": a divider line under the header")
      check(lineY and lineY <= bottom(b.version) - L.below and lineY <= topY(b.icon) - L.icon - L.below, name .. ": the divider is under the text and the icon")
      check(rawget(menu, "brandHeight") == -lineY + L.line + L.after, name .. ": the header's height ends " .. L.after .. " px under the divider")
      if modern then
        check(near(b.line.color, "border"), name .. ": the divider in the border colour")
      else
        local c = b.line.color
        check(c and math.abs(c[1] - 0.45) < 1e-6 and math.abs(c[2] - 0.33) < 1e-6 and math.abs(c[3] - 0.12) < 1e-6, name .. ": the divider in the Classic trim colour, like the menu's own divider")
      end
      check(b.h == -lineY and b.w == W, name .. ": the click area is the header down to its divider, the menu's width")
      -- the groups start under the header
      local sp = menu.scroll.pts[1] or {}
      check(sp[1] == "TOPLEFT" and sp[2] == 0 and sp[3] == -rawget(menu, "brandHeight"), name .. ": the menu's rows start under the header (scroll top " .. tostring(sp[3]) .. ")")
      local lay = menu.layout
      check(lay and (lay.scroll or false) == (lay.height > room()), name .. ": the groups fit under the header or scroll there")
    end
    local function atSize(size)
      CRT.db.ui.fontSize = size
      CRT:ApplyFonts()
      for _, fn in ipairs(UI.fontListeners) do fn() end
      return rawget(menu, "brandHeight")
    end
    UI:SetTheme("blizzard")
    local h12 = atSize(12)
    checkBrand("Classic at 12 pt", false)
    local h22 = atSize(22)
    checkBrand("Classic at 22 pt", false)
    check(h22 > h12, "the header grows with the text size (" .. tostring(h12) .. " at 12 pt, " .. tostring(h22) .. " at 22 pt)")
    -- at 22 pt "Raid Tools" is wider than its column: it wraps to a second line, and the header grows by that line
    local _, size22 = CRTFontNormal:GetFont()
    check(b.sub:GetStringHeight() == 2 * size22 and b.name:GetStringHeight() == size22, "at 22 pt \\"Raid Tools\\" wraps to two lines, \\"Cowfee\\" stays on one")
    local L = UI.MENU_LAYOUT.classic.brand
    local _, small22 = CRTFontDisableTiny:GetFont()
    check(h22 == math.ceil(L.top + 3 * size22 + small22 + 2 * L.lineGap + L.below) + L.line + L.after, "at 22 pt the header holds the wrapped line (" .. h22 .. " px)")
    for _, theme in ipairs({ "midnight", "nitro", "cowfee" }) do
      UI:SetTheme(theme)
      atSize(12)
      checkBrand(theme .. " at 12 pt", true)
      atSize(22)
      checkBrand(theme .. " at 22 pt", true)
    end
    UI:SetTheme("blizzard")
    checkBrand("back to Default: Blizzard", false)
    atSize(CRT.BODY_SIZE)
    local dl = menu.layout
    -- the window grew by the header's default height (Alex: "Make the window taller"), so at the default text size the
    -- players' menu fits under it in every look; only a larger text size, which grows the header, may scroll
    check(f.h == 652 and UI.PAGE_H == 612, "the main window is 652 high, its page area 612 (" .. tostring(f.h) .. ", " .. UI.PAGE_H .. ")")
    check(rawget(menu, "brandHeight") <= 652 - 600, "the header at the default text size fits in the 52 px the window grew (" .. rawget(menu, "brandHeight") .. ")")
    for _, theme in ipairs({ "blizzard", "midnight", "nitro", "cowfee" }) do
      UI:SetTheme(theme)
      local tl = menu.layout
      check(not tl.scroll and tl.height <= room() and menu.scroll.wheel == false, theme .. " at the default text size: the players' menu fits under the header (" .. tl.height .. " of " .. room() .. ")")
    end
    UI:SetTheme("blizzard")
    dl = menu.layout
    print(string.format("menu: the brand header is %d px at the default text size (%d at 12 pt, %d at 22 pt); the players' groups take %d of %d px under it%s",
      rawget(menu, "brandHeight"), h12, h22, dl.height, room(), dl.scroll and ", so they scroll" or ""))
    -- a click opens Start here
    UI:SelectPage("timeline")
    check(CRT.db.lastPage == "timeline", "Timeline opens first")
    check(type(b.scripts.OnClick) == "function", "the header has a click")
    if b.scripts.OnClick then b.scripts.OnClick(b) end
    check(CRT.db.lastPage == UI.HOME_PAGE and UI.HOME_PAGE == "start", "a click on the header opens Start here")
    -- minimized: the menu hides, and the header with it
    UI:SetMinimized(true)
    check(not menu.shown and f.h == 26, "minimized: the window is its title bar, the menu and its header hide")
    UI:SetMinimized(false)
    check(menu.shown and f.h == 652, "restored: the window is 652 high again, the menu and its header show")
  end
end
section("the brand header: icon, name, version, divider; opens Start here; fits at 12 and 22 pt in every theme")
-- The title bar's version text: the internal build number only in a developer copy (CRT.BUILD)
local savedVersion, savedBuild = CRT.version, CRT.BUILD
CRT.version, CRT.BUILD = "1.1.2", nil
check(UI.VersionText() == "v1.1.2", "the version text without a build number")
CRT.BUILD = 4
check(UI.VersionText() == "v1.1.2 b04", "the version text with build 4 reads b04")
CRT.BUILD = 104
check(UI.VersionText() == "v1.1.2 b104", "a build over 99 shows all its digits")
CRT.version, CRT.BUILD = savedVersion, savedBuild
print(passes .. " passed")
if fails > 0 then print(fails .. " failed") end
MENU_FAILS = fails
`;
if (lauxlib.luaL_loadstring(L, to_luastring(harness)) !== lua.LUA_OK) { console.error(lua.lua_tojsstring(L, -1)); process.exit(1); }
const d = process.argv[2];
for (const p of ['CRT_Core/Core.lua', 'CRT_Core/Themes.lua', 'CRT_Core/UI/Panel.lua', 'CRT_Core/UI/ScrollBar.lua', 'CRT_Core/Profiles.lua']) lua.lua_pushstring(L, to_luastring(fs.readFileSync(d + '/' + p, 'utf8')));
if (lua.lua_pcall(L, 5, 0, 0) !== lua.LUA_OK) { console.error('LUA ERROR:', lua.lua_tojsstring(L, -1)); process.exit(1); }
lua.lua_getglobal(L, to_luastring('MENU_FAILS'));
process.exit(lua.lua_tonumber(L, -1) > 0 ? 1 : 0);
