local ADDON, CRT = ...

-- Season Stats > Your season with the Character pick All characters: every character with data in the season, in
-- the tab's Team pick (SeasonStats/RecapData.lua's R:ViewAll). Loaded after RecapPage.lua, which builds it into the
-- tab (A.Build, shown instead of the one-character body) and lends its helpers (P.H), layout (P.L) and wording (P.TEXT).
-- Item level never sums, so it shows per character:
--   four cards (UI.StatCard): the highest item level now and whose (each character's gain since its first week in its tooltip);
--     effort over N characters (summed bosses and dungeons, the best key); luck in raids (every character's drops
--     against its own kills); the best week and whose
--   the chart: one item level line per character through its weeks, in its class colour (C_ClassColor, else
--     RAID_CLASS_COLORS; a theme colour from FALLBACK for a character whose class isn't saved yet), with a legend of
--     each character's item level now under it. Hovering a line (within L.lineHit of it), a point, a legend entry or
--     a table row brings that character's line forward and dims the rest; a point's tooltip is that character's week
--     (P.WeekLines)
--   the character table in the shared scroll box (UI.ScrollBox): each character's item level, since its first week (a
--     team's: what its drops added), raid kills, raid drops, dungeons, best key and vault, then an All characters
--     row (the highest item level, the sums, the best key). In a team's view dungeons, best key and vault read
--     "See All" (not tied to a team). The legend and the table's columns and rows size from their text, and the
--     table sits under the legend; laid out again on UI:OnFonts (A.Layout)
-- A.ExportText: the same as plain text (SeasonStats/Export.lua's E.Line), with each character's item level week by
-- week. Laid out for the page area (UI.PAGE_W x UI.PAGE_H). Test: CRT_Dev/Tests/run_season_recap_allchars.js.

local R = CRT.SeasonRecap
local UI = CRT.UI
local P = CRT.SeasonRecapPage
local A = {}
CRT.SeasonRecapAllPage = A

local L = {
    point = 7, dim = 0.25,
    lineHit = 6, -- the cursor this near a line (in pixels) brings its character forward
    weekLabelRoom = 26, weekLabelW = 30, weekLabelDrop = 3, -- the week labels: the room each needs, their width, under the plot
    -- the legend: swatch size, the gap between entries, a row's least height and the room over its text's height, the
    -- gap between the legend and the table's heading
    swatch = 10, swatchGap = 4, legendGap = 14, legendRowMin = 14, legendPad = 2, legendBelow = 8,
    -- the character table: each column as wide as its widest text (its heading or a cell) plus colPad, the cell's
    -- text inset by cellGap at its right; the Character column at least charMin, and cut short first when the
    -- columns don't fit. headX, headInset, cellTop: where the heading and cell texts sit. bottom: room under the table
    colPad = 16, cellGap = 4, charMin = 90, headX = 6, headInset = 4, cellTop = 3, bottom = 8,
    -- the columns, left to right (the last takes the rest); each title is TEXT.columns[key]
    cols = { { key = "char" }, { key = "ilvl" }, { key = "since" }, { key = "bosses" }, { key = "drops" }, { key = "runs" },
        { key = "best" }, { key = "vault" } },
}

-- a character's line colour while its class isn't saved: theme keys, in turn (CRT_Dev/StyleGuide.md)
local FALLBACK = { "accent", "heading", "good", "warn", "personal", "bad", "muted" }

-- Some keys below format two or more values (%s, %d) in a fixed order: a translation keeps that order (see Locale.lua).
local TEXT = CRT.Locale("SeasonStats.RecapAll", {
    highest = "Highest item level", highestLabel = "%s, %s since week %d", highestTeamLabel = "%s, %s from this team's drops",
    highestLine = "%s: %s, %s since week %d", highestTeamLine = "%s: %s, %s from this team's drops",
    effortValue = "%d bosses, %d dungeons", effortTeamValue = "%d bosses, %d drops",
    effortLabel = "Effort, %d characters, best key %s", effortTeamLabel = "Effort, %d characters",
    effortChars = "Characters: %d",
    bestLabel = "Best week: %s", bestTip = "%s's week %d went from %s to %s.", bestTeamTip = "This team's drops added %s to %s in week %d.",
    columns = { char = "Character", ilvl = "Item level", since = "Since week %d", bosses = "Raid kills", drops = "Raid drops",
        runs = "Dungeons", best = "Best key", vault = "Vault" },
    sinceTeam = "From team drops",
    total = "All characters",
    rowIlvl = "Item level: %s", rowSince = "Since week %d: %s", rowTeamSince = "From this team's drops: %s",
    rowDrops = "Raid drops: %d",
    weekChar = "%s, week %d",
    -- Export
    exportColumns = { "Character", "Item level", "Since week %d", "Raid bosses", "Raid drops", "Dungeons finished", "Best key", "Great Vault" },
    exportTeamSince = "From this team's drops",
    exportByWeek = "Item level by week", exportWeekCols = { "Week", "Ends" },
    exportHighest = "Highest item level", exportCharacters = "Characters",
})
A.TEXT = TEXT

local function H()
    return P.H
end

-- Colours ---------------------------------------------------------------------------------------------------------------

-- A character's colour: r, g, b and its "rrggbb", from its class (the game's class colour API), else FALLBACK's
-- turn-th theme colour.
local function charColor(ch, turn)
    local c = ch.class and ((C_ClassColor and C_ClassColor.GetClassColor(ch.class)) or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[ch.class]))
    local r, g, b
    if c and c.r then
        r, g, b = c.r, c.g, c.b
    else
        r, g, b = UI.Color(FALLBACK[(turn - 1) % #FALLBACK + 1])
    end
    return r, g, b, string.format("%02x%02x%02x", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

-- Gives each character of a view its colour (ch.r, ch.g, ch.b, ch.hex) and its name without the realm (ch.name).
local function paint(v)
    local turn = 0
    for _, ch in ipairs(v.chars) do
        if not ch.class then
            turn = turn + 1
        end
        ch.r, ch.g, ch.b, ch.hex = charColor(ch, math.max(turn, 1))
        ch.name = H().shortName(ch.key)
    end
end
A.Paint = paint

local function colored(ch)
    return "|cff" .. ch.hex .. ch.name .. "|r"
end

-- A character's raid drops: its drops less its dungeon drops (a team's view has none).
local function raidDrops(e)
    return (e.drops or 0) - (e.dungeonDrops or 0)
end

-- Cards ---------------------------------------------------------------------------------------------------------------

local function sinceText(ch)
    return ch.since and H().signed(ch.since) or P.TEXT.none
end

-- A character's first week with data in the view (its gain is since then), by the season's numbering.
local function firstWeek(ch)
    local row = ch.view and ch.view.weeks[1]
    return row and row.n or 1
end

local function refreshCards(part, v)
    local h, PT, c = H(), P.TEXT, part.cards
    local top = v.nowChar
    c.now.value:SetText(v.now and h.num(v.now) or PT.none)
    c.now.label:SetText(top and (v.split and TEXT.highestTeamLabel or TEXT.highestLabel):format(colored(top), UI.GoodText(sinceText(top)), firstWeek(top)) or TEXT.highest)
    c.now.tip = { TEXT.highest }
    for _, ch in ipairs(v.chars) do
        c.now.tip[#c.now.tip + 1] = (v.split and TEXT.highestTeamLine or TEXT.highestLine):format(colored(ch), ch.now and h.num(ch.now) or PT.none, sinceText(ch), firstWeek(ch))
    end
    local e = v.effort
    if v.split then
        c.effort.value:SetText(TEXT.effortTeamValue:format(e.bosses, raidDrops(e)))
        c.effort.label:SetText(TEXT.effortTeamLabel:format(#v.chars))
    else
        c.effort.value:SetText(TEXT.effortValue:format(e.bosses, e.runs))
        c.effort.label:SetText(TEXT.effortLabel:format(#v.chars, e.best > 0 and ("+" .. e.best) or PT.none))
    end
    c.effort.tip = h.effortTip(e, v.split)
    table.insert(c.effort.tip, 2, TEXT.effortChars:format(#v.chars))
    local luck = v.luck
    if luck.value then
        c.luck.value:SetText(PT.luckValue:format(luck.value))
        c.luck.tip = { PT.luck, PT.luckTip:format(luck.got, luck.kills, h.num(luck.expected)) }
    else
        c.luck.value:SetText(PT.none)
        c.luck.tip = { PT.luck, luck.all == 0 and PT.luckNoKills or PT.luckNoRecords }
    end
    if v.split then
        c.luck.tip[#c.luck.tip + 1] = h.muted(PT.notTied)
    elseif e.runs > 0 then
        c.luck.tip[#c.luck.tip + 1] = PT.luckDungeons:format(e.dungeonDrops, e.runs, h.num(e.dungeonDrops / e.runs))
    end
    local b, who = v.best, v.bestChar
    if b then
        c.best.value:SetText(PT.bestValue:format(h.num(v.bestGain), b.n))
        c.best.label:SetText(TEXT.bestLabel:format(colored(who)))
        c.best.tip = { PT.best, v.split and TEXT.bestTeamTip:format(h.signed(v.bestGain), colored(who), b.n)
            or TEXT.bestTip:format(colored(who), b.n, h.num(b.base), h.num(b.ilvl)) }
    else
        c.best.value:SetText(PT.none)
        c.best.label:SetText(PT.best)
        c.best.tip = { PT.best, PT.bestNone }
    end
end

-- Focus -----------------------------------------------------------------------------------------------------------------

-- Brings one character forward (its line, points, legend entry and row at full strength, drawn on top) and dims the
-- rest; nil shows them all as they were.
local function focus(part, key)
    part.focused = key
    local function alpha(k)
        return (key == nil or k == key) and 1 or L.dim
    end
    local chart = part.chart
    for _, list in ipairs({ chart.lines, chart.points }) do
        for _, r in ipairs(list) do
            r:SetAlpha(alpha(r.char))
            if r.SetDrawLayer then
                r:SetDrawLayer(r.layer or "ARTWORK", key ~= nil and r.char == key and 2 or 0)
            elseif r.SetFrameLevel then
                r:SetFrameLevel(chart:GetFrameLevel() + (key ~= nil and r.char == key and 4 or 2))
            end
        end
    end
    for _, entry in ipairs(part.legend) do
        entry:SetAlpha(alpha(entry.char))
    end
    for _, row in ipairs(part.table.rows) do
        if row.charKey then
            row:SetAlpha(alpha(row.charKey))
        end
    end
end
A.Focus = focus

-- The chart -----------------------------------------------------------------------------------------------------------

-- A point: a small frame so hovering it shows its character's week and brings its line forward.
local function makePoint(part)
    local chart = part.chart
    local pt = CreateFrame("Frame", nil, chart)
    pt:SetSize(L.point, L.point)
    pt:SetFrameLevel(chart:GetFrameLevel() + 2)
    pt.tex = pt:CreateTexture(nil, "OVERLAY")
    pt.tex:SetAllPoints()
    pt:EnableMouse(true)
    pt:SetScript("OnEnter", function(self)
        if not self.row then
            return
        end
        focus(part, self.char)
        local lines = P.WeekLines(self.row, false)
        lines[1] = TEXT.weekChar:format(self.name, self.row.n)
        H().showTip(self, lines)
    end)
    pt:SetScript("OnLeave", function()
        focus(part, nil)
        H().hideTip()
    end)
    return pt
end

local function drawChart(part, v)
    local h, PL, chart = H(), P.L, part.chart
    local _, plotW, plotH = h.chartSize()
    -- the axis starts at the first week any character has (an earlier week isn't drawn), at least minCols weeks wide
    local first = v.first or 1
    local cols = math.max(v.cols - first + 1, PL.minCols)
    local colW = plotW / cols
    local lo, hi = h.range(v.weeks)
    local function x(n)
        return PL.axisW + (n - first + 0.5) * colW
    end
    local function y(val)
        return -PL.padTop - (hi - val) / (hi - lo) * plotH
    end
    chart.lo, chart.hi, chart.colW = lo, hi, colW
    for i = 1, PL.ticks do
        local val = lo + (hi - lo) * (i - 1) / (PL.ticks - 1)
        local label = h.pooled(chart.yLabels, i, function()
            local fs = h.text(chart, "CRTFontSmall", 4, 0, PL.axisW - 8)
            fs:SetJustifyH("RIGHT")
            return fs
        end)
        label:SetPoint("TOPLEFT", 4, y(val) + 6)
        label:SetText(tostring(math.floor(val + 0.5)))
        local line = h.pooled(chart.grid, i, function()
            local t = chart:CreateTexture(nil, "BACKGROUND")
            UI.Tint(t, "SetColorTexture", "border", 0.5)
            return t
        end)
        line:SetPoint("TOPLEFT", PL.axisW, y(val))
        line:SetSize(plotW, 1)
    end
    -- each character's line through its weeks' readings, and a point on each
    local p, l = 0, 0
    for _, ch in ipairs(v.chars) do
        local prev
        for _, row in ipairs(ch.view.weeks) do
            if row.ilvl then
                p = p + 1
                local pt = h.pooled(chart.points, p, function()
                    return makePoint(part)
                end)
                pt.tex:SetColorTexture(ch.r, ch.g, ch.b)
                pt.row, pt.char, pt.name = row, ch.key, colored(ch)
                pt:ClearAllPoints()
                pt:SetPoint("TOPLEFT", x(row.n) - L.point / 2, y(row.ilvl) + L.point / 2)
                if prev then
                    l = l + 1
                    local ln = h.pooled(chart.lines, l, function()
                        local t = chart:CreateLine(nil, "ARTWORK")
                        t:SetThickness(2)
                        t.layer = "ARTWORK"
                        return t
                    end)
                    ln:SetColorTexture(ch.r, ch.g, ch.b)
                    ln.char = ch.key
                    ln.x1, ln.y1, ln.x2, ln.y2 = x(prev.n), y(prev.ilvl), x(row.n), y(row.ilvl)
                    ln:SetStartPoint("TOPLEFT", chart, ln.x1, ln.y1)
                    ln:SetEndPoint("TOPLEFT", chart, ln.x2, ln.y2)
                end
                prev = row
            end
        end
    end
    h.hideFrom(chart.points, p)
    h.hideFrom(chart.lines, l)
    local step = math.max(1, math.ceil(L.weekLabelRoom / colW))
    local xl = 0
    for i = 1, cols do
        local n = first + i - 1
        if i == 1 or i % step == 0 then
            xl = xl + 1
            local label = h.pooled(chart.xLabels, xl, function()
                local fs = h.text(chart, "CRTFontSmall", 0, 0, L.weekLabelW)
                fs:SetJustifyH("CENTER")
                return fs
            end)
            label:SetPoint("TOPLEFT", x(n) - L.weekLabelW / 2, -(PL.chartH - PL.padBottom) - L.weekLabelDrop)
            label:SetText(P.TEXT.weekShort:format(n))
        end
    end
    h.hideFrom(chart.xLabels, xl)
end

-- How far a point (x, y) is from the segment (x1, y1)-(x2, y2), in pixels.
local function segmentDistance(x, y, x1, y1, x2, y2)
    local dx, dy = x2 - x1, y2 - y1
    local len = dx * dx + dy * dy
    local t = len > 0 and math.max(0, math.min(1, ((x - x1) * dx + (y - y1) * dy) / len)) or 0
    local px, py = x1 + t * dx - x, y1 + t * dy - y
    return math.sqrt(px * px + py * py)
end

-- The character whose shown line passes within L.lineHit of a spot on the chart (x from its left, y from its top,
-- negative downwards), the nearest one; nil when none does.
function A.NearestChar(part, x, y)
    local best, dist
    for _, ln in ipairs(part.chart.lines) do
        if ln:IsShown() and ln.x1 then
            local d = segmentDistance(x, y, ln.x1, ln.y1, ln.x2, ln.y2)
            if d <= L.lineHit and (not dist or d < dist) then
                best, dist = ln.char, d
            end
        end
    end
    return best
end

-- Hovering the chart: while the cursor is over it (and not over a point, which has its own hover), the line under it
-- brings its character forward (GetCursorPosition in the screen's scale, over the chart's effective scale).
local function hoverLines(part)
    local chart = part.chart
    chart:EnableMouse(true)
    chart:SetScript("OnUpdate", function(self)
        if not self.hovered then
            return
        end
        local cx, cy = GetCursorPosition()
        local scale, left, top = self:GetEffectiveScale(), self:GetLeft(), self:GetTop()
        if not (cx and scale and left and top) or scale <= 0 then
            return
        end
        local key = A.NearestChar(part, cx / scale - left, cy / scale - top)
        if key ~= part.focused then
            focus(part, key)
        end
    end)
    chart:SetScript("OnEnter", function(self)
        self.hovered = true
    end)
    chart:SetScript("OnLeave", function(self)
        self.hovered = false
        focus(part, nil)
    end)
end

-- The legend: a swatch and "Name 612.4" per character, in a row under the chart; when they don't all fit, each gets
-- an equal share of the width and its text is cut short.
local function legendEntry(part)
    local e = CreateFrame("Frame", nil, part.body)
    e.swatch = e:CreateTexture(nil, "ARTWORK")
    e.swatch:SetPoint("TOPLEFT", 0, -2)
    e.swatch:SetSize(L.swatch, L.swatch)
    e.label = H().text(e, "CRTFontSmall", L.swatch + L.swatchGap, 0, 1)
    e:EnableMouse(true)
    e:SetScript("OnEnter", function(self)
        focus(part, self.char)
    end)
    e:SetScript("OnLeave", function()
        focus(part, nil)
    end)
    return e
end

-- A text's full width (unbounded by its own width) and height, rounded up.
local function textW(fs)
    local w = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()
    if type(w) ~= "number" then
        w = fs:GetStringWidth()
    end
    return math.ceil(tonumber(w) or 0)
end

local function textH(fs)
    return math.ceil(tonumber(fs:GetStringHeight()) or 0)
end

local function fillLegend(part, v)
    local h = H()
    for i, ch in ipairs(v.chars) do
        local e = h.pooled(part.legend, i, function()
            return legendEntry(part)
        end)
        e.char = ch.key
        e.swatch:SetColorTexture(ch.r, ch.g, ch.b)
        e.label:SetText(colored(ch) .. " " .. (ch.now and h.num(ch.now) or P.TEXT.none))
    end
    h.hideFrom(part.legend, #v.chars)
end

-- Places the legend's entries, each as wide and high as its text, and returns the legend's height.
local function layoutLegend(part, n)
    local PL = P.L
    local room = UI.PAGE_W - 2 * PL.left - PL.axisW
    local widths, total, height = {}, 0, L.legendRowMin
    for i = 1, n do
        local e = part.legend[i]
        widths[i] = L.swatch + L.swatchGap + textW(e.label)
        total = total + widths[i] + (i > 1 and L.legendGap or 0)
        height = math.max(height, textH(e.label) + L.legendPad)
    end
    local share = total > room and math.floor((room - (n - 1) * L.legendGap) / math.max(n, 1)) or nil
    local x = PL.left + PL.axisW
    for i = 1, n do
        local e = part.legend[i]
        local w = share and math.min(share, widths[i]) or widths[i]
        e.label:SetWidth(math.max(1, w - L.swatch - L.swatchGap))
        e:SetSize(w, height)
        e:ClearAllPoints()
        e:SetPoint("TOPLEFT", x, PL.legendTop)
        x = x + w + L.legendGap
    end
    return height
end

-- The character table -------------------------------------------------------------------------------------------------

local function rowTip(row)
    local d, PT, h = row.data, P.TEXT, H()
    local lines = { row.total and TEXT.total or colored(d), TEXT.rowIlvl:format(d.now and h.num(d.now) or PT.none) }
    if not row.total then
        lines[#lines + 1] = d.view.split and TEXT.rowTeamSince:format(sinceText(d)) or TEXT.rowSince:format(firstWeek(d), sinceText(d))
    end
    local e = d.effort
    lines[#lines + 1] = PT.effortBosses:format(e.bosses)
    for _, diff in ipairs(R.DIFFS) do
        if (e.kills[diff] or 0) > 0 then
            lines[#lines + 1] = PT.effortDiff:format(PT.diffNames[diff], e.kills[diff])
        end
    end
    lines[#lines + 1] = TEXT.rowDrops:format(raidDrops(e))
    if d.split then
        lines[#lines + 1] = h.muted(PT.notTied)
    else
        lines[#lines + 1] = PT.effortKeys:format(e.keys, e.best)
        lines[#lines + 1] = PT.effortRuns:format(e.runs)
        lines[#lines + 1] = PT.effortVault:format(e.vault)
    end
    return lines
end

local function buildRow(part, i)
    local t = part.table
    local row = CreateFrame("Frame", nil, t.child)
    row:SetSize(t.innerW, P.L.row - 2)
    row.hl = row:CreateTexture(nil, "BACKGROUND")
    row.hl:SetAllPoints()
    UI.Tint(row.hl, "SetColorTexture", "surface", 0.5)
    row.hl:SetShown(i % 2 == 0)
    for _, col in ipairs(L.cols) do
        row[col.key] = H().text(row, "CRTFontSmall", 0, -L.cellTop, 1) -- placed by layoutColumns
    end
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
        if not self.data then
            return
        end
        if self.charKey then
            focus(part, self.charKey)
        end
        H().showTip(self, rowTip(self))
    end)
    row:SetScript("OnLeave", function()
        focus(part, nil)
        H().hideTip()
    end)
    return row
end

-- A row's height: the table's row, or its text's height and a little room when the font is larger.
local function layoutRows(part)
    local t = part.table
    local y = 0
    for _, row in ipairs(t.rows) do
        local h = math.max(P.L.row, textH(row.ilvl) + 2 * L.headInset)
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetSize(t.innerW, h - 2)
        if row.data then
            y = y + h
        end
    end
    t.child:SetHeight(math.max(1, y))
end
A.LayoutRows = layoutRows

-- One row's cells: a character's (ch with its view's effort) or the All characters row (total).
local function fillRow(row, d, split, total)
    local h, PT = H(), P.TEXT
    local e = d.effort
    row.char:SetText(total and UI.HeadingText(TEXT.total) or colored(d))
    row.ilvl:SetText(d.now and h.num(d.now) or PT.none)
    row.since:SetText(total and PT.none or sinceText(d))
    row.bosses:SetText(tostring(e.bosses))
    row.drops:SetText(tostring(raidDrops(e)))
    if split then
        for _, k in ipairs({ "runs", "best", "vault" }) do
            row[k]:SetText(h.muted(PT.notTiedShort))
        end
    else
        row.runs:SetText(tostring(e.runs))
        row.best:SetText(e.best > 0 and ("+" .. e.best) or PT.none)
        row.vault:SetText(tostring(e.vault))
    end
end

local function refreshTable(part, v)
    local t = part.table
    t.head.since:SetText(UI.HeadingText(v.split and TEXT.sinceTeam or TEXT.columns.since:format(v.first or 1)))
    local n = #v.chars
    for i = 1, n + 1 do
        t.rows[i] = t.rows[i] or buildRow(part, i)
        local row = t.rows[i]
        local ch = v.chars[i]
        if ch then
            ch.effort, ch.split = ch.view.effort, ch.view.split
            row.data, row.charKey, row.total = ch, ch.key, nil
            fillRow(row, ch, v.split, false)
        else
            row.data, row.charKey, row.total = { now = v.now, effort = v.effort, split = v.split }, nil, true
            fillRow(row, row.data, v.split, true)
        end
        row:SetAlpha(1)
        row:Show()
    end
    for i = n + 2, #t.rows do
        t.rows[i].data, t.rows[i].charKey = nil, nil
        t.rows[i]:Hide()
    end
    layoutRows(part)
end

local function buildTable(part)
    local PL, f = P.L, part.body
    local w = UI.PAGE_W - 2 * PL.left
    local head = {}
    for _, col in ipairs(L.cols) do
        local fs = H().text(f, "CRTFontSmall", 0, 0, 1) -- placed by layoutTable
        fs:SetText(UI.HeadingText(TEXT.columns[col.key]:format(1))) -- Since week's number is set by refreshTable
        head[col.key] = fs
    end
    local box = UI.ScrollBox(f, "CowfeeRaidToolsRecapChars", w)
    local child = CreateFrame("Frame", nil, box.scroll)
    child:SetSize(box.innerW, 1)
    box.scroll:SetScrollChild(child)
    return { box = box, child = child, w = w, innerW = box.innerW, rows = {}, head = head }
end

-- Each column as wide as its widest text (heading or a shown cell) plus colPad, the last taking the rest; when they
-- don't fit, the Character column gives up room first (names cut short), down to charMin.
local function layoutColumns(part, top)
    local t, PL = part.table, P.L
    local widths, total = {}, 0
    for i, col in ipairs(L.cols) do
        local w = textW(t.head[col.key])
        for _, row in ipairs(t.rows) do
            if row.data then
                w = math.max(w, textW(row[col.key]))
            end
        end
        widths[i] = w + L.colPad
        total = total + widths[i]
    end
    widths[1] = math.max(widths[1], L.charMin)
    if total > t.innerW then
        widths[1] = math.max(L.charMin, widths[1] - (total - t.innerW))
    end
    t.colX, t.colW = {}, {}
    local x = 0
    for i, col in ipairs(L.cols) do
        local w = i == #L.cols and math.max(widths[i], t.innerW - x) or widths[i]
        t.colX[i], t.colW[i] = x, w
        local head = t.head[col.key]
        head:ClearAllPoints()
        head:SetPoint("TOPLEFT", PL.left + L.headX + x, top - L.headInset)
        head:SetWidth(math.max(1, w - L.cellGap))
        for _, row in ipairs(t.rows) do
            local fs = row[col.key]
            fs:ClearAllPoints()
            fs:SetPoint("TOPLEFT", x, -L.cellTop)
            fs:SetWidth(math.max(1, w - L.cellGap))
        end
        x = x + w
    end
end

-- The legend, then the table under it: its heading as high as its text, the scroll box under that to the page's
-- bottom; its columns and rows from their text. Again after a text size change.
local function layout(part)
    local v = part.view
    if not v then
        return
    end
    local PL, t = P.L, part.table
    local legendH = layoutLegend(part, #v.chars)
    local top = PL.legendTop - legendH - L.legendBelow
    local headH = PL.headH
    for _, fs in pairs(t.head) do
        headH = math.max(headH, textH(fs) + 2 * L.headInset)
    end
    t.top, t.headH = top, headH
    t.box:ClearAllPoints()
    t.box:SetPoint("TOPLEFT", PL.left, top - headH)
    t.box:SetSize(t.w, UI.PAGE_H + top - headH - L.bottom)
    layoutColumns(part, top)
    layoutRows(part)
end
A.Layout = layout

-- Building and drawing --------------------------------------------------------------------------------------------------

-- The All characters view on the tab's page f: { body (one frame over the page, shown instead of the one-character
-- body), cards, chart, legend, table }.
function A.Build(f)
    local h = H()
    local part = { legend = {} }
    local body = CreateFrame("Frame", nil, f)
    body:SetPoint("TOPLEFT", 0, 0)
    body:SetSize(UI.PAGE_W, UI.PAGE_H)
    part.body = body
    part.cards = {
        now = h.makeCard(body, 1, TEXT.highest),
        effort = h.makeCard(body, 2, P.TEXT.effort, P.TEXT.effortHelp),
        luck = h.makeCard(body, 3, P.TEXT.luck, P.TEXT.luckHelp),
        best = h.makeCard(body, 4, P.TEXT.best),
    }
    part.chart = h.buildChart(body)
    part.table = buildTable(part)
    hoverLines(part)
    if UI.OnFonts then
        UI:OnFonts(function()
            layout(part)
        end)
    end
    return part
end

-- Draws a view from R:ViewAll.
function A.Refresh(part, v)
    paint(v)
    part.view = v
    refreshCards(part, v)
    drawChart(part, v)
    fillLegend(part, v)
    refreshTable(part, v)
    layout(part)
    focus(part, nil)
end

-- Export ----------------------------------------------------------------------------------------------------------------

-- Every character's season as plain text in a Team scope (team its name for the heading): a line per character and the
-- All characters line, each character's item level week by week (a column each, "-" for a week it has none), then
-- the summary. Names without realms; no colours.
function A.ExportText(seasonKey, scope, team)
    local E, h, PT = CRT.SeasonExport, H(), P.TEXT
    local v = R:ViewAll(seasonKey, scope)
    local body = {}
    if v then
        local names = {}
        for i, ch in ipairs(v.chars) do
            names[i] = h.shortName(ch.key)
        end
        local cols = {}
        for i, c in ipairs(TEXT.exportColumns) do
            cols[i] = c
        end
        cols[3] = v.split and TEXT.exportTeamSince or cols[3]:format(v.first or 1)
        body[1] = E.Line(cols)
        local function line(name, d, since)
            local e = d.effort
            local runs, best, vault = e.runs, e.best > 0 and ("+" .. e.best) or PT.none, e.vault
            if v.split then
                runs, best, vault = PT.notTiedShort, PT.notTiedShort, PT.notTiedShort
            end
            body[#body + 1] = E.Line({ name, d.now and h.num(d.now) or PT.none, since, e.bosses, raidDrops(e), runs, best, vault })
        end
        for i, ch in ipairs(v.chars) do
            line(names[i], ch.view, sinceText(ch))
        end
        line(TEXT.total, v, PT.none)
        -- item level week by week, a column per character
        body[#body + 1] = ""
        body[#body + 1] = E.Line({ TEXT.exportByWeek })
        local head = { TEXT.exportWeekCols[1], TEXT.exportWeekCols[2] }
        for _, name in ipairs(names) do
            head[#head + 1] = name
        end
        body[#body + 1] = E.Line(head)
        local byWeek, ends = {}, {}
        for i, ch in ipairs(v.chars) do
            for _, row in ipairs(ch.view.weeks) do
                byWeek[row.n] = byWeek[row.n] or {}
                byWeek[row.n][i] = row.ilvl
                ends[row.n] = ends[row.n] or row.reset
            end
        end
        for n = v.first or 1, v.cols do
            if byWeek[n] then
                local cells = { PT.exportWeek:format(n), date("%Y-%m-%d", ends[n]) }
                for i = 1, #v.chars do
                    cells[#cells + 1] = byWeek[n][i] and h.num(byWeek[n][i]) or PT.none
                end
                body[#body + 1] = E.Line(cells)
            end
        end
        -- the summary
        body[#body + 1] = ""
        local e, luck = v.effort, v.luck
        local pairs_ = { { TEXT.exportCharacters, #v.chars },
            { TEXT.exportHighest, v.now and (h.num(v.now) .. " (" .. h.shortName(v.nowChar.key) .. ")") or PT.none },
            { PT.exportBosses, e.bosses } }
        for _, d in ipairs(R.DIFFS) do
            if (e.kills[d] or 0) > 0 then
                pairs_[#pairs_ + 1] = { PT.exportDiff:format(PT.diffNames[d]), e.kills[d] }
            end
        end
        local keys, best, runs, vault = e.keys, e.best > 0 and ("+" .. e.best) or PT.none, e.runs, e.vault
        if v.split then
            keys, best, runs, vault = PT.notTied, PT.notTied, PT.notTied, PT.notTied
        end
        for _, pair in ipairs({ { PT.exportKeys, keys }, { PT.exportBest, best }, { PT.exportRuns, runs }, { PT.exportVault, vault },
            { PT.exportDrops, e.drops }, { PT.exportLuck, luck.value and PT.luckValue:format(luck.value) or PT.none },
            { PT.exportGot, luck.got }, { PT.exportKills, luck.kills }, { PT.exportExpected, h.num(luck.expected) },
            { PT.exportBestWeek, v.best and (PT.bestValue:format(h.num(v.bestGain), v.best.n) .. " " .. h.shortName(v.bestChar.key)) or PT.none } }) do
            pairs_[#pairs_ + 1] = pair
        end
        for _, pair in ipairs(pairs_) do
            body[#body + 1] = E.Line(pair)
        end
    end
    local S = CRT.SeasonStats
    return E.Text({ tostring(S and S.SeasonName and S.SeasonName(seasonKey) or ""), PT.exportChar:format(TEXT.total, tostring(team)) }, body)
end
