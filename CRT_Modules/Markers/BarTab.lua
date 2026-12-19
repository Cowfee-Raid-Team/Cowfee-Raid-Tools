local ADDON, CRT = ...

-- Quality of Life > Marker bar: the marker bar's settings (Markers/Bar.lua, CRTDB.qol.markerBar), in two columns. On
-- the left, Show marker bar, then, greyed while it is off: Rows, Show when, Direction, Size, Lock position, the key
-- bindings line and Preview marker bar. On the right, its look: Title, Row names, Icon size, Spacing, Clear buttons,
-- Background, Border, Icon frames, Fade until hovered and Dim unplaced world markers. Every change goes through
-- CRT.MarkerBar:Apply, which waits for combat to end when the bar can't change (it holds the game's secure buttons).
-- The page (QoL/Page.lua) calls Build with its tab frame, its controls list and its refresh.

local UI = CRT.UI

local TEXT = CRT.Locale("Markers.BarTab", {
    enable = "Show marker bar",
    enableNote = "Off until you tick it. A small bar to mark your target and place world markers. Click a marker to use it, right-click to take it off. Drag the bar to move it while Lock position is off.",
    why = "Tick Show marker bar first.",
    rows = "Rows",
    rowsBoth = "Target and world",
    rowsTarget = "Target only",
    rowsWorld = "World only",
    show = "Show when",
    showLead = "In a group, as leader or assist",
    showGroup = "In a group",
    showAlways = "Always",
    showIntro = "When the bar is on screen.",
    showLeadTip = "only while you lead the group or are an assistant.",
    showGroupTip = "whenever you are in a party or raid.",
    showAlwaysTip = "all the time, solo too.",
    showRule = "In a raid, only the leader and assistants can place markers, so the bar greys out for everyone else.",
    layout = "Direction",
    layoutRows = "Across (rows)",
    layoutColumns = "Down (columns)",
    size = "Size",
    title = "Title",
    rowNames = "Row names",
    rowNamesFull = "Full words",
    rowNamesShort = "Short (T / W)",
    rowNamesNone = "None",
    iconSize = "Icon size",
    spacing = "Spacing",
    clear = "Clear buttons",
    background = "Background",
    border = "Border",
    iconFrames = "Icon frames",
    fade = "Fade until hovered",
    fadeNote = "The bar stays faint until you move the mouse over it. It works in combat too.",
    dim = "Dim unplaced world markers",
    dimNote = "A world marker's icon is dimmed while that marker isn't on the ground. In some boss fights the game hides this, and the icons stay bright.",
    lock = "Lock position",
    lockNote = "Off: drag the bar by its edge or title to move it. Previews also shows its Reset button.",
    bindings = "Key bindings: in the game's Options > Keybindings, under Cowfee Raid Tools.",
    bindingsTitle = "Key bindings",
    bindingsNote = "Each world marker and Clear world markers can have a key. Target markers use the game's own Target Marker bindings.",
    afterCombat = "The marker bar changes when combat ends.",
    preview = "Preview marker bar",
    previewTip = "Shows the bar with its Reset button, whoever leads, so you can drag it into place. Other previews stay as they are.",
})

local LABEL_W = 120 -- the least width of a dropdown's or slider's label; wider when its words need it
local CONTROL_W = 220
local CHECK_H = 24
local GAP = 4 -- between one control and the next, under its measured height
local KEYS_GAP = 10 -- above the key bindings line
local PREVIEW_GAP = 16 -- above Preview marker bar
local LEFT_X = 10 -- the left column's dropdowns and sliders (its tick boxes at LEFT_X - 4)
local COLUMN_X = 440 -- the right column's least x
local COLUMN_GAP = 24 -- between the left column's widest control and the right column
local HELP_ROOM = 28 -- a (?) right of a control: UI.HELP_GAP and the icon, with a little air
local SLIDER_VALUE_W = 44 -- a slider's value, drawn right of its bar in the Classic look

local function checkRow(pf, text)
    local check = CreateFrame("CheckButton", nil, pf, "UICheckButtonTemplate")
    check:SetSize(CHECK_H, CHECK_H)
    check.label = pf:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    check.label:SetPoint("LEFT", check, "RIGHT", 1, 0)
    check.label:SetText(text)
    return check
end

-- A font string's height now, or its font's line when the game gives none.
local function textHeight(fs)
    local h = fs.GetStringHeight and fs:GetStringHeight()
    return type(h) == "number" and h > 0 and h or 12
end

