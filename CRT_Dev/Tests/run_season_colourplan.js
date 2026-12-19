// Season Stats > Progression's Colour by plan (#1363; Prog.ColourByPlan in CRT_Modules/SeasonStats/Progression.lua,
// D.PlanKey and D.ColourCheck in ProgressionChart.lua, placed by ProgressionPage.lua and ProgressionWindow.lua): a
// switch on the Chart's sub-tab row and the pop-out's top row, off by default. On, each actual bar takes its colour
// from the boss's Against plan result, the one the First kills table shows: good ahead, bad behind, accent on plan; a
// boss in progress accent within its planned nights, warn once past them; a boss the plan doesn't have its usual colour. Plan bars never change. On
// a season shaped like run_season_perboss.js's: the keys in both Against plan modes, the bars off and on, the switch's
// place and (?), the pop-out following, a theme switch repainting, the setting saved per player with Core.lua's default.
// Usage: node run_season_colourplan.js <addon folder>
const runProgress = require('./season_progress_setup');
const fs = require('fs');
const path = require('path');
const sample = fs.readFileSync(path.join(process.argv[2], 'CRT_Dev/Tests/fixtures/saved_s2_sample.lua'), 'utf8');
if (!/\["colourByPlan"\] = false,/.test(sample)) {
  console.log('FAIL the saved data sample has seasonStats.colourByPlan = false');
  process.exitCode = 1;
}
runProgress(`
local IDS = { 3470, 3497, 3445, 3455, 3420, 3421, 3429, 3492, 3379, 3513 }
local NAMES = { "Boss One", "Boss Two", "Boss Three", "Boss Four", "Boss Five", "Boss Six", "Boss Seven", "Boss Eight",
  "Boss Nine", "Boss Ten" }
B:Season({ key = "cp-s2", name = "Colour Season", order = 31, starts = { us = "2026-08-18", eu = "2026-08-19" },
  raids = { { key = "cp", name = "Raid CP", bosses = IDS } } })
for i, id in ipairs(IDS) do B:Register({ encounterID = id, name = NAMES[i], season = "cp-s2" }) end
CRT.db.late.days = { [5] = true, [6] = true }
local function night(id, m, d, n, kill, after)
  for i = 1, n do
    local t = os.time({ year = 2026, month = m, day = d, hour = 20, min = (after or 0) + (i - 1) * 5, sec = 0 })
    S:Record({ encounterID = id, name = "Boss", difficultyID = 16, startedAt = t, length = 200, kill = kill and i == n or false, deaths = {} })
  end
end
local ONE, TWO, THREE, FOUR, FIVE, SIX, SEVEN, EIGHT = 3470, 3497, 3445, 3455, 3420, 3421, 3429, 3492
night(ONE, 9, 3, 12) night(ONE, 9, 4, 8, true)
night(TWO, 9, 10, 15) night(TWO, 9, 11, 10)
night(TWO, 9, 12, 5, true, 60)
night(THREE, 9, 17, 6, true) night(FOUR, 9, 17, 4, false, 60)
night(FOUR, 9, 18, 20) night(FOUR, 9, 24, 16, true)
night(FIVE, 9, 25, 25) night(FIVE, 10, 1, 13, true)
night(SIX, 10, 2, 30) night(SIX, 10, 8, 22, true)
night(SEVEN, 10, 9, 18) night(SEVEN, 10, 15, 30) night(SEVEN, 10, 16, 25)
night(SEVEN, 10, 22, 20) night(SEVEN, 10, 23, 9, true)
for _, p in ipairs({ { 10, 29, 30 }, { 10, 30, 28 }, { 11, 12, 25 }, { 11, 13, 20 }, { 11, 19, 18 }, { 11, 20, 16 },
  { 12, 3, 22 }, { 12, 4, 18 }, { 12, 10, 15 }, { 12, 11, 12 } }) do
  night(EIGHT, p[1], p[2], p[3])
end
-- Boss Two planned at 1 night (it took 3), Boss Five at 3 (it took 2); Boss Three has no plan
local PLAN = { [ONE] = 2, [TWO] = 1, [FOUR] = 2, [FIVE] = 3, [SIX] = 2, [SEVEN] = 5, [EIGHT] = 6, [3379] = 3, [3513] = 4 }
Prog:SetField("cp-s2", "Cowfee", "weeks", 20)
for id, n in pairs(PLAN) do Prog:SetBoss("cp-s2", "Cowfee", id, 10, 20, n, "mythic") end

local function compute()
  local eff = Prog.Effective(Prog:Own("cp-s2", "Cowfee"), "cp-s2", "Cowfee")
  local rows, slots, gp, axis = Prog.Rows("cp-s2", "mythic", "Cowfee", eff)
  return { eff = eff, rows = rows, slots = slots, gp = gp, axis = axis }
end

-- 1. The setting: off with nothing saved, saved per player, Core.lua's default -------------------------------------------
eq(Prog.ColourByPlan(), false, "off with nothing saved")
check(coreSrc:find("colourByPlan = false,", 1, true) ~= nil, "Core.lua's default: off")
check(coreSrc:find("colourByPlan is the Chart's Colour by plan", 1, true) ~= nil, "documented in the seasonStats comment")
local fired = 0
Prog:OnChange(function() fired = fired + 1 end)
Prog:SetColourByPlan(true)
check(CRT.db.seasonStats.colourByPlan == true and Prog.ColourByPlan() and fired > 0, "on: saved under seasonStats, and redrawn")
Prog:SetColourByPlan(false)
eq(CRT.db.seasonStats.colourByPlan, false, "off: saved")
CRT.db.seasonStats.colourByPlan = "yes"
eq(Prog.ColourByPlan(), false, "anything but true reads as off")
CRT.db.seasonStats.colourByPlan = nil

-- 2. The keys from the First kills table's entries ---------------------------------------------------------------------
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
local Dr, PP = CRT.SeasonProgressChart, CRT.SeasonProgressPage
local d = compute()
local tbl = Prog.Table(d.rows, d.eff, d.slots, d.axis)
local function keys(mode)
  local out = {}
  for i = 1, 10 do out[#out + 1] = Dr.PlanKey(tbl[i], mode) or "-" end
  return table.concat(out, " ")
end
-- Per boss: One on plan, Two 2 over, Three no plan, Four 1 over, Five 1 under, Six and Seven on plan, Eight 6 past so far
eq(keys("boss"), "accent bad - bad good accent accent warn - -", "Per boss: behind bad, ahead good, on plan accent, no plan or never pulled usual, past its plan in progress warn")
-- Whole plan: One on plan, every kill after Two behind; Eight still by its own nights
eq(keys("plan"), "accent bad - bad bad bad bad warn - -", "Whole plan: the kill against the plan's night")
check(tbl[1].hasPlan and not tbl[3].hasPlan, "the table's entries say whether the plan has the boss")
eq(Dr.PlanKey({ status = "progress", hasPlan = true, own = { planned = 14, nights = 12, delta = 2, killed = false } }, "boss"), "accent", "in progress within its plan: accent")
eq(Dr.PlanKey({ status = "progress", hasPlan = true, own = { planned = 2, nights = 2, delta = 0, killed = false } }, "plan"), "accent", "in progress on its last planned night: accent")
eq(Dr.PlanKey({ status = "progress" }, "boss"), nil, "in progress with no plan: usual")
eq(Dr.PlanKey({ status = "killed", hasPlan = true }, "plan"), "accent", "a planned kill with nothing to compare: accent, as on plan")
eq(Dr.PlanKey({ status = "killed", hasPlan = true, delta = 2 }, "plan"), "good", "Whole plan ahead: good")
eq(Dr.PlanKey({ status = "killed" }, "boss"), nil, "a kill with no plan: usual")
eq(Dr.PlanKey({ status = "none", hasPlan = true }, "boss"), nil, "never pulled: no bar to colour")
eq(Dr.PlanKey(nil, "boss"), nil, "no entry: usual")

-- 3. On the tab: off, today's colours; on, by the plan -----------------------------------------------------------------
local pf = mock()
pages.seasonstats.build(pf)
S.view.season.opts.set("cp-s2")
S.view.group.opts.set("mythic")
S.tabs.buttons.progress.scripts.OnClick(S.tabs.buttons.progress)
local V = PP.view
V.scope.opts.set("Cowfee")
eq(V.rows[2].name.text .. "|" .. V.rows[5].name.text .. "|" .. V.rows[8].name.text, "Boss Two|Boss Five|Boss Eight", "the rows in route order")
local function colours(host)
  local out = {}
  for i = 1, 8 do out[#out + 1] = host.rows[i].bar.color end
  return table.concat(out, " ")
end
local USUAL = "good good good good good good good warn"
eq(colours(V), USUAL, "off: killed good, in progress warn, as before")
for i = 1, 8 do eq(V.rows[i].bar.planKey, nil, "off: row " .. i .. " has no plan colour") end
-- the switch: on Chart's sub-tab row between the summary and Show, with its (?)
local cb = V.colourCheck
check(cb and cb.kind == "CheckButton" and cb.template == "UICheckButtonTemplate", "a check box")
eq(cb.label.text, "Colour by plan", "its label")
check(cb.shown and cb.label.shown and cb.help.shown, "shown on Chart with its (?)")
check(helps["Colour by plan"] and helps["Colour by plan"]:find("green ahead, red behind, grey on plan.", 1, true) and helps["Colour by plan"]:find("Follows Against plan.", 1, true), "its (?) says what it does")
check(cb.help.target == cb.label, "the (?) after its label")
check(cb.point[3] <= -68 and cb.point[3] > -68 - 32, "on the sub-tab row")
local cbRight = cb.point[2] + Dr.ColourCheckWidth(cb)
check(cb.point[2] >= V.summaryText.point[2] + V.summaryText.w and cbRight <= V.show.point[2], "after the summary, before Show")
check(cbRight <= UI.PAGE_W - 8, "inside the page")
-- on
local function setChecked(self, v) self.checked = v and true or false end
cb.SetChecked = setChecked
cb.scripts.OnClick(cb)
check(CRT.db.seasonStats.colourByPlan == true and cb.checked == true, "a click turns it on, saved, ticked")
Prog:SetAgainstMode("boss") -- Per boss for the checks below, whichever the default is
eq(V.against.opts.get(), "boss", "Against plan: Per boss")
eq(colours(V), "accent bad good bad good accent accent warn", "on, Per boss: behind bad, ahead good, on plan accent, no plan its usual colour")
eq(V.rows[5].bar.planKey .. " " .. V.rows[8].bar.planKey .. " " .. V.rows[1].bar.planKey .. " " .. tostring(V.rows[3].bar.planKey), "good warn accent nil", "Five ahead, Eight past its plan, One on plan, Three not in the plan")
local MID = { accent = { 0xE6 / 255, 0xE6 / 255, 0xE6 / 255 }, bad = { 0xE0 / 255, 0x6C / 255, 0x6C / 255 }, good = { 0x7F / 255, 0xBF / 255, 0x7F / 255 }, warn = { 0xE6 / 255, 0xB4 / 255, 0x50 / 255 } } -- literal values, 0.004 tolerance below
local function same(tex, c) return math.abs(tex.colorTex[1] - c[1]) < 0.005 and math.abs(tex.colorTex[2] - c[2]) < 0.005 and math.abs(tex.colorTex[3] - c[3]) < 0.005 end
check(same(V.rows[1].bar.fill, MID.accent), "on plan: the fixed accent")
check(same(V.rows[2].bar.fill, MID.bad), "the bar painted in the fixed bad")
check(V.rows[2].plan.fill.colorTex[1] == CRT.PALETTE.accent[1], "plan bars keep their colour")
for _, i in ipairs({ 2, 5, 8 }) do
  check(V.rows[i].actualText.color and V.rows[i].actualText.color[1] == UI.Color("text"), "row " .. i .. "'s number stays the theme's text colour")
end
-- a boss in progress within its plan: usual
Prog:SetBoss("cp-s2", "Cowfee", EIGHT, 10, 20, 14, "mythic")
eq(V.rows[8].bar.color .. " " .. tostring(V.rows[8].bar.planKey), "accent accent", "in progress within its plan: accent")
Prog:SetBoss("cp-s2", "Cowfee", EIGHT, 10, 20, 6, "mythic")
-- Against plan's mode changes the colour with the delta
Prog:SetAgainstMode("plan")
eq(colours(V), "accent bad good bad bad bad bad warn", "Whole plan: every kill after Two behind, Five now bad")
Prog:SetAgainstMode("boss")
eq(V.rows[5].bar.color, "good", "back to Per boss: Five ahead again")
-- the table's Against plan column is the same result
eq(plain(V.table.rows[5].cells.against.text) .. "|" .. plain(V.table.rows[2].cells.against.text), "1 night under|2 nights over", "the table shows the result the colours come from")
-- a theme switch repaints them
for _, th in ipairs({ "midnight", "cowfee", "nitro", "slateTeal", "blizzard" }) do
  UI.SwitchTheme(th)
  check(same(V.rows[2].bar.fill, MID.bad) and same(V.rows[5].bar.fill, MID.good) and same(V.rows[1].bar.fill, MID.accent) and same(V.rows[8].bar.fill, MID.warn), "theme " .. th .. ": the fixed red, green, grey and yellow")
end
local bad = MID.bad

-- 4. The pop-out follows, and has the switch too ------------------------------------------------------------------------
V.pop.scripts.OnClick(V.pop)
local Wn = windows[#windows]
local WP = CRT.SeasonProgressWindow.parts
check(Wn.shown and WP, "the pop-out opens")
eq(colours(WP), "accent bad good bad good accent accent warn", "the pop-out: the same colours")
check(same(WP.rows[2].bar.fill, bad), "in the fixed colours")
local wcb = WP.colourCheck
check(wcb and wcb ~= cb and wcb.label.text == "Colour by plan" and wcb.shown and wcb.help.shown, "its own Colour by plan, with its (?)")
check(wcb.point[3] <= 0 and wcb.point[2] >= WP.show.point[2] + WP.show.w, "after its Show")
check(wcb.point[2] + Dr.ColourCheckWidth(wcb) <= Wn.content.w, "inside the window")
wcb.SetChecked = setChecked
wcb.scripts.OnClick(wcb)
eq(CRT.db.seasonStats.colourByPlan, false, "a click there turns the one setting off")
eq(colours(WP), USUAL, "the pop-out's bars back to their usual colours")
eq(colours(V), USUAL, "and the tab's")
check(wcb.checked == false and cb.checked == false, "both boxes unticked")
cb.scripts.OnClick(cb)
eq(colours(WP), "accent bad good bad good accent accent warn", "on from the tab: the pop-out follows")
UI.SwitchTheme("cowfee")
check(same(WP.rows[2].bar.fill, bad), "the pop-out keeps the fixed colours on a theme switch")
Wn:Hide()

-- 5. Off again: exactly today's colours --------------------------------------------------------------------------------
cb.scripts.OnClick(cb)
eq(colours(V), USUAL, "off again: today's colours")
check(V.rows[2].bar.fill.colorTex[1] == CRT.PALETTE.good[1], "painted good again")
UI.SwitchTheme("nitro")
check(V.rows[2].bar.fill.colorTex[1] == CRT.PALETTE.good[1] and V.rows[2].bar.fill.colorTex[1] ~= MID.good[1], "off: a theme switch repaints in the theme's good")
-- other sub-tabs hide the switch
V.subTabs.kills.scripts.OnClick(V.subTabs.kills)
check(not cb.shown and not cb.label.shown and not cb.help.shown, "First kills: no Colour by plan")
V.subTabs.recap.scripts.OnClick(V.subTabs.recap)
check(not cb.shown, "Recap: none")
V.subTabs.chart.scripts.OnClick(V.subTabs.chart)
check(cb.shown, "back on Chart")
-- no season facts in the feature code
check(not chartSrc:find("Boss Two", 1, true), "no boss names in the chart's code")
`);
