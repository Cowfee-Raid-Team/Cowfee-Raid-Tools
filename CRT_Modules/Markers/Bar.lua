local ADDON, CRT = ...

-- The marker bar: a small movable frame with a Target markers row and a World markers row, each the eight raid
-- markers and a clear button. Its settings are on Quality of Life > Marker bar (Markers/BarTab.lua), saved in
-- CRTDB.qol.markerBar with defaults in Core.lua: enabled, rows ("both", "target", "world"), show ("lead": in a group as
-- the leader or an assistant; "group"; "always"), layout ("rows", or "columns": one column each), size (a percent,
-- 50 to 200), locked, and position once it is moved. The look (job 20261219-marker-bar-layout): title, rowNames
-- ("full", "short": T and W, "none"), iconSize (16 to 40 px), spacing (0 to 10 px), clear (the two clear buttons),
-- background (its opacity, 0 to 100%), border, iconFrames (a square behind each icon), fade (faded until the mouse is
-- over it) and dimUnplaced (a world marker that isn't on the ground is dimmed). labels was the joint title and row
-- names tick, split by CRT.SplitMarkerBarLabels (Core.lua).
--
-- Every button is the game's SecureActionButtonTemplate, since in Midnight the marking functions are protected:
-- SetRaidTarget became protected in 12.0.0 (warcraft.wiki.gg API_SetRaidTarget), and PlaceRaidMarker, ClearRaidMarker
-- and RemoveRaidTargets are HasRestrictions in Blizzard's RaidMarkersDocumentation.lua (wow-ui-source live,
-- Blizzard_APIDocumentationGenerated). A secure button runs them from the game's own code when the player clicks it.
-- The actions are Blizzard_FrameXML/SecureTemplates.lua's (wow-ui-source live):
--   SECURE_ACTIONS.raidtarget (lines 582-603): attributes marker and action; action "toggle" (the default) puts the
--     marker on the unit or takes it off when it already has it, "clear" takes the unit's marker off, "clear-all"
--     calls RemoveRaidTargets. The unit is the unit attribute or "target"; these buttons set none, because a set unit
--     that doesn't exist stops the click (GetConvertedButtonUnitAndActionType), and clear-all needs no target.
--   SECURE_ACTIONS.worldmarker (lines 605-621): action "set" calls PlaceRaidMarker(marker), which brings up the game's
--     targeting circle to place it (warcraft.wiki.gg API_PlaceRaidMarker); "clear" calls ClearRaidMarker(marker), and
--     with no marker attribute ClearRaidMarker() clears them all, as the game's own clear-all button does
--     (Blizzard_CompactRaidFrameManager.lua, CRFManagerRaidIconButtonMixin:OnClick).
--   Attributes are read per click by SecureButton_GetModifiedAttribute, with the modifiers held (alt-, ctrl-, shift-)
--   as a prefix and the mouse button as a suffix, in Frame:GetAttribute's order (warcraft.wiki.gg
--   API_Frame_GetAttribute): prefix..name..suffix, "*"..name..suffix, prefix..name.."*", "*"..name.."*", then the plain
--   name. So the actions are "*action1" (a left click with any modifiers) and "*action2" (a right click with any): a
--   plain "action1" would never be read with Ctrl or Alt held, and the action would fall back to "toggle". The target
--   clear button's "shift-action1" (clear-all) is an exact match, so it wins for Shift-left alone. type and marker are
--   plain names, read whatever is held.
--   To check in game: "set" only places (PlaceRaidMarker), while the game's own world marker button clears the marker
--   first (ClearRaidMarker, then PlaceRaidMarker: Blizzard_CompactRaidFrameManager.lua, CRFManagerRaidIconButtonMixin:
--   OnClick). What placing a marker that is already on the ground does (moves it, or nothing) is Alex's in-game check.
-- World marker numbers aren't the raid target icons' numbers: world marker 1 is the blue square. WORLD below maps each
-- icon to its world marker, from Blizzard_CompactRaidFrameManager.lua's WORLD_RAID_MARKER_ORDER read through its
-- ReverseMarkerID (9 - n): star 5, circle 6, diamond 3, triangle 2, moon 7, square 1, cross 4, skull 8.
--
-- The buttons register both up and down clicks and leave useOnKeyDown unset, so SecureActionButton_OnClick acts once,
-- on the press or the release as the game's ActionButtonUseKeyDown setting says, for a mouse click and for a key
-- binding alike. Key bindings: Bindings.xml (the addon's root, loaded by the game) has a CLICK binding for each world
-- marker and the clear-all button ("CLICK <button name>:LeftButton", warcraft.wiki.gg API_SetBindingClick), under a
-- Cowfee Raid Tools section of the game's Key Bindings (the category attribute, as Blizzard_PingUI/Bindings.xml uses
-- it); the binding names are the BINDING_ globals set below. Target markers have the game's own bindings.
--
-- Holding secure buttons makes the frame protected: in combat it can't be shown, hidden, moved, scaled or laid out,
-- and no attribute may change. The buttons and their attributes are made once, out of combat (PLAYER_LOGIN, or when
-- combat ends after a login in combat), and never changed. Showing, hiding and laying out wait for
-- PLAYER_REGEN_ENABLED. Only colours and alpha change in combat: the icons grey out while you may not mark (in a raid
-- without lead or assist), which the game's rule decides, not CRT's; a world marker icon dims while that marker isn't
-- on the ground; the background and border colours; and the bar's alpha for Fade until hovered. Region:SetAlpha
-- carries no IsProtectedFunction flag in Blizzard's SimpleFrameAPIDocumentation.lua (wow-ui-source live,
-- Blizzard_APIDocumentationGenerated), where SetPoint, SetSize, SetScale and EnableMouse do, so the fade works in
-- combat. Whether a world marker is down is IsRaidMarkerActive(index) (RaidMarkersDocumentation.lua: no
-- HasRestrictions, but SecretInChatMessagingLockdown: a secret answer leaves the icon undimmed). That file lists no
-- event, and the game's own world marker buttons re-read it on their clicks and group events
-- (Blizzard_CompactRaidFrameManager.lua, CRFManagerRaidIconButtonMixin:UpdateRaidIcon), so a light watch (the event
-- frame's OnUpdate, every WATCH_SECONDS) reads it, and the mouse for the fade, only while the bar shows and needs it.
-- Group and role reads are pcall'd, and a secret answer counts as no. Its place is the shared helper's (UI/Placement.lua): the frame is its own drag box, dragged while
-- unlocked or in Previews, never anchored to anything nor anything to it.

local UI = CRT.UI
local Bar = {}
CRT.MarkerBar = Bar

local TEXT = CRT.Locale("Markers.Bar", {
    title = "Markers",
    target = "Target markers",
    world = "World markers",
    -- Row names: Short
    targetShort = "T",
    worldShort = "W",
    -- the raid target icons in the game's order, 1 to 8 (warcraft.wiki.gg API_SetRaidTarget)
    names = { "Star", "Circle", "Diamond", "Triangle", "Moon", "Square", "Cross", "Skull" },
    targetName = "%s on your target",
    targetClick = "Click: put it on your target, or take it off if it is already there.",
    targetRight = "Right-click: take it off your target.",
    targetClear = "Clear target marker",
    targetClearClick = "Click: take the marker off your target.",
    targetClearShift = "Shift-click: clear every target marker in the group.",
    worldName = "%s world marker",
    worldClick = "Click, then click the ground to place it.",
    worldRight = "Right-click: remove it.",
    worldClear = "Clear world markers",
    worldClearClick = "Click: remove every world marker.",
    cantMark = "In a raid, only the leader and assistants can place markers.",
    previewCombat = "The marker bar can't be shown in combat.",
    bindingHeader = "Cowfee Raid Tools",
    bindingWorld = "World marker: %s",
    bindingClear = "Clear all world markers",
})
Bar.TEXT = TEXT

local COUNT = 8
local FIRST_ICON = 137001 -- Interface\TargetingFrame\UI-RaidTargetingIcon_1 to _8 are file IDs 137001 to 137008
local WORLD = { 5, 6, 3, 2, 7, 1, 4, 8 }
Bar.WORLD = WORLD
-- The clear buttons: the game's own remove icon (Blizzard_CompactRaidFrameManager.lua), else the ready check's red X.
local CLEAR_ATLAS = "GM-raidMarker-remove"
local CLEAR_FILE = "Interface\\RaidFrame\\ReadyCheck-NotReady"

-- The global names the key bindings click (Bindings.xml), world marker 1 to 8 by icon, then clear all.
Bar.WORLD_BUTTON = "CowfeeRaidToolsWorldMarker"
Bar.WORLD_CLEAR_BUTTON = "CowfeeRaidToolsWorldMarkerClear"

-- The sizes, in pixels at 100%: a button, the room between buttons, round the edge, after a row name and under the
-- title.
-- BUTTON and GAP are the defaults of Icon size and Spacing.
Bar.BUTTON, Bar.GAP, Bar.PAD, Bar.LABEL_GAP, Bar.TITLE_GAP = 24, 2, 4, 6, 4
Bar.ICON_MIN, Bar.ICON_MAX = 16, 40 -- Icon size's range
Bar.SPACING_MIN, Bar.SPACING_MAX = 0, 10 -- Spacing's range
Bar.ICON_INSET = 3 -- the icon inside its frame, with Icon frames on
Bar.FADED_ALPHA = 0.3 -- the bar's alpha with Fade until hovered, while the mouse is away
Bar.DIM_ALPHA = 0.4 -- a world marker icon's alpha while that marker isn't on the ground
Bar.WATCH_SECONDS = 0.25 -- how often the watch reads the world markers and the mouse
Bar.ROW_NAMES = { "full", "short", "none" }
Bar.ROWS = { "both", "target", "world" }
Bar.SHOWS = { "lead", "group", "always" }
Bar.LAYOUTS = { "rows", "columns" }

-- The key bindings' names in the game's Key Bindings (Bindings.xml)
BINDING_HEADER_COWFEERAIDTOOLS = TEXT.bindingHeader
for i = 1, COUNT do
    _G["BINDING_NAME_CLICK " .. Bar.WORLD_BUTTON .. i .. ":LeftButton"] = string.format(TEXT.bindingWorld, TEXT.names[i])
end
_G["BINDING_NAME_CLICK " .. Bar.WORLD_CLEAR_BUTTON .. ":LeftButton"] = TEXT.bindingClear

local frame, title
local rows = {} -- rows.target and rows.world: { label, buttons = { 1 to 8, then the clear button } }
local previewOn = false
local pending = false -- a layout or show that waited for combat to end

local function settings()
    return CRT.db.qol.markerBar
end

local function inCombat()
    return InCombatLockdown and InCombatLockdown() and true or false
end

-- A yes or no from the game: an error or a secret answer counts as no, and a secret is never compared.
local function yes(fn, ...)
    if type(fn) ~= "function" then
        return false
    end
    local ok, v = pcall(fn, ...)
    if not ok or (issecretvalue and issecretvalue(v)) then
        return false
    end
    return v and true or false
end

local function inGroup()
    return yes(IsInGroup)
end

local function leads()
    return yes(UnitIsGroupLeader, "player") or yes(UnitIsGroupAssistant, "player")
end

-- Whether the game lets you mark: in a raid only the leader and assistants can (warcraft.wiki.gg API_SetRaidTarget).
function Bar:CanMark()
    return not yes(IsInRaid) or leads()
end

-- Whether the bar should be on screen now, its preview aside.
function Bar:Wanted()
    local s = settings()
    if not s.enabled then
        return false
    end
    if s.show == "always" then
        return true
    elseif s.show == "group" then
        return inGroup()
    end
    return inGroup() and leads()
end

local placement = UI.Placement.Define("markerbar", {
    title = "Marker bar",
    store = settings,
    default = { point = "TOPLEFT", relativePoint = "TOPLEFT", x = 40, y = -260 },
    point = "TOPLEFT",
    canAnchor = false,
    target = false,
    protected = true,
    editing = function()
        return previewOn
    end,
    draggable = function()
        return not settings().locked
    end,
})

-- Fade until hovered: the bar's alpha, from the mouse (defined under Laying out)
local applyFade

-- Tooltips -------------------------------------------------------------------------------------------

local function showTip(self)
    applyFade(true)
    UI.TooltipOwner(GameTooltip, self, "ANCHOR_TOP")
    GameTooltip:SetText(self.tipTitle, 1, 1, 1)
    for _, line in ipairs(self.tipLines) do
        GameTooltip:AddLine(line, 1, 1, 1, true)
    end
    if not Bar:CanMark() then
        local r, g, b = UI.Color("bad")
        GameTooltip:AddLine(TEXT.cantMark, r, g, b, true)
    end
    GameTooltip:Show()
end

local function hideTip()
    GameTooltip:Hide()
    applyFade()
end

-- Building ---------------------------------------------------------------------------------------------

local function paintFrame()
    if not frame then
        return
    end
    local s = settings()
    local bg = math.max(0, math.min(100, tonumber(s.background) or 75))
    frame:SetBackdropColor(UI.Color("background", bg / 100))
    frame:SetBackdropBorderColor(UI.Color("border", s.border == false and 0 or 1))
    if title then
        title:SetTextColor(UI.Color("heading"))
    end
    for _, row in pairs(rows) do
        row.label:SetTextColor(UI.Color("label"))
        for _, b in ipairs(row.buttons) do
            b.edge:SetColorTexture(UI.Color("border"))
            b.back:SetColorTexture(UI.Color("surface"))
        end
    end
end

local function setIcon(b, index)
    if index then
        b.icon:SetTexture(FIRST_ICON + index - 1)
    elseif C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(CLEAR_ATLAS) then
        b.icon:SetAtlas(CLEAR_ATLAS)
    else
        b.icon:SetTexture(CLEAR_FILE)
    end
end

-- One secure button: its attributes are set here, once, and never again.
local function makeButton(name, attributes, index, tipTitle, tipLines)
    local b = CreateFrame("Button", name, frame, "SecureActionButtonTemplate")
    b:RegisterForClicks("AnyUp", "AnyDown")
    for _, pair in ipairs(attributes) do
        b:SetAttribute(pair[1], pair[2])
    end
    b:SetSize(Bar.BUTTON, Bar.BUTTON)
    -- Icon frames: a square in the border colour with the surface colour inside it, shown by layout
    b.edge = b:CreateTexture(nil, "BACKGROUND", nil, 0)
    b.edge:SetAllPoints()
    b.edge:Hide()
    b.back = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    b.back:SetPoint("TOPLEFT", 1, -1)
    b.back:SetPoint("BOTTOMRIGHT", -1, 1)
    b.back:Hide()
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    setIcon(b, index)
    b.hl = b:CreateTexture(nil, "HIGHLIGHT")
    b.hl:SetAllPoints()
    b.hl:SetColorTexture(1, 1, 1, 0.25) -- a white hover wash, not a theme colour
    b.tipTitle, b.tipLines = tipTitle, tipLines
    -- the template's OnClick stays; only the tooltip scripts are added
    b:SetScript("OnEnter", showTip)
    b:SetScript("OnLeave", hideTip)
    return b
end

local function makeRow(key, label, short)
    local row = { label = frame:CreateFontString(nil, "OVERLAY", "CRTFontSmall"), buttons = {}, full = label, short = short }
    row.label:SetText(label)
    rows[key] = row
    return row
end

local function buildTarget()
    local row = makeRow("target", TEXT.target, TEXT.targetShort)
    for i = 1, COUNT do
        row.buttons[i] = makeButton(nil, {
            { "type", "raidtarget" }, { "marker", i }, { "*action1", "toggle" }, { "*action2", "clear" },
        }, i, string.format(TEXT.targetName, TEXT.names[i]), { TEXT.targetClick, TEXT.targetRight })
    end
    row.buttons[COUNT + 1] = makeButton(nil, {
        { "type", "raidtarget" }, { "*action1", "clear" }, { "shift-action1", "clear-all" }, { "*action2", "clear" },
    }, nil, TEXT.targetClear, { TEXT.targetClearClick, TEXT.targetClearShift })
end

local function buildWorld()
    local row = makeRow("world", TEXT.world, TEXT.worldShort)
    for i = 1, COUNT do
        row.buttons[i] = makeButton(Bar.WORLD_BUTTON .. i, {
            { "type", "worldmarker" }, { "marker", WORLD[i] }, { "*action1", "set" }, { "*action2", "clear" },
        }, i, string.format(TEXT.worldName, TEXT.names[i]), { TEXT.worldClick, TEXT.worldRight })
    end
    -- no marker attribute: ClearRaidMarker() clears every world marker; the plain "action" is read with any modifier and
-- either mouse button
    row.buttons[COUNT + 1] = makeButton(Bar.WORLD_CLEAR_BUTTON, { { "type", "worldmarker" }, { "action", "clear" } },
        nil, TEXT.worldClear, { TEXT.worldClearClick })
end

-- Makes the frame and its buttons, out of combat only. True once they exist.
local function build()
    if frame then
        return true
    end
    if inCombat() then
        return false
    end
    frame = CreateFrame("Frame", "CowfeeRaidToolsMarkerBar", UIParent, "BackdropTemplate")
    frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    frame:SetClampedToScreen(true)
    frame:Hide()
    UI:RegisterLayer("markerbar", frame)
    title = frame:CreateFontString(nil, "OVERLAY", "CRTFontNormal")
    title:SetText(TEXT.title)
    buildTarget()
    buildWorld()
    -- shown only in Previews, above the bar's top right corner
    frame.reset = UI.ResetButton(frame, function()
        placement:Reset()
    end)
    frame.reset:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", 0, 2)
    frame.reset:Hide()
    frame.gear = placement:Attach(frame, frame, { reset = frame.reset })
    frame.gear:Hide()
    paintFrame()
    return true
end

-- Laying out -------------------------------------------------------------------------------------------

local function width(fs)
    local w = fs:GetStringWidth()
    return type(w) == "number" and w or 0
end

local function height(fs)
    local h = fs.GetStringHeight and fs:GetStringHeight()
    return type(h) == "number" and h > 0 and h or 12
end

-- Which rows show, in order.
local function shownRows()
    local which = settings().rows
    if which == "target" then
        return { rows.target }, rows.world
    elseif which == "world" then
        return { rows.world }, rows.target
    end
    return { rows.target, rows.world }, nil
end

local function hideRow(row)
    row.label:Hide()
    for _, b in ipairs(row.buttons) do
        b:Hide()
    end
end

local function clamp(v, lo, hi, default)
    v = tonumber(v) or default
    return math.max(lo, math.min(hi, v))
end

-- Places a button's icon in it: inside its frame with Icon frames on, else filling it.
local function placeIcon(b, frames)
    local inset = frames and Bar.ICON_INSET or 0
    b.icon:ClearAllPoints()
    b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", inset, -inset)
    b.icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -inset, inset)
    b.edge:SetShown(frames)
    b.back:SetShown(frames)
