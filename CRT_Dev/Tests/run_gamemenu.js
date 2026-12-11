// The game menu button (CRT_Core/UI/GameMenu.lua): a "Cowfee Raid Tools" button in the game's Escape menu, in its own
// section right under Shop (under Options with no Shop), made once by CRT as a child of the menu and never taken from the
// menu's own button pool. A stand-in GameMenuFrame rebuilds its pooled buttons on every InitButtons the way Blizzard's does
// (Gethe/wow-ui-source live: Blizzard_GameMenu/Shared/GameMenuFrame.lua, Blizzard_SharedXML/Shared/Frame/
// MainMenuFrameTemplates.lua), and a stand-in layout picks and sorts the menu's children the way BaseLayoutMixin does
// (Blizzard_SharedXML/LayoutFrame.lua: shown, a layoutIndex, not ignoreInLayout, sorted by layoutIndex, a duplicate index is
// an error). Checks: the place with and without Shop and with the event button, every other button's order and section gaps
// kept, opening many times adds nothing, the click hides the menu and opens CRT, the hidden setting leaves Blizzard's layout
// as it is, and a client without the menu or its InitButtons loads without error.
// Usage: node run_gamemenu.js <addon folder>
const fs = require('fs');
const path = require('path');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);
const dir = process.argv[2];
const FILES = ['CRT_Core/Core.lua', 'CRT_Core/Themes.lua', 'CRT_Core/Profiles.lua', 'CRT_Core/UI/Panel.lua',
  'CRT_Core/UI/ScrollBar.lua', 'CRT_Core/UI/GameMenu.lua'];
