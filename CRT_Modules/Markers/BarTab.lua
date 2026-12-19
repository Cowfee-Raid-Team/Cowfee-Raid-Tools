local ADDON, CRT = ...

-- Quality of Life > Marker bar: the marker bar's settings (Markers/Bar.lua, CRTDB.qol.markerBar). Show marker bar,
-- then, greyed while it is off: Rows, Show when, Layout, Size, Show the title and row names, Lock position, the key
-- bindings line and Preview marker bar. Every change goes through CRT.MarkerBar:Apply, which waits for combat to end
-- when the bar can't change (it holds the game's secure buttons). The page (QoL/Page.lua) calls Build with its tab
-- frame, its controls list and its refresh.

local UI = CRT.UI

local TEXT = CRT.Locale("Markers.BarTab", {
    enable = "Show marker bar",
    enableNote = "A small bar to mark your target and place world markers. Click a marker to use it, right-click to take it off. Drag the bar to move it while Lock position is off.",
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
    layout = "Layout",
    layoutRows = "Rows",
    layoutColumns = "One column each",
    size = "Size",
    labels = "Show the title and row names",
    lock = "Lock position",
    lockNote = "Off: drag the bar by its edge or title to move it. Previews also shows its Reset button.",
    bindings = "Key bindings: in the game's Options > Keybindings, under Cowfee Raid Tools.",
    bindingsTitle = "Key bindings",
    bindingsNote = "Each world marker and Clear world markers can have a key. Target markers use the game's own Target Marker bindings.",
    afterCombat = "The marker bar changes when combat ends.",
    preview = "Preview marker bar",
    previewTip = "Shows the bar with its Reset button, whoever leads, so you can drag it into place. Other previews stay as they are.",
})

local LABEL_W = 120
local CONTROL_W = 220
local LINE_W = 520

local function checkRow(pf, x, y, text)
    local check = CreateFrame("CheckButton", nil, pf, "UICheckButtonTemplate")
    check:SetSize(24, 24)
    check:SetPoint("TOPLEFT", x, y)
    check.label = pf:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    check.label:SetPoint("LEFT", check, "RIGHT", 1, 0)
    check.label:SetText(text)
    return check
end

local function build(pf, top, controls, refresh)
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
    -- a tick box under Show marker bar, greyed while that is off
    local function liveCheck(check, key)
        check:SetScript("OnClick", function(self)
            s()[key] = self:GetChecked() and true or false
            changed()
        end)
        check.refresh = function()
            local enabled = on() and true or false
            check:SetChecked(s()[key] and true or false)
            check:SetEnabled(enabled)
            UI.GreyWhy(check, enabled, TEXT.why, check.label:GetText(), nil, check.label)
            check.label:SetFontObject(enabled and CRTFontSmall or CRTFontDisableSmall)
        end
        controls[#controls + 1] = check
    end

    local enable = checkRow(pf, 6, top, TEXT.enable)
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

    local function dropdown(y, label, key, options)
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
        row:SetPoint("TOPLEFT", 10, y)
        controls[#controls + 1] = row
        return row
    end

    dropdown(top - 32, TEXT.rows, "rows", {
        { key = "both", label = TEXT.rowsBoth },
        { key = "target", label = TEXT.rowsTarget },
        { key = "world", label = TEXT.rowsWorld },
    })
    local show = dropdown(top - 64, TEXT.show, "show", {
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
    dropdown(top - 96, TEXT.layout, "layout", {
        { key = "rows", label = TEXT.layoutRows },
        { key = "columns", label = TEXT.layoutColumns },
    })

    local size = UI.Slider(pf, TEXT.size, {
        min = 50,
        max = 200,
        step = 10,
        onRelease = true,
        labelWidth = LABEL_W,
        width = CONTROL_W,
        format = function(v)
            return v .. "%"
        end,
        get = function()
            return s().size or 100
        end,
        set = function(v)
            s().size = v
            changed()
        end,
        enabledIf = on,
    })
    size:SetPoint("TOPLEFT", 10, top - 128)
    controls[#controls + 1] = size

    liveCheck(checkRow(pf, 6, top - 162, TEXT.labels), "labels")
    local lock = checkRow(pf, 6, top - 188, TEXT.lock)
    liveCheck(lock, "locked")
    UI.HelpRight(lock.label, TEXT.lock, TEXT.lockNote)

    local keys = pf:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    keys:SetPoint("TOPLEFT", 10, top - 222)
    keys:SetWidth(LINE_W)
    keys:SetJustifyH("LEFT")
    keys:SetText(TEXT.bindings)
    UI.HelpRight(keys, TEXT.bindingsTitle, TEXT.bindingsNote)

    local preview = UI.PreviewButton(pf, TEXT.preview, { "markerbar" }, { tooltip = TEXT.previewTip })
    preview:SetPoint("TOPLEFT", keys, "BOTTOMLEFT", -2, -16)
end

CRT.MarkerBarTab = {
    TEXT = TEXT,
    Build = function(pf, controls, refresh)
        build(pf, -8, controls, refresh)
    end,
}