end

-- Places the title, the row names and the buttons, sizes them and the frame to hold them. Out of combat only.
local function layout()
    local s = settings()
    local showTitle = s.title ~= false
    local names = s.rowNames == "short" and "short" or s.rowNames == "none" and "none" or "full"
    local labels = names ~= "none"
    local count = s.clear == false and COUNT or COUNT + 1 -- the buttons that show in a row
    local frames = s.iconFrames and true or false
    local list, hidden = shownRows()
    if hidden then
        hideRow(hidden)
    end
    local B = clamp(s.iconSize, Bar.ICON_MIN, Bar.ICON_MAX, Bar.BUTTON)
    local G = clamp(s.spacing, Bar.SPACING_MIN, Bar.SPACING_MAX, Bar.GAP)
    local P = Bar.PAD
    local span = count * B + (count - 1) * G -- one row's (or column's) buttons, end to end
    -- each button's size, icon and whether it shows
    local function placeButtons(row, at)
        for i, b in ipairs(row.buttons) do
            b:ClearAllPoints()
            b:SetSize(B, B)
            placeIcon(b, frames)
            if i <= count then
                b:SetPoint("TOPLEFT", frame, "TOPLEFT", at(i))
                b:Show()
            else
                b:Hide()
            end
        end
    end
    for _, row in pairs(rows) do
        -- the text only when Row names changes, so a measured name stays as it is
        if row.mode ~= names then
            row.mode = names
            row.label:SetText(names == "short" and row.short or row.full)
        end
    end
    local top = P
    title:ClearAllPoints()
    title:SetShown(showTitle)
    if showTitle then
        title:SetPoint("TOPLEFT", frame, "TOPLEFT", P, -P)
        top = P + height(title) + Bar.TITLE_GAP
    end
    local w, h
    if s.layout == "columns" then
        -- one column each, its name above it
        local x, labelH = P, 0
        for _, row in ipairs(list) do
            labelH = labels and math.max(labelH, height(row.label) + G) or 0
        end
        for _, row in ipairs(list) do
            local colW = labels and math.max(B, width(row.label)) or B
            row.label:ClearAllPoints()
            row.label:SetShown(labels)
            if labels then
                row.label:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -top)
            end
            local bx = x + math.floor((colW - B) / 2)
            placeButtons(row, function(i)
                return bx, -(top + labelH + (i - 1) * (B + G))
            end)
            x = x + colW + Bar.LABEL_GAP
        end
        w = x - Bar.LABEL_GAP + P
        h = top + labelH + span + P
    else
        -- one row each, its name on its left
        local labelW = 0
        if labels then
            for _, row in ipairs(list) do
                labelW = math.max(labelW, width(row.label))
            end
        end
        local x0 = P + (labels and labelW + Bar.LABEL_GAP or 0)
        local y = top
        for _, row in ipairs(list) do
            row.label:ClearAllPoints()
            row.label:SetShown(labels)
            if labels then
                row.label:SetPoint("LEFT", frame, "TOPLEFT", P, -(y + B / 2))
            end
            local rowY = y
            placeButtons(row, function(i)
                return x0 + (i - 1) * (B + G), -rowY
            end)
            y = y + B + G
        end
        w = x0 + span + P
        h = y - G + P
    end
    if showTitle then
        w = math.max(w, P * 2 + width(title))
    end
    frame:SetSize(math.ceil(w), math.ceil(h))
