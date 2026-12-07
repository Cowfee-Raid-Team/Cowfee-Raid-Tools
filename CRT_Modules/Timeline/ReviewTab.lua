local ADDON, CRT = ...

-- The Timeline page's Review tab controls: the Difficulty and Boss dropdowns, the read-only label of the
-- ability timeline shown (no Pull dropdown: the pulls are picked on Recent pulls), the Order dropdown,
-- the recording checkbox, "Deaths from the last (N) pulls" with its pill, the Recent pulls list and the
-- timeline view itself (zooming is on the view: the wheel, a drag, a right-click on the axis; the span's
-- setting is Seconds visible on the Settings tab). The page builds it with Build(parent, ctx) and gets back
-- { view, holder, recent, emptyLabel, unnamedHelp, shownLabel, controls, placeOrder }, the controls being
-- everything it must call refresh() on. The page keeps the choices (difficulty, boss, the pull picked); ctx
-- gives this file group(), boss() and the setters selectGroup(key), selectBoss(key), selectOrder(key),
-- togglePull(pullID) and movePhase(index, seconds), plus bossOptions, orderOptions, order(), hasOrder(),
-- shownLabel(), hasPull(), pullLabel, showingReference(), groups (the label of each difficulty group) and
-- placeShare(wide) (puts the page's Share note on the second row or the third; true when it shows).
-- With /crt dev open (Timeline.DevMode) in a developer build, Export labels shows the boss's ability labels in the
-- boss-file format (CRT.AbilityLabelsDev.ShowBoss, Dev/AbilityLabels.lua): the one export of what the right-click
-- menu tags.

local Timeline = CRT.Timeline
local View = CRT.TimelineView
local ReferencePage = CRT.TimelineReferencePage
local UI = CRT.UI

local ReviewTab = {}
CRT.TimelineReviewTab = ReviewTab

local RECENT_W = 150
ReviewTab.RECENT_W = RECENT_W

local EMPTY_ALL = "No boss pulls recorded yet"
local TEXT = CRT.Locale("Timeline.ReviewTab", {
    record = "Record every pull",
    overlay = "Deaths from the last", -- then the pill, then overlayPulls
    overlayPulls = "pulls",
    overlayTitle = "Deaths from recent pulls",
    -- why a greyed control can't be used (UX rule 5), on its tooltip
    overlayWhy = "Tick Deaths from the last pulls first.",
    overlayHelp = "With no pull picked on the right, draws the deaths of this boss's recent pulls on the ability timeline, faded by how old they are, so deaths that repeat stand out. Pick a pull on the right to see only that pull's deaths; click it again to go back to all of them. How many pulls it covers: the number, or Overlay pulls on the Settings tab.",
    export = "Export labels",
    exportHelp = "Developer only. Shows this boss's ability labels (the right-click Type, Also, icons, name and row) in the boss file's format. Copy it and paste it to Claude to ship them.",
    seasonHelp = "Only changes the season shown on the Timeline page; it does not change the active season used by notes or other features. Use Start here > Activate Season to change that. New pulls are tagged when saved; untagged pulls with an ID used in multiple seasons remain saved but are left unassigned.",
})

-- The main layout uses two rows: selectors with Rehearse/Pop out on row one; Record, Deaths, the short ability label,
-- Import reminders and Share note on row two. If those groups do not fit, controls fall back to the extra rows below.
local ROW1_Y, ROW2_Y, ROW3_Y, ROW4_Y = -4, -38, -64, -90
ReviewTab.ROW1_Y, ReviewTab.ROW2_Y, ReviewTab.ROW3_Y, ReviewTab.ROW4_Y = ROW1_Y, ROW2_Y, ROW3_Y, ROW4_Y
local BODY_ROW2_Y, BODY_Y, BODY_ROW4_Y = -70, -96, -122
local RECORD_X, OVERLAY_X = 8, 170
local PILL_GAP = 4 -- between the pill and the words on each side of it
local SEASON_X, BOSS_X, DIFFICULTY_X = 8, 252, 500
-- the second row holds Share note too (Page.lua) from this width: the checkboxes end near 400, then
-- Import reminders, Rehearse, Pop out and Share note with their (?) icons
local WIDE_W = 930
local LABEL_MAX, LABEL_MIN = 220, 72
-- Export labels (dev): at the end of the first row at every width, its (?) in from the right edge.
-- h: its height; dy: down from its row's top.
local EXPORT = { h = 20, dy = 2, gap = 12 }

local function settings()
    return Timeline:Settings()
end

function ReviewTab.Build(f, ctx)
    local tab = { controls = {} }
    local controls = tab.controls

    -- A checkbox with its text on the right. get() is the setting, set(on) saves it.
    local function checkbox(x, y, text, get, set)
        local cb = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
        cb:SetSize(24, 24)
        cb:SetPoint("TOPLEFT", f, "TOPLEFT", x - 4, y)
        cb.Label = f:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
        cb.Label:SetPoint("LEFT", cb, "RIGHT", 2, 0)
        cb.Label:SetJustifyH("LEFT")
        cb.Label:SetText(text)
        cb:SetScript("OnClick", function(self)
            set(self:GetChecked() and true or false)
        end)
        cb.refresh = function()
            cb:SetChecked(get() and true or false)
        end
        controls[#controls + 1] = cb
        return cb
    end

    local function place(row, x, y)
        row:SetPoint("TOPLEFT", f, "TOPLEFT", x, y)
        controls[#controls + 1] = row
        return row
    end

    -- Season is a view-only Timeline choice; the global active season is changed explicitly on Start here.
    local season = place(UI.Dropdown(f, "Season", {
        options = ctx.seasonOptions,
        labelWidth = 50,
        width = 150,
        get = ctx.season,
        set = ctx.selectSeason,
    }), SEASON_X, ROW1_Y)
    UI.HelpRight(season, "Timeline season", TEXT.seasonHelp)
    -- Boss follows Season; Difficulty decides what its list and Recent pulls hold.
    place(UI.Dropdown(f, "Boss", {
        options = ctx.bossOptions,
        labelWidth = 40,
        width = 160,
        get = ctx.boss,
        set = ctx.selectBoss,
    }), BOSS_X, ROW1_Y)
    -- Its complete label is given 80 px, after the full Boss control and its help icon.
    local difficulty = place(UI.Dropdown(f, "Difficulty", {
        options = {
            { key = "nh", label = ctx.groups.nh },
            { key = "mythic", label = ctx.groups.mythic },
        },
        labelWidth = 80,
        width = 110,
        get = ctx.group,
        set = ctx.selectGroup,
    }), DIFFICULTY_X, ROW1_Y)
    UI.HelpRight(difficulty, "Difficulty", "Normal and Heroic share one schedule, so they are one view; Mythic is the other. The boss list, pulls and ability timelines show only the difficulty picked here. Mythic-only rows never show on Normal/Heroic.")
    -- The ability timeline shown (Timeline:ReferenceFor picks it; the Advanced tab's In use picks
    -- another): read-only, after Deaths from recent pulls and before the page buttons.
    local shown = f:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    shown:SetPoint("TOPLEFT", f, "TOPLEFT", OVERLAY_X, ROW3_Y)
    shown:SetWidth(LABEL_MAX)
    shown:SetJustifyH("LEFT")
    shown:SetWordWrap(false)
    controls[#controls + 1] = shown -- its refresh is set below, with Order's place

    -- The unnamed casts of a recorded pull, after the label; a boss with an ability timeline has none
    tab.shownLabel = shown

    tab.unnamedHelp = UI.HelpRight(shown, "Unnamed casts", function()
        local text = "Some boss casts come from the game without a readable spell, so they are drawn in the \"Boss casts (unnamed)\" row with only their time."
        if tab.view and tab.view:CastCount() == 0 and ctx.hasPull() and not ctx.showingReference() then
            text = text .. "\n\nThis pull has no casts at all. The game's Boss Timeline option may be off; check it in the game's options."
        end
        return text
    end)

    -- Order follows the Season/Boss/Difficulty row when it fits; otherwise it sits above the timeline.
    local order = UI.Dropdown(f, "Order", {
        options = ctx.orderOptions,
        labelWidth = 40,
        width = 140,
        get = ctx.order,
        set = ctx.selectOrder,
    })
    local orderHelp = UI.HelpRight(order, "Order", "The order your raid takes this boss's parts in, such as which turtle empowers first. Each part's abilities move to the time it now has. The choice is kept for this boss and difficulty.")
    local ORDER_W, NARROW_X = 40 + 5 + 140, 8
    ReviewTab.ORDER_W = ORDER_W
    local HELP_W = UI.HELP_GAP + UI.HELP_SIZE
    -- Export labels, only in a build with the developer files (Dev/AbilityLabels.lua): as wide as its label in the
    -- small button font
    local export, exportHelp
    if rawget(CRT, "AbilityLabelsDev") then
        export = UI.PanelButton(f, TEXT.export, EXPORT.h, function()
            local Labels = rawget(CRT, "AbilityLabelsDev")
            if Labels and ctx.boss() then
                Labels.ShowBoss(ctx.boss())
            end
        end)
        export:SetNormalFontObject(CRTFontButtonSmall)
        export:SetHighlightFontObject(CRTFontButtonSmallHighlight)
        export:SetDisabledFontObject(CRTFontButtonSmallDisable)
        UI.FitButton(export) -- measured again in the small font
        exportHelp = UI.HelpRight(export, TEXT.export, TEXT.exportHelp)
        tab.exportButton = export
    end
    -- Order follows the Season/Boss/Difficulty row when it fits; otherwise it sits above the timeline.
    local selectorEnd = DIFFICULTY_X + difficulty:GetWidth() + HELP_W + 8
    local function placeExport(width, actionLeft)
        local ex = export and Timeline.DevMode() and type(ctx.boss()) == "number" or false
        local exportRight = actionLeft and (actionLeft - EXPORT.gap) or (width - 8)
        local exportLeft
        if export then
            exportLeft = exportRight - HELP_W - export:GetWidth()
            ex = ex and selectorEnd <= exportLeft
            export:SetShown(ex)
            exportHelp:SetShown(ex)
            export:ClearAllPoints()
            export:SetPoint("TOPRIGHT", f, "TOPRIGHT", exportRight - width - HELP_W, ROW1_Y - EXPORT.dy)
        end
        return ex, exportLeft
    end
    -- How far the pull controls reach, including Deaths from the last (N) pulls and its (?).
    local record, overlay, pill, pulls
    local function rowTwoEnd()
        if not (overlay and pill and pulls) then
            return 0
        end
        return OVERLAY_X - 4 + 24 + 2 + (overlay.Label:GetStringWidth() or 0) + PILL_GAP + pill:GetWidth() + PILL_GAP
            + (pulls:GetStringWidth() or 0) + HELP_W + 8
    end
    -- The page buttons take row one when they clear the selectors. Then the pull controls, short label and import/share
    -- cluster share row two; narrower frames retain the established row-two/button and row-three/control fallback.
    local function placeOrder()
        local width = f:GetWidth() or 0
        local on = ctx.hasOrder()
        local actionWidth = ctx.rowTwoWidth and ctx.rowTwoWidth() or 0
        local actionRight = width - 8 - HELP_W
        local actionLeft = actionRight - actionWidth
        local actionsTop = selectorEnd + 8 <= actionLeft
        local exportOn, exportLeft = placeExport(width, actionsTop and actionLeft or nil)
        local orderRight = actionsTop and (actionLeft - 8) or (width - 8 - HELP_W)
        if exportOn then
            orderRight = exportLeft - EXPORT.gap
        end
        local orderTop = selectorEnd + ORDER_W + HELP_W <= orderRight
        local rowThreeWidth = ctx.rowThreeWidth and ctx.rowThreeWidth() or 0
        local importLeft = width - 8 - HELP_W - rowThreeWidth
        local naturalLabelWidth = shown.GetStringWidth and shown:GetStringWidth() or 0
        local labelFits = type(naturalLabelWidth) == "number" and naturalLabelWidth <= LABEL_MAX
        local labelRow = width >= WIDE_W and labelFits and importLeft >= rowTwoEnd() + 8 + math.max(LABEL_MIN, naturalLabelWidth) + HELP_W + 8
        local rowTwoRight = width - 8 - HELP_W - actionWidth
        local orderRowTwo = not actionsTop and labelRow and NARROW_X + ORDER_W + HELP_W + 8 <= rowTwoRight
        local orderY = orderTop and ROW1_Y or (actionsTop and (labelRow and ROW3_Y or ROW4_Y) or (orderRowTwo and ROW2_Y or ROW4_Y))
        order:ClearAllPoints()
        order:SetPoint("TOPLEFT", f, "TOPLEFT", orderTop and selectorEnd or NARROW_X, orderY)
        order:SetShown(on)
        orderHelp:SetShown(on)
        local rowFourUsed = ctx.placeShare and ctx.placeShare(labelRow, actionsTop) or false
        local controlsY = actionsTop and ROW2_Y or ROW3_Y
        for _, control in ipairs({ record, overlay }) do
            if control then
                control:ClearAllPoints()
                local x = control == record and RECORD_X or OVERLAY_X
                control:SetPoint("TOPLEFT", f, "TOPLEFT", x - 4, controlsY)
            end
        end
        local shownX = rowTwoEnd() + 8
        local shownWidth = LABEL_MAX
        if labelRow then
            shownWidth = math.max(0, math.min(LABEL_MAX, importLeft - shownX - 8 - HELP_W))
        end
        shown:ClearAllPoints()
        shown:SetPoint("TOPLEFT", f, "TOPLEFT", shownX, controlsY)
        shown:SetWidth(shownWidth)
        local top
        if actionsTop then
            if on and not orderTop then
                top = labelRow and BODY_Y or BODY_ROW4_Y
            else
                top = labelRow and BODY_ROW2_Y or BODY_Y
            end
        else
            local orderUsesRowFour = on and not orderTop and not orderRowTwo
            top = (rowFourUsed or orderUsesRowFour) and BODY_ROW4_Y or BODY_Y
        end
        if tab.holder then
            tab.holder:SetPoint("TOPLEFT", f, "TOPLEFT", 8, top)
            tab.recent:SetTop(top)
        end
    end
    tab.placeOrder = placeOrder
    -- the label and its (?) first, then Order beside them
    shown.refresh = function()
        shown:SetText(ctx.shownLabel() or "")
        tab.unnamedHelp:SetShown(not ctx.showingReference() and ctx.hasPull())
    end
    local orderRefresh = order.refresh
    order.refresh = function()
        placeOrder()
        orderRefresh()
    end
    controls[#controls + 1] = order
    if f.HookScript then
        f:HookScript("OnSizeChanged", placeOrder)
    end

    record = checkbox(RECORD_X, ROW3_Y, TEXT.record, function()
        return settings().record
    end, function(on)
        Timeline:Set("record", on)
    end)
    -- Deaths from the last (N) pulls: N is the Settings tab's Overlay pulls, typed or wheeled here too
    overlay = checkbox(OVERLAY_X, ROW3_Y, TEXT.overlay, function()
        return settings().overlayOn
    end, function(on)
        Timeline:Set("overlayOn", on)
    end)
    local range = Timeline.OVERLAY_PULLS
    pill = UI.ValuePill(f, {
        min = range.min,
        max = range.max,
        get = function()
            return settings().overlay
        end,
        set = function(n)
            Timeline:Set("overlay", n)
        end,
        enabledIf = function()
            return settings().overlayOn and true or false, TEXT.overlayWhy
        end,
        tipTitle = TEXT.overlayTitle,
    })
    pill:SetPoint("LEFT", overlay.Label, "RIGHT", PILL_GAP, 0)
    controls[#controls + 1] = pill
    tab.overlayPill = pill
    pulls = f:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    pulls:SetPoint("LEFT", pill, "RIGHT", PILL_GAP, 0)
    pulls:SetText(TEXT.overlayPulls)
    UI.HelpRight(pulls, TEXT.overlayTitle, TEXT.overlayHelp)

    tab.recent = ReferencePage.Recent(f, RECENT_W, ctx.pullLabel, ctx.togglePull)

    tab.holder = CreateFrame("Frame", nil, f)
    tab.holder:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -8, 8)
    tab.view = View.Create(tab.holder)
    tab.view.onPhaseMoved = ctx.movePhase
    tab.emptyLabel = tab.holder:CreateFontString(nil, "OVERLAY", "CRTFontNormal")
    tab.emptyLabel:SetPoint("CENTER", tab.holder, "CENTER")
    tab.emptyLabel:SetText(EMPTY_ALL)
    placeOrder()
    UI:OnFonts(placeOrder) -- a text size change can move Order and Share note to the third row, or back
    return tab
end
