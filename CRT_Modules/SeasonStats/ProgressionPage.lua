local ADDON, CRT = ...

-- Season Stats > Progression (the third tab, built the first time it opens; SeasonStats/Page.lua): the plan for a
-- season, team and difficulty (CRT.SeasonProgress, SeasonStats/Progression.lua) beside the team's real progress. It
-- shares the Raid tab's Season and Difficulty picks and the page's Team filter (Stats:Scope), each a dropdown of its own
-- on the title row; Difficulty also picks which difficulty's plan shows and is edited. Under the tabs, from the top:
--   Edit plan (Done while editing), Send to team and Pop out at the right end of the tab row. Pop out opens the chart,
--   the cards and the table in a window of their own (SeasonStats/ProgressionWindow.lua).
--   The sub-tab row (UI.TabStrip): Chart, First kills and Recap on the left, the pick kept for the session
--   (pstate.sub). On Chart, a one-line summary after them ("Plan 32 of 34 nights · Killed 7 of 10 · 6 nights behind")
--   then Colour by plan (with its (?): the actual bars by their pulls against the plan's pull range, saved per player,
--   Prog.ColourByPlan) and Show (Plan and actual, Plan only, Actual only) at the right; on Recap, its two switches there.
--   While editing only, the settings row in the Edit Mode style: Weeks in season (slider), Raid nights a week
--   (dropdown with its (?)) and Starts on (dropdown with its (?): the difficulty's own start, a raid night listed under
--   its week, Prog.StartNights; closed it reads "W4 · Fri 9/11").
--   The status line (the plan's state, then, outside editing, a short read-only summary of the settings; a (?) when the
--   season has no start date in its season pack) and Use (Team plan / My plan, only when both exist).
--   Chart: the chart (SeasonStats/ProgressionChart.lua draws it, for the window too) down to the page's bottom. Edit
--   plan swaps it for a table: boss, pulls low, pulls high, raid nights, the first kill typed in from the logs (date,
--   pulls, nights), then Up and Down for the plan's boss order. Under it the Off nights row: the team's off nights and
--   extra nights typed in a box (its (?) says how), and the Read as list beside it. Under the box, when there are any,
--   the raid nights with no pulls recorded (Prog.Suggestions), one line each with Mark off (adds it to the box) and
--   Raided (dismissed for good, plan.notOff), at most L.sugMax lines then "And n more.". Edit plan opens on Chart;
--   picking First kills while editing saves the rows first and keeps editing, so Chart shows the table again as it was.
--   First kills: Against plan (Per boss / Whole plan, with its (?); saved per player, Prog.AgainstMode) at the right of
--   the sub-tab row, then three stat cards (Plan, Killed, Against plan) and the First kills table, one row per boss in a
--   scroll box filling the rest of the page. The setting drives the cards, the table, Chart's summary line and the Recap.
--   Recap: the team's progression as cards to flip through, filling the rest of the page from under the sub-tab row
--   (no status row: SeasonStats/ProgressionRecap.lua draws it from P.Compute).
-- Every row that holds text takes its height from a CRTFontSmall line (view.probe) plus named padding, and the tab is
-- laid out again on UI:OnFonts. Colours are theme keys (CRT_Dev/StyleGuide.md), layout numbers in L, wording in TEXT.
-- P.view keeps the parts for the harness (CRT_Dev/Tests/run_season_progress.js); it is also the chart's host (D.Build).

local Stats = CRT.SeasonStats
local Prog = CRT.SeasonProgress
local D = CRT.SeasonProgressChart
local Recap = CRT.SeasonProgressRecap
local UI = CRT.UI
local P = {}
CRT.SeasonProgressPage = P

local L = {
    left = 8, right = 8, filterTop = -2, seasonX = 190, seasonLabelW = 50, seasonW = 200, groupX = 470, groupLabelW = 64,
    groupW = 130, scopeX = 690, scopeLabelW = 40, scopeW = 130, -- the title row, where the Raid tab has its dropdowns
    buttonH = 22, buttonGap = 6, tabGap = 16, -- Edit plan, Send to team and Pop out on the tab row
    top = -68, subH = 24, -- the sub-tab row
    setRowH = 34, labelW = 116, weeksW = 140, perWeekW = 60, startW = 140, setGap = 20, -- the settings row
    startMaxH = 320, -- Starts on's open list scrolls past this
    statusW = 500, statusPad = 8, dropH = 32, useX = 560, useLabelW = 34, useW = 120, showLabelW = 40, showW = 180,
    againstLabelW = 90, againstW = 130, -- Against plan on First kills' sub-tab row, its (?) after it
    gap = 6, bottom = 4, axisH = 16, -- between the blocks; room left under the last; the edit table's headings row
    -- the edit table: a box is its text's height plus editBoxPad, a row the box plus editRowPad; Up and Down (the boss
    -- order, as the Development page's Boss order moves a boss) from orderX, orderGap apart
    editColW = 70, dateW = 100, editBoxPad = 8, editRowPad = 4, orderX = 790, orderGap = 4,
    editX = { low = 200, high = 280, nights = 360, killDate = 470, killPulls = 590, killNights = 670 },
    -- the Off nights row under the edit table: its label column, the box (offLines of text when there is room), then
    -- the Read as list offGap after it
    offLabelW = 120, offBoxW = 380, offGap = 12, offLines = 4,
    -- the nights with no pulls under the box: a line is a button's height (its text plus sugPad, at least buttonH),
    -- sugRowGap between lines, the buttons sugTextGap after the widest date; at most sugMax lines
    sugPad = 6, sugRowGap = 2, sugTextGap = 10, sugMax = 4,
}

