local ADDON, CRT = ...

-- The alert areas: movable places on screen where the alerts engine's lines show as texts, icons,
-- circles or bars. Every area is made by Areas.New from a def, so they all move, preview, layer, pool,
-- grow, glow and show their settings the same way; each kind only says how one alert looks.
--
--   Areas.New(def) -> area, with def = {
--     key              names the area: its frame is CowfeeRaidToolsAlert<Key>, its preview "alert<key>"
--     output           the entry output it shows: "text", "icon", "circle", "bar" or "timeline" (see Rules.Area)
--     layer            its UI.LAYERS key
--     title            its name, on the drag box
--     settingsKey      its settings are CRT.db.alerts.areas[settingsKey]: shown, cap, grow, position, and
--                      whatever its own rows add
--     defaultPosition  { point, relativePoint, x, y } until it is moved
--     make(parent)     -> a new widget, a Frame on parent. Made once per pool slot, never per refresh.
--                      Widgets never take the mouse, so the alerts let clicks through.
--     draw(widget, line, now, s, shownAt)  shows one line on a widget and sets its size. s is the area's
--                      settings; shownAt is the GetTime() the line's id first showed in this area (nil
--                      without an id), kept by id so it survives the line moving to another widget.
--     sample(now)      -> lines for Previews, each with `at` set
--     settings(panel, s)  adds the area's own rows to its settings on Raid Notes > Alerts with
--                      panel:Dropdown(label, opts), panel:Slider(label, opts), panel:Check(label, get, set, help, enabledIf) (help: an optional (?) tooltip text; enabledIf: greys it out while it returns false, its second value the reason the row says on hover) and
--                      panel:Color(label, get, set, enabledIf) (a swatch for the game's color picker; get() -> { r, g, b, a },
--                      set(new table); opts as for UI.Dropdown and UI.Slider, plus opts.help for a (?) after the
--                      control; opts.beside puts a dropdown or slider on the line of the row before it while both
--                      fit, with opts.labelWidth and opts.width narrow enough), and panel:Button(label, onClick,
--                      enabledIf) for an action. Colour rows in a row share a line while they fit. It is called every time the area
--                      shows there; the rows are made the first time and reused after. A change refreshes the
--                      area at once.
--   Optional:
--     lead(line, s)    -> seconds before line.at the line first shows in this area (default line.warn); a
--                      rehearsal that jumps in part-way starts the line as if it had shown from then
--   Optional, for an area whose settings or lines live elsewhere (the bars):
--     store()          -> the settings table, instead of CRT.db.alerts.areas[settingsKey]
--     lines(now, s, cap)  -> lines, more: the lines to show and how many were left out, instead of
--                      Rules.Area(Alerts:Lines(now), now, output, cap)
--     after(area, n, more)  called after each layout with the widgets shown and the count left out
--                      (lines beyond the cap included), such as for a "+N more" line
--     align(s)         -> "LEFT", "CENTER" or "RIGHT": with grow up or down, the widgets line up on that
--                      edge of a box HANDLE_MIN_WIDTH wide around the saved center
--     move(widget, now)  between refreshes, every frame: moves what changes with time on a widget on screen
--                      (the bars' fill, seconds and ticks' fade) from what its last draw kept, never the lines
--   Optional, for an area that places its widgets itself (the timeline):
--     layout(area, n, now, s) -> width, height, below: called after every draw, even with nothing to show,
--                      instead of the grow chain. It anchors area.pool[1..n] itself and gives the area's
--                      size (centered on the saved position) and whether the drag box sits below it.
--     noGrow           true: the settings have no Grow row (the area has its own direction)
--     space(s, frame)  -> gap, inset: the space between two widgets' borders and the width of the border
--                      each draws outside itself (the bars' Spacing and Border); default GAP and 0. Two
--                      widgets' frames are gap + 2 * inset apart, and the area takes the border in.
--   }
--
-- An area shows its lines soonest first, at most `cap` (1-10), the rest after the first in the `grow`
-- direction, 4 px apart unless def.space says otherwise. The first is centered on the saved position; with def.align and grow up or
-- down, it sits on that edge of a box HANDLE_MIN_WIDTH wide centered there instead. A line glows while
-- line.glow and now >= at. The drag box (title, settings button, reset) shows only with Previews, above
-- the area, or below it when it grows up. Every area refreshes from one ticker every 0.1 s, and only
-- while a run, a preview or a test is going; otherwise it hides once and does nothing. In between, the same
-- ticker runs def.move on the widgets on screen every frame, so what moves with time moves smoothly.
-- A run's lines are drawn on the engine's time (Alerts:Now(), the clock of a rehearsal run); Previews and
-- tests are drawn on GetTime(), which they were made with. While a run has alerts for a shown area, it draws
-- them even with Previews on (area:ShowsSamples), so an alert's Test shows as set; with none, the samples.
--   area:Refresh()        draws it now
--   area:ResetPosition()  back to defaultPosition
--   area:Test(lines)      shows the given lines (with `at` set) until they have all passed
--   area:Visible()        -> { widget } on screen, for the tests; area.more is the count left out
--   area:Open()           opens Raid Notes > Alerts on this area (the gear's Settings)
--   area.placement        its place, drag, nudge, reset and anchor (UI/Placement.lua), key "alert" .. def.key
--   area:Settings()       -> its settings table
--   Areas.Panel(parent, onChange)  the settings panel the Alerts tab shows an area's rows in (below)
--   Areas.Find(key)       the area with that def.key
--   Areas.Glow(widget, on)  a pulsing border on a widget's own frame
--   Areas.Swipe(w, line, total, now)  sets the countdown swipe on w.cooldown (icons, circles), see below
--   Areas.LineText(line), Areas.LineIcon(line), Areas.SetFont(fontString, name,
--     size, outline): what a line shows, with values the game hides left out, and the area's font.
--   Areas.ShownText(line): LineText with raid marker codes drawn as icons, for the areas' own text.
--   Areas.DrawColor(line, custom), Areas.CustomColors(): the colour a line is drawn in (its ability type's
--     unless a colour of its own may win) and whether your own colours apply.

local Alerts = CRT.Alerts
local Rules = CRT.AlertRules
local UI = CRT.UI
local Areas = { list = {} }
CRT.AlertAreas = Areas

local TEXT = CRT.Locale("Alerts.Areas", {
    drag = "%s: drag to move",
    show = "Show these alerts",
    cap = "At once",
    grow = "Grow",
    down = "Down",
    up = "Up",
    left = "Left",
    right = "Right",
    center = "Center",
    none = "None",
    thin = "Outline",
    thick = "Thick",
})

local REFRESH_SECONDS = 0.1
local GAP = 4
local MAX_CAP = 10
local DEFAULT_CAP = 3
local DEFAULT_POSITION = { point = "CENTER", relativePoint = "CENTER", x = 0, y = 0 }
local DEFAULT_FONT = "Fonts\\FRIZQT__.TTF"
local OUTLINES = { [""] = true, OUTLINE = true, THICKOUTLINE = true }
local HANDLE_HEIGHT = 20
local WINDOW_MARGIN = 20      -- the main window moved aside sits this far from the screen edge
local HANDLE_MIN_WIDTH = 220
local HANDLE_TITLE_LEFT = 6   -- the title's left edge on the drag box
local HANDLE_RESET_RIGHT = 2  -- Reset's right edge, from the drag box's right
local HANDLE_TITLE_GAP = 4    -- between the title and the settings button
local GLOW_SIZE = 2      -- the border's thickness
local GLOW_OUTSET = 3    -- how far it sits outside the widget
local GLOW_COLOR = "heading" -- the theme's heading colour (the game's gold in Default: Blizzard)
local GLOW_PULSE = 0.4   -- seconds from bright to faint
local GLOW_FAINT = 0.25
local ROW_HEIGHT = 32
local BUTTON_HEIGHT = 24 -- a settings panel button, in the middle of its row
-- The settings panel's rows: label and control, unless a row asks for others, to fit half the tab.
local PANEL_LABEL_WIDTH, PANEL_CONTROL_WIDTH = 120, 180
local COLOR_GAP, COLOR_SWATCH = 5, 40 -- a color row's swatch, after a label as wide as the others'
local COLOR_ROW_GAP = 10 -- between two colour rows on one line
local SLIDER_VALUE_WIDTH = 44 -- a slider's value beside its bar (UI/Controls.lua VALUE_W)
local PANEL_WIDTH = PANEL_LABEL_WIDTH + COLOR_GAP + PANEL_CONTROL_WIDTH + SLIDER_VALUE_WIDTH
local HELP_GAP = UI.HELP_GAP or 4 -- between a row's control and its (?), as UI.HelpRight places it

