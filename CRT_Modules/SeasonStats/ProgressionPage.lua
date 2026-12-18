local ADDON, CRT = ...

-- Season Stats > Progression (the third tab, built the first time it opens; SeasonStats/Page.lua): the plan for a
-- season, team and difficulty (CRT.SeasonProgress, SeasonStats/Progression.lua) beside the team's real progress. It
-- shares the Raid tab's Season and Difficulty picks and the page's Team filter (Stats:Scope), each a dropdown of its own
-- on the title row; Difficulty also picks which difficulty's plan shows and is edited. Under the tabs, from the top:
--   Edit plan (Done while editing) and Send to team at the right end of the tab row.
--   While editing only, the settings row in the Edit Mode style: Weeks in season (slider), Raid nights a week
--   (dropdown with its (?)) and Starts in week (slider with its (?), the difficulty's own start week).
--   The status line (the plan's state, then, outside editing, a short read-only summary of the settings; a (?) when the
--   season has no start date in its season pack), Use (Team plan / My plan, only when both exist) and Show (Plan and
--   actual, Plan only, Actual only).
--   The chart: week labels W1..Wn over a scroll box (UI.ScrollBox) holding a row per boss of the season's route, the
--   week lines and fainter lines between a week's raid nights, the weeks before the difficulty's start week shaded and
--   named ("Mythic starts W3"). Per row the plan bar (accent, see-through with an edge) and under it the actual bar
--   (solid, good when killed, warn while not), one unbroken bar each. A bar is its text's height plus L.barPad, so
--   rows grow with the text size and the box scrolls when they don't all fit. The pull count sits centred in its bar,
--   stepped down to L.fitDrop points under the page's text size (never under CRT.FONT_FLOOR) to fit; text that still
--   doesn't fit goes just right of its bar (left near the chart's edge). Nights are in the row's tooltip only.
--   Edit plan swaps the chart for a table: boss, pulls low, pulls high, raid nights, then the first kill typed in from
--   the logs (date, pulls, nights).
--   Three stat cards (UI.StatCard: Plan, Killed, Against plan) and the First kills table, one row per boss in a scroll
--   box filling the page's bottom.
-- Every row that holds text takes its height from a CRTFontSmall line (view.probe) plus named padding, and the tab is
-- laid out again on UI:OnFonts. Colours are theme keys (CRT_Dev/StyleGuide.md), layout numbers in L, wording in TEXT.
-- P.view keeps the parts for the harness (CRT_Dev/Tests/run_season_progress.js).

local Stats = CRT.SeasonStats
local Prog = CRT.SeasonProgress
local UI = CRT.UI
local P = {}
CRT.SeasonProgressPage = P

local L = {
    left = 8, right = 8, filterTop = -2, seasonX = 190, seasonLabelW = 50, seasonW = 200, groupX = 470, groupLabelW = 64,
    groupW = 130, scopeX = 690, scopeLabelW = 40, scopeW = 130, -- the title row, where the Raid tab has its dropdowns
    buttonH = 22, buttonGap = 6, tabGap = 16, -- Edit plan and Send to team on the tab row
    top = -68, setRowH = 34, labelW = 116, weeksW = 140, perWeekW = 60, startWeekW = 140, setGap = 20, -- the settings row
    statusW = 500, statusPad = 8, dropH = 32, useX = 560, useLabelW = 34, useW = 120, showX = 790, showLabelW = 40,
    showW = 180,
    gap = 6, bottom = 4, -- between the blocks; room left under the last
    nameW = 150, nameGap = 6, axisH = 16, rowPad = 1, barGap = 2, barPad = 4, textInset = 4, textPad = 4,
    fitDrop = 2, -- a bar's pull count may step down this many points under the page's text size to fit
    weekLabelW = 30, minWeekW = 26, shadeAlpha = 0.35, nightLineAlpha = 0.18, weekLineAlpha = 0.5,
    -- the edit table: a box is its text's height plus editBoxPad, a row the box plus editRowPad
    editColW = 70, dateW = 100, editBoxPad = 8, editRowPad = 4,
    editX = { low = 200, high = 280, nights = 360, killDate = 470, killPulls = 590, killNights = 670 },
    cardH = 54, cardGap = 10, cardPad = 10, cards = 3,
    -- the First kills table: a row is its text's height plus tableRowPad; at least tableMinRows show under the cards
    tableRowPad = 6, tableMinRows = 2, cellPad = 4,
    tableCols = { { key = "n", x = 0, w = 30 }, { key = "name", x = 30, w = 200 }, { key = "kill", x = 230, w = 190 },
        { key = "pulls", x = 420, w = 70 }, { key = "nights", x = 490, w = 70 }, { key = "planned", x = 560, w = 120 },
        { key = "against", x = 680 } },
}

