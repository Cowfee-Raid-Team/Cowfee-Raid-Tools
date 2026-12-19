local ADDON, CRT = ...

-- Season Stats > Progression > Recap (the third sub-tab, SeasonStats/ProgressionPage.lua): the team's progression as a
-- few cards to flip through, made to be screenshotted and shared. It shows the tab's Season, Difficulty, Team and the
-- plan in use (your own or the one received), so a raider sees the team's recap with the kills, off nights and raid
-- days the plan carries. Everything comes from what the tab draws (P.Compute: Prog.Rows, Prog.Axis, Prog.Summary,
-- Prog.KillOrder, Prog.Table), never a second calculation. The cards, in order (R.Data's cards list; one skipped when
-- it has nothing to show):
--   open    the team, season and difficulty; "7 of 10" bosses down (no kills: "10" bosses to go); the first and the
--           latest kill with their dates; the boss in progress (the one pulled last) with its pulls and the furthest
--           phase CRT recorded for it (its counters' nights; no boss health is recorded, so none is shown)
--   grind   the pulls (to each first kill, plus so far on the bosses in progress) across the raid nights the
--           staircase covers; the average pulls to a kill and the most pulls in one night (progression pulls only)
--   wall    the killed boss with the most pulls to its kill, and the one with the fewest (one kill: the wall only)
--   climb   the staircase in a clean large form: a bar per boss in kill order, then the bosses in progress, each
--           theme-coloured with its pulls inside, over a light axis with week lines and no labels
--   plan    against the plan, in raid nights, in the tab's Against plan setting (Prog.AgainstMode): Per boss, the
--           nights the killed bosses ran over their own plans and the boss furthest under its own; Whole plan, nights
--           ahead or behind (Prog.RaidDelta) and the boss furthest ahead. Both name the biggest time sink and the
--           plan's length; only with Show the plan on and a boss with a plan killed
-- Two switches on the sub-tab row, saved per player in CRTDB.seasonStats (defaults in CRT_Core/Core.lua):
--   recapLeaveOff  Leave out off nights (on): off nights are left out of the climb's columns (the bars
--                  close the gap) and of the grind's night count. Off, the count includes them ("including 3 off
--                  nights") and the climb shows them striped.
--   recapShowPlan  Show the plan (on): the plan card.
-- One card shows at a time over the sub-tab's area, with Previous and Next and a dot per card under it; the mouse
-- wheel over it and the Left and Right arrow keys while it shows flip too. The flipping stops at the first and the
-- last card (the arrow there greyed). The keys are taken only out of combat and while no edit box has the keyboard;
-- every other key goes on to the game (Frame:EnableKeyboard, Frame:SetPropagateKeyboardInput, which may not be called
-- in combat since 10.1.5, and GetCurrentKeyBoardFocus; warcraft.wiki.gg, read 2026-12-18).
-- Text sizes are the page's text size (CRTFontSmall) times the named multipliers in L.size; a card whose text doesn't
-- fit steps every size down together (L.scaleStep, to L.minScale) until it does, never under CRT.FONT_FLOOR. It is laid
-- out again on UI:OnFonts (the tab's refresh). Colours are theme keys (CRT_Dev/StyleGuide.md): each card's background a
-- gradient of a key from CARD_TINTS by its place (cycled), the climb's bars from BAR_KEYS by kill order (cycled),
-- repainted on UI:OnTheme. Wording in TEXT, layout numbers in L. r.blocks keeps where each part of the card shown was
-- placed, for the harness (CRT_Dev/Tests/run_season_progress_recap.js).

local Prog = CRT.SeasonProgress
local D = CRT.SeasonProgressChart
local UI = CRT.UI
local R = {}
CRT.SeasonProgressRecap = R

local L = {
    pad = 22, gap = 8, colGap = 24, -- inside a card: its margins, between blocks, between two columns
    lineH = 1.2, -- a line of text this many times its size high, at least
    -- the text sizes, times the page's text size
    size = { kicker = 1.0, big = 2.6, label = 1.3, line = 1.0, stat = 1.6, small = 1.0, footer = 0.95 },
    minScale = 0.5, scaleStep = 0.05, -- a card that doesn't fit steps its sizes down by scaleStep, to minScale
    stripH = 3, fade = 0.35, -- the accent strip along a card's top; its background fades to this share at the bottom
    navGap = 8, navPad = 8, dotSize = 8, dotHit = 16, -- the row under the card: buttons a line and navPad high
    checkSize = 26, checkGap = 2, switchGap = 16, -- the switches on the sub-tab row
    -- the climb: names up to nameShare of the card's width, nameGap before the bars; a bar its text's height and
    -- barPad, rowGap between rows; numbers textInset inside a bar or textPad beside it
    nameShare = 0.3, nameGap = 12, barPad = 6, rowGap = 4, textInset = 4, textPad = 4,
    barAlpha = 0.9, progressAlpha = 0.55, -- a killed boss's bar, and one still in progress
    baseAlpha = 0.6, weekLineAlpha = 0.3, offFillAlpha = 0.14, hatchAlpha = 0.5,
    pillPadX = 10, pillPadY = 4, pillAlpha = 0.25, -- the plan card's pill
}
R.L = L

-- Each card's background by its place among the cards shown (cycled): a theme key and its alpha at the top, fading
-- to L.fade of it at the bottom. Text reads on each in every theme (the theme's text and heading keys).
R.CARD_TINTS = {
    { key = "selected", alpha = 0.55 },
    { key = "titleTop", alpha = 0.95 },
    { key = "border", alpha = 0.6 },
    { key = "surface", alpha = 0.95 },
    { key = "accent", alpha = 0.16 },
}
-- The climb's bars, one key per boss in kill order (cycled); their numbers in the theme's outline colour.
R.BAR_KEYS = { "accent", "good", "warn", "heading", "personal", "label" }

-- Some keys below format two or more values (%s, %d) in a fixed order: a translation keeps that order (see Locale.lua).
local TEXT = CRT.Locale("SeasonStats.ProgressionRecap", {
    kicker = "%s · %s · %s", -- team, season, difficulty
    killedOf = "%d of %d", down = "bosses down", toGo = "bosses to go", toGoOne = "boss to go",
    span = "From %s on %s to %s on %s.", spanOne = "%s down on %s.",
    nextBoss = "%s is next: %s in", nextPhase = ", furthest phase %s", stop = ".",
    grind = "The grind", pull = "pull", pulls = "pulls",
    across = "across %s", leftOut = " · holidays left out", including = " · including %s",
    offNight = "%d off night", offNights = "%d off nights", raidNight = "%d raid night", raidNights = "%d raid nights",
    average = "Pulls to a kill, on average", most = "Most pulls in one night", mostOn = "%d on %s", none = "-",
    wallTitle = "The wall and the warm-up", wall = "The wall", warm = "The warm-up", wallLine = "%s · %s",
    killedOn = "Killed %s", killed = "Killed",
    climb = "The climb",
    plan = "Against the plan", ahead = "ahead of the plan", behind = "behind the plan", onPlan = "On plan",
    overBoss = "over the plan, boss by boss", fastest = "Fastest against plan: %s, %s under",
    aheadOn = "Ahead on %s: killed %s early", took = "Biggest time sink: %s took %s; the plan had %d", pill = "Plan: %s to %s",
    brand = "Cowfee Raid Tools", page = "%d / %d",
    prev = "<", next = ">", prevTip = "Previous card", nextTip = "Next card", dotTip = "Card %d of %d",
    flipTip = "The mouse wheel and the Left and Right arrow keys flip the cards too.",
    leaveOff = "Leave out off nights", showPlan = "Show the plan",
    leaveOffHelp = "On, off nights are left out of the night count and the climb, so the bars close the gap. Off, the count includes them and the climb shows them striped.",
})
R.TEXT = TEXT

-- Settings -------------------------------------------------------------------------------------------------------------

local SETTINGS = { leaveOff = "recapLeaveOff", showPlan = "recapShowPlan" }

-- A switch's saved value (both on by default: a value saved before there was a default reads as on).
function R.Setting(name)
    local s = CRT.db and CRT.db.seasonStats
    return not (type(s) == "table" and s[SETTINGS[name]] == false)
end

function R.SetSetting(name, on)
    local s = CRT.db.seasonStats
    if type(s) ~= "table" then
        s = {}
        CRT.db.seasonStats = s
    end
    s[SETTINGS[name]] = on and true or false
end

-- Words ----------------------------------------------------------------------------------------------------------------

local function count(n, one, many)
    return (n == 1 and one or many):format(n)
end

local function raidNights(n)
    return count(n, TEXT.raidNight, TEXT.raidNights)
end

local function day(t)
    return Prog.ShortDate(t)
end

-- 2 -> "2", 1.5 -> "1.5"
local function phaseText(ph)
    return ph == math.floor(ph) and tostring(math.floor(ph)) or tostring(ph)
end

-- The data ---------------------------------------------------------------------------------------------------------------

-- The furthest phase recorded on any night of a boss's counters, or nil.
local function furthestPhase(c)
    local best
    for _, night in pairs(type(c) == "table" and type(c.nights) == "table" and c.nights or {}) do
        local ph = type(night) == "table" and night.phase
        if type(ph) == "number" and (not best or ph > best) then
            best = ph
        end
    end
    return best
end

-- The most pulls on one night, progression only (each boss's nights up to its first kill's): { pulls, key } or nil.
-- Two cut-offs on purpose: the kill's night is Prog.KillNight's (02:00, the axis's rule for an extra night), while the
-- counters' night keys are Season Stats' own (06:00, Stats.NIGHT_SHIFT). A kill between 02:00 and 06:00 is filed under
-- the night before in the counters, so its pulls still count, up to and including that night.
local function mostNight(rows)
    local per = {}
    for _, row in ipairs(rows) do
        local c, a = row.counters, row.actual
        local killKey = a and a.killed and a.killAt and Prog.KillNight(a.killAt) or nil
        for key, night in pairs(type(c) == "table" and type(c.nights) == "table" and c.nights or {}) do
            if type(key) == "string" and (not killKey or key <= killKey) then
                per[key] = (per[key] or 0) + (type(night) == "table" and tonumber(night.pulls) or 0)
            end
        end
    end
    local best
    for key, n in pairs(per) do
        if n > 0 and (not best or n > best.pulls or (n == best.pulls and key < best.key)) then
            best = { pulls = n, key = key }
        end
    end
    return best
end

-- The climb's columns: the axis's nights from the first bar's start to the last bar's end, those left out dropped
-- when leaveOff. Fills climb.cols (axis indices), each bar's col1 and col2 and its parts of them (part1, part2: 0 to 1,
-- from the run's fromPart and toPart when its first or last night is a column, Prog.SplitShared), weeks (the columns a new week starts on),
-- marks (runs of off columns, { kind = "off", from, to }, only when they show) and the nights the bars cover:
-- nights (counted) and off (left out of the counts).
local function columns(climb, axis, leaveOff)
    local first, last
    local covered = {}
    for _, b in ipairs(climb.rows) do
        first, last = math.min(first or b.from, b.from), math.max(last or b.to, b.to)
        for i = b.from, b.to do
            covered[i] = true
        end
    end
    climb.cols, climb.weeks, climb.marks, climb.nights, climb.off = {}, {}, {}, 0, 0
    if not first then
        return climb
    end
    for i in pairs(covered) do
        if axis[i].skip then
            climb.off = climb.off + 1
        else
            climb.nights = climb.nights + 1
        end
    end
    local colOf = {}
    for i = first, last do
        if not (leaveOff and axis[i].skip) then
            climb.cols[#climb.cols + 1] = i
            colOf[i] = #climb.cols
        end
    end
    for _, b in ipairs(climb.rows) do
        for i = b.from, b.to do
            if colOf[i] then
                b.col1 = b.col1 or colOf[i]
                b.col2 = colOf[i]
            end
        end
        -- a bar over left-out nights only (a boss in progress since an off night): one column, the next one kept
        if not b.col1 then
            for i = b.to + 1, last do
                if colOf[i] then
                    b.col1 = colOf[i]
                    break
                end
            end
            b.col1 = b.col1 or #climb.cols
            b.col2 = b.col1
        end
        b.part1 = colOf[b.from] == b.col1 and b.fromPart or 0
        b.part2 = colOf[b.to] == b.col2 and b.toPart or 1
    end
    for j = 2, #climb.cols do
        if axis[climb.cols[j]].week ~= axis[climb.cols[j - 1]].week then
            climb.weeks[#climb.weeks + 1] = j
        end
    end
    for j, i in ipairs(leaveOff and {} or climb.cols) do
        local n = axis[i]
        local kind = n.skip and n.off and "off" or nil
        local m = climb.marks[#climb.marks]
        if kind and m and m.kind == kind and m.to == j - 1 then
            m.to = j
        elseif kind then
            climb.marks[#climb.marks + 1] = { kind = kind, from = j, to = j }
        end
    end
    return climb
end

-- The staircase's bars in kill order, then the bosses in progress: { name, text (the bar's number), killed, from, to
-- (axis indices), fromPart and toPart (its parts of a shared first and last night), key (its colour) }.
local function climbOf(rows, order, axis, leaveOff)
    local byID = {}
    for _, row in ipairs(rows) do
        byID[row.encounterID] = row
    end
    local climb = { rows = {} }
    local total = axis and axis.total or 0
    for _, k in ipairs(order) do
        local row = byID[k.encounterID]
        local a = row and row.actual
        local run = a and a.runs and a.runs[1]
        if run and total > 0 then
            local from = math.max(1, math.min(total, run.from))
            local b = { name = row.name, text = D.ActualText(a), killed = a.killed, from = from,
                to = math.max(from, math.min(total, run.to)) }
            b.fromPart = b.from == run.from and run.fromPart or 0
            b.toPart = b.to == run.to and run.toPart or 1
            b.key = R.BAR_KEYS[(#climb.rows % #R.BAR_KEYS) + 1]
            climb.rows[#climb.rows + 1] = b
        end
    end
    return columns(climb, axis, leaveOff)
end

-- Against the plan, in the Against plan setting's mode (Prog.AgainstMode): { mode, delta (Whole plan: the latest kill
-- against its plan, Prog.Summary), over (Per boss: the killed bosses' overruns of their own planned nights, summed,
-- Prog.Summary's perBoss), best ({ name, delta }: Whole plan, the boss furthest ahead of the plan, its kill's night
-- against its planned last night; Per boss, the killed boss furthest under its own planned nights; delta > 0, the first
-- in boss order on a tie), sink ({ name, nights, planned }: the killed boss whose own raid nights ran furthest over its
-- planned nights, a positive overrun only; the first in boss order on a tie), planned (the plan's raid nights), last
-- (the last boss with a plan) }, or nil with no plan or no boss with a plan killed. The time sink is the boss's own
-- nights, not its place against the plan, so a boss late only because the ones before it ran long is never named.
local function planOf(d, s, mode)
    local whole = mode == Prog.AGAINST_PLAN
    if not (d.plan and s.planned > 0 and (whole and s.against or not whole and s.perBoss)) then
        return nil
    end
    local plannedNights, last = {}, nil
    for _, row in ipairs(d.rows) do
        if row.plan then
            plannedNights[row.encounterID] = row.plan.nights
            last = row.name
        end
    end
    local best, sink, most = nil, nil, 0
    for _, e in ipairs(Prog.Table(d.rows, d.eff, d.slots, d.axis)) do
        local delta = e.delta
        if not whole then
            delta = e.status == "killed" and e.own and e.own.delta or nil
        end
        if delta and delta > 0 and (not best or delta > best.delta) then
            best = { name = e.name, delta = delta }
        end
        local planned = plannedNights[e.encounterID]
        local over = e.status == "killed" and planned and e.nights and e.nights - planned or 0
        if over > most then
            sink, most = { name = e.name, nights = e.nights, planned = planned }, over
        end
    end
    return { mode = whole and Prog.AGAINST_PLAN or Prog.AGAINST_BOSS, delta = whole and s.against.delta or nil,
        over = not whole and s.perBoss.over or nil, best = best, sink = sink, planned = s.planned, last = last }
end

-- Everything the cards show, from what the tab draws (d: P.Compute) and o = { leaveOff, showPlan, against (Against
-- plan's mode, Prog.AgainstMode when nil), labels = { season, group, team } }: { labels, killed, bosses, first, latest (dated kills: Prog.KillOrder entries), next ({ name, pulls,
-- phase }: the boss in progress pulled last), grind ({ pulls, nights, off, leaveOff, average, most }), wall, warm,
-- climb, plan, cards (the card keys shown, in order) }.
function R.Data(d, o)
    o = o or {}
    local leaveOff = o.leaveOff ~= false
    local rows, axis = d.rows, d.axis
    local s = Prog.Summary(rows, d.eff, d.group, axis)
    local order = Prog.KillOrder(rows)
    local data = { labels = o.labels or {}, killed = s.killed, bosses = s.bosses, leaveOff = leaveOff }
    local byID = {}
    for _, row in ipairs(rows) do
        byID[row.encounterID] = row
    end
    local dated, withPulls, sum = {}, {}, 0
    local nextRow, nextLast
    for _, k in ipairs(order) do
        if k.status == "killed" then
            if k.killAt then
                dated[#dated + 1] = k
            end
            if k.pulls then
                withPulls[#withPulls + 1] = k
                sum = sum + k.pulls
            end
        elseif k.status == "progress" then
            local c = byID[k.encounterID].counters
            local last = type(c) == "table" and tonumber(c.last) or 0
            if not nextRow or last > nextLast then
                nextRow, nextLast = k, last
            end
        end
    end
    data.first, data.latest = dated[1], dated[#dated]
    if nextRow then
        data.next = { name = nextRow.name, pulls = nextRow.pulls or 0, phase = furthestPhase(byID[nextRow.encounterID].counters) }
    end
    data.climb = climbOf(rows, order, axis, leaveOff)
    local c = data.climb
    -- the raid nights are Prog.Summary's (the staircase's counted nights); the climb adds the off nights
    -- among its bars only when they are shown
    data.grind = { pulls = s.pulls, off = c.off, leaveOff = leaveOff, nights = s.nights + (leaveOff and 0 or c.off),
        average = #withPulls > 0 and math.floor(sum / #withPulls + 0.5) or nil, most = mostNight(rows) }
    for _, k in ipairs(withPulls) do
        if not data.wall or k.pulls > data.wall.pulls then
            data.wall = k
        end
    end
    for _, k in ipairs(withPulls) do
        if k ~= data.wall and (not data.warm or k.pulls < data.warm.pulls) then
            data.warm = k
        end
    end
    data.plan = o.showPlan ~= false and planOf(d, s, o.against or Prog.AgainstMode()) or nil
    local cards = { "open" }
    if #c.rows > 0 then
        cards[#cards + 1] = "grind"
    end
    if data.wall then
        cards[#cards + 1] = "wall"
    end
    if #c.rows > 0 then
        cards[#cards + 1] = "climb"
    end
    if data.plan then
        cards[#cards + 1] = "plan"
    end
    data.cards = cards
    return data
end

-- What a card says: { kicker, big, label, labelKey, lines, stats ({ value, label } pairs side by side), columns
-- ({ title, name, lines } side by side), pill, climb }.
local CONTENT = {}

function CONTENT.open(data)
    local l = data.labels
    local out = { kicker = TEXT.kicker:format(tostring(l.team or ""), tostring(l.season or ""), tostring(l.group or "")), lines = {} }
    if data.killed > 0 then
        out.big, out.label = TEXT.killedOf:format(data.killed, data.bosses), TEXT.down
    else
        local left = data.bosses
        out.big, out.label = tostring(left), left == 1 and TEXT.toGoOne or TEXT.toGo
    end
    local f, z = data.first, data.latest
    if f and z and f ~= z then
        out.lines[#out.lines + 1] = TEXT.span:format(f.name, day(f.killAt), z.name, day(z.killAt))
    elseif f then
        out.lines[#out.lines + 1] = TEXT.spanOne:format(f.name, day(f.killAt))
    end
    local n = data.next
    if n then
        local s = TEXT.nextBoss:format(n.name, D.PullsWord(n.pulls))
        if n.phase then
            s = s .. TEXT.nextPhase:format(phaseText(n.phase))
        end
        out.lines[#out.lines + 1] = s .. TEXT.stop
    end
    return out
end

function CONTENT.grind(data)
    local g = data.grind
    local suffix = ""
    if g.off > 0 then
        suffix = g.leaveOff and TEXT.leftOut or TEXT.including:format(count(g.off, TEXT.offNight, TEXT.offNights))
    end
    local most = g.most and TEXT.mostOn:format(g.most.pulls, day(Prog.KeyTime(g.most.key))) or TEXT.none
    return { kicker = TEXT.grind, big = tostring(g.pulls), label = g.pulls == 1 and TEXT.pull or TEXT.pulls,
        lines = { TEXT.across:format(raidNights(g.nights)) .. suffix },
        stats = { { value = g.average and tostring(g.average) or TEXT.none, label = TEXT.average }, { value = most, label = TEXT.most } } }
end

local function bossColumn(title, k)
    return { title = title, name = k.name, lines = { TEXT.wallLine:format(D.PullsWord(k.pulls), raidNights(k.nights or 0)),
        k.killAt and TEXT.killedOn:format(day(k.killAt)) or TEXT.killed } }
end

function CONTENT.wall(data)
    local cols = { bossColumn(TEXT.wall, data.wall) }
    if data.warm then
        cols[2] = bossColumn(TEXT.warm, data.warm)
    end
    return { kicker = TEXT.wallTitle, columns = cols }
end

function CONTENT.climb(data)
    return { kicker = TEXT.climb, climb = data.climb }
end

function CONTENT.plan(data)
    local p = data.plan
    local out = { kicker = TEXT.plan, lines = {} }
    if p.mode == Prog.AGAINST_BOSS then
        -- Per boss: the overruns of each boss's own plan, summed
        if p.over > 0 then
            out.big, out.label, out.labelKey = D.NightsWord(p.over), TEXT.overBoss, "warn"
        else
            out.big = TEXT.onPlan
        end
    elseif p.delta > 0 then
        out.big, out.label, out.labelKey = D.NightsWord(p.delta), TEXT.ahead, "good"
    elseif p.delta < 0 then
        out.big, out.label, out.labelKey = D.NightsWord(-p.delta), TEXT.behind, "warn"
    else
        out.big = TEXT.onPlan
    end
    if p.best then
        local line = p.mode == Prog.AGAINST_BOSS and TEXT.fastest or TEXT.aheadOn
        out.lines[#out.lines + 1] = line:format(p.best.name, D.NightsWord(p.best.delta))
    end
    if p.sink then
        out.lines[#out.lines + 1] = TEXT.took:format(p.sink.name, raidNights(p.sink.nights), p.sink.planned)
    end
    out.pill = TEXT.pill:format(raidNights(p.planned), tostring(p.last or ""))
    return out
end

-- A card's content by its key (R.Data's cards).
function R.Content(data, key)
    local make = CONTENT[key]
    return make and make(data) or nil
end

-- Drawing ----------------------------------------------------------------------------------------------------------------

local text, pooled, hideFrom = D.Text, D.Pooled, D.HideFrom
local showTip, hideTip = D.ShowTip, D.HideTip

-- The page's text face and size (CRTFontSmall).
local function pageFont()
    local o = _G.CRTFontSmall
    if o and o.GetFont then
        return o:GetFont()
    end
    return nil
end

-- Sets fs to the page's text size times mult and scale (never under CRT.FONT_FLOOR); fs.size keeps it.
local function sized(fs, mult, scale)
    local path, size, flags = pageFont()
    local px = math.max(CRT.FONT_FLOOR or 10, math.floor((size or 12) * mult * scale + 0.5))
    if path then
        fs:SetFont(path, px, flags or "")
    end
    fs.size = px
    return px
end

-- A line's height at fs's size (its own height when wrapped is more).
local function heightOf(fs)
    return math.max(math.ceil(tonumber(fs:GetStringHeight()) or 0), math.ceil((fs.size or 12) * L.lineH))
end

-- The card's background: a gradient of its tint from the top down (D.Gradient), read now.
local function paintBack(r)
    local tint = r.tint or R.CARD_TINTS[1]
    D.Gradient(r.back, "VERTICAL", tint.key, tint.alpha, tint.alpha * L.fade)
end

local hosts = {}
if UI.OnTheme then
    UI:OnTheme(function()
        for _, r in ipairs(hosts) do
            paintBack(r)
        end
    end)
end

-- A font string of the card, at mult times the page's size and scale, in the theme's key, w wide at x, y; placed
-- as a block (r.blocks) and returns its bottom.
local function put(r, fs, value, mult, key, x, y, w, scale, wrap)
    sized(fs, mult, scale)
    fs:SetWidth(math.max(1, w))
    fs:SetWordWrap(wrap and true or false)
    fs:SetText(value)
    UI.Tint(fs, "SetTextColor", key)
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", x, y)
    fs:Show()
    local h = heightOf(fs)
    r.blocks[#r.blocks + 1] = { part = fs, x = x, w = w, top = y, bottom = y - h }
    return y - h
end

-- The card's font strings, made once each and pooled by name.
local function fsOf(r, name)
    local fs = r.texts[name]
    if not fs then
        fs = text(r.card, "CRTFontSmall", 0, 0)
        r.texts[name] = fs
    end
    r.used[name] = true
    return fs
end

-- A pair of columns side by side (stats or bosses) from y: each column's parts one under the other; returns the
-- lower bottom.
local function sideBySide(r, list, x, y, w, scale, each)
    local colW = (w - L.colGap) / 2
    local bottom = y
    for i, item in ipairs(list) do
        bottom = math.min(bottom, each(item, i, x + (i - 1) * (colW + L.colGap), colW))
    end
    return bottom
end

-- The climb ----------------------------------------------------------------------------------------------------------------

local function climbRowH(r, scale)
    local probe = fsOf(r, "climbProbe")
    sized(probe, L.size.line, scale)
    probe:SetText("")
    probe:Hide()
    return math.ceil(probe.size * L.lineH) + L.barPad
end

-- The rows' height the climb wants at scale.
local function climbNeeds(r, climb, scale)
    return #climb.rows * (climbRowH(r, scale) + L.rowGap)
end

-- A bar's number: centred inside when it fits, else just right of the bar (left of it near the edge).
local function barNumber(p, fs, bar, x, w, y, h, right)
    fs:ClearAllPoints()
    local tw = fs:GetStringWidth() or 0
    if tw <= w - 2 * L.textInset then
        fs:SetPoint("CENTER", bar, "CENTER", 0, 0)
        UI.Tint(fs, "SetTextColor", "outline")
        fs.inside = true
        return
    end
    local tx = x + w + L.textPad
    if tx + tw > right then
        tx = math.max(0, x - L.textPad - tw)
    end
    fs:SetPoint("LEFT", p, "TOPLEFT", tx, y - h / 2)
    UI.Tint(fs, "SetTextColor", "text")
    fs.inside = false
end

-- The off columns under the bars (only when they show): a fill, hatched (D.Hatch).
local function paintMarks(p, climb, x0, colW, h)
    for i, m in ipairs(climb.marks) do
        local col = pooled(p.marks, i, function()
            local f = CreateFrame("Frame", nil, p.marksLayer)
            f.fill = f:CreateTexture(nil, "BACKGROUND")
            f.fill:SetAllPoints()
            f:EnableMouse(false)
            return f
        end)
        local w = (m.to - m.from + 1) * colW
        col:ClearAllPoints()
        col:SetPoint("TOPLEFT", x0 + (m.from - 1) * colW, 0)
        col:SetSize(math.max(1, w), math.max(1, h))
        col.mark = m
        UI.Tint(col.fill, "SetColorTexture", "warn", L.offFillAlpha)
        col.hatched = D.Hatch(col, w, h, L.hatchAlpha)
    end
    hideFrom(p.marks, #climb.marks)
end

-- Draws the climb in the frame p (w x h): names on the left, a bar per row over the columns, the week lines, the
-- baseline and the marks.
local function paintClimb(r, climb, x, y, w, h, scale)
    local p = r.climb
    p:ClearAllPoints()
    p:SetPoint("TOPLEFT", x, y)
    p:SetSize(math.max(1, w), math.max(1, h))
    p:Show()
    local n = #climb.rows
    local rowH = math.min(climbRowH(r, scale) + L.rowGap, h / math.max(1, n))
    local barH = math.max(1, rowH - L.rowGap)
    local nameW = 0
    for i, b in ipairs(climb.rows) do
        local fs = pooled(p.names, i, function()
            return text(p, "CRTFontSmall", 0, 0)
        end)
        sized(fs, L.size.line, scale)
        fs:SetWordWrap(false)
        fs:SetText(b.name)
        nameW = math.max(nameW, math.ceil(fs:GetStringWidth() or 0))
    end
    hideFrom(p.names, n)
    nameW = math.min(math.floor(w * L.nameShare), nameW + L.nameGap)
    local x0 = nameW
    local colW = (w - x0) / math.max(1, #climb.cols)
    p.nameW, p.colW, p.rowH = nameW, colW, rowH
    local rowsH = n * rowH
    paintMarks(p, climb, x0, colW, rowsH)
    for i, b in ipairs(climb.rows) do
        local by = -(i - 1) * rowH
        local fs = p.names[i]
        fs:SetWidth(math.max(1, nameW - L.nameGap))
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", p, "TOPLEFT", 0, by - barH / 2)
        UI.Tint(fs, "SetTextColor", "text")
        local bar = pooled(p.bars, i, function()
            local t = p.barsLayer:CreateTexture(nil, "ARTWORK")
            return t
        end)
        -- a shared night: the bar takes only its part of it (part1, part2)
        local bx = x0 + (b.col1 - 1 + (b.part1 or 0)) * colW
        local bw = (b.col2 - b.col1 + (b.part2 or 1) - (b.part1 or 0)) * colW
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", p, "TOPLEFT", bx, by)
        bar:SetSize(math.max(1, bw), barH)
        UI.Tint(bar, "SetColorTexture", b.key, b.killed and L.barAlpha or L.progressAlpha)
        bar.key, bar.row = b.key, b
        local num = pooled(p.numbers, i, function()
            return text(p.barsLayer, "CRTFontSmall", 0, 0)
        end)
        sized(num, L.size.line, scale)
        num:SetText(b.text)
        barNumber(p, num, bar, bx, bw, by, barH, w)
        r.blocks[#r.blocks + 1] = { part = bar, x = x + bx, w = bw, top = y + by, bottom = y + by - barH, bar = true }
    end
    hideFrom(p.bars, n)
    hideFrom(p.numbers, n)
    -- the light axis: a line under the rows, and a faint line where each new week starts
    p.base:ClearAllPoints()
    p.base:SetPoint("TOPLEFT", x0, -rowsH)
    p.base:SetSize(math.max(1, w - x0), 1)
    for i, j in ipairs(climb.weeks) do
        local line = pooled(p.weekLines, i, function()
            local t = p:CreateTexture(nil, "BACKGROUND", nil, 1)
            UI.Tint(t, "SetColorTexture", "border", L.weekLineAlpha)
            return t
        end)
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", x0 + (j - 1) * colW, 0)
        line:SetSize(1, math.max(1, rowsH))
    end
    hideFrom(p.weekLines, #climb.weeks)
end

local function buildClimb(card)
    local p = CreateFrame("Frame", nil, card)
    p.names, p.bars, p.numbers, p.weekLines, p.marks = {}, {}, {}, {}, {}
    -- the marks under the bars, the bars and their numbers on top
    p.marksLayer = CreateFrame("Frame", nil, p)
    p.marksLayer:SetAllPoints()
    p.marksLayer:SetFrameLevel(p:GetFrameLevel() + 1)
    p.barsLayer = CreateFrame("Frame", nil, p)
    p.barsLayer:SetAllPoints()
    p.barsLayer:SetFrameLevel(p:GetFrameLevel() + 2)
    p.base = p:CreateTexture(nil, "BACKGROUND", nil, 2)
    UI.Tint(p.base, "SetColorTexture", "border", L.baseAlpha)
    p:Hide()
    return p
end

-- A card's layout ----------------------------------------------------------------------------------------------------------

-- Lays the content out at scale: every part placed from the top, the footer at the bottom. Returns whether it fits
-- above the footer.
local function layoutAt(r, content, scale, index, total)
    r.blocks, r.used = {}, {}
    local w = r.w - 2 * L.pad
    local x, y = L.pad, -L.pad - L.stripH
    -- the footer first: the content must end above it
    local brand = fsOf(r, "brand")
    sized(brand, L.size.footer, scale)
    local footH = math.ceil(brand.size * L.lineH)
    local footTop = -(r.h - L.pad - footH)
    for _, name in ipairs({ "brand", "page" }) do
        local fs = fsOf(r, name)
        sized(fs, L.size.footer, scale)
        fs:SetWidth(math.max(1, w))
        fs:SetJustifyH(name == "page" and "RIGHT" or "LEFT")
        fs:SetText(name == "page" and TEXT.page:format(index, total) or TEXT.brand)
        UI.Tint(fs, "SetTextColor", "muted")
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", x, footTop)
        fs:Show()
    end
    r.footTop = footTop
    if content.kicker then
        y = put(r, fsOf(r, "kicker"), content.kicker, L.size.kicker, "label", x, y, w, scale) - L.gap
    end
    if content.big then
        y = put(r, fsOf(r, "big"), content.big, L.size.big, "heading", x, y, w, scale)
    end
    if content.label then
        y = put(r, fsOf(r, "label"), content.label, L.size.label, content.labelKey or "text", x, y, w, scale)
    end
    if content.big or content.label then
        y = y - L.gap
    end
    for i, line in ipairs(content.lines or {}) do
        y = put(r, fsOf(r, "line" .. i), line, L.size.line, "text", x, y, w, scale, true) - L.gap
    end
    if content.stats then
        y = sideBySide(r, content.stats, x, y, w, scale, function(st, i, cx, cw)
            local b = put(r, fsOf(r, "statValue" .. i), st.value, L.size.stat, "heading", cx, y, cw, scale)
            return put(r, fsOf(r, "statLabel" .. i), st.label, L.size.small, "text", cx, b, cw, scale, true)
        end) - L.gap
    end
    if content.columns then
        y = sideBySide(r, content.columns, x, y, w, scale, function(col, i, cx, cw)
            local b = put(r, fsOf(r, "colTitle" .. i), col.title, L.size.label, "label", cx, y, cw, scale)
            b = put(r, fsOf(r, "colName" .. i), col.name, L.size.stat, "heading", cx, b, cw, scale)
            for j, line in ipairs(col.lines) do
                b = put(r, fsOf(r, "colLine" .. i .. "_" .. j), line, L.size.line, "text", cx, b, cw, scale, true)
            end
            return b
        end) - L.gap
    end
    r.pill:SetShown(content.pill ~= nil)
    if content.pill then
        local fs = r.pill.text
        sized(fs, L.size.line, scale)
        fs:SetText(content.pill)
        local pw = math.min(w, math.ceil(fs:GetStringWidth() or 0) + 2 * L.pillPadX)
        local ph = math.ceil(fs.size * L.lineH) + 2 * L.pillPadY
        r.pill:ClearAllPoints()
        r.pill:SetPoint("TOPLEFT", x, y)
        r.pill:SetSize(pw, ph)
        r.blocks[#r.blocks + 1] = { part = r.pill, x = x, w = pw, top = y, bottom = y - ph }
        y = y - ph - L.gap
    end
    for name, fs in pairs(r.texts) do
        if not r.used[name] then
            fs:Hide()
        end
    end
    if content.climb then
        local room = y - footTop - L.gap
        paintClimb(r, content.climb, x, y, w, room, scale)
        return climbNeeds(r, content.climb, scale) <= room
    end
    r.climb:Hide()
    return y >= footTop - 0.01
end

-- Draws the card shown (r.index of r.data's cards) in r.w x r.h: its tint, content and footer, at the largest
-- scale that fits; the dots and arrows follow.
local function render(r)
    local data = r.data
    if not (data and r.w and r.h) then
        return
    end
    local cards = data.cards
    r.index = math.max(1, math.min(#cards, r.index or 1))
    r.key = cards[r.index]
    r.tint = R.CARD_TINTS[((r.index - 1) % #R.CARD_TINTS) + 1]
    paintBack(r)
    local content = R.Content(data, r.key)
    r.content = content
    local scale = 1
    while not layoutAt(r, content, scale, r.index, #cards) and scale - L.scaleStep >= L.minScale - 0.001 do
        scale = scale - L.scaleStep
    end
    r.scale = scale
    R.PaintNav(r)
end
R.Render = render

-- Navigation -----------------------------------------------------------------------------------------------------------

-- Shows card i (stopping at the ends). Returns whether it moved.
function R.Go(r, i)
    local n = r.data and #r.data.cards or 0
    i = math.max(1, math.min(n, i))
    if n == 0 or i == r.index then
        return false
    end
    r.index = i
    r.wanted = r.data.cards[i]
    render(r)
    return true
end

function R.Flip(r, dir)
    return R.Go(r, (r.index or 1) + (dir < 0 and -1 or 1))
end

-- The arrows greyed at the ends, a dot per card (the one shown in the accent), the row centred under the card.
function R.PaintNav(r)
    local nav = r.nav
    local n = #r.data.cards
    local lineH = math.ceil((select(2, pageFont()) or 12) * L.lineH)
    local h = lineH + L.navPad
    r.prev:SetHeight(h)
    r.next:SetHeight(h)
    r.prev:SetEnabled(r.index > 1)
    r.next:SetEnabled(r.index < n)
    for i = 1, n do
        local dot = pooled(r.dots, i, function()
            local b = CreateFrame("Button", nil, nav)
            b:SetSize(L.dotHit, L.dotHit)
            b.tex = b:CreateTexture(nil, "ARTWORK")
            b.tex:SetTexture((CRT.MEDIA or ("Interface\\AddOns\\" .. ADDON .. "\\CRT_Media\\Media\\")) .. "Disc")
            b.tex:SetSize(L.dotSize, L.dotSize)
            b.tex:SetPoint("CENTER")
            b:SetScript("OnClick", function(self)
                R.Go(r, self.index)
            end)
            b:SetScript("OnEnter", function(self)
                showTip(self, { TEXT.dotTip:format(self.index, #r.data.cards), TEXT.flipTip })
            end)
            b:SetScript("OnLeave", hideTip)
            return b
        end)
        dot.index = i
        dot.on = i == r.index
        UI.Tint(dot.tex, "SetVertexColor", dot.on and "accent" or "border", dot.on and 1 or 0.9)
    end
    hideFrom(r.dots, n)
    local dotsW = n * L.dotHit
    local width = r.prev:GetWidth() + L.navGap + dotsW + L.navGap + r.next:GetWidth()
    local x = math.max(0, (r.w - width) / 2)
    r.prev:ClearAllPoints()
    r.prev:SetPoint("TOPLEFT", nav, "TOPLEFT", x, 0)
    x = x + r.prev:GetWidth() + L.navGap
    for i = 1, n do
        local dot = r.dots[i]
        dot:ClearAllPoints()
        dot:SetPoint("TOPLEFT", nav, "TOPLEFT", x + (i - 1) * L.dotHit, -(h - L.dotHit) / 2)
    end
    r.next:ClearAllPoints()
    r.next:SetPoint("TOPLEFT", nav, "TOPLEFT", x + dotsW + L.navGap, 0)
    nav:SetSize(math.max(1, r.w), h)
    r.navH = h
end

-- The height of the row under the card.
local function navHeight()
    return math.ceil((select(2, pageFont()) or 12) * L.lineH) + L.navPad
end

-- The Left and Right arrow keys while the recap shows, out of combat, with no edit box holding the keyboard; every
-- other key (and those, otherwise) goes on to the game.
local function inCombat()
    return InCombatLockdown and InCombatLockdown() or false
end

local function typing()
    if not GetCurrentKeyBoardFocus then
        return false
    end
    local ok, focus = pcall(GetCurrentKeyBoardFocus)
    return ok and focus ~= nil
end

function R.OnKey(r, key)
    if inCombat() then
        return false
    end
    local took = false
    if (key == "LEFT" or key == "RIGHT") and not typing() then
        R.Flip(r, key == "LEFT" and -1 or 1)
        took = true
    end
    pcall(r.keys.SetPropagateKeyboardInput, r.keys, not took)
    return took
end

-- The key frame (r.keys) is shown only while the recap shows, out of combat: it takes the keyboard, passing every key
-- on but an arrow it flips with (let through again once released). Combat starting hides it (PLAYER_REGEN_DISABLED;
-- hiding works in combat too), so an arrow held as combat begins can't leave the keyboard taken for the fight; the
-- end of combat shows it again while the recap shows.
local function keysOn(r)
    if inCombat() or not r.area:IsVisible() then
        return
    end
    pcall(r.keys.EnableKeyboard, r.keys, true)
    pcall(r.keys.SetPropagateKeyboardInput, r.keys, true)
    r.keys:Show()
end

local function keysOff(r)
    r.keys:Hide()
    if not inCombat() then
        pcall(r.keys.SetPropagateKeyboardInput, r.keys, true)
        pcall(r.keys.EnableKeyboard, r.keys, false)
    end
end

local hostsKeys = {}
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
    for _, r in ipairs(hostsKeys) do
        if event == "PLAYER_REGEN_DISABLED" then
            keysOff(r)
        else
            keysOn(r)
        end
    end
end)
R.events = events

-- Building, painting and placing ------------------------------------------------------------------------------------------

local function makeCheck(f, label, name, onChange)
    local check = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    check:SetSize(L.checkSize, L.checkSize)
    check.label = text(f, "CRTFontSmall", 0, 0)
    check.label:SetText(label)
    check.label:ClearAllPoints()
    check.label:SetPoint("LEFT", check, "RIGHT", L.checkGap, 0)
    check.setting = name
    -- the saved value turns over on a click (the box's own state follows it)
    check:SetScript("OnClick", function(self)
        R.SetSetting(name, not R.Setting(name))
        self:SetChecked(R.Setting(name))
        onChange()
    end)
    check:SetChecked(R.Setting(name))
    -- the theme's check box look (the page's own skinning catches it too; it skins a box once)
    if UI.SkinCheckButton then
        UI:SkinCheckButton(check)
    end
    return check
end

-- Builds the recap in f (the tab's page frame): the switches for the sub-tab row and the card area. onChange runs
-- after a switch is clicked (the tab redraws). Returns its parts (r).
function R.Build(f, onChange)
    local r = { texts = {}, used = {}, blocks = {}, dots = {}, index = 1 }
    r.leaveOff = makeCheck(f, TEXT.leaveOff, "leaveOff", onChange)
    r.leaveOffHelp = UI.HelpRight(r.leaveOff.label, TEXT.leaveOff, TEXT.leaveOffHelp)
    r.showPlan = makeCheck(f, TEXT.showPlan, "showPlan", onChange)
    r.area = CreateFrame("Frame", nil, f)
    r.card = CreateFrame("Frame", nil, r.area, "BackdropTemplate")
    r.card:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    UI.Tint(r.card, "SetBackdropBorderColor", "border")
    r.back = r.card:CreateTexture(nil, "BACKGROUND")
    r.back:SetAllPoints()
    r.strip = r.card:CreateTexture(nil, "BORDER")
    r.strip:SetPoint("TOPLEFT", 1, -1)
    r.strip:SetPoint("TOPRIGHT", -1, -1)
    r.strip:SetHeight(L.stripH)
    UI.Tint(r.strip, "SetColorTexture", "accent", 0.9)
    r.pill = CreateFrame("Frame", nil, r.card)
    r.pill.fill = r.pill:CreateTexture(nil, "BACKGROUND")
    r.pill.fill:SetAllPoints()
    UI.Tint(r.pill.fill, "SetColorTexture", "accent", L.pillAlpha)
    r.pill.text = text(r.pill, "CRTFontSmall", 0, 0)
    r.pill.text:ClearAllPoints()
    r.pill.text:SetPoint("CENTER")
    UI.Tint(r.pill.text, "SetTextColor", "text")
    r.climb = buildClimb(r.card)
    r.nav = CreateFrame("Frame", nil, r.area)
    r.prev = UI.PanelButton(r.nav, TEXT.prev, navHeight(), function()
        R.Flip(r, -1)
    end)
    r.next = UI.PanelButton(r.nav, TEXT.next, navHeight(), function()
        R.Flip(r, 1)
    end)
    for _, pair in ipairs({ { r.prev, TEXT.prevTip }, { r.next, TEXT.nextTip } }) do
        pair[1]:HookScript("OnEnter", function(self)
            showTip(self, { pair[2], TEXT.flipTip })
        end)
        pair[1]:HookScript("OnLeave", hideTip)
    end
    -- the wheel over the card flips it; the arrow keys too while it shows
    r.area:EnableMouseWheel(true)
    r.area:SetScript("OnMouseWheel", function(_, delta)
        R.Flip(r, delta > 0 and -1 or 1)
    end)
    r.keys = CreateFrame("Frame", nil, r.area)
    r.keys:SetSize(1, 1)
    r.keys:SetPoint("TOPLEFT")
    r.keys:SetScript("OnKeyDown", function(_, key)
        R.OnKey(r, key)
    end)
    r.keys:SetScript("OnKeyUp", function(k)
        if not inCombat() then
            pcall(k.SetPropagateKeyboardInput, k, true)
        end
    end)
    r.keys:Hide()
    r.area:SetScript("OnShow", function()
        keysOn(r)
    end)
    -- the recap hidden, or the window closed
    r.area:SetScript("OnHide", function()
        keysOff(r)
    end)
    r.area:Hide()
    hostsKeys[#hostsKeys + 1] = r
    hosts[#hosts + 1] = r
    return r
end

-- The data for the tab's picks (d: P.Compute; labels: { season, group, team } as named on the tab), kept for the
-- next draw. The card shown stays the same kind of card when it is still there.
function R.Paint(r, d, labels)
    r.data = R.Data(d, { leaveOff = R.Setting("leaveOff"), showPlan = R.Setting("showPlan"), against = Prog.AgainstMode(),
        labels = labels })
    for i, key in ipairs(r.data.cards) do
        if key == r.wanted then
            r.index = i
        end
    end
    r.leaveOff:SetChecked(R.Setting("leaveOff"))
    r.showPlan:SetChecked(R.Setting("showPlan"))
    return r.data
end

-- Shows or hides the switches and the card area.
function R.Show(r, on)
    for _, part in ipairs({ r.leaveOff, r.leaveOff.label, r.showPlan, r.showPlan.label, r.area }) do
        part:SetShown(on)
    end
    if r.leaveOffHelp then
        r.leaveOffHelp:SetShown(on)
    end
    if on then
        keysOn(r)
    else
        keysOff(r)
    end
end

-- The switches right-aligned on the sub-tab row ending at right, centred on a row rowH high at y. Returns their left.
function R.PlaceSwitches(r, right, y, rowH)
    local helpW = (UI.HELP_GAP or 4) + (UI.HELP_SIZE or 20)
    local x = right
    for _, item in ipairs({ { r.showPlan, 0 }, { r.leaveOff, helpW } }) do
        local check = item[1]
        local w = L.checkSize + L.checkGap + math.ceil(check.label:GetStringWidth() or 0) + item[2]
        x = x - w
        check:ClearAllPoints()
        check:SetPoint("TOPLEFT", x, y - (rowH - L.checkSize) / 2)
        check.right = x + w
        x = x - L.switchGap
    end
    return x + L.switchGap
end

-- The card at x, y in w x h (the row under it included), drawn again.
function R.Place(r, x, y, w, h)
    local navH = navHeight()
    r.area:ClearAllPoints()
    r.area:SetPoint("TOPLEFT", x, y)
    r.area:SetSize(math.max(1, w), math.max(1, h))
    r.w, r.h = w, math.max(1, h - navH - L.navGap)
    r.card:ClearAllPoints()
    r.card:SetPoint("TOPLEFT", 0, 0)
    r.card:SetSize(r.w, r.h)
    r.nav:ClearAllPoints()
    r.nav:SetPoint("TOPLEFT", 0, -(r.h + L.navGap))
    render(r)
end