-- Each direction: the point a widget anchors by, the point of the one before it, and which way the next goes.
local GROW = {
    down = { "TOP", "BOTTOM", 0, -1 },
    up = { "BOTTOM", "TOP", 0, 1 },
    left = { "RIGHT", "LEFT", -1, 0 },
    right = { "LEFT", "RIGHT", 1, 0 },
}
-- With an alignment, the vertical directions anchor by that edge instead of the middle.
local ALIGNED = {
    down = { LEFT = { "TOPLEFT", "BOTTOMLEFT" }, CENTER = { "TOP", "BOTTOM" }, RIGHT = { "TOPRIGHT", "BOTTOMRIGHT" } },
    up = { LEFT = { "BOTTOMLEFT", "TOPLEFT" }, CENTER = { "BOTTOM", "TOP" }, RIGHT = { "BOTTOMRIGHT", "TOPRIGHT" } },
}
local GROW_OPTIONS = {
    { key = "down", label = TEXT.down },
    { key = "up", label = TEXT.up },
    { key = "left", label = TEXT.left },
    { key = "right", label = TEXT.right },
}

local EMPTY = {}

-- True while an area draws a run's lines, false for Previews and tests, which never take a rehearsal's
-- pause or speed. Set by Area:Refresh just before it draws.
local drawingRun = false

local function readable(v)
    return CRT.Timeline.readable(v)
end

local function number(v, default)
    return type(v) == "number" and v or default
end

local function capOf(s)
    return math.max(1, math.min(MAX_CAP, math.floor(number(s.cap, DEFAULT_CAP))))
end

local function report(err)
    if geterrorhandler then
        geterrorhandler()(err)
    end
end

-- What a line shows -----------------------------------------------------------------------

-- The line's text, else its spell's name, else "". Values the game hides never reach a string call.
function Areas.LineText(line)
    local t = line.text
    if readable(t) and type(t) == "string" and t ~= "" then
        return t
    end
    local id = line.spellID
    if readable(id) and type(id) == "number" and CRT.Notes then
        local info = CRT.Notes:SpellInfo(id)
        if info and readable(info.name) and type(info.name) == "string" then
            return info.name
        end
    end
    return ""
end

-- The line's text as an area draws it: LineText with raid marker codes ({cross}, {rt1}) as their icons, as tall
-- as the text (CRT_Core/MarkerText.lua). LineText stays as written, for speech and the game's own timeline.
function Areas.ShownText(line)
    local text = Areas.LineText(line)
    return CRT.MarkerText and CRT.MarkerText(text) or text
end

-- The line's icon, else its spell's icon, else nil.
function Areas.LineIcon(line)
    local icon = line.icon
    if readable(icon) and (type(icon) == "number" or type(icon) == "string") then
        return icon
    end
    local id = line.spellID
    if readable(id) and type(id) == "number" and CRT.Notes then
        local info = CRT.Notes:SpellInfo(id)
        if info and readable(info.icon) and (type(info.icon) == "number" or type(info.icon) == "string") then
            return info.icon
        end
    end
    return nil
end

-- The colour a line is drawn in. Its own colour when it may be drawn (Alerts:OwnColor: a raid note line's always,
-- yours with Use custom colours on); else `custom`, the area's own colour (the bars' Bar colour, the ring
-- colour), with Use custom colours on; else its ability type's colour, or the theme's accent with no known type
-- (Alerts/Colors.lua). The second result says which: "own", "custom" or "type". Nil only with no theme loaded.
function Areas.DrawColor(line, custom)
    local own = Alerts.OwnColor and Alerts:OwnColor(line)
    if own then
        return own, "own"
    end
    if custom and Alerts.CustomColors and Alerts:CustomColors() then
        return custom, "custom"
    end
    local Colors = CRT.AlertColors
    return Colors and Colors.TypeColor(line.abilityType) or nil, "type"
