// Season Stats > Progression's off nights, extra nights and nights with no pulls (#1342, #1344; CRT_Modules/SeasonStats/Progression.lua,
// ProgressionChart.lua, ProgressionPage.lua): typed entries read (dates, ranges, names, + for an extra night, lines
// that don't read and why, dates outside the season); the plan text (v4) round trip and older versions still read; the
// axis (scheduled nights, an extra night for a kill or pulls off the schedule or typed, a kill before 02:00 on the night
// before, off nights on scheduled nights only, nights with no pulls marked quiet only after the team's first recorded
// pull, in the past, on the Late Tracker schedule, and still counted since #1344: run_season_noraid.js has their list); plan bars and the staircase unbroken over off nights, counted in raid nights;
// Fits, Killed and Against plan in raid nights; the Lost Explorers case (a Saturday kill on a Thursday and Friday
// schedule); the Off nights box in Edit plan (saved, Read as, a line that doesn't read held red, Done stopped); the chart's
// hatched columns over the bars (none for a night with no pulls), extra night markers, off night names on the axis, week columns that follow
// the nights, and the row bands (every other row, a gradient under the lines and the bars).
// Usage: node run_season_offnights.js <addon folder>
// Its start (the stand-ins, the test seasons, Progression.lua loaded) is season_progress_setup.js.
const runProgress = require('./season_progress_setup');
runProgress(`
-- the seasons here start Tuesday 8/18; the schedule is Thursday and Friday
B:Season({ key = "off-s1", name = "Off Season One", order = 20, starts = { us = "2026-08-18", eu = "2026-08-19" },
  raids = { { key = "o1", name = "Raid O1", bosses = { 9301, 9302, 9303, 9304 } } } })
B:Season({ key = "off-s2", name = "Off Season Two", order = 21, starts = { us = "2026-08-18", eu = "2026-08-19" },
  raids = { { key = "o2", name = "Raid O2", bosses = { 9401, 9402, 9403 } } } })
for i, n in ipairs({ "One", "Two", "Three", "Four" }) do B:Register({ encounterID = 9300 + i, name = n, season = "off-s1" }) end
for i, n in ipairs({ "Ash", "Birch", "Cedar" }) do B:Register({ encounterID = 9400 + i, name = n, season = "off-s2" }) end
CRT.db.late.days = { [5] = true, [6] = true }
local function rec(team, enc, t, kill, diff)
  teamAnswer = team
  S:Record({ encounterID = enc, name = "Boss", difficultyID = diff or 16, startedAt = t, length = 200, kill = kill, deaths = {} })
  teamAnswer = "Cowfee"
end
local function axisOf(seasonKey, scope, plan)
  local eff = Prog.Effective(plan, seasonKey, scope)
  local slots = Prog.Slots(eff.perWeek, eff.start)
  return Prog.Axis(seasonKey, scope, eff, slots), eff, slots
end
local function keysOf(axis, from, to) local out = {} for i = from, to do out[#out + 1] = axis[i].key:sub(6) end return table.concat(out, " ") end

-- 1. Typed entries ---------------------------------------------------------------------------------------------------------
do
  local list, bad = Prog.ParseOff("11/26/26 Thanksgiving\\n12/24/26-1/1/27 Holiday break, 9/3/26\\n+9/12/26 Weekend push", "2026-08-18", "2026-12-07")
  eq(#list .. " " .. #bad, "3 1", "three entries read, one not: 1/1/27 is after the season")
  eq(bad[1] and (bad[1].line .. " " .. bad[1].why), "12/24/26-1/1/27 Holiday break after", "the range after the season's end, named")
  eq(list[1].from .. " " .. tostring(list[1].to) .. " " .. tostring(list[1].label), "2026-09-03 nil nil", "a date alone: one day, no name")
  check(list[2].extra and list[2].from == "2026-09-12" and list[2].label == "Weekend push" and list[2].to == nil, "+ is an extra night, with its name")
  eq(list[3].from .. " " .. list[3].label, "2026-11-26 Thanksgiving", "a date and a name")
  list, bad = Prog.ParseOff("12/24/26-1/1/27 Holiday break", "2026-08-18", "2027-01-31")
  eq(list[1].from .. " " .. list[1].to .. " " .. list[1].label, "2026-12-24 2027-01-01 Holiday break", "a range across the new year")
  list, bad = Prog.ParseOff("next week, 9/3/26x, 10/9/26-10/2/26, +9/12/26-9/13/26, 8/1/26, 13/45/26", "2026-08-18", "2027-01-31")
  local why = {}
  for _, b in ipairs(bad) do why[#why + 1] = b.why end
  eq(#list .. " " .. table.concat(why, ","), "0 bad,bad,order,range,before,bad", "lines that don't read, and why")
  list = Prog.ParseOff("11/26 Thanksgiving, 2/3 Late break", "2026-08-18", "2027-03-31")
  eq(list[1].from .. " " .. list[2].from, "2026-11-26 2027-02-03", "no year: the first after the season's start")
  list = Prog.ParseOff("2026-11-26 Year first; and | more " .. string.rep("x", 40), "2026-08-18", "2026-12-07")
  eq(list[1].label, "Year first and  more xxx", "a name loses ; and |, and is cut to 24 characters")
  eq(#list[1].label, Prog.OFF_LABEL_MAX, "at most " .. Prog.OFF_LABEL_MAX)
  local many = {}
  for i = 1, 45 do many[#many + 1] = string.format("2026-10-%02d", 1 + (i - 1) % 28) end
  list, bad = Prog.ParseOff(table.concat(many, "\\n"), "2026-08-18", "2026-12-07")
  eq(#list .. " " .. #bad .. " " .. bad[1].why, "40 5 many", "at most 40 entries")
  -- the text back, read again the same
  list = Prog.ParseOff("11/26/26 Thanksgiving, 12/1/26-12/3/26, +9/12/26 Push", "2026-08-18", "2026-12-07")
  local text = Prog.OffText(list)
  eq(text, "+09/12/26 Push\\n11/26/26 Thanksgiving\\n12/01/26-12/03/26", "as text, in date order")
  local again = Prog.ParseOff(text, "2026-08-18", "2026-12-07")
  eq(Prog.OffText(again), text, "and read back the same")
  check(Prog.CleanOff({ { from = "2026-10-09", to = "2026-10-02" }, { from = "nope" }, { from = "2026-10-09", to = "2026-10-09", label = "x" } })[2] == nil, "saved entries cleaned: a backward range and a bad date left out")
end

-- 2. The plan text (v4) ------------------------------------------------------------------------------------------------------
do
  local plan = { weeks = 16, perWeek = 2, off = { { from = "2026-11-26", label = "Thanksgiving" }, { from = "2026-12-24", to = "2027-01-01", label = "Holiday break" }, { from = "2026-09-12", extra = true } },
    groups = { mythic = { startWeek = 3, bosses = { [9301] = { low = 5, high = 5, nights = 2 } }, kills = {} } } }
  local text = Prog.Serialise(plan)
  eq(text, "v4;w16;n2;d;f2026-09-12:+:,2026-11-26:-:Thanksgiving,2026-12-24:2027-01-01:Holiday break;gnh:1;b;k;o;gmythic:3;b9301:5:5:2;k;o", "the off and extra nights in the text")
  local back = Prog.Parse(text, "2026-08-18")
  eq(Prog.OffText(back.off), Prog.OffText(plan.off), "read back")
  eq(Prog.Serialise(back), text, "a round trip gives the same text")
  local v3 = Prog.Parse("v3;w16;n2;gnh:1;b;k;o;gmythic:3;b9301:5:5:2;k;o")
  check(v3 and v3.off == nil and Prog.GroupPlan(v3, "mythic").bosses[9301], "a v3 plan still reads, with no off nights")
  eq((Prog.Parse("v4;w16;n2;gnh:1;b;k;o;gmythic:3;b;k;o")), nil, "a v4 text without its d and f parts isn't a plan")
  eq((Prog.Parse("v5;w16;n2;d;f;gnh:1;b;k;o;gmythic:3;b;k;o")), nil, "a newer version isn't read")
  local early = Prog.Parse("v4;w16;n2;d;f2026-07-01:-:Old,2026-08-15:-:Near;gnh:1;b;k;o;gmythic:3;b;k;o", "2026-08-18")
  eq(#early.off .. " " .. early.off[1].label, "1 Near", "received: an entry weeks before the season dropped, a few days before kept")
  -- saved: your own plan keeps them, the copy keeps them, and sending changes the plan's hash
  CRT.db.longTerm.progression = { own = {}, shared = {}, use = {} }
  Prog:SetOff("off-s1", "Cowfee", Prog.ParseOff("11/26/26 Thanksgiving", "2026-08-18", "2026-12-07"))
  eq(Prog.OffText(Prog:Own("off-s1", "Cowfee").off), "11/26/26 Thanksgiving", "Prog:SetOff saves them on your own plan")
  Prog:SetOff("off-s1", "Cowfee", {})
  eq(Prog:Own("off-s1", "Cowfee").off, nil, "an empty list clears them")
  CRT.db.longTerm.progression = { own = {}, shared = {}, use = {} }
end

-- 3. The axis: the Lost Explorers case ----------------------------------------------------------------------------------
-- Thursday and Friday raids, Mythic from week 4 (Thu 9/10 is night 7, Fri 9/11 night 8). The first kill is Fri 9/11;
-- the second is Sat 9/12 with 2 nights typed: an extra night on Saturday, its bar Fri 9/11 to Sat 9/12, 2 nights whole.
do
  local plan = { weeks = 16, perWeek = 2, groups = { mythic = { startWeek = 4, bosses = {}, kills = {
    [9301] = { at = Prog.KillTime("2026-09-11") }, [9302] = { at = Prog.KillTime("2026-09-12"), nights = 2 } } } } }
  local eff = Prog.Effective(plan, "off-s1", "Cowfee")
  local rows, slots, gp, axis = Prog.Rows("off-s1", "mythic", "Cowfee", eff)
  eq(axis.total, 33, "32 scheduled nights and one extra")
  eq(keysOf(axis, 7, 10), "09-10 09-11 09-12 09-17", "Saturday 9/12 is an extra night after Friday's")
  check(axis[9].extra and not axis[8].extra and axis[9].raided, "marked extra, with a kill on it")
  eq(axis.weeks[4].from .. "-" .. axis.weeks[4].to .. " " .. axis.weeks[5].from, "7-9 10", "week 4 has three nights")
  local one, two = rows[1].actual, rows[2].actual
  eq(one.from .. "-" .. one.to .. " " .. one.nights, "7-8 2", "the first kill: the start week's first night to its own")
  eq(two.from .. "-" .. two.to .. " " .. two.nights .. " " .. tostring(two.nightsEntered), "8-9 2 true", "the Saturday kill: Friday to Saturday, 2 nights, drawn whole")
  eq(os.date("%Y-%m-%d", Prog.NightTime(two.killIndex, eff, slots, axis)), "2026-09-12", "its night is Saturday's")
  local t = Prog.Table(rows, eff, slots, axis)
  eq(os.date("%m/%d", t[2].killAt) .. " " .. t[2].nights, "09/12 2", "the table: the real date, 2 nights")
  -- with no axis, a date off the schedule goes to the next raid night, never an earlier one
  eq(Prog.NightIndex("2026-09-12", eff, slots), 9, "no axis: Saturday is next Thursday's night (9)")
  eq(Prog.NightIndex("2026-09-12", eff, slots, axis), 9, "on the axis: its own extra night")
  eq(Prog.NightIndex("2026-09-13", eff, slots, axis), 10, "Sunday: the next raid night (Thursday 9/17)")
  eq(Prog.NightIndex("2026-08-01", eff, slots, axis), 1, "before the start: night 1")
end

-- 4. The 2:00 cutoff: a kill before it is the night before's ------------------------------------------------------------------
do
  rec("Pug", 9303, os.time({ year = 2026, month = 9, day = 26, hour = 1, min = 30, sec = 0 }), true)
  rec("Pug", 9304, os.time({ year = 2026, month = 10, day = 3, hour = 2, min = 30, sec = 0 }), true)
  local axis = axisOf("off-s1", "Pug", nil)
  check(axis.byKey["2026-09-26"] == nil and axis.byKey["2026-09-25"] and axis[axis.byKey["2026-09-25"]].raided, "a kill at Saturday 01:30: Friday's night, no extra night")
  check(axis.byKey["2026-10-03"] and axis[axis.byKey["2026-10-03"]].extra, "a kill at Saturday 02:30: an extra night on Saturday")
  eq(Prog.NIGHT_CUTOFF, 7200, "the cutoff is 02:00")
  eq(Prog.KillNight(os.time({ year = 2026, month = 10, day = 3, hour = 1, min = 59, sec = 0 })) .. " " .. Prog.KillNight(os.time({ year = 2026, month = 10, day = 3, hour = 2, min = 0, sec = 0 })), "2026-10-02 2026-10-03", "01:59 is Friday's, 02:00 Saturday's")
  local rows = Prog.Rows("off-s1", "mythic", "Pug", Prog.Effective(nil, "off-s1", "Pug"))
  eq(os.date("%Y-%m-%d", Prog.NightTime(rows[3].actual.killIndex, Prog.Effective(nil, "off-s1", "Pug"), Prog.Slots(2, "2026-08-18"), axis)), "2026-09-25", "the 01:30 kill's bar ends on Friday")
end

-- 5. Off nights, nights with no pulls and the counts ---------------------------------------------------------------------------
-- Alt Team in off-s2: first pull Thu 9/3 (night 5), Ash killed Fri 9/4 (6); Birch pulled Thu 9/10 (7), nothing Fri 9/11
-- (8: quiet, still a raid night), killed Thu 9/17 (9); nothing Fri 9/18 (10: quiet); a typed extra night Sat 9/19 (11);
-- off Thu 9/24 and Fri 9/25 (12, 13). Before #1344 the quiet nights were left out of the counts; now only typed off
-- nights are.
do
  rec("Alt Team", 9401, at(9, 3), false)
  rec("Alt Team", 9401, at(9, 4), true)
  rec("Alt Team", 9402, at(9, 10), false)
  rec("Alt Team", 9402, at(9, 17), true)
  local off = Prog.ParseOff("9/24/26-9/25/26 Break, +9/19/26 Push, 10/10/26 Saturday thing", "2026-08-18", "2027-01-04")
  local plan = { weeks = 20, perWeek = 2, off = off, groups = { mythic = { startWeek = 3, bosses = {
    [9401] = { low = 5, high = 8, nights = 2 }, [9402] = { low = 20, high = 30, nights = 3 }, [9403] = { low = 40, high = 40, nights = 2 } }, kills = {} } } }
  local eff = Prog.Effective(plan, "off-s2", "Alt Team")
  local rows, slots, gp, axis = Prog.Rows("off-s2", "mythic", "Alt Team", eff)
  eq(axis.first, "2026-09-03", "the team's first recorded pull night")
  eq(keysOf(axis, 5, 13), "09-03 09-04 09-10 09-11 09-17 09-18 09-19 09-24 09-25", "the nights from week 3, Saturday's extra among them")
  local function kinds(from, to) local out = {} for i = from, to do local n = axis[i] out[#out + 1] = n.off and "off" or n.quiet and "quiet" or n.extra and "extra" or "raid" end return table.concat(out, " ") end
  eq(kinds(1, 13), "raid raid raid raid raid raid raid quiet raid quiet extra off off", "nothing marked before the first pull; no pulls on 9/11 and 9/18; off on 9/24 and 9/25")
  check(not axis[8].skip and not axis[10].skip, "the nights with no pulls still count")
  check(axis[12].off.label == "Break" and axis[12].skip and axis[11].label == "Push" and not axis[11].skip, "off nights are left out, the extra night counts")
  local sat = axis.byKey["2026-10-15"]
  check(sat and axis[sat].off and axis[sat].off.label == "Saturday thing", "an off day off the schedule: the next scheduled night (Thu 10/15)")
  local todayN = axis.byKey["2026-12-17"]
  check(axis[todayN].quiet and not axis[axis.byKey["2026-12-18"]].quiet and not axis[axis.byKey["2026-12-24"]].quiet, "no pulls marked only in the past: yesterday, not today or later")
  -- plan bars: unbroken, their length in raid nights
  local a, b, c = rows[1].plan, rows[2].plan, rows[3].plan
  eq(a.from .. "-" .. a.to .. " " .. a.offNights, "5-6 0", "Ash's plan: 2 raid nights")
  eq(b.from .. "-" .. b.to .. " " .. b.offNights, "7-9 0", "Birch's plan: 3 raid nights over 3 columns (the nights with no pulls count)")
  eq(c.from .. " " .. Prog.Counted(axis, c.from, c.to) .. " " .. tostring(axis[c.to].skip), "10 2 false", "Cedar's plan starts right after and holds 2 counted nights, ending on one")
  local d2 = Prog.Rows("off-s2", "mythic", "Alt Team", Prog.Effective({ weeks = 20, perWeek = 2, off = off, groups = { mythic = { startWeek = 3, bosses = {
    [9401] = { low = 5, high = 8, nights = 5 }, [9402] = { low = 1, high = 1, nights = 3 } }, kills = {} } } }, "off-s2", "Alt Team"))[2].plan
  eq(d2.from .. "-" .. d2.to .. " " .. d2.offNights, "10-14 2", "a plan bar over the off nights: 3 raid nights over 5 columns")
  -- the staircase: unbroken, nights in raid nights
  local ash, birch = rows[1].actual, rows[2].actual
  eq(ash.from .. "-" .. ash.to .. " " .. ash.nights, "5-6 2", "Ash: 2 nights")
  eq(birch.from .. "-" .. birch.to .. " " .. birch.nights .. " " .. birch.offNights, "7-9 3 0", "Birch: one bar from 7 to 9, 3 raid nights (9/11 had no pulls but counts)")
  eq(#birch.keys, 3, "its counted nights")
  -- the summary: Fits in raid nights, Killed in raid nights, Against plan in raid nights
  local s = Prog.Summary(rows, eff, "mythic", axis)
  local skippedN = 0
  for i = 5, axis.total do if axis[i].skip then skippedN = skippedN + 1 end end
  eq(s.total .. " " .. s.offNights .. " " .. s.extra, (axis.total - 4 - skippedN) .. " " .. skippedN .. " 1", "Fits counts the raid nights from week 3: the extra one in, off out")
  eq(s.nights .. " " .. s.killed, "5 2", "Killed: 5 raid nights")
  eq(s.against.name .. " " .. s.against.delta, "Birch 0", "Against plan: Birch killed on night 9, planned to 9: on plan")
  eq(Prog.Table(rows, eff, slots, axis)[2].delta, 0, "and in the table")
  -- entered nights run back over the off nights among them
  plan.groups.mythic.kills = { [9403] = { at = Prog.KillTime("2026-10-01"), nights = 3 } }
  local cedar = Prog.Rows("off-s2", "mythic", "Alt Team", Prog.Effective(plan, "off-s2", "Alt Team"))[3].actual
  eq(cedar.from .. "-" .. cedar.to .. " " .. cedar.nights .. " " .. tostring(cedar.nightsEntered), "10-14 3 true", "3 entered nights back from Thu 10/1 (14): the off 9/24 and 9/25 left out, 9/19 and 9/18 in")
  plan.groups.mythic.kills = {}
  -- no inference without the schedule's days (spread nights are a guess)
  local spread = axisOf("off-s2", "Alt Team", { weeks = 16, perWeek = 3 })
  local any = false
  for i = 1, spread.total do if spread[i].quiet then any = true end end
  check(not any, "three nights a week on a two-day schedule: no night marked as without pulls")
  -- the old checks' numbers without an axis: the counts as before
  eq(Prog.Summary(rows, eff, "mythic").total, 36, "no axis: 18 weeks of 2")
end

-- 6. A typed off range over an auto extra night, and pulls on an off night ---------------------------------------------------
do
  rec("Chaos Born", 9401, at(10, 1), false)
  rec("Chaos Born", 9401, at(10, 3), false) -- Saturday: an extra night
  rec("Chaos Born", 9401, at(10, 8), false) -- Thursday, typed off: pulls win
  local axis = axisOf("off-s2", "Chaos Born", { weeks = 16, perWeek = 2, off = Prog.ParseOff("10/1/26-10/4/26 Trip, 10/8/26 Off", "2026-08-18", "2026-12-07") })
  local i1, i2, i3, i8 = axis.byKey["2026-10-01"], axis.byKey["2026-10-02"], axis.byKey["2026-10-03"], axis.byKey["2026-10-08"]
  check(axis[i1].off and axis[i2].off and axis[i2].skip, "the range's scheduled nights are off")
  check(axis[i3].extra and not axis[i3].off and not axis[i3].skip, "the auto extra night inside it stays, counted")
  check(not axis[i1].skip, "a scheduled night in the range with pulls counts")
  check(axis[i8].off and not axis[i8].skip, "a typed off night with pulls: still named off, but counted")
end

-- 6b. The raid days travel with the plan --------------------------------------------------------------------------------------
-- The leader raids Thursday and Friday; a raider with another schedule, or none, gets the leader's night columns and
-- nights with no pulls from the received plan.
do
  CRT.db.longTerm.progression = { own = {}, shared = {}, use = {} }
  local leaderEff = Prog.Effective({ weeks = 16 }, "off-s2", "Alt Team")
  eq(table.concat(leaderEff.days, ",") .. " " .. leaderEff.perWeek, "5,6 2", "the leader's own plan: the schedule's days")
  local text = Prog.Serialise(leaderEff)
  check(text:find("^v4;w16;n2;d5,6;f;") ~= nil, "the days go in the plan text (" .. text .. ")")
  local daysBefore = CRT.db.late.days
  local function columns(scope)
    local plan = Prog:InUse("off-s2", scope)
    local eff = Prog.Effective(plan, "off-s2", scope)
    local _, _, _, axis = Prog.Rows("off-s2", "mythic", scope, eff)
    local none = 0
    for i = 1, axis.total do if axis[i].quiet then none = none + 1 end end
    return keysOf(axis, 5, 8), none, axis
  end
  local leaderCols, leaderNone = columns("Alt Team")
  check(leaderNone > 0, "the leader's chart has nights with no pulls")
  for _, raider in ipairs({ { [2] = true, [3] = true }, {} }) do
    CRT.db.late.days = raider
    check(Prog:Receive("off-s2", "Alt Team", text, "Lead"), "the raider keeps the leader's plan")
    local cols, none = columns("Alt Team")
    eq(cols .. " " .. none, leaderCols .. " " .. leaderNone, (next(raider) and "a Monday and Tuesday schedule" or "no schedule") .. ": the leader's columns and nights with no pulls")
  end
  -- a plan with no days (v3) on a raider with no schedule: nights spread over the week, nothing inferred
  Prog:Receive("off-s2", "Alt Team", "v3;w16;n2;gnh:1;b;k;o;gmythic:3;b;k;o", "Lead")
  local _, none = columns("Alt Team")
  eq(none, 0, "no days anywhere: no night marked as without pulls")
  -- received days are checked: 1 to 7, each once, at most 7
  local function daysOf(d) local p = Prog.Parse("v4;w16;n2;d" .. d .. ";f;gnh:1;b;k;o;gmythic:3;b;k;o") return p and table.concat(p.days or {}, ",") end
  eq(daysOf("6,5,5"), "5,6", "in order, each once")
  eq(daysOf("9,0,5,12"), "5", "out of range left out")
  eq(daysOf("1,2,3,4,5,6,7,1"), "", "more than 7: none")
  check(Prog.CleanDays({ 1.5, "x", 3 })[1] == 3 and #Prog.CleanDays({ 1.5, "x", 3 }) == 1, "saved days cleaned")
  -- Send to team keeps them on your own plan, as it keeps the nights a week
  CRT.db.late.days = daysBefore
  CRT.db.longTerm.progression = { own = {}, shared = {}, use = {} }
  grp.inGroup, grp.leaders.player = true, true
  Prog:SetField("off-s2", "Cowfee", "weeks", 16)
  Prog:Send("off-s2", "Cowfee", "Cowfee")
  eq(table.concat(Prog:Own("off-s2", "Cowfee").days or {}, ","), "5,6", "sent: the days kept on the plan")
  grp.inGroup, grp.leaders.player = false, nil
  CRT.db.late.days = { [2] = true, [3] = true }
  eq(table.concat(Prog.Effective(Prog:Own("off-s2", "Cowfee"), "off-s2", "Cowfee").days, ","), "5,6", "and they stay the plan's after the schedule changes")
  CRT.db.late.days = daysBefore
end

-- 7. The tab: the Off nights box and the chart ----------------------------------------------------------------------------------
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
local PP = CRT.SeasonProgressPage
local pf = mock()
pages.seasonstats.build(pf)
S.view.season.opts.set("off-s2")
S.view.group.opts.set("mythic")
S.tabs.buttons.progress.scripts.OnClick(S.tabs.buttons.progress)
local V = PP.view
V.scope.opts.set("Alt Team")
eq(V.season.opts.get() .. " " .. V.scope.opts.get(), "off-s2 Alt Team", "the tab on off-s2, Alt Team")
local o = V.off
check(o and not o.box.shown, "the Off nights box only while editing")
V.edit.scripts.OnClick(V.edit)
check(PP.state.editing and o.box.shown and o.readAs.shown and o.label.shown, "Edit plan shows the Off nights row")
check(plain(o.label.text) == "Off nights" and helps["Off nights"] and helps["Off nights"]:find("+9/12/26", 1, true) and helps["Off nights"]:find("left out", 1, true), "with its (?) on extra nights and the counts")
eq(o.readAs.text, "No off nights.", "Read as with none")
local function box() return o.box.edit end
local function typeOff(t) box():SetFocus() box():SetText(t) box():ClearFocus() end
typeOff("9/24/26-9/25/26 Break, +9/19/26 Push")
local own = Prog:Own("off-s2", "Alt Team")
eq(own and Prog.OffText(own.off), "+09/19/26 Push\\n09/24/26-09/25/26 Break", "letting go of the box saves the entries")
eq(box():GetText(), "+09/19/26 Push\\n09/24/26-09/25/26 Break", "the box shows them back, one a line")
eq(plain(o.readAs.text), "Extra night: 09/19/26 Push\\n09/24/26-09/25/26 Break: 2 raid nights", "Read as names each, with its raid nights")
check(not o.edge.shown, "no red edge")
-- a line that doesn't read: red, its tooltip names it, the good ones saved, Done stopped with a chat line
typeOff("+09/19/26 Push\\n09/24/26-09/25/26 Break\\nnext tuesday\\n1/5/27 Late")
check(o.edge.shown and o.held, "a line that doesn't read: the box red, held as typed")
eq(box():GetText(), "+09/19/26 Push\\n09/24/26-09/25/26 Break\\nnext tuesday\\n1/5/27 Late", "what was typed stays")
check(plain(o.readAs.text):find("Not read: next tuesday", 1, true) and plain(o.readAs.text):find("Not read: 1/5/27 Late", 1, true), "Read as says which lines weren't read")
check(o.readAs.text:find("|c", 1, true), "in a status colour")
box().scripts.OnEnter(box())
check(GameTooltip.lines[1] == "Off nights" and GameTooltip.lines[2]:find("next tuesday", 1, true) and GameTooltip.lines[3]:find("after the season ends", 1, true), "the tooltip names each line and why (" .. tostring(GameTooltip.lines[3]) .. ")")
printed = {}
V.edit.scripts.OnClick(V.edit)
check(PP.state.editing and printed[1] and printed[1]:find("next tuesday", 1, true), "Done stays, a chat line names the line (" .. tostring(printed[1]) .. ")")
typeOff("+09/19/26 Push\\n09/24/26-09/25/26 Break")
check(not o.edge.shown and not o.held, "fixed: no longer red")
-- the row sits under the edit table, inside the page, at several text sizes
for _, size in ipairs({ 12, 22, 40 }) do
  TEXT_H, TEXT_PT = size, size
  for _, fn in ipairs(UI.fontListeners) do fn() end
  local edBottom = V.editor.box.point[3] - V.editor.box.h
  check(o.box.point[3] <= edBottom and o.box.point[3] - o.box.h >= -UI.PAGE_H, size .. " pt: the Off nights box under the table, inside the page")
  check(o.readAs.point[2] >= o.box.point[2] + o.box.w and o.readAs.point[2] + o.readAs.w <= UI.PAGE_W, size .. " pt: Read as beside it, inside the page")
end
TEXT_H, TEXT_PT = 12, 12
for _, fn in ipairs(UI.fontListeners) do fn() end
-- the plan, then Done: the chart
Prog:SetBoss("off-s2", "Alt Team", 9401, 5, 8, 2, "mythic")
Prog:SetBoss("off-s2", "Alt Team", 9402, 20, 30, 3, "mythic")
V.edit.scripts.OnClick(V.edit)
check(not PP.state.editing and not o.box.shown and V.chartBox.shown, "Done: the chart, the Off nights row hidden")
local ax = V.nights
eq(ax.total, 33, "the chart's nights: 32 and the extra one")
local nightW = V.nightW
check(math.abs(nightW - (V.chartW - (V.nameW + 6)) / 33) < 0.001, "every night one column of the same width")
-- week lines follow the nights: week 5 has three
check(math.abs(V.grid[6].point[2] - V.grid[5].point[2] - 3 * nightW) < 0.001, "week 5 is three columns wide")
check(math.abs(V.grid[5].point[2] - V.grid[4].point[2] - 2 * nightW) < 0.001, "week 4 two")
-- the marks: off hatched over the bars and under the numbers; a night with no pulls has none (#1344)
local cols, offCol, otherCol = 0, nil, nil
for _, col in ipairs(V.markCols) do
  if col.shown then
    cols = cols + 1
    if col.run.kind == "off" and not offCol then offCol = col end
    if col.run.kind ~= "off" then otherCol = col end
  end
end
check(offCol and not otherCol, "off columns only, none for the nights with no pulls")
eq(offCol.point[2] .. " " .. offCol.w, ((V.nameW + 6) + 11 * nightW) .. " " .. (2 * nightW), "the off run over nights 12 and 13")
check(offCol.hatched > 0, "the off nights hatched")
-- (#1346: less intense, Alex: a faint muted grey fill and fainter stripes in the same grey, no longer the warm warn)
local DL, near3 = CRT.SeasonProgressChart.L, function(t, key) local c = CRT.PALETTE[key] return t and math.abs(t[1] - c[1]) < 0.01 and math.abs(t[2] - c[2]) < 0.01 and math.abs(t[3] - c[3]) < 0.01 end
eq(DL.offKey, "offNight", "the off nights' key: the theme's grey")
for _, theme in ipairs({ "blizzard", "midnight", "nitro", "cowfee" }) do
  local c = CRT.THEMES[theme].offNight
  check(c and math.abs(c[1] - c[2]) < 0.04 and math.abs(c[2] - c[3]) < 0.04 and c[1] > 0.4, theme .. ": the off nights' colour a neutral grey that shows on the dark chart")
end
check(near3(offCol.fill.colorTex, "offNight") and math.abs(offCol.fill.colorTex[4] - DL.offFillAlpha) < 0.01 and DL.offFillAlpha < 0.14, "their fill: the grey, fainter than before")
check(near3(offCol.lines[1].colorTex, "offNight") and math.abs(offCol.lines[1].colorTex[4] - DL.hatchAlpha) < 0.01 and DL.hatchAlpha < 0.7 and DL.hatchAlpha >= 0.2, "the stripes: the grey, fainter, still showing")
check(offCol.h == V.chartChild.h, "the columns run the chart's whole height")
local r1 = V.rows[1]
-- the frame order: bars, then the marks' layer, then the columns on it, then the numbers, each strictly over the last
local barL, layerL, colL, numL = r1.bar:GetFrameLevel(), V.marksLayer:GetFrameLevel(), offCol:GetFrameLevel(), r1.numbers:GetFrameLevel()
check(barL < layerL and layerL < colL and colL < numL, "drawn over the bars, the numbers strictly over the columns (" .. table.concat({ barL, layerL, colL, numL }, " < ") .. ")")
-- the columns never take the mouse: the row under them keeps its tooltip, with the night under the cursor named
check(offCol.scripts.OnEnter == nil, "the columns have no tooltip of their own")
local cursorX = 0
GetCursorPosition = function() return cursorX, 0 end
local row2 = V.rows[2]
row2.GetLeft = function() return 0 end
row2.GetEffectiveScale = function() return 1 end
local function hoverNight(i) cursorX = (V.nameW + 6) + (i - 0.5) * nightW row2.scripts.OnEnter(row2) return GameTooltip.lines end
local lines = hoverNight(12)
eq(lines[1] .. "|" .. lines[#lines], "Birch|Break: off night, 09/24/26", "over an off night: the row's tooltip, then the night")
check(not hoverNight(8)[#GameTooltip.lines]:find("09/11/26", 1, true), "over a night with no pulls: no night line, a plain raid night")
eq(hoverNight(11)[#GameTooltip.lines], "Extra night, 09/19/26 (Push)", "over an extra night")
local plainN = #hoverNight(5)
check(not GameTooltip.lines[plainN]:find("night,", 1, true) and not GameTooltip.lines[plainN]:find("No raid", 1, true), "over a plain raid night: no night line")
-- moving the cursor to another night redraws it while hovered
cursorX = (V.nameW + 6) + 11.5 * nightW
check(row2.scripts.OnUpdate ~= nil, "hovered: it follows the cursor")
row2.scripts.OnUpdate(row2)
eq(GameTooltip.lines[#GameTooltip.lines], "Break: off night, 09/24/26", "and names the new night")
row2.scripts.OnLeave(row2)
check(row2.scripts.OnUpdate == nil and not GameTooltip.shown, "left: hidden, no longer following")
-- the bars run on unbroken over them
local birch = V.rows[2]
eq(birch.bar.point[2] .. " " .. birch.bar.w, ((V.nameW + 6) + 6 * nightW) .. " " .. (3 * nightW), "Birch's actual bar: one bar over nights 7 to 9")
eq(birch.plan.w, 3 * nightW, "its plan bar: 3 columns for 3 raid nights")
birch.scripts.OnEnter(birch)
check(not table.concat(GameTooltip.lines, "|"):find("Not counted", 1, true), "its tooltip has nothing left out")
check(table.concat(CRT.SeasonProgressChart.TipLines({ name = "X", actual = { killed = false, pulls = 3, nights = 2, offNights = 1 } }), "|"):find("Not counted: 1 night off", 1, true), "a bar over an off night says what isn't counted")
-- the off night's name on the axis, and the extra night's marker
local named
for _, fs in ipairs(V.offLabels) do if fs.shown then named = fs end end
check(named and named.text == "Break" and named.point[2] >= (V.nameW + 6) + 11 * nightW, "the off night's name on the axis, over its nights")
check(near3(named.color, "offNight"), "in the same grey")
for _, fs in ipairs(V.weekLabels) do
  if fs.shown then check(fs.point[2] + 30 <= named.point[2] - 4 or fs.point[2] >= named.point[2] + named:GetStringWidth() + 4, "week label " .. fs.text .. " clear of it") end
end
-- too long for its nights: left off the axis (the tooltip still has it)
Prog:SetOff("off-s2", "Alt Team", Prog.ParseOff("+9/19/26 Push, 9/24/26 A very long holiday name", "2026-08-18", "2026-12-07"))
local longShown = false
for _, fs in ipairs(V.offLabels) do if fs.shown then longShown = true end end
check(not longShown, "a name wider than its nights isn't on the axis")
Prog:SetOff("off-s2", "Alt Team", Prog.ParseOff("+9/19/26 Push, 9/24/26-9/25/26 Break", "2026-08-18", "2026-12-07"))
local mark
for _, m in ipairs(V.extraMarks) do if m.shown then mark = m end end
check(mark and mark.point[2] == (V.nameW + 6) + 10 * nightW and mark.w == nightW, "the extra night's marker over its column")
mark.scripts.OnEnter(mark)
eq(GameTooltip.lines[1] .. "|" .. GameTooltip.lines[2], "Extra night, 09/19/26|Push", "its tooltip: the date and its name")
-- the cards in raid nights
V.subTabs.kills.scripts.OnClick(V.subTabs.kills)
check(V.cards.plan.value.text:find("raid nights", 1, true) and V.cards.plan.label.text:find("off left out", 1, true), "Plan: Fits in raid nights, the nights off left out (" .. V.cards.plan.label.text .. ")")
check(V.cards.against.tip and V.cards.against.tip[3]:find("raid nights", 1, true), "Against plan's tooltip: counted in raid nights")
V.subTabs.chart.scripts.OnClick(V.subTabs.chart)
-- the row bands: every other row, a gradient under the lines and the rows
local bands = {}
for _, t in ipairs(V.bands) do if t.shown then bands[#bands + 1] = t end end
eq(#bands, 1, "three rows: one band, on the second")
local band = bands[1]
eq(band.row .. " " .. band.point[3], "2 " .. (-PP.ChartPad() - V.rowH), "on row 2, its row's place")
check(band.parent == V.chartChild and band.layer == "BACKGROUND" and band.sublevel < 1 and band.sublevel < 2 and band.sublevel < 0, "on the chart under the shade and the lines, under the rows' frames")
eq(band.w .. " " .. band.h, V.chartW .. " " .. V.rowH, "across the names and the chart")
check(band.gradient and band.gradient[1] == "HORIZONTAL" and band.gradient[2].a > band.gradient[3].a, "a gradient fading to the right")
local sel = CRT.PALETTE.selected
check(math.abs(band.gradient[2].r - sel[1]) < 0.01, "in the theme's selected colour")
UI.SwitchTheme("midnight")
check(math.abs(band.gradient[2].r - CRT.PALETTE.selected[1]) < 0.01, "a theme change repaints it")
UI.SwitchTheme("blizzard")
-- sending carries them
grp.inGroup, grp.leaders.player = true, true
sent = {}
PP.Refresh()
V.send.scripts.OnClick(V.send)
check(sent[1] and sent[1].text:find(";d5,6;f2026-09-19:+:Push,2026-09-24:2026-09-25:Break;", 1, true), "Send to team carries the off and extra nights (" .. tostring(sent[1] and sent[1].text) .. ")")
grp.inGroup, grp.leaders.player = false, nil
-- the pop-out draws the same marks
V.pop.scripts.OnClick(V.pop)
local WP = CRT.SeasonProgressWindow.parts
local wcols = 0
for _, col in ipairs(WP.markCols or {}) do if col.shown then wcols = wcols + 1 end end
eq(wcols, cols, "the pop-out draws the same off columns")
check(WP.nights and WP.nights.total == 33, "and the same nights")

-- 8. Wording and colours --------------------------------------------------------------------------------------------------------
for _, src in ipairs({ progSrc, progPageSrc, chartSrc }) do
  check(src:find("local TEXT = CRT.Locale", 1, true) ~= nil, "wording in a TEXT table")
  check(not src:find("%x%x%x%x%x%x\\""), "no colours of its own")
end
`);
