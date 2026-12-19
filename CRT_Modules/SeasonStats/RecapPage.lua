local ADDON, CRT = ...

-- Season Stats > Your season: one character's season week by week (SeasonStats/RecapData.lua's View). A Character
-- dropdown (characters with a season recorded, you first), a Season dropdown (the seasons that character has) and the
-- tab's own Team pick (CRTDB.seasonStats.yourSeasonTeam, All by default; the Raid tab and Progression share
-- Stats:Scope instead, which this pick never follows or changes), with a (?) on the split, on the page's title row. All is the whole season; a team shows only what happened with it (RecapData.lua's Split:
-- its weeks, kills, raid drops and luck; keystones, dungeons and the Great Vault read "Not tied to a team: see All").
-- Export and Delete season at the right end of the tab row (SeasonStats/Export.lua; here P.ExportText, in the view shown,
-- and one character's season taken with R:TakeSeason, with Undo); four stat cards (UI.StatCard: item level now and since the first week with data, effort as counts, luck in raids, the best week); the
-- chart, drawn with textures: a line through the equipped item level at each week's reset, and for each week a bar from
-- where it started to where it ended, split by where the item levels came from (Drops in the heading colour, Vault in
-- the accent, Crafted in good, Upgrades in warn, Other muted), y axis labels, week labels and a legend under it; hover
-- a week for its numbers; then the week table in the shared scroll box (UI.ScrollBox), newest first, each row's tooltip
-- listing every new piece. With nothing recorded it says the season starts counting this week. Built the first time
-- the tab opens (SeasonStats/Page.lua); laid out for the page area (UI.PAGE_W x UI.PAGE_H). P.view keeps the parts for
-- the harness (CRT_Dev/Tests/run_season_recap.js). With two or more characters recorded, the Character dropdown has
-- All characters right after you: every character's season in one (SeasonStats/RecapAllPage.lua, shown instead of
-- body as view.all; Export writes its text, Delete season stays grey).

local R = CRT.SeasonRecap
local UI = CRT.UI
local P = {}
CRT.SeasonRecapPage = P

local L = {
    left = 8, filterTop = -2, charX = 190, charLabelW = 70, charW = 150, seasonX = 440, seasonLabelW = 50, seasonW = 190,
    scopeX = 690, scopeLabelW = 40, scopeW = 130, -- where the Raid tab has its Team filter
    emptyLine = 24, -- the empty state's second line, under its first
    cards = 4, cardsTop = -72, cardH = 54, cardGap = 10, cardPad = 10,
    chartTop = -134, chartH = 176, axisW = 46, padTop = 10, padBottom = 20, padRight = 8, minCols = 6, barMax = 22,
    point = 6, ticks = 3,
    legendTop = -316, swatch = 10, legendGap = 16,
    tableTop = -338, headH = 20, row = 20, icon = 14,
}

-- each source's colour, a theme key (CRT_Dev/StyleGuide.md)
local COLOR = { drop = "heading", vault = "accent", crafted = "good", upgrade = "warn", other = "muted" }

-- The week table's columns: key, x, w (the last takes the rest); each title is TEXT.columns[key].
local COLS = {
    { key = "week", x = 0, w = 44 },
    { key = "ends", x = 48, w = 66 },
    { key = "ilvl", x = 118, w = 96 },
    { key = "bosses", x = 218, w = 130 },
    { key = "keys", x = 352, w = 96 },
    { key = "drops", x = 452, w = 48 },
    { key = "gear", x = 504 },
}

