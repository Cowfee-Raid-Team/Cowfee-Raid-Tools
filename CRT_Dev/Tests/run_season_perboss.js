// Season Stats > Progression's Against plan setting (#1345; Prog.AgainstMode, Prog.BossDelta and Prog.Summary's perBoss
// in CRT_Modules/SeasonStats/Progression.lua, drawn by ProgressionChart.lua, ProgressionPage.lua and
// ProgressionRecap.lua): Per boss compares each boss's own raid nights with the nights planned for it;
// Whole plan compares each kill with the night the plan had it, counting everything before it. On a season shaped
// like Alex's Season 2 (seven kills, The Lost Explorers running two nights long, so every later kill reads behind on
// the whole plan though most were on their own plans): the per-boss deltas, the card's sums and label, the table's
// wording for a kill and a boss in progress, the Chart's summary line and the Recap's plan card in both modes; the
// setting saved per player, Whole plan with nothing saved (Alex, 2026-12-19: the default), its one-time switch from the old Per boss default in Core.lua and the saved data sample.
// Usage: node run_season_perboss.js <addon folder>
// Its start (the stand-ins, the test seasons, Progression.lua loaded) is season_progress_setup.js.
const runProgress = require('./season_progress_setup');
const fs = require('fs');
const path = require('path');
// the saved data sample carries the new default, as Core.lua fills it in
const sample = fs.readFileSync(path.join(process.argv[2], 'CRT_Dev/Tests/fixtures/saved_s2_sample.lua'), 'utf8');
if (!/\["seasonStats"\] = \{\n\["againstMigrated"\] = 1,\n\["againstPlan"\] = "plan",/.test(sample.replace(/\r\n/g, '\n'))) {
  console.log('FAIL the saved data sample has seasonStats.againstPlan = "boss"');
  process.exitCode = 1;
}
runProgress(`
-- the season: ten bosses, Mythic from week 3; Thursday and Friday raids (as run_season_progress_recap.js)
local IDS = { 3470, 3497, 3445, 3455, 3420, 3421, 3429, 3492, 3379, 3513 }
local NAMES = { "Nek'zali the Soulcoiler", "The Lost Explorers", "Entombed Sentinels", "Vashnik the Malignant", "Sszorak",
  "The Twin Fangs", "The Coiled Altar", "Ula'tek", "Nymrissa Wavecaller", "Kith'ix" }
B:Season({ key = "pb-s2", name = "Per Boss Season", order = 31, starts = { us = "2026-08-18", eu = "2026-08-19" },
  raids = { { key = "pb", name = "Raid PB", bosses = IDS } } })
for i, id in ipairs(IDS) do B:Register({ encounterID = id, name = NAMES[i], season = "pb-s2" }) end
CRT.db.late.days = { [5] = true, [6] = true }
local function night(id, m, d, n, kill, after)
  for i = 1, n do
    local t = os.time({ year = 2026, month = m, day = d, hour = 20, min = (after or 0) + (i - 1) * 5, sec = 0 })
    S:Record({ encounterID = id, name = "Boss", difficultyID = 16, startedAt = t, length = 200, kill = kill and i == n or false, deaths = {} })
  end
end
local NEK, LE, SENT, VASH, SSZ, FANGS, ALTAR, ULA = 3470, 3497, 3445, 3455, 3420, 3421, 3429, 3492
night(NEK, 9, 3, 12) night(NEK, 9, 4, 8, true)
night(LE, 9, 10, 15) night(LE, 9, 11, 10)
night(LE, 9, 12, 5, true, 60) -- Saturday: an extra night
night(SENT, 9, 17, 6, true) night(VASH, 9, 17, 4, false, 60)
night(VASH, 9, 18, 20) night(VASH, 9, 24, 16, true)
night(SSZ, 9, 25, 25) night(SSZ, 10, 1, 13, true)
night(FANGS, 10, 2, 30) night(FANGS, 10, 8, 22, true)
night(ALTAR, 10, 9, 18) night(ALTAR, 10, 15, 30) night(ALTAR, 10, 16, 25)
night(ALTAR, 10, 22, 20) night(ALTAR, 10, 23, 9, true)
for _, p in ipairs({ { 10, 29, 30 }, { 10, 30, 28 }, { 11, 12, 25 }, { 11, 13, 20 }, { 11, 19, 18 }, { 11, 20, 16 },
  { 12, 3, 22 }, { 12, 4, 18 }, { 12, 10, 15 }, { 12, 11, 12 } }) do
  night(ULA, p[1], p[2], p[3])
end
-- the plan's nights a boss: The Lost Explorers planned at 1 (it took 3), Sszorak at 3 (it took 2)
local PLAN = { [NEK] = 2, [LE] = 1, [SENT] = 1, [VASH] = 2, [SSZ] = 3, [FANGS] = 2, [ALTAR] = 5, [ULA] = 6, [3379] = 3, [3513] = 4 }
Prog:SetField("pb-s2", "Cowfee", "weeks", 20)
for id, n in pairs(PLAN) do Prog:SetBoss("pb-s2", "Cowfee", id, 10, 20, n, "mythic") end
Prog:SetOff("pb-s2", "Cowfee", Prog.ParseOff("11/26/26-11/27/26 Thanksgiving", "2026-08-18", "2027-01-31"))

local function compute()
  local eff = Prog.Effective(Prog:Own("pb-s2", "Cowfee"), "pb-s2", "Cowfee")
  local rows, slots, gp, axis = Prog.Rows("pb-s2", "mythic", "Cowfee", eff)
  return { plan = Prog:Own("pb-s2", "Cowfee"), eff = eff, rows = rows, slots = slots, gp = gp, axis = axis, group = "mythic" }
end

-- 1. The setting: Whole plan with nothing saved, saved per player, the default in Core.lua and the sample ---------------
eq(CRT.db.seasonStats.againstPlan, nil, "nothing saved yet")
eq(Prog.AgainstMode(), "plan", "Whole plan with nothing saved")
check(coreSrc:find('againstPlan = "plan",', 1, true) ~= nil, "Core.lua's default: Whole plan")
local fired = 0
Prog:OnChange(function() fired = fired + 1 end)
Prog:SetAgainstMode("plan")
eq(CRT.db.seasonStats.againstPlan .. " " .. Prog.AgainstMode(), "plan plan", "Whole plan: saved under seasonStats")
check(fired > 0, "a change redraws (Prog:Fire)")
Prog:SetAgainstMode("nonsense")
eq(CRT.db.seasonStats.againstPlan, "boss", "anything else saves Per boss")
CRT.db.seasonStats.againstPlan = "old value"
eq(Prog.AgainstMode(), "plan", "an unknown saved value reads as Whole plan")
CRT.db.seasonStats.againstPlan = nil
-- the one-time switch (CRT.WholePlanOnce): the old default "boss" becomes "plan" once; a later Per boss pick stays
local wpSrc = coreSrc:match("function CRT%.WholePlanOnce%(db%).-\\nend")
check(wpSrc ~= nil, "Core.lua has CRT.WholePlanOnce")
CRT.WholePlanOnce = load("local CRT = ...\\nreturn function(db)" .. wpSrc:match("%(db%)(.*)"), "wp")(CRT)
local old = { seasonStats = { againstPlan = "boss" } }
check(CRT.WholePlanOnce(old) == true and old.seasonStats.againstPlan == "plan" and old.seasonStats.againstMigrated == 1, "migration: a saved Per boss is switched to Whole plan")
old.seasonStats.againstPlan = "boss"
check(CRT.WholePlanOnce(old) == false and old.seasonStats.againstPlan == "boss", "migration: never runs twice, a later Per boss pick survives")
local fresh = { seasonStats = { againstPlan = "plan" } }
check(CRT.WholePlanOnce(fresh) == false and fresh.seasonStats.againstPlan == "plan" and fresh.seasonStats.againstMigrated == 1, "migration: Whole plan stays")
check(CRT.WholePlanOnce({}) == false and CRT.WholePlanOnce(nil) == false, "migration: no seasonStats saved, nothing to do")
check(coreSrc:find("CRT.WholePlanOnce(CRTDB)", 1, true) ~= nil, "Core.lua runs it on load")
-- the rest of the file checks Per boss, so it is picked here (the default is Whole plan)
CRT.db.seasonStats.againstPlan = "boss"

-- 2. Per boss: each boss's own nights against its own plan ----------------------------------------------------------
local d = compute()
local tbl = Prog.Table(d.rows, d.eff, d.slots, d.axis)
local own, whole = {}, {}
for i = 1, 8 do
  local t = tbl[i]
  own[#own + 1] = t.own and (t.own.nights .. "/" .. t.own.planned .. "=" .. t.own.delta) or "-"
  whole[#whole + 1] = t.delta and tostring(t.delta) or "-"
end
eq(table.concat(own, " "), "2/2=0 3/1=-2 1/1=0 3/2=-1 2/3=1 2/2=0 5/5=0 12/6=-6", "per boss: nights/planned=delta (> 0 under), Ula'tek in progress too")
eq(table.concat(whole, " "), "0 -2 -2 -2 -1 -1 -1 -", "the whole plan: every kill after The Lost Explorers reads behind")
check(tbl[8].own and not tbl[8].own.killed and tbl[1].own.killed, "killed marked")
eq(tbl[9].own, nil, "a boss never pulled: none")
local s = Prog.Summary(d.rows, d.eff, d.group, d.axis)
local pb = s.perBoss
eq(pb.over .. " " .. pb.overBosses .. " " .. pb.under .. " " .. pb.underBosses .. " " .. pb.bosses, "3 2 1 1 7", "the sums: 3 nights over across 2 bosses, 1 under, 7 bosses compared (Ula'tek in progress left out)")
eq(s.against.delta, -1, "Whole plan still there: the latest kill 1 night behind")

-- 3. The drawing's words in both modes ------------------------------------------------------------------------------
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
local Dr, RC, PP = CRT.SeasonProgressChart, CRT.SeasonProgressRecap, CRT.SeasonProgressPage
local function column(mode)
  local out = {}
  for i = 1, 9 do out[#out + 1] = plain(Dr.TableCells(tbl[i], mode).against) end
  return table.concat(out, ", ")
end
eq(column("boss"), "On plan, 2 nights over, On plan, 1 night over, 1 night under, On plan, On plan, 6 nights over so far, ",
  "Per boss: the Against plan column")
eq(column("plan"), "On plan, 2 nights behind, 2 nights behind, 2 nights behind, 1 night behind, 1 night behind, 1 night behind, , ",
  "Whole plan: as before")
check(Dr.TableCells(tbl[2], "boss").against:find("|c", 1, true) and Dr.TableCells(tbl[5], "boss").against:find("|c", 1, true), "over and under in status colours")
check(Dr.TableCells(tbl[8], "boss").against:find("|c", 1, true), "past its plan so far: in the warn colour")
eq(plain(Dr.TableCells(tbl[2]).against), "2 nights over", "no mode given: the saved setting's (Per boss)")
-- a boss in progress within its plan
local within = { status = "progress", own = { planned = 14, nights = 12, delta = 2, killed = false } }
eq(Dr.TableCells(within, "boss").against, "12 of 14 nights so far", "in progress within its plan, plain")
eq(Dr.TableCells({ status = "progress", own = { planned = 1, nights = 1, delta = 0, killed = false } }, "boss").against, "1 of 1 night so far", "one planned night")
eq(plain(Dr.TableCells({ status = "progress", own = { planned = 2, nights = 3, delta = -1, killed = false } }, "boss").against), "1 night over so far", "one past")
-- the planned by column keeps the plan's dates in both modes
eq(Dr.TableCells(tbl[2], "boss").planned, Dr.TableCells(tbl[2], "plan").planned, "Planned by: the original plan's date either way")
-- the card
local v, l = Dr.PerBossCard(pb)
eq(plain(v) .. " | " .. l, "3 nights over plan | Across 2 bosses over · 1 night under elsewhere", "the card: overruns summed, the label")
check(v:find("|c", 1, true), "in a status colour")
v, l = Dr.PerBossCard({ over = 1, overBosses = 1, under = 0, underBosses = 0, bosses = 3 })
eq(plain(v) .. " | " .. l, "1 night over plan | Across 1 boss over", "none under: that part left out")
v, l = Dr.PerBossCard({ over = 0, overBosses = 0, under = 2, underBosses = 1, bosses = 3 })
eq(plain(v) .. " | " .. l, "On plan | 2 nights under", "none over: On plan (good), the nights under alone")
v, l = Dr.PerBossCard({ over = 0, overBosses = 0, under = 0, underBosses = 0, bosses = 3 })
eq(plain(v) .. " | " .. l, "On plan | Against plan", "all on plan: the card's name")
-- the summary line
local sumBoss, sumWhole = plain(Dr.SummaryLine(s, "boss")), plain(Dr.SummaryLine(s, "plan"))
check(sumBoss:find(" · Killed 7 of 10 · 3 nights over plan$") ~= nil, "Per boss: the summary line's last part (" .. sumBoss .. ")")
check(sumWhole:find(" · Killed 7 of 10 · 1 night behind$") ~= nil, "Whole plan: as before (" .. sumWhole .. ")")
local noKill = { planned = 5, total = 28, killed = 0, bosses = 10 }
eq(plain(Dr.SummaryLine(noKill, "boss")), "Plan 5 of 28 nights · Killed 0 of 10", "Per boss, nothing killed: no last part")

-- 4. The Recap's plan card in both modes ---------------------------------------------------------------------------------
local dB = RC.Data(d, { against = "boss", labels = {} })
local cB = RC.Content(dB, "plan")
eq(cB.kicker .. ": " .. cB.big .. " " .. cB.label, "Against the plan: 3 nights over the plan, boss by boss", "Per boss: the overruns summed")
eq(cB.labelKey, "warn", "in the warn colour")
-- (#1346: the highlights became a row per boss and pills, Alex's approved mockup)
eq(cB.lines[1], "Across 7 bosses · 4 bosses right on plan", "how many were on their own plans")
eq(#cB.lines, 1, "one line")
local function rows(c) local out = {} for _, b in ipairs(c.list) do out[#out + 1] = b.name .. "=" .. b.diff end return table.concat(out, ", ") end
eq(rows(cB), "Nek'zali the Soulcoiler=On plan, The Lost Explorers=+2 nights, Entombed Sentinels=On plan, Vashnik the Malignant=+1 night, Sszorak=1 under, The Twin Fangs=On plan, The Coiled Altar=On plan", "each killed boss against its own plan, as the table's Per boss column")
eq(cB.pills[1], "Biggest time sink: The Lost Explorers, 2 nights over", "the time sink, from Prog.BossDelta")
local cW = RC.Content(RC.Data(d, { against = "plan", labels = {} }), "plan")
eq(cW.big .. " " .. cW.label .. " | " .. #cW.lines .. " " .. cW.pills[1], "1 night behind the plan | 1 Biggest time sink: The Lost Explorers, 2 nights over", "Whole plan: its headline as before, the same time sink")
eq(rows(cW), rows(cB), "Whole plan: the same rows, each boss against its own plan")
eq(RC.Content(RC.Data(d, { labels = {} }), "plan").big, "3 nights", "no mode given: the saved setting's (Per boss)")
-- Per boss with none over: On plan, no time sink
for id, n in pairs({ [LE] = 3, [VASH] = 3 }) do Prog:SetBoss("pb-s2", "Cowfee", id, 10, 20, n, "mythic") end
local dOn = compute()
local cOn = RC.Content(RC.Data(dOn, { against = "boss", labels = {} }), "plan")
eq(cOn.big .. " " .. tostring(cOn.label) .. " | " .. table.concat(cOn.lines, " / ") .. " | " .. table.concat(cOn.pills, " / "), "On plan nil | Across 7 bosses · 6 bosses right on plan | Plan: 32 raid nights to Kith'ix", "none over: On plan, no time sink")
local sOn = Prog.Summary(dOn.rows, dOn.eff, "mythic", dOn.axis)
v, l = Dr.PerBossCard(sOn.perBoss)
eq(plain(v) .. " | " .. l, "On plan | 1 night under", "the card: On plan")
Prog:SetBoss("pb-s2", "Cowfee", ULA, 10, 20, 14, "mythic")
eq(Dr.TableCells(Prog.Table(compute().rows, dOn.eff, dOn.slots, dOn.axis)[8], "boss").against, "12 of 14 nights so far", "Ula'tek within its 14 planned nights")
for id, n in pairs({ [LE] = 1, [VASH] = 2, [ULA] = 6 }) do Prog:SetBoss("pb-s2", "Cowfee", id, 10, 20, n, "mythic") end

-- 5. On the tab: the cards, the table, the Chart's summary line and the Recap follow the setting -----------------------
local pf = mock()
pages.seasonstats.build(pf)
S.view.season.opts.set("pb-s2")
S.view.group.opts.set("mythic")
S.tabs.buttons.progress.scripts.OnClick(S.tabs.buttons.progress)
local V = PP.view
V.scope.opts.set("Cowfee")
eq(plain(V.summaryText.text):match("· ([^·]+)$"), "3 nights over plan", "Chart: the summary line, Per boss")
V.subTabs.kills.scripts.OnClick(V.subTabs.kills)
check(V.against.shown and V.against.opts.get() == "boss", "First kills: Against plan, Per boss")
eq(V.against.opts.options[1].label .. "|" .. V.against.opts.options[2].label, "Whole plan|Per boss", "the dropdown lists Whole plan first")
eq(plain(V.cards.against.value.text) .. " | " .. V.cards.against.label.text, "3 nights over plan | Across 2 bosses over · 1 night under elsewhere", "the card")
eq(V.cards.against.tip[2], "Each killed boss's raid nights against the nights the plan gave it.", "its tooltip")
eq(plain(V.table.rows[2].cells.against.text) .. " | " .. plain(V.table.rows[8].cells.against.text), "2 nights over | 6 nights over so far", "the table")
V.against.opts.set("plan")
eq(plain(V.cards.against.value.text) .. " | " .. V.cards.against.label.text, "1 night behind | Against plan", "Whole plan: the card as before")
eq(plain(V.table.rows[3].cells.against.text) .. "|" .. plain(V.table.rows[8].cells.against.text), "2 nights behind|", "the table as before")
V.subTabs.recap.scripts.OnClick(V.subTabs.recap)
eq(RC.Content(V.recap.data, "plan").big .. " " .. RC.Content(V.recap.data, "plan").label, "1 night behind the plan", "the Recap: Whole plan")
check(not V.against.shown, "Against plan only on First kills")
Prog:SetAgainstMode("boss")
eq(RC.Content(V.recap.data, "plan").big .. " " .. RC.Content(V.recap.data, "plan").label, "3 nights over the plan, boss by boss", "the Recap: Per boss, redrawn on the change")
V.subTabs.chart.scripts.OnClick(V.subTabs.chart)

-- 6. The wording and the saved data sample -----------------------------------------------------------------------------
check(progPageSrc:find('againstHelp = "Whole plan compares', 1, true) ~= nil, "the (?) in the page's TEXT table")
check(chartSrc:find('overPlan = "%s over plan"', 1, true) ~= nil, "the card's words in the chart's TEXT table")
for _, name in ipairs({ "Nek", "Explorers", "Sszorak", "Ula" }) do
  check(not progSrc:find(name, 1, true) and not chartSrc:find(name, 1, true) and not recapProgSrc:find(name, 1, true), "no season facts: " .. name)
end
`);