end

-- Whether world marker n is on the ground: true or false, or nil when the game won't say (an error, or a secret
-- answer in an encounter: RaidMarkersDocumentation.lua's SecretInChatMessagingLockdown), never compared.
local function placed(n)
    if type(IsRaidMarkerActive) ~= "function" then
        return nil
    end
    local ok, v = pcall(IsRaidMarkerActive, n)
    if not ok or (issecretvalue and issecretvalue(v)) then
        return nil
    end
    return v and true or false
end

-- Greys the icons while you may not mark, and dims a world marker that isn't on the ground. Textures only, so it runs
-- in combat too.
local function paintMarks()
    if not frame then
        return
    end
    local can = Bar:CanMark()
    local dim = settings().dimUnplaced ~= false
    for key, row in pairs(rows) do
        for i, b in ipairs(row.buttons) do
            local alpha = can and 1 or 0.5
            if dim and key == "world" and i <= COUNT and placed(WORLD[i]) == false then
                alpha = alpha * Bar.DIM_ALPHA
            end
            b.icon:SetDesaturated(not can)
            b.icon:SetAlpha(alpha)
        end
    end
end

-- Fade until hovered: the bar at FADED_ALPHA while the mouse is away, full while it is over the bar (hovered: a button
-- says so) or in Previews. Alpha only, so it runs in combat too. A secret or failing mouse read counts as over it.
applyFade = function(hovered)
    if not frame then
        return
    end
    local faded = settings().fade and not previewOn
    if faded and not hovered then
        local ok, over = pcall(frame.IsMouseOver, frame)
        hovered = not ok or (issecretvalue and issecretvalue(over)) or over
    end
    frame:SetAlpha((faded and not hovered) and Bar.FADED_ALPHA or 1)