-- Some keys below format two or more values (%s, %d) in a fixed order: a translation keeps that order (see Locale.lua).
local TEXT = CRT.Locale("SeasonStats.ProgressionPage", {
    season = "Season", difficulty = "Difficulty", team = "Team",
    edit = "Edit plan", done = "Done", send = "Send to team",
    editTip = "Set the pulls and raid nights you expect for each boss, and type in first kills from your logs.",
    sendTip = "Sends this plan to your group. Raiders running CRT see it on Season Stats > Progression.",
    weeks = "Weeks in season", weeksTip = "How many weeks the plan covers.",
    perWeek = "Raid nights a week",
    perWeekHelp = "Raid nights in a week, for the plan and the axis. It starts as the number of days ticked in the Late Tracker's schedule, or 2 with none ticked.",
    startWeek = "Starts in week",
    startWeekHelp = "The week this difficulty's plan starts. Normal/Heroic and Mythic each have their own plan: pick one in Difficulty. The weeks before it are shaded on the chart.",
    readOnly = "This is the team's plan, so it can't be changed. Edit plan makes your own copy.",
    use = "Use", useTeam = "Team plan", useOwn = "My plan",
    show = "Show", showBoth = "Plan and actual", showPlan = "Plan only", showActual = "Actual only",
    statusNew = "Your plan, not sent yet.", statusChanged = "Your plan, changed since it was sent.",
    statusSent = "Sent to %s at %s.", statusFrom = "Plan from %s on %s.",
    statusNone = "No plan yet. Click Edit plan to make one.", statusNoneRaider = "No plan from your raid leader yet.",
    statusAll = "%s Your kills from all raids: you don't have the team %s.",
    summary = "%d weeks, %s a week, from %s.", summaryStart = "%s starts W%d.",
    raidNight = "%d raid night", raidNights = "%d raid nights",
    noStart = "Season start",
    noStartHelp = "This season has no start date in CRT yet, so week 1 starts on your team's first recorded pull night.",
    week = "W%d", startsAt = "%s starts W%d",
    pulls = "%d pulls", pullsRange = "%d-%d pulls", pull = "%d pull", nights = "%d nights", night = "%d night",
    soFar = "%s so far", killed = "Killed", planTip = "%s · %s",
    columns = { name = "Boss", low = "Pulls low", high = "Pulls high", nights = "Raid nights", killDate = "First kill",
        killPulls = "Pulls", killNights = "Nights" },
    killHelp = "Type a boss's first kill from your logs: the date (like 9/25/26), and its pulls and raid nights if you know them. It replaces what CRT recorded for that boss and is sent with the plan. Clear the date to remove it.",
    badDate = "Not a date", badDateTip = "Type a date like %s.", futureDate = "That date is after today.",
    earlyDate = "That date is before the season started.", noDate = "Type the first kill date.",
    needDate = "Fix the first kill date marked red for: %s.",
    tipKill = "First kill %s on pull %d", tipKillNoPulls = "First kill %s", tipEntered = "%s (entered)",
    tipProgress = "Not killed yet, %d pulls so far", tipNone = "Not pulled yet",
    tipNights = "Nights to kill: %d", tipNightsSoFar = "Nights so far: %d",
    tipPlan = "Plan: %s", tipNoPlan = "No plan for this boss.", tipPlanned = "Planned kill by %s",
    planCard = "Plan: %s", fits = "Fits: %d of %d nights", over = "Over by %s",
    noPlan = "No plan", noPlanLabel = "Edit plan to make one", noPlanRaider = "None from your raid leader yet",
    killedCard = "%d of %d", killedLabel = "Killed: %s, %s",
    againstLabel = "Against plan", ahead = "%s ahead", behind = "%s behind", onPlan = "On plan", none = "-",
    againstTip = "The latest kill, %s, against the last night the plan gave it.",
    againstNone = "No boss with a plan is killed yet.",
    planTip2 = "%d nights planned. From week %d to week %d there are %d raid nights, %d a week.",
    table = { n = "#", name = "Boss", kill = "First kill", pulls = "Pulls", nights = "Nights", planned = "Planned by",
        against = "Against plan" },
    inProgress = "in progress", entered = "(entered)",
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

-- The difficulty's name, as the Difficulty dropdown has it.
local function groupLabel(key)
    for _, o in ipairs(Stats.GroupOptions()) do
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

local function planPulls(v)
    return v.low == v.high and pullsWord(v.low) or TEXT.pullsRange:format(v.low, v.high)
end

-- A plan bar's text: "45-65 pulls", "11 pulls"
function P.PlanText(v)
    return planPulls(v)
end

-- An actual bar's text: "33 pulls", "50 pulls so far"; an entered kill with no pulls known: "Killed"
function P.ActualText(a)
    if not a.pulls then
        return TEXT.killed
    end
    local s = pullsWord(a.pulls)
    return a.killed and s or TEXT.soFar:format(s)
end

-- The tooltip of a boss's row: its name, its first kill (or how far it is), nights to kill, the plan and its kill date.
function P.TipLines(row, eff, slots)
    local lines = { row.name }
    local a = row.actual
    if a and a.killed then
        local day = Prog.ShortDate(a.killAt)
        local s = a.pulls and TEXT.tipKill:format(day, a.pulls) or TEXT.tipKillNoPulls:format(day)
        lines[#lines + 1] = a.entered and TEXT.tipEntered:format(s) or s
        lines[#lines + 1] = TEXT.tipNights:format(a.nights)
    elseif a then
        lines[#lines + 1] = TEXT.tipProgress:format(a.pulls)
        lines[#lines + 1] = TEXT.tipNightsSoFar:format(a.nights)
    else
        lines[#lines + 1] = TEXT.tipNone
    end
    if row.plan then
        lines[#lines + 1] = TEXT.tipPlan:format(TEXT.planTip:format(planPulls(row.plan), nightsWord(row.plan.nights)))
        lines[#lines + 1] = TEXT.tipPlanned:format(Prog.ShortDate(Prog.NightTime(row.plan.to, eff, slots)))
    else
        lines[#lines + 1] = TEXT.tipNoPlan
    end
    return lines
end

-- The cells of a First kills table row (Prog.Table's entry), by column key.
function P.TableCells(t)
    local c = { n = t.n and tostring(t.n) or "", name = t.name, pulls = TEXT.none, nights = TEXT.none, planned = TEXT.none,
        against = "" }
    if t.status == "killed" then
        c.kill = UI.GoodText(Prog.ShortDate(t.killAt)) .. (t.entered and (" " .. UI.ColorText(TEXT.entered, "muted")) or "")
    elseif t.status == "progress" then
        c.kill = UI.WarnText(TEXT.inProgress)
    else
        c.kill = TEXT.none
    end
    if t.status ~= "none" then
        c.pulls = t.pulls and tostring(t.pulls) or TEXT.none
        c.nights = (t.nights or 0) > 0 and tostring(t.nights) or TEXT.none
    end
    if t.plannedBy then
        c.planned = Prog.ShortDate(t.plannedBy)
    end
    if t.delta then
        if t.delta > 0 then
            c.against = UI.GoodText(TEXT.ahead:format(nightsWord(t.delta)))
        elseif t.delta < 0 then
            c.against = UI.WarnText(TEXT.behind:format(nightsWord(-t.delta)))
        else
            c.against = TEXT.onPlan
        end
    end
    return c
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

-- The settings, read-only: "16 weeks, 2 raid nights a week, from 8/18/26." and " Mythic starts W3." after a first week.
function P.Summary(eff, groupKey)
    local nights = (eff.perWeek == 1 and TEXT.raidNight or TEXT.raidNights):format(eff.perWeek)
    local s = TEXT.summary:format(eff.weeks, nights, Prog.ShortDate(Prog.KeyTime(eff.start)))
    local sw = Prog.GroupPlan(eff, groupKey).startWeek
    if sw > 1 then
        s = s .. " " .. TEXT.summaryStart:format(groupLabel(groupKey), sw)
    end
    return s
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

-- Sizes --------------------------------------------------------------------------------------------------------------

-- The text's height at the current font size (view.probe holds a line of CRTFontSmall), for every row that holds text.
local function textH()
    local h = view and view.probe and view.probe:GetStringHeight()
    return math.ceil(tonumber(h) or 12)
end
P.TextHeight = textH

-- A bar: its text's height and room above and below.
local function barHeight()
    return textH() + L.barPad
end
P.BarHeight = barHeight

local function barsShown()
    return (pstate.show ~= "actual" and 1 or 0) + (pstate.show ~= "plan" and 1 or 0)
end

-- A chart row: its bars stacked with a gap between, and padding round them.
local function rowHeight()
    local n = math.max(1, barsShown())
    return 2 * L.rowPad + n * barHeight() + (n - 1) * L.barGap
end
P.RowHeight = rowHeight

-- The page's text face and size (CRTFontSmall), or nil.
local function pageFont()
    local o = _G.CRTFontSmall
    if o and o.GetFont then
        return o:GetFont()
    end
    return nil
end

-- Sets fs's text to its page size, or steps it down a point at a time (L.fitDrop points at most, never under
-- CRT.FONT_FLOOR) until it fits room. Returns whether it fits, at what size.
local function fitText(fs, room)
    local path, size, flags = pageFont()
    if not (path and size) then
        return (fs:GetStringWidth() or 0) <= room, nil
    end
    size = math.floor(size + 0.5)
    local low = math.max(CRT.FONT_FLOOR or 10, size - L.fitDrop)
    for s = size, math.min(size, low), -1 do
        fs:SetFont(path, s, flags or "")
        if (fs:GetStringWidth() or 0) <= room then
            fs.fitSize = s
            return true, s
        end
    end
    fs:SetFont(path, size, flags or "")
    fs.fitSize = size
    return false, size
end
P.FitText = fitText

-- Puts fs back at the page's text size (after fitText stepped it down for a wider bar).
local function pageSize(fs)
    local path, size, flags = pageFont()
    if path and size then
        fs:SetFont(path, math.floor(size + 0.5), flags or "")
        fs.fitSize = nil
    end
end

-- The chart ------------------------------------------------------------------------------------------------------------

-- x in a chart row (and in the scroll child) where the nights start, and their width
local function plotX()
    return L.nameW + L.nameGap
end

local function plotW()
    return view.chartW - plotX()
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

-- The actual bar: one solid fill, good or warn.
local function actualBar(parent)
    local bar = CreateFrame("Frame", nil, parent)
    bar.fill = bar:CreateTexture(nil, "BORDER")
    bar.fill:SetAllPoints()
    return bar
end

local function rowTip(row)
    if row.data then
        showTip(row, P.TipLines(row.data, view.eff, view.slots))
    end
end

local function buildRow(parent, i)
    local row = CreateFrame("Button", nil, parent)
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.06)
    row.name = text(row, "CRTFontSmall", 0, 0, L.nameW)
    row.plan = planBar(row)
    row.bar = actualBar(row)
    row.planText = text(row, "CRTFontSmall", 0, 0)
    row.actualText = text(row, "CRTFontSmall", 0, 0)
    row.index = i
    row:SetScript("OnEnter", rowTip)
    row:SetScript("OnLeave", hideTip)
    return row
end

-- x on the row of a night's left edge
local function nightX(n)
    return plotX() + (n - 1) * view.nightW
end

-- A bar's pull count: centred in the bar (bar: its frame, w its width) when it fits there, stepped down to fit if need
-- be (fitText) and coloured inside for the fill; else at the page size just right of the bar, or left of it when the
-- right would pass the chart's edge. y and h: the bar's top and height on the row.
local function placeText(fs, bar, row, x, w, y, h, inside, outside)
    fs:ClearAllPoints()
    if bar and w > 2 * L.textInset and fitText(fs, w - 2 * L.textInset) then
        fs:SetPoint("CENTER", bar, "CENTER", 0, 0)
        UI.Tint(fs, "SetTextColor", inside)
        fs.inside = true
        return
    end
    pageSize(fs) -- a bar too narrow to try leaves the size the last fit stepped it to
    local tw = fs:GetStringWidth() or 0
    local tx = x + w + L.textPad
    if tx + tw > view.chartW then
        tx = math.max(plotX(), x - L.textPad - tw)
    end
    fs:SetPoint("LEFT", row, "TOPLEFT", tx, y - h / 2)
    UI.Tint(fs, "SetTextColor", outside)
    fs.inside = false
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
    placeText(row.planText, row.plan, row, x, w, y, h, "text", "text")
end

local function paintActual(row, r, y, h)
    local a = r.actual
    local run = a and a.runs[1]
    row.bar:SetShown(run ~= nil)
    row.actualText:SetShown(a ~= nil)
    if not a then
        return
    end
    row.actualText:SetText(P.ActualText(a))
    if not run then
        -- pulls with no night known (no start time): the text just after the name column
        placeText(row.actualText, nil, row, plotX() - L.textPad, 0, y, h, "outline", "text")
        return
    end
    local color = a.killed and "good" or "warn"
    UI.Tint(row.bar.fill, "SetColorTexture", color) -- repainted on a theme change
    row.bar.color = color
    local from, to = clampNight(run.from), clampNight(run.to)
    local x, w = nightX(from), (to - from + 1) * view.nightW
    row.bar:ClearAllPoints()
    row.bar:SetPoint("TOPLEFT", x, y)
    row.bar:SetSize(math.max(1, w), h)
    placeText(row.actualText, row.bar, row, x, w, y, h, "outline", "text")
end

local function paintRow(row, r, y, rowH)
    row.data = r
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, y)
    row:SetSize(view.chartW, rowH)
    row.name:SetText(r.name)
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", row, "LEFT", 0, 0)
    local showPlan, showActual = pstate.show ~= "actual", pstate.show ~= "plan"
    local h = barHeight()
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
        row.bar:Hide()
        row.actualText:Hide()
    end
    row:Show()
end

-- The week labels over the chart, the week lines and fainter night lines in it, and the weeks before the difficulty's
-- start week shaded, named on the label row in place of their week labels.
local function paintAxis(eff, sw, height)
    local axis, child = view.axis, view.chartChild
    local weekW = view.nightW * eff.perWeek
    local step = math.max(1, math.ceil(L.minWeekW / math.max(1, weekW)))
    local nl, ng, nn = 0, 0, 0
    for w = 1, eff.weeks do
        local x = plotX() + (w - 1) * weekW
        ng = ng + 1
        local line = pooled(view.grid, ng, function()
            local t = child:CreateTexture(nil, "BACKGROUND", nil, 2)
            UI.Tint(t, "SetColorTexture", "border", L.weekLineAlpha)
            return t
        end)
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", x, 0)
        line:SetSize(1, height)
        for n = 1, eff.perWeek - 1 do
            nn = nn + 1
            local nightLine = pooled(view.nightLines, nn, function()
                local t = child:CreateTexture(nil, "BACKGROUND", nil, 1)
                UI.Tint(t, "SetColorTexture", "border", L.nightLineAlpha)
                return t
            end)
            nightLine:ClearAllPoints()
            nightLine:SetPoint("TOPLEFT", x + n * view.nightW, 0)
            nightLine:SetSize(1, height)
        end
        if w >= sw and (w == sw or (w - sw) % step == 0) then
            nl = nl + 1
            local label = pooled(view.weekLabels, nl, function()
                local fs = text(axis, "CRTFontSmall", 0, 0, L.weekLabelW)
                fs:SetJustifyH("CENTER")
                return fs
            end)
            label:ClearAllPoints()
            label:SetPoint("TOPLEFT", math.min(x + weekW / 2 - L.weekLabelW / 2, view.chartW - L.weekLabelW), 0)
            label:SetText(TEXT.week:format(w))
        end
    end
    hideFrom(view.grid, ng)
    hideFrom(view.nightLines, nn)
    hideFrom(view.weekLabels, nl)
    local shadeW = (sw - 1) * weekW
    view.shade:SetShown(sw > 1)
    view.startLabel:SetShown(sw > 1)
    if sw > 1 then
        view.shade:ClearAllPoints()
        view.shade:SetPoint("TOPLEFT", plotX(), 0)
        view.shade:SetSize(shadeW, height)
        view.startLabel:ClearAllPoints()
        view.startLabel:SetPoint("TOPLEFT", plotX(), 0)
        view.startLabel:SetWidth(math.max(1, shadeW - L.textPad))
        view.startLabel:SetText(TEXT.startsAt:format(groupLabel(group()), sw))
    end
end

local function paintChart(rows, eff, sw)
    view.total = eff.weeks * eff.perWeek
    view.nightW = plotW() / view.total
    local rowH = rowHeight()
    view.rowH = rowH
    local height = math.max(1, #rows * rowH)
    view.chartChild:SetSize(view.chartW, height)
    paintAxis(eff, sw, height)
    for i, r in ipairs(rows) do
        local row = pooled(view.rows, i, function()
            return buildRow(view.chartChild, i)
        end)
        paintRow(row, r, -(i - 1) * rowH, rowH)
    end
    for i = #rows + 1, #view.rows do
        view.rows[i].data = nil
        view.rows[i]:Hide()
    end
    return height
end

-- The edit table ----------------------------------------------------------------------------------------------------------

local PLAN_KEYS = { "low", "high", "nights" }
local BOX_ORDER = { "low", "high", "nights", "killDate", "killPulls", "killNights" }

-- a box being typed in keeps its text, and so do the kill boxes while the date box is marked (er.badDate);
-- planOnly leaves the kill boxes as typed
local function fillBoxes(er, planOnly)
    local v, k = er.values, er.kill
    for _, key in ipairs(PLAN_KEYS) do
        local box = er[key]
        if not box:HasFocus() then
            box:SetText(v and tostring(v[key]) or "")
        end
    end
    if planOnly or er.badDate then
        return
    end
    if not er.killDate:HasFocus() then
        er.killDate:SetText(k and Prog.ShortDate(k.at) or "")
    end
    for key, field in pairs({ killPulls = "pulls", killNights = "nights" }) do
        if not er[key]:HasFocus() then
            er[key]:SetText(k and k[field] and tostring(k[field]) or "")
        end
    end
end

-- A date box marked: a bad-coloured edge, and its tooltip says why (why: "bad", "future" or "early" from
-- Prog.ParseDate, or "noDate" for pulls or nights typed with no date), or nil to clear it.
local function setBadDate(er, why)
    er.badDate = why or nil
    er.killDate.badEdge:SetShown(er.badDate ~= nil)
end

-- Marks the date box and puts back the kill boxes as typed: nothing of them is saved until the date reads.
local function holdKill(er, typed, why)
    setBadDate(er, why)
    er.killDate:SetText(typed.date or "")
    er.killPulls:SetText(typed.pulls or "")
    er.killNights:SetText(typed.nights or "")
end

local function sameKill(a, b)
    if a == nil or b == nil then
        return a == b
    end
    return a.at == b.at and a.pulls == b.pulls and a.nights == b.nights
end

-- typed: the row's kill boxes as they were read before anything was saved (saving refills the boxes)
local function commitKill(er, typed)
    local date = (typed.date or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if date == "" then
        -- pulls or nights with no date stay in their boxes, the date box marked, until a date is typed
        local held = (typed.pulls or "") ~= "" or (typed.nights or "") ~= ""
        setBadDate(er, held and "noDate" or nil)
        if er.kill then
            Prog:SetKill(season(), team(), group(), er.encounterID, nil)
        end
        if held then
            holdKill(er, typed, "noDate")
        end
        return
    end
    local key, why = Prog.ParseDate(date, Prog.SeasonStart(season()))
    if not key then
        holdKill(er, typed, why) -- not saved: the boxes keep what was typed
        return
    end
    setBadDate(er, nil)
    local want = Prog.KillValues(Prog.KillTime(key), typed.pulls, typed.nights)
    if sameKill(want, er.kill) then
        fillBoxes(er)
        return
    end
    er.kill = Prog:SetKill(season(), team(), group(), er.encounterID, want.at, want.pulls, want.nights)
    fillBoxes(er)
end

local function commitRow(er)
    if not (er.encounterID and pstate.editing) then
        return
    end
    -- every box is read before anything is saved: a save redraws the table and refills the boxes from saved values
    local low, high, nights = er.low:GetText(), er.high:GetText(), er.nights:GetText()
    local typed = { date = er.killDate:GetText(), pulls = er.killPulls:GetText(), nights = er.killNights:GetText() }
    local v, was = Prog.BossValues(low, high, nights), er.values
    if (v == nil and was == nil) or (v and was and v.low == was.low and v.high == was.high and v.nights == was.nights) then
        fillBoxes(er, true) -- unchanged: nothing saved
    else
        er.values = Prog:SetBoss(season(), team(), er.encounterID, low, high, nights, group())
        fillBoxes(er)
    end
    commitKill(er, typed)
end

-- The box after (or with back, before) er's key box in the edit table, or nil at either end.
function P.NextBox(er, key, back)
    local list = {}
    for _, row in ipairs(view.editor.rows) do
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

-- A box of the edit table: a number box, or (date) a text box for a date.
local function editBox(parent, er, key, date)
    local edit = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    edit:SetAutoFocus(false)
    edit:SetFontObject(CRTFontHighlight)
    edit:SetNumeric(not date)
    edit:SetMaxLetters(date and 10 or 4)
    edit:SetSize((date and L.dateW or L.editColW) - 10, textH() + L.editBoxPad)
    UI:SkinEditBox(edit)
    edit:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    -- Escape puts the box's saved value back (losing focus then saves that, unchanged)
    edit:SetScript("OnEscapePressed", function(self)
        local saved
        if date then
            setBadDate(er, nil)
            saved = er.kill and Prog.ShortDate(er.kill.at)
        elseif key == "killPulls" or key == "killNights" then
            saved = er.kill and er.kill[key == "killPulls" and "pulls" or "nights"]
        else
            saved = er.values and er.values[key]
        end
        self:SetText(saved and tostring(saved) or "")
        self:ClearFocus()
    end)
    edit:SetScript("OnEditFocusLost", function()
        commitRow(er)
    end)
    edit:SetScript("OnEditFocusGained", function()
        P.ScrollToRow(er)
    end)
    -- Tab moves to the next box (Shift+Tab back), row after row
    edit:SetScript("OnTabPressed", function(self)
        local next = P.NextBox(er, key, IsShiftKeyDown and IsShiftKeyDown())
        self:ClearFocus() -- saves this box's row first
        if next then
            next:SetFocus()
        end
    end)
    if date then
        local edge = CreateFrame("Frame", nil, edit, "BackdropTemplate")
        edge:SetAllPoints()
        edge:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
        UI.Tint(edge, "SetBackdropBorderColor", "bad")
        edge:Hide()
        edit.badEdge = edge
        edit:SetScript("OnEnter", function(self)
            if er.badDate == "bad" then
                showTip(self, { TEXT.badDate, TEXT.badDateTip:format(Prog.ShortDate(time())) })
            elseif er.badDate then
                local why = { future = TEXT.futureDate, early = TEXT.earlyDate, noDate = TEXT.noDate }
                showTip(self, { TEXT.columns.killDate, why[er.badDate] or TEXT.noDate })
            end
        end)
        edit:SetScript("OnLeave", hideTip)
    end
    er[key] = edit
    return edit
end

local function buildEditRow(editor, i)
    local er = CreateFrame("Frame", nil, editor.child)
    er:SetSize(editor.innerW, textH() + L.editBoxPad + L.editRowPad)
    er.name = text(er, "CRTFontSmall", 0, 0, L.editX.low - 10)
    er.name:ClearAllPoints()
    er.name:SetPoint("LEFT", er, "LEFT", 0, 0)
    for _, key in ipairs(BOX_ORDER) do
        local box = editBox(er, er, key, key == "killDate")
        box:SetPoint("LEFT", er, "LEFT", L.editX[key], 0)
    end
    er.index = i
    return er
end

-- The edit table: its headings, then its rows in a scroll box (UI.ScrollBox) under them.
local function buildEditor(f)
    local editor = CreateFrame("Frame", nil, f)
    editor:SetSize(UI.PAGE_W - L.left - L.right, 1)
    editor.box = UI.ScrollBox(editor, "CowfeeRaidToolsProgressEdit", UI.PAGE_W - L.left - L.right)
    editor.box:SetPoint("TOPLEFT", 0, -L.axisH)
    editor.innerW = editor.box.innerW
    editor.child = CreateFrame("Frame", nil, editor.box.scroll)
    editor.child:SetSize(editor.innerW, 1)
    editor.box.scroll:SetScrollChild(editor.child)
    editor.heads = {}
    local cols = { { "name", 0, L.editX.low - 10 } }
    for _, key in ipairs(BOX_ORDER) do
        cols[#cols + 1] = { key, L.editX[key], (key == "killDate" and L.dateW or L.editColW) + 10 }
    end
    for _, col in ipairs(cols) do
        local fs = text(editor, "CRTFontSmall", UI.SCROLL_BOX_PAD + col[2], 0)
        fs:SetText(UI.HeadingText(TEXT.columns[col[1]]))
        editor.heads[col[1]] = fs
    end
    editor.killHelp = UI.HelpRight(editor.heads.killDate, TEXT.columns.killDate, TEXT.killHelp)
    editor.rows = {}
    editor:Hide()
    return editor
end

local function paintEditor(rows, gp)
    local editor = view.editor
    local boxH = textH() + L.editBoxPad
    local rowH = boxH + L.editRowPad
    view.editRowH = rowH
    for i, r in ipairs(rows) do
        local er = pooled(editor.rows, i, function()
            return buildEditRow(editor, i)
        end)
        er:ClearAllPoints()
        er:SetPoint("TOPLEFT", 0, -(i - 1) * rowH)
        er:SetSize(editor.innerW, rowH)
        for _, key in ipairs(BOX_ORDER) do
            er[key]:SetSize((key == "killDate" and L.dateW or L.editColW) - 10, boxH)
        end
        -- a held kill (er.badDate) belongs to the plan it was typed in: another season, team, difficulty or boss clears it
        local planKey = table.concat({ tostring(season()), tostring(team()), tostring(group()), tostring(r.encounterID) }, "|")
        if er.planKey ~= planKey then
            setBadDate(er, nil)
        end
        er.planKey = planKey
        er.encounterID = r.encounterID
        er.name:SetText(r.name)
        local b, k = gp.bosses[r.encounterID], gp.kills[r.encounterID]
        er.values = type(b) == "table" and Prog.BossValues(b.low, b.high, b.nights) or nil
        er.kill = type(k) == "table" and Prog.KillValues(k.at, k.pulls, k.nights) or nil
        fillBoxes(er)
    end
    hideFrom(editor.rows, #rows)
    local h = math.max(1, #rows * rowH)
    editor.child:SetSize(editor.innerW, h)
    return h
end

-- Scrolls the edit table so er's row shows (a box focused by Tab may be under the box's bottom).
local function scrollToRow(er)
    local scroll = view and view.editor and view.editor.box.scroll
    local rowH = view and view.editRowH
    if not (scroll and rowH and er.index) then
        return
    end
    local top, h = (er.index - 1) * rowH, scroll:GetHeight() or 0
    local now = scroll:GetVerticalScroll() or 0
    if top < now then
        scroll:SetVerticalScroll(top)
    elseif top + rowH > now + h then
        scroll:SetVerticalScroll(math.min(scroll:GetVerticalScrollRange() or 0, top + rowH - h))
    end
end
P.ScrollToRow = scrollToRow

-- The cards and the First kills table -------------------------------------------------------------------------------

local function refreshCards(s, eff)
    local c = view.cards
    if s.planned == 0 then
        c.plan.value:SetText(TEXT.noPlan)
        c.plan.label:SetText(Prog.CanEdit() and TEXT.noPlanLabel or TEXT.noPlanRaider)
        c.plan.tip = nil
    else
        c.plan.value:SetText(s.over > 0 and TEXT.over:format(nightsWord(s.over)) or TEXT.fits:format(s.planned, s.total))
        c.plan.label:SetText(TEXT.planCard:format(nightsWord(s.planned)))
        c.plan.tip = { TEXT.planCard:format(nightsWord(s.planned)),
            TEXT.planTip2:format(s.planned, s.startWeek, eff.weeks, s.total, eff.perWeek) }
    end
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

local function tableRowHeight()
    return textH() + L.tableRowPad
end
P.TableRowHeight = tableRowHeight

local function buildTableRow(parent, i)
    local row = CreateFrame("Frame", nil, parent)
    row.stripe = row:CreateTexture(nil, "BACKGROUND")
    row.stripe:SetAllPoints()
    UI.Tint(row.stripe, "SetColorTexture", "surface", 0.5)
    row.stripe:SetShown(i % 2 == 0)
    row.cells = {}
    for _, col in ipairs(L.tableCols) do
        row.cells[col.key] = text(row, "CRTFontSmall", col.x + L.cellPad, 0, (col.w or (view.table.innerW - col.x)) - 2 * L.cellPad)
    end
    return row
end

local function refreshTable(rows, eff, slots)
    local t = view.table
    local list = Prog.Table(rows, eff, slots)
    local h = tableRowHeight()
    view.tableRowH = h
    for i, entry in ipairs(list) do
        local row = pooled(t.rows, i, function()
            return buildTableRow(t.child, i)
        end)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -(i - 1) * h)
        row:SetSize(t.innerW, h)
        local cells = P.TableCells(entry)
        for key, fs in pairs(row.cells) do
            fs:ClearAllPoints()
            local col
            for _, c in ipairs(L.tableCols) do
                if c.key == key then
                    col = c
                end
            end
            fs:SetPoint("LEFT", row, "LEFT", col.x + L.cellPad, 0)
            fs:SetText(cells[key] or "")
        end
        row.entry = entry
    end
    hideFrom(t.rows, #list)
    t.child:SetSize(t.innerW, math.max(1, #list * h))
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

-- Layout -------------------------------------------------------------------------------------------------------------------

local function at(region, y, x)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", x or L.left, y)
end

-- Places the blocks one under the other from the tab row down: the settings row (editing), the status row, then the
-- edit table and the cards (editing), or the chart, the cards and the First kills table, the chart taking the room it
-- needs and scrolling when that would leave the table under L.tableMinRows rows.
local function layout(chartH, editorH)
    local y = L.top
    local editing = pstate.editing
    for _, part in ipairs({ view.weeks, view.perWeek, view.perWeekHelp, view.startWeek, view.startWeekHelp }) do
        part:SetShown(editing)
    end
    if editing then
        y = y - L.setRowH
    end
    at(view.status, y - L.statusPad / 2)
    at(view.use, y, L.useX)
    at(view.show, y, L.showX)
    y = y - math.max(L.dropH, math.ceil(view.status:GetStringHeight() or 0) + L.statusPad)
    local floor = -(UI.PAGE_H - L.bottom)
    local function placeCards(top)
        local fits = top - L.cardH >= floor
        for i, key in ipairs({ "plan", "killed", "against" }) do
            local card = view.cards[key]
            card:SetShown(fits)
            at(card, top, L.left + (i - 1) * (view.cardW + L.cardGap))
        end
        return top - L.cardH - L.gap
    end
    view.axis:SetShown(not editing)
    view.chartBox:SetShown(not editing)
    view.table.box:SetShown(not editing)
    for _, fs in pairs(view.table.head) do
        fs:SetShown(not editing)
    end
    local pad = 2 * UI.SCROLL_BOX_PAD
    if editing then
        -- the edit table's rows scroll when they don't all fit above the cards
        at(view.editor, y)
        local room = y - L.axisH - floor - L.gap - L.cardH - L.gap
        local boxH = math.max(view.editRowH + pad, math.min(editorH + pad, room))
        view.editor.box:SetSize(view.boxW, boxH)
        view.editor:SetHeight(L.axisH + boxH)
        placeCards(y - L.axisH - boxH - L.gap)
        return
    end
    at(view.axis, y, L.left + UI.SCROLL_BOX_PAD)
    y = y - L.axisH
    local tableMin = textH() + L.gap + L.tableMinRows * tableRowHeight() + pad
    local room = y - floor - L.gap - L.cardH - L.gap - tableMin
    local boxH = math.max(rowHeight() + pad, math.min(chartH + pad, room))
    view.chartBoxH = boxH
    at(view.chartBox, y)
    view.chartBox:SetSize(view.boxW, boxH)
    y = placeCards(y - boxH - L.gap)
    for _, col in ipairs(L.tableCols) do
        at(view.table.head[col.key], y, L.left + UI.SCROLL_BOX_PAD + col.x + L.cellPad)
    end
    y = y - textH() - L.gap
    at(view.table.box, y)
    view.table.box:SetSize(view.boxW, math.max(tableRowHeight() + pad, y - floor))
    view.tableTop = y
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
    local rows, slots, gp = Prog.Rows(season(), group(), countScope(), eff)
    view.eff, view.slots, view.data, view.source, view.gp = eff, slots, rows, source, gp
    view.editor:SetShown(pstate.editing)
    local chartH = paintChart(rows, eff, gp.startWeek)
    local editorH = pstate.editing and paintEditor(rows, gp) or 0
    refreshCards(Prog.Summary(rows, eff, group()), eff)
    refreshTable(rows, eff, slots)
    local status = P.StatusText(season(), team())
    if plan and not pstate.editing then
        status = status .. " " .. P.Summary(eff, group())
    end
    view.status:SetText(status)
    view.startHelp:SetShown(eff.startFrom ~= "season")
    local both = Prog:Own(season(), team()) ~= nil and Prog:Shared(season(), team()) ~= nil
    view.use:SetShown(both)
    for _, d in ipairs({ view.season, view.group, view.scope, view.weeks, view.perWeek, view.startWeek, view.use, view.show }) do
        d.refresh()
    end
    layout(chartH, editorH)
    refreshButtons()
end
P.Refresh = refresh

-- Saves every edit row as typed, while editing is still on (a box still being typed in included), then lets go of
-- the keyboard: before Done, Send to team, or another season, difficulty or team.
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
        for _, key in ipairs(BOX_ORDER) do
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

-- The bosses whose kill boxes are held (the date box marked: no date, or one that doesn't read) after the rows are
-- saved. With any, Done and Send to team print one chat line naming them and go no further. Returns whether any.
local function heldKills()
    commitEdits()
    local names = {}
    for _, er in ipairs(pstate.editing and view.editor.rows or {}) do
        if er:IsShown() and er.badDate then
            names[#names + 1] = er.name:GetText() or ""
        end
    end
    if #names > 0 then
        CRT:Print(TEXT.needDate:format(table.concat(names, ", ")))
        return true
    end
    return false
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
            commitEdits() -- the rows typed so far belong to the difficulty they were typed for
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
            if heldKills() then
                return
            end
            stopEditing()
        elseif Prog.CanEdit() then
            Prog:EnsureOwn(season(), team())
            pstate.editing = true
        end
        refresh()
    end)
    view.send = UI.PanelButton(f, TEXT.send, L.buttonH, function()
        if heldKills() then
            return
        end
        Prog:Send(season(), team(), teamLabel(team()))
        refresh()
    end)
    -- a new text size: the rows that hold text take their new height and the bar text fits again
    if UI.OnFonts then
        UI:OnFonts(function()
            if view and view.page:IsVisible() then
                refresh()
            end
        end)
    end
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
    view.weeks:SetPoint("TOPLEFT", L.left, L.top)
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
    local helpW = (UI.HELP_GAP or 4) + (UI.HELP_SIZE or 20)
    local x = L.left + view.weeks:GetWidth() + L.setGap
    view.perWeek:SetPoint("TOPLEFT", x, L.top)
    view.perWeekHelp = UI.HelpRight(view.perWeek, TEXT.perWeek, TEXT.perWeekHelp)
    x = x + view.perWeek:GetWidth() + helpW + L.setGap
    view.startWeek = UI.Slider(f, TEXT.startWeek, {
        min = 1, max = Prog.WEEKS_MAX, step = 1, labelWidth = L.labelW, width = L.startWeekW,
        get = function()
            return view.gp and view.gp.startWeek or 1
        end,
        set = function(v)
            if view.gp and v ~= view.gp.startWeek then
                Prog:SetField(season(), team(), "startWeek", v, group())
            end
        end,
        enabledIf = canChange,
    })
    view.startWeek:SetPoint("TOPLEFT", x, L.top)
    view.startWeekHelp = UI.HelpRight(view.startWeek, TEXT.startWeek, TEXT.startWeekHelp)
end

local function buildStatusRow(f)
    view.status = text(f, "CRTFontSmall", L.left, L.top, L.statusW)
    view.status:SetWordWrap(true) -- a team you don't have, or the summary, adds a second line
    view.startHelp = UI.HelpRight(view.status, TEXT.noStart, TEXT.noStartHelp)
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
end

-- A scroll box's frame scrolls by a row for each turn of the mouse wheel.
local function wheel(scroll, step)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local max = self:GetVerticalScrollRange() or 0
        local now = self:GetVerticalScroll() or 0
        self:SetVerticalScroll(math.max(0, math.min(max, now - delta * step())))
    end)
end

local function buildChart(f)
    view.boxW = UI.PAGE_W - L.left - L.right
    view.axis = CreateFrame("Frame", nil, f)
    view.axis:SetSize(view.boxW, L.axisH)
    view.chartBox = UI.ScrollBox(f, "CowfeeRaidToolsProgressChart", view.boxW)
    view.chartW = view.chartBox.innerW
    local child = CreateFrame("Frame", nil, view.chartBox.scroll)
    child:SetSize(view.chartW, 1)
    view.chartBox.scroll:SetScrollChild(child)
    view.chartChild = child
    wheel(view.chartBox.scroll, rowHeight)
    view.shade = child:CreateTexture(nil, "BACKGROUND", nil, 0)
    UI.Tint(view.shade, "SetColorTexture", "border", L.shadeAlpha)
    view.startLabel = text(view.axis, "CRTFontSmall", 0, 0, 1)
    UI.Tint(view.startLabel, "SetTextColor", "muted")
    view.grid, view.nightLines, view.weekLabels = {}, {}, {}
end

local function buildTable(f)
    local t = { head = {}, rows = {} }
    view.table = t
    for _, col in ipairs(L.tableCols) do
        local fs = text(f, "CRTFontSmall", 0, 0)
        fs:SetText(UI.HeadingText(TEXT.table[col.key]))
        t.head[col.key] = fs
    end
    t.box = UI.ScrollBox(f, "CowfeeRaidToolsProgressKills", view.boxW)
    t.innerW = t.box.innerW
    t.child = CreateFrame("Frame", nil, t.box.scroll)
    t.child:SetSize(t.innerW, 1)
    t.box.scroll:SetScrollChild(t.child)
    wheel(t.box.scroll, tableRowHeight)
end

-- Builds the tab in f; picks is the Raid tab's state (season, group), shared so both tabs show the same season.
function P.Build(f, picks)
    shared = picks
    view = { page = f, rows = {} }
    P.view = view
    -- a hidden line of CRTFontSmall, read for the height of every row that holds text
    view.probe = text(f, "CRTFontSmall", 0, 0)
    view.probe:SetText("Ag")
    view.probe:SetAlpha(0)
    P.state = pstate
    buildHeader(f)
    buildSettings(f)
    buildStatusRow(f)
    buildChart(f)
    view.editor = buildEditor(f)
    wheel(view.editor.box.scroll, function()
        return view.editRowH or (textH() + L.editBoxPad + L.editRowPad)
    end)
    view.cardW = (view.boxW - (L.cards - 1) * L.cardGap) / L.cards
    view.cards = {}
    for _, key in ipairs({ "plan", "killed", "against" }) do
        view.cards[key] = UI.StatCard(f, "", view.cardW, L.cardH, nil, L.cardPad)
    end
    buildTable(f)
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