-- Some keys below format two or more values (%s, %d) in a fixed order: a translation keeps that order (see Locale.lua).
local TEXT = CRT.Locale("SeasonStats.ProgressionPage", {
    season = "Season", difficulty = "Difficulty", team = "Team",
    edit = "Edit plan", done = "Done", send = "Send to team", popOut = "Pop out",
    editTip = "Set the pulls and raid nights you expect for each boss, and type in first kills from your logs.",
    sendTip = "Sends this plan to your group. Raiders running CRT see it on Season Stats > Progression.",
    popTip = "Open the chart and table in their own window",
    subTabs = { chart = "Chart", kills = "First kills", recap = "Recap" },
    weeks = "Weeks in season", weeksTip = "How many weeks the plan covers.",
    perWeek = "Raid nights a week",
    perWeekHelp = "Raid nights in a week, for the plan and the axis. It starts as the number of days ticked in the Late Tracker's schedule, or 2 with none ticked.",
    start = "Starts on", startWeekHeading = "Week %d", startPicked = "W%d · %s",
    startHelp = "The raid night this difficulty's plan starts. Normal/Heroic and Mythic each have their own plan: pick one in Difficulty. Nights before it are shaded on the chart.",
    readOnly = "This is the team's plan, so it can't be changed. Edit plan makes your own copy.",
    use = "Use", useTeam = "Team plan", useOwn = "My plan",
    show = "Show", showBoth = "Plan and actual", showPlan = "Plan only", showActual = "Actual only",
    against = "Against plan", againstBoss = "Per boss", againstWhole = "Whole plan",
    againstHelp = "Whole plan compares each kill with the date the plan had it, counting everything before it. Per boss compares each boss's raid nights with the nights you planned for it, so a long boss doesn't make every later boss look behind.",
    statusNew = "Your plan, not sent yet.", statusChanged = "Your plan, changed since it was sent.",
    statusSent = "Sent to %s at %s.", statusFrom = "Plan from %s on %s.",
    statusNone = "No plan yet. Click Edit plan to make one.", statusNoneRaider = "No plan from your raid leader yet.",
    statusAll = "%s Your kills from all raids: you don't have the team %s.",
    summary = "%d weeks, %s a week, from %s.", summaryStart = "%s starts W%d %s.",
    raidNight = "%d raid night", raidNights = "%d raid nights",
    noStart = "Season start",
    noStartHelp = "This season has no start date in CRT yet, so week 1 starts on your team's first recorded pull night.",
    columns = { order = "Order", name = "Boss", low = "Pulls low", high = "Pulls high", nights = "Raid nights",
        killDate = "First kill", killPulls = "Pulls", killNights = "Nights" },
    orderHelp = "The order your team does the bosses in. The chart, its plan bars and the First kills table follow it.",
    up = "Up", down = "Down",
    killHelp = "Type a boss's first kill from your logs: the date (like 9/25/26), and its pulls and raid nights if you know them. It replaces what CRT recorded for that boss and is sent with the plan. Clear the date to remove it.",
    badDate = "Not a date", badDateTip = "Type a date like %s.", futureDate = "That date is after today.",
    earlyDate = "That date is before the season started.", noDate = "Type the first kill date.",
    needDate = "Fix the first kill date marked red for: %s.",
    offNights = "Off nights",
    offHelp = "Nights your team won't raid, like holidays. Type one a line, or separate them with commas: a date or a range, then a name if you like, like 11/26/26 Thanksgiving or 12/24/26-1/1/27 Holiday break. Start a line with + for an extra raid night off the schedule, like +9/12/26 Weekend push. CRT adds an extra night by itself when a kill or pulls fall on a day off the schedule. Off nights are left out of the raid night counts; the bars run on over them. They are sent with the plan.",
    offLine = "%s: %s", offRange = "%s-%s", extraLine = "Extra night: %s", noRaidNights = "no raid nights",
    notRead = "Not read: %s", readAsNone = "No off nights.",
    offWhy = { bad = "Type a date like 11/26/26, or a range like 12/24/26-1/1/27.", order = "The range ends before it starts.",
        range = "An extra night is one day.", before = "That is before the season starts.", after = "That is after the season ends.",
        many = "That is more than a plan keeps." },
    needOff = "Fix the off nights marked red: %s.",
    suggest = "No pulls recorded on these raid nights:",
    suggestHelp = "CRT shows raid nights with no recorded pulls here. Mark a night off if the raid didn't happen; choose Raided if it did (for example before CRT was running).",
    markOff = "Mark off", markOffTip = "Adds it to Off nights. You can type a name after it.",
    raided = "Raided", raidedTip = "The raid happened. CRT won't list this again.",
    sugMore = "And %d more.",
})
P.TEXT = TEXT

local view -- the parts, once built
local shared -- the Raid tab's picks (season, group), from Page.lua
-- show: the chart's Show pick; sub: the sub-tab shown ("chart", "kills" or "recap"), both for the session
local pstate = { show = "both", editing = false, sub = "chart" }

local text, showTip, hideTip = D.Text, D.ShowTip, D.HideTip
local pooled, hideFrom = D.Pooled, D.HideFrom
local groupLabel = D.GroupLabel

local function season()
    return shared and shared.season
end

local function group()
    return shared and shared.group
end

