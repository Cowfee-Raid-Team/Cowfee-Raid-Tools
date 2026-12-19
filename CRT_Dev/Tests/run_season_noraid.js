// Season Stats > Progression's raid nights with no pulls (#1344; CRT_Modules/SeasonStats/Progression.lua,
// ProgressionChart.lua, ProgressionPage.lua): a scheduled night with no pulls is never shaded or left out by itself
// (only a typed off night is); Edit plan lists those nights under the Off nights box (Prog.Suggestions), after the
// team's first recorded pull and before tonight, nights side by side as one range; Mark off types the night into the
// box and it becomes off; Raided dismisses it for good (plan.notOff, never in the plan text); a long list stops at
// L.sugMax lines and counts the rest; a raider who can't edit sees none. The data is shaped like Alex's Season 2:
// Thursday and Friday raids, the first recorded pull Thu 10/15, no pulls on Fri 10/16, Thu 11/5, Thu 11/26 and
// Fri 11/27, and tonight (Fri 12/18) not raided yet.
// Usage: node run_season_noraid.js <addon folder>
// Its start (the stand-ins, the test seasons, Progression.lua loaded) is season_progress_setup.js.
const runProgress = require('./season_progress_setup');
runProgress(`
B:Season({ key = "nr-s2", name = "No Raid Season", order = 40, starts = { us = "2026-08-18", eu = "2026-08-19" },
  raids = { { key = "nr", name = "Raid NR", bosses = { 9501, 9502 } } } })
B:Register({ encounterID = 9501, name = "First", season = "nr-s2" })
B:Register({ encounterID = 9502, name = "Second", season = "nr-s2" })
CRT.db.late.days = { [5] = true, [6] = true }
local function pull(team, m, d, kill, enc)
  teamAnswer = team
  S:Record({ encounterID = enc or 9501, name = "Boss", difficultyID = 16, startedAt = at(m, d), length = 200, kill = kill or false, deaths = {} })
  teamAnswer = "Cowfee"
end
for _, md in ipairs({ { 10, 15 }, { 10, 22 }, { 10, 23 }, { 10, 29 }, { 10, 30 }, { 11, 6 }, { 11, 12 }, { 11, 13 }, { 11, 19 },
  { 11, 20 }, { 12, 3 }, { 12, 4 }, { 12, 10 }, { 12, 11 }, { 12, 17 } }) do
  pull("Cowfee", md[1], md[2])
end
-- Pug: one pull in week 1, nothing after: a long list
pull("Pug", 8, 20)
local function axisOf(scope, plan)
  local eff = Prog.Effective(plan, "nr-s2", scope)
  local _, _, _, axis = Prog.Rows("nr-s2", "mythic", scope, eff)
  return axis, eff
end
local function lines(list) local out = {} for _, e in ipairs(list) do out[#out + 1] = e.from:sub(6) .. (e.to and ("-" .. e.to:sub(6)) or "") end return table.concat(out, " ") end

-- 1. No shading without typed entries --------------------------------------------------------------------------------------
do
  local axis = axisOf("Cowfee", { weeks = 20 })
  local skipped, quiet = 0, 0
  for i = 1, axis.total do
    if axis[i].skip then skipped = skipped + 1 end
    if axis[i].quiet then quiet = quiet + 1 end
  end
  eq(skipped, 0, "no night left out without a typed off night")
  eq(Prog.Counted(axis, 1, axis.total), axis.total, "every scheduled night counts")
  eq(quiet, 4, "four raid nights with no pulls: 10/16, 11/5, 11/26, 11/27")
  check(axis[axis.byKey["2026-10-16"]].quiet and not axis[axis.byKey["2026-10-16"]].skip, "10/16: no pulls, still a raid night")
  check(not axis[axis.byKey["2026-12-18"]].quiet, "tonight isn't suggested")
  check(not axis[axis.byKey["2026-10-09"]].quiet and not axis[axis.byKey["2026-09-03"]].quiet, "nothing before the first recorded pull")
  local s = Prog.Summary(Prog.Rows("nr-s2", "mythic", "Cowfee", Prog.Effective({ weeks = 20 }, "nr-s2", "Cowfee")), Prog.Effective({ weeks = 20 }, "nr-s2", "Cowfee"), "mythic", axis)
  eq(s.offNights, 0, "Fits leaves nothing out")
end

-- 2. The suggestions ------------------------------------------------------------------------------------------------------------
do
  local axis = axisOf("Cowfee", { weeks = 20 })
  local list = Prog.Suggestions(axis)
  eq(lines(list), "10-16 11-05 11-26-11-27", "10/16, 11/5, and 11/26-11/27 as one range")
  eq(#list[3].keys, 2, "the range holds both nights")
  eq(lines(Prog.Suggestions(axis, { "2026-10-16" })), "11-05 11-26-11-27", "a dismissed night isn't suggested")
  local typed = axisOf("Cowfee", { weeks = 20, off = Prog.ParseOff("11/26/26-11/27/26 Thanksgiving", "2026-08-18", "2027-01-04") })
  eq(lines(Prog.Suggestions(typed)), "10-16 11-05", "a typed off night isn't suggested")
  check(typed[typed.byKey["2026-11-26"]].skip and typed[typed.byKey["2026-11-27"]].skip, "and is left out of the counts")
  -- no days to go on: nights spread over the week are a guess, nothing suggested
  CRT.db.late.days = {}
  eq(#Prog.Suggestions(axisOf("Cowfee", { weeks = 20, perWeek = 3 })), 0, "no raid days: no suggestions")
  CRT.db.late.days = { [5] = true, [6] = true }
  -- the dismissed list cleaned: real dates, each once, in order, the latest 60
  eq(table.concat(Prog.CleanNotOff({ "2026-11-05", "x", "2026-10-16", "2026-11-05", 7, "2026-13-45x" }), ","), "2026-10-16,2026-11-05", "cleaned")
  local many = {}
  for i = 1, 70 do many[#many + 1] = os.date("%Y-%m-%d", at(8, 1) + i * 86400) end
  local kept = Prog.CleanNotOff(many)
  eq(#kept .. " " .. kept[1] .. " " .. kept[60], "60 " .. many[11] .. " " .. many[70], "at most 60, the latest kept")
end

-- 3. Edit plan: the list, Mark off and Raided -------------------------------------------------------------------------------------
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
S.view.season.opts.set("nr-s2")
S.view.group.opts.set("mythic")
S.tabs.buttons.progress.scripts.OnClick(S.tabs.buttons.progress)
local V = PP.view
V.scope.opts.set("Cowfee")
local o = V.off
-- the chart: no shaded columns with nothing typed
local cols = 0
for _, col in ipairs(V.markCols or {}) do if col.shown then cols = cols + 1 end end
eq(cols, 0, "the chart shades no night with nothing typed")
check(not o.sugHead.shown, "no list outside Edit plan")
V.edit.scripts.OnClick(V.edit)
check(PP.state.editing and o.sugHead.shown and o.sugHelp.shown, "Edit plan: the list's heading and its (?)")
eq(o.sugHead.text, "No pulls recorded on these raid nights:", "the heading")
eq(helps["No pulls recorded on these raid nights:"], "CRT shows raid nights with no recorded pulls here. Mark a night off if the raid didn't happen; choose Raided if it did (for example before CRT was running).", "its (?)")
local function shownLines()
  local out = {}
  for _, line in ipairs(o.sugRows) do if line.dates.shown then out[#out + 1] = line.dates.text end end
  return table.concat(out, " | ")
end
eq(shownLines(), "10/16/26 | 11/05/26 | 11/26/26-11/27/26", "one line each, the Thanksgiving nights as one range")
check(not o.sugMore.shown, "no 'more' line for three")
local l1 = o.sugRows[1]
eq(plain(l1.mark.text) .. " " .. plain(l1.raided.text), "Mark off Raided", "Mark off and Raided on each line")
check(l1.mark.template == "UIPanelButtonTemplate" or l1.mark.kind == "Button", "panel buttons")
-- placed under the box, the buttons after the widest date, inside the page, at several text sizes
for _, size in ipairs({ 12, 22, 40 }) do
  TEXT_H, TEXT_PT = size, size
  for _, fn in ipairs(UI.fontListeners) do fn() end
  local boxBottom = o.box.point[3] - o.box.h
  check(o.sugHead.point[3] < boxBottom and o.sugHead.point[2] == o.box.point[2], size .. " pt: the heading under the box, lined up with it")
  for _, line in ipairs(o.sugRows) do
    if line.dates.shown then
      check(line.dates.point[3] < o.sugHead.point[3], size .. " pt: a line under the heading")
      check(line.mark.point[2] >= line.dates.point[2] + line.dates:GetStringWidth(), size .. " pt: Mark off after the dates")
      check(line.raided.point[2] >= line.mark.point[2] + line.mark.w and line.raided.point[2] + line.raided.w <= UI.PAGE_W, size .. " pt: Raided after it, inside the page")
      check(line.mark.point[3] - line.mark.h >= -UI.PAGE_H - 0.01, size .. " pt: inside the page's bottom")
    end
  end
  if o.sugMore.shown then check(o.sugMore.point[3] - TEXT_H >= -UI.PAGE_H - 0.01, size .. " pt: the 'more' line inside the page") end
  local edBottom = V.editor.box.point[3] - V.editor.box.h
  check(o.box.point[3] <= edBottom, size .. " pt: the box still under the table")
end
TEXT_H, TEXT_PT = 12, 12
for _, fn in ipairs(UI.fontListeners) do fn() end
-- Mark off: the range typed into the box, saved, the nights off
o.sugRows[3].mark.scripts.OnClick(o.sugRows[3].mark)
local own = Prog:Own("nr-s2", "Cowfee")
eq(own and Prog.OffText(own.off), "11/26/26-11/27/26", "Mark off adds the range to the off nights")
eq(o.box.edit:GetText(), "11/26/26-11/27/26", "and the box shows it, ready for a name")
check(V.nights[V.nights.byKey["2026-11-26"]].skip and V.nights[V.nights.byKey["2026-11-27"]].skip, "the nights are off now")
eq(shownLines(), "10/16/26 | 11/05/26", "and no longer listed")
-- a name typed after it stays
o.box.edit:SetFocus() o.box.edit:SetText("11/26/26-11/27/26 Thanksgiving") o.box.edit:ClearFocus()
eq(Prog.OffText(own.off), "11/26/26-11/27/26 Thanksgiving", "a name added after it")
-- Mark off with the box already holding entries: a new line
o.sugRows[2].mark.scripts.OnClick(o.sugRows[2].mark)
eq(Prog.OffText(own.off), "11/05/26\\n11/26/26-11/27/26 Thanksgiving", "a second Mark off adds a line")
-- Raided: dismissed, saved on your own plan, never sent
o.sugRows[1].raided.scripts.OnClick(o.sugRows[1].raided)
eq(table.concat(own.notOff or {}, ","), "2026-10-16", "Raided keeps the night on the plan's notOff")
check(not o.sugHead.shown, "nothing left to suggest: the list hidden")
check(not V.nights[V.nights.byKey["2026-10-16"]].skip, "a raided night still counts")
check(not Prog.Serialise(Prog.Effective(own, "nr-s2", "Cowfee")):find("2026-10-16", 1, true), "the dismissed night isn't in the plan text")
-- done and back: still dismissed
V.edit.scripts.OnClick(V.edit)
V.edit.scripts.OnClick(V.edit)
check(PP.state.editing and not o.sugHead.shown, "editing again: none come back")
V.edit.scripts.OnClick(V.edit)

-- 4. A long list stops and counts the rest -------------------------------------------------------------------------------------------
V.scope.opts.set("Pug")
V.edit.scripts.OnClick(V.edit)
local n = #o.sug
check(n > 5,"Pug: a long list (" .. n .. ")")
local shown = 0
for _, line in ipairs(o.sugRows) do if line.dates.shown then shown = shown + 1 end end
eq(shown, 4, "at most four lines")
check(o.sugMore.shown and o.sugMore.text == ("And " .. (n - 4) .. " more."), "then 'And n more.' (" .. tostring(o.sugMore.text) .. ")")
V.edit.scripts.OnClick(V.edit)

-- 5. A raider who can't edit sees none ------------------------------------------------------------------------------------------------
V.scope.opts.set("Cowfee")
CRT.db.longTerm.progression = { own = {}, shared = {}, use = {} }
grp.inGroup, grp.leaders.Lead = true, true
check(Prog:Receive("nr-s2", "Cowfee", "v4;w20;n2;d5,6;f;gnh:1;b;k;o;gmythic:3;b;k;o", "Lead"), "the raider has the leader's plan")
PP.Refresh()
check(not Prog.CanEdit(), "the raider can't edit")
V.edit.scripts.OnClick(V.edit)
check(not PP.state.editing and #o.sug == 0 and not o.sugHead.shown, "no suggestions for the raider")
grp.inGroup, grp.leaders.Lead = false, nil

-- 6. Wording -------------------------------------------------------------------------------------------------------------------------
for _, src in ipairs({ progSrc, progPageSrc, chartSrc, recapProgSrc }) do
  check(not src:find("tipNoRaid", 1, true) and not src:find("noRaidAlpha", 1, true), "no no-raid shade left")
end
`);
