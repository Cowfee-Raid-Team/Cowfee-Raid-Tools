local ADDON, CRT = ...

-- The Alerts tab of the Raid Notes page (Notes/Page.lua builds it into its tab).
--   Left   where your own note lines go: the note callout (Notes/Alert.lua), the critical alerts text, icons,
--          bars, circles and timeline, and whether they are read out. Each uses a switch kept elsewhere: the
--          callout and speech in CRTDB.notes.alert (enabled, tts), the bars in alerts.bars.noteLines, the rest in
--          alerts.noteLines. A note line with its own show: keeps its displays (see Notes/Engine.lua).
--          Under it, Colours (Use custom colours, alerts.customColors, the one switch for your own alert colours:
--          the areas' colour rows, your reminders' and templates' colour; see Alerts/Colors.lua), then Try it:
--          Preview alerts (the callout and the five areas only, UI.PreviewButton), a test of every area, and a
--          strip naming which of them preview now.
--   Right  Configuration, from half the page: a dropdown of the note callout and the five alert areas with the
--          chosen one's own preview button beside it, and the chosen one's settings, drawn by Alerts/Areas.lua's panel from each area's def.settings (the callout's
--          from CRT.NoteAlert.PanelEntry), in a scroll frame (CowfeeRaidToolsAlertSettingsScroll) for one with
--          more rows than fit. The choice is kept for the session. The callout's Read them out row is the same
--          setting (notes.alert.tts) as the left column's: each follows the other.
-- The ⚙ on each area's drag box opens this tab on that area (CRT.NoteAlertsTab.Select).
-- The areas load after this file, so they are only looked up once the tab is built.

local Notes = CRT.Notes
local UI = CRT.UI

-- Every word on this tab, in one place so the wording is easy to change. Keep the keys, change the
-- text in quotes, save, and /reload.
local TEXT = CRT.Locale("Notes.AlertsTab", {
    routeTitle = "Your note lines go to",
    routeHelp = "Where your own lines from the raid note show, and whether they are read out. Tick as many as you like.\n\n"
        .. "This is for your note lines without their own displays. A line that names its own displays keeps them, though each display's own switch can still turn it off.\n\n"
        .. "Your note lines are read when the pull starts, so a change takes effect on the next pull.",
    callout = "Note callout/assignments",
    text = "Critical alerts text",
    icon = "Icon",
    bar = "Bar",
    circle = "Circle",
    timeline = "Alert timeline",
    speech = "Read them out (text to speech)",
    speechHelp = "Reads your note lines out wherever they show, with or without the note callout, and plays their sounds.\n\n"
        .. "Off, your note lines are quiet. Alerts with their own Speak the text or Count down still speak.\n\n"
        .. "Note callout/assignments under Configuration has the same switch, with when, how loud and how fast it reads.",

    colours = "Colours",
    coloursHelp = {
        "Each alert shows in the colour of its ability type, as on the Timeline.",
        { "Dispel", "blue." },
        { "Soak", "pink." },
        { "Mythic only", "orange." },
        "Tick Use custom colours to use your own bar, ring and alert colours instead. Unticked, they stay saved.\n\n"
            .. "A colour the raid leader put on a raid note line always shows.",
    },
    custom = "Use custom colours",
    -- why a greyed control can't be used (UX rule 5), on its tooltip
    areaOffWhy = "Tick Show these alerts for %s under Configuration first.",

    tryIt = "Try it",
    tryHelp = {
        { "Preview alerts", "shows the note callout and every alert area with samples, so you can drag them into place; the cog on each opens its settings here." },
        { "Test all areas", "counts three test alerts down in each." },
    },
    previews = "Preview alerts",
    previewsTip = "Shows the note callout and the five alert areas with samples, so you can drag them into place. Other previews stay as they are.",
    onScreen = "On screen now: %s",
    testAll = "Test all areas",
    testLine = "Test alert %d",
    -- the Configuration pane's button for the one area picked in its list
    previewKind = {
        callout = "Preview callout",
        icons = "Preview icons",
        texts = "Preview alerts text",
        bars = "Preview bars",
        circles = "Preview circles",
        timeline = "Preview timeline",
    },
    previewKindTip = {
        callout = "Shows the note callout with a sample line so you can drag it into place.",
        icons = "Shows the icons area with sample icons so you can drag it into place.",
        texts = "Shows the critical alerts text with sample lines so you can drag it into place.",
        bars = "Shows the bars area with sample bars so you can drag it into place.",
        circles = "Shows the circles area with sample circles so you can drag it into place.",
        timeline = "Shows the alert timeline with samples so you can drag it into place.",
    },
    -- the strip's short name for each display that previews
    stripName = {
        callout = "Callout", icons = "Icons", texts = "Alerts text", bars = "Bars", circles = "Circles", timeline = "Timeline",
    },

    config = "Configuration",
    configHelp = "How each kind of alert looks. Pick one from the list to see its settings; a change shows at once.\n\n"
        .. "Critical alerts text is the big text in the middle of the screen. Your note lines go there only when you tick it on the left.",
    callout = "Note callout/assignments",
    icons = "Icons",
    texts = "Critical alerts text",
    bars = "Bars",
    circles = "Circles",
    timelineArea = "Alert timeline",
})

-- The note callout, then the areas, in the dropdown in this order. The callout is not an area: its rows
-- come from CRT.NoteAlert.PanelEntry.
local CALLOUT = "callout"
local KINDS = {
    { key = CALLOUT, label = TEXT.callout },
    { key = "icons", label = TEXT.icons },
    { key = "texts", label = TEXT.texts },
    { key = "bars", label = TEXT.bars },
    { key = "circles", label = TEXT.circles },
    { key = "timeline", label = TEXT.timelineArea },
}
local DEFAULT_KIND = CALLOUT
-- Each kind's preview key (UI:RegisterPreview): the callout's in Notes/Alert.lua, the areas' in Alerts/Areas.lua.
-- Preview alerts turns them all on, and every debuff list's display (added when the tab is built); the alert editor
-- ("alerteditor") is a window of its own and stays out.
local PREVIEW_KEY = {
    callout = "alert", icons = "alerticons", texts = "alerttexts", bars = "alertbars", circles = "alertcircles",
    timeline = "alerttimeline",
}
local ALERT_KEYS = {}
for _, kind in ipairs(KINDS) do
    ALERT_KEYS[#ALERT_KEYS + 1] = PREVIEW_KEY[kind.key]
end
-- Two columns, each half of the page (UI.PAGE_W): where your note lines go on the left, Configuration
-- on the right. The tab is UI.PAGE_H - 66 high under the tabs (Notes/Page.lua); an area's rows that run
-- taller than the room under the dropdown scroll (the timeline has many).
local COLUMN_GAP = 16
local RIGHT_X = math.floor(UI.PAGE_W / 2) + COLUMN_GAP / 2
local TAB_H = UI.PAGE_H - 66
local ROWS_TOP = 68      -- the rows start this far down the tab, under the dropdown
local ROWS_BOTTOM = 4    -- and end this far above its bottom: room for 13 rows without scrolling (the bars' 14th scrolls in)
local KIND_DROP_MIN_W = 180 -- the Configuration dropdown at its narrowest
local KIND_DROP_PAD = 40    -- the dropdown's text inset and arrow, beside its longest choice
local KIND_PREVIEW_GAP = 8  -- the chosen kind's preview button, this far right of the dropdown
local STRIP_GAP = 8         -- the On screen now strip, this far under the Try it buttons
local TEST_ICONS = { 136243, 135808, 136116 }
local TEST_TIMES = { 8, 12, 16 } -- seconds until each test alert reaches 0
local TEST_HOLD = 1

local WHITE = { 1, 1, 1 }
local GREY = { 0.5, 0.5, 0.5 }

local tab, panel, kindDrop, rowsScroll, strip
local kindPreviews = {} -- kind key -> its preview button; only the chosen kind's shows
local selected = DEFAULT_KIND
local controls = {}

-- A button as wide as its label, measured again when its label or the text size changes (UI.FitButton).
local function makeButton(parent, label, height)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetNormalFontObject(CRTFontNormal)
    b:SetHighlightFontObject(CRTFontHighlight)
    b:SetDisabledFontObject(CRTFontDisable)
    b:SetText(label)
    b:SetHeight(height or 24)
    UI.FitButton(b)
    return b
end

local function heading(parent, x, y, text)
    local fs = parent:CreateFontString(nil, "OVERLAY", "CRTFontNormal")
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetText(text)
    return fs
end

-- A checkbox. enabledIf, when given, returns ok, reason: it greys the box out while not ok, and hovering it then
-- says the reason.
local function makeCheck(parent, x, y, label, enabledIf, get, set)
    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetSize(24, 24)
    check:SetPoint("TOPLEFT", x, y)
    check.labelText = label
    local text = parent:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    text:SetPoint("LEFT", check, "RIGHT", 2, 0)
    text:SetText(label)
    check.label = text
    check:SetScript("OnClick", function(self)
        set(self:GetChecked() and true or false)
    end)
    check.refresh = function()
        check:SetChecked(get() and true or false)
        if enabledIf then
            local on, reason = UI.Usable(enabledIf)
            check:SetEnabled(on)
            local c = on and WHITE or GREY
            text:SetTextColor(c[1], c[2], c[3])
            check.why:Set(on, reason)
        end
    end
    -- greyed, hovering it says why (UI.DisabledCover)
    if enabledIf then
        check.why = UI.DisabledCover(check, function()
            return label
        end, text)
        check.why.state = enabledIf
    end
    controls[#controls + 1] = check
    return check
end

local function alertSettings()
    return CRT.Alerts:Settings()
end

-- alerts.noteLines, made when an older save has none.
local function routing()
    local alerts = alertSettings()
    if type(alerts.noteLines) ~= "table" then
        alerts.noteLines = { text = false, icon = false, circle = false, timeline = false }
    end
    return alerts.noteLines
end

local function areaOn(key)
    return function()
        local area = CRT.AlertAreas.Find(key)
        if area and area:Settings().shown then
            return true
        end
        -- why it is greyed (UX rule 5), naming the area as the Configuration list does
        local name = key
        for _, kind in ipairs(KINDS) do
            if kind.key == key then
                name = kind.label
            end
        end
        return false, TEXT.areaOffWhy:format(name)
    end
end

local function refresh()
    if not tab or not tab:IsShown() then
        return
    end
    for _, control in ipairs(controls) do
        control.refresh()
    end
    if panel then
        panel:Refresh()
    end
end

-- The area with this key, or the note callout's panel entry for "callout"; nil for none.
local function find(key)
    if key == CALLOUT then
        return CRT.NoteAlert and CRT.NoteAlert.PanelEntry
    end
    return CRT.AlertAreas and CRT.AlertAreas.Find(key)
end

-- Shows the chosen area's settings on the right.
local function show(key)
    local area = find(key)
    if not area then
        key = DEFAULT_KIND
        area = find(key)
    end
    selected = key
    if not (panel and area) then
        return
    end
    panel:Select(area)
    -- back to the top, and the scroll bar only when the rows are taller than the room
    if rowsScroll then
        local tall = panel.frame:GetHeight() > rowsScroll:GetHeight()
        rowsScroll:SetVerticalScroll(0)
        if rowsScroll.ScrollBar then
            rowsScroll.ScrollBar:SetShown(tall)
        end
    end
    if kindDrop then
        kindDrop.refresh()
    end
    for kindKey, b in pairs(kindPreviews) do
        b:SetShown(kindKey == key)
    end
end

-- The strip under Try it: which of this tab's displays preview now. Hidden while none does.
local function refreshStrip()
    if not strip then
        return
    end
    local names = {}
    for _, kind in ipairs(KINDS) do
        if UI:IsPreviewing(PREVIEW_KEY[kind.key]) then
            names[#names + 1] = TEXT.stripName[kind.key]
        end
    end
    strip:SetText(format(TEXT.onScreen, table.concat(names, ", ")))
    strip:SetShown(#names > 0)
end

-- Three test alerts in every area, counting down without a run.
local function testAll()
    local now = GetTime()
    for _, kind in ipairs(KINDS) do
        local area = CRT.AlertAreas.Find(kind.key)
        if area then
            local lines = {}
            for i, seconds in ipairs(TEST_TIMES) do
                lines[i] = { id = "tabtest" .. i, text = format(TEXT.testLine, i), icon = TEST_ICONS[i], at = now + seconds, hold = TEST_HOLD }
            end
            area:Test(lines)
        end
    end
end

local function build(pf)
    tab = pf

    -- Left: where your note lines go.
    local routeTitle = heading(pf, 8, -14, TEXT.routeTitle)
    UI.HelpRight(routeTitle, TEXT.routeTitle, TEXT.routeHelp)
    local function alertField(field)
        return function()
            return Notes:Alert()[field]
        end, function(value)
            Notes:Set("alert", field, value)
        end
    end
    local function route(field)
        return function()
            return routing()[field]
        end, function(value)
            routing()[field] = value
            refresh()
        end
    end
    local y = -38
    local function nextRow()
        local at = y
        y = y - 26
        return at
    end
    local callout = makeCheck(pf, 4, nextRow(), TEXT.callout, nil, alertField("enabled"))
    makeCheck(pf, 4, nextRow(), TEXT.text, areaOn("texts"), route("text"))
    makeCheck(pf, 4, nextRow(), TEXT.icon, areaOn("icons"), route("icon"))
    makeCheck(pf, 4, nextRow(), TEXT.bar, areaOn("bars"), function()
        return alertSettings().bars.noteLines
    end, function(value)
        alertSettings().bars.noteLines = value
        refresh()
        if CRT.AlertBars then
            CRT.AlertBars:Refresh()
        end
    end)
    makeCheck(pf, 4, nextRow(), TEXT.circle, areaOn("circles"), route("circle"))
    makeCheck(pf, 4, nextRow(), TEXT.timeline, areaOn("timeline"), route("timeline"))
    local speech = makeCheck(pf, 4, nextRow(), TEXT.speech, nil, alertField("tts"))
    UI.HelpRight(speech.label, TEXT.speech, TEXT.speechHelp)
    -- Start here's links and the Welcome spotlight these (UI:RegisterSpot, UI/Spotlight.lua): the callout's and speech's
    -- switches, each area's Show these alerts (the area picked first) and the callout's Voice
    if UI.RegisterSpot then
        UI:RegisterSpot("notes", "callout", callout)
        UI:RegisterSpot("notes", "tts", speech)
        for _, kind in ipairs(KINDS) do
            if kind.key ~= CALLOUT then
                UI:RegisterSpot("notes", "area:" .. kind.key, function()
                    show(kind.key)
                    return panel and panel.showCheck
                end)
            end
        end
        UI:RegisterSpot("notes", "voice", function()
            show(CALLOUT)
            return CRT.NoteAlert and CRT.NoteAlert.voiceRow
        end)
    end

    -- Colours: the one switch for your own alert colours
    local colourTop = y - 20
    local colourTitle = heading(pf, 8, colourTop, TEXT.colours)
    UI.HelpRight(colourTitle, TEXT.colours, TEXT.coloursHelp)
    y = colourTop - 24
    makeCheck(pf, 4, nextRow(), TEXT.custom, nil, function()
        return CRT.Alerts:CustomColors()
    end, function(value)
        alertSettings().customColors = value and true or false
        refresh()
        -- the areas, the Timeline's rows and any open alert redraw in the new colours
        for _, area in ipairs(CRT.AlertAreas and CRT.AlertAreas.list or {}) do
            area:Refresh()
        end
        CRT.Alerts:Fire()
        if CRT.Timeline and CRT.Timeline.Fire then
            CRT.Timeline:Fire()
        end
    end)

    local tryTop = y - 20
    local tryTitle = heading(pf, 8, tryTop, TEXT.tryIt)
    UI.HelpRight(tryTitle, TEXT.tryIt, TEXT.tryHelp)
    -- Preview alerts takes every debuff list's display too (Alerts/DebuffListView.lua, made at PLAYER_LOGIN, before
    -- this tab is built)
    local View, have = CRT.AlertDebuffListView, {}
    for _, key in ipairs(ALERT_KEYS) do
        have[key] = true
    end
    for _, key in ipairs(View and View.PreviewKeys() or {}) do
        if not have[key] then
            ALERT_KEYS[#ALERT_KEYS + 1] = key
        end
    end
    local previews = UI.PreviewButton(pf, TEXT.previews, ALERT_KEYS, { tooltip = TEXT.previewsTip, height = 24 })
    previews:SetPoint("TOPLEFT", 8, tryTop - 24)
    local test = makeButton(pf, TEXT.testAll)
    test:SetPoint("LEFT", previews, "RIGHT", 8, 0)
    test:SetScript("OnClick", testAll)
    -- On screen now: one line under the buttons, as wide as the left column
    strip = pf:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    strip:SetPoint("TOPLEFT", previews, "BOTTOMLEFT", 0, -STRIP_GAP)
    strip:SetWidth(RIGHT_X - COLUMN_GAP - 8)
    strip:SetJustifyH("LEFT")
    strip:SetWordWrap(true)
    UI:OnPreviewChange(refreshStrip)
    refreshStrip()

    -- Right: how each kind of alert looks.
    local configTitle = heading(pf, RIGHT_X, -14, TEXT.config)
    UI.HelpRight(configTitle, TEXT.config, TEXT.configHelp)
    -- No label: the heading says what the list is. As wide as its longest choice, in the dropdown's font,
    -- with room for the text inset and the arrow; never past the page.
    local measure = pf:CreateFontString(nil, "OVERLAY", "CRTFontStandardHighlight")
    local widest = 0
    for _, kind in ipairs(KINDS) do
        measure:SetText(kind.label)
        local w = measure.GetUnboundedStringWidth and measure:GetUnboundedStringWidth() or measure:GetStringWidth()
        widest = math.max(widest, tonumber(w) or 0)
    end
    measure:Hide()
    kindDrop = UI.Dropdown(pf, "", {
        options = KINDS,
        labelWidth = 1,
        width = math.min(UI.PAGE_W - RIGHT_X - 8, math.max(KIND_DROP_MIN_W, math.ceil(widest) + KIND_DROP_PAD)),
        get = function()
            return selected
        end,
        set = show,
    })
    kindDrop:SetPoint("TOPLEFT", RIGHT_X - 4, -32)
    -- the picked kind's own preview button, beside the list; show() swaps which one is up
    for _, kind in ipairs(KINDS) do
        local b = UI.PreviewButton(pf, TEXT.previewKind[kind.key], { PREVIEW_KEY[kind.key] },
            { tooltip = TEXT.previewKindTip[kind.key] })
        b:SetPoint("LEFT", kindDrop, "RIGHT", KIND_PREVIEW_GAP, 0)
        b:Hide()
        kindPreviews[kind.key] = b
    end
    -- The chosen area's rows, in a scroll frame that clips them to the tab; its bar shows only when needed.
    local scroll = CreateFrame("ScrollFrame", "CowfeeRaidToolsAlertSettingsScroll", pf, "UIPanelScrollFrameTemplate")
    UI:SkinScrollBar(scroll.ScrollBar)
    scroll.scrollBarHideable = true -- the template hides the bar when nothing scrolls
    scroll:SetPoint("TOPLEFT", RIGHT_X, -ROWS_TOP)
    panel = CRT.AlertAreas.Panel(scroll, refresh)
    -- as wide as the rows and the (?) after a control, so the scroll frame never clips one
    local width = panel.fullWidth or panel.frame:GetWidth()
    panel.frame:SetWidth(width)
    scroll:SetSize(width, TAB_H - ROWS_TOP - ROWS_BOTTOM)
    scroll:SetScrollChild(panel.frame)
    rowsScroll = scroll

    pf:SetScript("OnShow", function()
        show(selected)
        refresh()
    end)
    Notes:OnChange(refresh)
    show(selected)
end

-- Built into the Alerts tab by Notes/Page.lua. Select(key) picks the note callout ("callout") or an area
-- ("icons", "texts", "bars", "circles" or "timeline") for when the tab shows, and shows it at once if the
-- tab is built.
CRT.NoteAlertsTab = {
    Build = build,
    Select = function(key)
        selected = key
        if panel then
            show(key)
        end
    end,
}