end

-- Whether your own colours apply (Use custom colours on Raid Notes > Alerts): an area's colour rows grey out
-- without it.
function Areas.CustomColors()
    return Alerts.CustomColors and Alerts:CustomColors() or false
end

-- The choices every Font, Outline and Align row offers, shared by the areas and the note callout.
Areas.OUTLINE_OPTIONS = {
    { key = "", label = TEXT.none },
    { key = "OUTLINE", label = TEXT.thin },
    { key = "THICKOUTLINE", label = TEXT.thick },
}
Areas.ALIGN_OPTIONS = {
    { key = "LEFT", label = TEXT.left },
    { key = "CENTER", label = TEXT.center },
    { key = "RIGHT", label = TEXT.right },
}
Areas.OUTLINES = OUTLINES

-- A Font row's choices: every CRT:FontList font, read each time the menu opens so fonts another addon
-- shares later appear. defaultLabel, when given, adds a first choice with the key "default" (the addon's
-- own font, for a display that passes its path to Areas.SetFont).
function Areas.FontOptions(defaultLabel)
    local out = {}
    if defaultLabel then
        out[1] = { key = "default", label = defaultLabel }
    end
    for _, font in ipairs(CRT:FontList()) do
        out[#out + 1] = { key = font.name, label = font.name }
    end
    return out
end

-- Sets a font string to a font from CRT:FontList, only when it changed, so a refresh does not look the font
-- up again. A name with no file ("default", or a shared font that is gone) takes fallbackPath when given,
-- else Friz Quadrata.
function Areas.SetFont(fontString, name, size, outline, fallbackPath)
    outline = OUTLINES[outline] and outline or ""
    local key = tostring(name) .. "|" .. size .. "|" .. outline .. "|" .. tostring(fallbackPath)
    if fontString.crtFontKey == key then
        return
    end
    local path = CRT:FontPath(name) or fallbackPath or DEFAULT_FONT
    fontString:SetFont(path, size, outline)
    -- A file that fails to load leaves the font unset, which GetFont shows.
    if not fontString:GetFont() then
        fontString:SetFont(DEFAULT_FONT, size, outline)
    end
    fontString.crtFontKey = key
end

-- The countdown swipe ------------------------------------------------------------------------

-- Sets w.cooldown to sweep over `total` seconds ending at line.at. It is set only when the run, the line,
-- its time or the rehearsal's state changes, since widgets are pooled by position and lines move up. A Cooldown
-- frame runs on real time, so in a rehearsal run (Alerts:RehearsalTick) the swipe is set from the fight
-- seconds already done and the whole length, both divided by the speed; while the clock stands still it
-- is paused (Cooldown:Pause, where the client has it), and on resume or a speed change it is set again.
-- Previews and tests always swipe on real time. A swipe left paused is resumed before anything else is
-- set on it, so a rehearsal's pause never carries into a real run.
function Areas.Swipe(w, line, total, now)
    local paused, speed, epoch = false, 1, nil
    if drawingRun and Alerts.RehearsalTick then
        paused, speed, epoch = Alerts:RehearsalTick()
    end
    local key = tostring(Alerts.runId) .. "|" .. tostring(line.id) .. "|" .. tostring(line.at) .. "|" .. tostring(epoch)
    if w.swipeKey == key then
        return
    end
    w.swipeKey = key
    local cd = w.cooldown
    if w.swipePaused then
        if cd.Resume then
            cd:Resume()
        end
        w.swipePaused = nil
    end
    if total > 0 and cd.SetCooldown then
        if epoch == nil then
            cd:SetCooldown(line.at - total, total)
        else
            local done = now - (line.at - total)
            cd:SetCooldown(GetTime() - done / speed, total / speed)
            w.swipePaused = paused and cd.Pause and true or nil
            if w.swipePaused then
                cd:Pause()
            end
        end
    elseif cd.Clear then
        cd:Clear()
    end
end

-- Glow --------------------------------------------------------------------------------------

-- A pulsing border just outside the widget, from four textures on a frame of its own made the first
-- time, shown while `on`. Only the addon's own widgets glow.
function Areas.Glow(widget, on)
    local border = widget.glowBorder
    if not on then
        if border and border:IsShown() then
            border.pulse:Stop()
            border:Hide()
        end
        return
    end
    if not border then
        border = CreateFrame("Frame", nil, widget)
        border:SetPoint("TOPLEFT", -GLOW_OUTSET, GLOW_OUTSET)
        border:SetPoint("BOTTOMRIGHT", GLOW_OUTSET, -GLOW_OUTSET)
        border:SetFrameLevel((widget:GetFrameLevel() or 1) + 5)
        local function edge(from, to, width, height)
            local t = border:CreateTexture(nil, "OVERLAY")
            UI.Tint(t, "SetColorTexture", GLOW_COLOR)
            t:SetPoint(from)
            t:SetPoint(to)
            if width then
                t:SetWidth(width)
            else
                t:SetHeight(height)
            end
        end
        edge("TOPLEFT", "TOPRIGHT", nil, GLOW_SIZE)
        edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, GLOW_SIZE)
        edge("TOPLEFT", "BOTTOMLEFT", GLOW_SIZE)
        edge("TOPRIGHT", "BOTTOMRIGHT", GLOW_SIZE)
        local pulse = border:CreateAnimationGroup()
        pulse:SetLooping("BOUNCE")
        local fade = pulse:CreateAnimation("Alpha")
        fade:SetFromAlpha(1)
        fade:SetToAlpha(GLOW_FAINT)
        fade:SetDuration(GLOW_PULSE)
        border.pulse = pulse
        border:Hide()
        widget.glowBorder = border
    end
    if not border:IsShown() then
        border:Show()
        border.pulse:Play()
    end
