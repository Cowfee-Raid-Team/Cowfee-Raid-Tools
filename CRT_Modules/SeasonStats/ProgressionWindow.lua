local ADDON, CRT = ...

-- Season Stats > Progression's pop-out (Pop out on the tab's tab row, SeasonStats/ProgressionPage.lua): the chart, the
-- three cards and the First kills table in a window of their own that the player sizes from its corner, read-only.
-- Made by the shared UI.Window helper (kind "popout", on the popups layer); its place and size are kept by the helper
-- in CRTDB.seasonStats.progressWindow (default in CRT_Core/Core.lua). It shows what the tab shows (its season,
-- difficulty, team and plan, P.Compute) and follows a change to them or to the plan (the tab's refresh and its change
-- listeners call W.Refresh, and so does the Raid tab's refresh for its Season and Difficulty), a new size
-- (OnSizeChanged, one redraw a frame at most), text size (UI:OnFonts) and theme (UI:OnTheme). From the top:
-- Show (its own pick for the session) and Colour by plan (the tab's saved switch, Prog.ColourByPlan), the chart with every row when there is room (else it scrolls, the table
-- keeping at least L.tableMinRows rows), then the cards and the table filling the rest. Closing it changes nothing.
-- The drawing is SeasonStats/ProgressionChart.lua's, the tab's own.

local D = CRT.SeasonProgressChart
local UI = CRT.UI
local W = {}
CRT.SeasonProgressWindow = W

local L = {
    width = 1040, height = 680, -- its first size
    -- the smallest: the table's columns (SeasonStats/ProgressionChart.lua) and a few rows of each part at 12 pt
    minWidth = 860, minHeight = 420,
    dropH = 32, showLabelW = 40, showW = 180, gap = 6, tableMinRows = 2,
    checkGap = 16, -- Colour by plan this far after Show
}
W.L = L

local TEXT = CRT.Locale("SeasonStats.ProgressionWindow", {
    title = "Progression: %s, %s, %s",
    show = "Show", showBoth = "Plan and actual", showPlan = "Plan only", showActual = "Actual only",
})
W.TEXT = TEXT

local win -- the window, once built
local parts -- the chart's host (D.Build)
local wstate = { bars = "both" } -- Show, for the session

local function saved()
    local s = CRT.db.seasonStats
    if type(s) ~= "table" then
        s = {}
        CRT.db.seasonStats = s
    end
    if type(s.progressWindow) ~= "table" then
        s.progressWindow = {}
    end
    return s.progressWindow
end

-- The content area's size: its own, or worked out from the window's while the game hasn't laid it out yet.
local function contentSize()
    local c = win.content
    local w, h = c:GetWidth() or 0, c:GetHeight() or 0
    if w <= 0 or h <= 0 then
        local d = UI.WINDOW_DEFAULTS or { inset = 8, titleHeight = 26, gripSize = 16 }
        w = (win:GetWidth() or 0) - 2 * d.inset
        h = (win:GetHeight() or 0) - (d.titleHeight + 4) - d.inset - d.gripSize
    end
    return w, h
end

-- Places Show and Colour by plan after it, the chart, the cards and the table in the content area, w x h.
local function layout(h)
    parts.show:ClearAllPoints()
    parts.show:SetPoint("TOPLEFT", 0, 0)
    D.PlaceColourCheck(parts.colourCheck, (parts.show:GetWidth() or 0) + L.checkGap, 0, L.dropH, true)
    local y = -(L.dropH + L.gap)
    local floor = -h
    local pad = 2 * UI.SCROLL_BOX_PAD
    local room = y - floor - D.AxisHeight(parts) - L.gap - D.KillsMinHeight(parts, L.tableMinRows)
    local boxH = math.max(D.RowHeight(parts) + pad, math.min((parts.contentH or 0) + pad, room))
    y = D.PlaceChart(parts, 0, y, boxH) - L.gap
    y = D.PlaceCards(parts, 0, y)
    D.PlaceTable(parts, 0, y, floor)
    parts.bottom = floor
end

-- Draws it again from the tab's picks and plan, at the window's size: only while it shows.
function W.Refresh()
    if not (win and win:IsShown()) then
        return
    end
    local P = CRT.SeasonProgressPage
    if not (P and P.Compute) then
        return
    end
    win.strip:SetTitle(TEXT.title:format(P.PickLabels()))
    local w, h = contentSize()
    if w <= 0 or h <= 0 then
        return
    end
    D.SetWidth(parts, w)
    local d = P.Compute()
    d.bars = wstate.bars
    D.Paint(parts, d)
    parts.show.refresh()
    layout(h)
end

-- A corner drag changes the size every frame: one redraw waits for the next frame at a time, at the size then.
local pending = false
local function sizeChanged()
    if pending then
        return
    end
    if not (C_Timer and C_Timer.After) then
        W.Refresh()
        return
    end
    pending = true
    C_Timer.After(0, function()
        pending = false
        W.Refresh()
    end)
end

local function build()
    win = UI.Window("CowfeeRaidToolsProgression", {
        kind = "popout", title = "", layer = "popups", saved = saved,
        width = L.width, height = L.height, minWidth = L.minWidth, minHeight = L.minHeight,
    })
    W.window = win
    local content = win.content
    parts = { page = content, rows = {} }
    W.parts = parts
    D.Build(parts, content, "CowfeeRaidToolsProgressionWin", L.width)
    D.ShowChart(parts, true)
    D.ShowKills(parts, true)
    parts.show = UI.Dropdown(content, TEXT.show, {
        options = { { key = "both", label = TEXT.showBoth }, { key = "plan", label = TEXT.showPlan }, { key = "actual", label = TEXT.showActual } },
        labelWidth = L.showLabelW, width = L.showW,
        get = function()
            return wstate.bars
        end,
        set = function(key)
            wstate.bars = key
            W.Refresh()
        end,
    })
    -- Colour by plan: the tab's own setting (saved per player), so a click here redraws both
    D.ColourCheck(parts, content)
    -- hooked, not set: the shared window keeps its own scripts
    win:HookScript("OnShow", W.Refresh)
    win:HookScript("OnSizeChanged", sizeChanged)
    if UI.OnFonts then
        UI:OnFonts(W.Refresh)
    end
    if UI.OnTheme then
        UI:OnTheme(W.Refresh)
    end
    return win
end

-- Opens the window (made the first time), at the main window's scale, or brings it to the front.
function W.Open()
    if not win then
        build()
    end
    if win:IsShown() then
        win:Raise()
        W.Refresh()
        return
    end
    if UI.Scale then
        win:SetScale(UI:Scale() / 100)
        win:Place() -- its saved place, in the units of that scale
    end
    win:Show() -- its OnShow draws it
    if UI.SkinTree then
        UI:SkinTree(win)
    end
end

function W.IsShown()
    return win ~= nil and win:IsShown()
end
