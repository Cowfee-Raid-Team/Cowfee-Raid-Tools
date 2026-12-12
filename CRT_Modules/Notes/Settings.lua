local ADDON, CRT = ...

-- The Notes settings tab of the Raid Notes page (Notes/Page.lua builds it into its tab): one column for each
-- of the three note windows (timers, assignments, personal note), who to accept shared notes from, how the
-- Notes tab lists them, and assignment highlights (Highlights/Settings.lua builds its section). The note callout (its timing, look and voice) and where your note lines show are on
-- the Alert settings tab (Notes/AlertsTab.lua, Notes/Alert.lua). Unlocked windows can be dragged and resized by
-- hand, and their position and size are saved per player.

local Notes = CRT.Notes
local UI = CRT.UI

-- Every word on this tab, in one place so the wording is easy to change. Keep the keys, change the
-- text in quotes, save, and /reload.
local TEXT = CRT.Locale("Notes.Settings", {
    hint = {
        { "Locked", "untick it to drag a window and resize it from its corner, then lock it so clicks pass through." },
        { "Keep up when empty", "leaves a window on screen with nothing to show." },
        { "Preview note windows", "shows all three with sample text; the button under each window shows just that one." },
    },

    -- The three window columns.
    timers = "Timers",
    assignments = "Assignments",
    personal = "Personal note",
    show = "Show this window",
    -- why a greyed control can't be used (UX rule 5), on its tooltip
    hiddenWhy = "Tick Show this window above to change this.",
    locked = "Locked (clicks pass through)",
    keepEmpty = "Keep up when empty",
    hidePassed = "Hide lines once passed",
    onlyMe = "Show only me",
    fontSize = "Font size",
    windowAlpha = "Window alpha",
    backgroundAlpha = "Background",
    font = "Font",
    align = "Align",

    -- All three note windows.
    allWindows = "All note windows",
    allWindowsHelp = "Settings for the Timers, Assignments and Personal note windows together. Show outside of raid: tick it to show all three outside a raid instance too; off, they show only in a raid. A preview still shows them.",
    showOutsideRaid = "Show outside of raid",
    previewAll = "Preview note windows",
    previewAllTip = "Shows the Timers, Assignments and Personal note windows with sample text so you can drag and resize them. Other previews stay as they are.",
    previewTimers = "Preview timers",
    previewAssignments = "Preview assignments",
    previewPersonal = "Preview personal note",
    previewOneTip = "Shows the %s window with sample text so you can drag and resize it.",

    -- Sharing.
    sharing = "Sharing",
    trustedOnly = "Only accept notes from leader or assistants",
    autoAccept = "Accept healers' cooldown changes automatically",
    autoAcceptHelp = "For the raid leader and assistants. Healers can move their own cooldowns on the Timeline's "
        .. "Healer CDs (Timeline > Review > Pop out > Healer CDs) and send them to you; they show under Proposed changes there. Ticked, a change from a group "
        .. "member about their own line is written into the raid note at once. A change to a line you changed since "
        .. "always waits. Share the note afterwards as usual.",
    notesList = "Notes list",
    listStyle = "Show notes",
    listHelp = {
        "How the Notes tab lists notes.",
        { "Grouped headings", "puts every note under its difficulty." },
        { "Dropdown and Chips", "show one difficulty at a time, picked above the list." },
    },
    grouped = "Grouped headings",
    dropdown = "Dropdown",
    chips = "Chips",
})