end

-- The settings panel -------------------------------------------------------------------------
-- The Alerts tab of Raid Notes (Notes/AlertsTab.lua) shows one area's settings at a time in a panel.
-- The common rows (Show these alerts, At once, Grow) are made once; an area's own rows are made the
-- first time it shows and kept, hidden while another area shows.

local Panel = {}
Panel.__index = Panel

local function makeCheck(parent, label, get, set)
    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetSize(24, 24)
    check.labelText = label
    local text = check:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    text:SetPoint("LEFT", check, "RIGHT", 2, 0)
    text:SetText(label)
    check.label = text
    check:SetScript("OnClick", function(self)
        set(self:GetChecked() and true or false)
    end)
    check.refresh = function()
        check:SetChecked(get() and true or false)
    end
    -- an area's own rows are made the first time it shows, after the page is skinned
    if UI and UI.SkinCheckButton then
        UI:SkinCheckButton(check)
    end
    return check
end

-- A row greyed through its enabledIf says why (UX rule 5): a cover over it, made the first time it is greyed, shows
-- its label and the reason enabledIf gives (UI.DisabledCover, UI/Controls.lua). right: a region the cover reaches (a
-- checkbox's label). The slot's opts are read on hover, as they are replaced on every showing.
local function whyCover(frame, label, slot, right)
    if not rawget(frame, "why") then
        frame.why = UI.DisabledCover(frame, function()
            return label
        end, right)
        frame.why.state = function()
            return UI.Usable(slot.opts.enabledIf)
        end
    end
    return frame.why
end

local function copyColor(c)
    return { c[1], c[2], c[3], c[4] }
end

-- A row with a label and a swatch that opens the game's color picker (with opacity). get() returns
-- { r, g, b, a }; set(color) is given a new table. The picker writes through the set it opened with, so
-- one left open never writes into another area's settings, and Cancel puts the old color back.
local function makeColor(parent, label, slot, changed)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(PANEL_LABEL_WIDTH + COLOR_GAP + COLOR_SWATCH, ROW_HEIGHT)
    row.colorLabel = label
    local text = row:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    text:SetPoint("LEFT", row, "LEFT", 0, 0)
    text:SetWidth(PANEL_LABEL_WIDTH)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    text:SetText(label)
    local swatch = CreateFrame("Button", nil, row)
    swatch:SetSize(COLOR_SWATCH, 20)
    swatch:SetPoint("LEFT", row, "LEFT", PANEL_LABEL_WIDTH + COLOR_GAP, 0)
    swatch.edge = swatch:CreateTexture(nil, "BACKGROUND")
    swatch.edge:SetAllPoints()
    swatch.edge:SetColorTexture(0.5, 0.5, 0.5, 1)
    swatch.tex = swatch:CreateTexture(nil, "ARTWORK")
    swatch.tex:SetPoint("TOPLEFT", 1, -1)
    swatch.tex:SetPoint("BOTTOMRIGHT", -1, 1)
    row.swatch = swatch
    row.refresh = function()
        local c = slot.opts.get()
        swatch.tex:SetColorTexture(c[1], c[2], c[3], 1)
        if slot.opts.enabledIf then
            local on, reason = UI.Usable(slot.opts.enabledIf)
            swatch:SetEnabled(on)
            swatch:SetAlpha(on and 1 or 0.4)
            text:SetAlpha(on and 1 or 0.5)
            whyCover(row, label, slot):Set(on, reason)
        end
    end
    swatch:SetScript("OnClick", function()
        if not ColorPickerFrame then
            return
        end
        local set = slot.opts.set -- this showing's settings, kept until the picker closes
        -- the shared picker (UI/Controls.lua), with opacity; it puts the colour back on cancel
        CRT.UI.PickColor(copyColor(slot.opts.get()), function(c)
            set(c)
            changed()
        end, { hasOpacity = true })
    end)
    return row
end

-- Reads every row of the area shown again.
function Panel:Refresh()
    if not (self.area and self.common) then
        return
    end
    if not self.area.def.noCommon then
        for _, row in ipairs(self.common) do
            row.refresh()
        end
    end
    local rows = self.rows[self.area]
    for i = 1, self.cursor do
        rows[i].row.refresh()
    end
end

-- After any change: the area redraws at once, the rows show the new values, and the tab hears of it.
function Panel:Changed()
    if self.area then
        self.area:Refresh()
    end
    self:Refresh()
    if self.onChange then
        self.onChange()
    end
end

-- The next of the shown area's own rows: the one made the first time it showed, or a new one from
-- make(slot). slot.opts is replaced on every showing, before any control is made (a control reads its
-- value as it is made), so the rows always read fresh settings.
function Panel:NextSlot(opts, make)
    local rows = self.rows[self.area]
    self.cursor = self.cursor + 1
    local slot = rows[self.cursor]
    if slot then
        slot.opts = opts
    else
        slot = { opts = opts }
        slot.row = make(slot)
        rows[self.cursor] = slot
    end
    return slot
end

-- opts.help: a (?) after the row's control, a child of the row so it hides with it.
local function addHelp(row, label, help)
    if help then
        row.help = UI.HelpRight(row, label, help, { parent = row })
    end
    return row
end

function Panel:Dropdown(label, opts)
    local slot = self:NextSlot(opts, function(slot)
        return addHelp(UI.Dropdown(self.frame, label, {
            options = function()
                local o = slot.opts.options
                return type(o) == "function" and o() or o
            end,
            get = function()
                return slot.opts.get()
            end,
            set = function(key)
                slot.opts.set(key)
                self:Changed()
            end,
            width = opts.width or PANEL_CONTROL_WIDTH,
            labelWidth = opts.labelWidth or PANEL_LABEL_WIDTH,
            enabledIf = function()
                return UI.Usable(slot.opts.enabledIf)
            end,
            decorate = opts.decorate and function(button, option)
                return slot.opts.decorate and slot.opts.decorate(button, option)
            end,
        }), label, opts.help)
    end)
    slot.row.panelW = (opts.labelWidth or PANEL_LABEL_WIDTH) + COLOR_GAP + (opts.width or PANEL_CONTROL_WIDTH)
    slot.row.beside = opts.beside
    return slot.row
end

function Panel:Slider(label, opts)
    local slot = self:NextSlot(opts, function(slot)
        return addHelp(UI.Slider(self.frame, label, {
            min = opts.min,
            max = opts.max,
            step = opts.step,
            format = opts.format,
            toDisplay = opts.toDisplay,
            fromDisplay = opts.fromDisplay,
            onRelease = opts.onRelease,
            width = opts.width or PANEL_CONTROL_WIDTH,
            labelWidth = opts.labelWidth or PANEL_LABEL_WIDTH,
            get = function()
                return slot.opts.get()
            end,
            set = function(value)
                slot.opts.set(value)
                self:Changed()
            end,
            enabledIf = function()
                return UI.Usable(slot.opts.enabledIf)
            end,
        }), label, opts.help)
    end)
    slot.row.panelW = (opts.labelWidth or PANEL_LABEL_WIDTH) + COLOR_GAP + (opts.width or PANEL_CONTROL_WIDTH) + SLIDER_VALUE_WIDTH
    slot.row.beside = opts.beside
    return slot.row
end

-- help, if given, is a (?) tooltip after the label. enabledIf(), if given, returns ok, reason: greys the box out while not ok.
function Panel:Check(label, get, set, help, enabledIf)
    local slot = self:NextSlot({ get = get, set = set, enabledIf = enabledIf }, function(slot)
        local check = makeCheck(self.frame, label, function()
            return slot.opts.get()
        end, function(on)
            slot.opts.set(on)
            self:Changed()
        end)
        local read = check.refresh
        check.refresh = function()
            read()
            local on, reason = UI.Usable(slot.opts.enabledIf)
            check:SetEnabled(on)
            check.label:SetAlpha(on and 1 or 0.5)
            if slot.opts.enabledIf or check.why then
                whyCover(check, label, slot, check.label):Set(on, reason)
            end
        end
        if help then
            -- a child of the check, so it hides with its row
            check.help = UI.HelpRight(check, label, help, { parent = check })
        end
        return check
    end)
    return slot.row
end

function Panel:Color(label, get, set, enabledIf)
    local slot = self:NextSlot({ get = get, set = set, enabledIf = enabledIf }, function(slot)
        return makeColor(self.frame, label, slot, function()
            self:Changed()
        end)
    end)
    return slot.row
end

-- A button as wide as its label (UI.PanelButton), for an action such as Test speech. enabledIf(), if given,
-- greys it out while it is false.
function Panel:Button(label, onClick, enabledIf)
    local slot = self:NextSlot({ onClick = onClick, enabledIf = enabledIf }, function(slot)
        local button = UI.PanelButton(self.frame, label, BUTTON_HEIGHT, function()
            slot.opts.onClick()
        end)
        button.isButton = true
        button.refresh = function()
            local on, reason = UI.Usable(slot.opts.enabledIf)
            button:SetEnabled(on)
            if slot.opts.enabledIf or button.why then
                whyCover(button, label, slot):Set(on, reason)
            end
        end
        return button
    end)
    return slot.row
end

function Panel:Place(row, y, x)
    row:ClearAllPoints()
    if row.isButton then
        -- a button is lower than its row, so it sits in the middle of it
        row:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 0, y - (ROW_HEIGHT - BUTTON_HEIGHT) / 2)
    elseif row.labelText then
        -- A checkbox is smaller than its row, so it sits in the middle of it.
        row:SetPoint("TOPLEFT", self.frame, "TOPLEFT", -4, y - (ROW_HEIGHT - 24) / 2)
    else
        row:SetPoint("TOPLEFT", self.frame, "TOPLEFT", x or 0, y)
    end
    row:Show()
