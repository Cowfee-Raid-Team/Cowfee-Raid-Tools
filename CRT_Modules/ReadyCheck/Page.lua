local ADDON, CRT = ...

-- The Ready Check page. Checking the group is done in the ready check window (/crt check), where a
-- shift-click on a heading posts that column to chat. The page's tabs:
--   Window          the ready check window: when it opens and which columns it shows
--   Your bar        your own consumables bar (Consumables/Page.lua)
--   Reminders       the leader's view of everyone's ready check reminders (JobsTab.lua), only while its setting is on
--   Settings        the automatic report (printed to you, or posted), what counts, and whether
--                   your bar shows
-- Like every page, its general settings are on a Settings tab, last.

local Report = CRT.RaidReport
local UI = CRT.UI

-- The page's preview buttons: Settings previews both its displays, the Window tab the ready check window.
-- Your bar's own is on that tab (Consumables/Page.lua).
local TEXT = CRT.Locale("ReadyCheck.Page", {
    previewAll = "Preview ready check",
    previewAllTip = "Shows the ready check window and your consumables bar on screen so you can drag them into place. Other previews stay as they are.",
    previewWindow = "Preview window",
    previewWindowTip = "Shows the ready check window on screen so you can drag it into place. It stays until you stop it.",
    lock = "Lock the window in place",
    lockTip = "Unlocked, drag the window anywhere during a ready check. Locked, it only moves in Previews.",
    hold = "Keep it open while my mouse is over it",
    holdTip = "Past its seconds, the window stays while your mouse is over it, and closes a second after you move away. A pull timer's fade stops while your mouse is over it.",
    opacity = "Background opacity",
    opacityTip = "How solid the window's background is. 100% is solid; lower lets the game show through. Text, icons and the class color bars never fade.",
    border = "Show a border",
    nameAlign = "Name align",
    -- why a greyed control can't be used (UX rule 5), on its tooltip
    autoWhy = "Tick Report automatically on a ready check first.",
    earlyWhy = "Tick Report who starts the fight before the pull timer ends first.",
    barWhy = "Tick Show my bar on a ready check first.",
    wipWhy = "Not ready yet. It comes in a later version.",
    windowWhy = "Tick Open the window on a ready check first.",
    leaderTitle = "Leader view",
    leader = "Leader view of ready check reminders",
    leaderTip = "Adds a Reminders tab to this page: every player's ready check reminders from the raid note, and whether their CRT showed them on the last ready check.",
})
-- The Window tab's right column: Sort players by, Name align under it (a dropdown row apart), then Class color bar,
-- and the Lock, Keep it open and Show a border boxes under it, 24 apart.
local WINDOW_SORT_Y = -8
local WINDOW_NAME_ALIGN_Y = WINDOW_SORT_Y - (UI.CONTROL_ROW_H or 32)
local WINDOW_CLASS_BARS_Y = WINDOW_NAME_ALIGN_Y - 36
local WINDOW_LOCK_Y = WINDOW_CLASS_BARS_Y - 24
-- The Window tab's left column: the Background opacity slider (an Edit Mode style row, 32 high) under Size %, its
-- label as wide as the number boxes' so its bar starts where they do; then the Columns line, the sample copy under it
-- and the button row under the sample.
local WINDOW_OPACITY = { y = -138, labelWidth = 185, width = 100 }
local WINDOW_COLUMNS_Y = -180
local WINDOW_SAMPLE_Y = WINDOW_COLUMNS_Y - 22
local WINDOW_BUTTONS_Y = WINDOW_COLUMNS_Y - 24 - 150
local PREVIEW_KEYS = { "readycheckwindow", "consumables" }
-- Where the preview buttons sit: Settings', under its last check box in the left column; the Window tab's, at the
-- end of its button row.
local AUTO_PREVIEW_Y = -370
local BUTTON_GAP = 8

