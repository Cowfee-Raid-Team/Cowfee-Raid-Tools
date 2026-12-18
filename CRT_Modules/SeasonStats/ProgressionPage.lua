local ADDON, CRT = ...

-- Season Stats > Progression (the third tab, built the first time it opens; SeasonStats/Page.lua): the plan for a
-- season and team (CRT.SeasonProgress, SeasonStats/Progression.lua) beside the team's real progress. It shares the Raid
-- tab's Season and Difficulty picks and the page's Team filter (Stats:Scope), each a dropdown of its own on the title
-- row. Under the tabs: Edit plan (Done while editing) and Send to team at the right end of the tab row; a settings row
-- in the Edit Mode style (Weeks in season slider, Raid nights a week dropdown with its (?), Starts with -/+ day steppers
-- while editing); the plan's status line, Use (Team plan / My plan, only when both exist) and Show (Plan and actual,
-- Plan only, Actual only); then the chart: a row per boss of the season's route, the plan bar (accent, see-through with
-- an edge) running night after night from night 1, the actual bar (solid, good when killed, warn with "so far" while
-- not) on the nights the pulls happened, a week grid labelled W1..Wn, and a tooltip per row. Edit plan swaps the chart
-- for a table (boss, pulls low, pulls high, raid nights in number boxes). Under it three stat cards (UI.StatCard: Plan,
-- Killed, Against plan) and the First kills list. Colours are theme keys (CRT_Dev/StyleGuide.md), layout numbers in L,
-- wording in TEXT. P.view keeps the parts for the harness (CRT_Dev/Tests/run_season_progress.js).

local Stats = CRT.SeasonStats
local Prog = CRT.SeasonProgress
local UI = CRT.UI
local P = {}
CRT.SeasonProgressPage = P

local L = {
    left = 8, right = 8, filterTop = -2, seasonX = 190, seasonLabelW = 50, seasonW = 200, groupX = 470, groupLabelW = 64,
    groupW = 130, scopeX = 690, scopeLabelW = 40, scopeW = 130, -- the title row, where the Raid tab has its dropdowns
    buttonH = 22, buttonGap = 6, tabGap = 16, -- Edit plan and Send to team on the tab row
    setTop = -68, labelW = 116, weeksW = 140, perWeekW = 60, setGap = 20, startDateW = 90, stepGap = 4, -- the settings row
    statusTop = -106, statusW = 520, useX = 560, useLabelW = 34, useW = 120, showX = 790, showLabelW = 40, showW = 180,
    chartTop = -136, chartBottom = -384, nameW = 150, axisH = 16, rowPad = 2, barGap = 2, textPad = 4, rowTextPad = 2,
    weekLabelW = 30, minWeekW = 26,
    -- the edit table: a box is its text's height plus editBoxPad, a row the box plus editRowPad
    editColW = 70, editBoxPad = 8, editRowPad = 4, editX = { low = 220, high = 310, nights = 400 },
    cardsTop = -392, cardH = 54, cardGap = 10, cardPad = 10, cards = 3,
    listTop = -454, linePad = 4, listCols = 3, -- a First kills line is its text's height plus linePad
}

-- Some keys below format two or more values (%s, %d) in a fixed order: a translation keeps that order (see Locale.lua).
local TEXT = CRT.Locale("SeasonStats.ProgressionPage", {
    season = "Season", difficulty = "Difficulty", team = "Team",
    edit = "Edit plan", done = "Done", send = "Send to team",
    editTip = "Set the pulls and raid nights you expect for each boss.",
    sendTip = "Sends this plan to your group. Raiders running CRT see it on Season Stats > Progression.",
    weeks = "Weeks in season", weeksTip = "How many weeks the plan covers.",
    perWeek = "Raid nights a week",
    perWeekHelp = "Raid nights in a week, for the plan and the axis. It starts as the number of days ticked in the Late Tracker's schedule, or 2 with none ticked.",
    starts = "Starts", earlier = "-", later = "+", earlierTip = "A day earlier", laterTip = "A day later",
    readOnly = "This is the team's plan, so it can't be changed. Edit plan makes your own copy.",
    use = "Use", useTeam = "Team plan", useOwn = "My plan",
    show = "Show", showBoth = "Plan and actual", showPlan = "Plan only", showActual = "Actual only",
    statusNew = "Your plan, not sent yet.", statusChanged = "Your plan, changed since it was sent.",
    statusSent = "Sent to %s at %s.", statusFrom = "Plan from %s on %s.",
    statusNone = "No plan yet. Click Edit plan to make one.", statusNoneRaider = "No plan from your raid leader yet.",
    statusAll = "%s Your kills from all raids: you don't have the team %s.",
    week = "W%d",
    pulls = "%d pulls", pullsRange = "%d-%d pulls", pull = "%d pull", nights = "%d nights", night = "%d night",
    barText = "%s · %s", soFar = "%s so far",
    columns = { name = "Boss", low = "Pulls low", high = "Pulls high", nights = "Raid nights" },
    tipKill = "First kill %s on pull %d", tipProgress = "Not killed yet, %d pulls so far", tipNone = "Not pulled yet",
    tipNights = "Nights to kill: %d", tipNightsSoFar = "Nights so far: %d",
    tipPlan = "Plan: %s", tipNoPlan = "No plan for this boss.", tipPlanned = "Planned kill by %s",
    planCard = "Plan: %s", fits = "Fits: %d of %d nights", over = "Over by %s",
    killedCard = "%d of %d", killedLabel = "Killed: %s, %s",
    againstLabel = "Against plan", ahead = "%s ahead", behind = "%s behind", onPlan = "On plan", none = "-",
    againstTip = "The latest kill, %s, against the last night the plan gave it.",
    againstNone = "No boss with a plan is killed yet.",
    planTip = "%d nights planned. The season has %d: %d weeks of %d raid nights.",
    firstKills = "First kills",
    listKilled = "%d. %s: %s, %s", listProgress = "%s: in progress", listNone = "%s: -",
    pullsNights = "%s, %s",
})
P.TEXT = TEXT