end

-- The common rows read the shown area's settings as they are made, so they wait for the first area.
local function buildCommon(panel)
    local frame = panel.frame
    local function s()
        return panel.area:Settings()
    end
    panel.common = {
        makeCheck(frame, TEXT.show, function()
            return s().shown
        end, function(on)
            s().shown = on
            panel:Changed()
        end),
        UI.Slider(frame, TEXT.cap, {
            min = 1,
            max = MAX_CAP,
            labelWidth = PANEL_LABEL_WIDTH,
            width = PANEL_CONTROL_WIDTH,
            get = function()
                return capOf(s())
            end,
            set = function(value)
                s().cap = value
                panel:Changed()
            end,
        }),
        UI.Dropdown(frame, TEXT.grow, {
            options = GROW_OPTIONS,
            labelWidth = PANEL_LABEL_WIDTH,
            width = PANEL_CONTROL_WIDTH,
            get = function()
                return GROW[s().grow] and s().grow or "down"
            end,
            set = function(key)
                s().grow = key
                panel:Changed()
            end,
        }),
    }
    panel.growRow = panel.common[3]
    panel.showCheck = panel.common[1] -- Show these alerts (Start here's alert links spotlight it)
    for _, row in ipairs(panel.common) do
        row:Hide()
    end
end

-- Shows one area's rows, top to bottom, and hides every other area's. The panel's height follows.
function Panel:Select(area)
    self.area = area
    if not self.common then
        buildCommon(self)
    end
    for other, rows in pairs(self.rows) do
        if other ~= area then
            for _, slot in ipairs(rows) do
                slot.row:Hide()
            end
        end
    end
    self.rows[area] = self.rows[area] or {}
    self.cursor = 0
    if area.def.settings then
        area.def.settings(self, area:Settings())
    end
    -- A row that an earlier showing made but this one did not ask for stays hidden.
    local rows = self.rows[area]
    for i = self.cursor + 1, #rows do
        rows[i].row:Hide()
    end
    local y = 0
    for _, row in ipairs(self.common) do
        -- an area with its own direction (def.noGrow) has no Grow row, and one with def.noCommon none of them
        if area.def.noCommon or (row == self.growRow and area.def.noGrow) then
            row:Hide()
        else
            self:Place(row, y)
            y = y - ROW_HEIGHT
        end
    end
    -- A colour row after another goes beside it while both fit the panel's width, so the rows fit the tab; so does a
    -- row that asks to (opts.beside) after a dropdown or slider, while both fit.
    local colorW = PANEL_LABEL_WIDTH + COLOR_GAP + COLOR_SWATCH
    local x, lastColor = 0, false
    for i = 1, self.cursor do
        local row = rows[i].row
        local isColor = row.colorLabel ~= nil
        local before = i > 1 and rows[i - 1].row or nil
        if isColor and lastColor and x + COLOR_ROW_GAP + colorW * 2 <= PANEL_WIDTH then
            x = x + colorW + COLOR_ROW_GAP
            y = y + ROW_HEIGHT -- back onto the line just placed
        elseif row.beside and before and before.panelW and row.panelW
            and x + before.panelW + COLOR_ROW_GAP + row.panelW <= PANEL_WIDTH then
            x = x + before.panelW + COLOR_ROW_GAP
            y = y + ROW_HEIGHT -- back onto the line just placed
        else
            x = 0
        end
        self:Place(row, y, x)
        y = y - ROW_HEIGHT
        lastColor = isColor
    end
    self.frame:SetHeight(-y)
    self:Refresh()
end

-- Areas.Panel(parent, onChange) -> panel, with panel.frame a Frame of its own on parent:
--   panel:Select(area)   shows that area's rows: Show these alerts, At once, Grow, then its own. `area` may
--                        also be any table shaped like one, { def = { settings, noCommon }, Settings(), Refresh() },
--                        for a display that is not an area (the note callout, Notes/Alert.lua's PanelEntry);
--                        def.noCommon leaves out the three common rows
--   panel.area           the area it shows
--   panel:Refresh()      reads every row again
--   panel:Dropdown/Slider/Check/Color/Button  what def.settings(panel, s) adds its rows with
-- onChange() is called after any change made on it.
function Areas.Panel(parent, onChange)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(PANEL_WIDTH, ROW_HEIGHT)
    local panel = setmetatable({ frame = frame, rows = {}, cursor = 0, onChange = onChange }, Panel)
    -- the rows' width with a (?) after a control: what a parent that clips the panel must leave room for
    panel.fullWidth = PANEL_WIDTH + HELP_GAP + (UI.HELP_SIZE or 20)
    return panel
end

-- The area with this key ("icons", "texts", "bars", "circles" or "timeline"), or nil.
function Areas.Find(key)
    for _, area in ipairs(Areas.list) do
        if area.def.key == key then
            return area
        end
    end
    return nil
end

-- The area -----------------------------------------------------------------------------------

local Area = {}
Area.__index = Area

function Area:Settings()
    if self.def.store then
        return self.def.store()
    end
    local alerts = CRT.db.alerts
    alerts.areas = alerts.areas or {}
    local s = alerts.areas[self.def.settingsKey]
    if not s then
        s = {}
        alerts.areas[self.def.settingsKey] = s
    end
    return s
end

-- Its place, drag, nudge, reset and anchor are the shared helper's (UI/Placement.lua): self.placement.
function Area:ApplyPosition()
    self.placement:Apply()
end

function Area:ResetPosition()
    self.placement:Reset()
end

-- The drag box is wide enough for the whole title left of the gear and Reset, never narrower
-- than before. Measured again whenever Previews turn on, so a font change applies.
function Area:MeasureHandle()
    local title = self.handleTitle
    if not (title and self.handle) then
        return
    end
    local P = UI.Placement
    local titleWidth = title.GetUnboundedStringWidth and title:GetUnboundedStringWidth() or title:GetStringWidth()
    self.handleMin = math.max(HANDLE_MIN_WIDTH, math.ceil(HANDLE_TITLE_LEFT + titleWidth + HANDLE_TITLE_GAP + P.GEAR_SIZE + P.GEAR_GAP + CRT.UI.ResetButtonWidth() + HANDLE_RESET_RIGHT))
    self.handle:SetWidth(self.handleMin)
end

function Area:Build()
    if self.frame then
        return
    end
    local key = self.def.key
    local frame = CreateFrame("Frame", "CowfeeRaidToolsAlert" .. key:sub(1, 1):upper() .. key:sub(2), UIParent)
    self.frame = frame
    frame:SetSize(HANDLE_MIN_WIDTH, HANDLE_HEIGHT)
    UI:RegisterLayer(self.def.layer, frame)
    frame:SetClampedToScreen(true)

    local handle = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    self.handle = handle
    handle:SetSize(HANDLE_MIN_WIDTH, HANDLE_HEIGHT)
    handle:SetPoint("BOTTOM", frame, "TOP", 0, 2)
    self.handleBelow = false
    handle:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    UI.Tint(handle, "SetBackdropColor", "surface", 0.9) -- the theme's field colour under its heading-coloured edge
    UI.Tint(handle, "SetBackdropBorderColor", "heading")
    local title = handle:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    title:SetPoint("LEFT", 6, 0)
    title:SetText(format(TEXT.drag, self.title))
    handle.reset = CRT.UI.ResetButton(handle, function()
        self:ResetPosition()
    end)
    handle.reset:SetPoint("RIGHT", -2, 0)
    self.handleTitle = title
    self:MeasureHandle()
    handle:Hide()
    frame:Hide()

    -- Dragged by its drag box and held by its center, which is the first alert's center. The gear (Placement,
    -- and Settings: Raid Notes > Alerts on this area) goes left of Reset.
    handle.gear = self.placement:Attach(frame, handle, { reset = handle.reset })
end

-- Lays out up to `cap` lines on pooled widgets and hides the rest. `more` is how many the source left
-- out; lines past the cap are added to it.
function Area:Draw(lines, now, s, more)
    local def, frame, pool = self.def, self.frame, self.pool
    local n = math.min(#lines, capOf(s))
    local grow = GROW[s.grow] and s.grow or "down"
    local g = GROW[grow]
    local align = def.align and ALIGNED[grow] and ALIGNED[grow][def.align(s)]
    local point, relative = g[1], g[2]
    if align then
        point, relative = align[1], align[2]
    end
    -- Two widgets' frames are the gap and both their borders apart; the first sits its border in from the
    -- area's edge it anchors by, so the area holds the border and its center stays the first widget's.
    local gap, inset = GAP, 0
    if def.space then
        gap, inset = def.space(s, frame)
        gap, inset = number(gap, GAP), number(inset, 0)
    end
    local step = gap + 2 * inset
    local ix = point:find("LEFT") and inset or point:find("RIGHT") and -inset or 0
    local iy = point:find("TOP") and -inset or point:find("BOTTOM") and inset or 0

    -- When each line id first showed, kept by id so it survives the line moving to another widget, and
    -- forgotten when a new run starts. A rehearsal that starts part-way into a line's lead counts it as
    -- shown from where the lead began (never before the fight's start), so its bar and swipe start there.
    local shownAt, seen = self.shownAt, self.seen
    if self.shownRun ~= Alerts.runId then
        self.shownRun = Alerts.runId
        for id in pairs(shownAt) do
            shownAt[id] = nil
        end
    end
    local fightStart = drawingRun and Alerts.IsRehearsal and Alerts:IsRehearsal() and Alerts:TimeAt(0)
    for i = 1, n do
        local line, w = lines[i], pool[i]
        if not w then
            w = def.make(frame)
            pool[i] = w
        end
        local id, at = line.id, nil
        if id ~= nil then
            seen[id] = true
            at = shownAt[id]
            -- a rehearsal started again earlier on its clock: the line shows anew from now
            if not at or at > now then
                at = now
                if fightStart then
                    local lead = def.lead and def.lead(line, s) or line.warn
                    if type(lead) == "number" then
                        at = math.min(now, math.max(line.at - lead, fightStart))
                    end
                end
                shownAt[id] = at
            end
        end
        def.draw(w, line, now, s, at)
        if not def.layout then
            w:ClearAllPoints()
            if i == 1 then
                w:SetPoint(point, frame, point, ix, iy)
            else
                w:SetPoint(point, pool[i - 1], relative, g[3] * step, g[4] * step)
            end
        end
        w:Show()
        Areas.Glow(w, line.glow == true and now >= line.at)
    end
    for id in pairs(shownAt) do
        if not seen[id] then
            shownAt[id] = nil
        end
    end
    for id in pairs(seen) do
        seen[id] = nil
    end
    for i = n + 1, #pool do
        local w = pool[i]
        if w:IsShown() then
            w:Hide()
        end
        Areas.Glow(w, false)
    end

    self.count = n
    self.more = (more or 0) + (#lines - n)
    local below = grow == "up"
    if def.layout then
        -- the area places its widgets itself, and is the size it says
        local width, height
        width, height, below = def.layout(self, n, now, s)
        frame:SetSize(width, height)
        self.handle:SetWidth(math.max(self.handleMin or HANDLE_MIN_WIDTH, width))
        below = below and true or false
    elseif n > 0 then
        -- The area is the first widget's size and its border, so that widget sits on the saved center. With an
        -- alignment it is as wide as the drag box, so the aligned edge stays put as the texts change.
        local width, height = pool[1]:GetWidth(), pool[1]:GetHeight()
        if align then
            width = HANDLE_MIN_WIDTH
        end
        width, height = width + 2 * inset, height + 2 * inset
        frame:SetSize(width, height)
        self.handle:SetWidth(math.max(self.handleMin or HANDLE_MIN_WIDTH, width))
    end
    -- The drag box sits on the side the widgets don't grow into.
    if self.handleBelow ~= below then
        self.handleBelow = below
        self.handle:ClearAllPoints()
        if below then
            self.handle:SetPoint("TOP", frame, "BOTTOM", 0, -2)
        else
            self.handle:SetPoint("BOTTOM", frame, "TOP", 0, 2)
        end
    end
    frame:SetShown(n > 0 or self.preview)
    if def.after then
        def.after(self, n, self.more)
    end
end

-- The test lines still to show, soonest first, or nil once every one has passed.
local function testLines(self, now)
    local out, left = {}, false
    for _, line in ipairs(self.testList) do
        if now < line.at + math.max(0, number(line.hold, 0)) then
            left = true
            if not line.warn or now >= line.at - line.warn then
                out[#out + 1] = line
            end
        end
    end
    if not left then
        self.testList = nil
        return nil
    end
    table.sort(out, function(a, b)
        return a.at < b.at
    end)
    return out
end

-- The run's lines for this area at `now` (the engine's time) and how many were left out, or nil while no run
-- goes or the area is off: nothing shows while the area is off, whichever block the lines come from.
function Area:RunLines(now, s)
    if not (s.shown and Alerts.running) then
        return nil
    end
    local cap = capOf(s)
    local lines, more
    if self.def.lines then
        lines, more = self.def.lines(now, s, cap)
    else
        lines, more = Rules.Area(Alerts:Lines(now), now, self.def.output, cap)
    end
    return lines or EMPTY, more
end

-- Whether the area showed its Previews samples at its last refresh: Previews on and nothing of a run to show.
-- While a run has alerts for a shown area (a pull, a rehearsal, or a Test of an alert), it draws them in place of
-- the samples, so a Test made with Previews on shows the alert as set; the drag box stays. A run with nothing
-- for the area right now (a test whose alert has played, a pull before its first alert) leaves the samples.
function Area:ShowsSamples()
    return self.sampling and true or false
end

-- Whether the area draws the engine's run (on its time), rather than samples or its own test lines; as decided
-- at its last refresh, so a per-frame mover keeps the clock the area drew on.
function Area:DrawsRun()
    return self.drawsRun and true or false
end

function Area:Refresh()
    if not self.frame then
        return
    end
    local s = self:Settings()
    self.handle:SetShown(self.preview)
    local lines, more, now
    local sampling = false
    drawingRun = false
    if self.testList and not self.preview then
        now = GetTime()
        lines = testLines(self, now)
    end
    if not lines then
        local runNow = Alerts.Now and Alerts:Now() or GetTime()
        local run, runMore = self:RunLines(runNow, s)
        if run and (#run > 0 or not self.preview) then
            lines, more, now, drawingRun = run, runMore, runNow, true
        elseif self.preview then
            now = GetTime()
            lines, sampling = self.def.sample(now) or EMPTY, true
        else
            lines, now = EMPTY, GetTime()
        end
    end
    self.sampling, self.drawsRun = sampling, drawingRun
    self:Draw(lines, now, s, more)
end

-- From the ticker: nothing to do unless a run, a preview or a test is going.
function Area:Tick()
    if not self.frame then
        return
    end
    if not (Alerts.running or self.preview or self.testList) then
        if not self.idle then
            self.idle = true
            self:Draw(EMPTY, 0, self:Settings())
        end
        return
    end
    self.idle = false
    self:Refresh()
end

function Area:Test(lines)
    self:Build()
    self.testList = type(lines) == "table" and lines or nil
    self.idle = false
    self:Refresh()
end

function Area:Visible()
    local out = {}
    for i = 1, self.count do
        out[i] = self.pool[i]
    end
    return out
end

-- The settings live on Raid Notes > Alerts: this opens that tab on this area.
function Area:Open()
    if CRT.NoteAlertsTab then
        CRT.NoteAlertsTab.Select(self.def.key)
    end
    if CRT.NotesPage then
        CRT.NotesPage.Open("alerts")
    end
    if UI.previewing then
        self:MoveWindowAside()
    end
end

-- While Previews are on, the main window would cover the area being tuned: for this session it moves to
-- the screen side away from the area. Its saved place is untouched (a drag still saves as usual) and it
-- goes back there when Previews turn off. A window the player has dragged since stays where they put it.
function Area:MoveWindowAside()
    local f = UI.frame
    if not f or UI.windowParked == "dragged" then
        return
    end
    local dx = self.placement:ScreenOffset()
    local left = (dx or 0) >= 0
    local _, cy = f:GetCenter()
    local _, uy = UIParent:GetCenter()
    local scale = (f.GetEffectiveScale and f:GetEffectiveScale() or 1)
    local uscale = (UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1)
    local dy = ((cy or 0) * scale - (uy or 0) * uscale) / scale
    local point = left and "LEFT" or "RIGHT"
    f:ClearAllPoints()
    f:SetPoint(point, UIParent, point, left and WINDOW_MARGIN or -WINDOW_MARGIN, dy)
    UI.windowParked = true
end

-- Previews off: the main window goes back to its saved place, unless the player moved it meanwhile.
UI:RegisterPreview("alertwindow", function(on)
    if not on and UI.windowParked then
        if UI.windowParked == true then
            UI:ApplyWindowPosition()
        end
        UI.windowParked = nil
    end
end)

function Areas.New(def)
    local area = setmetatable({ def = def, title = def.title, pool = {}, count = 0, more = 0,
        preview = false, shownAt = {}, seen = {} }, Area)
    Areas.list[#Areas.list + 1] = area
    -- its key ("alerttexts", "alertbars", ...) is saved as the anchor of anything anchored to it
    area.placement = UI.Placement.Define("alert" .. def.key, {
        title = def.title,
        store = function()
            return area:Settings()
        end,
        default = def.defaultPosition or DEFAULT_POSITION,
        build = function()
            area:Build()
        end,
        settings = function()
            area:Open()
        end,
    })
    UI:RegisterPreview("alert" .. def.key, function(on)
        area:Build()
        if on then
            area:MeasureHandle()
        end
        area.preview = on and true or false
        area.idle = false
        area:Refresh()
    end)
    return area
end

-- Every area, back where it starts (Dev:ResetAllPositions).
function Areas:ResetAllPositions()
    for _, area in ipairs(self.list) do
        area:ResetPosition()
    end
end

-- Between refreshes: what moves with time on the widgets on screen (def.move), on the clock the area last drew
-- on. The lines are the last refresh's; nothing is worked out again.
function Area:Move()
    local now = self.drawsRun and Alerts.Now and Alerts:Now() or GetTime()
    local move, pool = self.def.move, self.pool
    for i = 1, self.count do
        move(pool[i], now)
    end
end

-- Every area redrawn now: the ticker's refresh, and the moment a sound cue plays (Alerts/Speech.lua OnZero), so
-- the areas' NOW and the sound are the same moment.
function Areas:TickAll()
    for _, area in ipairs(Areas.list) do
        -- One area failing must not stop the others.
        -- A failure is reported once, until the area works again.
        local ok, err = pcall(area.Tick, area)
        if ok then
            area.failed = nil
        elseif not area.failed then
            area.failed = true
            report(err)
        end
    end
end

if CRT.AlertSpeech and CRT.AlertSpeech.OnZero then
    CRT.AlertSpeech:OnZero(function()
        Areas:TickAll()
    end)
end

-- One ticker for every area. It builds them at login, once the saved settings are in.
local ticker = CreateFrame("Frame")
local elapsed = 0
ticker:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed < REFRESH_SECONDS then
        -- every frame between refreshes, only areas with something on screen that moves; a failure is reported
        -- once and the area then moves only at its refreshes, so it never floods
        for _, area in ipairs(Areas.list) do
            if area.def.move and area.count > 0 and not area.moveFailed then
                local ok, err = pcall(area.Move, area)
                if not ok then
                    area.moveFailed = true
                    report(err)
                end
            end
        end
        return
    end
    elapsed = 0
    Areas:TickAll()
end)
ticker:RegisterEvent("PLAYER_LOGIN")
ticker:SetScript("OnEvent", function()
    for _, area in ipairs(Areas.list) do
        area:Build()
    end
end)

-- The Addon check's Mech Alerts column (CRT_Core/AddonCheck.lua): on while any alert area is shown, the bars
-- (Alerts/Bars.lua) or an area here. Nil in a harness that loads this file alone.
if CRT.AddonCheck then
    CRT.AddonCheck:Register({ key = "alerts", label = "Mech Alerts", order = 30, on = function()
        local alerts = CRT.db.alerts
        if alerts.bars and alerts.bars.shown ~= false then
            return true
        end
        for _, area in pairs(alerts.areas or {}) do
            if type(area) == "table" and area.shown ~= false then
                return true
            end
        end
        return false
    end })
end
