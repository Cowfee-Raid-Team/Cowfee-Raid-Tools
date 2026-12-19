local ADDON, CRT = ...

-- Season Stats > Progression > Recap (the third sub-tab, SeasonStats/ProgressionPage.lua): the team's progression as a
-- few cards to flip through, made to be screenshotted and shared. It shows the tab's Season, Difficulty, Team and the
-- plan in use (your own or the one received), so a raider sees the team's recap with the kills, off nights and raid
-- days the plan carries. Everything comes from what the tab draws (P.Compute: Prog.Rows, Prog.Axis, Prog.Summary,
-- Prog.KillOrder, Prog.Table, Prog.BossDelta), never a second calculation. Every card has the same centred heading
-- (a kicker, a big number and its label, a line or two). The cards, in order (R.Data's cards list; one skipped when it
-- has nothing to show):
--   open    the team, season and difficulty; "7 of 10" bosses down (no kills: "10" bosses to go); a line from the
--           first kill to the latest with the raid nights and pulls; then a panel per raid of the season's route
--           (CRT.Bosses:ProgressionRoute, in its order, each as wide as its bosses need): its kills, a thin progress bar and a
--           row per boss (a filled square and the kill's date; an amber one and the pulls so far; an outlined one,
--           not pulled), the raid in progress with the next boss (the one pulled last), its pulls and the furthest
--           phase CRT recorded for it (its counters' nights; no boss health is recorded, so none is shown). A raid
--           nobody has pulled yet is dimmed
--   grind   the pulls (to each first kill, plus so far on the bosses in progress) across the raid nights the
--           staircase covers; three tiles (the average pulls to a kill, the most pulls in one night with its date
--           (progression pulls only), the average pulls a raid night); the pulls split by raid
--   wall    the killed boss with the most pulls to its kill, and the one with the fewest (one kill: the wall only),
--           side by side; then a bar per killed boss, most pulls first, as long as its pulls against the wall's
--   climb   the staircase in a clean large form: a bar per boss in kill order, then the bosses in progress, each
--           theme-coloured with its pulls inside, over a light axis with week lines and no labels
--   plan    against the plan, in raid nights, in the tab's Against plan setting (Prog.AgainstMode): Per boss, the
--           nights the killed bosses ran over their own plans; Whole plan, nights ahead or behind (Prog.RaidDelta).
--           Then how many bosses were on their own plans, a row per killed boss with a plan (its planned nights as an
--           outlined bar over its own nights as a solid one, on one scale, and the difference), and two pills: the
--           biggest time sink and the plan's length. Every per-boss number is Prog.BossDelta's. Only with Show the
--           plan on and a boss with a plan killed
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
-- gradient of a key from CARD_TINTS by its place (cycled), the bars from BAR_KEYS by kill order (cycled), repainted on
-- UI:OnTheme. Wording in TEXT, layout numbers in L. r.blocks keeps where each part of the card shown was placed, in the
-- card's coordinates, for the harness (CRT_Dev/Tests/run_season_progress_recap.js).

local Prog = CRT.SeasonProgress
local D = CRT.SeasonProgressChart
local UI = CRT.UI
local R = {}
CRT.SeasonProgressRecap = R

local L = {
    pad = 22, gap = 8, colGap = 24, -- inside a card: its margins, between blocks, between two columns
    innerGap = 4, -- between the parts of a raid's panel or a tile
    lineH = 1.2, -- a line of text this many times its size high, at least
    -- the text sizes, times the page's text size
    size = { kicker = 1.0, big = 2.6, label = 1.3, line = 1.0, stat = 1.6, small = 1.0, footer = 0.95,
        panelTitle = 1.1, panelKills = 1.6, row = 0.95, tile = 1.8, half = 2.4 },
    minScale = 0.5, scaleStep = 0.05, -- a card that doesn't fit steps its sizes down by scaleStep, to minScale
    stripH = 3, fade = 0.35, -- the accent strip along a card's top; its background fades to this share at the bottom
    navGap = 8, navPad = 8, dotSize = 8, dotHit = 16, -- the row under the card: buttons a line and navPad high
    checkSize = 26, checkGap = 2, switchGap = 16, -- the switches on the sub-tab row
    -- the climb: names up to nameShare of the card's width, nameGap before the bars; a bar its text's height and
    -- barPad, rowGap between rows; numbers textInset inside a bar or textPad beside it
    nameShare = 0.3, nameGap = 12, barPad = 6, rowGap = 4, textInset = 4, textPad = 4,
    barAlpha = 0.9, progressAlpha = 0.55, -- a killed boss's bar, and one still in progress
    baseAlpha = 0.6, weekLineAlpha = 0.3, -- the off columns: the chart's look (D.L's offKey, offFillAlpha, hatchAlpha)
    pillPadX = 10, pillPadY = 4, pillAlpha = 0.25, pillGap = 10, -- the plan card's pills
    -- the opening card's raid panels: a panel's width shares out by its bosses plus panelBase, panelGap apart,
    -- panelPad inside; its progress bar trackH high; a boss's square squareShare of its line, squareGap before the
    -- name; a name never under minName times its text size (smaller, the card steps down); an unstarted raid dimAlpha
    panelBase = 3, panelGap = 12, panelPad = 10, panelAlpha = 0.45, trackH = 4, trackAlpha = 0.6, fillAlpha = 0.9,
    squareShare = 0.6, squareGap = 6, noteGap = 8, minName = 3, dimAlpha = 0.45, outlineAlpha = 0.9,
    -- the grind: the accent rule under the heading, ruleW x ruleH; three tiles up to tileW wide, tileGap apart,
    -- tilePad inside
    ruleW = 60, ruleH = 2, ruleAlpha = 0.9, tileW = 240, tileGap = 12, tilePad = 8, tileAlpha = 0.45,
    -- the wall's bars and the plan's rows: the list listShare of the card's width, names up to listName of it;
    -- the plan's outlined bar planShare of a row's line, barGap over the solid one
    listShare = 0.8, listName = 0.35, halfRuleAlpha = 0.6, planShare = 0.3, barGap = 2,
    minBarShare = 0.2, -- the bars' room never under this share of the list (narrower, the card steps down)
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
-- The bars, one key per boss in kill order (cycled; the climb's and the wall's the same); the climb's numbers in the
-- theme's text colour (white, not the dark outline).
R.BAR_KEYS = { "accent", "good", "warn", "heading", "personal", "label" }

-- Some keys below format two or more values (%s, %d) in a fixed order: a translation keeps that order (see Locale.lua).
local TEXT = CRT.Locale("SeasonStats.ProgressionRecap", {
    kicker = "%s · %s · %s", -- team, season, difficulty
    killedOf = "%d of %d", down = "bosses down", toGo = "bosses to go", toGoOne = "boss to go",
    span = "From %s on %s to %s on %s", spanOne = "%s down on %s", sep = " · ",
    nextLine = "Next: %s · %s", nextPhase = " · furthest phase %s", notPulled = "not pulled",
    grind = "The grind", pull = "pull", pulls = "pulls",
    across = "across %s", leftOut = " · holidays left out", including = " · including %s",
    offNight = "%d off night", offNights = "%d off nights", raidNight = "%d raid night", raidNights = "%d raid nights",
    average = "Pulls to a kill, on average", most = "Most pulls in one night", perNight = "Pulls a raid night, on average",
    none = "-", split = "%s: %s",
    wallTitle = "The wall and the warm-up", wall = "The wall", warm = "The warm-up", halfLine = "%s · killed %s",
    eachKill = "Pulls to each kill", killed = "Killed",
    climb = "The climb",
    plan = "Against the plan", ahead = "ahead of the plan", behind = "behind the plan", onPlan = "On plan",
    overBoss = "over the plan, boss by boss", acrossBosses = "Across %s", boss = "%d boss", bosses = "%d bosses",
    rightOn = "%s right on plan", noneOn = "none right on plan", over = "+%s", under = "%d under",
    sink = "Biggest time sink: %s, %s over", pill = "Plan: %s to %s",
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

-- The staircase's bars in kill order, then the bosses in progress: { encounterID, name, text (the bar's number),
-- killed, from, to (axis indices), fromPart and toPart (its parts of a shared first and last night), key (its colour) }.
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
            local b = { encounterID = row.encounterID, name = row.name, text = D.ActualText(a), killed = a.killed,
                from = from, to = math.max(from, math.min(total, run.to)) }
            b.fromPart = b.from == run.from and run.fromPart or 0
            b.toPart = b.to == run.to and run.toPart or 1
            b.key = R.BAR_KEYS[(#climb.rows % #R.BAR_KEYS) + 1]
            climb.rows[#climb.rows + 1] = b
        end
    end
    return columns(climb, axis, leaveOff)
end

-- The season the rows are from (o.season, else their bosses' season), for its route.
local function seasonOf(rows, o)
    if o.season then
        return o.season
    end
    local B = CRT.Bosses
    for _, row in ipairs(rows) do
        local def = B and B.Get and B:Get(row.encounterID)
        if def and def.season then
            return def.season
        end
    end
    return nil
end

-- A panel per raid of the season's route that Progression lists (Bosses:ProgressionRoute), in its order: { name,
-- bosses (Prog.KillOrder entries in route order), killed, pulls (progression pulls, as Prog.Summary counts them), started (a boss pulled or killed) }. A row in no
-- raid of the route (no route loaded) goes in a last panel named for the season label. Raids with no row are left out.
local function raidsOf(order, seasonKey, fallback)
    local byID = {}
    for _, k in ipairs(order) do
        byID[k.encounterID] = k
    end
    local out, placed = {}, {}
    local function add(p, k)
        placed[k.encounterID] = true
        p.bosses[#p.bosses + 1] = k
        p.pulls = p.pulls + (k.pulls or 0)
        if k.status == "killed" then
            p.killed = p.killed + 1
        end
        if k.status ~= "none" then
            p.started = true
        end
    end
    local B = CRT.Bosses
    for _, group in ipairs(seasonKey and B and B.ProgressionRoute and B:ProgressionRoute(seasonKey) or {}) do
        local p = { name = group.raid and group.raid.name or "", bosses = {}, killed = 0, pulls = 0, started = false }
        for _, def in ipairs(group.bosses or {}) do
            local k = byID[def.encounterID]
            if k and not placed[k.encounterID] then
                add(p, k)
            end
        end
        if #p.bosses > 0 then
            out[#out + 1] = p
        end
    end
    local rest = { name = fallback or "", bosses = {}, killed = 0, pulls = 0, started = false }
    for _, k in ipairs(order) do
        if not placed[k.encounterID] then
            add(rest, k)
        end
    end
    if #rest.bosses > 0 then
        out[#out + 1] = rest
    end
    return out
end

-- Against the plan, in the Against plan setting's mode (Prog.AgainstMode): { mode, delta (Whole plan: the latest kill
-- against its plan, Prog.Summary), over (Per boss: the killed bosses' overruns of their own planned nights, summed,
-- Prog.Summary's perBoss), list (each killed boss with a plan, in boss order: { name, planned, nights, delta },
-- Prog.Table's own, Prog.BossDelta: delta > 0 nights under, < 0 over), onPlan (how many of them took exactly their
-- planned nights), scale (the most nights, planned or taken, of any of them: the rows' shared scale), sink ({ name,
-- over }: the one furthest over its own plan, a positive overrun only; the first in boss order on a tie), planned
-- (the plan's raid nights), last (the last boss with a plan) }, or nil with no plan or no boss with a plan killed.
-- The time sink is the boss's own nights, not its place against the plan, so a boss late only because the ones before
-- it ran long is never named.
local function planOf(d, s, mode)
    local whole = mode == Prog.AGAINST_PLAN
    if not (d.plan and s.planned > 0 and (whole and s.against or not whole and s.perBoss)) then
        return nil
    end
    local last
    for _, row in ipairs(d.rows) do
        if row.plan then
            last = row.name
        end
    end
    local list, onPlan, scale, sink = {}, 0, 0, nil
    for _, e in ipairs(Prog.Table(d.rows, d.eff, d.slots, d.axis)) do
        local own = e.status == "killed" and e.own or nil
        if own then
            list[#list + 1] = { name = e.name, planned = own.planned, nights = own.nights, delta = own.delta }
            scale = math.max(scale, own.planned, own.nights)
            if own.delta == 0 then
                onPlan = onPlan + 1
            elseif own.delta < 0 and (not sink or -own.delta > sink.over) then
                sink = { name = e.name, over = -own.delta }
            end
        end
    end
    if #list == 0 then
        return nil
    end
    return { mode = whole and Prog.AGAINST_PLAN or Prog.AGAINST_BOSS, delta = whole and s.against.delta or nil,
        over = not whole and s.perBoss.over or nil, list = list, onPlan = onPlan, scale = scale, sink = sink,
        planned = s.planned, last = last }
end

-- Everything the cards show, from what the tab draws (d: P.Compute) and o = { leaveOff, showPlan, against (Against
-- plan's mode, Prog.AgainstMode when nil), season (the season's key, else the rows' bosses'), labels = { season,
-- group, team } }: { labels, killed, bosses, pulls, first, latest (dated kills: Prog.KillOrder entries), next ({
-- encounterID, name, pulls, phase }: the boss in progress pulled last), raids (raidsOf), grind ({ pulls, nights, off,
-- leaveOff, average, most, perNight }), kills (the killed bosses with pulls, most first, each with its bar's key),
-- wall, warm, climb, plan, cards (the card keys shown, in order) }.
function R.Data(d, o)
    o = o or {}
    local leaveOff = o.leaveOff ~= false
    local rows, axis = d.rows, d.axis
    local s = Prog.Summary(rows, d.eff, d.group, axis)
    local order = Prog.KillOrder(rows)
    local data = { labels = o.labels or {}, killed = s.killed, bosses = s.bosses, pulls = s.pulls, leaveOff = leaveOff }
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
        data.next = { encounterID = nextRow.encounterID, name = nextRow.name, pulls = nextRow.pulls or 0,
            phase = furthestPhase(byID[nextRow.encounterID].counters) }
    end
    data.raids = raidsOf(order, seasonOf(rows, o), data.labels.season)
    data.climb = climbOf(rows, order, axis, leaveOff)
    local c = data.climb
    -- the raid nights are Prog.Summary's (the staircase's counted nights); the climb adds the off nights
    -- among its bars only when they are shown
    local nights = s.nights + (leaveOff and 0 or c.off)
    data.grind = { pulls = s.pulls, off = c.off, leaveOff = leaveOff, nights = nights,
        average = #withPulls > 0 and math.floor(sum / #withPulls + 0.5) or nil, most = mostNight(rows),
        perNight = nights > 0 and math.floor(s.pulls / nights + 0.5) or nil }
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
    -- the wall's bars: each kill's colour as on the climb, most pulls first (kill order on a tie)
    local keyOf = {}
    for _, b in ipairs(c.rows) do
        keyOf[b.encounterID] = b.key
    end
    data.kills = {}
    for _, k in ipairs(withPulls) do
        data.kills[#data.kills + 1] = { name = k.name, pulls = k.pulls, n = k.n,
            key = keyOf[k.encounterID] or R.BAR_KEYS[((k.n or 1) - 1) % #R.BAR_KEYS + 1] }
    end
    table.sort(data.kills, function(x, y)
        if x.pulls ~= y.pulls then
            return x.pulls > y.pulls
        end
        return (x.n or 0) < (y.n or 0)
    end)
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

-- What a card says. Every card: { kicker, big, label, labelKey, lines } (the centred heading). Then by card: raids
-- (open: { name, kills, share, dim, bosses = { { name, state ("killed", "progress" or "none"), note } }, next }), rule,
-- tiles ({ value, label, note }) and split (grind), halves ({ title, big, label, name, line }), barsTitle and bars ({
-- name, value, share, key }) (wall), climb, list ({ name, planShare, nightsShare, over, diff, diffKey }) and pills
-- (plan).
local CONTENT = {}

-- The opening card's panel for a raid (raidsOf).
local function panelContent(p, nxt)
    local out = { name = p.name, kills = TEXT.killedOf:format(p.killed, #p.bosses), share = p.killed / math.max(1, #p.bosses),
        dim = not p.started, bosses = {} }
    for _, k in ipairs(p.bosses) do
        local note
        if k.status == "killed" then
            note = k.killAt and day(k.killAt) or TEXT.killed
        elseif k.status == "progress" then
            note = D.PullsWord(k.pulls or 0)
        else
            note = TEXT.notPulled
        end
        out.bosses[#out.bosses + 1] = { name = k.name, state = k.status, note = note }
        if nxt and k.encounterID == nxt.encounterID then
            local s = TEXT.nextLine:format(nxt.name, D.PullsWord(nxt.pulls))
            if nxt.phase then
                s = s .. TEXT.nextPhase:format(phaseText(nxt.phase))
            end
            out.next = s
        end
    end
    return out
end

function CONTENT.open(data)
    local l = data.labels
    local out = { kicker = TEXT.kicker:format(tostring(l.team or ""), tostring(l.season or ""), tostring(l.group or "")),
        lines = {}, raids = {} }
    if data.killed > 0 then
        out.big, out.label = TEXT.killedOf:format(data.killed, data.bosses), TEXT.down
    else
        local left = data.bosses
        out.big, out.label = tostring(left), left == 1 and TEXT.toGoOne or TEXT.toGo
    end
    local parts = {}
    local f, z = data.first, data.latest
    if f and z and f ~= z then
        parts[1] = TEXT.span:format(f.name, day(f.killAt), z.name, day(z.killAt))
    elseif f then
        parts[1] = TEXT.spanOne:format(f.name, day(f.killAt))
    end
    if data.pulls > 0 then
        parts[#parts + 1] = raidNights(data.grind.nights)
        parts[#parts + 1] = D.PullsWord(data.pulls)
    end
    if #parts > 0 then
        out.lines[1] = table.concat(parts, TEXT.sep)
    end
    for _, p in ipairs(data.raids or {}) do
        out.raids[#out.raids + 1] = panelContent(p, data.next)
    end
    return out
end

function CONTENT.grind(data)
    local g = data.grind
    local suffix = ""
    if g.off > 0 then
        suffix = g.leaveOff and TEXT.leftOut or TEXT.including:format(count(g.off, TEXT.offNight, TEXT.offNights))
    end
    local split = {}
    for _, p in ipairs(data.raids or {}) do
        if p.pulls > 0 then
            split[#split + 1] = TEXT.split:format(p.name, D.PullsWord(p.pulls))
        end
    end
    return { kicker = TEXT.grind, big = tostring(g.pulls), label = g.pulls == 1 and TEXT.pull or TEXT.pulls,
        lines = { TEXT.across:format(raidNights(g.nights)) .. suffix }, rule = true,
        tiles = {
            { value = g.average and tostring(g.average) or TEXT.none, label = TEXT.average },
            { value = g.most and tostring(g.most.pulls) or TEXT.none, label = TEXT.most,
                note = g.most and day(Prog.KeyTime(g.most.key)) or nil },
            { value = g.perNight and tostring(g.perNight) or TEXT.none, label = TEXT.perNight },
        },
        split = #split > 0 and table.concat(split, TEXT.sep) or nil }
end

local function half(title, k)
    local nights = raidNights(k.nights or 0)
    return { title = title, big = tostring(k.pulls), label = k.pulls == 1 and TEXT.pull or TEXT.pulls, name = k.name,
        line = k.killAt and TEXT.halfLine:format(nights, day(k.killAt)) or nights }
end

function CONTENT.wall(data)
    local halves = { half(TEXT.wall, data.wall) }
    if data.warm then
        halves[2] = half(TEXT.warm, data.warm)
    end
    local bars = {}
    for _, k in ipairs(data.kills) do
        bars[#bars + 1] = { name = k.name, value = tostring(k.pulls), share = k.pulls / math.max(1, data.wall.pulls), key = k.key }
    end
    return { kicker = TEXT.wallTitle, halves = halves, barsTitle = TEXT.eachKill, bars = bars }
end

function CONTENT.climb(data)
    return { kicker = TEXT.climb, climb = data.climb }
end

function CONTENT.plan(data)
    local p = data.plan
    local out = { kicker = TEXT.plan, lines = {}, list = {}, pills = {} }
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
    local n = #p.list
    out.lines[1] = TEXT.acrossBosses:format(count(n, TEXT.boss, TEXT.bosses)) .. TEXT.sep
        .. (p.onPlan > 0 and TEXT.rightOn:format(count(p.onPlan, TEXT.boss, TEXT.bosses)) or TEXT.noneOn)
    for _, b in ipairs(p.list) do
        local row = { name = b.name, planShare = b.planned / math.max(1, p.scale), nightsShare = b.nights / math.max(1, p.scale),
            over = b.delta < 0 }
        if b.delta < 0 then
            row.diff, row.diffKey = TEXT.over:format(D.NightsWord(-b.delta)), "warn"
        elseif b.delta > 0 then
            row.diff, row.diffKey = TEXT.under:format(b.delta), "good"
        else
            row.diff, row.diffKey = TEXT.onPlan, "text"
        end
        out.list[#out.list + 1] = row
    end
    if p.sink then
        out.pills[#out.pills + 1] = TEXT.sink:format(p.sink.name, D.NightsWord(p.sink.over))
    end
    out.pills[#out.pills + 1] = TEXT.pill:format(raidNights(p.planned), tostring(p.last or ""))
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

-- A line's height at a text size.
local function lineOf(size)
    return math.ceil((size or 12) * L.lineH)
end

-- A wrapped text's height at fs's size (its own height when wrapped is more).
local function heightOf(fs)
    return math.max(math.ceil(tonumber(fs:GetStringHeight()) or 0), lineOf(fs.size))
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

-- The parts of a card are drawn on an owner o: the card itself (r) or a raid's panel. Each owner keeps its font
-- strings and textures by name (made once each) and the offset of its frame in the card (ox, oy), so every part is
-- also kept as a block in the card's coordinates (r.blocks). A part not used in a layout is hidden after it.
local function owner(frame)
    return { frame = frame, texts = {}, used = {}, texs = {}, usedTex = {}, ox = 0, oy = 0 }
end

local function begin(o)
    o.used, o.usedTex = {}, {}
end

local function hideUnused(o)
    for name, fs in pairs(o.texts) do
        if not o.used[name] then
            fs:Hide()
        end
    end
    for name, t in pairs(o.texs) do
        if not o.usedTex[name] then
            t:Hide()
        end
    end
end

local function fsIn(o, name)
    local fs = o.texts[name]
    if not fs then
        fs = text(o.frame, "CRTFontSmall", 0, 0)
        o.texts[name] = fs
    end
    o.used[name] = true
    return fs
end

local function block(r, o, part, x, w, top, bottom)
    r.blocks[#r.blocks + 1] = { part = part, x = o.ox + x, w = w, top = o.oy + top, bottom = o.oy + bottom }
end

-- A font string of o, at mult times the page's size and scale, in the theme's key, w wide at x, y in o (justify LEFT,
-- CENTER or RIGHT; wrap: wrapped, else one line, cut short at w); placed as a block. Returns its bottom.
local function put(r, o, name, value, mult, key, x, y, w, scale, justify, wrap)
    local fs = fsIn(o, name)
    sized(fs, mult, scale)
    fs:SetWidth(math.max(1, w))
    fs:SetWordWrap(wrap and true or false)
    fs:SetJustifyH(justify or "LEFT")
    fs:SetText(value)
    UI.Tint(fs, "SetTextColor", key)
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", x, y)
    fs:Show()
    local h = wrap and heightOf(fs) or lineOf(fs.size)
    block(r, o, fs, x, w, y, y - h)
    return y - h
end

-- The width of value at mult times the page's size and scale, measured on o's font string name (left set to it).
local function widthOf(o, name, value, mult, scale)
    local fs = fsIn(o, name)
    sized(fs, mult, scale)
    fs:SetWordWrap(false)
    fs:SetText(value)
    return math.ceil(tonumber(fs:GetStringWidth()) or 0)
end

-- A texture of o by name, in the theme's key and alpha, w x h at x, y in o.
local function rect(o, name, x, y, w, h, key, alpha, layer)
    local t = o.texs[name]
    if not t then
        -- a background part over the card's or panel's own background
        t = o.frame:CreateTexture(nil, layer or "ARTWORK", nil, layer == "BACKGROUND" and 1 or 0)
        o.texs[name] = t
    end
    o.usedTex[name] = true
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", x, y)
    t:SetSize(math.max(1, w), math.max(1, h))
    UI.Tint(t, "SetColorTexture", key, alpha)
    t:Show()
    return t
end

-- A 1 px outline of w x h at x, y in o: four thin textures.
local function outline(o, name, x, y, w, h, key, alpha)
    rect(o, name .. "T", x, y, w, 1, key, alpha)
    rect(o, name .. "B", x, y - h + 1, w, 1, key, alpha)
    rect(o, name .. "L", x, y, 1, h, key, alpha)
    rect(o, name .. "R", x + w - 1, y, 1, h, key, alpha)
end

-- The climb ----------------------------------------------------------------------------------------------------------------

local function climbRowH(scale)
    local _, size = pageFont()
    return lineOf(math.max(CRT.FONT_FLOOR or 10, math.floor((size or 12) * L.size.line * scale + 0.5))) + L.barPad
end

-- The rows' height the climb wants at scale.
local function climbNeeds(climb, scale)
    return #climb.rows * (climbRowH(scale) + L.rowGap)
end

-- A bar's number: centred inside when it fits (stepped down in size as the chart's numbers are), else just right of the bar (left of it near the edge).
local function barNumber(p, fs, bar, x, w, y, h, right)
    fs:ClearAllPoints()
    local path, _, flags = pageFont()
    local full = fs.size or 12
    local room = w - 2 * D.InsideInset
    local fit = false
    if room > 0 then
        for s = full, math.min(full, math.max(CRT.FONT_FLOOR or 10, full - D.InsideDrop)), -1 do
            if path then fs:SetFont(path, s, flags or "") end
            if (fs:GetStringWidth() or 0) <= room then
                fit = true
                break
            end
        end
        if not fit and path then fs:SetFont(path, full, flags or "") end
    end
    if fit then
        fs:SetPoint("CENTER", bar, "CENTER", 0, 0)
        UI.Tint(fs, "SetTextColor", "text")
        fs.inside = true
        return
    end
    local tw = fs:GetStringWidth() or 0
    local tx = x + w + L.textPad
    if tx + tw > right then
        tx = math.max(0, x - L.textPad - tw)
    end
    fs:SetPoint("LEFT", p, "TOPLEFT", tx, y - h / 2)
    UI.Tint(fs, "SetTextColor", "text")
    fs.inside = false
end

-- The off columns under the bars (only when they show): the chart's faint grey fill, hatched (D.Hatch).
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
        UI.Tint(col.fill, "SetColorTexture", D.L.offKey, D.L.offFillAlpha)
        col.hatched = D.Hatch(col, w, h, D.L.hatchAlpha)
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
    local rowH = math.min(climbRowH(scale) + L.rowGap, h / math.max(1, n))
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

-- The cards' bodies, under the heading ------------------------------------------------------------------------------------
-- Each lays its card's parts out from y in the card's width w at x and returns the bottom it reached.

local BODY = {}

-- A raid's panel (r.panels[i], made once): a frame of its own, so an unstarted raid dims as a whole.
local function panelOf(r, i)
    local o = r.panels[i]
    if not o then
        o = owner(CreateFrame("Frame", nil, r.card))
        r.panels[i] = o
    end
    begin(o)
    return o
end

-- A boss's row in a panel at iy: its square (filled: killed; amber: in progress; outlined: not pulled), its name and
-- its note at the right. Returns the row's bottom.
local function bossRow(r, o, j, b, ix, iy, iw, scale)
    local noteKey = b.state == "progress" and "warn" or "muted"
    local nw = widthOf(o, "note" .. j, b.note, L.size.row, scale)
    local size = o.texts["note" .. j].size
    local lh = lineOf(size)
    local sq = math.max(4, math.floor(size * L.squareShare + 0.5))
    local sy = iy - math.floor((lh - sq) / 2)
    if b.state == "none" then
        outline(o, "sq" .. j, ix, sy, sq, sq, "muted", L.outlineAlpha)
    else
        rect(o, "sq" .. j, ix, sy, sq, sq, b.state == "killed" and "accent" or "warn", L.fillAlpha)
    end
    local nameX = ix + sq + L.squareGap
    local nameW = iw - sq - L.squareGap - nw - L.noteGap
    if nameW < size * L.minName then
        r.cramped = true
    end
    put(r, o, "note" .. j, b.note, L.size.row, noteKey, ix + iw - nw, iy, nw, scale, "RIGHT")
    put(r, o, "name" .. j, b.name, L.size.row, "text", nameX, iy, math.max(1, nameW), scale)
    return iy - lh - L.innerGap / 2
end

-- A raid's panel pw wide at px, y: its name, its kills, a thin bar of them, a row per boss and the next boss.
-- Returns its bottom in the card.
local function paintPanel(r, o, p, px, y, pw, scale)
    o.ox, o.oy = px, y
    o.frame:ClearAllPoints()
    o.frame:SetPoint("TOPLEFT", px, y)
    o.frame:SetAlpha(p.dim and L.dimAlpha or 1)
    o.dim = p.dim
    o.frame:Show()
    local ix, iw = L.panelPad, pw - 2 * L.panelPad
    local iy = -L.panelPad
    iy = put(r, o, "title", p.name, L.size.panelTitle, "label", ix, iy, iw, scale, "LEFT", true) - L.innerGap
    iy = put(r, o, "kills", p.kills, L.size.panelKills, "heading", ix, iy, iw, scale) - L.innerGap
    local track = rect(o, "track", ix, iy, iw, L.trackH, "border", L.trackAlpha)
    block(r, o, track, ix, iw, iy, iy - L.trackH)
    if p.share > 0 then
        rect(o, "fill", ix, iy, iw * p.share, L.trackH, "accent", L.fillAlpha, "OVERLAY")
    end
    iy = iy - L.trackH - L.gap
    for j, b in ipairs(p.bosses) do
        iy = bossRow(r, o, j, b, ix, iy, iw, scale)
    end
    if p.next then
        iy = put(r, o, "next", p.next, L.size.row, "text", ix, iy - L.innerGap, iw, scale, "LEFT", true)
    end
    return y + iy - L.panelPad
end

-- The opening card: a panel per raid side by side, each as wide as its bosses need (plus L.panelBase), all as tall
-- as the tallest.
function BODY.open(r, c, x, y, w, scale)
    local list = c.raids or {}
    local weight = 0
    for _, p in ipairs(list) do
        weight = weight + #p.bosses + L.panelBase
    end
    local avail = w - (#list - 1) * L.panelGap
    local px, bottom = x, y
    local widths = {}
    for i, p in ipairs(list) do
        widths[i] = avail * (#p.bosses + L.panelBase) / math.max(1, weight)
        bottom = math.min(bottom, paintPanel(r, panelOf(r, i), p, px, y, widths[i], scale))
        px = px + widths[i] + L.panelGap
    end
    for i in ipairs(list) do
        local o = r.panels[i]
        o.frame:SetSize(math.max(1, widths[i]), math.max(1, y - bottom))
        rect(o, "back", 0, 0, widths[i], y - bottom, "surface", L.panelAlpha, "BACKGROUND")
    end
    r.panelsShown = #list
    return bottom - L.gap
end

-- The grind: a short accent rule, three tiles in a row (centred), then the pulls by raid.
function BODY.grind(r, c, x, y, w, scale)
    rect(r, "rule", x + (w - L.ruleW) / 2, y, L.ruleW, L.ruleH, "accent", L.ruleAlpha)
    y = y - L.ruleH - L.gap * 2
    local n = #c.tiles
    local tw = math.min(L.tileW, (w - (n - 1) * L.tileGap) / n)
    local tx = x + (w - n * tw - (n - 1) * L.tileGap) / 2
    local bottom = y
    for i, t in ipairs(c.tiles) do
        local cx, cw = tx + (i - 1) * (tw + L.tileGap) + L.tilePad, tw - 2 * L.tilePad
        local b = put(r, r, "tileValue" .. i, t.value, L.size.tile, "heading", cx, y - L.tilePad, cw, scale, "CENTER")
        b = put(r, r, "tileLabel" .. i, t.label, L.size.small, "text", cx, b - L.innerGap, cw, scale, "CENTER", true)
        if t.note then
            b = put(r, r, "tileNote" .. i, t.note, L.size.small, "muted", cx, b, cw, scale, "CENTER")
        end
        bottom = math.min(bottom, b - L.tilePad)
    end
    for i = 1, n do
        rect(r, "tile" .. i, tx + (i - 1) * (tw + L.tileGap), y, tw, y - bottom, "surface", L.tileAlpha, "BACKGROUND")
    end
    y = bottom - L.gap * 2
    if c.split then
        y = put(r, r, "split", c.split, L.size.line, "text", x, y, w, scale, "CENTER", true) - L.gap
    end
    return y
end

-- A list of rows centred in the card (the wall's bars, the plan's rows): names on the left, up to L.listName of the
-- card, the note on the right, each(i, row, bx, by, bw, lh) drawing the bars between. Returns the bottom.
local function barList(r, rows, names, notes, x, y, w, scale, each)
    local lw = math.floor(w * L.listShare)
    local lx = x + (w - lw) / 2
    local nameW, noteW = 0, 0
    for i, row in ipairs(rows) do
        nameW = math.max(nameW, widthOf(r, names .. i, row.name, L.size.row, scale))
        noteW = math.max(noteW, widthOf(r, notes .. i, row.note, L.size.row, scale))
    end
    nameW = math.min(nameW, math.floor(lw * L.listName))
    local bx = lx + nameW + L.noteGap
    local bw = lw - nameW - noteW - 2 * L.noteGap
    if bw < lw * L.minBarShare then
        r.cramped = true
    end
    for i, row in ipairs(rows) do
        put(r, r, names .. i, row.name, L.size.row, "text", lx, y, nameW, scale, "RIGHT")
        local lh = lineOf(r.texts[names .. i].size)
        put(r, r, notes .. i, row.note, L.size.row, row.noteKey or "text", lx + lw - noteW, y, noteW, scale, "LEFT")
        each(i, row, bx, y, math.max(1, bw), lh)
        y = y - lh - L.innerGap
    end
    return y
end

-- The wall and the warm-up: two halves split by a thin rule (one centred, with one kill), then a bar per kill.
function BODY.wall(r, c, x, y, w, scale)
    local n = #c.halves
    local hw = (w - L.colGap) / 2
    local x0 = n == 1 and x + (w - hw) / 2 or x
    local bottom = y
    for i, h in ipairs(c.halves) do
        local hx = x0 + (i - 1) * (hw + L.colGap)
        local b = put(r, r, "halfTitle" .. i, h.title:upper(), L.size.kicker, "label", hx, y, hw, scale, "CENTER")
        b = put(r, r, "halfBig" .. i, h.big, L.size.half, "heading", hx, b, hw, scale, "CENTER")
        b = put(r, r, "halfLabel" .. i, h.label, L.size.small, "text", hx, b, hw, scale, "CENTER")
        b = put(r, r, "halfName" .. i, h.name, L.size.label, "text", hx, b - L.innerGap, hw, scale, "CENTER", true)
        b = put(r, r, "halfLine" .. i, h.line, L.size.line, "muted", hx, b, hw, scale, "CENTER", true)
        bottom = math.min(bottom, b)
    end
    if n == 2 then
        rect(r, "halfRule", x + hw + L.colGap / 2, y, 1, y - bottom, "border", L.halfRuleAlpha)
    end
    y = bottom - L.gap * 2
    if #c.bars > 0 then
        y = put(r, r, "barsTitle", c.barsTitle, L.size.kicker, "label", x, y, w, scale, "CENTER") - L.gap
        local rows = {}
        for i, b in ipairs(c.bars) do
            rows[i] = { name = b.name, note = b.value }
        end
        y = barList(r, rows, "barName", "barCount", x, y, w, scale, function(i, _, bx, by, bw, lh)
            local b = c.bars[i]
            local bh = math.max(2, lh - L.barPad)
            local t = rect(r, "bar" .. i, bx, by - (lh - bh) / 2, bw * b.share, bh, b.key, L.barAlpha)
            t.key = b.key
            block(r, r, t, bx, bw * b.share, by - (lh - bh) / 2, by - (lh - bh) / 2 - bh)
        end)
    end
    return y
end

-- The pills, centred in a row (stacked when they don't fit side by side). Returns the bottom.
local function paintPills(r, list, x, y, w, scale)
    local sizes, total = {}, 0
    for i, s in ipairs(list) do
        local pill = pooled(r.pills, i, function()
            local f = CreateFrame("Frame", nil, r.card)
            f.fill = f:CreateTexture(nil, "BACKGROUND")
            f.fill:SetAllPoints()
            UI.Tint(f.fill, "SetColorTexture", "accent", L.pillAlpha)
            f.text = text(f, "CRTFontSmall", 0, 0)
            f.text:ClearAllPoints()
            f.text:SetPoint("CENTER")
            UI.Tint(f.text, "SetTextColor", "text")
            return f
        end)
        sized(pill.text, L.size.line, scale)
        pill.text:SetText(s)
        local pw = math.min(w, math.ceil(pill.text:GetStringWidth() or 0) + 2 * L.pillPadX)
        sizes[i] = { pw, lineOf(pill.text.size) + 2 * L.pillPadY }
        total = total + pw + (i > 1 and L.pillGap or 0)
    end
    hideFrom(r.pills, #list)
    local row = total <= w
    local px = x + (w - total) / 2
    local bottom = y
    for i, pill in ipairs(r.pills) do
        if i > #list then
            break
        end
        local pw, ph = sizes[i][1], sizes[i][2]
        if not row then
            px = x + (w - pw) / 2
        end
        pill:ClearAllPoints()
        pill:SetPoint("TOPLEFT", px, y)
        pill:SetSize(pw, ph)
        pill:Show()
        r.blocks[#r.blocks + 1] = { part = pill, x = px, w = pw, top = y, bottom = y - ph }
        bottom = math.min(bottom, y - ph)
        if row then
            px = px + pw + L.pillGap
        else
            y = y - ph - L.innerGap
        end
    end
    return bottom
end

-- Against the plan: a row per killed boss with a plan (its plan outlined over its own nights, solid; over the plan
-- in the warn colour; the difference on the right), then the pills.
function BODY.plan(r, c, x, y, w, scale)
    local rows = {}
    for i, b in ipairs(c.list) do
        rows[i] = { name = b.name, note = b.diff, noteKey = b.diffKey }
    end
    y = barList(r, rows, "planName", "planDiff", x, y, w, scale, function(i, _, bx, by, bw, lh)
        local b = c.list[i]
        local ph = math.max(2, math.floor(lh * L.planShare))
        local ah = math.max(2, lh - ph - L.barGap - L.innerGap)
        outline(r, "plan" .. i, bx, by, bw * b.planShare, ph, "muted", L.outlineAlpha)
        local t = rect(r, "actual" .. i, bx, by - ph - L.barGap, bw * b.nightsShare, ah, b.over and "warn" or "accent", L.barAlpha)
        t.key = b.over and "warn" or "accent"
        block(r, r, t, bx, math.max(1, bw * math.max(b.planShare, b.nightsShare)), by, by - ph - L.barGap - ah)
    end) - L.gap
    return paintPills(r, c.pills, x, y, w, scale) - L.gap
end

-- A card's layout ----------------------------------------------------------------------------------------------------------

-- The centred heading every card shares: the kicker, the big number and its label, the lines.
local function heading(r, c, x, y, w, scale)
    if c.kicker then
        y = put(r, r, "kicker", c.kicker, L.size.kicker, "label", x, y, w, scale, "CENTER") - L.gap
    end
    if c.big then
        y = put(r, r, "big", c.big, L.size.big, "heading", x, y, w, scale, "CENTER")
    end
    if c.label then
        y = put(r, r, "label", c.label, L.size.label, c.labelKey or "text", x, y, w, scale, "CENTER")
    end
    if c.big or c.label then
        y = y - L.gap
    end
    for i, line in ipairs(c.lines or {}) do
        y = put(r, r, "line" .. i, line, L.size.line, "text", x, y, w, scale, "CENTER", true) - L.gap
    end
    return y
end

-- Lays the content out at scale: the heading and the card's body from the top, the footer at the bottom. Returns
-- whether it fits above the footer, with no name squeezed under its minimum.
local function layoutAt(r, content, scale, index, total)
    r.blocks, r.cramped, r.panelsShown = {}, false, 0
    begin(r)
    for _, o in ipairs(r.panels) do
        begin(o)
    end
    local w = r.w - 2 * L.pad
    local x, y = L.pad, -L.pad - L.stripH
    -- the footer first: the content must end above it
    local footH = lineOf(sized(fsIn(r, "brand"), L.size.footer, scale))
    local footTop = -(r.h - L.pad - footH)
    for _, name in ipairs({ "brand", "page" }) do
        local fs = fsIn(r, name)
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
    y = heading(r, content, x, y, w, scale)
    local fits
    if content.climb then
        local room = y - footTop - L.gap
        paintClimb(r, content.climb, x, y, w, room, scale)
        fits = climbNeeds(content.climb, scale) <= room
    else
        r.climb:Hide()
        local body = BODY[r.key]
        if body then
            y = body(r, content, x, y, w, scale)
        end
        fits = y >= footTop - 0.01
    end
    if not content.pills then
        hideFrom(r.pills, 0)
    end
    hideUnused(r)
    for i, o in ipairs(r.panels) do
        hideUnused(o)
        if i > r.panelsShown then
            o.frame:Hide()
        end
    end
    return fits and not r.cramped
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
        -- in whole hundredths, so twenty steps down land on the minimum itself
        scale = math.floor((scale - L.scaleStep) * 100 + 0.5) / 100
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
    local r = { blocks = {}, dots = {}, index = 1, panels = {}, pills = {} }
    r.leaveOff = makeCheck(f, TEXT.leaveOff, "leaveOff", onChange)
    r.leaveOffHelp = UI.HelpRight(r.leaveOff.label, TEXT.leaveOff, TEXT.leaveOffHelp)
    r.showPlan = makeCheck(f, TEXT.showPlan, "showPlan", onChange)
    r.area = CreateFrame("Frame", nil, f)
    r.card = CreateFrame("Frame", nil, r.area, "BackdropTemplate")
    -- the card is the owner of its own parts (texts, textures), as each raid's panel is of its own
    for k, v in pairs(owner(r.card)) do
        r[k] = v
    end
    r.card:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    UI.Tint(r.card, "SetBackdropBorderColor", "border")
    r.back = r.card:CreateTexture(nil, "BACKGROUND")
    r.back:SetAllPoints()
    r.strip = r.card:CreateTexture(nil, "BORDER")
    r.strip:SetPoint("TOPLEFT", 1, -1)
    r.strip:SetPoint("TOPRIGHT", -1, -1)
    r.strip:SetHeight(L.stripH)
    UI.Tint(r.strip, "SetColorTexture", "accent", 0.9)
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
