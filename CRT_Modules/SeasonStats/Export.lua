local ADDON, CRT = ...

-- Season Stats' Export and Delete season, shared by both tabs (SeasonStats/Page.lua's Raid, RecapPage.lua's Your
-- season). Each tab writes its own lines and deletes its own data; this file has what they share:
--   E.Field(v), E.Line(fields)  a comma-separated line; a field with a comma, a quote or a line break goes in quotes,
--                               a quote doubled, so a spreadsheet reads it as one cell
--   E.Text(head, body)          the whole text: the heading, head's lines (the season, then the difficulty and team or
--                               the character), the date, a blank line, then body's lines, or "No data recorded."
--                               when body has none
--   E.Open(title, text)         the export window (UI.Window, one, reused; its layer is UI.Window's): the hint, the
--                               text in a read-only UI.CodeBox, selected on open so Ctrl+C copies it, and Close
--   E.Actions(parent, opts)     Export and Delete season (UI.PanelButton) at the right end of a tab's title row, right
--                               of opts.left() (the last dropdown's right edge), each sized from its label
--                               (UI.FitButton) and never wider than the room left. opts.onExport(button),
--                               opts.onDelete(button), opts.canDelete() -> ok, reason. Returns { export, delete,
--                               refresh }: refresh greys Delete season with its reason (UI.GreyWhy) and places both
--                               again (also after a text size change).
--   E.Delete(opts)              asks once (UI.Confirm, danger: Delete or Keep it), then opts.take() and, when it took
--                               anything, an Undo toast (UI.UndoToast) over opts.owner whose Undo runs
--                               opts.restore(taken): what was taken stays in memory only until the toast goes.
--                               opts.text, opts.detail: the question; opts.done: the toast's text.
--   E.RECORDING, E.EMPTY        Delete season's reasons: the season still being recorded, nothing to delete
-- Plain text only: no colours, icons or realm names; nothing is saved here. Nothing is ever deleted by itself.

local UI = CRT.UI
local E = {}
CRT.SeasonExport = E

local L = {
    top = -7, right = 8, gap = 10, buttonGap = 6, buttonH = 22, exportShare = 0.4, -- the title row
    winW = 560, winH = 420, hintTop = -2, hintH = 18, -- the window
}

local TEXT = CRT.Locale("SeasonStats.Export", {
    export = "Export", delete = "Delete season",
    heading = "Cowfee Raid Tools - Season Stats",
    exported = "Exported %s",
    noData = "No data recorded.",
    hint = "Ctrl+C to copy. Paste it into a doc or a spreadsheet.",
    close = "Close",
    accept = "Delete", keep = "Keep it",
    recording = "This season is still being recorded. You can delete it once a new season starts.",
    empty = "Nothing recorded for this season, so there is nothing to delete.",
})
E.RECORDING, E.EMPTY = TEXT.recording, TEXT.empty

-- Text --------------------------------------------------------------------------------------------------------------

function E.Field(v)
    local s = tostring(v == nil and "" or v)
    if s:find('[,"\r\n]') then
        return '"' .. s:gsub('"', '""') .. '"'
    end
    return s
end

function E.Line(fields)
    local out = {}
    for i, v in ipairs(fields) do
        out[i] = E.Field(v)
    end
    return table.concat(out, ",")
end

function E.Text(head, body)
    local lines = { TEXT.heading }
    for _, line in ipairs(head or {}) do
        lines[#lines + 1] = line
    end
    lines[#lines + 1] = TEXT.exported:format(date("%Y-%m-%d", time()))
    lines[#lines + 1] = ""
    if body and #body > 0 then
        for _, line in ipairs(body) do
            lines[#lines + 1] = line
        end
    else
        lines[#lines + 1] = TEXT.noData
    end
    return table.concat(lines, "\n")
end

-- The window ----------------------------------------------------------------------------------------------------------

local win

local function build()
    win = UI.Window("CowfeeRaidToolsSeasonExport", { kind = "dialog", title = "", width = L.winW, height = L.winH })
    local c = win.content
    local width = L.winW - 2 * (UI.WINDOW_DEFAULTS and UI.WINDOW_DEFAULTS.inset or 8)
    win.hint = c:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    win.hint:SetPoint("TOPLEFT", 4, L.hintTop)
    win.hint:SetJustifyH("LEFT")
    win.hint:SetText(TEXT.hint)
    -- read-only: typing in the box puts the text back
    win.code = UI.CodeBox(c, "CowfeeRaidToolsSeasonExportCode", width, function(edit)
        edit:SetText(win.text or "")
        edit:HighlightText()
    end)
    win.code:SetPoint("TOPLEFT", 0, L.hintTop - L.hintH - 4)
    win.code:SetPoint("BOTTOMRIGHT", 0, L.buttonH + 6)
    win.close = UI.PanelButton(c, TEXT.close, L.buttonH, function()
        win:Hide()
    end)
    win.close:SetPoint("BOTTOMRIGHT", 0, 0)
    return win
end

function E.Open(title, text)
    local w = win or build()
    w.strip:SetTitle(title)
    w.text = text or ""
    w:Show()
    local edit = w.code.edit
    edit:SetText(w.text)
    edit:SetFocus()
    edit:HighlightText()
    return w
end

-- The buttons ---------------------------------------------------------------------------------------------------------

-- Both buttons right-aligned in the room right of the dropdowns: Export takes at most exportShare of it, Delete season
-- the rest; a label too long for its room wraps (UI.FitButton) rather than reaching the dropdowns.
local function place(a)
    local left = a.left() + L.gap
    local room = UI.PAGE_W - L.right - left
    UI.FitButton(a.export, math.floor(room * L.exportShare))
    UI.FitButton(a.delete, math.max(1, room - L.buttonGap - a.export:GetWidth()))
    local x = UI.PAGE_W - L.right - a.delete:GetWidth()
    a.delete:ClearAllPoints()
    a.delete:SetPoint("TOPLEFT", x, L.top)
    a.export:ClearAllPoints()
    a.export:SetPoint("TOPLEFT", x - L.buttonGap - a.export:GetWidth(), L.top)
end

function E.Actions(parent, opts)
    local a = { left = opts.left }
    a.export = UI.PanelButton(parent, TEXT.export, L.buttonH, function(self)
        opts.onExport(self)
    end)
    a.delete = UI.PanelButton(parent, TEXT.delete, L.buttonH, function(self)
        opts.onDelete(self)
    end)
    function a.refresh()
        local ok, reason = UI.Usable(opts.canDelete)
        a.delete:SetEnabled(ok)
        UI.GreyWhy(a.delete, ok, reason, TEXT.delete)
        place(a)
    end
    if UI.OnFonts then
        UI:OnFonts(function()
            place(a)
        end)
    end
    place(a)
    return a
end

-- Deleting ------------------------------------------------------------------------------------------------------------

function E.Delete(opts)
    return UI.Confirm({
        text = opts.text,
        detail = opts.detail,
        accept = TEXT.accept,
        cancel = TEXT.keep,
        danger = true,
        onAccept = function()
            local taken = opts.take()
            if taken == nil then
                return
            end
            UI.UndoToast({
                text = opts.done,
                owner = opts.owner,
                onUndo = function()
                    opts.restore(taken)
                end,
            })
        end,
    })
end