end

-- The watch: the event frame's OnUpdate, every WATCH_SECONDS, only while the bar shows and fades or dims.
local events = CreateFrame("Frame")
local waited = 0
local function tick(_, elapsed)
    waited = waited + (tonumber(elapsed) or 0)
    if waited < Bar.WATCH_SECONDS then
        return
    end
    waited = 0
    paintMarks()
    applyFade()
end

local function watch()
    local s = settings()
    local on = frame and frame:IsShown() and (s.fade or (s.dimUnplaced ~= false and s.rows ~= "target")) and true or false
    events:SetScript("OnUpdate", on and tick or nil)
end

-- Lays the bar out, scales it, places it and shows or hides it, as its settings and your group say. In combat
-- nothing moves: it waits for combat to end and returns false. Colours, icons and the fade follow at once.
function Bar:Apply()
    paintFrame()
    paintMarks()
    applyFade()
    if inCombat() then
        pending = true
        watch()
        return false
    end
    pending = false
    if not build() then
        return false
    end
    layout()
    frame:SetScale(clamp(settings().size, 50, 200, 100) / 100)
    placement:Apply()
    frame.reset:SetShown(previewOn)
    frame.gear:SetShown(previewOn)
    frame:SetShown(previewOn or self:Wanted())
    paintMarks()
    applyFade()
    watch()
    return true
end

function Bar:SetEnabled(on)
    settings().enabled = on and true or false
    return self:Apply()
end

-- Its parts, for the harness.
function Bar.Parts()
    return { frame = frame, title = title, target = rows.target, world = rows.world, pending = pending, preview = previewOn }
end

UI:OnTheme(paintFrame)

-- A text size change: the title and row names measure again, so the bar is laid out again (after combat, if in it).
if UI.OnFonts then
    UI:OnFonts(function()
        if frame then
            Bar:Apply()
        end
    end)
end

-- Previews: the bar with its gear and Reset, wherever Show when says, so it can be placed.
UI:RegisterPreview("markerbar", function(on)
    if on and inCombat() then
        CRT:Print(TEXT.previewCombat)
        return
    end
    previewOn = on and true or false
    Bar:Apply()
end)

events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:RegisterEvent("PARTY_LEADER_CHANGED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
        if pending or not frame then
            Bar:Apply()
        end
        return
    end
    Bar:Apply()
end)