-- A font string's width at the text size now, unwrapped.
local function textWidth(fs)
    local raw = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()
    return math.ceil(tonumber(raw) or 0)
end

local function percent(v)
    return v .. "%"
end

local function pixels(v)
    return v .. " px"
end

local function build(pf, top, controls, refresh)
    -- every control per column, top to bottom: { frame, x, height(), gap above }; place() stacks them from their
    -- measured heights, the right column at a x worked out from the left one's widest control
    local columns = { {}, {} }
    local labelled, leftChecks = {}, {}
    local function add(col, frame, x, height, gap)
        local list = columns[col]
        list[#list + 1] = { frame = frame, x = x, height = height, gap = gap or GAP }
        return frame
    end
    local function checkHeight(check)
        return function()
            return math.max(CHECK_H, textHeight(check.label))
        end
    end
    local function rowHeight()
        return UI.CONTROL_ROW_H or 32
    end
    local MarkerBar = CRT.MarkerBar
    local function s()
        return CRT.db.qol.markerBar
    end
    -- ok, reason (UX rule 5)
    local function on()
        return s().enabled and true or false, TEXT.why
    end
    local function changed()
        if not MarkerBar:Apply() then
            CRT:Print(TEXT.afterCombat)
        end
        refresh()
    end
    -- a tick box under Show marker bar, greyed while that is off; a missing value counts as its default
    local function liveCheck(col, text, key, default)
        local check = checkRow(pf, text)
        local function value()
            local v = s()[key]
            if v == nil then
                return default
            end
            return v and true or false
        end
        check:SetScript("OnClick", function(self)
            s()[key] = self:GetChecked() and true or false
            changed()
        end)
        check.refresh = function()
            local enabled = on() and true or false
            check:SetChecked(value())
            check:SetEnabled(enabled)
            UI.GreyWhy(check, enabled, TEXT.why, check.label:GetText(), nil, check.label)
            check.label:SetFontObject(enabled and CRTFontSmall or CRTFontDisableSmall)
        end
        controls[#controls + 1] = check
        add(col, check, LEFT_X - 4, checkHeight(check))
        if col == 1 then
            leftChecks[#leftChecks + 1] = check
        end
        return check
    end

    local enable = checkRow(pf, TEXT.enable)
    add(1, enable, LEFT_X - 4, checkHeight(enable), 0)
    leftChecks[#leftChecks + 1] = enable
    enable:SetScript("OnClick", function(self)
        if not MarkerBar:SetEnabled(self:GetChecked()) then
            CRT:Print(TEXT.afterCombat)
        end
        refresh()
    end)
    enable.refresh = function()
        enable:SetChecked(on() and true or false)
    end
    controls[#controls + 1] = enable
    UI.HelpRight(enable.label, TEXT.enable, TEXT.enableNote)
    -- Start here's Marker bar link spotlights it (UI:RegisterSpot, UI/Spotlight.lua)
    if UI.RegisterSpot then
        UI:RegisterSpot("qol", "markerbar", enable)
    end

    local function dropdown(col, label, key, options)
        local row = UI.Dropdown(pf, label, {
            options = options,
            labelWidth = LABEL_W,
            width = CONTROL_W,
            get = function()
                return s()[key]
            end,
            set = function(v)
                s()[key] = v
                changed()
            end,
            enabledIf = on,
        })
        controls[#controls + 1] = row
        labelled[#labelled + 1] = row
        return add(col, row, LEFT_X, rowHeight)
    end

    -- a slider applied on release; default is its value while none is saved
    local function slider(col, label, key, min, max, step, default, format)
        local row = UI.Slider(pf, label, {
            min = min,
            max = max,
            step = step,
            onRelease = true,
            labelWidth = LABEL_W,
            width = CONTROL_W,
            format = format,
            get = function()
                return s()[key] or default
            end,
            set = function(v)
                s()[key] = v
                changed()
            end,
            enabledIf = on,
        })
        controls[#controls + 1] = row
        labelled[#labelled + 1] = row
        return add(col, row, LEFT_X, rowHeight)
    end

    -- The left column: where and when the bar shows
    dropdown(1, TEXT.rows, "rows", {
        { key = "both", label = TEXT.rowsBoth },
        { key = "target", label = TEXT.rowsTarget },
        { key = "world", label = TEXT.rowsWorld },
    })
    local show = dropdown(1, TEXT.show, "show", {
        { key = "lead", label = TEXT.showLead },
        { key = "group", label = TEXT.showGroup },
        { key = "always", label = TEXT.showAlways },
    })
    UI.HelpRight(show, TEXT.show, {
        TEXT.showIntro,
        { TEXT.showLead, TEXT.showLeadTip },
        { TEXT.showGroup, TEXT.showGroupTip },
        { TEXT.showAlways, TEXT.showAlwaysTip },
        TEXT.showRule,
    }, { parent = pf })
    -- the saved key stays layout
    dropdown(1, TEXT.layout, "layout", {
        { key = "rows", label = TEXT.layoutRows },
        { key = "columns", label = TEXT.layoutColumns },
    })
    slider(1, TEXT.size, "size", 50, 200, 10, 100, percent)
    local lock = liveCheck(1, TEXT.lock, "locked", false)
    UI.HelpRight(lock.label, TEXT.lock, TEXT.lockNote)

    local keys = pf:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    keys:SetJustifyH("LEFT")
    keys:SetText(TEXT.bindings)
    add(1, keys, LEFT_X, function()
        return textHeight(keys)
    end, KEYS_GAP)
    UI.HelpRight(keys, TEXT.bindingsTitle, TEXT.bindingsNote)

    local preview = UI.PreviewButton(pf, TEXT.preview, { "markerbar" }, { tooltip = TEXT.previewTip })
    add(1, preview, LEFT_X - 2, function()
        return preview:GetHeight() or 22
    end, PREVIEW_GAP)

    -- The right column: the look (Bar.lua's ranges)
    local Bar = CRT.MarkerBar
    local titleCheck = liveCheck(2, TEXT.title, "title", true)
    columns[2][1].gap = 0
    dropdown(2, TEXT.rowNames, "rowNames", {
        { key = "full", label = TEXT.rowNamesFull },
        { key = "short", label = TEXT.rowNamesShort },
        { key = "none", label = TEXT.rowNamesNone },
    })
    slider(2, TEXT.iconSize, "iconSize", Bar.ICON_MIN, Bar.ICON_MAX, 1, Bar.BUTTON, pixels)
    slider(2, TEXT.spacing, "spacing", Bar.SPACING_MIN, Bar.SPACING_MAX, 1, Bar.GAP, pixels)
    liveCheck(2, TEXT.clear, "clear", true)
    slider(2, TEXT.background, "background", 0, 100, 5, 75, percent)
    liveCheck(2, TEXT.border, "border", true)
    liveCheck(2, TEXT.iconFrames, "iconFrames", false)
    local fade = liveCheck(2, TEXT.fade, "fade", false)
    UI.HelpRight(fade.label, TEXT.fade, TEXT.fadeNote)
    local dim = liveCheck(2, TEXT.dim, "dimUnplaced", true)
    UI.HelpRight(dim.label, TEXT.dim, TEXT.dimNote)

    -- The dropdown and slider labels share one width, as wide as the widest one's words (never cut off at 22 pt). The
    -- right column sits right of the left one's widest control, and each control under the one above by its measured
    -- height. Again on a text size change.
    local function place()
        local w = LABEL_W
        for _, row in ipairs(labelled) do
            if row.Label then
                w = math.max(w, textWidth(row.Label) + 2)
            end
        end
        for _, row in ipairs(labelled) do
            if type(row.Dropdown) == "table" and UI.FitDropdownLabel then
                UI.FitDropdownLabel(row, w, CONTROL_W)
            elseif row.Label then
                row.Label:SetWidth(w)
            end
        end
        local leftEnd = LEFT_X + w + (UI.DROPDOWN_GAP or 5) + CONTROL_W + SLIDER_VALUE_W
        for _, check in ipairs(leftChecks) do
            leftEnd = math.max(leftEnd, LEFT_X - 4 + CHECK_H + 1 + textWidth(check.label) + HELP_ROOM)
        end
        local rightX = math.max(COLUMN_X, math.ceil(leftEnd + COLUMN_GAP))
        -- the key bindings line wraps inside the left column, its (?) included
        keys:SetWidth(rightX - COLUMN_GAP - HELP_ROOM - LEFT_X)
        for col, list in ipairs(columns) do
            local y = top
            local dx = col == 2 and rightX - LEFT_X or 0
            for _, item in ipairs(list) do
                y = y - item.gap
                item.frame:ClearAllPoints()
                item.frame:SetPoint("TOPLEFT", item.x + dx, y)
                y = y - item.height()
            end
        end
    end
    place()
    if UI.OnFonts then
        UI:OnFonts(place)
    end
    return titleCheck
end

CRT.MarkerBarTab = {
    TEXT = TEXT,
    Build = function(pf, controls, refresh)
        build(pf, -8, controls, refresh)
    end,
}