-- Four columns across the page (UI.PAGE_W), under All note windows: the three note windows, COLUMN_W
-- each, then Sharing and Notes list in what is left. A slider row is 4 + labelWidth + 5 + width + its value
-- (about 44).
local COLUMN_W = math.floor((UI.PAGE_W - 16) / 4)
local FOURTH_X = 8 + 3 * COLUMN_W + 10
local FOURTH_W = UI.PAGE_W - 8 - FOURTH_X
-- All note windows comes first, at the top left; the columns start ALL_H under it: its heading and
-- its check box (20 apart, as in every section), then the 36 a section leaves before the next heading.
local TOP, ALL_H = -14, 56
-- Each window's preview key, as Notes/Window.lua registers it.
local WINDOWS = {
    -- highlights: the window's key in CRTDB.highlights.windows
    { key = "window", highlights = "timers", title = TEXT.timers, preview = "note-timers", previewLabel = TEXT.previewTimers },
    { key = "assignments", highlights = "assignments", title = TEXT.assignments, preview = "note-assignments", previewLabel = TEXT.previewAssignments },
    { key = "personal", highlights = "personal", title = TEXT.personal, preview = "note-personal", previewLabel = TEXT.previewPersonal },
}
local ALL_PREVIEWS = { WINDOWS[1].preview, WINDOWS[2].preview, WINDOWS[3].preview }
-- A column's rows, from its heading down (buildColumn): Show, Use highlights, Locked and Keep up when empty 24 apart, the
-- timers window's two more, then the sliders, the font list and Align under it. Each window's preview button sits
-- under the timers column's last row, so the three line up.
local ROW_H = 24
local COLUMN_ROWS_Y = 116 -- the rows after Show, Use highlights, Locked and Keep up when empty, under the heading
local FONT_GAP = 88      -- the font list, under the first slider: the three sliders 28 apart and a gap
local ALIGN_GAP = UI.CONTROL_ROW_H or 32 -- Align, a dropdown row under the font list
local FONT_ROW_Y = COLUMN_ROWS_Y + 2 * ROW_H + FONT_GAP -- the timers column's font list, under its heading
local PREVIEW_ROW_Y = FONT_ROW_Y + ALIGN_GAP + 36   -- the window preview buttons, under Align
local HIGHLIGHTS_Y = 160 -- the fourth column's Highlights section, under Notes list

local ALIGNS = { LEFT = true, CENTER = true, RIGHT = true }

local WHITE = { 1, 1, 1 }
local GREY = { 0.5, 0.5, 0.5 }

local page
local controls = {}

local function setting(key, field)
    return function()
        return Notes:WindowSettings(key)[field]
    end, function(value)
        Notes:Set(key, field, value)
    end
end

-- Greys a label out, for a control that can't be used right now.
local function greyOut(label, on)
    local c = on and WHITE or GREY
    label:SetTextColor(c[1], c[2], c[3])
end

