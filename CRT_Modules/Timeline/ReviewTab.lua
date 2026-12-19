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
-- shownLabel(), hasPull(), pullLabel, showingReference(), groups (the label of each difficulty group),
-- placeShare(wide) (puts the page's Share note on the second row or the third; true when it shows), and for Recent
-- pulls team (the Team filter's UI.Dropdown opts) and pullDetail(pull) (a pull's extra tooltip lines).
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
})

-- The rows: the dropdowns and the label; the checkboxes (Import reminders, Rehearse, Pop out and Share note
-- at the right, from Page.lua); a third row only when the frame is too narrow for Order beside the label
-- (and Share note after Pop out), which then drop to it with Import reminders. The timeline and Recent pulls
-- start under the last row shown.
local ROW1_Y, ROW2_Y, ROW3_Y = -4, -38, -64
ReviewTab.ROW2_Y, ReviewTab.ROW3_Y = ROW2_Y, ROW3_Y
local BODY_Y, BODY_ROW3_Y = -64, -96
local RECORD_X, OVERLAY_X = 8, 170
local PILL_GAP = 4 -- between the pill and the words on each side of it
-- the second row holds Share note too (Page.lua) from this width: the checkboxes end near 400, then
-- Import reminders, Rehearse, Pop out and Share note with their (?) icons
local WIDE_W = 930
-- Export labels (dev): at the end of the first row at every width, its (?) in from the right edge; the ability
-- timeline's label is cut shorter to leave room (for it, and Order when Order is on the first row), so no other
-- control changes row. h: its height; dy: down from its row's top, to sit level with the dropdowns; gap: before
-- it, from the label or Order's (?)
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

    -- Difficulty first: it decides what the Boss list and Recent pulls hold.
    local difficulty = place(UI.Dropdown(f, "Difficulty", {
        options = {
            { key = "nh", label = ctx.groups.nh },
            { key = "mythic", label = ctx.groups.mythic },
        },
        labelWidth = 52,
        width = 110,
        get = ctx.group,
        set = ctx.selectGroup,
    }), 8, ROW1_Y)
    UI.HelpRight(difficulty, "Difficulty", "Normal and Heroic share one schedule, so they are one view; Mythic is the other. The boss list, pulls and ability timelines show only the difficulty picked here. Mythic-only rows never show on Normal/Heroic.")
    place(UI.Dropdown(f, "Boss", {
        options = ctx.bossOptions,
        labelWidth = 40,
        width = 160,
        get = ctx.boss,
        set = ctx.selectBoss,
    }), 200, ROW1_Y)
    -- The ability timeline shown (Timeline:ReferenceFor picks it; the Advanced tab's In use picks
    -- another): read-only, where a Pull dropdown once was. The pulls are picked on Recent pulls.
    local LABEL_X, LABEL_MAX = 412, 220
    local labelMax = LABEL_MAX -- less while Export labels needs the room (placeOrder)
    local shown = f:CreateFontString(nil, "OVERLAY", "CRTFontNormal")
    shown:SetPoint("TOPLEFT", f, "TOPLEFT", LABEL_X, -9)
    shown:SetWidth(LABEL_MAX)
    shown:SetJustifyH("LEFT")
    shown:SetWordWrap(false)
    controls[#controls + 1] = shown -- its refresh is set below, with Order's place
    tab.shownLabel = shown

    -- The unnamed casts of a recorded pull, after the label; a boss with an ability timeline has none
    tab.unnamedHelp = UI.HelpRight(shown, "Unnamed casts", function()
        local text = "Some boss casts come from the game without a readable spell, so they are drawn in the \"Boss casts (unnamed)\" row with only their time."
        if tab.view and tab.view:CastCount() == 0 and ctx.hasPull() and not ctx.showingReference() then
            text = text .. "\n\nThis pull has no casts at all. The game's Boss Timeline option may be off; check it in the game's options."
        end
        return text
    end)

    -- How far the label's text reaches, (?) included when it shows: where Order starts.
    local function labelEnd()
        local w = shown.GetStringWidth and shown:GetStringWidth() or nil
        w = math.min(labelMax, type(w) == "number" and w > 0 and w or labelMax)
        local help = tab.unnamedHelp and tab.unnamedHelp:IsShown()
        return LABEL_X + w + (help and (UI.HELP_GAP + UI.HELP_SIZE) or 0) + 16
    end

    -- Order: shown only for an ability timeline with an Order line. It sits right after the label (and the
    -- (?)) when the frame is wide enough (the main panel's page, UI.PAGE_W, is), else on the third row,
    -- clear of Share note at the right.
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
    -- Export labels at the end of the first row, shown with /crt dev open for a boss of the library; the label is
    -- cut to end before it, and before Order when Order sits beside the label.
    local function placeExport(width, wide, on)
        local ex = export and Timeline.DevMode() and type(ctx.boss()) == "number" or false
        labelMax = LABEL_MAX
        if export then
            export:SetShown(ex)
            exportHelp:SetShown(ex)
            export:ClearAllPoints()
            export:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8 - HELP_W, ROW1_Y - EXPORT.dy)
        end
        if ex then
            local room = width - 8 - HELP_W - export:GetWidth() - EXPORT.gap
            local help = tab.unnamedHelp and tab.unnamedHelp:IsShown() and HELP_W or 0
            local need = (wide and on) and (ORDER_W + HELP_W) or 0
            labelMax = math.max(0, math.min(LABEL_MAX, room - need - LABEL_X - 16 - help))
        end
        shown:SetWidth(labelMax)
    end
    -- How far the second row's checkboxes reach, Deaths from the last (N) pulls and its (?) included, at the text
    -- size now: the buttons at the row's right (ctx.rowTwoWidth) must end clear of it.
    local overlay, pill, pulls
    local function rowTwoEnd()
        if not (overlay and pill and pulls) then
            return 0
        end
        return OVERLAY_X - 4 + 24 + 2 + (overlay.Label:GetStringWidth() or 0) + PILL_GAP + pill:GetWidth() + PILL_GAP
            + (pulls:GetStringWidth() or 0) + HELP_W + 8
    end
    -- Order beside the label and Share note on the second row, or both on a third row; the timeline and Recent
    -- pulls start under the last row shown. Export labels never changes which.
    local function placeOrder()
        labelMax = LABEL_MAX
        local width = f:GetWidth() or 0
        local wide = width >= WIDE_W and width >= labelEnd() + ORDER_W + HELP_W + 8
            and width - 8 - (ctx.rowTwoWidth and ctx.rowTwoWidth(true) or 0) >= rowTwoEnd()
        local on = ctx.hasOrder()
        placeExport(width, wide, on)
        order:ClearAllPoints()
        order:SetPoint("TOPLEFT", f, "TOPLEFT", wide and labelEnd() or NARROW_X, wide and ROW1_Y or ROW3_Y)
        order:SetShown(on)
        orderHelp:SetShown(on)
        local share = ctx.placeShare and ctx.placeShare(wide)
        local top = (not wide and (on or share)) and BODY_ROW3_Y or BODY_Y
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

    checkbox(RECORD_X, ROW2_Y, TEXT.record, function()
        return settings().record
    end, function(on)
        Timeline:Set("record", on)
    end)
    -- Deaths from the last (N) pulls: N is the Settings tab's Overlay pulls, typed or wheeled here too
    overlay = checkbox(OVERLAY_X, ROW2_Y, TEXT.overlay, function()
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

    tab.recent = ReferencePage.Recent(f, RECENT_W, ctx.pullLabel, ctx.togglePull, { team = ctx.team, detail = ctx.pullDetail })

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