-- The team the plan shown is for: the page's Team filter, or a team picked here that you don't have (a received
-- plan's, pstate.planTeam), which the filter can't hold.
local function team()
    return pstate.planTeam or Stats:Scope()
end

-- The counters' scope beside it: the filter's, or All for a team you don't have.
local function countScope()
    return pstate.planTeam and Stats.ALL or Stats:Scope()
end

-- The Team dropdown: the page's filter (Stats.ScopeOptions), and any team with a plan for the season shown.
local function teamOptions()
    local out = Stats.ScopeOptions()
    local seen = {}
    for _, o in ipairs(out) do
        seen[o.key] = true
    end
    local db = Prog.DB()
    for _, store in ipairs({ db.own, db.shared }) do
        local list = {}
        for name in pairs(type(store[season()]) == "table" and store[season()] or {}) do
            list[#list + 1] = name
        end
        table.sort(list)
        for _, name in ipairs(list) do
            if not seen[name] then
                seen[name] = true
                out[#out + 1] = { key = name, label = name }
            end
        end
    end
    return out
end

local function teamLabel(key)
    for _, o in ipairs(teamOptions()) do
        if o.key == key then
            return o.label
        end
    end
    return tostring(key)
end

local function seasonLabel(key)
    for _, o in ipairs(Stats.SeasonOptions()) do
        if o.key == key then
            return o.label
        end
    end
    return tostring(key)
end

-- What the tab shows, by name, for the pop-out's title: the season's, the difficulty's and the team's.
function P.PickLabels()
    return seasonLabel(season()), groupLabel(group()), teamLabel(team())
end

-- What the chart, cards and table are drawn from, for the tab and the pop-out (D.Paint's d, without bars): the plan
-- in use for the picks, its settings with the defaults (eff), the rows in the plan's boss order, the night slots and
-- the difficulty's plan (gp), the nights on the axis (axis: Prog.Axis, with the off, extra and no-pull nights), and where
-- the plan came from (source).
function P.Compute()
    local plan, source = Prog:InUse(season(), team())
    local eff = Prog.Effective(plan, season(), countScope())
    local rows, slots, gp, axis = Prog.Rows(season(), group(), countScope(), eff)
    return { plan = plan, source = source, eff = eff, rows = rows, slots = slots, gp = gp, axis = axis, group = group() }
end

-- The drawing's words and sizes, as the harness and older callers know them (SeasonStats/ProgressionChart.lua).
P.PlanText, P.ActualText, P.TipLines, P.TableCells = D.PlanText, D.ActualText, D.TipLines, D.TableCells
P.FitText = D.FitText
P.PlaceText = D.PlaceText
P.MeasureNames = D.MeasureNames

-- The plan's status line.
function P.StatusText(seasonKey, teamKey)
    local s = P.PlanStatus(seasonKey, teamKey)
    if pstate.planTeam and pstate.planTeam == teamKey then
        return TEXT.statusAll:format(s, teamKey)
    end
    return s
end

function P.PlanStatus(seasonKey, teamKey)
    local _, source, rec = Prog:InUse(seasonKey, teamKey)
    if source == "own" then
        local st, sent = Prog:SentState(seasonKey, teamKey)
        if st == "sent" then
            return TEXT.statusSent:format(sent.team or teamLabel(teamKey), Prog.ShortDate(sent.at) .. " " .. date("%H:%M", sent.at))
        elseif st == "changed" then
            return TEXT.statusChanged
        end
        return TEXT.statusNew
    elseif source == "team" then
        return TEXT.statusFrom:format(tostring(rec.from or ""), Prog.ShortDate(rec.at))
    end
    return Prog.CanEdit() and TEXT.statusNone or TEXT.statusNoneRaider
end

-- The settings, read-only: "16 weeks, 2 raid nights a week, from 8/18/26." and " Mythic starts W4 Fri 9/11." when the
-- difficulty starts after the season's first night (Prog.StartIndex on axis, Prog.Axis; the scheduled nights when nil).
function P.Summary(eff, groupKey, axis)
    local nights = (eff.perWeek == 1 and TEXT.raidNight or TEXT.raidNights):format(eff.perWeek)
    local s = TEXT.summary:format(eff.weeks, nights, Prog.ShortDate(Prog.KeyTime(eff.start)))
    local gp = Prog.GroupPlan(eff, groupKey)
    local start = Prog.StartIndex(axis, gp, eff)
    if start > 1 then
        local t = Prog.NightTime(start, eff, Prog.Slots(eff.perWeek, eff.start, eff.days), axis)
        local night = t and Prog.NightLabel(date("%Y-%m-%d", t)) or ""
        s = s .. " " .. TEXT.summaryStart:format(groupLabel(groupKey), gp.startWeek, night)
    end
    return s
end

-- Starts on: a key per raid night a plan may start on, "<week>:<night>".
local function startKey(week, night)
    return week .. ":" .. night
end

-- Starts on's list: each week of the plan a heading ("Week 4"), then its raid nights ("Fri 9/11", Prog.StartNights),
-- each read "W4 · Fri 9/11" once picked.
function P.StartOptions(eff, axis)
    local out = {}
    for w = 1, eff.weeks do
        local list = Prog.StartNights(axis, w)
        if #list > 0 then
            out[#out + 1] = { title = true, label = TEXT.startWeekHeading:format(w) }
            for n, i in ipairs(list) do
                local label = Prog.NightLabel(axis[i].key)
                out[#out + 1] = { key = startKey(w, n), label = label, closedText = TEXT.startPicked:format(w, label) }
            end
        end
    end
    return out
end

-- What may change now: the plan's fields only on your own plan (or none yet), and only for the leader or an assist
-- in a group.
local function canChange()
    local ok, why = Prog.CanEdit()
    if not ok then
        return false, why
    end
    local _, source = Prog:InUse(season(), team())
    if source == "team" then
        return false, TEXT.readOnly
    end
    return true
end

-- Sizes --------------------------------------------------------------------------------------------------------------

-- The text's height at the current font size (view.probe holds a line of CRTFontSmall), for every row that holds text.
local function textH()
    return D.TextHeight(view)
end
P.TextHeight = textH

function P.BarHeight()
    return D.BarHeight(view)
end

function P.RowHeight()
    return D.RowHeight(view)
end

function P.TableRowHeight()
    return D.TableRowHeight(view)
end

-- The rows' room above the first and under the last inside the chart's scroll area.
function P.ChartPad()
    return D.L.chartPad
end

-- The edit table ----------------------------------------------------------------------------------------------------------

local PLAN_KEYS = { "low", "high", "nights" }
local BOX_ORDER = { "low", "high", "nights", "killDate", "killPulls", "killNights" }

-- a box being typed in keeps its text, and so do the kill boxes while the date box is marked (er.badDate);
-- planOnly leaves the kill boxes as typed
local function fillBoxes(er, planOnly)
    local v, k = er.values, er.kill
    for _, key in ipairs(PLAN_KEYS) do
        local box = er[key]
        if not box:HasFocus() then
            box:SetText(v and tostring(v[key]) or "")
        end
    end
    if planOnly or er.badDate then
        return
    end
    if not er.killDate:HasFocus() then
        er.killDate:SetText(k and Prog.ShortDate(k.at) or "")
    end
    for key, field in pairs({ killPulls = "pulls", killNights = "nights" }) do
        if not er[key]:HasFocus() then
            er[key]:SetText(k and k[field] and tostring(k[field]) or "")
        end
    end
end

-- A date box marked: a bad-coloured edge, and its tooltip says why (why: "bad", "future" or "early" from
-- Prog.ParseDate, or "noDate" for pulls or nights typed with no date), or nil to clear it.
local function setBadDate(er, why)
    er.badDate = why or nil
    er.killDate.badEdge:SetShown(er.badDate ~= nil)
end

-- Marks the date box and puts back the kill boxes as typed: nothing of them is saved until the date reads.
local function holdKill(er, typed, why)
    setBadDate(er, why)
    er.killDate:SetText(typed.date or "")
    er.killPulls:SetText(typed.pulls or "")
    er.killNights:SetText(typed.nights or "")
end

local function sameKill(a, b)
    if a == nil or b == nil then
        return a == b
    end
    return a.at == b.at and a.pulls == b.pulls and a.nights == b.nights
end

-- typed: the row's kill boxes as they were read before anything was saved (saving refills the boxes)
local function commitKill(er, typed)
    local date = (typed.date or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if date == "" then
        -- pulls or nights with no date stay in their boxes, the date box marked, until a date is typed
        local held = (typed.pulls or "") ~= "" or (typed.nights or "") ~= ""
        setBadDate(er, held and "noDate" or nil)
        if er.kill then
            Prog:SetKill(season(), team(), group(), er.encounterID, nil)
        end
        if held then
            holdKill(er, typed, "noDate")
        end
        return
    end
    local key, why = Prog.ParseDate(date, Prog.SeasonStart(season()))
    if not key then
        holdKill(er, typed, why) -- not saved: the boxes keep what was typed
        return
    end
    setBadDate(er, nil)
    local want = Prog.KillValues(Prog.KillTime(key), typed.pulls, typed.nights)
    if sameKill(want, er.kill) then
        fillBoxes(er)
        return
    end
    er.kill = Prog:SetKill(season(), team(), group(), er.encounterID, want.at, want.pulls, want.nights)
    fillBoxes(er)
end

local function commitRow(er)
    if not (er.encounterID and pstate.editing) then
        return
    end
    -- every box is read before anything is saved: a save redraws the table and refills the boxes from saved values
    local low, high, nights = er.low:GetText(), er.high:GetText(), er.nights:GetText()
    local typed = { date = er.killDate:GetText(), pulls = er.killPulls:GetText(), nights = er.killNights:GetText() }
    local v, was = Prog.BossValues(low, high, nights), er.values
    if (v == nil and was == nil) or (v and was and v.low == was.low and v.high == was.high and v.nights == was.nights) then
        fillBoxes(er, true) -- unchanged: nothing saved
    else
        er.values = Prog:SetBoss(season(), team(), er.encounterID, low, high, nights, group())
        fillBoxes(er)
    end
    commitKill(er, typed)
end

-- The box after (or with back, before) er's key box in the edit table, or nil at either end.
function P.NextBox(er, key, back)
    local list = {}
    for _, row in ipairs(view.editor.rows) do
        if row:IsShown() then
            for _, k in ipairs(BOX_ORDER) do
                list[#list + 1] = row[k]
            end
        end
    end
    for i, box in ipairs(list) do
        if box == er[key] then
            return list[back and i - 1 or i + 1]
        end
    end
    return nil
end

-- A box of the edit table: a number box, or (date) a text box for a date.
local function editBox(parent, er, key, date)
    local edit = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    edit:SetAutoFocus(false)
    edit:SetFontObject(CRTFontHighlight)
    edit:SetNumeric(not date)
    edit:SetMaxLetters(date and 10 or 4)
    edit:SetSize((date and L.dateW or L.editColW) - 10, textH() + L.editBoxPad)
    UI:SkinEditBox(edit)
    edit:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    -- Escape puts the box's saved value back (losing focus then saves that, unchanged)
    edit:SetScript("OnEscapePressed", function(self)
        local saved
        if date then
            setBadDate(er, nil)
            saved = er.kill and Prog.ShortDate(er.kill.at)
        elseif key == "killPulls" or key == "killNights" then
            saved = er.kill and er.kill[key == "killPulls" and "pulls" or "nights"]
        else
            saved = er.values and er.values[key]
        end
        self:SetText(saved and tostring(saved) or "")
        self:ClearFocus()
    end)
    edit:SetScript("OnEditFocusLost", function()
        commitRow(er)
    end)
    edit:SetScript("OnEditFocusGained", function()
        P.ScrollToRow(er)
    end)
    -- Tab moves to the next box (Shift+Tab back), row after row
    edit:SetScript("OnTabPressed", function(self)
        local next = P.NextBox(er, key, IsShiftKeyDown and IsShiftKeyDown())
        self:ClearFocus() -- saves this box's row first
        if next then
            next:SetFocus()
        end
    end)
    if date then
        local edge = CreateFrame("Frame", nil, edit, "BackdropTemplate")
        edge:SetAllPoints()
        edge:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
        UI.Tint(edge, "SetBackdropBorderColor", "bad")
        edge:Hide()
        edit.badEdge = edge
        edit:SetScript("OnEnter", function(self)
            if er.badDate == "bad" then
                showTip(self, { TEXT.badDate, TEXT.badDateTip:format(Prog.ShortDate(time())) })
            elseif er.badDate then
                local why = { future = TEXT.futureDate, early = TEXT.earlyDate, noDate = TEXT.noDate }
                showTip(self, { TEXT.columns.killDate, why[er.badDate] or TEXT.noDate })
            end
        end)
        edit:SetScript("OnLeave", hideTip)
    end
    er[key] = edit
    return edit
end

local function buildEditRow(editor, i)
    local er = CreateFrame("Frame", nil, editor.child)
    er:SetSize(editor.innerW, textH() + L.editBoxPad + L.editRowPad)
    er.name = text(er, "CRTFontSmall", 0, 0, L.editX.low - 10)
    er.name:ClearAllPoints()
    er.name:SetPoint("LEFT", er, "LEFT", 0, 0)
    for _, key in ipairs(BOX_ORDER) do
        local box = editBox(er, er, key, key == "killDate")
        box:SetPoint("LEFT", er, "LEFT", L.editX[key], 0)
    end
    -- the boss order: Up and Down move the row's boss a place, as the Development page's Boss order does
    er.up = UI.PanelButton(er, TEXT.up, textH() + L.editBoxPad, function()
        P.MoveBoss(er, -1)
    end)
    er.down = UI.PanelButton(er, TEXT.down, textH() + L.editBoxPad, function()
        P.MoveBoss(er, 1)
    end)
    er.index = i
    return er
end

-- The edit table: its headings, then its rows in a scroll box (UI.ScrollBox) under them.
local function buildEditor(f)
    local editor = CreateFrame("Frame", nil, f)
    editor:SetSize(UI.PAGE_W - L.left - L.right, 1)
    editor.box = UI.ScrollBox(editor, "CowfeeRaidToolsProgressEdit", UI.PAGE_W - L.left - L.right)
    editor.box:SetPoint("TOPLEFT", 0, -L.axisH)
    editor.innerW = editor.box.innerW
    editor.child = CreateFrame("Frame", nil, editor.box.scroll)
    editor.child:SetSize(editor.innerW, 1)
    editor.box.scroll:SetScrollChild(editor.child)
    editor.heads = {}
    local cols = { { "name", 0, L.editX.low - 10 } }
    for _, key in ipairs(BOX_ORDER) do
        cols[#cols + 1] = { key, L.editX[key], (key == "killDate" and L.dateW or L.editColW) + 10 }
    end
    cols[#cols + 1] = { "order", L.orderX }
    for _, col in ipairs(cols) do
        local fs = text(editor, "CRTFontSmall", UI.SCROLL_BOX_PAD + col[2], 0)
        fs:SetText(UI.HeadingText(TEXT.columns[col[1]]))
        editor.heads[col[1]] = fs
    end
    editor.killHelp = UI.HelpRight(editor.heads.killDate, TEXT.columns.killDate, TEXT.killHelp)
    editor.orderHelp = UI.HelpRight(editor.heads.order, TEXT.columns.order, TEXT.orderHelp)
    editor.rows = {}
    editor:Hide()
    return editor
end

local function paintEditor(rows, gp)
    local editor = view.editor
    local boxH = textH() + L.editBoxPad
    local rowH = boxH + L.editRowPad
    view.editRowH = rowH
    for i, r in ipairs(rows) do
        local er = pooled(editor.rows, i, function()
            return buildEditRow(editor, i)
        end)
        er:ClearAllPoints()
        er:SetPoint("TOPLEFT", 0, -(i - 1) * rowH)
        er:SetSize(editor.innerW, rowH)
        for _, key in ipairs(BOX_ORDER) do
            er[key]:SetSize((key == "killDate" and L.dateW or L.editColW) - 10, boxH)
        end
        er.index = i
        er.up:SetHeight(boxH)
        er.down:SetHeight(boxH)
        er.up:ClearAllPoints()
        er.up:SetPoint("LEFT", er, "LEFT", L.orderX, 0)
        er.down:ClearAllPoints()
        er.down:SetPoint("LEFT", er.up, "RIGHT", L.orderGap, 0)
        er.up:SetEnabled(i > 1)
        er.down:SetEnabled(i < #rows)
        -- a held kill (er.badDate) belongs to the plan it was typed in: another season, team, difficulty or boss clears it
        local planKey = table.concat({ tostring(season()), tostring(team()), tostring(group()), tostring(r.encounterID) }, "|")
        if er.planKey ~= planKey then
            setBadDate(er, nil)
        end
        er.planKey = planKey
        er.encounterID = r.encounterID
        er.name:SetText(r.name)
        local b, k = gp.bosses[r.encounterID], gp.kills[r.encounterID]
        er.values = type(b) == "table" and Prog.BossValues(b.low, b.high, b.nights) or nil
        er.kill = type(k) == "table" and Prog.KillValues(k.at, k.pulls, k.nights) or nil
        fillBoxes(er)
    end
    hideFrom(editor.rows, #rows)
    local h = math.max(1, #rows * rowH)
    editor.child:SetSize(editor.innerW, h)
    return h
end

-- Scrolls the edit table so er's row shows (a box focused by Tab may be under the box's bottom).
local function scrollToRow(er)
    local scroll = view and view.editor and view.editor.box.scroll
    local rowH = view and view.editRowH
    if not (scroll and rowH and er.index) then
        return
    end
    local top, h = (er.index - 1) * rowH, scroll:GetHeight() or 0
    local now = scroll:GetVerticalScroll() or 0
    if top < now then
        scroll:SetVerticalScroll(top)
    elseif top + rowH > now + h then
        scroll:SetVerticalScroll(math.min(scroll:GetVerticalScrollRange() or 0, top + rowH - h))
    end
end
P.ScrollToRow = scrollToRow

-- Moves er's boss a place up (dir -1) or down (1) in the difficulty's boss order, after saving the rows as typed (the
-- table is drawn again in the new order).
function P.MoveBoss(er, dir)
    if not (pstate.editing and er.encounterID) then
        return
    end
    P.CommitEdits()
    local ids = {}
    for _, r in ipairs(view.data or {}) do
        ids[#ids + 1] = r.encounterID
    end
    Prog:MoveBoss(season(), team(), group(), ids, er.encounterID, dir)
end

-- The Off nights box --------------------------------------------------------------------------------------------------------
-- While editing, under the edit table: Off nights with its (?), a multi-line box (UI.CodeBox) for the team's off and
-- extra nights (Prog.ParseOff), and the Read as list beside it naming each entry and its raid nights, or "Not read" in
-- red. The entries that read are saved when the box lets go of the keyboard (and before Done, Send to team or another
-- pick); a line that doesn't read keeps the box as typed, its edge red, until it is fixed or cleared.

-- The season's days for the plan shown (Prog.SeasonDays), for reading the box.
local function seasonDays()
    return Prog.SeasonDays(view.eff or Prog.Effective(nil, season(), countScope()))
end

-- The Read as list's lines for what the box holds now (entries and the lines not read).
function P.ReadAsLines(list, bad)
    local lines = {}
    for _, e in ipairs(list) do
        local dates = Prog.ShortDate(Prog.KeyTime(e.from))
        if e.to then
            dates = TEXT.offRange:format(dates, Prog.ShortDate(Prog.KeyTime(e.to)))
        end
        local name = e.label and (dates .. " " .. e.label) or dates
        if e.extra then
            lines[#lines + 1] = TEXT.extraLine:format(name)
        else
            local n = Prog.OffCount(e, view and view.nights)
            local count = n == 0 and TEXT.noRaidNights or (n == 1 and TEXT.raidNight or TEXT.raidNights):format(n)
            lines[#lines + 1] = TEXT.offLine:format(name, count)
        end
    end
    for _, b in ipairs(bad) do
        lines[#lines + 1] = UI.BadText(TEXT.notRead:format(b.line))
    end
    return lines
end

-- Reads the box: the Read as list and the red edge follow it; nothing is saved.
local function readOffBox()
    local o = view.off
    local first, last = seasonDays()
    local list, bad = Prog.ParseOff(o.box.edit:GetText() or "", first, last)
    o.bad = bad
    o.edge:SetShown(#bad > 0)
    local lines = P.ReadAsLines(list, bad)
    o.readAs:SetText(#lines > 0 and table.concat(lines, "\n") or TEXT.readAsNone)
    return list, bad
end
P.ReadOffBox = readOffBox

local function sameOff(a, b)
    if #a ~= #b then
        return false
    end
    for i = 1, #a do
        local x, y = a[i], b[i]
        if x.from ~= y.from or x.to ~= y.to or x.label ~= y.label or (x.extra or false) ~= (y.extra or false) then
            return false
        end
    end
    return true
end

-- Saves the entries that read (a line that doesn't keeps the box as typed: o.held).
local function commitOff()
    local o = view and view.off
    if not (o and pstate.editing) then
        return
    end
    local list, bad = readOffBox()
    o.held = #bad > 0 or nil
    local own = Prog:Own(season(), team())
    if not sameOff(list, Prog.CleanOff(own and own.off)) then
        Prog:SetOff(season(), team(), list)
    end
end

-- Fills the box from the plan shown, unless it is being typed in or holds a line that doesn't read. A held box belongs
-- to the season and team it was typed for.
local function fillOffBox(eff)
    local o = view.off
    local key = tostring(season()) .. "|" .. tostring(team())
    if o.planKey ~= key then
        o.held = nil
    end
    o.planKey = key
    if not (o.box.edit:HasFocus() or o.held) then
        o.box.edit:SetText(Prog.OffText(eff.off))
    end
    readOffBox()
end

local function offTip(self)
    local o = view.off
    local lines = { TEXT.offNights }
    for _, b in ipairs(o.bad or {}) do
        lines[#lines + 1] = TEXT.notRead:format(b.line) .. " " .. (TEXT.offWhy[b.why] or TEXT.offWhy.bad)
    end
    if #lines > 1 then
        showTip(self, lines)
    end
end

local function buildOffBox(f)
    local o = {}
    o.label = text(f, "CRTFontSmall", 0, 0)
    o.label:SetText(UI.HeadingText(TEXT.offNights))
    o.help = UI.HelpRight(o.label, TEXT.offNights, TEXT.offHelp)
    o.box = UI.CodeBox(f, "CowfeeRaidToolsProgressOff", L.offBoxW, function()
        readOffBox()
    end)
    o.box.edit:SetScript("OnEditFocusLost", commitOff)
    o.edge = CreateFrame("Frame", nil, o.box, "BackdropTemplate")
    o.edge:SetAllPoints()
    o.edge:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    UI.Tint(o.edge, "SetBackdropBorderColor", "bad")
    o.edge:Hide()
    for _, part in ipairs({ o.box, o.box.edit }) do
        part:HookScript("OnEnter", offTip)
        part:HookScript("OnLeave", hideTip)
    end
    o.readAs = text(f, "CRTFontSmall", 0, 0, 1)
    o.readAs:SetWordWrap(true)
    o.readAs:SetJustifyV("TOP")
    -- the nights with no pulls, under the box (their lines are made as needed: sugLine)
    o.sug, o.sugRows = {}, {}
    o.sugHead = text(f, "CRTFontSmall", 0, 0)
    o.sugHead:SetText(TEXT.suggest)
    o.sugHelp = UI.HelpRight(o.sugHead, TEXT.suggest, TEXT.suggestHelp)
    o.sugMore = text(f, "CRTFontSmall", 0, 0)
    return o
end

-- The nights with no pulls ----------------------------------------------------------------------------------------------
-- Under the Off nights box while you edit your own plan: the scheduled nights with no pulls recorded that aren't off
-- or dismissed (Prog.Suggestions), nights side by side as one line. Mark off types the night (or range) into the box
-- and saves it, so the night is off; Raided keeps it on the plan's notOff (Prog:DismissNights), never sent. A raider
-- who can't edit never edits, so never sees them.

-- A suggestion's dates: "10/16/26", or a range "11/26/26-11/27/26".
local function sugDates(e)
    local dates = Prog.ShortDate(Prog.KeyTime(e.from))
    if e.to then
        dates = TEXT.offRange:format(dates, Prog.ShortDate(Prog.KeyTime(e.to)))
    end
    return dates
end
P.SuggestDates = sugDates

-- Mark off: the night or range on a new line of the box, saved as the box is (a line that doesn't read stays held).
function P.MarkOff(e)
    local o = view and view.off
    if not (o and pstate.editing and e) then
        return
    end
    local line = Prog.OffText({ { from = e.from, to = e.to } })
    local now = (o.box.edit:GetText() or ""):gsub("%s+$", "")
    o.box.edit:SetText(now ~= "" and (now .. "\n" .. line) or line)
    commitOff()
end

-- Raided: never suggested again for this season and team.
function P.Dismiss(e)
    if not (pstate.editing and e and canChange()) then
        return
    end
    Prog:DismissNights(season(), team(), e.keys)
end

-- Line i's parts (made the first time): its dates and its two buttons.
local function sugLine(f, i)
    local rows = view.off.sugRows
    if not rows[i] then
        local line = {}
        line.dates = text(f, "CRTFontSmall", 0, 0)
        line.mark = UI.PanelButton(f, TEXT.markOff, L.buttonH, function()
            P.MarkOff(line.entry)
        end)
        line.raided = UI.PanelButton(f, TEXT.raided, L.buttonH, function()
            P.Dismiss(line.entry)
        end)
        for _, pair in ipairs({ { line.mark, TEXT.markOff, TEXT.markOffTip }, { line.raided, TEXT.raided, TEXT.raidedTip } }) do
            local b, title, tip = pair[1], pair[2], pair[3]
            b:HookScript("OnEnter", function(self)
                showTip(self, { title, tip })
            end)
            b:HookScript("OnLeave", hideTip)
        end
        rows[i] = line
    end
    return rows[i]
end

-- A line's height: a button's, its text plus L.sugPad at least L.buttonH; the heading's: its text or its (?).
local function sugRowH()
    return math.max(L.buttonH, textH() + L.sugPad)
end

local function sugHeadH()
    return math.max(textH(), UI.HELP_SIZE or 20) + L.sugRowGap
end

-- The block's height for n suggestions in avail, and the lines shown (at most L.sugMax, fewer when room is short, the
-- rest counted on an "And n more." line). 0 when there are none or not even the heading fits.
local function sugLayout(n, avail)
    if n == 0 then
        return 0, 0
    end
    local rowH = sugRowH() + L.sugRowGap
    local shown = math.min(n, L.sugMax)
    local function height(k)
        return sugHeadH() + k * rowH + (k < n and textH() or 0)
    end
    while shown > 0 and height(shown) > avail do
        shown = shown - 1
    end
    if height(shown) > avail then
        return 0, 0
    end
    return height(shown), shown
end

-- Shows the heading and the first shown suggestions from x, y down, h high (sugLayout; h nil or 0: all hidden).
local function placeSuggest(x, y, h, shown)
    local o = view.off
    local list = o.sug or {}
    local on = (h or 0) > 0
    shown = on and shown or 0
    o.sugHead:SetShown(on)
    o.sugHelp:SetShown(on)
    o.sugMore:SetShown(on and shown < #list)
    if not on then
        for _, line in ipairs(o.sugRows) do
            line.dates:Hide()
            line.mark:Hide()
            line.raided:Hide()
        end
        return
    end
    o.sugHead:ClearAllPoints()
    o.sugHead:SetPoint("TOPLEFT", x, y - (sugHeadH() - L.sugRowGap - textH()) / 2)
    y = y - sugHeadH()
    local rowH, dateW = sugRowH(), 0
    for i = 1, shown do
        local line = sugLine(view.page, i)
        line.entry = list[i]
        line.dates:SetText(sugDates(list[i]))
        dateW = math.max(dateW, math.ceil(line.dates:GetStringWidth() or 0))
    end
    for i = 1, shown do
        local line = o.sugRows[i]
        line.dates:Show()
        line.mark:Show()
        line.raided:Show()
        line.dates:ClearAllPoints()
        line.dates:SetPoint("TOPLEFT", x, y - (rowH - textH()) / 2)
        line.mark:SetHeight(rowH)
        line.raided:SetHeight(rowH)
        local bx = x + dateW + L.sugTextGap
        line.mark:ClearAllPoints()
        line.mark:SetPoint("TOPLEFT", bx, y)
        line.raided:ClearAllPoints()
        line.raided:SetPoint("TOPLEFT", bx + line.mark:GetWidth() + L.buttonGap, y)
        y = y - rowH - L.sugRowGap
    end
    for i = shown + 1, #o.sugRows do
        local line = o.sugRows[i]
        line.dates:Hide()
        line.mark:Hide()
        line.raided:Hide()
    end
    o.sugMore:ClearAllPoints()
    o.sugMore:SetPoint("TOPLEFT", x, y)
    o.sugMore:SetText(TEXT.sugMore:format(#list - shown))
end

-- The Off nights row's height: L.offLines lines of text in the box, fewer (one at least) when room is short.
local function offHeight(room)
    local pad = 2 * UI.SCROLL_BOX_PAD
    local want = L.offLines * textH() + pad
    return math.max(textH() + pad, math.min(want, room))
end

-- Shows the Off nights row at y, h high (on is false: hidden).
local function placeOff(on, y, h)
    local o = view.off
    for _, part in ipairs({ o.label, o.help, o.box, o.readAs }) do
        part:SetShown(on)
    end
    if not on then
        placeSuggest(nil)
        return
    end
    local helpW = (UI.HELP_GAP or 4) + (UI.HELP_SIZE or 20)
    o.label:ClearAllPoints()
    o.label:SetPoint("TOPLEFT", L.left, y - UI.SCROLL_BOX_PAD)
    local boxX = L.left + math.max(L.offLabelW, math.ceil(o.label:GetStringWidth() or 0) + helpW + L.gap)
    o.boxX = boxX
    o.box:ClearAllPoints()
    o.box:SetPoint("TOPLEFT", boxX, y)
    o.box:SetSize(L.offBoxW, h)
    local readX = boxX + L.offBoxW + L.offGap
    o.readAs:ClearAllPoints()
    o.readAs:SetPoint("TOPLEFT", readX, y - UI.SCROLL_BOX_PAD)
    o.readAs:SetWidth(math.max(1, UI.PAGE_W - L.right - readX))
    o.readAs:SetHeight(math.max(1, h - UI.SCROLL_BOX_PAD))
    o.readAs:SetMaxLines(math.max(1, math.floor((h - UI.SCROLL_BOX_PAD) / textH())))
    o.h = h
end

-- The buttons on the tab row --------------------------------------------------------------------------------------------

-- Edit plan, Send to team and Pop out, right-aligned on the tab row right of the tabs (Stats.TabRow), each sized from
-- its label and never wider than the room left.
local function placeButtons()
    local tabsRight, top, rowH = Stats.TabRow()
    local left = tabsRight + L.tabGap
    local room = UI.PAGE_W - L.right - left
    UI.FitButton(view.pop, math.floor(room / 3))
    UI.FitButton(view.send, math.floor((room - L.buttonGap - view.pop:GetWidth()) / 2))
    UI.FitButton(view.edit, math.max(1, room - 2 * L.buttonGap - view.pop:GetWidth() - view.send:GetWidth()))
    local y = top - math.max(0, (rowH or 0) - L.buttonH) / 2
    local x = UI.PAGE_W - L.right
    for _, b in ipairs({ view.pop, view.send, view.edit }) do
        x = x - b:GetWidth()
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", x, y)
        x = x - L.buttonGap
    end
end

local function refreshButtons()
    view.edit:SetText(pstate.editing and TEXT.done or TEXT.edit)
    local ok, why = Prog.CanEdit()
    view.edit:SetEnabled(ok)
    UI.GreyWhy(view.edit, ok, why, TEXT.edit, TEXT.editTip)
    local sendOk, sendWhy = Prog:CanSend(season(), team())
    view.send:SetEnabled(sendOk)
    UI.GreyWhy(view.send, sendOk, sendWhy, TEXT.send, TEXT.sendTip)
    placeButtons()
end

-- Layout -------------------------------------------------------------------------------------------------------------------

local function at(region, y, x)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", x or L.left, y)
end

-- The sub-tabs' right edge (as wide as their labels, UI.TAB_GAP apart).
local function subTabsRight()
    local right = L.left
    for i, key in ipairs({ "chart", "kills", "recap" }) do
        right = right + (i > 1 and (UI.TAB_GAP or 0) or 0) + (view.subTabs[key]:GetWidth() or 0)
    end
    return right
end

-- Places the blocks one under the other from the tab row down: the sub-tab row (with, on Chart, the summary and
-- Show; on Recap, its switches), the settings row (editing, on Chart), the status row (not on Recap), then on Chart
-- the chart, or the edit table and the Off nights row while editing, down to the page's bottom; on First kills the
-- cards and the First kills table down to it; on Recap its card and the row under it down to it.
local function layout(editorH)
    local y = L.top
    local editing, chart, recap = pstate.editing, pstate.sub == "chart", pstate.sub == "recap"
    local rowH = math.max(L.dropH, L.subH)
    local showX = UI.PAGE_W - L.right - view.show:GetWidth()
    local sumX = subTabsRight() + L.tabGap
    -- Colour by plan just left of Show, the summary up to it
    local colourX = showX - L.tabGap - D.ColourCheckWidth(view.colourCheck)
    view.summaryText:SetShown(chart)
    view.show:SetShown(chart)
    at(view.summaryText, y - (L.subH - textH()) / 2, sumX)
    view.summaryText:SetWidth(math.max(1, colourX - L.gap - sumX))
    at(view.show, y, showX)
    D.PlaceColourCheck(view.colourCheck, colourX, y, rowH, chart)
    -- First kills: Against plan at the right, its (?) after it
    local kills = pstate.sub == "kills"
    view.against:SetShown(kills)
    view.againstHelp:SetShown(kills)
    at(view.against, y, UI.PAGE_W - L.right - view.against:GetWidth() - (UI.HELP_GAP or 4) - (UI.HELP_SIZE or 20))
    Recap.Show(view.recap, recap)
    Recap.PlaceSwitches(view.recap, UI.PAGE_W - L.right, y, rowH)
    y = y - rowH - L.gap
    local floor = -(UI.PAGE_H - L.bottom)
    if recap then
        for _, part in ipairs({ view.status, view.startHelp, view.use }) do
            part:Hide()
        end
        D.ShowChart(view, false)
        D.ShowKills(view, false)
        view.editor:Hide()
        placeOff(false)
        Recap.Place(view.recap, L.left, y, UI.PAGE_W - L.left - L.right, y - floor)
        return
    end
    view.status:Show()
    local settings = editing and chart
    for _, part in ipairs({ view.weeks, view.perWeek, view.perWeekHelp, view.start, view.startOnHelp }) do
        part:SetShown(settings)
    end
    if settings then
        for _, part in ipairs({ view.weeks, view.perWeek, view.start }) do
            at(part, y, part.setX)
        end
        y = y - L.setRowH
    end
    at(view.status, y - L.statusPad / 2)
    at(view.use, y, L.useX)
    y = y - math.max(L.dropH, math.ceil(view.status:GetStringHeight() or 0) + L.statusPad)
    local pad = 2 * UI.SCROLL_BOX_PAD
    D.ShowChart(view, chart and not editing)
    D.ShowKills(view, pstate.sub == "kills")
    view.editor:SetShown(chart and editing)
    if not chart then
        y = D.PlaceCards(view, L.left, y)
        D.PlaceTable(view, L.left, y, floor)
        return
    end
    placeOff(false) -- shown again below while editing on Chart
    if editing then
        -- the edit table's rows scroll when they don't all fit above the Off nights row, which sits at the page's bottom
        at(view.editor, y)
        local room = y - L.axisH - floor
        -- the nights with no pulls under the box get the room left after a row of the table and a line of the box
        local sugH, shown = sugLayout(#(view.off.sug or {}), room - (view.editRowH + pad) - (textH() + pad) - 2 * L.gap)
        local sugBlock = sugH > 0 and (sugH + L.gap) or 0
        -- the edit table's rows first: the Off nights box takes what is left, a line of text at least
        local offH = offHeight(room - (editorH + pad) - L.gap - sugBlock)
        local boxH = math.max(view.editRowH + pad, math.min(editorH + pad, room - offH - L.gap - sugBlock))
        view.editor.box:SetSize(view.boxW, boxH)
        view.editor:SetHeight(L.axisH + boxH)
        local offY = y - L.axisH - boxH - L.gap
        placeOff(true, offY, offH)
        placeSuggest(view.off.boxX, offY - offH - L.gap, sugH, shown)
        return
    end
    local boxH = math.max(D.RowHeight(view) + pad, y - D.AxisHeight(view) - floor)
    D.PlaceChart(view, L.left, y, boxH)
end

-- Refresh ----------------------------------------------------------------------------------------------------------------

local function refresh()
    if not view then
        return
    end
    if pstate.editing and not Prog.CanEdit() then
        pstate.editing = false
    end
    local d = P.Compute()
    d.bars = pstate.show
    view.source = d.source
    D.Paint(view, d)
    local editorH = pstate.editing and paintEditor(d.rows, d.gp) or 0
    if pstate.editing then
        fillOffBox(d.eff)
    end
    -- the nights with no pulls: only while you edit a plan you can change
    view.off.sug = pstate.editing and canChange() and Prog.Suggestions(d.axis, d.plan and d.plan.notOff) or {}
    view.summaryText:SetText(D.SummaryLine(view.totals, Prog.AgainstMode()))
    if pstate.sub == "recap" then
        Recap.Paint(view.recap, d, { season = seasonLabel(season()), group = groupLabel(group()), team = teamLabel(team()) })
    end
    local status = P.StatusText(season(), team())
    if d.plan and not pstate.editing then
        status = status .. " " .. P.Summary(d.eff, group(), d.axis)
    end
    view.status:SetText(status)
    view.startHelp:SetShown(d.eff.startFrom ~= "season")
    local both = Prog:Own(season(), team()) ~= nil and Prog:Shared(season(), team()) ~= nil
    view.use:SetShown(both)
    for _, dd in ipairs({ view.season, view.group, view.scope, view.weeks, view.perWeek, view.start, view.use, view.show, view.against }) do
        dd.refresh()
    end
    layout(editorH)
    refreshButtons()
    -- the pop-out shows the same picks and plan
    local W = CRT.SeasonProgressWindow
    if W and W.Refresh then
        W.Refresh()
    end
end
P.Refresh = refresh

-- Saves every edit row as typed, while editing is still on (a box still being typed in included), then lets go of
-- the keyboard: before Done, Send to team, or another season, difficulty or team.
local function commitEdits()
    if not (pstate.editing and view and view.editor) then
        return
    end
    for _, er in ipairs(view.editor.rows) do
        if er:IsShown() then
            commitRow(er)
        end
    end
    commitOff()
    for _, er in ipairs(view.editor.rows) do
        for _, key in ipairs(BOX_ORDER) do
            if er[key]:HasFocus() then
                er[key]:ClearFocus()
            end
        end
    end
    if view.off.box.edit:HasFocus() then
        view.off.box.edit:ClearFocus()
    end
end
P.CommitEdits = commitEdits

local function stopEditing()
    commitEdits()
    pstate.editing = false
end

-- The bosses whose kill boxes are held (the date box marked: no date, or one that doesn't read) after the rows are
-- saved. With any, Done and Send to team print one chat line naming them and go no further. Returns whether any.
local function heldKills()
    commitEdits()
    local names = {}
    for _, er in ipairs(pstate.editing and view.editor.rows or {}) do
        if er:IsShown() and er.badDate then
            names[#names + 1] = er.name:GetText() or ""
        end
    end
    if #names > 0 then
        CRT:Print(TEXT.needDate:format(table.concat(names, ", ")))
        return true
    end
    local bad = pstate.editing and view.off.bad or {}
    if #bad > 0 then
        local lines = {}
        for _, b in ipairs(bad) do
            lines[#lines + 1] = b.line
        end
        CRT:Print(TEXT.needOff:format(table.concat(lines, ", ")))
        return true
    end
    return false
end

-- Building -----------------------------------------------------------------------------------------------------------------

local function buildHeader(f)
    view.season = UI.Dropdown(f, TEXT.season, {
        options = Stats.SeasonOptions, labelWidth = L.seasonLabelW, width = L.seasonW,
        get = season,
        set = function(key)
            stopEditing()
            shared.season, shared.boss = key, nil
            refresh()
        end,
    })
    view.season:SetPoint("TOPLEFT", L.seasonX, L.filterTop)
    view.group = UI.Dropdown(f, TEXT.difficulty, {
        options = Stats.GroupOptions, labelWidth = L.groupLabelW, width = L.groupW,
        get = group,
        set = function(key)
            commitEdits() -- the rows typed so far belong to the difficulty they were typed for
            shared.group = key
            refresh()
        end,
    })
    view.group:SetPoint("TOPLEFT", L.groupX, L.filterTop)
    view.scope = UI.Dropdown(f, TEXT.team, {
        options = teamOptions, labelWidth = L.scopeLabelW, width = L.scopeW,
        get = team,
        set = function(key)
            stopEditing()
            -- a team you don't have (a received plan's) stays a pick of this tab: the filter would read it as Before teams
            if Prog.KnownTeam(key) then
                pstate.planTeam = nil
                Stats:SetScope(key)
            else
                pstate.planTeam = key
            end
            refresh()
        end,
    })
    view.scope:SetPoint("TOPLEFT", L.scopeX, L.filterTop)
    view.edit = UI.PanelButton(f, TEXT.edit, L.buttonH, function()
        if pstate.editing then
            if heldKills() then
                return
            end
            stopEditing()
        elseif Prog.CanEdit() then
            Prog:EnsureOwn(season(), team())
            pstate.editing = true
            P.SelectSub("chart") -- the edit table is in the chart's place
        end
        refresh()
    end)
    view.send = UI.PanelButton(f, TEXT.send, L.buttonH, function()
        if heldKills() then
            return
        end
        Prog:Send(season(), team(), teamLabel(team()))
        refresh()
    end)
    view.pop = UI.PanelButton(f, TEXT.popOut, L.buttonH, function()
        local W = CRT.SeasonProgressWindow
        if W then
            W.Open()
        end
    end)
    view.pop:HookScript("OnEnter", function(self)
        showTip(self, { TEXT.popOut, TEXT.popTip })
    end)
    view.pop:HookScript("OnLeave", hideTip)
    -- a new text size: the rows that hold text take their new height and the bar text fits again
    if UI.OnFonts then
        UI:OnFonts(function()
            if view and view.page:IsVisible() then
                refresh()
            end
        end)
    end
end
local function buildSettings(f)
    view.weeks = UI.Slider(f, TEXT.weeks, {
        min = Prog.WEEKS_MIN, max = Prog.WEEKS_MAX, step = 1, labelWidth = L.labelW, width = L.weeksW,
        tipTitle = TEXT.weeks, tipText = TEXT.weeksTip,
        get = function()
            return view.eff and view.eff.weeks or Prog.WEEKS
        end,
        set = function(v)
            if view.eff and v ~= view.eff.weeks then
                Prog:SetField(season(), team(), "weeks", v)
            end
        end,
        enabledIf = canChange,
    })
    view.weeks.setX = L.left -- placed by layout, under the sub-tab row
    view.weeks:SetPoint("TOPLEFT", L.left, L.top)
    local nightOptions = {}
    for n = 1, Prog.PER_WEEK_MAX do
        nightOptions[n] = { key = n, label = tostring(n) }
    end
    view.perWeek = UI.Dropdown(f, TEXT.perWeek, {
        options = nightOptions, labelWidth = L.labelW, width = L.perWeekW,
        get = function()
            return view.eff and view.eff.perWeek or Prog.DefaultPerWeek()
        end,
        set = function(v)
            Prog:SetField(season(), team(), "perWeek", v)
        end,
        enabledIf = canChange,
    })
    local helpW = (UI.HELP_GAP or 4) + (UI.HELP_SIZE or 20)
    local x = L.left + view.weeks:GetWidth() + L.setGap
    view.perWeek.setX = x
    view.perWeek:SetPoint("TOPLEFT", x, L.top)
    view.perWeekHelp = UI.HelpRight(view.perWeek, TEXT.perWeek, TEXT.perWeekHelp)
    x = x + view.perWeek:GetWidth() + helpW + L.setGap
    -- the start shown is the night the plan starts on (a start night past its week's nights reads as its last)
    view.start = UI.Dropdown(f, TEXT.start, {
        labelWidth = L.labelW, width = L.startW, maxHeight = L.startMaxH,
        options = function()
            return view.eff and view.nights and P.StartOptions(view.eff, view.nights) or {}
        end,
        get = function()
            local gp = view.gp
            if not gp then
                return nil
            end
            local list = Prog.StartNights(view.nights, gp.startWeek)
            return startKey(gp.startWeek, math.max(1, math.min(gp.startNight or 1, #list)))
        end,
        set = function(key)
            local w, n = tostring(key):match("^(%d+):(%d+)$")
            if w then
                Prog:SetStart(season(), team(), group(), tonumber(w), tonumber(n))
            end
        end,
        enabledIf = canChange,
    })
    view.start.setX = x
    view.start:SetPoint("TOPLEFT", x, L.top)
    view.startOnHelp = UI.HelpRight(view.start, TEXT.start, TEXT.startHelp)
end

local function buildStatusRow(f)
    view.status = text(f, "CRTFontSmall", L.left, L.top, L.statusW)
    view.status:SetWordWrap(true) -- a team you don't have, or the summary, adds a second line
    view.startHelp = UI.HelpRight(view.status, TEXT.noStart, TEXT.noStartHelp)
    view.use = UI.Dropdown(f, TEXT.use, {
        options = { { key = "team", label = TEXT.useTeam }, { key = Prog.OWN, label = TEXT.useOwn } },
        labelWidth = L.useLabelW, width = L.useW,
        get = function()
            return Prog:Use(season(), team()) == Prog.OWN and Prog.OWN or "team"
        end,
        set = function(key)
            stopEditing()
            Prog:SetUse(season(), team(), key)
        end,
    })
end

-- The sub-tab row: Chart, First kills and Recap, the summary line and Show.
local SUB_TABS = { { key = "chart", label = TEXT.subTabs.chart }, { key = "kills", label = TEXT.subTabs.kills },
    { key = "recap", label = TEXT.subTabs.recap } }

-- Shows a sub-tab ("chart", "kills" or "recap"). Leaving Chart while editing saves the rows as typed first; editing
-- stays on, so Chart shows the edit table again.
function P.SelectSub(key)
    if key ~= "chart" and key ~= "kills" and key ~= "recap" then
        key = "chart"
    end
    if key ~= pstate.sub then
        commitEdits()
    end
    pstate.sub = key
    for k, b in pairs(view and view.subTabs or {}) do
        UI:SetTabSelected(b, k == key)
    end
end

local function buildSubTabs(f)
    view.subTabs = UI.TabStrip(f, SUB_TABS, L.left, L.top, function(key)
        P.SelectSub(key)
        refresh()
    end, { h = L.subH, font = "CRTFontSmall" })
    view.summaryText = text(f, "CRTFontSmall", 0, 0, 1)
    view.show = UI.Dropdown(f, TEXT.show, {
        options = { { key = "both", label = TEXT.showBoth }, { key = "plan", label = TEXT.showPlan }, { key = "actual", label = TEXT.showActual } },
        labelWidth = L.showLabelW, width = L.showW,
        get = function()
            return pstate.show
        end,
        set = function(key)
            pstate.show = key
            refresh()
        end,
    })
    -- Against plan, saved per player (Prog.AgainstMode): Prog:SetAgainstMode redraws the tab and the pop-out
    view.against = UI.Dropdown(f, TEXT.against, {
        options = { { key = Prog.AGAINST_PLAN, label = TEXT.againstWhole }, { key = Prog.AGAINST_BOSS, label = TEXT.againstBoss } },
        labelWidth = L.againstLabelW, width = L.againstW,
        get = Prog.AgainstMode,
        set = function(key)
            Prog:SetAgainstMode(key)
        end,
    })
    view.againstHelp = UI.HelpRight(view.against, TEXT.against, TEXT.againstHelp)
end

-- Builds the tab in f; picks is the Raid tab's state (season, group), shared so both tabs show the same season.
function P.Build(f, picks)
    shared = picks
    view = { page = f, rows = {} }
    P.view = view
    P.state = pstate
    buildHeader(f)
    buildSettings(f)
    buildStatusRow(f)
    buildSubTabs(f)
    -- the chart, the cards and the table, drawn by SeasonStats/ProgressionChart.lua into view (its host)
    D.Build(view, f, "CowfeeRaidToolsProgress", UI.PAGE_W - L.left - L.right)
    -- Colour by plan on Chart's sub-tab row (saved per player; the pop-out has it too)
    D.ColourCheck(view, f)
    view.editor = buildEditor(f)
    view.off = buildOffBox(f)
    -- the Recap's switches and cards (SeasonStats/ProgressionRecap.lua); a switch redraws the tab
    view.recap = Recap.Build(f, function()
        refresh()
    end)
    D.Wheel(view.editor.box.scroll, function()
        return view.editRowH or (textH() + L.editBoxPad + L.editRowPad)
    end)
    P.SelectSub(pstate.sub)
    view.refresh = refresh
    f:HookScript("OnShow", refresh)
    refresh()
end

-- a plan received or changed, a new pull, the schedule or the group changing: redraw while the tab shows, or the
-- pop-out alone while only it shows
local function redraw()
    if view and view.page:IsVisible() then
        refresh()
        return
    end
    local W = CRT.SeasonProgressWindow
    if W and W.Refresh then
        W.Refresh()
    end
end
Prog:OnChange(redraw)
Stats:OnChange(redraw)
if CRT.Late and CRT.Late.OnChange then
    CRT.Late:OnChange(redraw)
end
local events = CreateFrame("Frame")
for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
    events:RegisterEvent(e)
end
events:SetScript("OnEvent", redraw)