-- enabledIf, when given, returns whether a control can be used, and why not (ok, reason). While it is not ok the
-- control is greyed out and can't be changed, such as a hidden window's rows, and hovering it says the reason.
-- enabledIf comes before getter and setter, which must be last (see makeNumber). Pass nil when the
-- box never greys out.
local function makeCheck(parent, x, y, label, enabledIf, getter, setter)
    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetSize(24, 24)
    check:SetPoint("TOPLEFT", x, y)
    local text = parent:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    text:SetPoint("LEFT", check, "RIGHT", 2, 0)
    -- wraps inside its column rather than running into the next one
    text:SetWidth(COLUMN_W - 30)
    text:SetJustifyH("LEFT")
    text:SetText(label)
    check.label = text -- UI.HelpRight follows it
    check:SetScript("OnClick", function(self)
        setter(self:GetChecked() and true or false)
    end)
    check.refresh = function()
        check:SetChecked(getter() and true or false)
        if enabledIf then
            local on, reason = UI.Usable(enabledIf)
            check:SetEnabled(on)
            greyOut(text, on)
            check.why:Set(on, reason)
        end
    end
    if enabledIf then
        check.why = UI.DisabledCover(check, function()
            return label
        end, text)
        check.why.state = enabledIf
    end
    controls[#controls + 1] = check
    return check, text
end

-- A number setting as an Edit Mode style slider. opts: low and high (the range), labelWidth and
-- width (default 100 and 76, to fit a column), format (the text beside the bar) and enabledIf.
-- getter and setter come last because setting() returns both: Lua only passes every
-- return value of a call when it is the last argument, so in the middle the setter is lost.
local function makeNumber(parent, x, y, label, opts, getter, setter)
    local row = UI.Slider(parent, label, {
        min = opts.low,
        max = opts.high,
        step = 1,
        labelWidth = opts.labelWidth or 100,
        width = opts.width or 76,
        format = opts.format,
        enabledIf = opts.enabledIf,
        get = getter,
        set = setter,
    })
    row:SetPoint("TOPLEFT", x + 4, y)
    controls[#controls + 1] = row
    return row
end

local function percent(v)
    return (v or 0) .. "%"
end

local function heading(parent, x, y, text)
    local fs = parent:CreateFontString(nil, "OVERLAY", "CRTFontNormal")
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetText(text)
    return fs
end

local function refresh()
    if not page or not page:IsShown() then
        return
    end
    for _, control in ipairs(controls) do
        control.refresh()
    end
end

local function buildColumn(pf, index, def, top)
    local x = 8 + (index - 1) * COLUMN_W
    local title = heading(pf, x, top, def.title)
    if index == 1 then
        UI.HelpRight(title, "Note windows", TEXT.hint)
    end

    -- Everything below Show this window greys out while the window is hidden.
    local function shown()
        if Notes:WindowSettings(def.key).shown then
            return true
        end
        return false, TEXT.hiddenWhy
    end
    local show = makeCheck(pf, x - 4, top - 20, TEXT.show, nil, setting(def.key, "shown"))
    -- Start here's window links spotlight it, by the window's key (UI:RegisterSpot, UI/Spotlight.lua)
    if UI.RegisterSpot then
        UI:RegisterSpot("notes", def.key, show)
    end
    -- Use highlights (Highlights/Settings.lua), right under Show this window
    if CRT.HighlightsSettings then
        CRT.HighlightsSettings.WindowCheck(pf, x - 4, top - 20 - ROW_H, def.highlights, shown,
            { check = makeCheck, refresh = refresh }, COLUMN_W - 30)
    end
    makeCheck(pf, x - 4, top - 20 - 2 * ROW_H, TEXT.locked, shown, setting(def.key, "locked"))
    makeCheck(pf, x - 4, top - 20 - 3 * ROW_H, TEXT.keepEmpty, shown, setting(def.key, "keepEmpty"))
    local y = top - COLUMN_ROWS_Y
    if def.key == "window" then
        makeCheck(pf, x - 4, y, TEXT.hidePassed, shown, setting(def.key, "hidePassed"))
        makeCheck(pf, x - 4, y - ROW_H, TEXT.onlyMe, shown, setting(def.key, "onlyMe"))
        y = y - 2 * ROW_H
    end
    makeNumber(pf, x, y, TEXT.fontSize, { low = 8, high = 32, enabledIf = shown }, setting(def.key, "fontSize"))
    makeNumber(pf, x, y - 28, TEXT.windowAlpha, { low = 10, high = 100, format = percent, enabledIf = shown }, setting(def.key, "alpha"))
    makeNumber(pf, x, y - 56, TEXT.backgroundAlpha, { low = 0, high = 100, format = percent, enabledIf = shown }, setting(def.key, "bgAlpha"))

    -- Read each time the menu opens, so fonts shared by other addons appear.
    local function fonts()
        local out = { { key = "default", label = "Game default" } }
        for _, f in ipairs(CRT:FontList()) do
            out[#out + 1] = { key = f.name, label = f.name }
        end
        return out
    end
    local font = UI.Dropdown(pf, TEXT.font, {
        options = fonts,
        labelWidth = 40,
        width = COLUMN_W - 64,
        get = function()
            return Notes:WindowSettings(def.key).font or "Friz Quadrata"
        end,
        set = function(name)
            Notes:Set(def.key, "font", name)
        end,
        enabledIf = shown,
    })
    font:SetPoint("TOPLEFT", x, y - FONT_GAP)
    controls[#controls + 1] = font

    -- Align: where the window's lines and title sit (Notes/Window.lua); Left for anything else saved. The choices
    -- are the alert texts' own (Alerts/Areas.lua, loaded after this file, so read when the menu opens).
    local align = UI.Dropdown(pf, TEXT.align, {
        options = function()
            return CRT.AlertAreas.ALIGN_OPTIONS
        end,
        labelWidth = 40,
        width = COLUMN_W - 64,
        get = function()
            local value = Notes:WindowSettings(def.key).align
            return ALIGNS[value] and value or "LEFT"
        end,
        set = function(key)
            Notes:Set(def.key, "align", key)
        end,
        enabledIf = shown,
    })
    align:SetPoint("TOPLEFT", x, y - FONT_GAP - ALIGN_GAP)
    controls[#controls + 1] = align

    local preview = UI.PreviewButton(pf, def.previewLabel, { def.preview },
        { tooltip = format(TEXT.previewOneTip, def.title) })
    preview:SetPoint("TOPLEFT", x, top - PREVIEW_ROW_Y)
end

local function build(pf)
    page = pf

    -- one switch for all three note windows
    local allTitle = heading(pf, 8, TOP, TEXT.allWindows)
    UI.HelpRight(allTitle, TEXT.allWindows, TEXT.allWindowsHelp)
    makeCheck(pf, 4, TOP - 20, TEXT.showOutsideRaid, nil, function()
        return Notes:ShowOutsideRaid()
    end, function(value)
        Notes:Set(nil, "showOutsideRaid", value)
    end)
    -- all three windows' previews, in the second column beside the check box
    local previewAll = UI.PreviewButton(pf, TEXT.previewAll, ALL_PREVIEWS, { tooltip = TEXT.previewAllTip })
    previewAll:SetPoint("TOPLEFT", 8 + COLUMN_W, TOP - 20)
    local top = TOP - ALL_H

    -- The three note windows.
    for index, def in ipairs(WINDOWS) do
        buildColumn(pf, index, def, top)
    end

    -- Sharing, then how the Notes tab lists the notes, in the fourth column. The note callout's timing and
    -- voice moved to its own entry on Alert settings > Configuration (Notes/Alert.lua).
    local x = FOURTH_X
    heading(pf, x, top, TEXT.sharing)
    makeCheck(pf, x - 4, top - 20, TEXT.trustedOnly, nil, function()
        return Notes:TrustedOnly()
    end, function(value)
        Notes:Set(nil, "trustedOnly", value)
    end)
    -- healers' cooldown changes sent from Healer CDs (Notes/Proposals.lua)
    local auto, autoText = makeCheck(pf, x - 4, top - 56, TEXT.autoAccept, nil, function()
        return CRT.NoteProposals and CRT.NoteProposals.AutoAccept() or false
    end, function(value)
        Notes:Set(nil, "autoAcceptCooldowns", value)
    end)
    autoText:SetWidth(COLUMN_W - 30 - UI.HELP_SIZE - UI.HELP_GAP) -- room for its (?)
    UI.HelpRight(auto, TEXT.autoAccept, TEXT.autoAcceptHelp)

    local listTitle = heading(pf, x, top - 92, TEXT.notesList)
    UI.HelpRight(listTitle, TEXT.notesList, TEXT.listHelp)
    local styleRow = UI.Dropdown(pf, TEXT.listStyle, {
        options = { { key = "grouped", label = TEXT.grouped }, { key = "dropdown", label = TEXT.dropdown }, { key = "chips", label = TEXT.chips } },
        labelWidth = 80,
        width = FOURTH_W - 85,
        get = function()
            return Notes:ListStyle()
        end,
        set = function(key)
            Notes:SetListStyle(key)
        end,
    })
    styleRow:SetPoint("TOPLEFT", x, top - 114)
    controls[#controls + 1] = styleRow

    -- Highlights: assignment highlights' own section (Highlights/Settings.lua), under Notes list
    if CRT.HighlightsSettings then
        local section = CRT.HighlightsSettings.Build(pf, x, top - HIGHLIGHTS_Y, FOURTH_W,
            { check = makeCheck, heading = heading, refresh = refresh })
        controls[#controls + 1] = section
        -- Start here's Assignment highlights link spotlights its switch (UI:RegisterSpot, UI/Spotlight.lua)
        if UI.RegisterSpot then
            UI:RegisterSpot("notes", "highlights", section.enable)
        end
    end

    pf:SetScript("OnShow", refresh)
    Notes:OnChange(refresh)
end

-- Built into the Notes settings tab by Notes/Page.lua.
CRT.NoteSettings = { Build = build }