-- Some keys below format two or more values (%s, %d) in a fixed order: a translation keeps that order (see Locale.lua).
local TEXT = CRT.Locale("SeasonStats.Recap", {
    character = "Character", season = "Season", team = "Team", before = "Before teams",
    empty = "Your season starts counting this week.",
    emptyOther = "Nothing recorded for this character yet.",
    emptyTeam = "Nothing recorded with %s for this character yet.",
    emptyPickAll = "Pick All in Team to see your whole season.", emptyPickAllTip = "Show All",
    teamHelp = "All shows your whole season. A team shows only what you did with that team: the weeks you raided with it, "
        .. "its boss kills, raid drops and luck, and the item levels those drops gave. Keystones, dungeons and the Great Vault "
        .. "aren't tied to a team, so they show under All. Kills and drops from before teams were recorded count as Before teams.",
    notTied = "Not tied to a team: see All", notTiedShort = "See All",
    effortTeamValue = "%d bosses, %d drops", effortTeamLabel = "Keys and vault: see All",
    nowTeam = "Item level, %s from this team's drops",
    nowTeamTip = "Your equipped item level at the end of week %d, the last week you raided with this team. Its drops added %s.",
    bestTeamTip = "This team's drops added %s in week %d.",
    columns = { week = "Week", ends = "Ends", ilvl = "Item level", bosses = "Bosses", keys = "Keys", drops = "Drops", gear = "New gear" },
    sources = { drop = "Drops", vault = "Vault", crafted = "Crafted", upgrade = "Upgrades", other = "Other" },
    diffs = { [17] = "L", [14] = "N", [15] = "H", [16] = "M" },
    diffNames = { [17] = "Raid Finder", [14] = "Normal", [15] = "Heroic", [16] = "Mythic" },
    now = "Item level now", nowSince = "Item level now, %s since week %d",
    nowTip = "Your equipped item level at the end of each week. It started at %s in week %d.",
    effort = "Effort", effortValue = "%d bosses, %d keys",
    effortLabel = "Effort: best key %s, vault %s",
    effortHelp = "Effort is what you did for your gear, as counts: raid bosses killed by difficulty, dungeons and keystones finished (with your best key), and Great Vault rewards claimed.",
    effortBosses = "Raid bosses: %d", effortDiff = "%s: %d", effortKeys = "Keystones: %d, best +%d", effortRuns = "Dungeons finished: %d",
    effortVault = "Great Vault rewards: %d", effortDrops = "Drops: %d",
    luck = "Luck in raids", luckValue = "%.1fx",
    luckHelp = "Luck compares your raid drops with what an average raider got from the same kills: the items Loot History saw your group get at each kill, shared over the group's size.\n\n"
        .. "1.0x is average. Above it you were luckier than your raid, below it less lucky.\n\n"
        .. "Only kills Loot History has records for count, so keep it recording in raids. Dungeons show drops a run, with no comparison.",
    luckTip = "Your drops: %d, from %d kills. An average raider in your group: %s.",
    luckNoKills = "No raid kills recorded this season yet.",
    luckDungeons = "Dungeon drops: %d from %d runs (%s a run).",
    luckNoRecords = "Loot History has no records of your group's drops at your kills, so there is nothing to compare with. Loot History records them in raids.",
    best = "Best week", bestValue = "+%s (week %d)", bestLabel = "Best week: %d drops", bestNone = "No week has gone up yet.",
    bestTip = "Week %d went from %s to %s.",
    weekTitle = "Week %d, ends %s", weekIlvl = "Item level: %s (%s)", weekIlvlOnly = "Item level: %s",
    weekSource = "%s: +%s", weekBosses = "Bosses: %s", weekKeys = "Keystones: %d, best +%d", weekRuns = "Dungeons finished: %d",
    weekDrops = "Drops: %d", weekVault = "Great Vault: %d", weekNoGear = "No new gear.", weekGear = "New gear",
    keysCell = "%d, best +%d", none = "-",
    piece = "%s %s (%d) %s", pieceFrom = "%s, %s", itemFallback = "Item %d",
    weekShort = "W%d",
    -- Export and Delete season (SeasonStats/Export.lua)
    exportTitle = "Export: %s, %s", exportChar = "Character: %s, Team: %s", exportWeek = "Week %d", exportAll = "All",
    exportColumns = { "Week", "Ends", "Item level", "Change", "Gear gained", "Bosses", "Keystones", "Best key", "Dungeons finished", "Drops", "Great Vault" },
    exportPiece = "%s %d (%s)", exportPieceSep = "; ",
    exportNow = "Item level now", exportSince = "Since week %d", exportTeamGain = "From this team's drops", exportBosses = "Raid bosses", exportDiff = "Raid bosses (%s)",
    exportKeys = "Keystones", exportBest = "Best key", exportRuns = "Dungeons finished", exportVault = "Great Vault rewards",
    exportDrops = "Drops", exportLuck = "Luck in raids", exportGot = "Your raid drops", exportKills = "Kills compared",
    exportExpected = "Drops an average raider got", exportBestWeek = "Best week",
    deleteAsk = "Delete %s for %s?",
    deleteDetail = "This removes that character's weeks for that season. Its other seasons and your other characters stay. Export first if you want a copy.",
    deleted = "Deleted %s for %s.",
    -- All characters (SeasonStats/RecapAllPage.lua)
    allChars = "All characters",
    emptyAllChars = "Nothing recorded for your characters yet.",
    emptyTeamAllChars = "Nothing recorded with %s for your characters yet.",
    deleteAllChars = "Pick one character to delete its season.",
})

local view -- the parts, once built
local state = {} -- char, season: the picks; the team is saved (scope)

-- Your season's own Team pick: "all" (the default), "team" (Before teams) or a team's scope (a team removed since
-- reads as Before teams, Stats.ScopeOf).
local function scope()
    local saved = CRT.db and CRT.db.seasonStats and CRT.db.seasonStats.yourSeasonTeam
    if saved == nil or saved == R.ALL or saved == R.BEFORE then
        return saved or R.ALL
    end
    local Stats = CRT.SeasonStats
    return Stats and Stats.ScopeOf and Stats.ScopeOf(saved) or saved
end

local function setScope(key)
    CRT.db.seasonStats.yourSeasonTeam = key
end

local function muted(s)
    return UI.ColorText(s, "muted")
end

local function text(parent, font, x, y, width)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "CRTFontSmall")
    fs:SetPoint("TOPLEFT", x, y)
    if width then
        fs:SetWidth(width)
        fs:SetWordWrap(false)
    end
    fs:SetJustifyH("LEFT")
    return fs
end

local function num(v)
    return string.format("%.1f", v or 0)
end

local function signed(v)
    v = v or 0
    return (v >= 0 and "+" or "") .. num(v)
end

local function showTip(owner, lines)
    UI.TooltipOwner(GameTooltip, owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(lines[1])
    for i = 2, #lines do
        GameTooltip:AddLine(lines[i], 1, 1, 1, true)
    end
    GameTooltip:Show()
end

local function hideTip()
    GameTooltip:Hide()
end

-- An item's icon (C_Item.GetItemInfoInstant's fifth value, no load needed) and name (C_Item.GetItemInfo, once cached;
-- else asked for and "Item <id>" meanwhile).
local function itemInfo(item)
    local id = tonumber(type(item) == "string" and item:match("^item:(%d+)") or nil) or 0
    local icon, name
    if C_Item and C_Item.GetItemInfoInstant then
        local ok, _, _, _, _, tex = pcall(C_Item.GetItemInfoInstant, id)
        icon = ok and not R.Secret(tex) and tex or nil
    end
    if C_Item and C_Item.GetItemInfo then
        local ok, n = pcall(C_Item.GetItemInfo, item)
        name = ok and not R.Secret(n) and type(n) == "string" and n or nil
    end
    if not name and C_Item and C_Item.RequestLoadItemDataByID then
        pcall(C_Item.RequestLoadItemDataByID, id)
    end
    return icon, name or TEXT.itemFallback:format(id)