const toc = fs.readFileSync(path.join(dir, 'CowfeeRaidTools.toc'), 'utf8');
const harness = `
local sources = { ... }
local NAMES = { ${FILES.map(f => JSON.stringify(f)).join(', ')} }
local TOC = ${JSON.stringify(toc)}
local say = print
local fails, passes = 0, 0
local function check(ok, what) if ok then passes = passes + 1 else fails = fails + 1 say("FAIL " .. what) end end
local sectionFails = 0
local function section(what) if fails == sectionFails then say("ok game menu: " .. what) end sectionFails = fails end
local unpack = unpack or table.unpack

-- Frames: every key reads as a no-op method unless written below, but the layout's plain fields, nil until set as on a
-- real frame.
local FIELDS = { layoutIndex = true, topPadding = true, ignoreInLayout = true, includeAsLayoutChildWhenHidden = true, buttons = true, buttonTemplate = true, blizzard = true, sectionSpacing = true, nextLayoutIndex = true }
local made = {}
local function mock(kind)
  local m = { kind = kind, shown = true, pts = {}, regions = {}, children = {}, scripts = {}, events = {} }
  made[#made + 1] = m
  return setmetatable(m, { __index = function(t, k)
    if FIELDS[k] then return nil end
    if k == "CreateFontString" then return function(self, _, layer, font)
      local fsx = mock("FontString") rawset(fsx, "font", font) rawset(fsx, "text", "") table.insert(self.regions, fsx) return fsx end end
    if k == "CreateTexture" then return function(self, _, layer) local tx = mock("Texture") rawset(tx, "layer", layer) table.insert(self.regions, tx) return tx end end
    if k == "SetTexture" then return function(self, p) rawset(self, "texture", p) end end
    if k == "GetFontString" then return function(self) local f = rawget(self, "fontString") if not f then f = mock("FontString") rawset(self, "fontString", f) end return f end end
    if k == "GetRegions" then return function(self) return unpack(self.regions) end end
    if k == "GetChildren" then return function(self) return unpack(self.children) end end
    if k == "GetParent" then return function(self) return rawget(self, "parent") end end
    if k == "GetObjectType" then return function(self) return self.kind end end
    if k == "SetScript" then return function(self, n, fn) self.scripts[n] = fn end end
    if k == "GetScript" then return function(self, n) return self.scripts[n] end end
    if k == "HookScript" then return function(self, n, fn) local old = self.scripts[n] self.scripts[n] = function(...) if old then old(...) end fn(...) end end end
    if k == "RegisterEvent" then return function(self, e) self.events[e] = true end end
    if k == "Show" then return function(self) self.shown = true end end
    if k == "Hide" then return function(self) self.shown = false end end
    if k == "SetShown" then return function(self, on) self.shown = on and true or false end end
    if k == "IsShown" then return function(self) return self.shown end end
    if k == "SetSize" then return function(self, w, h) rawset(self, "w", w) rawset(self, "h", h) end end
    if k == "SetWidth" then return function(self, w) rawset(self, "w", w) end end
    if k == "SetHeight" then return function(self, h) rawset(self, "h", h) end end
    if k == "GetWidth" then return function(self) return rawget(self, "w") or 0 end end
    if k == "SetPoint" then return function(self, ...) table.insert(self.pts, { ... }) end end
    if k == "ClearAllPoints" then return function(self) self.pts = {} end end
    if k == "SetText" then return function(self, s) rawset(self, "text", s) end end
    if k == "GetText" then return function(self) return rawget(self, "text") end end
    if k == "GetStringWidth" then return function(self) return #(rawget(self, "text") or "") * 7 end end
    if k == "GetFont" then return function() return "f", 12, "" end end
    if k == "SetFontObject" then return function(self, o) rawset(self, "font", o) end end
    if k == "SetColorTexture" then return function(self, r, g, b, a) rawset(self, "color", { r, g, b, a }) end end
    if k == "SetTextColor" then return function(self, r, g, b) rawset(self, "textColor", { r, g, b }) end end
    if k == "SetScrollChild" then return function(self, c) rawset(self, "child", c) end end
    if k == "IsMouseEnabled" then return function() return true end end
    if k == "GetFrameLevel" then return function() return 1 end end
    return function() end end })
end
local created = {} -- every CreateFrame call, with its parent and template
function CreateFrame(kind, name, parent, template)
  local f = mock(kind) rawset(f, "parent", parent) rawset(f, "template", template)
  created[#created + 1] = f
  if type(parent) == "table" and type(rawget(parent, "children")) == "table" then table.insert(parent.children, f) end
  if template == "BasicFrameTemplateWithInset" then f:CreateTexture() rawset(f, "CloseButton", mock("Button")) end
  if template == "UIPanelScrollFrameTemplate" then
    local bar = mock("Slider")
    rawset(bar, "ThumbTexture", mock("Texture")) rawset(bar, "ScrollUpButton", mock("Button")) rawset(bar, "ScrollDownButton", mock("Button"))
    rawset(f, "ScrollBar", bar)
  end
  if name then _G[name] = f end
  return f
end
function hooksecurefunc(t, name, hook) if type(t) == "string" then t, name, hook = _G, t, name end local old = t[name] rawset(t, name, function(...) local r = { old(...) } hook(...) return unpack(r) end) end
CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
date, time = os.date, os.time
UIParent = mock("UIParent") UISpecialFrames = {} SlashCmdList = {} Minimap = mock("Minimap")
function tinsert(t, v) table.insert(t, v) end
format = string.format
strtrim = function(s) return ((s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end
InCombatLockdown = function() return false end
GetTime = function() return 0 end
C_AddOns = { GetAddOnMetadata = function(_, field) if field == "Version" then return "1.4.9" end end }
C_Timer = { After = function() end }
local function fontObject(p, size, flags)
  local o = { path = p, size = size, flags = flags, color = { 1, 1, 1 } }
  function o:CopyFontObject(src) self.path, self.size, self.flags = src.path, src.size, src.flags end
  function o:GetFont() return self.path, self.size, self.flags end
  function o:SetFont(a, s, f) self.path, self.size, self.flags = a, s, f end
  function o:GetTextColor() return self.color[1], self.color[2], self.color[3] end
  function o:SetTextColor(r, g, b) self.color = { r, g, b } end
  return o
end
GameFontNormal = fontObject("Fonts/FRIZQT__.TTF", 12, "") GameFontHighlight = GameFontNormal GameFontDisable = GameFontNormal
GameFontHighlightSmall = fontObject("Fonts/FRIZQT__.TTF", 10, "") GameFontDisableSmall = GameFontHighlightSmall
GameFontNormalLarge = fontObject("Fonts/FRIZQT__.TTF", 16, "")
GameFontNormalSmall = fontObject("Fonts/FRIZQT__.TTF", 10, "") ChatFontNormal = fontObject("Fonts/ARIALN.TTF", 14, "")
LibStub = { GetLibrary = function() end }
function CreateFont(name) local o = fontObject("Fonts/FRIZQT__.TTF", 12, "") _G[name] = o return o end
GameTooltip = mock("GameTooltip")

-- The game's button texts (GlobalStrings), and the sound the menu's own buttons play
GAMEMENU_EXTERNALEVENT, GAMEMENU_OPTIONS, BLIZZARD_STORE = "Event", "Options", "Shop"
ADDONS, HUD_EDIT_MODE_MENU, GAMEMENU_SUPPORT, MACROS, LOG_OUT, EXIT_GAME, RETURN_TO_GAME = "AddOns", "Edit Mode", "Support", "Macros", "Log Out", "Exit Game", "Return to Game"
SOUNDKIT = { IG_MAINMENU_OPTION = 852 }
local sounds = {}
function PlaySound(id) sounds[#sounds + 1] = id end

-- A stand-in GameMenuFrame. Like MainMenuFrameMixin: a pool of buttons parented to the menu (released ones hidden, their
-- layoutIndex cleared), Reset, AddButton (the next layoutIndex, topPadding the pending section gap, then cleared),
-- AddSection (20). Like GameMenuFrameMixin: InitButtons starts self.buttons afresh and adds the buttons in Blizzard's
-- order; the close button (Return to Game) is not in self.buttons. menuSetup says which optional buttons show.
local menuSetup = { shop = true, event = false }
local function makeMenu()
  local menu = mock("Frame")
  rawset(menu, "buttonTemplate", "GameMenuFrameButtonTemplate")
  local pool = { all = {}, free = {} }
  rawset(menu, "testPool", pool) -- the stand-in's own name, so the lint never sees a CRT read of it
  rawset(menu, "dirty", 0)
  rawset(menu, "MarkDirty", function(self) rawset(self, "dirty", rawget(self, "dirty") + 1) end)
  rawset(menu, "Reset", function(self)
    pool.free = {}
    for _, b in ipairs(pool.all) do b:Hide() rawset(b, "layoutIndex", nil) pool.free[#pool.free + 1] = b end
    rawset(self, "sectionSpacing", nil) rawset(self, "nextLayoutIndex", 1)
  end)
  local function acquire(self)
    local b = table.remove(pool.free, 1)
    if not b then b = mock("Button") rawset(b, "parent", self) rawset(b, "blizzard", true) table.insert(self.children, b) table.insert(pool.all, b) end
    return b
  end
  rawset(menu, "AddButtonForTest", function(self, text, inList)
    local b = acquire(self)
    rawset(b, "layoutIndex", self.nextLayoutIndex) rawset(self, "nextLayoutIndex", self.nextLayoutIndex + 1)
    rawset(b, "topPadding", self.sectionSpacing) rawset(self, "sectionSpacing", nil)
    b:SetText(text) b:Show() self:MarkDirty()
    if inList then table.insert(self.buttons, b) end
    return b
  end)
  rawset(menu, "layoutRuns", 0)
  rawset(menu, "Layout", function(self) rawset(self, "layoutRuns", rawget(self, "layoutRuns") + 1) end)
  rawset(menu, "AddSection", function(self, gap) rawset(self, "sectionSpacing", gap or 20) end)
  rawset(menu, "InitButtons", function(self)
    rawset(self, "buttons", {})
    self:Reset()
    if menuSetup.event then self:AddButtonForTest(GAMEMENU_EXTERNALEVENT, true) self:AddSection() end
    self:AddButtonForTest(GAMEMENU_OPTIONS, true)
    if menuSetup.shop then self:AddButtonForTest(BLIZZARD_STORE, true) end
    self:AddSection()
    for _, t in ipairs({ ADDONS, HUD_EDIT_MODE_MENU, GAMEMENU_SUPPORT, MACROS }) do self:AddButtonForTest(t, true) end
    self:AddSection()
    self:AddButtonForTest(LOG_OUT, true) self:AddButtonForTest(EXIT_GAME, true)
    self:AddSection() self:AddButtonForTest(RETURN_TO_GAME, false)
    rawset(self, "dirtyByBlizzard", rawget(self, "dirty")) -- every AddButton marks the menu dirty; CRT's hook never should
    if menuSetup.after then menuSetup.after(self) end -- a test's change to what Blizzard built, before CRT's hook runs
  end)
  -- the menu's header and border are children kept out of the layout (MainMenuFrameTemplate's ignoreInLayout)
  local border = mock("Frame") rawset(border, "ignoreInLayout", true) rawset(border, "layoutIndex", 1) table.insert(menu.children, border)
  return menu
end

-- BaseLayoutMixin:GetLayoutChildren and LayoutIndexComparator, then what the vertical layout draws: each child's text,
-- with "| " before one that has a gap (topPadding) above it. dup is true when two children share a layoutIndex.
local function layout(menu)
  local kids, dup = {}, false
  for _, c in ipairs(menu.children) do
    if not rawget(c, "ignoreInLayout") and c:IsShown() and rawget(c, "layoutIndex") then kids[#kids + 1] = c end
  end
  table.sort(kids, function(a, b)
    if a.layoutIndex == b.layoutIndex and a ~= b then dup = true end
    return a.layoutIndex < b.layoutIndex
  end)
  local out = {}
  for _, c in ipairs(kids) do out[#out + 1] = ((rawget(c, "topPadding") or 0) > 0 and "| " or "") .. tostring(rawget(c, "text")):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
  return table.concat(out, ", "), dup, kids
end
-- what the menu shows with CRT's button left out: Blizzard's own layout
local function blizzardOnly(menu)
  local s = layout(menu)
  return (s:gsub(", | [^,]*Raid Tools", ""))
end

-- One login with the files above, with GameMenuFrame as given (a stand-in, a table without InitButtons, or nil)
local function boot(menu)
  made, created, sounds = {}, {}, {}
  GameMenuFrame = menu
  local CRT = {}
  CRTDB, CRTDBChar = nil, {}
  local errs = {}
  for i, src in ipairs(sources) do
    local fn, err = load(src, NAMES[i])
    assert(fn, err)
    local ok, e = pcall(fn, "CowfeeRaidTools", CRT)
    if not ok then errs[#errs + 1] = NAMES[i] .. ": " .. tostring(e) end
  end
  for _, f in ipairs(made) do if f.scripts.OnEvent and f.events.ADDON_LOADED then pcall(f.scripts.OnEvent, f, "ADDON_LOADED", "CowfeeRaidTools") end end
  if CRT.UseTheme then CRT.db.ui.theme, CRT.db.ui.modern = "blizzard", false CRT:UseTheme("blizzard") end
  for _, f in ipairs(made) do
    if f.scripts.OnEvent and f.events.PLAYER_LOGIN then
      local ok, e = pcall(f.scripts.OnEvent, f, "PLAYER_LOGIN")
      if not ok then errs[#errs + 1] = tostring(e) end
    end
  end
  return CRT, errs
end
local function crtButtons(menu)
  local n, b = 0, nil
  for _, c in ipairs(menu.children) do if rawget(c, "kind") == "Button" and not rawget(c, "blizzard") then n = n + 1 b = c end end
  return n, b
end

-- 1. The place: its own section under Shop, or under Options --------------------------------------------------------
check(TOC:find("CRT_Core\\\\UI\\\\Minimap.lua\\r?\\nCRT_Core\\\\UI\\\\GameMenu.lua") ~= nil, "GameMenu.lua has its .toc line, right after Minimap.lua")
local menu = makeMenu()
local CRT, errs = boot(menu)
check(#errs == 0, "loads and logs in without error: " .. table.concat(errs, " | "))
check(CRT.db.gameMenu and CRT.db.gameMenu.hide == false, "the setting's default is shown (CRTDB.gameMenu.hide false, Core.lua)")
menuSetup.shop, menuSetup.event = true, false
menu:InitButtons()
local shown, dup = layout(menu)
local WANT_SHOP = "Options, Shop, | Cowfee Raid Tools, | AddOns, Edit Mode, Support, Macros, | Log Out, Exit Game, | Return to Game"
check(shown == WANT_SHOP, "with Shop: right under it, a section of its own: " .. shown)
check(not dup, "no two buttons share a layoutIndex")
local n, b = crtButtons(menu)
check(n == 1 and b and not rawget(b, "blizzard"), "one CRT button, CRT's own, not a pooled one")
check(b and b.kind == "Button" and rawget(b, "parent") == menu and rawget(b, "template") == "GameMenuFrameButtonTemplate", "a Button on the menu, with the menu's button template")
check(rawget(menu, "dirty") == rawget(menu, "dirtyByBlizzard"), "CRT never calls the menu's MarkDirty (Blizzard's own buttons already did, and OnShow lays out after)")
menuSetup.shop = false
menu:InitButtons()
shown, dup = layout(menu)
check(shown == "Options, | Cowfee Raid Tools, | AddOns, Edit Mode, Support, Macros, | Log Out, Exit Game, | Return to Game", "no Shop: right under Options: " .. shown)
check(not dup, "no Shop: no shared layoutIndex")
menuSetup.shop, menuSetup.event = true, true
menu:InitButtons()
shown, dup = layout(menu)
check(shown == "Event, | Options, Shop, | Cowfee Raid Tools, | AddOns, Edit Mode, Support, Macros, | Log Out, Exit Game, | Return to Game", "with the event button too: still under Shop: " .. shown)
check(not dup, "event button: no shared layoutIndex")
section("its own section under Shop, under Options without Shop, the event button above both")

-- 1b. The label and the icon -------------------------------------------------------------------------------------------
menuSetup.shop, menuSetup.event = true, false
menu:InitButtons()
local _, ib = crtButtons(menu)
local hexNow = CRT.UI.Hex("accent")
check(ib and ib.text == "|cff" .. hexNow .. "Cowfee|r Raid Tools", "the label: Cowfee in the accent colour, Raid Tools uncoloured: " .. tostring(ib and ib.text))
CRT.PALETTE.accent = { 0.1, 0.2, 0.3 }
menu:InitButtons()
check(ib.text == "|cff" .. CRT.UI.Hex("accent") .. "Cowfee|r Raid Tools" and CRT.UI.Hex("accent") ~= hexNow, "after a theme switch the next open carries the new colour: " .. tostring(ib.text))
local fsb = ib:GetFontString()
local icon
for _, r in ipairs(ib.regions) do if r.kind == "Texture" then icon = r end end
check(icon and icon.layer == "ARTWORK" and icon.texture and icon.texture:match("Icon$") ~= nil, "an ARTWORK icon texture ending in Icon")
check(icon and icon.w == 20 and icon.h == 20, "the icon is 20 x 20")
local ip = icon and icon.pts[1]
check(icon and #icon.pts == 1 and ip[1] == "RIGHT" and ip[2] == fsb and ip[3] == "LEFT" and ip[4] == -6, "the icon is anchored RIGHT to the font string's LEFT, 6 px apart")
local fp = fsb.pts[#fsb.pts]
check(fp and fp[1] == "CENTER" and fp[4] == 13, "the font string is centred with an x offset of 13")
local textures = 0
for _, r in ipairs(ib.regions) do if r.kind == "Texture" then textures = textures + 1 end end
menu:InitButtons()
local after = 0
for _, r in ipairs(ib.regions) do if r.kind == "Texture" then after = after + 1 end end
check(textures == 1 and after == 1, "one icon, however often the menu opens")
section("the label in two tones and the icon, centred as a pair")

-- 2. Blizzard's buttons keep their order and gaps, and are never written -----------------------------------------------
for _, setup in ipairs({ { true, false }, { false, false }, { true, true }, { false, true } }) do
  menuSetup.shop, menuSetup.event = setup[1], setup[2]
  -- Blizzard's layout without CRT: the same InitButtons with the CRT button out of the way
  menu:InitButtons()
  local with = blizzardOnly(menu)
  local saved = {}
  for _, c in ipairs(menu.children) do if rawget(c, "blizzard") then saved[c] = { rawget(c, "layoutIndex"), rawget(c, "topPadding") } end end
  CRT.db.gameMenu.hide = true
  menu:InitButtons()
  local without = layout(menu)
  CRT.db.gameMenu.hide = false
  menu:InitButtons()
  check(with == without, "shop " .. tostring(setup[1]) .. ", event " .. tostring(setup[2]) .. ": every other button in Blizzard's order, gaps as before: " .. with .. " / " .. without)
  local same = true
  for c, v in pairs(saved) do if rawget(c, "layoutIndex") ~= v[1] or rawget(c, "topPadding") ~= v[2] then same = false end end
  check(same, "Blizzard's buttons keep their own layoutIndex and topPadding (CRT writes nothing on them)")
end
menuSetup.shop, menuSetup.event = true, false
section("every Blizzard button keeps its order, its index and its gap; one more section, CRT's")

-- 3. Opening again and again --------------------------------------------------------------------------------------
local before = #created
for _ = 1, 3 do menu:InitButtons() end
shown, dup = layout(menu)
check(shown == WANT_SHOP and not dup, "after three more opens: the same layout: " .. shown)
check(crtButtons(menu) == 1 and #created == before, "still one CRT button, and no frame made again")
section("opening the menu many times adds nothing and moves nothing")

-- 4. The click ----------------------------------------------------------------------------------------------------
local hiddenPanel
HideUIPanel = function(p) hiddenPanel = p p:Hide() end
menu:Show()
local _, cb = crtButtons(menu)
check(cb and cb.scripts.OnClick, "the button has a click")
if cb and cb.scripts.OnClick then
  check(not (CRT.UI.frame and CRT.UI.frame.shown), "the main window starts closed")
  cb.scripts.OnClick(cb, "LeftButton")
  check(hiddenPanel == menu and not menu.shown, "the click hides the game menu (HideUIPanel)")
  check(sounds[#sounds] == SOUNDKIT.IG_MAINMENU_OPTION, "with the menu buttons' sound")
  check(CRT.UI.frame and CRT.UI.frame.shown, "and opens the main window")
  -- clicking with the window already open keeps it open (never /crt's close)
  menu:Show()
  cb.scripts.OnClick(cb, "LeftButton")
  check(CRT.UI.frame.shown, "a click with the window open leaves it open")
  -- a HideUIPanel that errors: the menu is hidden directly, and CRT still opens
  HideUIPanel = function() error("moved") end
  CRT.UI.frame:Hide() menu:Show()
  check(pcall(cb.scripts.OnClick, cb, "LeftButton"), "a HideUIPanel that errors: no error")
  check(not menu.shown and CRT.UI.frame.shown, "the menu still hides and CRT still opens")
end
-- in combat the game's HideUIPanel refuses addon code (UIParentPanelManager.lua's CheckProtectedFunctionsAllowed: the
-- blocked-action message, then a plain return, no error): CRT hides the menu itself and never calls it
if cb and cb.scripts.OnClick then
  local blockedCalls = 0
  HideUIPanel = function(p) if InCombatLockdown() then blockedCalls = blockedCalls + 1 return end p:Hide() end
  InCombatLockdown = function() return true end
  CRT.UI.frame:Hide() menu:Show()
  check(pcall(cb.scripts.OnClick, cb, "LeftButton"), "a click in combat: no error")
  check(blockedCalls == 0, "in combat HideUIPanel is not called")
  check(not menu.shown, "in combat the menu still hides")
  check(CRT.UI.frame.shown, "and CRT opens")
  InCombatLockdown = function() return false end
end
HideUIPanel = nil
section("the click hides the menu and opens CRT's window")

-- 5. Hidden ----------------------------------------------------------------------------------------------------------
CRT.GameMenu:SetHidden(true)
check(CRT.db.gameMenu.hide == true, "SetHidden(true) saves the setting")
menu:InitButtons()
shown = layout(menu)
check(shown == "Options, Shop, | AddOns, Edit Mode, Support, Macros, | Log Out, Exit Game, | Return to Game", "hidden: no CRT button, Blizzard's layout as without CRT: " .. shown)
local _, hb = crtButtons(menu)
check(hb and not hb.shown and rawget(hb, "layoutIndex") == nil, "the button is hidden and out of the layout")
CRT.GameMenu:SetHidden(false)
menu:InitButtons()
check(layout(menu) == WANT_SHOP, "shown again: back under Shop on the next open")
-- hidden from the first login: the button is never made
local menu2 = makeMenu()
CRTDB = nil
local CRT2 = boot(menu2)
CRT2.db.gameMenu.hide = true
menu2:InitButtons()
check(crtButtons(menu2) == 0, "hidden from the start: no CRT button is made")
section("the hidden setting leaves the menu exactly as Blizzard made it")

-- 5b. The layout pass: CRT anchors to the button after it, so another addon moving that button moves CRT too ----------
menuSetup.shop, menuSetup.event = true, false
menu:InitButtons()
menu:Layout()
local _, lb = crtButtons(menu)
local nextB
for _, c in ipairs(menu.children) do if rawget(c, "text") == "AddOns" then nextB = c end end
local p1 = lb and lb.pts[1]
check(#lb.pts == 1 and p1 and p1[1] == "BOTTOM" and p1[2] == nextB and p1[3] == "TOP" and p1[4] == 0 and p1[5] == nextB.topPadding,
  "after Layout: CRT's button is anchored BOTTOM to the next button's TOP, by that button's topPadding")
check(layout(menu) == WANT_SHOP, "and it stays in the layout, in the same place")
-- the next button moves: the anchor still points at it, so CRT follows
menu:Layout()
check(#lb.pts == 1 and lb.pts[1][2] == nextB, "a second Layout: still one anchor on the next button")
-- no button after CRT's: the layout's own anchor stays
lb.pts = { { "TOP", menu, "TOP", 0, -50 } }
menuSetup.after = function(self)
  local keep = {}
  for _, b in ipairs(self.buttons) do if b.layoutIndex <= 2 then keep[#keep + 1] = b end end
  rawset(self, "buttons", keep)
end
menu:InitButtons()
menuSetup.after = nil
lb.pts = { { "TOP", menu, "TOP", 0, -50 } }
menu:Layout()
check(#lb.pts == 1 and lb.pts[1][1] == "TOP" and lb.pts[1][5] == -50, "no button after CRT's: its anchor is left as the layout made it")
-- hidden: the Layout hook does nothing
CRT.GameMenu:SetHidden(true)
menu:InitButtons()
lb.pts = { { "TOP", menu, "TOP", 0, -50 } }
menu:Layout()
check(#lb.pts == 1 and lb.pts[1][1] == "TOP", "hidden setting: the Layout hook does nothing")
CRT.GameMenu:SetHidden(false)
menu:InitButtons()
-- an error inside the hook is caught, and the layout still runs
local runs = rawget(menu, "layoutRuns")
rawset(lb, "ClearAllPoints", function() error("moved") end)
check(pcall(menu.Layout, menu), "an error in the Layout hook: no error reaches the menu")
check(CRT.GameMenu.lastError ~= nil, "and lastError is set")
check(rawget(menu, "layoutRuns") == runs + 1, "and the menu still lays out")
rawset(lb, "ClearAllPoints", nil)
-- installed once
local layoutFn = menu.Layout
CRT.GameMenu:Install()
CRT.GameMenu:Install()
check(menu.Layout == layoutFn, "the Layout hook is installed only once")
section("the layout pass anchors CRT under its next button, guarded, installed once")

-- 6. No hook trouble: a menu whose buttons don't match, and a hook body that errors ------------------------------------
menuSetup.shop, menuSetup.event = true, false
-- the menu's texts differ from the globals CRT reads (neither Shop nor Options found): under the first button
menuSetup.after = function(self) for _, b in ipairs(self.buttons) do b:SetText("x" .. b:GetText()) end end
menu:InitButtons()
shown, dup = layout(menu)
check(shown:find("^xOptions, | Cowfee Raid Tools, ") ~= nil and not dup, "no Shop or Options text found: under the first button: " .. shown)
-- self.buttons not a table: no CRT button, no error
menuSetup.after = function(self) rawset(self, "buttons", "broken") end
local ok, err = pcall(menu.InitButtons, menu)
check(ok, "a buttons list that isn't a table: no error: " .. tostring(err))
check(not select(2, crtButtons(menu)).shown, "and no CRT button shows")
-- a button that errors when read: the error stays inside the hook's guard, Blizzard's menu still builds
menuSetup.after = function(self) rawset(self.buttons[1], "GetText", function() error("moved") end) end
ok, err = pcall(menu.InitButtons, menu)
check(ok, "the hook never throws into the game's menu: " .. tostring(err))
check(not select(2, crtButtons(menu)).shown, "and no CRT button shows")
check(blizzardOnly(menu):find("Log Out, Exit Game", 1, true) ~= nil, "Blizzard's buttons are all there")
menuSetup.after = nil
for _, c in ipairs(menu.children) do rawset(c, "GetText", nil) end
menu:InitButtons()
check(layout(menu) == WANT_SHOP, "back to normal on the next open")
section("the hook body is guarded")

-- 7. No menu, or no InitButtons --------------------------------------------------------------------------------------
local _, e1 = boot(nil)
check(#e1 == 0, "no GameMenuFrame: loads without error: " .. table.concat(e1, " | "))
local _, e2 = boot({})
check(#e2 == 0, "a GameMenuFrame without InitButtons: loads without error: " .. table.concat(e2, " | "))
local plain = { InitButtons = 5 }
local _, e3 = boot(plain)
check(#e3 == 0 and plain.InitButtons == 5, "InitButtons that isn't a function: left alone, no error")
section("a client without the menu or its InitButtons loads without error")

say(passes .. " passed, " .. fails .. " failed")
if fails > 0 then error("failures") end
`;
if (lauxlib.luaL_loadstring(L, to_luastring(harness)) !== lua.LUA_OK) { console.error(lua.lua_tojsstring(L, -1)); process.exit(1); }
for (const f of FILES) {
  const p = path.join(dir, f);
  lua.lua_pushstring(L, to_luastring(fs.existsSync(p) ? fs.readFileSync(p, 'utf8') : 'error("missing ' + f + '")'));
}
if (lua.lua_pcall(L, FILES.length, 0, 0) !== lua.LUA_OK) { console.error('LUA ERROR:', lua.lua_tojsstring(L, -1)); process.exit(1); }