local TABS = {
    { key = "window", label = "Window" },
    { key = "bar", label = "Your bar" },
    { key = "jobs", label = "Reminders" }, -- only while jobs.leader is on (tabShown)
    { key = "auto", label = "Settings" },
}
local OUTPUTS = { { key = "self", label = "Only me" }, { key = "raid", label = "Raid chat" }, { key = "officer", label = "Officer chat" } }
local WARNS = { { key = 0, label = "Off" }, { key = 5, label = "5 min" }, { key = 10, label = "10 min" } }

local ROW_H = 34

local page
local tabButtons, tabFrames, built = {}, {}, {}
local tabFlow
local controls = {}
local refresh

local function settings()
    return CRT.db.readycheck
end

-- Whether a tab is offered: Reminders only while the leader view is on.
local function tabShown(key)
    return key ~= "jobs" or (settings().jobs or {}).leader == true
end

-- Names a switch for Start here's links (UI:RegisterSpot, UI/Spotlight.lua): "auto", "earlyPull", "bar", "window".
local function spot(key, control)
    if UI.RegisterSpot then
        UI:RegisterSpot("readycheck", key, control)
    end
    return control
end

local function tooltip(frame, title, body)
    frame:SetScript("OnEnter", function(self)
        UI.TooltipOwner(GameTooltip, self, "ANCHOR_TOP")
        GameTooltip:SetText(title, 1, 1, 1)
        GameTooltip:AddLine(body, 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
end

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

local function label(parent, text, font)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "CRTFontNormal")
    fs:SetText(text)
    fs:SetJustifyH("LEFT")
    return fs
end

-- enabledIf, when given, returns whether the box can be used, and why not (ok, reason). While it is not ok the box is
-- greyed out and can't be clicked, because the setting it depends on is off, and hovering it says the reason.
local function makeCheck(parent, x, y, text, field, sub, enabledIf)
    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetSize(24, 24)
    check:SetPoint("TOPLEFT", x, y)
    local fs = label(parent, text, "CRTFontSmall")
    fs:SetPoint("LEFT", check, "RIGHT", 2, 0)
    -- sub is a key of CRTDB.readycheck, or a function returning the table that holds field.
    local function holder()
        if type(sub) == "function" then
            return sub()
        end
        return sub and settings()[sub] or settings()
    end
    check:SetScript("OnClick", function(self)
        holder()[field] = self:GetChecked() and true or false
        CRT.ReadyCheckWindow:Apply()
        refresh()
    end)
    check.refresh = function()
        check:SetChecked(holder()[field] and true or false)
        if enabledIf then
            local on, reason = UI.Usable(enabledIf)
            check:SetEnabled(on)
            local c = on and 1 or 0.5
            fs:SetTextColor(c, c, c)
            check.why:Set(on, reason)
        end
    end
    if enabledIf then
        check.why = UI.DisabledCover(check, function()
            return text
        end, fs)
        check.why.state = enabledIf
    end
    check.label = fs
    controls[#controls + 1] = check
    return check
end

-- A dropdown for one setting, in the Edit Mode style (UI/Controls.lua).
-- holder optionally returns the table that holds field, by default CRTDB.readycheck.
local function makeDropdown(parent, x, y, text, field, choices, holder, labelWidth, width, enabledIf)
    holder = holder or settings
    local row = UI.Dropdown(parent, text, {
        options = choices,
        labelWidth = labelWidth,
        width = width,
        enabledIf = enabledIf,
        get = function()
            return holder()[field]
        end,
        set = function(key)
            holder()[field] = key
            CRT.ReadyCheckWindow:Apply()
            refresh()
        end,
    })
    row:SetPoint("TOPLEFT", x, y)
    controls[#controls + 1] = row
    return row
end

-- Settings tab: Ready check reminders (ReadyCheck/Jobs.lua) -----------------------------------------------------
-- Their own group in the right column, under the Early Pull Checker: the switch with Preview beside it, then Seconds
-- and Size.

local JOBS_TEXT = CRT.Locale("ReadyCheck.Page.Jobs", {
    title = "Ready check reminders",
    help = {
        "Your own jobs for the pull, shown big in the middle of your screen on a ready check.",
        { "Where they come from", "the raid note. The raid leader writes a line like tag:Abu;assign:Pick up egg: Melee edge; and only the players it names see it." },
        { "How long", "they stay for Seconds, even after you click Ready. A pull timer or combat hides them sooner. Right-click them to hide them." },
        "Preview shows yours for the current note, or a sample, so you can drag them into place.",
    },
    call = "Show my ready check reminders",
    seconds = "Seconds",
    size = "Size",
    preview = "Preview",
    previewTip = "Shows your ready check reminders for the current note, or a sample line when you have none, so you can drag them into place. They stay until you stop it.",
    why = "Tick Show my ready check reminders first.",
})
-- y -316 to -430 of the right column: under the Early Pull Checker's Post to row (to -308); the leader's tab's rows follow
local JOBS = { x = 404, y = -316, labelWidth = 70, width = 150 }

local function buildJobs(f)
    local function jobs()
        return settings().jobs
    end
    local function callOn()
        return jobs().call and true or false, JOBS_TEXT.why
    end
    local function apply()
        if CRT.ReadyJobs then
            CRT.ReadyJobs:Apply()
        end
    end
    local title = label(f, JOBS_TEXT.title)
    title:SetPoint("TOPLEFT", JOBS.x, JOBS.y)
    UI.HelpRight(title, JOBS_TEXT.title, JOBS_TEXT.help)
    local call = spot("jobs", makeCheck(f, JOBS.x - 4, JOBS.y - 20, JOBS_TEXT.call, "call", jobs))
    local seconds = UI.Slider(f, JOBS_TEXT.seconds, {
        min = 3, max = 20, step = 1, labelWidth = JOBS.labelWidth, width = JOBS.width, enabledIf = callOn,
        format = function(v)
            return (v or 0) .. "s"
        end,
        get = function()
            return jobs().seconds
        end,
        set = function(v)
            jobs().seconds = math.floor(v + 0.5)
        end,
    })
    seconds:SetPoint("TOPLEFT", JOBS.x + 24, JOBS.y - 48)
    controls[#controls + 1] = seconds
    local size = UI.Slider(f, JOBS_TEXT.size, {
        min = 0.6, max = 2.0, step = 0.1, labelWidth = JOBS.labelWidth, width = JOBS.width, enabledIf = callOn,
        format = function(v)
            return math.floor((v or 1) * 100 + 0.5) .. "%"
        end,
        get = function()
            return jobs().size
        end,
        set = function(v)
            jobs().size = math.floor(v * 100 + 0.5) / 100
            apply()
        end,
    })
    size:SetPoint("TOPLEFT", JOBS.x + 24, JOBS.y - 48 - (UI.CONTROL_ROW_H or 32))
    controls[#controls + 1] = size
    local preview = UI.PreviewButton(f, JOBS_TEXT.preview, { "readyjobs" }, { tooltip = JOBS_TEXT.previewTip, enabledIf = callOn })
    preview:SetPoint("LEFT", call.label, "RIGHT", 12, 0)
    controls[#controls + 1] = preview
end

-- Settings tab (the automatic report) ------------------------------------------------------------

local function buildAuto(f)
    spot("auto", makeCheck(f, 4, -8, "Report automatically on a ready check", "auto"))
    -- These three only matter for the automatic report.
    local function autoOn()
        return settings().auto and true or false, TEXT.autoWhy
    end
    makeCheck(f, 28, -32, "Also on a pull timer", "onPull", nil, autoOn)
    makeCheck(f, 28, -56, "Only in raids", "raidsOnly", nil, autoOn)
    makeCheck(f, 28, -80, "Not in Raid Finder", "notLFR", nil, autoOn)
    local postTo = makeDropdown(f, 32, -100, "Post to", "output", OUTPUTS, nil, 70, 170)
    UI.HelpRight(postTo, "Who posts the report", "The report goes to chat only from whoever started the ready check or pull timer, so it is posted once; everyone else sees it in their own chat. Shift-clicked headings in the ready check window post here too.")

    local include = label(f, "Include in the report")
    include:SetPoint("TOPLEFT", 8, -144)
    for i, check in ipairs(Report.CHECKS) do
        local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
        makeCheck(f, 4 + col * 200, -166 - row * 24, check.label, check.key, "include")
    end

    local counts = label(f, "What counts")
    counts:SetPoint("TOPLEFT", 8, -224)
    UI.HelpRight(counts, "What counts", {
        { "Food", "any food buff counts." },
        { "Flasks", "lower quality flasks are flagged only once they are in the built-in list." },
        { "Not available", "potions and healthstones used in the last fight, and other players' weapon oils and armour kits." },
    })
    makeDropdown(f, 8, -240, "Flask and oil expiring warning", "flaskWarn", WARNS, nil, 200, 170)
    makeCheck(f, 4, -274, "Count a lower quality flask as a problem", "lowFlask")
    local lock = makeCheck(f, 4, -304, "Lock my Ready button until everyone has my raid buff", "buffLock")
    local fade = makeCheck(f, 4, -334, "Fade out my bar and the ready check window on a pull timer", "fadeOnPull")
    UI.HelpRight(fade, "Fade on a pull timer", "When anyone starts a pull timer, your bar and the ready check window fade out over 2 seconds. They come back on the next ready check; a preview keeps them up.")
    local previewAll = UI.PreviewButton(f, TEXT.previewAll, PREVIEW_KEYS, { tooltip = TEXT.previewAllTip })
    previewAll:SetPoint("TOPLEFT", 8, AUTO_PREVIEW_Y)
    -- Early Pull Checker, its own section in the right column under Your bar (below the include
    -- checkboxes, which run under both columns).
    local earlyTitle = label(f, "Early Pull Checker")
    earlyTitle:SetPoint("TOPLEFT", 404, -230)
    UI.HelpRight(earlyTitle, "Early Pull Checker", "While a pull timer counts down, CRT watches who enters combat and who cast just before. If the fight starts more than half a second early, it reports the first players in combat and the last casts. Only their names and times show, since the game hides other players' spells.")
    spot("earlyPull", makeCheck(f, 400, -250, "Report who starts the fight before the pull timer ends", "earlyPull"))
    makeDropdown(f, 428, -276, "Post to", "earlyPullOutput", OUTPUTS, nil, 70, 170, function()
        return settings().earlyPull and true or false, TEXT.earlyWhy
    end)
    UI.HelpRight(lock, "Ready button lock", "When a ready check starts and someone is missing your class's raid buff, your Ready button is greyed out until they have it; hover it to see who. Hold Shift and click Ready to ready anyway; it also unlocks by itself after 10 seconds.")

    -- Your bar, top right. The bar itself is arranged on the Your bar tab.
    local Consumables = CRT.Consumables
    local function bar()
        return CRT.db.consumables
    end
    local barTitle = label(f, "Your bar")
    barTitle:SetPoint("TOPLEFT", 404, -12)
    UI.HelpRight(barTitle, "Your bar", {
        "Your own row of consumable icons on a ready check. Arrange it on the Your bar tab.",
        { "Not when I start the ready check", "a raid leader who starts the check usually has no need to see it." },
    })
    spot("bar", makeCheck(f, 400, -32, "Show my bar on a ready check", "enabled", bar))
    makeCheck(f, 424, -56, "Not when I start the ready check", "notStarter", bar, function()
        return bar().enabled and true or false, TEXT.barWhy
    end)

    local warn = label(f, "Warn under", "CRTFontSmall")
    warn:SetPoint("TOPLEFT", 404, -88)
    local lowEdit = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    lowEdit:SetAutoFocus(false)
    lowEdit:SetFontObject(CRTFontHighlight)
    lowEdit:SetNumeric(true)
    lowEdit:SetMaxLetters(3)
    lowEdit:SetSize(40, 20)
    lowEdit:SetPoint("LEFT", warn, "RIGHT", 10, 0)
    lowEdit:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    lowEdit:SetScript("OnEscapePressed", function(self)
        self:SetText(tostring(Consumables:LowMinutes()))
        self:ClearFocus()
    end)
    lowEdit:SetScript("OnEditFocusLost", function(self)
        Consumables:SetLowMinutes(self:GetText())
        self:SetText(tostring(Consumables:LowMinutes()))
    end)
    lowEdit.refresh = function()
        if not lowEdit:HasFocus() then
            lowEdit:SetText(tostring(Consumables:LowMinutes()))
        end
    end
    controls[#controls + 1] = lowEdit
    local minutes = label(f, "minutes left", "CRTFontSmall")
    minutes:SetPoint("LEFT", lowEdit, "RIGHT", 6, 0)
    UI.HelpRight(minutes, "Warn under", "An icon gets a clock and a moving dashed edge when its buff or weapon oil has less time left than this, 1 to 240 minutes.")

    -- Work in progress: shown but greyed out until the cauldron flasks' and an unlimited rune's
    -- item IDs are in the built-in list (the season pack's GameIDs.lua).
    local function wip()
        return false, TEXT.wipWhy
    end
    local cauldron = makeCheck(f, 400, -112, "Flasks from a cauldron only (WIP)", "cauldronOnly", bar, wip)
    UI.HelpRight(cauldron, "Coming soon", {
        { "Flasks from a cauldron only", "clicking the flask icon would use only a raid cauldron's Fleeting flasks." },
        { "Unlimited augment rune only", "the rune icon would use only a rune that isn't used up." },
        "Both wait for their item IDs.",
    })
    makeCheck(f, 400, -136, "Unlimited augment rune only (WIP)", "unlimitedRune", bar, wip)
    buildJobs(f)

    -- Leader view: the Reminders tab (JobsTab.lua), its own group at the bottom of the right column, under Ready check
    -- reminders (whose Size row ends at JOBS.y - 112), to -484 of the tab's 494.
    local leaderTitle = label(f, TEXT.leaderTitle)
    leaderTitle:SetPoint("TOPLEFT", JOBS.x, JOBS.y - 124)
    local leader = makeCheck(f, JOBS.x - 4, JOBS.y - 144, TEXT.leader, "leader", function()
        return settings().jobs
    end)
    UI.HelpRight(leader, TEXT.leader, TEXT.leaderTip)
end

-- Window tab -------------------------------------------------------------------------------------

local function windowSettings()
    return settings().window
end

local function makeNumber(parent, x, y, text, field, low, high)
    local fs = label(parent, text, "CRTFontSmall")
    fs:SetPoint("TOPLEFT", x, y - 4)
    local edit = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    edit:SetAutoFocus(false)
    edit:SetFontObject(CRTFontHighlight)
    edit:SetNumeric(true)
    edit:SetMaxLetters(3)
    edit:SetSize(44, 20)
    edit:SetPoint("TOPLEFT", x + 190, y - 2)
    edit:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    edit:SetScript("OnEditFocusLost", function(self)
        local value = tonumber(self:GetText())
        if value then
            windowSettings()[field] = math.max(low, math.min(high, math.floor(value)))
            CRT.ReadyCheckWindow:Apply()
        end
        self:SetText(tostring(windowSettings()[field]))
    end)
    edit.refresh = function()
        if not edit:HasFocus() then
            edit:SetText(tostring(windowSettings()[field]))
        end
    end
    controls[#controls + 1] = edit
end

local function buildWindow(f)
    spot("window", makeCheck(f, 4, -16, "Open the window on a ready check", "enabled", windowSettings))
    -- Only the automatic opening checks who you are, so this depends on the box above.
    makeCheck(f, 28, -40, "Only when I'm the raid leader or an assistant", "leadOnly", windowSettings, function()
        return windowSettings().enabled and true or false, TEXT.windowWhy
    end)
    makeCheck(f, 28, -64, "Only raid buff columns my group can give", "groupBuffsOnly", windowSettings)
    makeDropdown(f, 400, WINDOW_SORT_Y, "Sort players by", "sort", CRT.ReadyCheckWindow.SORTS, windowSettings, 100, 150)
    -- the alert texts' Left / Center / Right (Alerts/Areas.lua, loaded after this file, so read when the menu opens);
    -- anything else saved reads Left
    local nameAlign = UI.Dropdown(f, TEXT.nameAlign, {
        options = function()
            return CRT.AlertAreas.ALIGN_OPTIONS
        end,
        labelWidth = 100,
        width = 150,
        get = function()
            return CRT.ReadyCheckWindow.NameAlign()
        end,
        set = function(key)
            windowSettings().nameAlign = key
            CRT.ReadyCheckWindow:Apply()
            refresh()
        end,
    })
    nameAlign:SetPoint("TOPLEFT", 400, WINDOW_NAME_ALIGN_Y)
    controls[#controls + 1] = nameAlign
    makeCheck(f, 396, WINDOW_CLASS_BARS_Y, "Class color bar behind each row", "classBars", windowSettings)
    -- How the open window moves and closes: only while it opens at all.
    local function windowOn()
        return windowSettings().enabled and true or false, TEXT.windowWhy
    end
    local lock = makeCheck(f, 396, WINDOW_LOCK_Y, TEXT.lock, "locked", windowSettings, windowOn)
    UI.HelpRight(lock, TEXT.lock, TEXT.lockTip)
    local hold = makeCheck(f, 396, WINDOW_LOCK_Y - 24, TEXT.hold, "holdOnHover", windowSettings, windowOn)
    UI.HelpRight(hold, TEXT.hold, TEXT.holdTip)
    -- The look styles every way the window opens (Show it now, /crt check), so it is never greyed out.
    makeCheck(f, 396, WINDOW_LOCK_Y - 48, TEXT.border, "border", windowSettings)
    makeNumber(f, 32, -90, "Seconds open (5 to 120)", "seconds", 5, 120)
    makeNumber(f, 32, -114, "Size % (50 to 150)", "scale", 50, 150)
    -- Applies as it moves: it fades the window and the copy below, never resizes the page.
    local opacity = UI.Slider(f, TEXT.opacity, {
        min = 0,
        max = 100,
        step = 1,
        labelWidth = WINDOW_OPACITY.labelWidth,
        width = WINDOW_OPACITY.width,
        format = function(v)
            return v .. "%"
        end,
        get = function()
            return windowSettings().opacity
        end,
        set = function(v)
            windowSettings().opacity = v
            CRT.ReadyCheckWindow:Apply()
        end,
    })
    opacity:SetPoint("TOPLEFT", 32, WINDOW_OPACITY.y)
    UI.HelpRight(opacity, TEXT.opacity, TEXT.opacityTip)
    controls[#controls + 1] = opacity

    local Window = CRT.ReadyCheckWindow
    local cols = label(f, "Columns: drag a heading to move it, click it to show or hide it.")
    cols:SetPoint("TOPLEFT", 8, WINDOW_COLUMNS_Y)
    cols:SetWordWrap(false)
    UI.HelpRight(cols, "The ready check window", {
        "A table of every player's ready answer, consumables and raid buffs. It opens on a ready check (or with /crt check) and closes after the time set here, or on a right-click. Shift-click a heading to post who is missing that to raid chat.",
        { "An icon", "they have it." },
        { "A gold number", "minutes left on a flask." },
        { "x", "missing." },
        { "?", "the game hid their buffs." },
        "Durability and weapon oils show only for players running CRT.",
    })

    -- The same table the window draws, with sample players, in edit mode.
    local box = CreateFrame("Frame", nil, f, "BackdropTemplate")
    Window.Dress(box)
    local editor
    -- Draws the copy, then scales it down if it is wider than the tab, so it never runs past the
    -- panel. Anchor offsets are in the box's own scale, so they are divided by it.
    local function drawCopy()
        Window:DrawEditor(editor)
        local available = (f:GetWidth() or 0) > 0 and f:GetWidth() - 16 or 670
        local scale = math.min(1, available / box:GetWidth())
        box:SetScale(scale)
        box:ClearAllPoints()
        box:SetPoint("TOPLEFT", f, "TOPLEFT", 8 / scale, WINDOW_SAMPLE_Y / scale)
    end
    editor = Window.NewTable(box, true, drawCopy)
    box.refresh = drawCopy
    controls[#controls + 1] = box

    local resetOrder = makeButton(f, "Default order")
    resetOrder:SetPoint("TOPLEFT", 8, WINDOW_BUTTONS_Y)
    resetOrder:SetScript("OnClick", function()
        windowSettings().order = {}
        Window:Apply()
        refresh()
    end)
    local test = makeButton(f, "Show it now")
    test:SetPoint("LEFT", resetOrder, "RIGHT", 8, 0)
    test:SetScript("OnClick", function()
        Window:Show(nil, true)
    end)
    tooltip(test, "Show it now", "Opens the window with these sample players, exactly as arranged here. Right-click it to close it.")
    local live = makeButton(f, "Show with my group")
    live:SetPoint("LEFT", test, "RIGHT", 8, 0)
    live:SetScript("OnClick", function()
        Window:Show()
    end)
    tooltip(live, "Show with my group", "Opens the window with your current group, as a ready check would. Raid buff columns follow Only raid buff columns my group can give.")
    local place = UI.PreviewButton(f, TEXT.previewWindow, { "readycheckwindow" }, { tooltip = TEXT.previewWindowTip, height = 24 })
    place:SetPoint("LEFT", live, "RIGHT", BUTTON_GAP, 0)
end

-- Tabs ----------------------------------------------------------------------------------------

local function selectTab(key)
    if not tabFrames[key] or not tabShown(key) then
        key = "window"
    end
    settings().tab = key
    if not built[key] then
        built[key] = true
        if key == "auto" then
            buildAuto(tabFrames[key])
        elseif key == "window" then
            buildWindow(tabFrames[key])
        elseif key == "jobs" then
            controls[#controls + 1] = CRT.ReadyJobsTab.Build(tabFrames[key])
        else
            CRT.ConsumablesPage.Build(tabFrames[key])
        end
    end
    for _, tab in ipairs(TABS) do
        local on = tab.key == key
        tabFrames[tab.key]:SetShown(on)
        UI:SetTabSelected(tabButtons[tab.key], on)
    end
    refresh()
end

refresh = function()
    if not page or not page:IsShown() then
        return
    end
    -- the Reminders tab follows its setting: hidden (and left, if open) as soon as it is turned off
    if tabButtons.jobs and tabButtons.jobs:IsShown() ~= tabShown("jobs") then
        tabButtons.jobs:SetShown(tabShown("jobs"))
        if tabFlow then -- the strip's row (UI.TabStrip), so the other tabs close up
            tabFlow:Layout()
        end
    end
    if not tabShown(settings().tab) then
        selectTab("window")
        return
    end
    for _, control in ipairs(controls) do
        control.refresh()
    end
end

local function build(pf)
    page = pf
    local title = label(pf, "Ready Check", "CRTFontLarge")
    title:SetPoint("TOPLEFT", 8, -8)

    tabButtons, tabFlow = UI.TabStrip(pf, TABS, 8, -36, selectTab)
    for _, tab in ipairs(TABS) do
        local f = CreateFrame("Frame", nil, pf)
        f:SetPoint("TOPLEFT", 0, -66)
        f:SetPoint("BOTTOMRIGHT", 0, 0)
        f:Hide()
        tabFrames[tab.key] = f
    end

    local line = pf:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.35, 0.35, 0.35, 1)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", 8, -62)
    line:SetPoint("TOPRIGHT", -8, -62)

    pf:SetScript("OnShow", function()
        selectTab(settings().tab)
    end)
    Report.onChange = refresh
end

UI:RegisterPage("readycheck", "Ready Check", build)

-- Opens the page on a tab: "auto", "window", "bar" or "jobs" (while the leader view is on).
CRT.ReadyCheckPage = {
    Open = function(tab)
        settings().tab = tab
        UI:Show("readycheck")
        if page and page:IsShown() then
            selectTab(tab)
        end
    end,
}
