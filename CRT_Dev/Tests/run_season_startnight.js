// Season Stats > Progression's start night (#1361; CRT_Modules/SeasonStats/Progression.lua Prog.GroupPlan, Prog.StartIndex,
// Prog.Rows, Prog.Summary, Prog.Serialise and Prog.Parse, drawn by ProgressionChart.lua and edited on ProgressionPage.lua):
// a difficulty's plan starts on a raid night of its start week, not only the week. The case: Thursday and Friday raids,
// Heroic on Thu 9/10 and Mythic first on Fri 9/11 (week 4, its 2nd night); the first Mythic boss killed that Friday with
// the next boss pulled after it. Its bar starts on Friday (half the night, shared), the plan bars start there, Thursday is
// shaded like the weeks before, the summary names the night, Edit plan's Starts on dropdown lists the raid nights by
// week, a start night past the week's nights is clamped, and the plan text carries it both ways: a newer CRT reads an old
// plan as night 1, an older CRT (old_Progression_v4.lua) reads a new plan as before.
// Usage: node run_season_startnight.js <addon folder>
// Its start (the stand-ins, the test seasons, Progression.lua loaded) is season_progress_setup.js.
const fs = require('fs');
const path = require('path');
const runProgress = require('./season_progress_setup');
const oldSrc = fs.readFileSync(path.join(__dirname, 'old_Progression_v4.lua'), 'utf8');
runProgress(`
local OLD_SRC = [==[
${oldSrc}]==]
local IDS = { 9701, 9702, 9703 }
B:Season({ key = "sn-s2", name = "Start Night Season", order = 51, starts = { us = "2026-08-18", eu = "2026-08-19" },
  raids = { { key = "sn", name = "Raid SN", bosses = IDS } } })
for i, n in ipairs({ "Nek", "Vor", "Ash" }) do B:Register({ encounterID = IDS[i], name = n, season = "sn-s2" }) end
CRT.db.late.days = { [5] = true, [6] = true } -- Thursday and Friday
local NEK, VOR, ASH = 9701, 9702, 9703
local function rec(enc, m, d, h, mi, kill)
  S:Record({ encounterID = enc, name = "Boss", difficultyID = 16, startedAt = os.time({ year = 2026, month = m, day = d, hour = h, min = mi or 0, sec = 0 }), length = 200, kill = kill or false, deaths = {} })
end
-- Cowfee's Mythic: Nek pulled and killed on Fri 9/11, Vor pulled after it that night and on Thu 9/17, not killed
rec(NEK, 9, 11, 20, 0) rec(NEK, 9, 11, 20, 30, true)
rec(VOR, 9, 11, 21, 30) rec(VOR, 9, 17, 20, 0)
local function plan(startNight, extra)
  return { weeks = 16, perWeek = 2, off = extra, groups = { mythic = { startWeek = 4, startNight = startNight,
    bosses = { [NEK] = { low = 5, high = 5, nights = 1 }, [VOR] = { low = 10, high = 10, nights = 2 } }, kills = {} } } }
end
local function rowsOf(p)
  local eff = Prog.Effective(p, "sn-s2", "Cowfee")
  local rows, slots, gp, axis = Prog.Rows("sn-s2", "mythic", "Cowfee", eff)
  local byID = {}
  for _, r in ipairs(rows) do byID[r.encounterID] = r end
  return byID, axis, eff, gp, rows
end

-- 1. The saved field ------------------------------------------------------------------------------------------------------------
eq(Prog.GroupPlan(plan(nil), "mythic").startNight, 1, "no start night saved: the week's first (today's plans)")
eq(Prog.GroupPlan(plan(2), "mythic").startNight, 2, "a start night is read")
eq(Prog.GroupPlan(plan(5), "mythic").startNight, 2, "clamped to the plan's raid nights a week")
eq(Prog.GroupPlan({ groups = { mythic = { startWeek = 2, startNight = 9 } } }, "mythic").startNight, 7, "with no nights a week set, at most 7")
eq(Prog.GroupPlan({ groups = {} }, "nh").startNight, 1, "a difficulty with no plan: night 1")

-- 2. The Nek'zali case: the bars and the plan start on Fri 9/11 -----------------------------------------------------------------------
local r, axis, eff, gp, rows = rowsOf(plan(2))
local thu, fri = axis.byKey["2026-09-10"], axis.byKey["2026-09-11"]
eq(thu .. " " .. fri, "7 8", "week 4's Thursday and Friday are nights 7 and 8")
eq(Prog.StartIndex(axis, gp, eff), fri, "the plan starts on Friday 9/11")
local nek, vor = r[NEK].actual, r[VOR].actual
eq(nek.from .. "-" .. nek.to, fri .. "-" .. fri, "Nek's bar: Friday only, never the unpulled Thursday")
check(nek.fromPart == 0 and nek.toPart == 0.5, "the first half of Friday (Vor pulled after the kill)")
eq(vor.from .. "+" .. vor.fromPart, fri .. "+0.5", "Vor from the second half of Friday")
eq(nek.nights, 1, "Nek: one raid night")
eq(r[NEK].plan.from .. "-" .. r[NEK].plan.to, fri .. "-" .. fri, "Nek's plan bar starts on Friday")
eq(r[VOR].plan.from .. "-" .. r[VOR].plan.to, (fri + 1) .. "-" .. (fri + 2), "and Vor's after it")
local s = Prog.Summary(rows, eff, "mythic", axis)
eq(s.total, 25, "Fits counts the raid nights from Friday of week 4: 13 weeks of 2 less Thursday")
eq(s.startNight, 2, "the summary keeps the start night")
eq(Prog.Summary(rows, eff, "mythic").total, 25, "no axis: the same")
-- before: no start night is the week's first, as today
local r1, axis1, eff1, gp1 = rowsOf(plan(nil))
eq(Prog.StartIndex(axis1, gp1, eff1), thu, "no start night: Thursday, the week's first")
eq(r1[NEK].actual.from, thu, "and Nek's bar from Thursday, as before")
eq(Prog.StartIndex(nil, gp, eff), fri, "the scheduled nights alone: the same night")

-- 3. Clamping: a start night past the week's raid nights is its last; an extra night never moves it ----------------------------------------
local rc, axisC, effC, gpC = rowsOf({ weeks = 16, perWeek = 2, groups = { mythic = { startWeek = 4, startNight = 3, bosses = {}, kills = {} } } })
eq(gpC.startNight, 2, "3 with 2 nights a week: 2")
eq(Prog.StartIndex(axisC, gpC, effC), fri, "on the week's last raid night")
local extra = { { from = "2026-09-09", extra = true, label = "Push" } }
local rx, axisX, effX, gpX = rowsOf(plan(2, extra))
local wed = axisX.byKey["2026-09-09"]
check(wed and axisX[wed].extra, "an extra night on Wed 9/9")
eq(axisX[Prog.StartIndex(axisX, gpX, effX)].key, "2026-09-11", "night 2 is still Friday: the week's 2nd scheduled night")
local rX1, axisX1, effX1, gpX1 = rowsOf(plan(nil, extra))
eq(axisX1[Prog.StartIndex(axisX1, gpX1, effX1)].key, "2026-09-10", "night 1 is the week's first scheduled night, never the extra one (#1362)")
eq(rX1[NEK].plan.from, axisX1.byKey["2026-09-10"], "the plan bars start on Thursday, not the extra Wednesday")local nights = Prog.StartNights(axisX, 4)
eq(#nights .. " " .. axisX[nights[1]].key .. " " .. axisX[nights[2]].key, "2 2026-09-10 2026-09-11", "the week's start nights: its scheduled ones")

-- 4. The night's name -----------------------------------------------------------------------------------------------------------------
eq(Prog.NightLabel("2026-09-11"), "Fri 09/11", "a night's name: the day and the short date without the year")
eq(Prog.NightLabel("2026-09-10"), "Thu 09/10", "Thursday")

-- 5. The plan text --------------------------------------------------------------------------------------------------------------------
local OldCRT = setmetatable({}, { __index = CRT })
assert(load(OLD_SRC, "old_Progression_v4.lua"))("CowfeeRaidTools", OldCRT)
local Old = OldCRT.SeasonProgress
check(Old ~= nil and Old ~= Prog, "the older Progression loaded on its own")
local effOld = Prog.Effective(plan(nil), "sn-s2", "Cowfee")
eq(Prog.Serialise(effOld), Old.Serialise(effOld), "a plan starting on its week's first night: the same text as before, so its sent state holds")
local text = Prog.Serialise(eff)
check(text:find("smythic:2", 1, true) ~= nil, "the start night rides in the plan text (" .. text .. ")")
check(text:match("^v4;") ~= nil, "still a v4 text")
local back = Prog.Parse(text, "2026-08-18")
local bg = Prog.GroupPlan(back, "mythic")
eq(bg.startWeek .. " " .. bg.startNight, "4 2", "a newer CRT reads it back: week 4, night 2")
eq(Prog.GroupPlan(back, "nh").startNight, 1, "Normal/Heroic stays on night 1")
check(back.off == nil, "the start night is not an off night")
local withOff = Prog.Effective(plan(2, { { from = "2026-11-26", label = "Thanksgiving" } }), "sn-s2", "Cowfee")
local back2 = Prog.Parse(Prog.Serialise(withOff), "2026-08-18")
eq(#back2.off .. " " .. back2.off[1].label .. " " .. Prog.GroupPlan(back2, "mythic").startNight, "1 Thanksgiving 2", "beside an off night, both read")
local oldPlan, why = Old.Parse(text, "2026-08-18")
check(oldPlan ~= nil, "an older CRT reads the new text (" .. tostring(why) .. ")")
local og = oldPlan and Prog.GroupPlan(oldPlan, "mythic")
eq(og and (og.startWeek .. " " .. og.startNight .. " " .. tostring(oldPlan.off)), "4 1 nil", "as before: week 4 from its first night, no off nights")
eq(og and og.bosses[NEK].high, 5, "with the bosses")
local oldText = Old.Serialise(effOld)
local fromOld = Prog.Parse(oldText, "2026-08-18")
eq(Prog.GroupPlan(fromOld, "mythic").startNight, 1, "an old plan's text: night 1")
-- your own copy keeps it
CRT.db.longTerm.progression = { own = {}, shared = {}, use = {} }
Prog.DB().shared["sn-s2"] = { Cowfee = { plan = back, from = "Lead", at = 1 } }
local own = Prog:EnsureOwn("sn-s2", "Cowfee")
eq(Prog.GroupPlan(own, "mythic").startNight, 2, "Edit plan's copy of the team's plan keeps the start night")
Prog:SetStart("sn-s2", "Cowfee", "mythic", 5, 1)
eq(own.groups.mythic.startWeek .. " " .. tostring(own.groups.mythic.startNight), "5 nil", "night 1 saves no field (missing = 1)")
Prog:SetStart("sn-s2", "Cowfee", "mythic", 4, 2)
eq(own.groups.mythic.startWeek .. " " .. tostring(own.groups.mythic.startNight), "4 2", "SetStart saves the week and night")

-- 6. The tab: the shade, the summary and Starts on -------------------------------------------------------------------------------------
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
Prog.DB().shared["sn-s2"] = nil
Prog.DB().use["sn-s2"] = nil
local PP = CRT.SeasonProgressPage
local pf = mock()
pages.seasonstats.build(pf)
S.view.season.opts.set("sn-s2")
S.view.group.opts.set("mythic")
S.tabs.buttons.progress.scripts.OnClick(S.tabs.buttons.progress)
local V = PP.view
V.scope.opts.set("Cowfee")
local nightW = V.nightW
check(V.shade.shown and math.abs(V.shade.w - (fri - 1) * nightW) < 0.001, "the chart shades the weeks before and Thursday of week 4 (" .. tostring(V.shade.w) .. ")")
eq(V.startLabel.text, "Mythic starts W4 Fri", "the shade's name gives the night")
local nekRow
for _, row in ipairs(V.rows) do if row.data and row.data.name == "Nek" then nekRow = row end end
check(nekRow and math.abs(nekRow.bar.point[2] - ((V.nameW + 6) + (fri - 1) * nightW)) < 0.001 and math.abs(nekRow.bar.w - nightW / 2) < 0.001, "Nek's bar on the chart: half of Friday")
check(nekRow and math.abs(nekRow.plan.point[2] - ((V.nameW + 6) + (fri - 1) * nightW)) < 0.001, "and its plan bar from Friday")
check(V.status.text:find("Mythic starts W4 Fri 09/11.", 1, true) ~= nil, "the read-only summary names the night (" .. tostring(V.status.text) .. ")")
eq(PP.Summary(eff1, "mythic", axis1), "16 weeks, 2 raid nights a week, from 08/18/26. Mythic starts W4 Thu 09/10.", "night 1 is still named")
eq(PP.Summary(effX1, "mythic", axisX1), "16 weeks, 2 raid nights a week, from 08/18/26. Mythic starts W4 Thu 09/10.", "with an extra Wednesday before it: still named Thursday (#1362)")
eq(PP.Summary(Prog.Effective({ weeks = 16, perWeek = 2 }, "sn-s2", "Cowfee"), "nh", axis1), "16 weeks, 2 raid nights a week, from 08/18/26.", "a plan from the first night: no start")
-- the pop-out shades the same
V.pop.scripts.OnClick(V.pop)
local WP = CRT.SeasonProgressWindow.parts
check(WP.shade.shown and math.abs(WP.shade.w - (fri - 1) * WP.nightW) < 0.001, "the pop-out shades the same nights")
-- Edit plan: Starts on
V.edit.scripts.OnClick(V.edit)
local dd = V.start
check(dd and dd.shown and dd.label == "Starts on", "Edit plan shows Starts on")
check(dd.opts.labelWidth == 116 and dd.opts.maxHeight ~= nil, "the settings row's label width, a scrolling list")
check(helps["Starts on"] and helps["Starts on"]:find("raid night this difficulty", 1, true) and helps["Starts on"]:find("Nights before it are shaded", 1, true), "its (?) reworded")
local opts = dd.opts.options()
eq(opts[1].title and opts[1].label, "Week 1", "a heading per week")
eq(opts[2].label .. "|" .. opts[3].label, "Thu 08/20|Fri 08/21", "then its raid nights")
local w4
for i, o in ipairs(opts) do if o.title and o.label == "Week 4" then w4 = i end end
eq(opts[w4 + 2].key .. " " .. opts[w4 + 2].label .. " " .. opts[w4 + 2].closedText, "4:2 Fri 09/11 W4 · Fri 09/11", "Friday of week 4 shows W4 · Fri 9/11 when picked")
eq(#opts, 16 * 3, "16 weeks of a heading and 2 nights")
eq(dd.opts.get(), "4:2", "the plan's start is picked")
dd.opts.set("6:1")
local g6 = Prog.GroupPlan(Prog:Own("sn-s2", "Cowfee"), "mythic")
eq(g6.startWeek .. " " .. g6.startNight, "6 1", "picking Thu of week 6 saves it")
dd.opts.set("4:2")
eq(dd.opts.get(), "4:2", "and back to Friday of week 4")
`);
