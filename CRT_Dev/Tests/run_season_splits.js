// Season Stats > Progression's shared kill nights (#1344; CRT_Modules/SeasonStats/Progression.lua Prog.Actual and
// Prog.SplitShared, drawn by ProgressionChart.lua and ProgressionRecap.lua): the staircase's bars never overlap in time.
// A night holding one boss's kill and the next boss's start (pulled after the kill, or killed the same night) is split
// in equal parts in kill order, the parts kept on the run (fromPart, toPart) so every drawer draws the same; the night
// still counts whole for each boss. Cases: an entered kill on Fri 9/11 then one on the Saturday extra night with 2
// nights typed (halves of 9/11); a recorded kill with the next boss pulled after it that night, still in progress
// (halves); three bosses on one night (thirds); and no two bars overlapping on the chart, the pop-out or the Recap climb.
// Usage: node run_season_splits.js <addon folder>
// Its start (the stand-ins, the test seasons, Progression.lua loaded) is season_progress_setup.js.
const runProgress = require('./season_progress_setup');
runProgress(`
local IDS = { 9601, 9602, 9603, 9604, 9605, 9606, 9607 }
B:Season({ key = "sp-s2", name = "Split Season", order = 50, starts = { us = "2026-08-18", eu = "2026-08-19" },
  raids = { { key = "sp", name = "Raid SP", bosses = IDS } } })
for i, n in ipairs({ "Ana", "Bex", "Cor", "Dax", "Eld", "Fen", "Gil" }) do B:Register({ encounterID = IDS[i], name = n, season = "sp-s2" }) end
CRT.db.late.days = { [5] = true, [6] = true }
local function rec(team, enc, m, d, h, mi, kill)
  teamAnswer = team
  S:Record({ encounterID = enc, name = "Boss", difficultyID = 16, startedAt = os.time({ year = 2026, month = m, day = d, hour = h, min = mi or 0, sec = 0 }), length = 200, kill = kill or false, deaths = {} })
  teamAnswer = "Cowfee"
end
local ANA, BEX, COR, DAX, ELD, FEN, GIL = 9601, 9602, 9603, 9604, 9605, 9606, 9607
-- Cowfee: Ana killed Fri 9/11 20:30, Bex pulled after it and killed on the Saturday; Cor killed Thu 9/24 20:30 with
-- Dax pulled after it that night and on Friday, not killed
rec("Cowfee", ANA, 9, 3, 20) rec("Cowfee", ANA, 9, 4, 20) rec("Cowfee", ANA, 9, 10, 20) rec("Cowfee", ANA, 9, 11, 20, 30, true)
rec("Cowfee", BEX, 9, 11, 21, 30) rec("Cowfee", BEX, 9, 12, 21, 0, true)
rec("Cowfee", COR, 9, 17, 20) rec("Cowfee", COR, 9, 18, 20) rec("Cowfee", COR, 9, 24, 20, 30, true)
rec("Cowfee", DAX, 9, 24, 21, 30) rec("Cowfee", DAX, 9, 25, 20)
-- Pug: three bosses on Fri 10/2: Eld killed, Fen pulled and killed, Gil pulled after
rec("Pug", ELD, 10, 1, 20) rec("Pug", ELD, 10, 2, 20, 10, true)
rec("Pug", FEN, 10, 2, 20, 30) rec("Pug", FEN, 10, 2, 21, 0, true)
rec("Pug", GIL, 10, 2, 21, 30) rec("Pug", GIL, 10, 8, 20)
local function rowsOf(scope, plan)
  local eff = Prog.Effective(plan, "sp-s2", scope)
  local rows, _, _, axis = Prog.Rows("sp-s2", "mythic", scope, eff)
  local byID = {}
  for _, r in ipairs(rows) do byID[r.encounterID] = r.actual end
  return byID, axis
end
local function span(a, axis) local r = a.runs[1] return axis[r.from].key:sub(6) .. "+" .. r.fromPart .. "-" .. axis[r.to].key:sub(6) .. "+" .. r.toPart end
-- whether two runs overlap in time, in nights (a run covers from - 1 + fromPart to to - 1 + toPart)
local function overlap(a, b)
  local ra, rb = a.runs[1], b.runs[1]
  local la, ua = ra.from - 1 + ra.fromPart, ra.to - 1 + ra.toPart
  local lb, ub = rb.from - 1 + rb.fromPart, rb.to - 1 + rb.toPart
  return math.min(ua, ub) - math.max(la, lb) > 1e-9
end

-- 1. Entered kills: Ana on Fri 9/11, Bex on Sat 9/12 with 2 nights typed --------------------------------------------------------
do
  local plan = { weeks = 16, perWeek = 2, groups = { mythic = { startWeek = 3, bosses = {}, kills = {
    [ANA] = { at = Prog.KillTime("2026-09-11") }, [BEX] = { at = Prog.KillTime("2026-09-12"), nights = 2 } } } } }
  local a, axis = rowsOf("Alt Team", plan)
  eq(span(a[ANA], axis), "09-03+0-09-11+0.5", "Ana: from week 3's first night to the first half of Fri 9/11")
  eq(span(a[BEX], axis), "09-11+0.5-09-12+1", "Bex: from the second half of 9/11 to the Saturday extra night")
  eq(a[BEX].nights .. " " .. tostring(a[BEX].nightsEntered), "2 true", "its 2 nights as typed: the shared night counts whole")
  eq(a[ANA].nights, 4, "Ana's nights unchanged")
  check(a[BEX].fromPart == 0.5 and a[ANA].toPart == 0.5, "the parts on the actual too")
  check(not overlap(a[ANA], a[BEX]), "no overlap")
end

-- 2. Recorded: the next boss pulled after the kill, that night ----------------------------------------------------------------------
local cowfee, cAxis = rowsOf("Cowfee", { weeks = 16 })
do
  eq(span(cowfee[ANA], cAxis), "08-20+0-09-11+0.5", "Ana: from night 1 (a plan with no groups starts Mythic in week 1) to the first half of the night of its kill")
  eq(span(cowfee[BEX], cAxis), "09-11+0.5-09-12+1", "Bex, pulled after Ana's kill: from the second half of 9/11")
  eq(cowfee[BEX].nights, 2, "Bex: 2 raid nights (9/11 and 9/12)")
  eq(span(cowfee[COR], cAxis), "09-17+0-09-24+0.5", "Cor killed Thu 9/24: the first half")
  eq(span(cowfee[DAX], cAxis), "09-24+0.5-09-25+1", "Dax, still in progress, pulled after it: from the second half")
  check(not cowfee[DAX].killed and cowfee[DAX].nights == 2, "Dax: in progress, 2 nights so far")
  local list = { cowfee[ANA], cowfee[BEX], cowfee[COR], cowfee[DAX] }
  for i = 1, #list do for j = i + 1, #list do check(not overlap(list[i], list[j]), "Cowfee: bars " .. i .. " and " .. j .. " don't overlap") end end
end

-- 3. Three bosses on one night: thirds ----------------------------------------------------------------------------------------------
do
  local a, axis = rowsOf("Pug", { weeks = 16 })
  eq(span(a[ELD], axis), "08-20+0-10-02+" .. (1 / 3), "Eld: from night 1 to the first third of Fri 10/2")
  eq(span(a[FEN], axis), "10-02+" .. (1 / 3) .. "-10-02+" .. (2 / 3), "Fen, pulled and killed that night: the middle third")
  eq(span(a[GIL], axis), "10-02+" .. (2 / 3) .. "-10-08+1", "Gil, pulled after: from the last third")
  eq(a[FEN].nights .. " " .. a[GIL].nights, "1 2", "the night counts whole for each")
  check(not overlap(a[ELD], a[FEN]) and not overlap(a[FEN], a[GIL]) and not overlap(a[ELD], a[GIL]), "none overlap")
end

-- 4. A night nobody shares stays whole -----------------------------------------------------------------------------------------------
do
  local seq = { { killIndex = 3, runs = { { from = 1, to = 3 } } }, { killIndex = 6, runs = { { from = 4, to = 6 } } } }
  Prog.SplitShared(seq)
  eq(seq[1].fromPart .. " " .. seq[1].toPart .. " " .. seq[2].fromPart .. " " .. seq[2].toPart, "0 1 0 1", "whole nights when no night is shared")
end

-- 5. Every drawer: the chart, the pop-out and the Recap climb --------------------------------------------------------------------------
CRT.db.longTerm.progression = { own = {}, shared = {}, use = {} }
assert(load(codeBoxSrc, "UI/CodeBox.lua"))("CowfeeRaidTools", CRT)
assert(load(referenceSrc, "Timeline/Reference.lua"))("CowfeeRaidTools", CRT)
assert(load(abilityTipSrc, "Timeline/AbilityTip.lua"))("CowfeeRaidTools", CRT)
assert(load(exportSrc, "SeasonStats/Export.lua"))("CowfeeRaidTools", CRT)
assert(load(recapPageSrc, "SeasonStats/RecapPage.lua"))("CowfeeRaidTools", CRT)
assert(load(chartSrc, "SeasonStats/ProgressionChart.lua"))("CowfeeRaidTools", CRT)
assert(load(recapProgSrc, "SeasonStats/ProgressionRecap.lua"))("CowfeeRaidTools", CRT)
assert(load(progPageSrc, "SeasonStats/ProgressionPage.lua"))("CowfeeRaidTools", CRT)
assert(load(winSrc, "SeasonStats/ProgressionWindow.lua"))("CowfeeRaidTools", CRT)
assert(load(pageSrc, "SeasonStats/Page.lua"))("CowfeeRaidTools", CRT)
local PP, RC = CRT.SeasonProgressPage, CRT.SeasonProgressRecap
local pf = mock()
pages.seasonstats.build(pf)
S.view.season.opts.set("sp-s2")
S.view.group.opts.set("mythic")
S.tabs.buttons.progress.scripts.OnClick(S.tabs.buttons.progress)
local V = PP.view
-- the bars shown on a host's rows as { name, left, right }
local function barsOf(rows)
  local out = {}
  for _, row in ipairs(rows or {}) do
    if row.shown and row.bar and row.bar.shown and row.bar.point then
      out[#out + 1] = { name = row.data and row.data.name or "?", l = row.bar.point[2], r = row.bar.point[2] + row.bar.w }
    end
  end
  return out
end
local function noOverlap(bars, what)
  local n = 0
  for i = 1, #bars do
    for j = i + 1, #bars do
      local a, b = bars[i], bars[j]
      check(math.min(a.r, b.r) - math.max(a.l, b.l) <= 0.001, what .. ": " .. a.name .. " and " .. b.name .. " don't overlap")
      n = n + 1
    end
  end
  return n
end
for _, team in ipairs({ "Cowfee", "Pug" }) do
  V.scope.opts.set(team)
  local bars = barsOf(V.rows)
  check(noOverlap(bars, team .. " chart") >= (team == "Cowfee" and 6 or 3), team .. ": the chart's bars compared (" .. #bars .. ")")
end
-- the shared night drawn in halves on the chart
V.scope.opts.set("Cowfee")
local nightW = V.nightW
local ana, bex
for _, row in ipairs(V.rows) do
  if row.data and row.data.name == "Ana" then ana = row.bar end
  if row.data and row.data.name == "Bex" then bex = row.bar end
end
local i911 = V.nights.byKey["2026-09-11"]
check(math.abs(ana.point[2] + ana.w - ((V.nameW + 6) + (i911 - 0.5) * nightW)) < 0.001, "the chart: Ana ends halfway through 9/11")
check(math.abs(bex.point[2] - ((V.nameW + 6) + (i911 - 0.5) * nightW)) < 0.001, "and Bex starts there")
-- the pop-out
V.pop.scripts.OnClick(V.pop)
local WP = CRT.SeasonProgressWindow.parts
local wbars = barsOf(WP.rows)
check(#wbars == 4, "the pop-out draws the four bars")
noOverlap(wbars, "pop-out")
-- the Recap climb, for both teams
V.subTabs.recap.scripts.OnClick(V.subTabs.recap)
local r = V.recap
for _, team in ipairs({ "Cowfee", "Pug" }) do
  V.scope.opts.set(team)
  local idx
  for i, key in ipairs(r.data.cards) do if key == "climb" then idx = i end end
  check(idx ~= nil, team .. ": a climb card")
  r.dots[idx].scripts.OnClick(r.dots[idx])
  local cbars = {}
  for _, b in ipairs(r.blocks) do if b.bar then cbars[#cbars + 1] = { name = b.part.row and b.part.row.name or "?", l = b.x, r = b.x + b.w } end end
  check(#cbars >= 3, team .. ": the climb's bars (" .. #cbars .. ")")
  noOverlap(cbars, team .. " climb")
  -- with the off nights shown too
  r.leaveOff.scripts.OnClick(r.leaveOff)
  cbars = {}
  for _, b in ipairs(r.blocks) do if b.bar then cbars[#cbars + 1] = { name = b.part.row and b.part.row.name or "?", l = b.x, r = b.x + b.w } end end
  noOverlap(cbars, team .. " climb, off nights shown")
  r.leaveOff.scripts.OnClick(r.leaveOff)
end
local cl = r.data.climb
local fen
for _, b in ipairs(cl.rows) do if b.name == "Fen" then fen = b end end
check(fen and math.abs(fen.part1 - 1 / 3) < 1e-9 and math.abs(fen.part2 - 2 / 3) < 1e-9 and fen.col1 == fen.col2, "the climb: Fen the middle third of its one column")
`);
