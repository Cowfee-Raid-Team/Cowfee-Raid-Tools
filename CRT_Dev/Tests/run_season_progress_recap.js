// Season Stats > Progression > Recap (#1343; CRT_Modules/SeasonStats/ProgressionRecap.lua and its sub-tab in
// ProgressionPage.lua): each card's content from a season shaped like Alex's Season 2 (seven kills, the second on a
// Saturday, Ula'tek in progress with its furthest phase, two nights with no pulls that still count and one off range); the cards skipped
// (no kills, one kill, no plan, Show the plan off); the two switches (Leave out off nights changes the grind's night
// count and the climb's columns and stripes; Show the plan the plan card), saved with Core.lua's defaults; flipping by
// the arrows, the dots, the wheel and the Left and Right keys, stopping at the ends, never in combat or while typing;
// every card laid out at 12 and 22 pt with nothing overlapping or under the footer; a theme change repainting the card
// and the bars; and a raider's recap from a received plan (its kills, off nights and raid days). #1346's redesign: the
// season has three raids like Season 2's route, so the opening card's raid panels (a panel each, sized by bosses, the
// unstarted ones dimmed), the grind's tiles and per-raid split, the wall's halves and pulls-to-each-kill bars and the
// plan's per-boss rows (both Against plan modes, Prog.BossDelta) are each checked, drawn at both sizes and repainted;
// and the raid name's spelling in the Season 2 data.
// Usage: node run_season_progress_recap.js <addon folder>
// Its start (the stand-ins, the test seasons, Progression.lua loaded) is season_progress_setup.js.
const runProgress = require('./season_progress_setup');
runProgress(`
-- the season: ten bosses, Mythic from week 3; Thursday and Friday raids
local IDS = { 3470, 3497, 3445, 3455, 3420, 3421, 3429, 3492, 3379, 3513 }
local NAMES = { "Nek'zali the Soulcoiler", "The Lost Explorers", "Entombed Sentinels", "Vashnik the Malignant", "Sszorak",
  "The Twin Fangs", "The Coiled Altar", "Ula'tek", "Nymrissa Wavecaller", "Kith'ix" }
-- three raids like Season 2's route: eight bosses, then one, then one. All three count here, for the raid panels'
-- checks; section 10 marks the two one-boss raids progression = false, as Season 2 ships them (#1346)
B:Season({ key = "recap-s2", name = "Recap Season", order = 30, starts = { us = "2026-08-18", eu = "2026-08-19" },
  raids = { { key = "rc1", name = "The First Raid", bosses = { 3470, 3497, 3445, 3455, 3420, 3421, 3429, 3492 } },
    { key = "rc2", name = "The Second Raid", bosses = { 3379 } }, { key = "rc3", name = "The Third Raid", bosses = { 3513 } } } })
for i, id in ipairs(IDS) do B:Register({ encounterID = id, name = NAMES[i], season = "recap-s2" }) end
CRT.db.late.days = { [5] = true, [6] = true }
-- n pulls of a boss on a night from 20:00 (plus after minutes), five minutes apart, the last a kill when kill is set
local function night(team, id, m, d, n, kill, phase, after)
  teamAnswer = team
  for i = 1, n do
    local t = os.time({ year = 2026, month = m, day = d, hour = 20, min = (after or 0) + (i - 1) * 5, sec = 0 })
    S:Record({ encounterID = id, name = "Boss", difficultyID = 16, startedAt = t, length = 200, kill = kill and i == n or false, deaths = {} }, phase)
  end
  teamAnswer = "Cowfee"
end
local NEK, LE, SENT, VASH, SSZ, FANGS, ALTAR, ULA = 3470, 3497, 3445, 3455, 3420, 3421, 3429, 3492
night("Cowfee", NEK, 9, 3, 12) night("Cowfee", NEK, 9, 4, 8, true)
night("Cowfee", LE, 9, 10, 15) night("Cowfee", LE, 9, 11, 10)
night("Cowfee", LE, 9, 12, 5, true, nil, 60) -- Saturday 21:00: an extra night
night("Cowfee", SENT, 9, 17, 6, true) night("Cowfee", VASH, 9, 17, 4, false, nil, 60)
night("Cowfee", VASH, 9, 18, 20) night("Cowfee", VASH, 9, 24, 16, true)
night("Cowfee", SSZ, 9, 25, 25) night("Cowfee", SSZ, 10, 1, 13, true)
night("Cowfee", FANGS, 10, 2, 30) night("Cowfee", FANGS, 10, 8, 22, true)
night("Cowfee", ALTAR, 10, 9, 18) night("Cowfee", ALTAR, 10, 15, 30) night("Cowfee", ALTAR, 10, 16, 25)
night("Cowfee", ALTAR, 10, 22, 20) night("Cowfee", ALTAR, 10, 23, 9, true)
-- Ula'tek: no pulls on 11/5 and 11/6 (still raid nights, #1344), 11/26 and 11/27 typed off
for _, p in ipairs({ { 10, 29, 30, 1 }, { 10, 30, 28, 2 }, { 11, 12, 25, 2 }, { 11, 13, 20, 2.5 }, { 11, 19, 18 }, { 11, 20, 16 },
  { 12, 3, 22 }, { 12, 4, 18, 3 }, { 12, 10, 15 }, { 12, 11, 12 } }) do
  night("Cowfee", ULA, p[1], p[2], p[3], false, p[4])
end
-- the plan: 20 weeks, Mythic from week 3, the nights a boss; Thanksgiving off
local PLAN = { [NEK] = 3, [LE] = 2, [SENT] = 1, [VASH] = 2, [SSZ] = 2, [FANGS] = 2, [ALTAR] = 4, [ULA] = 6, [3379] = 3, [3513] = 4 }
local function makePlan(team)
  Prog:SetField("recap-s2", team, "weeks", 20)
  for id, n in pairs(PLAN) do Prog:SetBoss("recap-s2", team, id, 10, 20, n, "mythic") end
  Prog:SetOff("recap-s2", team, Prog.ParseOff("11/26/26-11/27/26 Thanksgiving", "2026-08-18", "2027-01-31"))
end
makePlan("Cowfee")

-- the page ------------------------------------------------------------------------------------------------------------------
-- this harness's plan card is Against plan's Whole plan (#1345 made Per boss the default; run_season_perboss.js checks
-- both modes on this season)
CRT.db.seasonStats.againstPlan = "plan"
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
local RC, PP = CRT.SeasonProgressRecap, CRT.SeasonProgressPage
check(RC ~= nil, "CRT.SeasonProgressRecap")
local pf = mock()
pages.seasonstats.build(pf)
S.view.season.opts.set("recap-s2")
S.view.group.opts.set("mythic")
S.tabs.buttons.progress.scripts.OnClick(S.tabs.buttons.progress)
local V = PP.view
V.scope.opts.set("Cowfee")
local r = V.recap
check(r ~= nil, "the tab has the recap's parts")

-- 1. The sub-tab --------------------------------------------------------------------------------------------------------------
check(V.subTabs.recap ~= nil, "a third sub-tab")
eq(type(V.subTabs.recap.text) == "table" and V.subTabs.recap.text.text or V.subTabs.recap.text, "Recap", "named Recap")
local rp = V.subTabs.recap.point
check(rp and rp[4] > V.subTabs.kills.point[4] and V.subTabs.kills.point[4] > V.subTabs.chart.point[4], "after First kills")
local subRight = 8 + V.subTabs.chart.w + V.subTabs.kills.w + V.subTabs.recap.w + 2 * UI.TAB_GAP
check(not r.area.shown and not r.leaveOff.shown and not r.showPlan.shown, "on Chart: no cards and no switches")
V.subTabs.recap.scripts.OnClick(V.subTabs.recap)
eq(PP.state.sub, "recap", "Recap picked")
check(r.area.shown and r.leaveOff.shown and r.showPlan.shown and r.leaveOff.label.shown, "the cards and the switches show")
check(not V.chartBox.shown and not V.table.box.shown and not V.cards.plan.shown and not V.summaryText.shown and not V.show.shown, "no chart, table, cards, summary or Show")
check(not V.status.shown and not V.use.shown, "no status row: the card takes the room")
eq(plain(r.leaveOff.label.text) .. "|" .. plain(r.showPlan.label.text), "Leave out off nights|Show the plan", "the switches")
check(helps["Leave out off nights"] and helps["Leave out off nights"]:find("striped", 1, true), "Leave out off nights has its (?)")
check(r.showPlan.point[2] + 26 + 2 + r.showPlan.label:GetStringWidth() <= UI.PAGE_W - 8 + 0.01, "the switches end inside the page")
check(r.leaveOff.right <= r.showPlan.point[2] and r.leaveOff.point[2] >= subRight, "right of the sub-tabs, side by side")
check(r.leaveOff.point[3] <= -68 and r.leaveOff.point[3] - 26 >= -68 - 32, "on the sub-tab row")
check(r.area.point[3] < -68 - 24 and r.area.point[3] - r.area.h >= -UI.PAGE_H - 0.01 and r.area.point[2] >= 0 and r.area.point[2] + r.area.w <= UI.PAGE_W, "the card area under the row, inside the page")
eq(r.data.cards and table.concat(r.data.cards, " "), "open grind wall climb plan", "five cards")

-- 2. Each card's content ---------------------------------------------------------------------------------------------------------
local d = r.data
local open = RC.Content(d, "open")
eq(open.kicker, "Cowfee · Recap Season · Mythic", "the opening card's kicker: team, season, difficulty")
eq(open.big .. " " .. open.label, "7 of 10 bosses down", "7 of 10 bosses down")
eq(open.lines[1], "From Nek'zali the Soulcoiler on 09/04/26 to The Coiled Altar on 10/23/26 · 29 raid nights · 492 pulls", "the first and latest kill, the raid nights and pulls")
eq(#open.lines, 1, "one line under the headline")
eq(r.texts.big.text, "7 of 10", "drawn: the big number")
eq(r.texts.brand.text .. " | " .. r.texts.page.text, "Cowfee Raid Tools | 1 / 5", "the footer")
-- a panel per raid of the route, in its order
eq(#open.raids, 3, "a panel per raid")
local function panelText(p)
  local out = {}
  for _, b in ipairs(p.bosses) do out[#out + 1] = b.name .. "=" .. b.state .. ":" .. b.note end
  return p.name .. " " .. p.kills .. " [" .. table.concat(out, ", ") .. "]"
end
eq(panelText(open.raids[1]), "The First Raid 7 of 8 [Nek'zali the Soulcoiler=killed:09/04/26, The Lost Explorers=killed:09/12/26, Entombed Sentinels=killed:09/17/26, Vashnik the Malignant=killed:09/24/26, Sszorak=killed:10/01/26, The Twin Fangs=killed:10/08/26, The Coiled Altar=killed:10/23/26, Ula'tek=progress:204 pulls]", "the first raid: its kills with dates, the boss in progress with its pulls")
eq(panelText(open.raids[2]) .. " | " .. panelText(open.raids[3]), "The Second Raid 0 of 1 [Nymrissa Wavecaller=none:not pulled] | The Third Raid 0 of 1 [Kith'ix=none:not pulled]", "the other raids: not pulled")
eq(open.raids[1].next, "Next: Ula'tek · 204 pulls · furthest phase 3", "the raid in progress: the next boss, its pulls and furthest phase")
check(open.raids[2].next == nil and open.raids[3].next == nil, "no Next line on the others")
check(math.abs(open.raids[1].share - 7 / 8) < 0.001 and open.raids[2].share == 0, "the progress bars' shares")
check(not open.raids[1].dim and open.raids[2].dim and open.raids[3].dim, "the raids not started dimmed")
-- drawn: three panels, the big raid wider, the unstarted ones dimmed, all side by side inside the card
local P1, P2, P3 = r.panels[1], r.panels[2], r.panels[3]
check(P1 and P2 and P3 and P1.frame.shown and P2.frame.shown and P3.frame.shown, "drawn: three panels")
check(P1.frame.w > 2 * P2.frame.w and math.abs(P2.frame.w - P3.frame.w) < 0.01, "sized by boss count: the big raid wider")
check(P1.frame.alpha == 1 and P2.frame.alpha < 1 and P3.frame.alpha == P2.frame.alpha, "the unstarted raids dimmed")
check(P1.frame.point[2] + P1.frame.w < P2.frame.point[2] and P2.frame.point[2] + P2.frame.w < P3.frame.point[2] and P3.frame.point[2] + P3.frame.w <= r.w - 22 + 0.01, "side by side, inside the card's margins")
eq(P1.texts.title.text .. " | " .. P1.texts.kills.text .. " | " .. P1.texts.note8.text .. " | " .. P1.texts.next.text, "The First Raid | 7 of 8 | 204 pulls | Next: Ula'tek · 204 pulls · furthest phase 3", "drawn: the first panel's parts")
check(P1.texs.sq1.shown and P1.texs.sq8.shown and not (P1.texs.sq8T and P1.texs.sq8T.shown), "killed and in progress: filled squares")
check(not (P2.texs.sq1 and P2.texs.sq1.shown) and P2.texs.sq1T.shown and P2.texs.sq1L.shown, "not pulled: an outlined square")
check(P1.texs.fill.shown and math.abs(P1.texs.fill.w - P1.texs.track.w * 7 / 8) < 0.01 and not (P2.texs.fill and P2.texs.fill.shown), "the progress bar filled 7 of 8, none on the others")
check(P1.texts.name8.justify == "LEFT" and P1.texts.note8.justify == "RIGHT", "names left, notes right")
eq(r.texts.kicker.justify .. " " .. r.texts.big.justify .. " " .. r.texts.line1.justify, "CENTER CENTER CENTER", "the heading centred")
local grind = RC.Content(d, "grind")
eq(grind.kicker .. ": " .. grind.big .. " " .. grind.label, "The grind: 492 pulls", "the grind: every pull to a first kill, and so far on Ula'tek")
eq(grind.lines[1], "across 29 raid nights · holidays left out", "across the raid nights, off nights left out, nights with no pulls in")
eq(#grind.tiles, 3, "three tiles")
eq(grind.tiles[1].value .. " " .. grind.tiles[1].label, "41 Pulls to a kill, on average", "the average to a kill (288 / 7)")
eq(grind.tiles[2].value .. " " .. grind.tiles[2].label .. " " .. grind.tiles[2].note, "30 Most pulls in one night 10/02/26", "the most in a night with its date, the first of a tie")
eq(grind.tiles[3].value .. " " .. grind.tiles[3].label, "17 Pulls a raid night, on average", "the pulls a raid night (492 / 29)")
eq(grind.split, "The First Raid: 492 pulls", "the pulls by raid: only raids pulled")
local wall = RC.Content(d, "wall")
eq(wall.kicker, "The wall and the warm-up", "the wall card")
local function halfText(h) return h.title .. ": " .. h.big .. " " .. h.label .. ", " .. h.name .. ", " .. h.line end
eq(halfText(wall.halves[1]), "The wall: 102 pulls, The Coiled Altar, 5 raid nights · killed 10/23/26", "the wall")
eq(halfText(wall.halves[2]), "The warm-up: 6 pulls, Entombed Sentinels, 1 raid night · killed 09/17/26", "the warm-up")
eq(wall.barsTitle, "Pulls to each kill", "the bars' title")
local bars = {}
for _, b in ipairs(wall.bars) do bars[#bars + 1] = b.name .. "=" .. b.value end
eq(table.concat(bars, ", "), "The Coiled Altar=102, The Twin Fangs=52, Vashnik the Malignant=40, Sszorak=38, The Lost Explorers=30, Nek'zali the Soulcoiler=20, Entombed Sentinels=6", "a bar per kill, most pulls first")
check(wall.bars[1].share == 1 and math.abs(wall.bars[7].share - 6 / 102) < 0.001, "each as long as its pulls against the wall's")
local climb = RC.Content(d, "climb")
eq(climb.kicker, "The climb", "the climb card")
local cl = climb.climb
local names = {}
for _, b in ipairs(cl.rows) do names[#names + 1] = b.name .. "=" .. b.text end
eq(table.concat(names, ", "), "Nek'zali the Soulcoiler=20, The Lost Explorers=30, Entombed Sentinels=6, Vashnik the Malignant=40, Sszorak=38, The Twin Fangs=52, The Coiled Altar=102, Ula'tek=204", "a row per boss in kill order, then the one in progress, with its pulls alone (no so far, #1346)")
eq(#cl.cols .. " " .. #cl.marks, "29 0", "29 columns: the off nights left out, no stripes")
eq(cl.rows[2].col1 .. "-" .. cl.rows[2].col2 .. " " .. cl.rows[8].col1 .. "-" .. cl.rows[8].col2, "3-5 18-29", "Lost Explorers over Saturday's extra night; Ula'tek closes the gap")
-- the same bars as the staircase (Prog.Rows), not a second calculation
local rows, _, _, axis = Prog.Rows("recap-s2", "mythic", "Cowfee", Prog.Effective(Prog:Own("recap-s2", "Cowfee"), "recap-s2", "Cowfee"))
eq(axis[cl.cols[cl.rows[2].col2]].key .. " " .. axis[cl.cols[cl.rows[7].col2]].key, "2026-09-12 2026-10-23", "the bars end on the staircase's kill nights")
eq(cl.cols[cl.rows[2].col1], rows[2].actual.from, "and start where its bars start")
eq(d.grind.nights, Prog.Summary(rows, Prog.Effective(Prog:Own("recap-s2", "Cowfee"), "recap-s2", "Cowfee"), "mythic", axis).nights, "the grind's raid nights are Prog.Summary's")
local seen = {}
for _, b in ipairs(cl.rows) do seen[b.key] = (seen[b.key] or 0) + 1 end
check(cl.rows[1].key == RC.BAR_KEYS[1] and cl.rows[2].key == RC.BAR_KEYS[2] and cl.rows[7].key == RC.BAR_KEYS[1], "bar colours from the theme keys, cycled")
for _, b in ipairs(cl.rows) do check(CRT.PALETTE[b.key] ~= nil, "a theme key: " .. b.key) end
check(wall.bars[1].key == cl.rows[7].key and wall.bars[2].key == cl.rows[6].key, "the wall's bars in each kill's colour on the climb")
local plan = RC.Content(d, "plan")
eq(plan.kicker .. ": " .. plan.big .. " " .. plan.label, "Against the plan: 1 night behind the plan", "the plan card in raid nights")
eq(plan.labelKey, "warn", "behind in the warn colour")
eq(plan.lines[1], "Across 7 bosses · 3 bosses right on plan", "how many bosses were on their own plans")
eq(#plan.lines, 1, "one line under the headline")
local function planList(c)
  local out = {}
  for _, b in ipairs(c.list) do out[#out + 1] = b.name .. "=" .. b.diff .. "/" .. b.diffKey end
  return table.concat(out, ", ")
end
eq(planList(plan), "Nek'zali the Soulcoiler=1 under/good, The Lost Explorers=+1 night/warn, Entombed Sentinels=On plan/text, Vashnik the Malignant=+1 night/warn, Sszorak=On plan/text, The Twin Fangs=On plan/text, The Coiled Altar=+1 night/warn", "a row per killed boss with a plan: its own nights against its plan (Prog.BossDelta)")
-- the bars on one scale: the most nights, planned or taken (The Coiled Altar's 5)
check(math.abs(plan.list[7].nightsShare - 1) < 0.001 and math.abs(plan.list[7].planShare - 4 / 5) < 0.001 and math.abs(plan.list[3].planShare - 1 / 5) < 0.001, "the plan and actual bars share one scale")
check(plan.list[2].over and not plan.list[1].over, "over the plan marked")
eq(table.concat(plan.pills, " | "), "Biggest time sink: The Lost Explorers, 1 night over | Plan: 29 raid nights to Kith'ix", "the pills: the biggest overrun of its own planned nights (tied: the first), the plan's length")
check(not plan.pills[1]:find("Sszorak", 1, true), "never a boss late only because the ones before it ran long")
-- Per boss: the overruns summed, the same rows
local planB = RC.Content(RC.Data(PP.Compute(),{ against = "boss", labels = {} }), "plan")
eq(planB.big .. " " .. planB.label .. " | " .. planB.lines[1], "3 nights over the plan, boss by boss | Across 7 bosses · 3 bosses right on plan", "Per boss: the nights over, boss by boss")
eq(planList(planB), planList(plan), "the same rows in both modes")

-- 3. Flipping: arrows, dots, the wheel and the keys; it stops at the ends -----------------------------------------------------------
eq(r.index, 1, "it opens on the first card")
check(not r.prev.enabled and r.next.enabled, "Previous greyed on the first card")
local shownDots = 0
for _, dt in ipairs(r.dots) do if dt.shown then shownDots = shownDots + 1 end end
eq(shownDots, 5, "a dot per card")
check(r.dots[1].on and not r.dots[2].on, "the first dot marks the card shown")
r.next.scripts.OnClick(r.next)
eq(r.index .. " " .. r.key .. " " .. r.texts.page.text, "2 grind 2 / 5", "Next: the grind")
eq(r.texts.big.text, "492", "drawn: its number")
check(r.dots[2].on and not r.dots[1].on and r.prev.enabled, "its dot, Previous now on")
r.prev.scripts.OnClick(r.prev)
eq(r.index, 1, "Previous: back")
r.dots[4].scripts.OnClick(r.dots[4])
eq(r.key, "climb", "a dot goes to its card")
check(r.climb.shown and not r.texts.big.shown, "the climb drawn, no big number")
r.area.scripts.OnMouseWheel(r.area, -1)
eq(r.key, "plan", "the wheel down: next")
check(not r.next.enabled, "Next greyed on the last card")
r.area.scripts.OnMouseWheel(r.area, -1)
eq(r.key, "plan", "it stops at the last card")
check(not RC.Flip(r, 1), "and says it didn't move")
r.area.scripts.OnMouseWheel(r.area, 1)
eq(r.key, "climb", "the wheel up: back")
-- the keys
local propagate = {}
r.keys.SetPropagateKeyboardInput = function(_, v) propagate[#propagate + 1] = v end
r.keys.EnableKeyboard = function(self, v) self.keyboard = v end
r.keys.scripts.OnKeyDown(r.keys, "LEFT")
eq(r.key .. " " .. tostring(propagate[#propagate]), "wall false", "Left: back a card, the key kept from the game")
r.keys.scripts.OnKeyUp(r.keys)
eq(propagate[#propagate], true, "let through again once released")
r.keys.scripts.OnKeyDown(r.keys, "RIGHT")
eq(r.key, "climb", "Right: on")
r.keys.scripts.OnKeyDown(r.keys, "W")
eq(r.key .. " " .. tostring(propagate[#propagate]), "climb true", "any other key goes on to the game")
GetCurrentKeyBoardFocus = function() return V.off.box.edit end
r.keys.scripts.OnKeyDown(r.keys, "RIGHT")
eq(r.key .. " " .. tostring(propagate[#propagate]), "climb true", "an edit box has the keyboard: the arrows go to it")
GetCurrentKeyBoardFocus = function() return nil end
combat = true
local before = #propagate
r.keys.scripts.OnKeyDown(r.keys, "RIGHT")
r.keys.scripts.OnKeyUp(r.keys)
check(r.key == "climb" and #propagate == before, "in combat: no flip, and the keyboard is left alone")
r.area.scripts.OnShow(r.area)
check(#propagate == before, "nor taken in combat")
combat = false
r.area.scripts.OnShow(r.area)
check(r.keys.keyboard == true and propagate[#propagate] == true, "shown out of combat: it takes the keys, passing them on")
-- an arrow held as combat starts: the key frame is hidden, so nothing stays taken for the fight
check(RC.events.events.PLAYER_REGEN_DISABLED and RC.events.events.PLAYER_REGEN_ENABLED, "it listens for combat starting and ending")
check(r.keys.shown, "the key frame shows while the recap shows")
r.keys.scripts.OnKeyDown(r.keys, "LEFT")
eq(r.key .. " " .. tostring(propagate[#propagate]), "wall false", "an arrow taken")
combat = true
RC.events.scripts.OnEvent(RC.events, "PLAYER_REGEN_DISABLED")
check(not r.keys.shown, "combat starts before the key up: the key frame hides, taking no key")
before = #propagate
r.keys.scripts.OnKeyUp(r.keys)
r.area.scripts.OnShow(r.area)
check(not r.keys.shown and #propagate == before, "and stays hidden, untouched, in combat")
combat = false
RC.events.scripts.OnEvent(RC.events, "PLAYER_REGEN_ENABLED")
check(r.keys.shown and r.keys.keyboard == true and propagate[#propagate] == true, "combat over: shown again, passing keys on")
r.keys.scripts.OnKeyDown(r.keys, "LEFT")
eq(r.key, "grind", "and the arrows work again")
r.keys.scripts.OnKeyUp(r.keys)
for _ = 1, 2 do r.keys.scripts.OnKeyDown(r.keys, "RIGHT") r.keys.scripts.OnKeyUp(r.keys) end
eq(r.key, "climb", "back on the climb")
-- another sub-tab hides it
V.subTabs.chart.scripts.OnClick(V.subTabs.chart)
check(not r.keys.shown and r.keys.keyboard == false and propagate[#propagate] == true, "on Chart: the key frame hidden, the keyboard let go")
RC.events.scripts.OnEvent(RC.events, "PLAYER_REGEN_ENABLED")
check(not r.keys.shown, "combat ending doesn't show it while the recap is hidden")
V.subTabs.recap.scripts.OnClick(V.subTabs.recap)
check(r.keys.shown, "back on Recap: shown again")
-- the card kept while the data changes
PP.Refresh()
eq(r.key, "climb", "a redraw keeps the card shown")

-- 4. The switches ----------------------------------------------------------------------------------------------------------------
check(coreSrc:find("recapLeaveOff = true,", 1, true) and coreSrc:find("recapShowPlan = true,", 1, true), "Core.lua's defaults: both on")
check(RC.Setting("leaveOff") and RC.Setting("showPlan"), "on with nothing saved")
r.leaveOff.scripts.OnClick(r.leaveOff)
eq(CRT.db.seasonStats.recapLeaveOff, false, "Leave out off nights off: saved")
eq(r.key, "climb", "still on the climb")
local cl2 = r.data.climb
eq(#cl2.cols .. " " .. #cl2.marks, "31 1", "the climb: every night from the first bar's to the last, the off run marked")
eq(cl2.marks[1].kind .. " " .. cl2.marks[1].from .. "-" .. cl2.marks[1].to, "off 26-27", "Thanksgiving off; 11/5-11/6 (no pulls) not marked")
eq(cl2.rows[8].col1 .. "-" .. cl2.rows[8].col2, "18-31", "Ula'tek's bar runs over them")
local stripes, hatched = 0, 0
for _, col in ipairs(r.climb.marks) do if col.shown then stripes = stripes + 1 hatched = hatched + (col.hatched or 0) end end
check(stripes == 1 and hatched > 0, "drawn: one column, striped")
local DL = CRT.SeasonProgressChart.L
local function near(a, b) return math.abs(a - b) < 0.01 end
check(near(r.climb.marks[1].fill.colorTex[1], CRT.PALETTE.offNight[1]) and near(r.climb.marks[1].fill.colorTex[4], DL.offFillAlpha), "the column in the chart's grey, as faint")
check(near(r.climb.marks[1].lines[1].colorTex[1], CRT.PALETTE.offNight[1]) and near(r.climb.marks[1].lines[1].colorTex[4], DL.hatchAlpha), "its stripes too")
local offCol = r.climb.marks[1]
check(r.climb.marksLayer:GetFrameLevel() < r.climb.barsLayer:GetFrameLevel(), "the stripes under the bars")
check(math.abs(offCol.point[2] - (r.climb.nameW + 25 * r.climb.colW)) < 0.01 and math.abs(offCol.w - 2 * r.climb.colW) < 0.01, "over its two columns")
eq(RC.Content(r.data, "grind").lines[1], "across 31 raid nights · including 2 off nights", "the grind: including the off nights")
r.leaveOff.scripts.OnClick(r.leaveOff)
eq(CRT.db.seasonStats.recapLeaveOff, true, "on again: saved")
eq(#r.data.climb.cols .. " " .. RC.Content(r.data, "grind").lines[1], "29 across 29 raid nights · holidays left out", "and back")
for _, col in ipairs(r.climb.marks) do check(not col.shown, "no stripes left out") end
r.showPlan.scripts.OnClick(r.showPlan)
eq(CRT.db.seasonStats.recapShowPlan, false, "Show the plan off: saved")
eq(table.concat(r.data.cards, " "), "open grind wall climb", "no plan card")
eq(r.texts.page.text, "4 / 4", "the footer counts four")
r.showPlan.scripts.OnClick(r.showPlan)
eq(table.concat(r.data.cards, " "), "open grind wall climb plan", "Show the plan on: back")

-- 5. Text sizes: every card at 12 and 22 pt, nothing overlapping or under the footer -----------------------------------------------
local function laidOut(what)
  local bl = r.blocks
  check(#bl > 0, what .. ": parts placed")
  for i = 1, #bl do
    local a = bl[i]
    check(a.bottom >= r.footTop - 0.01, what .. ": part " .. i .. " above the footer (" .. a.bottom .. " >= " .. r.footTop .. ")")
    check(a.x >= 0 and a.x + a.w <= r.w + 0.01 and a.top <= 0, what .. ": part " .. i .. " inside the card")
    for j = i + 1, #bl do
      local b = bl[j]
      local xo = a.x < b.x + b.w - 0.01 and b.x < a.x + a.w - 0.01
      local yo = a.bottom < b.top - 0.01 and b.bottom < a.top - 0.01
      check(not (xo and yo), what .. ": parts " .. i .. " and " .. j .. " apart")
    end
  end
  check(r.footTop - (r.texts.brand.size * 1.2) >= -r.h - 0.01, what .. ": the footer inside the card")
end
for _, size in ipairs({ 12, 22 }) do
  TEXT_H, TEXT_PT = size, size
  for _, fn in ipairs(UI.fontListeners) do fn() end
  for i, key in ipairs(r.data.cards) do
    RC.Go(r, i)
    eq(r.key, key, size .. " pt: card " .. i)
    laidOut(size .. " pt, " .. key)
    if key == "open" or key == "grind" then
      check(r.texts.big.size >= math.floor(size * 2.6 * r.scale + 0.5) and r.texts.big.size > r.texts.kicker.size, size .. " pt, " .. key .. ": the big number is big (" .. r.texts.big.size .. ")")
    end
    check(r.scale >= RC.L.minScale and r.texts.brand.size >= 10, size .. " pt, " .. key .. ": never under the floor")
    check(not r.cramped, size .. " pt, " .. key .. ": no name squeezed")
    if size == 12 then
      eq(r.scale, 1, "12 pt, " .. key .. ": at its full size")
    end
    -- each card's own parts drawn
    if key == "open" then
      check(r.panels[1].frame.shown and r.panels[3].frame.shown and r.panels[1].texts.name8.shown, size .. " pt: the raid panels drawn")
    elseif key == "grind" then
      eq(r.texts.tileValue1.text .. " " .. r.texts.tileValue2.text .. " " .. r.texts.tileNote2.text .. " " .. r.texts.tileValue3.text, "41 30 10/02/26 17", size .. " pt: the tiles drawn")
      check(r.texs.rule.shown and r.texs.tile1.shown and r.texs.tile3.shown and r.texts.split.shown, size .. " pt: the rule, the tiles and the split")
      local t1, t3 = r.texs.tile1, r.texs.tile3
      check(math.abs((t1.point[2] - 22) - (r.w - 22 - (t3.point[2] + t3.w))) < 0.01, size .. " pt: the tiles centred")
      check(not r.panels[1].frame.shown, size .. " pt: no panels on the grind")
    elseif key == "wall" then
      check(r.texs.halfRule.shown and r.texts.halfBig1.text == "102" and r.texts.halfBig2.text == "6", size .. " pt: the two halves and the rule between")
      eq(r.texts.halfTitle1.text, "THE WALL", size .. " pt: the half's label in capitals")
      check(r.texs.bar1.shown and r.texs.bar7.shown and math.abs(r.texs.bar7.w - r.texs.bar1.w * 6 / 102) < 0.5, size .. " pt: the bars against the wall's")
      eq(r.texts.barCount1.text .. " " .. r.texts.barName1.text, "102 The Coiled Altar", size .. " pt: a bar's name and count")
    elseif key == "plan" then
      local p2, a2 = r.texs.plan2T, r.texs.actual2
      check(p2.shown and a2.shown and a2.point[3] < p2.point[3] and a2.key == "warn" and r.texs.actual1.key == "accent", size .. " pt: the outlined plan over the solid actual, over the plan in warn")
      check(math.abs(r.texs.actual7.w - r.texs.plan7T.w * 5 / 4) < 0.5, size .. " pt: on one scale")
      eq(r.texts.planDiff2.text .. " " .. r.texts.planDiff1.text, "+1 night 1 under", size .. " pt: the differences")
      local shownPills = 0
      for _, pl in ipairs(r.pills) do if pl.shown then shownPills = shownPills + 1 end end
      eq(shownPills, 2, size .. " pt: two pills")
    end
  end
  check(r.prev.h == math.ceil(size * 1.2) + 8, size .. " pt: the arrows a line high")
  check(r.nav.point[3] <= -r.h and r.area.point[3] - r.h - 8 - r.prev.h >= -UI.PAGE_H - 0.01, size .. " pt: the row under the card, inside the page")
end
-- (#1346: at 22 pt the opening card's raid panels need it to step down, so the full size is checked at 12 pt above)
RC.Go(r, 1)
check(r.scale < 1 and r.texts.big.size >= math.floor(22 * 2.6 * r.scale + 0.5), "22 pt: the opening card stepped down to fit its panels, every size together")
RC.Go(r, 4)
local fitted = 0
for i, bar in ipairs(r.climb.bars) do
  if bar.shown then
    local num = r.climb.numbers[i]
    check(num.shown and num.inside and (num:GetStringWidth() <= bar.w - 2 + 0.01 or num.fontSize == math.max(10, num.size - 4)), "22 pt: bar " .. i .. "'s number is on its bar, fitting or at the smallest size")
    if num.inside then fitted = fitted + 1 end
  end
end
check(fitted >= 6, "most numbers centred in their bars (" .. fitted .. ")")
local shrunk = 0
for i, bar in ipairs(r.climb.bars) do
  local num = r.climb.numbers[i]
  if bar.shown and num.inside and num.fontSize < num.size then shrunk = shrunk + 1 end
end
check(shrunk >= 1, "a number in a narrow bar steps down in size to stay inside (" .. shrunk .. ")")
TEXT_H, TEXT_PT = 12, 12
for _, fn in ipairs(UI.fontListeners) do fn() end

-- 6. Colours: theme keys, a tint per card, repainted on a theme change ---------------------------------------------------------------
RC.Go(r, 1)
local tint1 = r.tint
RC.Go(r, 2)
check(r.tint ~= tint1 and r.tint.key ~= tint1.key, "each card its own tint")
for _, t in ipairs(RC.CARD_TINTS) do check(CRT.PALETTE[t.key] ~= nil, "a theme key: " .. t.key) end
check(r.back.gradient and r.back.gradient[1] == "VERTICAL" and r.back.gradient[3].a > r.back.gradient[2].a, "a soft gradient, strongest at the top")
for _, theme in ipairs({ "midnight", "nitro", "cowfee", "blizzard" }) do
  UI.SwitchTheme(theme)
  local c = CRT.PALETTE[r.tint.key]
  check(near(r.back.gradient[3].r, c[1]) and near(r.back.gradient[3].g, c[2]), theme .. ": the card repainted")
  check(near(r.texts.big.color[1], CRT.PALETTE.heading[1]), theme .. ": the big number in the heading colour")
end
RC.Go(r, 4)
UI.SwitchTheme("midnight")
local bar1 = r.climb.bars[1]
check(near(bar1.colorTex[1], CRT.PALETTE[bar1.key][1]), "the bars repainted")
-- the new parts repaint too: the panels, their squares and bars, the tiles, the wall's bars, the plan's rows
RC.Go(r, 1)
local function painted(t, key, what) check(t and t.colorTex and near(t.colorTex[1], CRT.PALETTE[key][1]) and near(t.colorTex[3], CRT.PALETTE[key][3]), what) end
for _, theme in ipairs({ "nitro", "cowfee" }) do
  UI.SwitchTheme(theme)
  painted(r.panels[1].texs.back, "surface", theme .. ": a panel's background")
  painted(r.panels[1].texs.fill, "accent", theme .. ": its progress bar")
  painted(r.panels[1].texs.sq8, "warn", theme .. ": the amber square")
  painted(r.panels[2].texs.sq1T, "muted", theme .. ": the outlined square")
  check(near(r.panels[1].texts.note8.color[1], CRT.PALETTE.warn[1]), theme .. ": the pulls so far in warn")
end
RC.Go(r, 2)
UI.SwitchTheme("midnight")
painted(r.texs.tile1, "surface", "midnight: a tile")
painted(r.texs.rule, "accent", "midnight: the rule")
RC.Go(r, 3)
UI.SwitchTheme("nitro")
painted(r.texs.bar1, r.texs.bar1.key, "nitro: the wall's bars")
RC.Go(r, 5)
UI.SwitchTheme("cowfee")
painted(r.texs.actual2, "warn", "cowfee: over the plan in warn")
painted(r.texs.plan2T, "muted", "cowfee: the plan's outline")
UI.SwitchTheme("blizzard")
RC.Go(r, 1)

-- 7. Cards skipped ------------------------------------------------------------------------------------------------------------------
do
  local function dataFor(team, opts)
    local plan = Prog:InUse("recap-s2", team)
    local eff = Prog.Effective(plan, "recap-s2", team)
    local rws, slots, gp, ax = Prog.Rows("recap-s2", "mythic", team, eff)
    return RC.Data({ plan = plan, eff = eff, rows = rws, slots = slots, gp = gp, axis = ax, group = "mythic" }, opts or { labels = {} })
  end
  -- no kills: Pug has Ula'tek pulls only
  night("Pug", ULA, 10, 29, 7, false, 2)
  local dn = dataFor("Pug")
  eq(table.concat(dn.cards, " "), "open grind climb", "no kills: no wall, no plan")
  local o = RC.Content(dn, "open")
  eq(o.big .. " " .. o.label .. " | " .. o.lines[1], "10 bosses to go | 21 raid nights · 7 pulls", "no kills: bosses to go, the raid nights and pulls")
  eq(#o.lines, 1, "no kill line")
  eq(o.raids[1].kills .. " | " .. o.raids[1].next, "0 of 8 | Next: Ula'tek · 7 pulls · furthest phase 2", "no kills: the boss in progress on its raid's panel")
  check(not o.raids[1].dim and o.raids[2].dim, "a raid pulled with no kill yet: not dimmed")
  -- one kill
  night("Pug", NEK, 9, 3, 4, true)
  local d1 = dataFor("Pug")
  eq(table.concat(d1.cards, " "), "open grind wall climb", "one kill: the wall card, no plan")
  local w1 = RC.Content(d1, "wall")
  eq(#w1.halves .. " " .. w1.halves[1].name .. " " .. #w1.bars, "1 Nek'zali the Soulcoiler 1", "one kill: the wall only, one bar")
  eq(RC.Content(d1, "open").lines[1], "Nek'zali the Soulcoiler down on 09/03/26 · 21 raid nights · 11 pulls", "one kill: its date")
  -- no plan at all, and a plan with Show the plan off
  eq(dataFor("Pug").plan, nil, "no plan: nothing to compare")
  local doff = dataFor("Cowfee", { showPlan = false, labels = {} })
  eq(table.concat(doff.cards, " "), "open grind wall climb", "Show the plan off: no plan card")
  -- nothing pulled at all: the opening card alone
  eq(table.concat(dataFor("Alt Team").cards, " "), "open", "nothing pulled: the opening card alone")
  eq(RC.Content(dataFor("Alt Team"), "open").big, "10", "ten to go")
  -- a plan no boss ran over: ahead, and no time sink line
  makePlan("Pug")
  local pl = RC.Content(dataFor("Pug"), "plan")
  eq(pl.lines[1] .. " | " .. planList(pl), "Across 1 boss · none right on plan | Nek'zali the Soulcoiler=2 under/good", "one boss, under its plan")
  eq(#pl.pills .. " " .. pl.pills[1], "1 Plan: 29 raid nights to Kith'ix", "no boss over its planned nights: no time sink pill")
  -- a plan, but no boss with a plan killed: no plan card
  Prog:SetBoss("recap-s2", "Pug", NEK, nil, nil, nil, "mythic")
  eq(table.concat(dataFor("Pug").cards, " "), "open grind wall climb", "no boss with a plan killed: no plan card")
end

-- 8. A raider's recap from a received plan ----------------------------------------------------------------------------------------
do
  -- the leader's plan for Night Shift (a team the raider doesn't have), with kills typed in, the off range and the days
  local lead = { weeks = 16, perWeek = 2, days = { 5, 6 }, off = Prog.ParseOff("11/26/26-11/27/26 Thanksgiving", "2026-08-18", "2027-01-31"),
    groups = { mythic = { startWeek = 3, bosses = { [NEK] = { low = 10, high = 20, nights = 2 }, [LE] = { low = 20, high = 30, nights = 2 } },
      kills = { [NEK] = { at = Prog.KillTime("2026-09-04"), pulls = 20, nights = 2 }, [LE] = { at = Prog.KillTime("2026-09-12"), pulls = 30, nights = 3 },
        [SENT] = { at = Prog.KillTime("2026-09-17"), pulls = 6 } } } } }
  local text = Prog.Serialise(Prog.Effective(lead, "recap-s2", "Night Shift"))
  CRT.db.late.days = { [2] = true, [3] = true } -- the raider's own schedule: Monday and Tuesday
  local leaderCounters = CRT.db.seasonStats.bosses
  CRT.db.seasonStats.bosses = {} -- and none of the leader's pulls
  check(Prog:Receive("recap-s2", "Night Shift", text, "Lead"), "the raider keeps the leader's plan")
  V.scope.opts.set("Night Shift")
  PP.SelectSub("recap")
  PP.Refresh()
  local rd = r.data
  local o = RC.Content(rd, "open")
  eq(o.kicker .. " | " .. o.big, "Night Shift · Recap Season · Mythic | 3 of 10", "the team's recap: its kills from the plan")
  check(o.lines[1]:find("From Nek'zali the Soulcoiler on 09/04/26 to Entombed Sentinels on 09/17/26 · ", 1, true) == 1, "their dates (" .. o.lines[1] .. ")")
  eq(RC.Content(rd, "wall").halves[1].name .. " " .. RC.Content(rd, "wall").halves[2].name, "The Lost Explorers Entombed Sentinels", "the wall and warm-up from the typed pulls")
  eq(RC.Content(rd, "grind").tiles[2].value .. " " .. tostring(RC.Content(rd, "grind").tiles[2].note), "- nil", "no nights recorded: Most pulls in one night is -, no date")
  -- the leader's raid days and off nights, not the raider's schedule: Saturday 9/12 an extra night, Thanksgiving left out
  local ax = rd.climb
  eq(r.data.labels.team, "Night Shift", "labels from the tab")
  local lastLE = ax.cols[ax.rows[2].col2]
  local eff = Prog.Effective(Prog:InUse("recap-s2", "Night Shift"), "recap-s2", "all")
  eq(table.concat(eff.days, ",") .. " " .. #eff.off, "5,6 1", "the plan's raid days and off range")
  local _, _, _, nax = Prog.Rows("recap-s2", "mythic", "all", eff)
  eq(nax[lastLE].key, "2026-09-12", "the Saturday kill on its extra night, on the leader's Thursday and Friday columns")
  check(rd.plan ~= nil and table.concat(rd.cards, " ") == "open grind wall climb plan", "the plan card from the received plan")
  CRT.db.late.days = { [5] = true, [6] = true }
  CRT.db.seasonStats.bosses = leaderCounters
  V.scope.opts.set("Cowfee")
end

-- 9. The .toc, the wording and the colours -------------------------------------------------------------------------------------------
local iC, iR, iP = tocSrc:find("SeasonStats\\\\ProgressionChart.lua", 1, true), tocSrc:find("SeasonStats\\\\ProgressionRecap.lua", 1, true), tocSrc:find("SeasonStats\\\\ProgressionPage.lua", 1, true)
check(iC and iR and iP and iC < iR and iR < iP, "ProgressionRecap.lua after the chart, before the page")
check(recapProgSrc:find("local TEXT = CRT.Locale", 1, true) ~= nil, "wording in a TEXT table")
check((helps["Season Stats"] or ""):find("Recap shows", 1, true), "the page's (?) names the Recap")
check(not recapProgSrc:find("%x%x%x%x%x%x\\""), "no colours of its own")
for _, name in ipairs({ "Nek", "Midnight", "Explorers", "Ula", "Abyss", "Grotto", "First Raid" }) do check(not recapProgSrc:find(name, 1, true), "no season facts: " .. name) end
-- the raid's name spelled right (#1346), its key unchanged (saved data keys on it)
check(s2Src:find('name = "The Venomous Abyss"', 1, true) ~= nil, "The Venomous Abyss")
check(not s2Src:find("Venemous", 1, true), "no Venemous left")
check(s2Src:find('key = "midnight-s2",', 1, true) ~= nil, "the raid's key stays midnight-s2")

-- 10. Raids that don't count toward Cutting Edge: left out of Progression, kept everywhere else ----------------------------
do
  local _, s2Raid2 = s2Src:find('key = "midnight-s2-raid2",', 1, true)
  local _, s2Raid3 = s2Src:find('key = "midnight-s2-raid3",', 1, true)
  local flag2 = s2Raid2 and s2Src:find("progression = false,", s2Raid2, true)
  local flag3 = s2Raid3 and s2Src:find("progression = false,", s2Raid3, true)
  check(flag2 and flag2 < s2Raid3 and flag3 and not s2Src:sub(1, s2Raid2):find("progression = false", 1, true), "Season 2: the two one-boss raids marked progression = false, the first raid not")
  local def = B.seasons["recap-s2"]
  def.raids[2].progression, def.raids[3].progression = false, false
  -- the full route stays for everything else (the Timeline, the Raid tab, alerts and notes)
  eq(#B:Route("recap-s2") .. " " .. #B:RouteList("recap-s2"), "3 10", "the route keeps all three raids")
  eq(#S:Rows("recap-s2", "mythic", "Cowfee"), 10, "the Raid tab's rows still list all ten bosses")
  eq(#B:ProgressionRoute("recap-s2") .. " " .. B:ProgressionRoute("recap-s2")[1].raid.name, "1 The First Raid", "Progression's route: the first raid only")
  local pr = Prog.Rows("recap-s2", "mythic", "Cowfee", Prog.Effective(Prog:Own("recap-s2", "Cowfee"), "recap-s2", "Cowfee"))
  local names = {}
  for _, row in ipairs(pr) do names[#names + 1] = row.name end
  check(#pr == 8 and not table.concat(names, ","):find("Nymrissa", 1, true) and not table.concat(names, ","):find("Kith'ix", 1, true), "no rows for the two (" .. table.concat(names, ",") .. ")")
  -- the dev's own boss order keeps the shipped flag (by the raid's key)
  CRT.db.dev = { bossRoute = { ["recap-s2"] = { { key = "rc1", name = "The First Raid", bosses = { 3470, 3497, 3445, 3455, 3420, 3421, 3429, 3492 } },
    { key = "rc2", name = "The Second Raid", bosses = { 3379, 3513 } } } } }
  eq(#B:ProgressionRoute("recap-s2"), 1, "under the dev's own order too")
  CRT.db.dev = nil
  -- the tab and the recap follow
  PP.SelectSub("recap")
  PP.Refresh()
  local o = RC.Content(r.data, "open")
  eq(o.big .. " " .. o.label .. " | " .. #o.raids .. " " .. o.raids[1].kills, "7 of 8 bosses down | 1 7 of 8", "the recap: 7 of 8, one raid panel")
  check(r.panels[1].frame.shown and not r.panels[2].frame.shown and not r.panels[3].frame.shown, "drawn: one panel")
  local pl = RC.Content(r.data, "plan")
  eq(pl.pills[#pl.pills], "Plan: 22 raid nights to Ula'tek", "the plan's length: the eight bosses' nights, to the last of them")
  -- the plan's saved values for the two stay, unread
  local gp = Prog.GroupPlan(Prog:Own("recap-s2", "Cowfee"), "mythic")
  check(gp.bosses[3379] ~= nil and gp.bosses[3513] ~= nil, "their saved plan values kept")
  V.subTabs.chart.scripts.OnClick(V.subTabs.chart)
  check(not plain(V.summaryText.text):find("of 10", 1, true), "the Chart's summary line counts eight (" .. plain(V.summaryText.text) .. ")")
  -- nights with pulls only on the bosses left out: raided (no "no pulls recorded" suggestion, never skipped as off),
  -- but never an extra night; an entered kill of one makes no night either
  night("Side", NEK, 9, 3, 3) -- a Progression pull first, so the quiet nights are inferred
  night("Side", 3379, 9, 10, 4) -- Thursday: only the left-out raid
  night("Side", 3379, 9, 13, 4) -- Sunday, not a raid day
  night("Side", 3513, 9, 17, 2) -- Thursday, typed off below
  Prog:SetOff("recap-s2", "Side", Prog.ParseOff("9/17/26 Break", "2026-08-18", "2027-01-31"))
  Prog:SetKill("recap-s2", "Side", "mythic", 3513, Prog.KillTime("2026-09-19"), 5, 1) -- Saturday
  local effS = Prog.Effective(Prog:Own("recap-s2", "Side"), "recap-s2", "Side")
  local _, _, _, axS = Prog.Rows("recap-s2", "mythic", "Side", effS)
  local thu = axS[axS.byKey["2026-09-10"]]
  check(thu and thu.raided and not thu.quiet and not thu.skip, "a raid night with only left-out pulls: raided, no suggestion")
  local off = axS[axS.byKey["2026-09-17"]]
  check(off and off.off and off.raided and not off.skip, "an off night with only left-out pulls: raided, not left out")
  check(axS.byKey["2026-09-13"] == nil, "no extra night from left-out pulls alone")
  check(axS.byKey["2026-09-19"] == nil, "no extra night from a left-out boss's entered kill")
  local fri = axS[axS.byKey["2026-09-11"]]
  check(fri and fri.quiet, "a raid night with nothing at all is still a suggestion")
  -- a boss file missing from the route goes into the last raid that counts, not a left-out one
  B:Register({ encounterID = 3999, name = "Late Addition", season = "recap-s2" })
  local lastCounting = B:Route("recap-s2")[1].bosses
  eq(lastCounting[#lastCounting].name .. " " .. #B:Route("recap-s2")[3].bosses, "Late Addition 1", "a boss missing from the route: in the last raid that counts")
  B.bosses[3999].season = "test-retired" -- out of this season again
  def.raids[2].progression, def.raids[3].progression = nil, nil
end

-- 11. No gaps in the staircase (#1346): Alex's Season 2 shape, entered kills with Nights that reach back over extra nights
do
  B:Season({ key = "gap-s2", name = "Gap Season", order = 32, starts = { us = "2026-08-18", eu = "2026-08-19" },
    raids = { { key = "gp", name = "The Raid", bosses = { 9301, 9302, 9303, 9304, 9305, 9306 } } } })
  for i, n in ipairs({ "Gone A", "Gone B", "Gone C", "Gone D", "Gone E", "Gone F" }) do B:Register({ encounterID = 9300 + i, name = n, season = "gap-s2" }) end
  CRT.db.late.days = { [5] = true, [6] = true } -- Thursday and Friday
  Prog:SetField("gap-s2", "Cowfee", "weeks", 20)
  Prog:SetField("gap-s2", "Cowfee", "startWeek", 1, "mythic")
  Prog:SetOff("gap-s2", "Cowfee", Prog.ParseOff("+9/12/26 Push, +10/17/26 Push, +10/20/26 Push", "2026-08-18", "2027-01-31"))
  -- Vashnik's place killed Friday 10/2, Sszorak's 10/22 with 6 nights entered: counted back they'd cross the extra
  -- nights 10/20 and 10/17 and start on 10/9, leaving Thursday 10/8 uncovered
  for id, k in pairs({ [9301] = { "2026-09-04", 20, 3 }, [9302] = { "2026-09-12", 30, 3 }, [9303] = { "2026-09-18", 6, 2 },
    [9304] = { "2026-10-02", 40, 4 }, [9305] = { "2026-10-22", 38, 6 } }) do
    Prog:SetKill("gap-s2", "Cowfee", "mythic", id, Prog.KillTime(k[1]), k[2], k[3])
  end
  night("Cowfee", 9306, 10, 23, 5, false) -- the next boss pulled after the last kill
  local plan = Prog:Own("gap-s2", "Cowfee")
  local eff = Prog.Effective(plan, "gap-s2", "Cowfee")
  local rows, slots, gp, ax = Prog.Rows("gap-s2", "mythic", "Cowfee", eff)
  local kills = {}
  for _, row in ipairs(rows) do if row.actual and row.actual.killIndex then kills[#kills + 1] = row end end
  table.sort(kills, function(x, y) return x.actual.killIndex < y.actual.killIndex end)
  eq(#kills, 5, "five kills on the staircase")
  for i = 2, #kills do
    local prev, cur = kills[i - 1].actual, kills[i].actual
    check(cur.from == prev.to + 1 or cur.from == prev.to, "no gap: " .. kills[i].name .. " starts right after " .. kills[i - 1].name .. " (" .. ax[prev.to].key .. " then " .. ax[cur.from].key .. ")")
  end
  local e = kills[5].actual
  eq(ax[e.from].key, "2026-10-08", "Sszorak's place starts the night after the kill before it, Thursday 10/8")
  eq(e.nights .. " " .. tostring(e.nightsEntered), "6 true", "its entered Nights still the boss's nights, marked entered")
  local tblE = Prog.Table(rows, eff, slots, ax)[5]
  eq(tblE.nights .. " " .. tostring(tblE.nightsEntered), "6 true", "the table's Nights: as entered")
  check(rows[6].actual.from == e.to + 1 or rows[6].actual.from == e.to, "the boss in progress follows on")
  -- the recap's climb: every column from the first bar to the last has a bar over it
  local rd = RC.Data({ plan = plan, eff = eff, rows = rows, slots = slots, gp = gp, axis = ax, group = "mythic" }, { labels = {} })
  local c = rd.climb
  local covered = {}
  for _, b in ipairs(c.rows) do for j = b.col1, b.col2 do covered[j] = true end end
  local holes = {}
  for j = 1, #c.cols do if not covered[j] then holes[#holes + 1] = ax[c.cols[j]].key end end
  eq(table.concat(holes, ","), "", "the climb: no uncovered night")
  -- the tab's chart draws the same bars (the rows' runs)
  S.view.season.opts.set("gap-s2")
  S.view.group.opts.set("mythic")
  PP.SelectSub("chart")
  PP.Refresh()
  local drawn = {}
  for i = 1, #rows do local vr = V.rows[i] if vr and vr.bar and vr.bar.shown then drawn[#drawn + 1] = { x = vr.bar.point[2], w = vr.bar.w } end end
  table.sort(drawn, function(x, y) return x.x < y.x end)
  for i = 2, #drawn do
    check(drawn[i].x <= drawn[i - 1].x + drawn[i - 1].w + 0.01, "the chart: bar " .. i .. " starts where the one before it ends")
  end
  check(#drawn == 6, "the chart: six bars drawn, one per boss row (" .. #drawn .. ")")
  S.view.season.opts.set("recap-s2")
end
`);
