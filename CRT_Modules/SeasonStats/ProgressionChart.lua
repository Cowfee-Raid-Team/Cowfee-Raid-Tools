local ADDON, CRT = ...

-- Season Stats > Progression's drawing, shared by the tab (SeasonStats/ProgressionPage.lua) and its pop-out window
-- (SeasonStats/ProgressionWindow.lua), so both draw the same chart, cards and table from one place. A host is a table
-- the caller keeps (the tab's view, the window's parts); D.Build fills it with:
--   the chart: week labels W1..Wn (c.axis) over a scroll box (UI.ScrollBox, c.chartBox) holding a row per boss of the
--   season's route, the week lines and fainter lines between a week's raid nights, the weeks before the difficulty's
--   start week shaded and named ("Mythic starts W3"). Every raid night on the axis (Prog.Axis, c.nights) is one column
--   of equal width, so a week with an extra night draws wider; an extra night has a marker on the label row with its
--   tooltip. Off nights are hatched in a faint grey stripe, drawn over the bars and under their numbers (a column that never
--   takes the mouse, an off night's name on the label row when it fits); a night with no pulls recorded is a plain
--   raid night (Edit plan suggests it, ProgressionPage.lua). The bars run on unbroken, and a row's tooltip ends with
--   the night under the cursor when it is off or extra (D.NightLine). Every
--   other row has a soft band behind it, a theme tint fading to the right, under the lines and the bars. Per row the plan bar (accent, see-through with an edge) and under
--   it the actual bar (solid, good when killed, warn while not; with Colour by plan on, green up to the plan's high pull
--   number and red past it, killed or in progress, D.PlanKey; a boss the plan doesn't have keeps good or warn), one unbroken bar each. A bar is its text's height plus
--   L.barPad, so rows grow with the text size and the box scrolls when they don't all fit. The rows start L.chartPad
--   inside the box's scroll area, so the first row is never cut at the top. A bar's number (the pulls: "40-65", "33";
--   a boss in progress its pulls so far alone, "50": the warn colour says it is in progress) sits centred in it,
--   stepped down to L.fitDrop points under the page's text size (never under CRT.FONT_FLOOR) to fit; a number that still doesn't fit goes just right of its bar (left near the chart's edge).
--   Pulls and nights in words are in the row's tooltip.
--   Three stat cards (UI.StatCard: Plan, Killed, Against plan) and the First kills table, one row per boss in a scroll
--   box. Against plan (the card and the table's last column) follows the Against plan setting (Prog.AgainstMode): Per
--   boss, each boss's nights against its own plan; Whole plan, each kill against the night the plan had it.
-- The caller places the parts (D.PlaceChart, D.PlaceCards, D.PlaceTable) and paints them (D.Paint); D.SetWidth
-- resizes them all for a window that grows. Every row that holds text takes its height from a CRTFontSmall line
-- (c.probe) plus named padding. Colours are theme keys (CRT_Dev/StyleGuide.md), layout numbers in L, wording in TEXT.

local Stats = CRT.SeasonStats
local Prog = CRT.SeasonProgress
local UI = CRT.UI
local D = {}
CRT.SeasonProgressChart = D

-- Colour by plan's bar colours: always green or red, in every theme (Alex, 2026-12-19). Not taken from a theme.
-- The keys are D.PlanKey's.
local PLAN_COLORS = {
    ok = { 0x7F / 255, 0xBF / 255, 0x7F / 255 }, -- not a theme colour: green, 7FBF7F (pulls up to the plan's high number)
    over = { 0xE0 / 255, 0x6C / 255, 0x6C / 255 }, -- not a theme colour: red, E06C6C (pulls past it)
}

local L = {
    nameW = 150, nameMin = 60, nameGap = 6, axisPad = 4, rowPad = 1, barGap = 2, barPad = 4, textInset = 4, textPad = 4,
    chartPad = 2, -- the rows' room inside the chart box's scroll area, above the first and under the last
    numberLevel = 4, -- the bars' numbers this many frame levels over their row (the bars are 1 over it, the off
    -- columns 3: marksLevel + 1 over the chart, the row being 1 over it), so the numbers are always on top
    fitDrop = 2, -- a bar's number may step down this many points under the page's text size to fit
    fitDropTight = 4, -- inside a bar the number may step down this many (still never under CRT.FONT_FLOOR)
    textInsetTight = 1, -- the room a number keeps from each side of its bar when it goes inside
    weekLabelW = 30, minWeekW = 26, shadeAlpha = 0.35, nightLineAlpha = 0.18, weekLineAlpha = 0.5,
    -- off nights: a column over the bars (its layer marksLevel frame levels over the chart, the column one more, under
    -- the numbers; it never takes the mouse: the row's tooltip names the night under the cursor), a faint fill with
    -- diagonal lines hatchStep px apart, both in offKey (the theme's neutral grey, quiet beside the bars on every theme),
    -- the fill at offFillAlpha and the lines at hatchAlpha; the off run's name on the axis in offKey too
    marksLevel = 3, hatchStep = 7, offKey = "offNight", hatchAlpha = 0.35, offFillAlpha = 0.08, labelPad = 4,
    extraMarkH = 3, extraAlpha = 0.9, -- an extra night's marker: a strip this high under the label row
    -- the row bands: every other row, a gradient from bandKey at bandAlpha (left) to bandFade (right)
    bandKey = "selected", bandAlpha = 0.45, bandFade = 0.06,
    cardH = 54, cardGap = 10, cardPad = 10, cards = 3, gap = 6,
    -- the First kills table: a row is its text's height plus tableRowPad
    tableRowPad = 6, cellPad = 4,
    tableCols = { { key = "n", x = 0, w = 30 }, { key = "name", x = 30, w = 200 }, { key = "kill", x = 230, w = 190 },
        { key = "pulls", x = 420, w = 70 }, { key = "nights", x = 490, w = 70 }, { key = "planned", x = 560, w = 120 },
        { key = "against", x = 680 } },
    againstMinW = 110, -- the table's last column at least this wide: a window narrower than that is too narrow
    checkSize = 26, checkGap = 2, -- Colour by plan's check box and the gap to its label (as the Recap's switches)
}
D.L = L

-- Some keys below format two or more values (%s, %d) in a fixed order: a translation keeps that order (see Locale.lua).
local TEXT = CRT.Locale("SeasonStats.ProgressionChart", {
    week = "W%d", startsAt = "%s starts W%d", startsAtNight = "%s starts W%d %s",
    -- the numbers in the bars: pulls, without the word
    barRange = "%d-%d", killed = "Killed",
    pulls = "%d pulls", pullsRange = "%d-%d pulls", pull = "%d pull", nights = "%d nights", night = "%d night",
    planTip = "%s · %s",
    tipKill = "First kill %s on pull %d", tipKillNoPulls = "First kill %s", tipEntered = "%s (entered)",
    tipKillNoDate = "Killed, date not recorded",
    tipProgress = "Not killed yet, %d pulls so far", tipNone = "Not pulled yet",
    tipNights = "Nights to kill: %d", tipNightsSoFar = "Nights so far: %d",
    tipPlan = "Plan: %s", tipNoPlan = "No plan for this boss.", tipPlanned = "Planned kill by %s",
    planCard = "Plan: %s", fits = "Fits: %d of %d raid nights", over = "Over by %s", offLeftOut = "%s off left out",
    offTip = "%s off left out.", extraTip = "%s extra counted.",
    againstRaid = "Counted in raid nights: off nights left out, extra nights in.",
    tipOff = "Not counted: %s off",
    -- the marks on the axis
    offNight = "Off night", tipOffNight = "%s: off night, %s",
    extraNight = "Extra night, %s", extraNightTip = "A raid night off the schedule: a kill or pulls that day, or typed in Off nights.",
    noPlan = "No plan", noPlanLabel = "Edit plan to make one", noPlanRaider = "None from your raid leader yet",
    killedCard = "%d of %d", killedLabel = "Killed: %s, %s",
    againstLabel = "Against plan", ahead = "%s ahead", behind = "%s behind", onPlan = "On plan", none = "-",
    againstTip = "The latest kill, %s, against the last night the plan gave it.",
    againstNone = "No boss with a plan is killed yet.",
    -- Against plan, Per boss: each boss's raid nights against its own planned nights
    nightsOver = "%s over", nightsUnder = "%s under", soFarOf = "%d of %s so far", overSoFar = "%s over so far",
    overPlan = "%s over plan", acrossOver = "Across %s over", underElsewhere = "%s under elsewhere",
    boss = "%d boss", bosses = "%d bosses",
    againstBossTip = "Each killed boss's raid nights against the nights the plan gave it.",
    planTip2 = "%d nights planned. From week %d to week %d there are %d raid nights, %d a week.",
    table = { n = "#", name = "Boss", kill = "First kill", pulls = "Pulls", nights = "Nights", planned = "Planned by",
        against = "Against plan" },
    inProgress = "in progress", entered = "(entered)",
    -- the one-line summary: "Plan 32 of 34 nights · Killed 7 of 10 · 6 nights behind"
    sumPlan = "Plan %d of %d nights", sumKilled = "Killed %d of %d", sumSep = " · ",
    colour = "Colour by plan",
    colourHelp = "Colours each boss's actual bar by its pulls against the plan's pull range: green up to the plan's high number, red past it. Follows the boss in progress too.",
})
D.TEXT = TEXT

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
D.Text = text

local function showTip(owner, lines)
    UI.TooltipOwner(GameTooltip, owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(lines[1])
    for i = 2, #lines do
        GameTooltip:AddLine(lines[i], 1, 1, 1, true)
    end
    GameTooltip:Show()
end
D.ShowTip = showTip

local function hideTip()
    GameTooltip:Hide()
end
D.HideTip = hideTip

-- The difficulty's name, as the Difficulty dropdown has it.
function D.GroupLabel(key)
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
D.PullsWord = pullsWord

local function nightsWord(n)
    return (n == 1 and TEXT.night or TEXT.nights):format(n)
end
D.NightsWord = nightsWord

local function planPulls(v)
    return v.low == v.high and pullsWord(v.low) or TEXT.pullsRange:format(v.low, v.high)
end

-- A plan bar's number: "45-65", "11"
function D.PlanText(v)
    return v.low == v.high and tostring(v.low) or TEXT.barRange:format(v.low, v.high)
end

-- An actual bar's number: its pulls, "33" (a boss in progress its pulls so far, "50": the bar's warn colour marks it;
-- the tooltip and the table say "so far"); an entered kill with no pulls known: "Killed"
function D.ActualText(a)
    if not a.pulls then
        return TEXT.killed
    end
    return tostring(a.pulls)
end

-- The tooltip of a boss's row: its name, its first kill (or how far it is), nights to kill, the plan and its kill date,
-- and the off nights a bar runs over, not counted. axis: Prog.Axis or nil.
function D.TipLines(row, eff, slots, axis)
    local lines = { row.name }
    local a = row.actual
    if a and a.killed and not a.killAt then
        lines[#lines + 1] = TEXT.tipKillNoDate
        lines[#lines + 1] = TEXT.tipNights:format(a.nights)
    elseif a and a.killed then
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
    if a and (a.offNights or 0) > 0 then
        lines[#lines + 1] = TEXT.tipOff:format(nightsWord(a.offNights))
    end
    if row.plan then
        lines[#lines + 1] = TEXT.tipPlan:format(TEXT.planTip:format(planPulls(row.plan), nightsWord(row.plan.nights)))
        lines[#lines + 1] = TEXT.tipPlanned:format(Prog.ShortDate(Prog.NightTime(row.plan.to, eff, slots, axis)))
    else
        lines[#lines + 1] = TEXT.tipNoPlan
    end
    return lines
end

-- Against plan as words in a status colour: "3 nights ahead" (good), "2 nights behind" (warn), "On plan".
local function againstText(delta)
    if delta > 0 then
        return UI.GoodText(TEXT.ahead:format(nightsWord(delta)))
    elseif delta < 0 then
        return UI.WarnText(TEXT.behind:format(nightsWord(-delta)))
    end
    return TEXT.onPlan
end

-- Against plan, Per boss, for one boss (Prog.Table's own, Prog.BossDelta): killed "On plan", "2 nights over" (warn),
-- "1 night under" (good); in progress "2 of 3 nights so far" while within its plan, "1 night over so far" (warn) past it.
local function bossText(own)
    if not own.killed then
        if own.delta < 0 then
            return UI.WarnText(TEXT.overSoFar:format(nightsWord(-own.delta)))
        end
        return TEXT.soFarOf:format(own.nights, nightsWord(own.planned))
    end
    if own.delta < 0 then
        return UI.WarnText(TEXT.nightsOver:format(nightsWord(-own.delta)))
    elseif own.delta > 0 then
        return UI.GoodText(TEXT.nightsUnder:format(nightsWord(own.delta)))
    end
    return TEXT.onPlan
end

local function perBoss(mode)
    return (mode or Prog.AgainstMode()) ~= Prog.AGAINST_PLAN
end

-- The Against plan card in Per boss (Prog.Summary's perBoss): the value "3 nights over plan" (warn) or "On plan"
-- (good), and the label "Across 2 bosses over · 1 night under elsewhere", parts that are zero left out ("1 night under"
-- alone; the card's name when both are).
function D.PerBossCard(pb)
    local value = pb.over > 0 and UI.WarnText(TEXT.overPlan:format(nightsWord(pb.over))) or UI.GoodText(TEXT.onPlan)
    local parts = {}
    if pb.overBosses > 0 then
        parts[#parts + 1] = TEXT.acrossOver:format((pb.overBosses == 1 and TEXT.boss or TEXT.bosses):format(pb.overBosses))
    end
    if pb.under > 0 then
        parts[#parts + 1] = (#parts > 0 and TEXT.underElsewhere or TEXT.nightsUnder):format(nightsWord(pb.under))
    end
    return value, #parts > 0 and table.concat(parts, TEXT.sumSep) or TEXT.againstLabel
end

-- The cells of a First kills table row (Prog.Table's entry), by column key. mode: Against plan's (Prog.AgainstMode
-- when nil).
function D.TableCells(t, mode)
    local c = { n = t.n and tostring(t.n) or "", name = t.name, pulls = TEXT.none, nights = TEXT.none, planned = TEXT.none,
        against = "" }
    if t.status == "killed" and not t.killAt then
        c.kill = UI.GoodText(TEXT.killed) -- no time recorded for it
    elseif t.status == "killed" then
        c.kill = UI.GoodText(Prog.ShortDate(t.killAt)) .. (t.entered and (" " .. UI.ColorText(TEXT.entered, "muted")) or "")
    elseif t.status == "progress" then
        c.kill = UI.WarnText(TEXT.inProgress)
    else
        c.kill = TEXT.none
    end
    if t.status ~= "none" then
        c.pulls = t.pulls and tostring(t.pulls) or TEXT.none
        c.nights = (t.nights or 0) > 0 and tostring(t.nights) or TEXT.none
        if t.nightsEntered then
            c.nights = c.nights .. " " .. UI.ColorText(TEXT.entered, "muted") -- as typed, drawn whole
        end
    end
    if t.plannedBy then
        c.planned = Prog.ShortDate(t.plannedBy)
    end
    if perBoss(mode) then
        if t.own and (t.status == "killed" or t.status == "progress") then
            c.against = bossText(t.own)
        end
    elseif t.delta then
        c.against = againstText(t.delta)
    end
    return c
end

-- Colour by plan (Prog.ColourByPlan): the PLAN_COLORS key for a boss's actual bar from its First kills table entry
-- (Prog.Table), or nil for the bar's usual colour. It compares the bar's pulls (t.pulls) with the plan's high pull
-- number (t.planHigh): ok up to it (a kill under the range too, a boss in progress too), over past it. A boss the plan
-- doesn't have, never pulled, or with no pulls known: nil.
function D.PlanKey(t)
    if not (t and t.hasPlan and t.pulls and t.planHigh) or (t.status ~= "killed" and t.status ~= "progress") then
        return nil
    end
    return t.pulls > t.planHigh and "over" or "ok"
end

-- Colour by plan's bar colour for a D.PlanKey key: the fixed rgb in PLAN_COLORS, whatever theme is active.
function D.PlanColor(key)
    return PLAN_COLORS[key]
end

-- The one-line summary of Prog.Summary's s: "Plan 32 of 34 nights · Killed 7 of 10 · 6 nights behind", "No plan" in
-- place of the first part with none, and the last part only once a boss with a plan is killed. Per boss (mode, else
-- Prog.AgainstMode), the last part is the card's value: "3 nights over plan" or "On plan".
function D.SummaryLine(s, mode)
    local parts = { s.planned == 0 and TEXT.noPlan or TEXT.sumPlan:format(s.planned, s.total),
        TEXT.sumKilled:format(s.killed, s.bosses) }
    if s.planned > 0 and perBoss(mode) then
        if s.perBoss then
            parts[#parts + 1] = (D.PerBossCard(s.perBoss))
        end
    elseif s.planned > 0 and s.against then
        parts[#parts + 1] = againstText(s.against.delta)
    end
    return table.concat(parts, TEXT.sumSep)
end

-- Sizes --------------------------------------------------------------------------------------------------------------

-- The text's height at the current font size (c.probe holds a line of CRTFontSmall), for every row that holds text.
local function textH(c)
    local h = c and c.probe and c.probe:GetStringHeight()
    h = tonumber(h)
    if not h or h <= 0 then
        h = 12 -- a probe the game hasn't measured yet
    end
    return math.ceil(h)
end
D.TextHeight = textH

-- A bar: its text's height and room above and below.
local function barHeight(c)
    return textH(c) + L.barPad
end
D.BarHeight = barHeight

local function barsShown(c)
    local show = c.bars or "both"
    return (show ~= "actual" and 1 or 0) + (show ~= "plan" and 1 or 0)
end

-- A chart row: its bars stacked with a gap between, and padding round them.
local function rowHeight(c)
    local n = math.max(1, barsShown(c))
    return 2 * L.rowPad + n * barHeight(c) + (n - 1) * L.barGap
end
D.RowHeight = rowHeight

-- The week labels' row over the chart: a line of text and padding.
function D.AxisHeight(c)
    return textH(c) + L.axisPad
end

local function tableRowHeight(c)
    return textH(c) + L.tableRowPad
end
D.TableRowHeight = tableRowHeight

-- The chart's rows, with their room inside the box's scroll area.
function D.ChartHeight(c, n)
    return 2 * L.chartPad + n * rowHeight(c)
end

-- The page's text face and size (CRTFontSmall), or nil.
local function pageFont()
    local o = _G.CRTFontSmall
    if o and o.GetFont then
        return o:GetFont()
    end
    return nil
end

-- Sets fs's text to its page size, or steps it down a point at a time (L.fitDrop points at most, never under
-- CRT.FONT_FLOOR) until it fits room (drop: a different number of points than L.fitDrop). Returns whether it fits, at what size.
local function fitText(fs, room, drop)
    local path, size, flags = pageFont()
    if not (path and size) then
        return (fs:GetStringWidth() or 0) <= room, nil
    end
    size = math.floor(size + 0.5)
    local low = math.max(CRT.FONT_FLOOR or 10, size - (drop or L.fitDrop))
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
D.FitText = fitText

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
-- The name column is as wide as the longest name shown (c.nameW, measured in paintChart), between L.nameMin and L.nameW;
-- until then it is the full width.
local function plotX(c)
    return ((c and c.nameW) or L.nameW) + L.nameGap
end

-- Measures the rows' names with the hidden line (the row font) and sets c.nameW.
local function measureNames(c, rows)
    local probe = c.probe
    local widest = 0
    if probe and probe.SetText then
        for _, r in ipairs(rows) do
            probe:SetText(r.name or "")
            widest = math.max(widest, math.ceil(probe:GetStringWidth() or 0))
        end
        probe:SetText("Ag")
    else
        widest = L.nameW
    end
    c.nameW = math.max(L.nameMin, math.min(L.nameW, widest + L.nameGap))
end

local function plotW(c)
    return c.chartW - plotX(c)
end

local function pooled(list, i, make)
    list[i] = list[i] or make()
    list[i]:Show()
    return list[i]
end
D.Pooled = pooled

local function hideFrom(list, n)
    for i = n + 1, #list do
        list[i]:Hide()
    end
end
D.HideFrom = hideFrom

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

-- The line a row's tooltip adds for a marked night (axis: Prog.Axis): "Thanksgiving: off night, 11/26/26", "Extra night,
-- 09/12/26", or nil for a plain raid night.
function D.NightLine(axis, i)
    local n = axis and i and axis[i]
    if not n then
        return nil
    end
    local day = Prog.ShortDate(Prog.KeyTime(n.key))
    if n.skip and n.off then
        return TEXT.tipOffNight:format(n.off.label or TEXT.offNight, day)
    elseif n.extra then
        local s = TEXT.extraNight:format(day)
        return n.label and (s .. " (" .. n.label .. ")") or s
    end
    return nil
end

-- The night column under the cursor on a row, or nil (over the names, or no cursor to read).
local function nightUnder(c, row)
    if not (GetCursorPosition and c.nightW and c.nightW > 0) then
        return nil
    end
    local x = GetCursorPosition()
    local scale = row:GetEffectiveScale() or 1
    local left = row:GetLeft()
    if not (x and left) then
        return nil
    end
    local px = x / scale - left - plotX(c)
    if px < 0 then
        return nil
    end
    return math.floor(px / c.nightW) + 1
end

-- The row's tooltip, with the line of a marked night under the cursor at the end.
local function rowTip(row)
    local c = row.host
    if row.data and c then
        local lines = D.TipLines(row.data, c.eff, c.slots, c.nights)
        row.tipNight = nightUnder(c, row)
        local extra = D.NightLine(c.nights, row.tipNight)
        if extra then
            lines[#lines + 1] = extra
        end
        showTip(row, lines)
    end
end

-- while hovered, the tooltip follows the cursor from night to night
local function rowMoved(row)
    local c = row.host
    if c and nightUnder(c, row) ~= row.tipNight then
        rowTip(row)
    end
end

local function rowEnter(row)
    rowTip(row)
    row:SetScript("OnUpdate", rowMoved)
end

local function rowLeave(row)
    row:SetScript("OnUpdate", nil)
    hideTip()
end

local function buildRow(c, i)
    local row = CreateFrame("Button", nil, c.chartChild)
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.06)
    row.name = text(row, "CRTFontSmall", 0, 0, L.nameW)
    row.plan = planBar(row)
    row.bar = actualBar(row)
    -- the numbers on a frame of their own above the bars: the bars are frames, drawn over their row's own text, so
    -- a number on the row itself was hidden under a solid bar wide enough to hold it
    row.numbers = CreateFrame("Frame", nil, row)
    row.numbers:SetAllPoints()
    row.numbers:SetFrameLevel(row:GetFrameLevel() + L.numberLevel)
    row.planText = text(row.numbers, "CRTFontSmall", 0, 0)
    row.actualText = text(row.numbers, "CRTFontSmall", 0, 0)
    row.index = i
    row.host = c
    row:SetScript("OnEnter", rowEnter)
    row:SetScript("OnLeave", rowLeave)
    return row
end

-- x on the row of a night's left edge
local function nightX(c, n)
    return plotX(c) + (n - 1) * c.nightW
end

-- A bar's number: centred in the bar (bar: its frame, w its width) when it fits there, stepped down to fit if need
-- be (fitText) and coloured inside for the fill; else at the page size just right of the bar, or left of it when the
-- right would pass the chart's edge. y and h: the bar's top and height on the row.
local function placeText(c, fs, bar, row, x, w, y, h, inside, outside)
    fs:ClearAllPoints()
    if bar then
        -- always on its bar: stepped down to fit, and when even the smallest size is too wide it stays centred at that
        -- size, overhanging the bar a little (never beside it)
        if not (w > 2 * L.textInsetTight and fitText(fs, w - 2 * L.textInsetTight, L.fitDropTight)) then
            local path, size, flags = pageFont()
            if path and size then
                local s = math.max(CRT.FONT_FLOOR or 10, math.floor(size + 0.5) - L.fitDropTight)
                fs:SetFont(path, s, flags or "")
                fs.fitSize = s
            end
        end
        fs:SetPoint("CENTER", bar, "CENTER", 0, 0)
        UI.Tint(fs, "SetTextColor", inside)
        fs.inside = true
        return
    end
    pageSize(fs) -- a bar too narrow to try leaves the size the last fit stepped it to
    local tw = fs:GetStringWidth() or 0
    local tx = x + w + L.textPad
    if tx + tw > c.chartW then
        tx = math.max(plotX(c), x - L.textPad - tw)
    end
    fs:SetPoint("LEFT", row, "TOPLEFT", tx, y - h / 2)
    UI.Tint(fs, "SetTextColor", outside)
    fs.inside = false
end
D.PlaceText = placeText
D.MeasureNames = measureNames
-- The room and step-down a number gets inside a bar (the recap's climb uses the same rule).
D.InsideInset, D.InsideDrop = L.textInsetTight, L.fitDropTight

local function clampNight(c, n)
    return math.max(1, math.min(c.total, n))
end

local function paintPlan(c, row, r, y, h)
    local v = r.plan
    row.plan:SetShown(v ~= nil)
    row.planText:SetShown(v ~= nil)
    if not v then
        return
    end
    local from, to = clampNight(c, v.from), clampNight(c, v.to)
    local x, w = nightX(c, from), (to - from + 1) * c.nightW
    row.plan:ClearAllPoints()
    row.plan:SetPoint("TOPLEFT", x, y)
    row.plan:SetSize(math.max(1, w), h)
    row.planText:SetText(D.PlanText(v))
    placeText(c, row.planText, row.plan, row, x, w, y, h, "text", "text")
end

local function paintActual(c, row, r, y, h)
    local a = r.actual
    local run = a and a.runs[1]
    row.bar:SetShown(run ~= nil)
    row.actualText:SetShown(a ~= nil)
    if not a then
        return
    end
    row.actualText:SetText(D.ActualText(a))
    if not run then
        -- pulls with no night known (no start time): the text just after the name column
        placeText(c, row.actualText, nil, row, plotX(c) - L.textPad, 0, y, h, "text", "text")
        return
    end
    -- Colour by plan on: the key from the boss's pulls against its plan (D.PlanKey), else the usual good or warn
    local planKey = c.colourByPlan and D.PlanKey(c.entries and c.entries[row.index]) or nil
    local color = planKey or (a.killed and "good" or "warn")
    if planKey and D.PlanColor(planKey) then
        UI.Tint(row.bar.fill, "SetColorTexture", D.PlanColor(planKey))
    else
        UI.Tint(row.bar.fill, "SetColorTexture", color) -- repainted on a theme change
    end
    row.bar.color, row.bar.planKey = color, planKey
    local from, to = clampNight(c, run.from), clampNight(c, run.to)
    -- a night shared with the boss before or after it: only its part of that night (Prog.SplitShared)
    local fromPart = from == run.from and run.fromPart or 0
    local toPart = to == run.to and run.toPart or 1
    local x = nightX(c, from) + fromPart * c.nightW
    local w = nightX(c, to) + toPart * c.nightW - x
    row.bar:ClearAllPoints()
    row.bar:SetPoint("TOPLEFT", x, y)
    row.bar:SetSize(math.max(1, w), h)
    placeText(c, row.actualText, row.bar, row, x, w, y, h, "text", "text")
end

local function paintRow(c, row, r, y, rowH)
    row.data = r
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, y)
    row:SetSize(c.chartW, rowH)
    row.name:SetText(r.name)
    row.name:SetWidth(c.nameW or L.nameW)
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", row, "LEFT", 0, 0)
    local showPlan, showActual = c.bars ~= "actual", c.bars ~= "plan"
    local h = barHeight(c)
    local by = -L.rowPad
    if showPlan then
        paintPlan(c, row, r, by, h)
        by = by - h - L.barGap
    else
        row.plan:Hide()
        row.planText:Hide()
    end
    if showActual then
        paintActual(c, row, r, by, h)
    else
        row.bar:Hide()
        row.actualText:Hide()
    end
    row:Show()
end

-- The week a night is in, as a range of night columns: axis.weeks[w], else the scheduled nights' (no axis).
local function weekSpan(c, eff, w)
    local span = c.nights and c.nights.weeks and c.nights.weeks[w]
    if span then
        return span.from, span.to
    end
    if c.nights then
        return nil
    end
    return (w - 1) * eff.perWeek + 1, w * eff.perWeek
end

-- The off nights left out of the counts as runs of columns, { kind = "off", from, to, entry (the off entry) }, one run
-- for nights side by side with the same off entry.
local function markRuns(axis)
    local runs = {}
    for i, n in ipairs(axis or {}) do
        local kind = n.skip and n.off and "off" or nil
        local last = runs[#runs]
        if kind and last and last.kind == kind and last.to == i - 1 and last.entry == n.off then
            last.to = i
        elseif kind then
            runs[#runs + 1] = { kind = kind, from = i, to = i, entry = n.off }
        end
    end
    return runs
end
D.MarkRuns = markRuns

-- An off run's name on the label row, when it fits over the run: { x, w } of the label shown, or nil.
local function paintOffLabels(c)
    local shown, n = {}, 0
    for _, run in ipairs(c.markRuns) do
        if run.kind == "off" and run.entry and run.entry.label then
            n = n + 1
            local fs = pooled(c.offLabels, n, function()
                local t = text(c.axis, "CRTFontSmall", 0, 0)
                UI.Tint(t, "SetTextColor", L.offKey)
                return t
            end)
            pageSize(fs)
            fs:SetText(run.entry.label)
            local x, w = nightX(c, run.from), (run.to - run.from + 1) * c.nightW
            local tw = fs:GetStringWidth() or 0
            if tw + 2 * L.labelPad <= w then
                fs:ClearAllPoints()
                fs:SetPoint("TOPLEFT", x + (w - tw) / 2, 0)
                shown[#shown + 1] = { x = x + (w - tw) / 2 - L.labelPad, w = tw + 2 * L.labelPad }
            else
                fs:Hide()
            end
        end
    end
    hideFrom(c.offLabels, n)
    return shown
end

local function overlaps(list, x, w)
    for _, r in ipairs(list) do
        if x < r.x + r.w and r.x < x + w then
            return true
        end
    end
    return false
end

local function extraTip(mark)
    local n = mark.night
    if n then
        local lines = { TEXT.extraNight:format(Prog.ShortDate(Prog.KeyTime(n.key))) }
        if n.label then
            lines[#lines + 1] = n.label
        end
        lines[#lines + 1] = TEXT.extraNightTip
        showTip(mark, lines)
    end
end

-- An extra night's marker on the label row: a strip under it across the night's column, the row's height to hover.
local function paintExtras(c)
    local n = 0
    local h = D.AxisHeight(c)
    for i, night in ipairs(c.nights or {}) do
        if night.extra then
            n = n + 1
            local mark = pooled(c.extraMarks, n, function()
                local f = CreateFrame("Frame", nil, c.axis)
                f.strip = f:CreateTexture(nil, "ARTWORK")
                f.strip:SetPoint("BOTTOMLEFT")
                f.strip:SetPoint("BOTTOMRIGHT")
                UI.Tint(f.strip, "SetColorTexture", "accent", L.extraAlpha)
                f:EnableMouse(true)
                f:SetScript("OnEnter", extraTip)
                f:SetScript("OnLeave", hideTip)
                return f
            end)
            mark.night = night
            mark.strip:SetHeight(L.extraMarkH)
            mark:ClearAllPoints()
            mark:SetPoint("TOPLEFT", nightX(c, i), 0)
            mark:SetSize(math.max(1, c.nightW), h)
        end
    end
    hideFrom(c.extraMarks, n)
end

-- The week labels over the chart, the week lines and fainter night lines in it, and the nights before the difficulty's
-- start night (gp: Prog.GroupPlan; Prog.StartIndex) shaded, named on the label row in place of their week labels: the
-- start week's label moves past the shade when it starts after that week's first night. A week spans its own night
-- columns, so a week with an extra night is wider. A week label under an off night's name is left out. The lines'
-- height is set by D.PlaceChart.
local function paintAxis(c, eff, gp)
    local axis, child = c.axis, c.chartChild
    local sw = gp.startWeek
    local start = Prog.StartIndex(c.nights, gp, eff)
    local before = start - 1
    local avgW = plotW(c) / math.max(1, eff.weeks)
    local step = math.max(1, math.ceil(L.minWeekW / math.max(1, avgW)))
    local taken = paintOffLabels(c)
    local nl, ng, nn = 0, 0, 0
    for w = 1, eff.weeks do
        local from, to = weekSpan(c, eff, w)
        if from then
            local x, weekW = nightX(c, from), (to - from + 1) * c.nightW
            ng = ng + 1
            local line = pooled(c.grid, ng, function()
                local t = child:CreateTexture(nil, "BACKGROUND", nil, 2)
                UI.Tint(t, "SetColorTexture", "border", L.weekLineAlpha)
                return t
            end)
            line:ClearAllPoints()
            line:SetPoint("TOPLEFT", x, 0)
            line:SetWidth(1)
            for n = from + 1, to do
                nn = nn + 1
                local nightLine = pooled(c.nightLines, nn, function()
                    local t = child:CreateTexture(nil, "BACKGROUND", nil, 1)
                    UI.Tint(t, "SetColorTexture", "border", L.nightLineAlpha)
                    return t
                end)
                nightLine:ClearAllPoints()
                nightLine:SetPoint("TOPLEFT", nightX(c, n), 0)
                nightLine:SetWidth(1)
            end
            local lx = x + weekW / 2 - L.weekLabelW / 2
            if w == sw and start > from then
                lx = math.max(lx, nightX(c, start)) -- the start week's label past the shade
            end
            lx = math.min(lx, c.chartW - L.weekLabelW)
            if w >= sw and (w == sw or (w - sw) % step == 0) and not overlaps(taken, lx, L.weekLabelW) then
                nl = nl + 1
                local label = pooled(c.weekLabels, nl, function()
                    local fs = text(axis, "CRTFontSmall", 0, 0, L.weekLabelW)
                    fs:SetJustifyH("CENTER")
                    return fs
                end)
                label:ClearAllPoints()
                label:SetPoint("TOPLEFT", lx, 0)
                label:SetText(TEXT.week:format(w))
            end
        end
    end
    hideFrom(c.grid, ng)
    hideFrom(c.nightLines, nn)
    hideFrom(c.weekLabels, nl)
    paintExtras(c)
    local shadeW = before * c.nightW
    c.shade:SetShown(before > 0)
    c.startLabel:SetShown(before > 0)
    if before > 0 then
        c.shade:ClearAllPoints()
        c.shade:SetPoint("TOPLEFT", plotX(c), 0)
        c.shade:SetWidth(math.max(1, shadeW))
        c.startLabel:ClearAllPoints()
        c.startLabel:SetPoint("TOPLEFT", plotX(c), 0)
        c.startLabel:SetWidth(math.max(1, shadeW - L.textPad))
        local first = Prog.StartIndex(c.nights, { startWeek = sw, startNight = 1 }, eff)
        if start > first and c.nights and c.nights[start] then
            -- past the week's first night: its weekday too ("Mythic starts W4 Fri")
            c.startLabel:SetText(TEXT.startsAtNight:format(D.GroupLabel(c.groupKey), sw, Prog.DayName(c.nights[start].key)))
        else
            c.startLabel:SetText(TEXT.startsAt:format(D.GroupLabel(c.groupKey), sw))
        end
    end
end

-- The band behind every other row: a horizontal gradient of the theme's bandKey, bandAlpha on the left fading to
-- bandFade on the right (TextureBase:SetGradient with two ColorMixin colours); a plain tint where that fails.
-- A texture filled with the theme's key as a gradient (orientation "HORIZONTAL": from alpha at the left to fade at the
-- right; "VERTICAL": from fade at the bottom to alpha at the top), read now: a caller repaints it on a theme change.
function D.Gradient(t, orientation, key, alpha, fade)
    local r, g, b = UI.Color(key)
    t:SetColorTexture(1, 1, 1, 1)
    local first, second = alpha, fade
    if orientation == "VERTICAL" then
        first, second = fade, alpha -- the game's minColor is the bottom
    end
    local ok = CreateColor and pcall(t.SetGradient, t, orientation, CreateColor(r, g, b, first), CreateColor(r, g, b, second))
    if not ok then
        t:SetColorTexture(r, g, b, alpha)
    end
end

local function paintBand(t)
    D.Gradient(t, "HORIZONTAL", L.bandKey, L.bandAlpha, L.bandFade)
end

-- Every other row's band (rows 2, 4, ...), on the chart under its lines (a lower sublevel) and under the rows' frames.
local function paintBands(c, n, rowH)
    local nb = 0
    for i = 2, n, 2 do
        nb = nb + 1
        local band = pooled(c.bands, nb, function()
            return c.chartChild:CreateTexture(nil, "BACKGROUND", nil, -1)
        end)
        band:ClearAllPoints()
        band:SetPoint("TOPLEFT", 0, -L.chartPad - (i - 1) * rowH)
        band:SetSize(c.chartW, rowH)
        band.row = i
        paintBand(band)
    end
    hideFrom(c.bands, nb)
end

-- the bands follow a theme change, in every chart drawn (the tab's and the pop-out's)
local hosts = {}
if UI.OnTheme then
    UI:OnTheme(function()
        for _, c in ipairs(hosts) do
            for _, band in ipairs(c.bands or {}) do
                paintBand(band)
            end
        end
    end)
end

-- Diagonal lines L.hatchStep apart across col (a frame w x h, lines pooled in col.lines), each cut to the column (a
-- line x + y = t, y down from the top), in L.offKey at alpha (L.hatchAlpha by default). Returns how many. The
-- tab's off nights and the Recap's climb (SeasonStats/ProgressionRecap.lua) both hatch with it.
local function hatch(col, w, h, alpha)
    col.lines = col.lines or {}
    local nl = 0
    for t = L.hatchStep, w + h - 1, L.hatchStep do
        nl = nl + 1
        local line = pooled(col.lines, nl, function()
            local ln = col:CreateLine(nil, "ARTWORK")
            ln:SetThickness(1)
            UI.Tint(ln, "SetColorTexture", L.offKey, alpha or L.hatchAlpha)
            return ln
        end)
        local sy = math.min(h, t)
        local ex = math.min(w, t)
        line:SetStartPoint("TOPLEFT", col, t - sy, -sy)
        line:SetEndPoint("TOPLEFT", col, ex, -(t - ex))
    end
    hideFrom(col.lines, nl)
    return nl
end
D.Hatch = hatch

-- The off columns over the bars, h high: a fill and diagonal lines hatchStep apart (hatch).
local function paintMarks(c, h)
    local layer = c.marksLayer
    layer:SetSize(c.chartW, math.max(1, h))
    local nc = 0
    for _, run in ipairs(c.markRuns or {}) do
        nc = nc + 1
        local col = pooled(c.markCols, nc, function()
            local f = CreateFrame("Frame", nil, layer)
            f.fill = f:CreateTexture(nil, "BACKGROUND")
            f.fill:SetAllPoints()
            f.lines = {}
            f:EnableMouse(false) -- the row under it keeps its tooltip and highlight (rowTip names the night)
            return f
        end)
        col.run = run
        local x, w = nightX(c, run.from), (run.to - run.from + 1) * c.nightW
        col:ClearAllPoints()
        col:SetPoint("TOPLEFT", x, 0)
        col:SetSize(math.max(1, w), math.max(1, h))
        UI.Tint(col.fill, "SetColorTexture", L.offKey, L.offFillAlpha)
        col.hatched = hatch(col, w, h)
    end
    hideFrom(c.markCols, nc)
end

-- Paints the rows (Prog.Rows) with eff and the difficulty's plan gp (its start: Prog.StartIndex); returns the rows'
-- height with their room (D.ChartHeight).
local function paintChart(c, rows, eff, gp)
    c.total = c.nights and c.nights.total or eff.weeks * eff.perWeek
    measureNames(c, rows)
    c.nightW = plotW(c) / math.max(1, c.total)
    local rowH = rowHeight(c)
    c.rowH = rowH
    c.markRuns = markRuns(c.nights)
    paintAxis(c, eff, gp)
    paintBands(c, #rows, rowH)
    for i, r in ipairs(rows) do
        local row = pooled(c.rows, i, function()
            return buildRow(c, i)
        end)
        paintRow(c, row, r, -L.chartPad - (i - 1) * rowH, rowH)
    end
    for i = #rows + 1, #c.rows do
        c.rows[i].data = nil
        c.rows[i]:Hide()
    end
    c.contentH = D.ChartHeight(c, #rows)
    return c.contentH
end

-- The cards ------------------------------------------------------------------------------------------------------------

local function refreshCards(c, s, eff)
    local cards = c.cards
    if s.planned == 0 then
        cards.plan.value:SetText(TEXT.noPlan)
        cards.plan.label:SetText(Prog.CanEdit() and TEXT.noPlanLabel or TEXT.noPlanRaider)
        cards.plan.tip = nil
    else
        cards.plan.value:SetText(s.over > 0 and TEXT.over:format(nightsWord(s.over)) or TEXT.fits:format(s.planned, s.total))
        local label = TEXT.planCard:format(nightsWord(s.planned))
        if (s.offNights or 0) > 0 then
            label = label .. TEXT.sumSep .. TEXT.offLeftOut:format(nightsWord(s.offNights))
        end
        cards.plan.label:SetText(label)
        cards.plan.tip = { TEXT.planCard:format(nightsWord(s.planned)),
            TEXT.planTip2:format(s.planned, s.startWeek, eff.weeks, s.total, eff.perWeek) }
        if (s.offNights or 0) > 0 then
            cards.plan.tip[#cards.plan.tip + 1] = TEXT.offTip:format(nightsWord(s.offNights))
        end
        if (s.extra or 0) > 0 then
            cards.plan.tip[#cards.plan.tip + 1] = TEXT.extraTip:format(nightsWord(s.extra))
        end
    end
    cards.killed.value:SetText(TEXT.killedCard:format(s.killed, s.bosses))
    cards.killed.label:SetText(TEXT.killedLabel:format(nightsWord(s.nights), pullsWord(s.pulls)))
    local a, label = s.against, TEXT.againstLabel
    if perBoss() and s.perBoss then
        local value
        value, label = D.PerBossCard(s.perBoss)
        cards.against.value:SetText(value)
        cards.against.tip = { TEXT.againstLabel, TEXT.againstBossTip, TEXT.againstRaid }
    elseif perBoss() or not a then
        cards.against.value:SetText(TEXT.none)
        cards.against.tip = { TEXT.againstLabel, TEXT.againstNone }
    else
        cards.against.value:SetText(againstText(a.delta))
        cards.against.tip = { TEXT.againstLabel, TEXT.againstTip:format(a.name), TEXT.againstRaid }
    end
    cards.against.label:SetText(label)
end

-- The First kills table -------------------------------------------------------------------------------------------------

local function colWidth(t, col)
    return (col.w or math.max(1, t.innerW - col.x)) - 2 * L.cellPad
end

local function buildTableRow(t, i)
    local row = CreateFrame("Frame", nil, t.child)
    row.stripe = row:CreateTexture(nil, "BACKGROUND")
    row.stripe:SetAllPoints()
    UI.Tint(row.stripe, "SetColorTexture", "surface", 0.5)
    row.stripe:SetShown(i % 2 == 0)
    row.cells = {}
    for _, col in ipairs(L.tableCols) do
        row.cells[col.key] = text(row, "CRTFontSmall", col.x + L.cellPad, 0, colWidth(t, col))
    end
    return row
end

-- list: Prog.Table's entries (D.Paint makes them once, for the chart's colours too)
local function refreshTable(c, list)
    local t = c.table
    local h = tableRowHeight(c)
    c.tableRowH = h
    for i, entry in ipairs(list) do
        local row = pooled(t.rows, i, function()
            return buildTableRow(t, i)
        end)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -(i - 1) * h)
        row:SetSize(t.innerW, h)
        local cells = D.TableCells(entry, c.mode)
        for _, col in ipairs(L.tableCols) do
            local fs = row.cells[col.key]
            fs:ClearAllPoints()
            fs:SetPoint("LEFT", row, "LEFT", col.x + L.cellPad, 0)
            fs:SetWidth(colWidth(t, col)) -- the last column follows the table's width
            fs:SetText(cells[col.key] or "")
        end
        row.entry = entry
    end
    hideFrom(t.rows, #list)
    t.child:SetSize(t.innerW, math.max(1, #list * h))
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
D.Wheel = wheel

-- A scroll frame whose rows got shorter keeps its place only within them: never scrolled past the last row, so
-- the first row isn't left out of sight at the top.
local function clampScroll(scroll, contentH, viewH)
    local max = math.max(0, contentH - viewH)
    local now = scroll:GetVerticalScroll() or 0
    if now > max then
        scroll:SetVerticalScroll(max)
    end
end

-- Building, painting and placing ------------------------------------------------------------------------------------------

-- Builds the chart, the cards and the table in parent into c, width wide. name is the start of the scroll frames'
-- global names (one per host). The caller places them.
function D.Build(c, parent, name, width)
    c.rows = c.rows or {}
    if not c.probe then
        -- a hidden line of CRTFontSmall, read for the height of every row that holds text
        c.probe = text(parent, "CRTFontSmall", 0, 0)
        c.probe:SetText("Ag")
        c.probe:SetAlpha(0)
        c.probe:Hide() -- hidden too: something on the page can set its alpha back, and the "Ag" showed (Alex, 2026-12-19)
    end
    c.boxW = width
    c.axis = CreateFrame("Frame", nil, parent)
    c.chartBox = UI.ScrollBox(parent, name .. "Chart", width)
    c.innerPad = width - c.chartBox.innerW -- the box's edges and scroll bar, kept as the box grows
    c.chartW = c.chartBox.innerW
    local child = CreateFrame("Frame", nil, c.chartBox.scroll)
    child:SetSize(c.chartW, 1)
    c.chartBox.scroll:SetScrollChild(child)
    c.chartChild = child
    wheel(c.chartBox.scroll, function()
        return rowHeight(c)
    end)
    -- the off columns: a layer over the bars, under their numbers (L.marksLevel)
    c.marksLayer = CreateFrame("Frame", nil, child)
    c.marksLayer:SetPoint("TOPLEFT", 0, 0)
    c.marksLayer:SetFrameLevel(child:GetFrameLevel() + L.marksLevel)
    c.markCols, c.offLabels, c.extraMarks, c.bands = {}, {}, {}, {}
    hosts[#hosts + 1] = c
    c.shade = child:CreateTexture(nil, "BACKGROUND", nil, 0)
    UI.Tint(c.shade, "SetColorTexture", "border", L.shadeAlpha)
    c.startLabel = text(c.axis, "CRTFontSmall", 0, 0, 1)
    UI.Tint(c.startLabel, "SetTextColor", "muted")
    c.grid, c.nightLines, c.weekLabels = {}, {}, {}
    c.cardW = (width - (L.cards - 1) * L.cardGap) / L.cards
    c.cards = {}
    for _, key in ipairs({ "plan", "killed", "against" }) do
        c.cards[key] = UI.StatCard(parent, "", c.cardW, L.cardH, nil, L.cardPad)
    end
    local t = { head = {}, rows = {} }
    c.table = t
    for _, col in ipairs(L.tableCols) do
        local fs = text(parent, "CRTFontSmall", 0, 0)
        fs:SetText(UI.HeadingText(TEXT.table[col.key]))
        t.head[col.key] = fs
    end
    t.box = UI.ScrollBox(parent, name .. "Kills", width)
    t.innerW = t.box.innerW
    t.child = CreateFrame("Frame", nil, t.box.scroll)
    t.child:SetSize(t.innerW, 1)
    t.box.scroll:SetScrollChild(t.child)
    wheel(t.box.scroll, function()
        return tableRowHeight(c)
    end)
    return c
end

-- A new width for the chart box, the cards and the table (a window sized by its grip). Paint again after.
function D.SetWidth(c, width)
    c.boxW = width
    c.chartW = math.max(plotX(c) + 1, width - c.innerPad)
    c.chartBox.innerW = c.chartW
    c.table.innerW = math.max(1, width - c.innerPad)
    c.table.box.innerW = c.table.innerW
    c.cardW = (width - (L.cards - 1) * L.cardGap) / L.cards
    for _, card in pairs(c.cards) do
        card:SetWidth(c.cardW)
        card.value:SetWidth(c.cardW - 2 * L.cardPad)
        card.label:SetWidth(c.cardW - 2 * L.cardPad)
    end
end

-- Paints the chart, the cards and the table from d: { rows, eff, slots, gp, group, axis, bars } (axis: Prog.Axis, the
-- nights on the chart; bars: "both", "plan" or "actual"). The First kills table's entries (Prog.Table) are made once,
-- for the table and for Colour by plan's bar colours (D.PlanKey), both in Against plan's mode. Returns the chart rows'
-- height (D.ChartHeight).
function D.Paint(c, d)
    c.eff, c.slots, c.data, c.gp, c.groupKey, c.nights = d.eff, d.slots, d.rows, d.gp, d.group, d.axis
    c.bars = d.bars or "both"
    c.mode = Prog.AgainstMode()
    c.colourByPlan = Prog.ColourByPlan()
    c.entries = Prog.Table(d.rows, d.eff, d.slots, d.axis)
    local chartH = paintChart(c, d.rows, d.eff, d.gp)
    c.totals = Prog.Summary(d.rows, d.eff, d.group, d.axis)
    refreshCards(c, c.totals, d.eff)
    refreshTable(c, c.entries)
    if c.colourCheck then
        c.colourCheck:SetChecked(c.colourByPlan)
    end
    return chartH
end

-- Colour by plan's switch for a host's control row (the tab's Chart sub-tab row, the pop-out's top row): the theme's
-- check box with its label and a (?) after it, kept in c.colourCheck (D.Paint ticks it from the saved value). A click
-- saves the other value; Prog:SetColourByPlan redraws the tab and the pop-out.
function D.ColourCheck(c, parent)
    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetSize(L.checkSize, L.checkSize)
    check.label = text(parent, "CRTFontSmall", 0, 0)
    check.label:SetText(TEXT.colour)
    check.label:ClearAllPoints()
    check.label:SetPoint("LEFT", check, "RIGHT", L.checkGap, 0)
    check:SetScript("OnClick", function(self)
        Prog:SetColourByPlan(not Prog.ColourByPlan())
        self:SetChecked(Prog.ColourByPlan())
    end)
    check:SetChecked(Prog.ColourByPlan())
    -- the theme's check box look (the page's own skinning catches it too; it skins a box once)
    if UI.SkinCheckButton then
        UI:SkinCheckButton(check)
    end
    check.help = UI.HelpRight(check.label, TEXT.colour, TEXT.colourHelp)
    c.colourCheck = check
    return check
end

-- The switch's width: the box, its label and its (?).
function D.ColourCheckWidth(check)
    return L.checkSize + L.checkGap + math.ceil(check.label:GetStringWidth() or 0) + (UI.HELP_GAP or 4) + (UI.HELP_SIZE or 20)
end

-- Places the switch at x, centred on a row rowH high at y, or hides it (on false).
function D.PlaceColourCheck(check, x, y, rowH, on)
    for _, part in ipairs({ check, check.label, check.help }) do
        part:SetShown(on)
    end
    if on then
        check:ClearAllPoints()
        check:SetPoint("TOPLEFT", x, y - (rowH - L.checkSize) / 2)
    end
end

local function at(region, x, y)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", x, y)
end

-- Shows or hides the chart (its week labels and box).
function D.ShowChart(c, on)
    c.axis:SetShown(on)
    c.chartBox:SetShown(on)
end

-- Shows or hides the cards and the table.
function D.ShowKills(c, on)
    for _, card in pairs(c.cards) do
        card:SetShown(on)
    end
    for _, fs in pairs(c.table.head) do
        fs:SetShown(on)
    end
    c.table.box:SetShown(on)
end

-- The week labels at x, y and the chart box under them, boxH high (its rows scroll in it when they don't fit). The
-- week and night lines, the shade and the off columns run the box's whole height.
function D.PlaceChart(c, x, y, boxH)
    local axisH = D.AxisHeight(c)
    c.axis:SetSize(c.boxW, axisH)
    at(c.axis, x + UI.SCROLL_BOX_PAD, y)
    at(c.chartBox, x, y - axisH)
    c.chartBox:SetSize(c.boxW, boxH)
    c.chartBoxH = boxH
    local viewH = boxH - 2 * UI.SCROLL_BOX_PAD
    local contentH = c.contentH or 1
    local lineH = math.max(contentH, viewH)
    c.chartChild:SetSize(c.chartW, math.max(1, lineH))
    for _, list in ipairs({ c.grid, c.nightLines }) do
        for _, line in ipairs(list) do
            line:SetHeight(lineH)
        end
    end
    c.shade:SetHeight(lineH)
    paintMarks(c, lineH)
    clampScroll(c.chartBox.scroll, contentH, viewH)
    return y - axisH - boxH
end

-- The three cards side by side from x, top; returns the y under them.
function D.PlaceCards(c, x, top)
    for i, key in ipairs({ "plan", "killed", "against" }) do
        at(c.cards[key], x + (i - 1) * (c.cardW + L.cardGap), top)
    end
    return top - L.cardH - L.gap
end

-- The table's headings at x, top and its box under them down to bottom (at least a row high); returns the box's top.
function D.PlaceTable(c, x, top, bottom)
    local t = c.table
    for _, col in ipairs(L.tableCols) do
        at(t.head[col.key], x + UI.SCROLL_BOX_PAD + col.x + L.cellPad, top)
    end
    local y = top - textH(c) - L.gap
    at(t.box, x, y)
    local boxH = math.max(tableRowHeight(c) + 2 * UI.SCROLL_BOX_PAD, y - bottom)
    t.box:SetSize(c.boxW, boxH)
    clampScroll(t.box.scroll, (#(c.data or {})) * tableRowHeight(c), boxH - 2 * UI.SCROLL_BOX_PAD)
    c.tableTop = y
    return y
end

-- The height the cards and a table of minRows rows take, with their gaps.
function D.KillsMinHeight(c, minRows)
    return L.cardH + L.gap + textH(c) + L.gap + minRows * tableRowHeight(c) + 2 * UI.SCROLL_BOX_PAD
end
