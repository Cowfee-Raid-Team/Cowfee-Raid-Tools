// Season Stats > Progression > Recap (#1343; CRT_Modules/SeasonStats/ProgressionRecap.lua and its sub-tab in
// ProgressionPage.lua): each card's content from a season shaped like Alex's Season 2 (seven kills, the second on a
// Saturday, Ula'tek in progress with its furthest phase, two nights with no pulls that still count and one off range); the cards skipped
// (no kills, one kill, no plan, Show the plan off); the two switches (Leave out off nights changes the grind's night
// count and the climb's columns and stripes; Show the plan the plan card), saved with Core.lua's defaults; flipping by
// the arrows, the dots, the wheel and the Left and Right keys, stopping at the ends, never in combat or while typing;
// every card laid out at 12 and 22 pt with nothing overlapping or under the footer; a theme change repainting the card
// and the bars; and a raider's recap from a received plan (its kills, off nights and raid days).
// Usage: node run_season_progress_recap.js <addon folder>
// Its start (the stand-ins, the test seasons, Progression.lua loaded) is season_progress_setup.js.
const runProgress = require('./season_progress_setup');
runProgress(`
-- the season: ten bosses, Mythic from week 3; Thursday and Friday raids
local IDS = { 3470, 3497, 3445, 3455, 3420, 3421, 3429, 3492, 3379, 3513 }
local NAMES = { "Nek'zali the Soulcoiler", "The Lost Explorers", "Entombed Sentinels", "Vashnik the Malignant", "Sszorak",
  "The Twin Fangs", "The Coiled Altar", "Ula'tek", "Nymrissa Wavecaller", "Kith'ix" }
B:Season({ key = "recap-s2", name = "Recap Season", order = 30, starts = { us = "2026-08-18", eu = "2026-08-19" },
  raids = { { key = "rc", name = "Raid RC", bosses = IDS } } })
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
eq(open.lines[1], "From Nek'zali the Soulcoiler on 09/04/26 to The Coiled Altar on 10/23/26.", "the first and latest kill")
eq(open.lines[2], "Ula'tek is next: 204 pulls in, furthest phase 3.", "the boss in progress, its pulls and furthest phase")
eq(r.texts.big.text, "7 of 10", "drawn: the big number")
eq(r.texts.brand.text .. " | " .. r.texts.page.text, "Cowfee Raid Tools | 1 / 5", "the footer")
local grind = RC.Content(d, "grind")
eq(grind.kicker .. ": " .. grind.big .. " " .. grind.label, "The grind: 492 pulls", "the grind: every pull to a first kill, and so far on Ula'tek")
eq(grind.lines[1], "across 29 raid nights · holidays left out", "across the raid nights, off nights left out, nights with no pulls in")
eq(grind.stats[1].value .. " " .. grind.stats[1].label, "41 Pulls to a kill, on average", "the average to a kill (288 / 7)")
eq(grind.stats[2].value .. " " .. grind.stats[2].label, "30 on 10/02/26 Most pulls in one night", "the most in a night, the first of a tie")
local wall = RC.Content(d, "wall")
eq(wall.kicker, "The wall and the warm-up", "the wall card")
eq(wall.columns[1].title .. ": " .. wall.columns[1].name .. ", " .. table.concat(wall.columns[1].lines, ", "), "The wall: The Coiled Altar, 102 pulls · 5 raid nights, Killed 10/23/26", "the wall")
eq(wall.columns[2].title .. ": " .. wall.columns[2].name .. ", " .. table.concat(wall.columns[2].lines, ", "), "The warm-up: Entombed Sentinels, 6 pulls · 1 raid night, Killed 09/17/26", "the warm-up")
local climb = RC.Content(d, "climb")
eq(climb.kicker, "The climb", "the climb card")
local cl = climb.climb
local names = {}
for _, b in ipairs(cl.rows) do names[#names + 1] = b.name .. "=" .. b.text end
eq(table.concat(names, ", "), "Nek'zali the Soulcoiler=20, The Lost Explorers=30, Entombed Sentinels=6, Vashnik the Malignant=40, Sszorak=38, The Twin Fangs=52, The Coiled Altar=102, Ula'tek=204 so far", "a row per boss in kill order, then the one in progress, with its pulls")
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
local plan = RC.Content(d, "plan")
eq(plan.kicker .. ": " .. plan.big .. " " .. plan.label, "Against the plan: 1 night behind the plan", "the plan card in raid nights")
eq(plan.labelKey, "warn", "behind in the warn colour")
eq(plan.lines[1], "Ahead on Nek'zali the Soulcoiler: killed 1 night early", "the boss furthest ahead")
eq(plan.lines[2], "Biggest time sink: The Lost Explorers took 3 raid nights; the plan had 2", "the biggest overrun of its own planned nights (one over, tied with The Coiled Altar: the first)")
check(not plan.lines[2]:find("Sszorak", 1, true), "never a boss late only because the ones before it ran long")
eq(plan.pill, "Plan: 29 raid nights to Kith'ix", "the pill")
eq(#plan.lines, 2, "two highlights at most")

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
  end
  check(r.prev.h == math.ceil(size * 1.2) + 8, size .. " pt: the arrows a line high")
  check(r.nav.point[3] <= -r.h and r.area.point[3] - r.h - 8 - r.prev.h >= -UI.PAGE_H - 0.01, size .. " pt: the row under the card, inside the page")
end
RC.Go(r, 1)
eq(r.texts.big.size, math.floor(22 * 2.6 + 0.5), "22 pt: the opening card at its full size")
RC.Go(r, 4)
local fitted = 0
for i, bar in ipairs(r.climb.bars) do
  if bar.shown then
    local num = r.climb.numbers[i]
    check(num.shown and (not num.inside or num:GetStringWidth() <= bar.w - 8 + 0.01), "22 pt: bar " .. i .. "'s number fits or sits beside it")
    if num.inside then fitted = fitted + 1 end
  end
end
check(fitted >= 6, "most numbers centred in their bars (" .. fitted .. ")")
TEXT_H, TEXT_PT = 12, 12
for _, fn in ipairs(UI.fontListeners) do fn() end

-- 6. Colours: theme keys, a tint per card, repainted on a theme change ---------------------------------------------------------------
RC.Go(r, 1)
local tint1 = r.tint
RC.Go(r, 2)
check(r.tint ~= tint1 and r.tint.key ~= tint1.key, "each card its own tint")
for _, t in ipairs(RC.CARD_TINTS) do check(CRT.PALETTE[t.key] ~= nil, "a theme key: " .. t.key) end
local function near(a, b) return math.abs(a - b) < 0.01 end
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
  eq(o.big .. " " .. o.label .. " | " .. o.lines[1], "10 bosses to go | Ula'tek is next: 7 pulls in, furthest phase 2.", "no kills: bosses to go and the boss in progress")
  eq(#o.lines, 1, "no kill line")
  -- one kill
  night("Pug", NEK, 9, 3, 4, true)
  local d1 = dataFor("Pug")
  eq(table.concat(d1.cards, " "), "open grind wall climb", "one kill: the wall card, no plan")
  local w1 = RC.Content(d1, "wall")
  eq(#w1.columns .. " " .. w1.columns[1].name, "1 Nek'zali the Soulcoiler", "one kill: the wall only")
  eq(RC.Content(d1, "open").lines[1], "Nek'zali the Soulcoiler down on 09/03/26.", "one kill: its date")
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
  eq(#pl.lines .. " " .. pl.lines[1], "1 Ahead on Nek'zali the Soulcoiler: killed 2 nights early", "no boss over its planned nights: no time sink line")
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
  eq(o.lines[1], "From Nek'zali the Soulcoiler on 09/04/26 to Entombed Sentinels on 09/17/26.", "their dates")
  eq(RC.Content(rd, "wall").columns[1].name .. " " .. RC.Content(rd, "wall").columns[2].name, "The Lost Explorers Entombed Sentinels", "the wall and warm-up from the typed pulls")
  eq(RC.Content(rd, "grind").stats[2].value, "-", "no nights recorded: Most pulls in one night is -")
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
for _, name in ipairs({ "Nek", "Midnight", "Explorers", "Ula" }) do check(not recapProgSrc:find(name, 1, true), "no season facts: " .. name) end
`);