end

local function iconMarkup(icon)
    return icon and ("|T" .. tostring(icon) .. ":" .. L.icon .. ":" .. L.icon .. "|t") or ""
end

local function sourceText(source)
    return UI.ColorText(TEXT.sources[source] or TEXT.sources.other, COLOR[source] or COLOR.other)
end

-- Tooltips ------------------------------------------------------------------------------------------------------------

-- A week's lines: its item level, what each source added, bosses, keys, drops, the vault and (withItems) every piece.
local function weekLines(row, withItems)
    local lines = { TEXT.weekTitle:format(row.n, date("%Y-%m-%d", row.reset)) }
    if row.ilvl and row.gain then
        lines[#lines + 1] = TEXT.weekIlvl:format(num(row.ilvl), signed(row.gain))
    elseif row.ilvl then
        lines[#lines + 1] = TEXT.weekIlvlOnly:format(num(row.ilvl))
    end
    for _, seg in ipairs(R.BarSegments(row)) do
        lines[#lines + 1] = TEXT.weekSource:format(sourceText(seg.source), num(seg.to - seg.from))
    end
    if row.bosses > 0 then
        lines[#lines + 1] = TEXT.weekBosses:format(R.KillsText(row.kills, TEXT.diffs))
    end
    if row.keys > 0 then
        lines[#lines + 1] = TEXT.weekKeys:format(row.keys, row.best)
    end
    if row.runs > row.keys then
        lines[#lines + 1] = TEXT.weekRuns:format(row.runs)
    end
    lines[#lines + 1] = TEXT.weekDrops:format(row.drops)
    if row.vault > 0 then
        lines[#lines + 1] = TEXT.weekVault:format(row.vault)
    end
    if row.split then
        lines[#lines + 1] = muted(TEXT.notTied) -- keystones, dungeons and the vault
    end
    if withItems then
        if #row.items == 0 then
            lines[#lines + 1] = TEXT.weekNoGear
        else
            lines[#lines + 1] = UI.HeadingText(TEXT.weekGear)
            for _, item in ipairs(row.items) do
                local icon, name = itemInfo(item.item)
                local source = sourceText(item.source)
                if type(item.from) == "string" and item.from ~= "" then
                    source = TEXT.pieceFrom:format(source, item.from)
                end
                lines[#lines + 1] = TEXT.piece:format(iconMarkup(icon), name, math.floor((item.ilvl or 0) + 0.5), source)
            end
        end
    end
    return lines
end
P.WeekLines = weekLines

-- Cards ---------------------------------------------------------------------------------------------------------------

-- One of the four cards: the shared stat card (UI.StatCard, CRT_Core/UI/Controls.lua), placed in its row.
local function makeCard(f, i, label, help)
    local w = (UI.PAGE_W - 2 * L.left - (L.cards - 1) * L.cardGap) / L.cards
    local card = UI.StatCard(f, label, w, L.cardH, help, L.cardPad)
    card:SetPoint("TOPLEFT", L.left + (i - 1) * (w + L.cardGap), L.cardsTop)
    return card
end

local function effortTip(e, split)
    local lines = { TEXT.effort, TEXT.effortBosses:format(e.bosses) }
    for _, d in ipairs(R.DIFFS) do
        if (e.kills[d] or 0) > 0 then
            lines[#lines + 1] = TEXT.effortDiff:format(TEXT.diffNames[d], e.kills[d])
        end
    end
    if split then
        lines[#lines + 1] = TEXT.effortDrops:format(e.drops)
        lines[#lines + 1] = muted(TEXT.notTied)
        return lines
    end
    lines[#lines + 1] = TEXT.effortKeys:format(e.keys, e.best)
    lines[#lines + 1] = TEXT.effortRuns:format(e.runs)
    lines[#lines + 1] = TEXT.effortVault:format(e.vault)
    lines[#lines + 1] = TEXT.effortDrops:format(e.drops)
    return lines
end

local function refreshCards(v)
    local c = view.cards
    local first = v.weeks[1]
    local start = first.week.ilvlStart or first.ilvl
    local last = v.weeks[#v.weeks]
    c.now.value:SetText(v.now and num(v.now) or TEXT.none)
    if v.split then
        c.now.label:SetText(TEXT.nowTeam:format(UI.GoodText(signed(v.since))))
        c.now.tip = { TEXT.now, TEXT.nowTeamTip:format(last.n, signed(v.since)) }
    else
        c.now.label:SetText(v.since and TEXT.nowSince:format(UI.GoodText(signed(v.since)), first.n) or TEXT.now)
        c.now.tip = start and { TEXT.now, TEXT.nowTip:format(num(start), first.n) } or nil
    end
    local e = v.effort
    if v.split then
        c.effort.value:SetText(TEXT.effortTeamValue:format(e.bosses, e.drops))
        c.effort.label:SetText(muted(TEXT.effortTeamLabel))
    else
        c.effort.value:SetText(TEXT.effortValue:format(e.bosses, e.keys))
        c.effort.label:SetText(TEXT.effortLabel:format(e.best > 0 and ("+" .. e.best) or TEXT.none, e.vault > 0 and tostring(e.vault) or TEXT.none))
    end
    c.effort.tip = effortTip(e, v.split)
    local luck = v.luck
    if luck.value then
        c.luck.value:SetText(TEXT.luckValue:format(luck.value))
        c.luck.tip = { TEXT.luck, TEXT.luckTip:format(luck.got, luck.kills, num(luck.expected)) }
    else
        c.luck.value:SetText(TEXT.none)
        c.luck.tip = { TEXT.luck, luck.all == 0 and TEXT.luckNoKills or TEXT.luckNoRecords }
    end
    -- dungeons: drops a run, with no comparison; none in a team's view
    if v.split then
        c.luck.tip[#c.luck.tip + 1] = muted(TEXT.notTied)
    elseif e.runs > 0 then
        c.luck.tip[#c.luck.tip + 1] = TEXT.luckDungeons:format(e.dungeonDrops, e.runs, num(e.dungeonDrops / e.runs))
    end
    local b = v.best
    if b and v.split then
        c.best.value:SetText(TEXT.bestValue:format(num(b.teamGain), b.n))
        c.best.label:SetText(TEXT.bestLabel:format(b.drops))
        c.best.tip = { TEXT.best, TEXT.bestTeamTip:format(signed(b.teamGain), b.n) }
    elseif b then
        c.best.value:SetText(TEXT.bestValue:format(num(b.gain), b.n))
        c.best.label:SetText(TEXT.bestLabel:format(b.drops))
        c.best.tip = { TEXT.best, TEXT.bestTip:format(b.n, num(b.base), num(b.ilvl)) }
    else
        c.best.value:SetText(TEXT.none)
        c.best.label:SetText(TEXT.best)
        c.best.tip = { TEXT.best, TEXT.bestNone }
    end
end

-- The chart -----------------------------------------------------------------------------------------------------------

local function chartSize()
    local w = UI.PAGE_W - 2 * L.left
    return w, w - L.axisW - L.padRight, L.chartH - L.padTop - L.padBottom
end

local function pooled(list, i, make)
    list[i] = list[i] or make()
    list[i]:Show()
    return list[i]
end

local function hideFrom(list, n)
    for i = n + 1, #list do
        list[i]:Hide()
    end
end

local function buildChart(f)
    local w = chartSize()
    local chart = CreateFrame("Frame", nil, f, "BackdropTemplate")
    chart:SetPoint("TOPLEFT", L.left, L.chartTop)
    chart:SetSize(w, L.chartH)
    chart:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    UI.Tint(chart, "SetBackdropColor", "background", 0.6)
    UI.Tint(chart, "SetBackdropBorderColor", "border")
    chart.grid, chart.yLabels, chart.xLabels, chart.points, chart.lines, chart.segs, chart.hits = {}, {}, {}, {}, {}, {}, {}
    return chart
end

local function weekHit(chart, i)
    local hit = CreateFrame("Frame", nil, chart)
    hit:EnableMouse(true)
    hit:SetScript("OnEnter", function(self)
        if self.row then
            showTip(self, weekLines(self.row, false))
        end
    end)
    hit:SetScript("OnLeave", hideTip)
    return hit
end

-- The item level range the chart shows: the weeks' readings with a little room, at least minSpan high.
local function range(weeks)
    local lo, hi
    for _, row in ipairs(weeks) do
        for _, v in ipairs({ row.ilvl, row.base }) do
            if v then
                lo, hi = math.min(lo or v, v), math.max(hi or v, v)
            end
        end
    end
    if not lo then
        return 0, 10
    end
    lo, hi = math.floor(lo) - 1, math.ceil(hi) + 1
    if hi - lo < 10 then
        local mid = (hi + lo) / 2
        lo, hi = math.floor(mid - 5), math.floor(mid - 5) + 10
    end
    return lo, hi
end

local function drawChart(v)
    local chart = view.chart
    local _, plotW, plotH = chartSize()
    local weeks = v.weeks
    -- the axis starts at the first week with data (an earlier week isn't drawn), at least minCols weeks wide
    local first = weeks[1].n
    local cols = math.max(weeks[#weeks].n - first + 1, L.minCols)
    local colW = plotW / cols
    local lo, hi = range(weeks)
    local function x(n)
        return L.axisW + (n - first + 0.5) * colW
    end
    local function y(val)
        return -L.padTop - (hi - val) / (hi - lo) * plotH
    end
    chart.lo, chart.hi, chart.colW = lo, hi, colW
    -- y axis: labels and faint lines
    for i = 1, L.ticks do
        local val = lo + (hi - lo) * (i - 1) / (L.ticks - 1)
        local label = pooled(chart.yLabels, i, function()
            local fs = text(chart, "CRTFontSmall", 4, 0, L.axisW - 8)
            fs:SetJustifyH("RIGHT")
            return fs
        end)
        label:SetPoint("TOPLEFT", 4, y(val) + 6)
        label:SetText(tostring(math.floor(val + 0.5)))
        local line = pooled(chart.grid, i, function()
            local t = chart:CreateTexture(nil, "BACKGROUND")
            UI.Tint(t, "SetColorTexture", "border", 0.5)
            return t
        end)
        line:SetPoint("TOPLEFT", L.axisW, y(val))
        line:SetSize(plotW, 1)
    end
    -- the bars, each week's segments bottom to top
    local barW = math.min(colW * 0.5, L.barMax)
    local s = 0
    for _, row in ipairs(weeks) do
        for _, seg in ipairs(R.BarSegments(row)) do
            s = s + 1
            local t = pooled(chart.segs, s, function()
                return chart:CreateTexture(nil, "BORDER")
            end)
            UI.Tint(t, "SetColorTexture", COLOR[seg.source], 0.85)
            t.source = seg.source
            t:SetPoint("TOPLEFT", x(row.n) - barW / 2, y(seg.to))
            t:SetSize(barW, math.max(1, (seg.to - seg.from) / (hi - lo) * plotH))
        end
    end
    hideFrom(chart.segs, s)
    -- the line through each week's reading, and a point on each
    local p, l, prev = 0, 0, nil
    for _, row in ipairs(weeks) do
        if row.ilvl then
            p = p + 1
            local dot = pooled(chart.points, p, function()
                local t = chart:CreateTexture(nil, "OVERLAY")
                UI.Tint(t, "SetColorTexture", "text")
                return t
            end)
            dot:SetSize(L.point, L.point)
            dot:SetPoint("TOPLEFT", x(row.n) - L.point / 2, y(row.ilvl) + L.point / 2)
            if prev then
                l = l + 1
                local line = pooled(chart.lines, l, function()
                    local ln = chart:CreateLine(nil, "ARTWORK")
                    ln:SetThickness(2)
                    UI.Tint(ln, "SetColorTexture", "text")
                    return ln
                end)
                line:SetStartPoint("TOPLEFT", chart, x(prev.n), y(prev.ilvl))
                line:SetEndPoint("TOPLEFT", chart, x(row.n), y(row.ilvl))
            end
            prev = row
        end
    end
    hideFrom(chart.points, p)
    hideFrom(chart.lines, l)
    -- week labels under the plot (every step-th when the columns are narrow) and a hover area per week
    local step = math.max(1, math.ceil(26 / colW))
    local xl = 0
    for i = 1, cols do
        local n = first + i - 1
        if i == 1 or i % step == 0 then
            xl = xl + 1
            local label = pooled(chart.xLabels, xl, function()
                local fs = text(chart, "CRTFontSmall", 0, 0, 30)
                fs:SetJustifyH("CENTER")
                return fs
            end)
            label:SetPoint("TOPLEFT", x(n) - 15, -(L.chartH - L.padBottom) - 3)
            label:SetText(TEXT.weekShort:format(n))
        end
    end
    hideFrom(chart.xLabels, xl)
    for i, row in ipairs(weeks) do
        local hit = pooled(chart.hits, i, function()
            return weekHit(chart, i)
        end)
        hit.row = row
        hit:SetPoint("TOPLEFT", x(row.n) - colW / 2, -L.padTop)
        hit:SetSize(colW, plotH)
    end
    hideFrom(chart.hits, #weeks)
end

local function buildLegend(f)
    local legend, x = {}, L.left + L.axisW
    for _, src in ipairs(R.SOURCES) do
        local sw = f:CreateTexture(nil, "ARTWORK")
        sw:SetPoint("TOPLEFT", x, L.legendTop - 2)
        sw:SetSize(L.swatch, L.swatch)
        UI.Tint(sw, "SetColorTexture", COLOR[src], 0.85)
        local label = text(f, "CRTFontSmall", x + L.swatch + 4, L.legendTop)
        label:SetText(TEXT.sources[src])
        legend[src] = { swatch = sw, label = label }
        x = x + L.swatch + 4 + math.ceil(label:GetStringWidth() or 0) + L.legendGap
    end
    return legend
end

-- The week table ----------------------------------------------------------------------------------------------------

local function gearCell(items)
    local parts = {}
    for _, item in ipairs(items) do
        local icon = itemInfo(item.item)
        parts[#parts + 1] = iconMarkup(icon) .. UI.ColorText(tostring(math.floor((item.ilvl or 0) + 0.5)), COLOR[item.source] or COLOR.other)
    end
    return #parts > 0 and table.concat(parts, " ") or TEXT.none
end

-- A row's height: L.row, or its text's height and a little room when the font is larger.
local function rowHeight(row)
    local h = row and row.week and row.week:GetStringHeight() or 0
    return math.max(L.row, math.ceil((tonumber(h) or 0) + 8))
end

-- Places the rows one under the other, each as high as its text needs; the scroll child follows.
local function layoutRows()
    local t = view and view.table
    if not t then
        return
    end
    local y = 0
    for _, row in ipairs(t.rows) do
        local h = rowHeight(row)
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetSize(t.innerW, h - 2)
        if row.data then
            y = y + h
        end
    end
    t.child:SetHeight(math.max(1, y))
end
P.LayoutRows = layoutRows

local function buildRow(parent, i, innerW)
    local row = CreateFrame("Frame", nil, parent)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * L.row)
    row:SetSize(innerW, L.row - 2)
    local hl = row:CreateTexture(nil, "BACKGROUND")
    hl:SetAllPoints()
    UI.Tint(hl, "SetColorTexture", "surface", 0.5)
    hl:SetShown(i % 2 == 0)
    for _, col in ipairs(COLS) do
        row[col.key] = text(row, "CRTFontSmall", col.x, -3, (col.w or (innerW - col.x)) - 4)
    end
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
        if self.data then
            showTip(self, weekLines(self.data, true))
        end
    end)
    row:SetScript("OnLeave", hideTip)
    return row
end

local function refreshTable(v)
    local t = view.table
    local n = #v.weeks
    for i = 1, n do
        local r = v.weeks[n - i + 1] -- newest first
        t.rows[i] = t.rows[i] or buildRow(t.child, i, t.innerW)
        local row = t.rows[i]
        row.data = r
        row.week:SetText(tostring(r.n))
        row.ends:SetText(date("%m-%d", r.reset))
        row.ilvl:SetText(r.ilvl and (num(r.ilvl) .. (r.gain and r.gain ~= 0 and (" (" .. signed(r.gain) .. ")") or "")) or TEXT.none)
        row.bosses:SetText(r.bosses > 0 and R.KillsText(r.kills, TEXT.diffs) or TEXT.none)
        if r.split then
            row.keys:SetText(muted(TEXT.notTiedShort))
        else
            row.keys:SetText(r.keys > 0 and TEXT.keysCell:format(r.keys, r.best) or TEXT.none)
        end
        row.drops:SetText(tostring(r.drops))
        row.gear:SetText(gearCell(r.items))
        row:Show()
    end
    for i = n + 1, #t.rows do
        t.rows[i].data = nil
        t.rows[i]:Hide()
    end
    layoutRows()
end

local function buildTable(f)
    local w = UI.PAGE_W - 2 * L.left
    local head = {}
    for _, col in ipairs(COLS) do
        local fs = text(f, "CRTFontSmall", L.left + 6 + col.x, L.tableTop - 4, col.w and (col.w - 4) or nil)
        fs:SetText(UI.HeadingText(TEXT.columns[col.key]))
        head[col.key] = fs
    end
    local box = UI.ScrollBox(f, "CowfeeRaidToolsRecapWeeks", w)
    box:SetPoint("TOPLEFT", L.left, L.tableTop - L.headH)
    box:SetSize(w, UI.PAGE_H + L.tableTop - L.headH - 8)
    local child = CreateFrame("Frame", nil, box.scroll)
    child:SetSize(box.innerW, 1)
    box.scroll:SetScrollChild(child)
    return { box = box, child = child, innerW = box.innerW, rows = {}, head = head }
end

-- The tab ---------------------------------------------------------------------------------------------------------------

-- The characters with data, you first; with two or more, All characters right after you (SeasonStats/RecapAllPage.lua).
local function charOptions()
    local out = {}
    for _, key in ipairs(R:Characters()) do
        out[#out + 1] = { key = key, label = CRT.ShortName and CRT.ShortName(key) or key }
    end
    local me = R.Me()
    if #out == 0 and me then
        out[1] = { key = me, label = CRT.ShortName and CRT.ShortName(me) or me }
    end
    if #out >= 2 and CRT.SeasonRecapAllPage then
        table.insert(out, 2, { key = R.ALL_CHARS, label = TEXT.allChars })
    end
    return out
end

-- a season's name (SeasonStats/Data.lua's, shared with the Raid tab)
local function seasonLabel(key)
    return CRT.SeasonStats.SeasonName(key)
end

local function seasonOptions()
    local out = {}
    for _, key in ipairs(R:SeasonsOf(state.char)) do
        out[#out + 1] = { key = key, label = seasonLabel(key) }
    end
    if #out == 0 and R.SeasonKey() then
        out[1] = { key = R.SeasonKey(), label = seasonLabel(R.SeasonKey()) }
    end
    return out
end

-- Before teams' name (TeamList.lua's).
local function beforeName()
    local Team = CRT.Team
    return Team and Team.LIST_TEXT and Team.LIST_TEXT.before or TEXT.before
end

-- The Team dropdown: the Raid tab's list (Stats.ScopeOptions: All, Before teams while it has pulls, each team with
-- pulls), each listed team this character raided with in the season shown, and this tab's pick.
local function teamOptions()
    local Stats = CRT.SeasonStats
    local out = Stats and Stats.ScopeOptions and Stats.ScopeOptions() or { { key = R.ALL, label = TEXT.exportAll } }
    local seen = {}
    for _, o in ipairs(out) do
        seen[o.key] = true
    end
    for _, name in ipairs(R:TeamsOf(state.char, state.season)) do
        local key = Stats and Stats.ScopeOf and Stats.ScopeOf(name) or name
        if not seen[key] and key ~= R.BEFORE then
            seen[key] = true
            out[#out + 1] = { key = key, label = name }
        end
    end
    -- Before teams while this character has weeks from before teams, and this tab's pick even with none
    if not seen[R.BEFORE] and R:View(state.char, state.season, R.BEFORE) then
        seen[R.BEFORE] = true
        out[#out + 1] = { key = R.BEFORE, label = beforeName() }
    end
    local picked = scope()
    if not seen[picked] then
        out[#out + 1] = { key = picked, label = picked == R.BEFORE and beforeName() or picked }
    end
    return out
end

-- A Team pick as it reads in the dropdown ("All", "Before teams", a team's name).
local function teamLabel(key)
    for _, o in ipairs(teamOptions()) do
        if o.key == key then
            return o.label
        end
    end
    if key == R.BEFORE then
        return beforeName()
    end
    return tostring(key)
end
P.TeamLabel = teamLabel

-- The picks still valid: a character with data (you by default), one of its seasons (the current one by default).
local function settle()
    local chars = charOptions()
    local found = false
    for _, o in ipairs(chars) do
        found = found or o.key == state.char
    end
    if not found then
        state.char = chars[1] and chars[1].key or nil
    end
    local seasons = seasonOptions()
    found = false
    for _, o in ipairs(seasons) do
        found = found or o.key == state.season
    end
    if not found then
        state.season = seasons[1] and seasons[1].key or nil
    end
end

-- Export and Delete season ----------------------------------------------------------------------------------------------

-- A Character pick as it reads: a name without its realm, or All characters.
local function shortName(key)
    if key == R.ALL_CHARS then
        return TEXT.allChars
    end
    return CRT.ShortName and CRT.ShortName(key) or key
end

-- A week's new gear as "Name 610 (Drops, Boss); ...", plain.
local function gearText(items)
    local parts = {}
    for _, item in ipairs(items) do
        local _, name = itemInfo(item.item)
        local source = TEXT.sources[item.source] or TEXT.sources.other
        if type(item.from) == "string" and item.from ~= "" then
            source = TEXT.pieceFrom:format(source, item.from)
        end
        parts[#parts + 1] = TEXT.exportPiece:format(name, math.floor((item.ilvl or 0) + 0.5), source)
    end
    return #parts > 0 and table.concat(parts, TEXT.exportPieceSep) or TEXT.none
end

-- The effort and luck summary under the weeks, as { label, value } pairs.
local function summary(v)
    local e, luck, b = v.effort, v.luck, v.best
    local out = { { TEXT.exportNow, v.now and num(v.now) or TEXT.none }, { v.split and TEXT.exportTeamGain or TEXT.exportSince:format(v.weeks[1].n), v.since and signed(v.since) or TEXT.none },
        { TEXT.exportBosses, e.bosses } }
    for _, d in ipairs(R.DIFFS) do
        if (e.kills[d] or 0) > 0 then
            out[#out + 1] = { TEXT.exportDiff:format(TEXT.diffNames[d]), e.kills[d] }
        end
    end
    local keys, best, runs, vault = e.keys, e.best > 0 and ("+" .. e.best) or TEXT.none, e.runs, e.vault
    if v.split then
        keys, best, runs, vault = TEXT.notTied, TEXT.notTied, TEXT.notTied, TEXT.notTied
    end
    for _, pair in ipairs({ { TEXT.exportKeys, keys }, { TEXT.exportBest, best },
        { TEXT.exportRuns, runs }, { TEXT.exportVault, vault }, { TEXT.exportDrops, e.drops },
        { TEXT.exportLuck, luck.value and TEXT.luckValue:format(luck.value) or TEXT.none }, { TEXT.exportGot, luck.got },
        { TEXT.exportKills, luck.kills }, { TEXT.exportExpected, num(luck.expected) },
        { TEXT.exportBestWeek, b and TEXT.bestValue:format(num(v.split and b.teamGain or b.gain), b.n) or TEXT.none } }) do
        out[#out + 1] = pair
    end
    return out
end

-- One character's season as plain text in a Team scope (by default this tab's pick): a line per week, oldest
-- first, then the summary; the character without its realm and the team in the heading. In a team's view, keystones,
-- dungeons and the Great Vault read "Not tied to a team: see All". Nothing but the heading and "No data recorded."
-- with no weeks.
function P.ExportText(key, seasonKey, teamScope)
    local E = CRT.SeasonExport
    teamScope = teamScope or scope()
    if key == R.ALL_CHARS and CRT.SeasonRecapAllPage then
        return CRT.SeasonRecapAllPage.ExportText(seasonKey, teamScope, teamScope == R.ALL and TEXT.exportAll or teamLabel(teamScope))
    end
    local v = R:View(key, seasonKey, teamScope)
    local body = {}
    if v then
        body[1] = E.Line(TEXT.exportColumns)
        for _, row in ipairs(v.weeks) do
            local keys, best, runs, vault = row.keys, row.best > 0 and ("+" .. row.best) or TEXT.none, row.runs, row.vault
            if v.split then
                keys, best, runs, vault = TEXT.notTiedShort, TEXT.notTiedShort, TEXT.notTiedShort, TEXT.notTiedShort
            end
            body[#body + 1] = E.Line({ TEXT.exportWeek:format(row.n), date("%Y-%m-%d", row.reset), row.ilvl and num(row.ilvl) or TEXT.none,
                row.gain and signed(row.gain) or TEXT.none, gearText(row.items), row.bosses > 0 and R.KillsText(row.kills, TEXT.diffs) or TEXT.none,
                keys, best, runs, row.drops, vault })
        end
        body[#body + 1] = ""
        for _, pair in ipairs(summary(v)) do
            body[#body + 1] = E.Line(pair)
        end
    end
    local team = teamScope == R.ALL and TEXT.exportAll or teamLabel(teamScope)
    return E.Text({ tostring(seasonLabel(seasonKey) or ""), TEXT.exportChar:format(tostring(shortName(key) or ""), tostring(team)) }, body)
end

-- Delete season: only a season that is over, with weeks (the rule both tabs share, SeasonExport.CanDelete). The
-- season your weeks are recorded under is CRT's default, so it is never over. All characters: one character at a time.
local function canDelete()
    if state.char == R.ALL_CHARS then
        return false, TEXT.deleteAllChars
    end
    return CRT.SeasonExport.CanDelete(state.season, R:HasSeason(state.char, state.season))
end

local function deleteSeason(owner)
    local char, season = state.char, state.season
    local name, who = tostring(seasonLabel(season)), tostring(shortName(char))
    CRT.SeasonExport.Delete({
        owner = owner,
        text = TEXT.deleteAsk:format(name, who),
        detail = TEXT.deleteDetail,
        done = TEXT.deleted:format(name, who),
        take = function()
            return R:TakeSeason(char, season)
        end,
        -- back on the character and season put back
        restore = function(rec)
            state.char, state.season = char, season
            R:RestoreSeason(char, season, rec)
        end,
    })
end

local function refresh()
    if not view then
        return
    end
    settle()
    local teamScope = scope()
    local v = R:View(state.char, state.season, teamScope)
    view.data = v
    local has = v ~= nil
    local allChars = state.char == R.ALL_CHARS
    view.body:SetShown(has and not allChars)
    if view.all then
        view.all.body:SetShown(has and allChars)
    end
    view.empty:SetShown(not has)
    local others = not has and teamScope ~= R.ALL and R:View(state.char, state.season) ~= nil
    view.emptyAll:SetShown(others)
    if others then
        -- recorded, but nothing with this team: a link to All, where it is
        view.empty:SetText((allChars and TEXT.emptyTeamAllChars or TEXT.emptyTeam):format(teamLabel(teamScope)))
        view.emptyAll.label:SetText(muted(TEXT.emptyPickAll))
        view.emptyAll:Fit()
        view.emptyAll.refresh()
    elseif allChars then
        view.empty:SetText(TEXT.emptyAllChars)
    else
        view.empty:SetText((state.char == nil or state.char == R.Me()) and TEXT.empty or TEXT.emptyOther)
    end
    if has and allChars then
        CRT.SeasonRecapAllPage.Refresh(view.all, v)
    elseif has then
        refreshCards(v)
        drawChart(v)
        refreshTable(v)
    end
    view.char.refresh()
    view.season.refresh()
    view.scope.refresh()
    if view.actions then
        view.actions.refresh()
    end
end
P.Refresh = refresh

-- What SeasonStats/RecapAllPage.lua (All characters, loaded after this file) shares with this tab.
P.TEXT, P.L = TEXT, L
P.H = { text = text, num = num, signed = signed, muted = muted, showTip = showTip, hideTip = hideTip, makeCard = makeCard,
    effortTip = effortTip, chartSize = chartSize, range = range, pooled = pooled, hideFrom = hideFrom, buildChart = buildChart,
    shortName = shortName }

function P.Build(f)
    view = { page = f }
    P.view = view
    view.char = UI.Dropdown(f, TEXT.character, {
        options = charOptions, labelWidth = L.charLabelW, width = L.charW,
        get = function()
            return state.char
        end,
        set = function(key)
            state.char, state.season = key, nil
            refresh()
        end,
    })
    view.char:SetPoint("TOPLEFT", L.charX, L.filterTop)
    view.season = UI.Dropdown(f, TEXT.season, {
        options = seasonOptions, labelWidth = L.seasonLabelW, width = L.seasonW,
        get = function()
            return state.season
        end,
        set = function(key)
            state.season = key
            refresh()
        end,
    })
    view.season:SetPoint("TOPLEFT", L.seasonX, L.filterTop)
    -- this tab's own Team pick (the Raid tab and Progression share another)
    view.scope = UI.Dropdown(f, TEXT.team, {
        options = teamOptions, labelWidth = L.scopeLabelW, width = L.scopeW,
        get = scope,
        set = function(key)
            setScope(key)
            refresh()
        end,
    })
    view.scope:SetPoint("TOPLEFT", L.scopeX, L.filterTop)
    view.scopeHelp = UI.HelpRight(view.scope, TEXT.team, TEXT.teamHelp)
    -- Export and Delete season at the right end of the tab row, where the Raid tab has them (SeasonStats/Export.lua,
    -- loaded before this file; the row from Page.lua's Stats.TabRow)
    if CRT.SeasonExport then
        view.actions = CRT.SeasonExport.Actions(f, {
            row = function()
                return CRT.SeasonStats.TabRow()
            end,
            onExport = function()
                CRT.SeasonExport.Open(TEXT.exportTitle:format(tostring(seasonLabel(state.season) or ""), tostring(shortName(state.char) or "")),
                    P.ExportText(state.char, state.season, scope()))
            end,
            onDelete = deleteSeason,
            canDelete = canDelete,
        })
    end
    -- everything that needs a recorded week, in one frame over the page so the empty state hides it at once
    local body = CreateFrame("Frame", nil, f)
    body:SetPoint("TOPLEFT", 0, 0)
    body:SetSize(UI.PAGE_W, UI.PAGE_H)
    view.body = body
    view.cards = {
        now = makeCard(body, 1, TEXT.now),
        effort = makeCard(body, 2, TEXT.effort, TEXT.effortHelp),
        luck = makeCard(body, 3, TEXT.luck, TEXT.luckHelp),
        best = makeCard(body, 4, TEXT.best),
    }
    view.chart = buildChart(body)
    view.legend = buildLegend(body)
    view.table = buildTable(body)
    -- All characters: its own cards, chart and character table, shown instead of body
    if CRT.SeasonRecapAllPage then
        view.all = CRT.SeasonRecapAllPage.Build(f)
        view.all.body:Hide()
    end
    view.empty = text(f, "CRTFontNormal", L.left, L.cardsTop, UI.PAGE_W - 2 * L.left)
    view.empty:SetText(TEXT.empty)
    -- under it, while a team has nothing but All has: the shared link line (UI.LinkButton) to All
    view.emptyAll = UI.LinkButton(f, TEXT.emptyPickAll, {
        tipTitle = TEXT.emptyPickAllTip,
        onClick = function()
            setScope(R.ALL)
            refresh()
        end,
    })
    view.emptyAll:SetPoint("TOPLEFT", L.left, L.cardsTop - L.emptyLine)
    view.emptyAll:Hide()
    view.refresh = refresh
    f:HookScript("OnShow", refresh)
    refresh()
end

-- a new text size: the week table's rows take their new height
if UI.OnFonts then
    UI:OnFonts(function()
        if view then
            layoutRows()
        end
    end)
end

-- a new reading, kill or piece: redraw while the tab shows
R:OnChange(function()
    if view and view.page:IsVisible() then
        refresh()
    end
end)