local view -- the parts, once built
local shared -- the Raid tab's picks (season, group), from Page.lua
local pstate = { show = "both", editing = false }

local function text(parent, font, x, y, width)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "CRTFontSmall")
    fs:SetPoint("TOPLEFT", x, y)
    if width then
        fs:SetWidth(width)
        fs:SetWordWrap(false)
    end
    fs:SetJustifyH("LEFT")
    return fs
end

local function showTip(owner, lines)
    UI.TooltipOwner(GameTooltip, owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(lines[1])
    for i = 2, #lines do
        GameTooltip:AddLine(lines[i], 1, 1, 1, true)
    end
    GameTooltip:Show()
end

local function hideTip()
    GameTooltip:Hide()
end

local function season()
    return shared and shared.season
end

local function group()
    return shared and shared.group
end

-- The team the plan shown is for: the page's Team filter, or a team picked here that you don't have (a received
-- plan's, pstate.planTeam), which the filter can't hold.
local function team()
    return pstate.planTeam or Stats:Scope()
end

-- The counters' scope beside it: the filter's, or All for a team you don't have.
local function countScope()
    return pstate.planTeam and Stats.ALL or Stats:Scope()
end

-- The Team dropdown: the page's filter (Stats.ScopeOptions), and any team with a plan for the season shown.
local function teamOptions()
    local out = Stats.ScopeOptions()
    local seen = {}
    for _, o in ipairs(out) do
        seen[o.key] = true
    end
    local db = Prog.DB()
    for _, store in ipairs({ db.own, db.shared }) do
        local list = {}
        for name in pairs(type(store[season()]) == "table" and store[season()] or {}) do
            list[#list + 1] = name
        end
        table.sort(list)
        for _, name in ipairs(list) do
            if not seen[name] then
                seen[name] = true
                out[#out + 1] = { key = name, label = name }
            end
        end
    end
    return out
end

local function teamLabel(key)
    for _, o in ipairs(teamOptions()) do
        if o.key == key then
            return o.label
        end
    end
    return tostring(key)
end

-- Words ----------------------------------------------------------------------------------------------------------------

local function pullsWord(n)
    return (n == 1 and TEXT.pull or TEXT.pulls):format(n)
end

local function nightsWord(n)
    return (n == 1 and TEXT.night or TEXT.nights):format(n)
end

-- "45-65 pulls · 2 nights", "11 pulls · 1 night"
function P.PlanText(v)
    local pulls = v.low == v.high and pullsWord(v.low) or TEXT.pullsRange:format(v.low, v.high)
    return TEXT.barText:format(pulls, nightsWord(v.nights))
end

-- "27 pulls · 1 night", "40 pulls · 2 nights so far"
function P.ActualText(a)
    local s = TEXT.barText:format(pullsWord(a.pulls), nightsWord(a.nights))
    return a.killed and s or TEXT.soFar:format(s)
end

-- The tooltip of a boss's row: its name, its first kill (or how far it is), nights to kill, the plan and its kill date.
function P.TipLines(row, eff, slots)
    local lines = { row.name }
    local a = row.actual
    if a and a.killed then
        lines[#lines + 1] = TEXT.tipKill:format(Prog.ShortDate(a.killAt), a.pulls)
        lines[#lines + 1] = TEXT.tipNights:format(a.nights)
    elseif a then
        lines[#lines + 1] = TEXT.tipProgress:format(a.pulls)
        lines[#lines + 1] = TEXT.tipNightsSoFar:format(a.nights)
    else
        lines[#lines + 1] = TEXT.tipNone
    end
    if row.plan then
        lines[#lines + 1] = TEXT.tipPlan:format(P.PlanText(row.plan))
        lines[#lines + 1] = TEXT.tipPlanned:format(Prog.ShortDate(Prog.NightTime(row.plan.to, eff, slots)))
    else
        lines[#lines + 1] = TEXT.tipNoPlan
    end
    return lines
end

-- A First kills line.
function P.ListText(k)
    if k.status == "killed" then
        return TEXT.listKilled:format(k.n, k.name, Prog.ShortDate(k.killAt), TEXT.pullsNights:format(pullsWord(k.pulls), nightsWord(k.nights)))
    elseif k.status == "progress" then
        return TEXT.listProgress:format(k.name)
    end
    return TEXT.listNone:format(k.name)
end

-- The plan's status line.
function P.StatusText(seasonKey, teamKey)
    local s = P.PlanStatus(seasonKey, teamKey)
    if pstate.planTeam and pstate.planTeam == teamKey then
        return TEXT.statusAll:format(s, teamKey)
    end
    return s
end

function P.PlanStatus(seasonKey, teamKey)
    local _, source, rec = Prog:InUse(seasonKey, teamKey)
    if source == "own" then
        local st, sent = Prog:SentState(seasonKey, teamKey)
        if st == "sent" then
            return TEXT.statusSent:format(sent.team or teamLabel(teamKey), Prog.ShortDate(sent.at) .. " " .. date("%H:%M", sent.at))
        elseif st == "changed" then
            return TEXT.statusChanged
        end
        return TEXT.statusNew
    elseif source == "team" then
        return TEXT.statusFrom:format(tostring(rec.from or ""), Prog.ShortDate(rec.at))
    end
    return Prog.CanEdit() and TEXT.statusNone or TEXT.statusNoneRaider
end

-- What may change now: the plan's fields only on your own plan (or none yet), and only for the leader or an assist
-- in a group.
local function canChange()
    local ok, why = Prog.CanEdit()
    if not ok then
        return false, why
    end
    local _, source = Prog:InUse(season(), team())
    if source == "team" then
        return false, TEXT.readOnly
    end
    return true
end

-- The chart ------------------------------------------------------------------------------------------------------------

local function plotX()
    return L.left + L.nameW + 6
end

local function plotW()
    return UI.PAGE_W - L.right - plotX()
end

local function pooled(list, i, make)
    list[i] = list[i] or make()
    list[i]:Show()
    return list[i]
end

local function hideFrom(list, n)
    for i = n + 1, #list do
        list[i]:Hide()
    end
end

-- A plan bar: a see-through accent fill with a 1 px accent edge, so it reads apart from the solid actual bar without
-- its colour.
local function planBar(parent)
    local bar = CreateFrame("Frame", nil, parent)
    bar.fill = bar:CreateTexture(nil, "BORDER")
    bar.fill:SetAllPoints()
    UI.Tint(bar.fill, "SetColorTexture", "accent", 0.25)
    bar.edges = {}
    for i, side in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local e = bar:CreateTexture(nil, "ARTWORK")
        e:SetPoint(side[1])
        e:SetPoint(side[2])
        if i <= 2 then
            e:SetHeight(1)
        else
            e:SetWidth(1)
        end
        UI.Tint(e, "SetColorTexture", "accent", 0.9)
        bar.edges[i] = e
    end
    return bar
end

local function rowTip(row)
    if row.data then
        showTip(row, P.TipLines(row.data, view.eff, view.slots))
    end
end

local function buildRow(chart, i)
    local row = CreateFrame("Button", nil, chart)
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.06)
    row.name = text(row, "CRTFontSmall", 0, 0, L.nameW)
    row.plan = planBar(row)
    row.planText = text(row, "CRTFontSmall", 0, 0)
    row.segs = {}
    row.actualText = text(row, "CRTFontSmall", 0, 0)
    row.index = i
    row:SetScript("OnEnter", rowTip)
    row:SetScript("OnLeave", hideTip)
    return row
end

-- x on the row of a night's left edge
local function nightX(n)
    return plotX() - L.left + (n - 1) * view.nightW
end

-- Puts a bar's text inside it when it fits, else right of it, never past the page's edge.
local function placeText(fs, row, x, w, y, h, inside, outside)
    local tw = fs:GetStringWidth() or 0
    local rowW = UI.PAGE_W - L.left - L.right
    fs:ClearAllPoints()
    if tw + 2 * L.textPad <= w then
        fs:SetPoint("LEFT", row, "TOPLEFT", x + L.textPad, y - h / 2)
        UI.Tint(fs, "SetTextColor", inside)
        fs.inside = true
    else
        fs:SetPoint("LEFT", row, "TOPLEFT", math.min(x + w + L.textPad, rowW - tw), y - h / 2)
        UI.Tint(fs, "SetTextColor", outside)
        fs.inside = false
    end
end

local function clampNight(n)
    return math.max(1, math.min(view.total, n))
end

local function paintPlan(row, r, y, h)
    local v = r.plan
    row.plan:SetShown(v ~= nil)
    row.planText:SetShown(v ~= nil)
    if not v then
        return
    end
    local from, to = clampNight(v.from), clampNight(v.to)
    local x, w = nightX(from), (to - from + 1) * view.nightW
    row.plan:ClearAllPoints()
    row.plan:SetPoint("TOPLEFT", x, y)
    row.plan:SetSize(math.max(1, w), h)
    row.planText:SetText(P.PlanText(v))
    placeText(row.planText, row, x, w, y, h, "text", "text")
end

local function paintActual(row, r, y, h)
    local a = r.actual
    local n = 0
    if a then
        local color = a.killed and "good" or "warn"
        for _, run in ipairs(a.runs) do
            n = n + 1
            local t = pooled(row.segs, n, function()
                return row:CreateTexture(nil, "ARTWORK")
            end)
            UI.Tint(t, "SetColorTexture", color) -- repainted on a theme change
            local from, to = clampNight(run.from), clampNight(run.to)
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", nightX(from), y)
            t:SetSize(math.max(1, (to - from + 1) * view.nightW), h)
            t.color = color
        end
    end
    hideFrom(row.segs, n)
    row.actualText:SetShown(a ~= nil)
    if a then
        row.actualText:SetText(P.ActualText(a))
        -- the text goes on the last run, where the kill (or the newest night) is; with no night known (pulls with no
        -- start time), just after the name column
        local last = a.runs[#a.runs]
        if last then
            local from, to = clampNight(last.from), clampNight(last.to)
            placeText(row.actualText, row, nightX(from), (to - from + 1) * view.nightW, y, h, "outline", "text")
        else
            placeText(row.actualText, row, nightX(1), 0, y, h, "outline", "text")
        end
    end
end

local function paintRow(row, r, y, rowH)
    row.data = r
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", L.left, y)
    row:SetSize(UI.PAGE_W - L.left - L.right, rowH)
    row.name:SetText(r.name)
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", row, "LEFT", 0, 0)
    local showPlan, showActual = pstate.show ~= "actual", pstate.show ~= "plan"
    local bars = (showPlan and 1 or 0) + (showActual and 1 or 0)
    local h = math.max(2, math.floor((rowH - 2 * L.rowPad - (bars - 1) * L.barGap) / math.max(1, bars)))
    local by = -L.rowPad
    if showPlan then
        paintPlan(row, r, by, h)
        by = by - h - L.barGap
    else
        row.plan:Hide()
        row.planText:Hide()
    end
    if showActual then
        paintActual(row, r, by, h)
    else
        hideFrom(row.segs, 0)
        row.actualText:Hide()
    end
    row:Show()
end

-- The week grid and W labels: a faint line at each week's start, a label every few weeks when they are narrow.
local function paintAxis(eff)
    local chart = view.chart
    local weekW = view.nightW * eff.perWeek
    local step = math.max(1, math.ceil(L.minWeekW / math.max(1, weekW)))
    local nl, ng = 0, 0
    for w = 1, eff.weeks do
        local x = plotX() + (w - 1) * weekW
        ng = ng + 1
        local line = pooled(chart.grid, ng, function()
            local t = chart:CreateTexture(nil, "BACKGROUND")
            UI.Tint(t, "SetColorTexture", "border", 0.5)
            return t
        end)
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", x, -L.axisH)
        line:SetSize(1, L.chartTop - L.chartBottom - L.axisH)
        if w == 1 or (w - 1) % step == 0 then
            nl = nl + 1
            local label = pooled(chart.labels, nl, function()
                local fs = text(chart, "CRTFontSmall", 0, 0, L.weekLabelW)
                fs:SetJustifyH("CENTER")
                return fs
            end)
            label:ClearAllPoints()
            label:SetPoint("TOPLEFT", math.min(x + weekW / 2 - L.weekLabelW / 2, UI.PAGE_W - L.right - L.weekLabelW), 0)
            label:SetText(TEXT.week:format(w))
        end
    end
    hideFrom(chart.grid, ng)
    hideFrom(chart.labels, nl)
end

-- The text's height at the current font size (view.probe holds a line of CRTFontSmall), for every row that holds text.
local function textH()
    local h = view and view.probe and view.probe:GetStringHeight()
    return math.ceil(tonumber(h) or 12)
end
P.TextHeight = textH

-- A chart row: the room shared by the bosses, never under its text's height plus rowTextPad.
local function rowHeight(n)
    local room = L.chartTop - L.chartBottom - L.axisH
    return math.max(textH() + L.rowTextPad, math.floor(room / math.max(1, n)))
end

local function paintChart(rows, eff)
    view.total = eff.weeks * eff.perWeek
    view.nightW = plotW() / view.total
    paintAxis(eff)
    local rowH = rowHeight(#rows)
    view.rowH = rowH
    for i, r in ipairs(rows) do
        local row = pooled(view.rows, i, function()
            return buildRow(view.chart, i)
        end)
        paintRow(row, r, -L.axisH - (i - 1) * rowH, rowH)
    end
    for i = #rows + 1, #view.rows do
        view.rows[i].data = nil
        view.rows[i]:Hide()
    end
end

-- The edit table ----------------------------------------------------------------------------------------------------------

local function boxValues(er)
    return er.low:GetText(), er.high:GetText(), er.nights:GetText()
end

-- a box being typed in keeps its text
local function fillBoxes(er, v)
    for _, key in ipairs({ "low", "high", "nights" }) do
        local box = er[key]
        if not (box.HasFocus and box:HasFocus()) then
            box:SetText(v and tostring(v[key]) or "")
        end
    end
end

local function commitRow(er)
    if not (er.encounterID and pstate.editing) then
        return
    end
    local low, high, nights = boxValues(er)
    local v, was = Prog.BossValues(low, high, nights), er.values
    if (v == nil and was == nil) or (v and was and v.low == was.low and v.high == was.high and v.nights == was.nights) then
        fillBoxes(er, was) -- unchanged: nothing saved
        return
    end
    local kept = Prog:SetBoss(season(), team(), er.encounterID, low, high, nights)
    er.values = kept
    fillBoxes(er, kept)
end

local BOX_ORDER = { "low", "high", "nights" }

-- The box after (or with back, before) er's key box in the edit table, or nil at either end.
function P.NextBox(er, key, back)
    local rows = view.editor.rows
    local list = {}
    for _, row in ipairs(rows) do
        if row:IsShown() then
            for _, k in ipairs(BOX_ORDER) do
                list[#list + 1] = row[k]
            end
        end
    end
    for i, box in ipairs(list) do
        if box == er[key] then
            return list[back and i - 1 or i + 1]
        end
    end
    return nil
end

local function numberBox(parent, er, key)
    local edit = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    edit:SetAutoFocus(false)
    edit:SetFontObject(CRTFontHighlight)
    edit:SetNumeric(true)
    edit:SetMaxLetters(4)
    edit:SetSize(L.editColW - 10, textH() + L.editBoxPad)
    UI:SkinEditBox(edit)
    edit:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    -- Escape puts the box's saved value back (losing focus then saves that, unchanged)
    edit:SetScript("OnEscapePressed", function(self)
        local v = er.values
        self:SetText(v and tostring(v[key]) or "")
        self:ClearFocus()
    end)
    edit:SetScript("OnEditFocusLost", function()
        commitRow(er)
    end)
    -- Tab moves to the next box (Shift+Tab back), row after row
    edit:SetScript("OnTabPressed", function(self)
        local next = P.NextBox(er, key, IsShiftKeyDown and IsShiftKeyDown())
        self:ClearFocus() -- saves this box's row first
        if next then
            next:SetFocus()
        end
    end)
    er[key] = edit
    return edit
end

local function buildEditRow(editor, i)
    local er = CreateFrame("Frame", nil, editor)
    er:SetSize(UI.PAGE_W - L.left - L.right, textH() + L.editBoxPad + L.editRowPad)
    er.name = text(er, "CRTFontSmall", 0, 0, L.editX.low - 10)
    er.name:ClearAllPoints()
    er.name:SetPoint("LEFT", er, "LEFT", 0, 0)
    for _, key in ipairs({ "low", "high", "nights" }) do
        local box = numberBox(er, er, key)
        box:SetPoint("LEFT", er, "LEFT", L.editX[key], 0)
    end
    er.index = i
    return er
end

local function buildEditor(f)
    local editor = CreateFrame("Frame", nil, f)
    editor:SetPoint("TOPLEFT", L.left, L.chartTop)
    editor:SetSize(UI.PAGE_W - L.left - L.right, L.chartTop - L.chartBottom)
    editor.heads = {}
    for _, col in ipairs({ { "name", 0 }, { "low", L.editX.low }, { "high", L.editX.high }, { "nights", L.editX.nights } }) do
        local fs = text(editor, "CRTFontSmall", col[2], 0, col[1] == "name" and L.editX.low - 10 or L.editColW + 20)
        fs:SetText(UI.HeadingText(TEXT.columns[col[1]]))
        editor.heads[col[1]] = fs
    end
    editor.rows = {}
    editor:Hide()
    return editor
end

local function paintEditor(rows, eff)
    local editor = view.editor
    local boxH = textH() + L.editBoxPad
    local rowH = boxH + L.editRowPad
    view.editRowH = rowH
    for i, r in ipairs(rows) do
        local er = pooled(editor.rows, i, function()
            return buildEditRow(editor, i)
        end)
        er:ClearAllPoints()
        er:SetPoint("TOPLEFT", 0, -L.axisH - (i - 1) * rowH)
        er:SetSize(UI.PAGE_W - L.left - L.right, rowH)
        for _, key in ipairs({ "low", "high", "nights" }) do
            er[key]:SetSize(L.editColW - 10, boxH)
        end
        er.encounterID = r.encounterID
        er.name:SetText(r.name)
        local b = eff.bosses[r.encounterID]
        er.values = type(b) == "table" and Prog.BossValues(b.low, b.high, b.nights) or nil
        fillBoxes(er, er.values)
    end
    hideFrom(editor.rows, #rows)
end

-- The cards and the list ------------------------------------------------------------------------------------------------

local function makeCard(f, i)
    local w = (UI.PAGE_W - L.left - L.right - (L.cards - 1) * L.cardGap) / L.cards
    local card = UI.StatCard(f, "", w, L.cardH, nil, L.cardPad)
    card:SetPoint("TOPLEFT", L.left + (i - 1) * (w + L.cardGap), L.cardsTop)
    return card
end

local function refreshCards(s, eff)
    local c = view.cards
    c.plan.value:SetText(s.over > 0 and TEXT.over:format(nightsWord(s.over)) or TEXT.fits:format(s.planned, s.total))
    c.plan.label:SetText(TEXT.planCard:format(nightsWord(s.planned)))
    c.plan.tip = { TEXT.planCard:format(nightsWord(s.planned)), TEXT.planTip:format(s.planned, s.total, eff.weeks, eff.perWeek) }
    c.killed.value:SetText(TEXT.killedCard:format(s.killed, s.bosses))
    c.killed.label:SetText(TEXT.killedLabel:format(nightsWord(s.nights), pullsWord(s.pulls)))
    local a = s.against
    if not a then
        c.against.value:SetText(TEXT.none)
        c.against.tip = { TEXT.againstLabel, TEXT.againstNone }
    else
        if a.delta > 0 then
            c.against.value:SetText(UI.GoodText(TEXT.ahead:format(nightsWord(a.delta))))
        elseif a.delta < 0 then
            c.against.value:SetText(UI.WarnText(TEXT.behind:format(nightsWord(-a.delta))))
        else
            c.against.value:SetText(TEXT.onPlan)
        end
        c.against.tip = { TEXT.againstLabel, TEXT.againstTip:format(a.name) }
    end
    c.against.label:SetText(TEXT.againstLabel)
end

local function refreshList(rows)
    local list = Prog.KillOrder(rows)
    local colW = (UI.PAGE_W - L.left - L.right) / L.listCols
    local line = textH() + L.linePad
    view.listLine = line
    local perCol = math.max(1, math.floor((UI.PAGE_H + L.listTop - line - 8) / line))
    local n = 0
    for i, k in ipairs(list) do
        if i > perCol * L.listCols then
            break
        end
        n = i
        local fs = pooled(view.list, i, function()
            return text(view.page, "CRTFontSmall", 0, 0, colW - 8)
        end)
        local col, at = math.floor((i - 1) / perCol), (i - 1) % perCol
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", L.left + col * colW, L.listTop - line - at * line)
        fs:SetText(P.ListText(k))
        fs.entry = k
    end
    hideFrom(view.list, n)
end

-- The buttons on the tab row --------------------------------------------------------------------------------------------

-- Edit plan and Send to team, right-aligned on the tab row right of the tabs (Stats.TabRow), each sized from its
-- label and never wider than the room left.
local function placeButtons()
    local tabsRight, top, rowH = Stats.TabRow()
    local left = tabsRight + L.tabGap
    local room = UI.PAGE_W - L.right - left
    UI.FitButton(view.send, math.floor(room / 2))
    UI.FitButton(view.edit, math.max(1, room - L.buttonGap - view.send:GetWidth()))
    local x = UI.PAGE_W - L.right - view.send:GetWidth()
    local y = top - math.max(0, (rowH or 0) - L.buttonH) / 2
    view.send:ClearAllPoints()
    view.send:SetPoint("TOPLEFT", x, y)
    view.edit:ClearAllPoints()
    view.edit:SetPoint("TOPLEFT", x - L.buttonGap - view.edit:GetWidth(), y)
end

local function refreshButtons()
    view.edit:SetText(pstate.editing and TEXT.done or TEXT.edit)
    local ok, why = Prog.CanEdit()
    view.edit:SetEnabled(ok)
    UI.GreyWhy(view.edit, ok, why, TEXT.edit, TEXT.editTip)
    local sendOk, sendWhy = Prog:CanSend(season(), team())
    view.send:SetEnabled(sendOk)
    UI.GreyWhy(view.send, sendOk, sendWhy, TEXT.send, TEXT.sendTip)
    placeButtons()
end

-- Refresh ----------------------------------------------------------------------------------------------------------------

local function refresh()
    if not view then
        return
    end
    if pstate.editing and not Prog.CanEdit() then
        pstate.editing = false
    end
    local plan, source = Prog:InUse(season(), team())
    local eff = Prog.Effective(plan, season(), countScope())
    local rows, slots = Prog.Rows(season(), group(), countScope(), eff)
    view.eff, view.slots, view.data, view.source = eff, slots, rows, source
    view.editor:SetShown(pstate.editing)
    view.chart:SetShown(not pstate.editing)
    paintChart(rows, eff)
    if pstate.editing then
        paintEditor(rows, eff)
    end
    refreshCards(Prog.Summary(rows, eff), eff)
    refreshList(rows)
    view.status:SetText(P.StatusText(season(), team()))
    local both = Prog:Own(season(), team()) ~= nil and Prog:Shared(season(), team()) ~= nil
    view.use:SetShown(both)
    view.startDate:SetText(Prog.ShortDate(Prog.KeyTime(eff.start)))
    view.earlier:SetShown(pstate.editing)
    view.later:SetShown(pstate.editing)
    for _, d in ipairs({ view.season, view.group, view.scope, view.weeks, view.perWeek, view.use, view.show }) do
        d.refresh()
    end
    refreshButtons()
end
P.Refresh = refresh

-- Saves every edit row as typed, while editing is still on (a box still being typed in included), then lets go of
-- the keyboard: before Done, Send to team, or another season or team.
local function commitEdits()
    if not (pstate.editing and view and view.editor) then
        return
    end
    for _, er in ipairs(view.editor.rows) do
        if er:IsShown() then
            commitRow(er)
        end
    end
    for _, er in ipairs(view.editor.rows) do
        for _, key in ipairs({ "low", "high", "nights" }) do
            if er[key]:HasFocus() then
                er[key]:ClearFocus()
            end
        end
    end
end
P.CommitEdits = commitEdits

local function stopEditing()
    commitEdits()
    pstate.editing = false
end

-- Building -----------------------------------------------------------------------------------------------------------------

local function buildHeader(f)
    view.season = UI.Dropdown(f, TEXT.season, {
        options = Stats.SeasonOptions, labelWidth = L.seasonLabelW, width = L.seasonW,
        get = season,
        set = function(key)
            stopEditing()
            shared.season, shared.boss = key, nil
            refresh()
        end,
    })
    view.season:SetPoint("TOPLEFT", L.seasonX, L.filterTop)
    view.group = UI.Dropdown(f, TEXT.difficulty, {
        options = Stats.GroupOptions, labelWidth = L.groupLabelW, width = L.groupW,
        get = group,
        set = function(key)
            shared.group = key
            refresh()
        end,
    })
    view.group:SetPoint("TOPLEFT", L.groupX, L.filterTop)
    view.scope = UI.Dropdown(f, TEXT.team, {
        options = teamOptions, labelWidth = L.scopeLabelW, width = L.scopeW,
        get = team,
        set = function(key)
            stopEditing()
            -- a team you don't have (a received plan's) stays a pick of this tab: the filter would read it as Before teams
            if Prog.KnownTeam(key) then
                pstate.planTeam = nil
                Stats:SetScope(key)
            else
                pstate.planTeam = key
            end
            refresh()
        end,
    })
    view.scope:SetPoint("TOPLEFT", L.scopeX, L.filterTop)
    view.edit = UI.PanelButton(f, TEXT.edit, L.buttonH, function()
        if pstate.editing then
            stopEditing()
        elseif Prog.CanEdit() then
            Prog:EnsureOwn(season(), team())
            pstate.editing = true
        end
        refresh()
    end)
    view.send = UI.PanelButton(f, TEXT.send, L.buttonH, function()
        commitEdits()
        Prog:Send(season(), team(), teamLabel(team()))
        refresh()
    end)
    -- a new text size: the rows that hold text take their new height (the tab refreshes on show anyway)
    if UI.OnFonts then
        UI:OnFonts(function()
            if view and view.page:IsVisible() then
                refresh()
            end
        end)
    end
end

local function stepStart(days)
    local eff = view.eff
    Prog:SetField(season(), team(), "start", Prog.AddDays(eff.start, days))
end

local function buildSettings(f)
    view.weeks = UI.Slider(f, TEXT.weeks, {
        min = Prog.WEEKS_MIN, max = Prog.WEEKS_MAX, step = 1, labelWidth = L.labelW, width = L.weeksW,
        tipTitle = TEXT.weeks, tipText = TEXT.weeksTip,
        get = function()
            return view.eff and view.eff.weeks or Prog.WEEKS
        end,
        set = function(v)
            if view.eff and v ~= view.eff.weeks then
                Prog:SetField(season(), team(), "weeks", v)
            end
        end,
        enabledIf = canChange,
    })
    view.weeks:SetPoint("TOPLEFT", L.left, L.setTop)
    local nightOptions = {}
    for n = 1, Prog.PER_WEEK_MAX do
        nightOptions[n] = { key = n, label = tostring(n) }
    end
    view.perWeek = UI.Dropdown(f, TEXT.perWeek, {
        options = nightOptions, labelWidth = L.labelW, width = L.perWeekW,
        get = function()
            return view.eff and view.eff.perWeek or Prog.DefaultPerWeek()
        end,
        set = function(v)
            Prog:SetField(season(), team(), "perWeek", v)
        end,
        enabledIf = canChange,
    })
    local x = L.left + view.weeks:GetWidth() + L.setGap
    view.perWeek:SetPoint("TOPLEFT", x, L.setTop)
    view.perWeekHelp = UI.HelpRight(view.perWeek, TEXT.perWeek, TEXT.perWeekHelp)
    x = x + view.perWeek:GetWidth() + (UI.HELP_GAP or 4) + (UI.HELP_SIZE or 20) + L.setGap
    view.startLabel = text(f, "CRTFontSmall", x, L.setTop - 10, L.labelW)
    view.startLabel:SetText(TEXT.starts)
    view.startDate = text(f, "CRTFontSmall", x + L.labelW + 5, L.setTop - 10, L.startDateW)
    view.earlier = UI.PanelButton(f, TEXT.earlier, L.buttonH, function()
        stepStart(-1)
    end)
    view.earlier:SetPoint("TOPLEFT", x + L.labelW + 5 + L.startDateW, L.setTop - 5)
    view.later = UI.PanelButton(f, TEXT.later, L.buttonH, function()
        stepStart(1)
    end)
    view.later:SetPoint("LEFT", view.earlier, "RIGHT", L.stepGap, 0)
    for _, b in ipairs({ { view.earlier, TEXT.earlierTip }, { view.later, TEXT.laterTip } }) do
        b[1]:HookScript("OnEnter", function(self)
            UI.TooltipOwner(GameTooltip, self, "ANCHOR_RIGHT")
            GameTooltip:SetText(b[2])
            GameTooltip:Show()
        end)
        b[1]:HookScript("OnLeave", hideTip)
    end
end

local function buildStatusRow(f)
    view.status = text(f, "CRTFontSmall", L.left, L.statusTop - 4, L.statusW)
    view.status:SetWordWrap(true) -- a team you don't have adds a second line
    view.use = UI.Dropdown(f, TEXT.use, {
        options = { { key = "team", label = TEXT.useTeam }, { key = Prog.OWN, label = TEXT.useOwn } },
        labelWidth = L.useLabelW, width = L.useW,
        get = function()
            return Prog:Use(season(), team()) == Prog.OWN and Prog.OWN or "team"
        end,
        set = function(key)
            stopEditing()
            Prog:SetUse(season(), team(), key)
        end,
    })
    view.use:SetPoint("TOPLEFT", L.useX, L.statusTop)
    view.show = UI.Dropdown(f, TEXT.show, {
        options = { { key = "both", label = TEXT.showBoth }, { key = "plan", label = TEXT.showPlan }, { key = "actual", label = TEXT.showActual } },
        labelWidth = L.showLabelW, width = L.showW,
        get = function()
            return pstate.show
        end,
        set = function(key)
            pstate.show = key
            refresh()
        end,
    })
    view.show:SetPoint("TOPLEFT", L.showX, L.statusTop)
end

-- Builds the tab in f; picks is the Raid tab's state (season, group), shared so both tabs show the same season.
function P.Build(f, picks)
    shared = picks
    view = { page = f, rows = {}, list = {} }
    P.view = view
    -- a hidden line of CRTFontSmall, read for the height of every row that holds text
    view.probe = text(f, "CRTFontSmall", 0, 0)
    view.probe:SetText("Ag")
    view.probe:SetAlpha(0)
    P.state = pstate
    buildHeader(f)
    buildSettings(f)
    buildStatusRow(f)
    local chart = CreateFrame("Frame", nil, f)
    chart:SetPoint("TOPLEFT", 0, L.chartTop)
    chart:SetSize(UI.PAGE_W, L.chartTop - L.chartBottom)
    chart.grid, chart.labels = {}, {}
    view.chart = chart
    view.editor = buildEditor(f)
    view.cards = { plan = makeCard(f, 1), killed = makeCard(f, 2), against = makeCard(f, 3) }
    view.listHead = text(f, "CRTFontSmall", L.left, L.listTop, UI.PAGE_W - L.left - L.right)
    view.listHead:SetText(UI.HeadingText(TEXT.firstKills))
    view.refresh = refresh
    f:HookScript("OnShow", refresh)
    refresh()
end

-- a plan received or changed, a new pull, the schedule or the group changing: redraw while the tab shows
local function redraw()
    if view and view.page:IsVisible() then
        refresh()
    end
end
Prog:OnChange(redraw)
Stats:OnChange(redraw)
if CRT.Late and CRT.Late.OnChange then
    CRT.Late:OnChange(redraw)
end
local events = CreateFrame("Frame")
for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
    events:RegisterEvent(e)
end
events:SetScript("OnEvent", redraw)
