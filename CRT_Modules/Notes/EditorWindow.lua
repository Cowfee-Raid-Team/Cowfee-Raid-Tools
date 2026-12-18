local ADDON, CRT = ...

-- The pop-out note editor: a note's assignments as rows of names, changed by drag and drop, opened from Raid Notes
-- (the Pop out editor buttons by the Note text and the Personal note). Left, the note's lines in their own order
-- (Notes/EditModel.lua); right, a palette: Search, Players from (the current group, the note's invite list or a
-- saved Raid Groups layout, Alex 2026-10-21), the players, General, Groups and Classes. Only the
-- assignment lines ("Label: names") and the invite list (players only) take names; the timed lines are shown
-- dimmed under a Timers heading and never change (Alex, 2026-10-21). Drag a chip onto a row to add it, a row's
-- chip onto another row to move it, x removes it; with Quick fill on, click a row, then click chips to add them. Raw text shows the note as it will be saved. Only names change: Save writes the
-- raw text through Notes:UpdateRaw (Notes:SetPersonal for the personal note), so sharing works as before.
--   Editor.Open({ id = noteId }) or Editor.Open({ personal = true })
-- A raid note opens read-only for anyone who can't change it (Notes:CanEditRaid); a personal note never is. A drag
-- is the mouse's own: OnMouseDown on a chip, a driver frame's OnUpdate that starts it past a few pixels and moves
-- the ghost, OnMouseUp to drop it on the row under the mouse; Escape cancels it. Closing with unsaved changes asks
-- first. History in the title bar opens the note's earlier versions (Notes/HistoryWindow.lua). Push note saves, then
-- shares the note as Notes > Share to raid does (CRT.NotesPage.ShareNote); greyed, saying why, when it can't.
-- Timer lines that list the same players as an assignment line follow it (Notes/EditorLinks.lua, Notes/Links.lua):
-- a change to the line's names is written on them too, and a banner over the rows offers to link them.
-- The raid note's kick block (Interrupts/NoteBlock.lua) shows as its "Kick order" heading and a row per group, the same
-- rows: each chip numbered with its kick, a drop at a chip takes its place, a full group refuses (the status line says
-- why). Saving it, Interrupts' lists for that boss follow (NoteBlock's Saved).
-- Add assignment (Notes/EditorAssign.lua) shows an assignment block in place of the rows, the same as the Mech Alerts
-- Assign tab's, with timers from one of the boss's mechanics, typed, or none; the palette drags onto its rows then.
-- The note check (Notes/EditorCheck.lua, Notes/Check.lua) is a banner under those: double callouts and lines for
-- players no row lists, with Remove old lines.
-- A timed line can be deleted (Notes/EditorLines.lua): right-click it for Delete line or Delete all lines like it; click,
-- Shift-click and Ctrl-click select lines for Delete selected in the footer.
-- Undo and Redo (Notes/EditorUndo.lua), in the title bar left of History, and Ctrl+Z / Ctrl+Y step through every change
-- made before Save: each Refresh takes a changed text as a step, named by the action first (Editor.Step).

local Notes = CRT.Notes
local Model = CRT.NoteEditModel
local UI = CRT.UI
local Palette = CRT.NotePalette

local Editor = {}
CRT.NoteEditor = Editor

-- The timer links (Notes/EditorLinks.lua, loaded after this file), or nil without them.
local function links()
    return CRT.NoteEditorLinks
end

-- Add assignment (Notes/EditorAssign.lua, loaded after this file), or nil without it.
local function assign()
    return CRT.NoteEditorAssign
end

-- The note check's banner (Notes/EditorCheck.lua, loaded after this file), or nil without it.
local function noteCheck()
    return CRT.NoteEditorCheck
end

-- Deleting timed lines (Notes/EditorLines.lua, loaded after this file), or nil without it.
local function lines()
    return CRT.NoteEditorLines
end

-- Undo and Redo (Notes/EditorUndo.lua, loaded after this file), or nil without them.
local function undo()
    return CRT.NoteEditorUndo
end

-- Names the next change for Undo's list ("Delete 3 lines": Notes/EditorUndo.lua's TEXT[kind], formatted with the rest).
function Editor.Step(kind, ...)
    local u = undo()
    if u then
        u.Label(kind, ...)
    end
end

-- A name as a step names it: without its realm (names are shown without realms, #1297).
local function shortName(name)
    return CRT.ShortName and CRT.ShortName(name or "") or (name or "")
end

-- The same for typing: burst { key, first, last } joins typing in the same box that pauses no longer than a moment.
function Editor.StepTyping(burst, kind, ...)
    local u = undo()
    if u then
        u.Label(kind, ...)
        u.Typing(burst)
    end
end

-- Some keys below format two or more values (%s, %d) in a fixed order: a translation keeps that order (see Locale.lua).
local TEXT = CRT.Locale("Notes.EditorWindow", {
    title = "Note editor: %s",
    personalTitle = "Personal note editor",
    untitled = "Note",
    quickFill = "Quick fill",
    addAssignment = "Add assignment",
    rawText = "Raw text",
    hideRaw = "Hide raw text",
    save = "Save",
    push = "Push note",
    pushTip = "Saves your changes, then shares the note the same way as Share to raid on the Raid Notes page, to its Send to choice.",
    pushPersonal = "A personal note is your own. It isn't shared.",
    pushBusy = "Notes can't be shared in combat or during a boss fight.",
    pushGone = "This note was deleted, so there is nothing to share.",
    roster = "Send my roster with the note",
    rosterHelpTitle = "Send my roster",
    rosterHelp = "Push note and Share to raid also send your active Raid Groups layout, so everyone runs with the same "
        .. "group and their Late Tracker expects the same people. Raiders get it as their active group, named "
        .. "\"<layout> (from <you>)\", and it opens on their Raid Groups page.\n\n"
        .. "It goes on every share, even unchanged, so a raider who opened another layout is switched back. A raider "
        .. "with unsaved changes in their grid keeps them; it only becomes their active group.\n\n"
        .. "While you lead the group, your own roster is never replaced: you take no roster from anyone, assistants "
        .. "included.",
    close = CLOSE or "Close",
    unsaved = "Unsaved changes.",
    saved = "Saved.",
    personalSaved = "Personal note saved.",
    gone = "This note was deleted, so there is nothing to save it to.",
    changed = "This note changed since you opened it. Close the editor and open it again.",
    otherOpen = "Save or close the note editor first.",
    history = "History (%d)",
    historyTitle = "History",
    historyTip = "The note's last 5 earlier versions: when, how and who changed them. Compare one with the note now, or restore it.",
    -- why a greyed control can't be used (UX rule 5), on its tooltip
    noHistoryWhy = "No earlier version of this note is saved yet.",
    noChangesWhy = "Nothing to save: the note has no changes.",
    rawWhy = "Press Done on the assignment first.",
    spell = "Spell %s",
    invite = "Invite list (%d):",
    timers = "Timers (from the note; right-click one to delete it)",
    discard = "Close the note editor without saving your changes?",
    discardButton = "Discard",
    helpTitle = "Note editor",
    help = {
        "Drag a player, role, group or class from the right onto an assignment line (\"Label: names\") to add "
            .. "it. Drag a name from one line to another to move it. Click x to remove it. Escape cancels a drag.\n\n"
            .. "The invite list takes players only. Removing a player leaves their slot empty, so the others keep "
            .. "their groups.",
        { "Quick fill", "click a line, then click names on the right to add them to it." },
        { "Players from", "picks the players listed on the right: your current group, this note's invite list, or a "
            .. "saved Raid Groups layout. A note linked to a layout shows that layout first, and picks it when you're "
            .. "not in a group." },
        "Timers are shown as the note has them and can't be changed here, except that a timer line listing the "
            .. "same players as an assignment line follows it: change the line's names and the timer line gets them "
            .. "too. Only names change.",
        { "Delete timers", "right-click a timer line to delete it, or every line with the same players and text. Click "
            .. "a line to select it, Shift-click to select a range, Ctrl-click to add or remove one, then Delete "
            .. "selected. Nothing is saved until Save." },
        { "Raw text", "shows the note as it will be saved." },
        { "Undo", "Undo and Redo in the title bar, or Ctrl+Z and Ctrl+Y, step back and forward through your changes. "
            .. "Save, Push note or closing the editor clears them." },
        { "Add assignment", "adds a heading and rows of players, with timer lines from one of the boss's mechanics, "
            .. "typed times, or none. Click a row of an assignment first to change that one." },
    },
    kickHelpTitle = "Kick order",
    kickHelp = "The raid note's kick list, one row per group. The number on a name is its kick.\n\n"
        .. "Drag players onto a group. Drop a name on another name to put it there. A group takes as many names as "
        .. "it has kicks.\n\nSave, and the Interrupts lists for this boss follow.",
    kickChip = "%d %s",
})

local L = {
    width = 900, height = 580, minWidth = 680, minHeight = 420,
    paletteW = 270, gap = 10, footerH = 28, rawH = 150,
    minRows = 66, -- the rows keep this much room under the banners (three rows), whatever the window's size
    rosterH = 26, -- Send my roster with the note, at the foot of the palette's column over Push note
    rowGap = 4, timeW = 36, phaseW = 32, infoH = 18, timerAlpha = 0.5, headingH = 20, blankH = 8,
}
-- a chip's height and the palette's sizes: Notes/Palette.lua's (L.chipH below)
L.chipH = Palette.L.chipH

local POPUP = "COWFEE_RAID_TOOLS_NOTE_EDITOR_UNSAVED"
local BACKDROP = { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 }

-- The editor's state: the window and its parts, the session (Model.New) and where it came from. playersFrom: where
-- the palette's Players come from (Model.SOURCE_GROUP, Model.SOURCE_INVITE or a layout's id); picked: the choice
-- made in the dropdown for each note ("personal" for the personal note), kept until the game is reloaded.
local W = { rowFrames = {}, paletteChips = {}, headings = {}, picked = {} }
Editor.state = W

-- What the editor holds: the note's record (nil for the personal note, or once deleted), its saved text, and
-- whether it may be changed.
local function sourceText()
    if W.source.personal then
        return Notes:Personal(), true
    end
    local record = Notes:Get(W.source.id)
    if not record then
        return nil, false
    end
    if record.personal then
        return record.raw or "", true
    end
    return record.raw or "", (Notes:CanEditRaid()) and true or false
end

local function readOnly()
    return W.session == nil or W.session.readOnly
end

-- Rows -------------------------------------------------------------------------------------------------------------

local function rowFrame(i)
    local f = W.rowFrames[i]
    if f then
        return f
    end
    f = Palette.MakeRow(W.rowsChild) -- the shared group row: its box, f.label and f.chips
    f.time = f:CreateFontString(nil, "OVERLAY", "CRTFontDisableSmall")
    f.time:SetPoint("TOPLEFT", 4, -3)
    f.phase = f:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    f.phase:SetPoint("TOPLEFT", 4 + L.timeW, -3)
    f.swatch = f:CreateTexture(nil, "ARTWORK")
    f.swatch:SetSize(10, 10)
    f.info = f:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    f.info:SetJustifyH("LEFT")
    f.info:SetWordWrap(false)
    f.display = f:CreateFontString(nil, "OVERLAY", "CRTFontDisableSmall")
    f.display:SetPoint("TOPRIGHT", -4, -3)
    f.heading = f:CreateFontString(nil, "OVERLAY", "CRTFontNormal")
    f.heading:SetPoint("TOPLEFT", 4, -2)
    f.heading:SetJustifyH("LEFT")
    f.heading:SetWordWrap(false)
    f:SetScript("OnMouseDown", function(self, button)
        -- a timed line: selected or deleted (Notes/EditorLines.lua)
        if self.kind == "timer" then
            if lines() and W.session then
                lines().Click(self, button)
            end
            return
        end
        -- Quick fill: a click on a line selects it for the palette's clicks
        if W.session and W.session.quickFill then
            W.session:Select(self.index)
            Editor.DrawRows()
        end
    end)
    W.rowFrames[i] = f
    return f
end

-- The text a timer row shows after its phase: its names, then the spell's name (or its ID until the game has it)
-- and its text. Shown only: a timed line is never changed here.
local function timerInfo(row)
    local t = row.timer
    local out = t.text or ""
    if t.kind == "spell" then
        local info = Notes:SpellInfo(t.spellId)
        local name = info and info.name or string.format(TEXT.spell, tostring(t.spellId))
        out = (out ~= "") and (name .. " - " .. out) or name
    end
    if row.tags and #row.tags > 0 then
        out = table.concat(CRT.NoteParser.JoinClassWords(row.tags), ", ") .. "  " .. out
    end
    return CRT.MarkerText(out)
end

local function rowChips(f, i, row, x0, width, y0)
    local names = W.session:Names(i)
    local editable = W.session:Editable(i)
    local entries = {}
    for k, name in ipairs(names) do
        -- a player's class, else the class a class name names ("Demon Hunter")
        local class = (W.classOf and W.classOf(name)) or CRT.NoteParser.ClassOf(name)
        -- a kick row's chip carries its kick number
        local label = row.kind == "kick" and string.format(TEXT.kickChip, k, name) or name
        entries[k] = { label = label, class = class, token = name, source = { row = i, index = k }, removable = editable }
    end
    return Palette.RowChips(f, W.drag, entries, x0, width, y0)
end

-- The (?) right of the kick block's heading, made the first time a row frame shows it.
local function kickHelp(f, show)
    W.kickHelps = W.kickHelps or {} -- by row frame
    local help = W.kickHelps[f]
    if show and not help then
        help = UI.HelpRight(f.heading, TEXT.kickHelpTitle, TEXT.kickHelp) -- it follows the heading's text
        W.kickHelps[f] = help
    end
    if help then
        help:SetShown(show)
    end
end

-- A kick row's label: its raid marker's icon, then its group's label.
local function kickLabel(row)
    local icon = row.marker and CRT.InterruptNote and CRT.InterruptNote.Icon(row.marker, 14) or ""
    return (icon ~= "" and (icon .. " ") or "") .. row.label .. ":"
end

-- A name of a ready check row in its class colour: a player's class, else the class a class name names. Not a theme
-- colour: the game's class colours, as the rendered note has them.
local function paintName(name)
    local class = (W.classOf and W.classOf(name)) or CRT.NoteParser.ClassOf(name)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    return (c and c.colorStr) and ("|c" .. c.colorStr .. name .. "|r") or name
end

-- Lays row i out for its kind and returns its height.
local function drawRow(f, i, row, width)
    for _, part in ipairs({ f.time, f.phase, f.swatch, f.info, f.display, f.label, f.heading }) do
        part:Hide()
    end
    f.index, f.kind = i, row.kind
    local el = links()
    if el then
        el.Clear(f) -- its tag and hover, set again below for its kind
    end
    -- a timed line takes clicks to be selected or deleted (Notes/EditorLines.lua), never a drop
    f:EnableMouse(row.editable == true or (row.kind == "timer" and lines() ~= nil))
    local kind = row.kind
    -- a timed line is shown dimmed, under the Timers heading: no drop target, nothing to drag or remove
    f:SetAlpha(kind == "timer" and L.timerAlpha or 1)
    kickHelp(f, row.kicks == true)
    if kind ~= "label" and kind ~= "invite" and kind ~= "kick" then
        for _, chip in ipairs(f.chips) do
            chip:Hide()
        end
    end
    local height
    if kind == "timer" then
        f.time:SetText(row.time)
        f.phase:SetText("P" .. row.ph)
        f.time:Show()
        f.phase:Show()
        local x = 4 + L.timeW + L.phaseW
        if row.timer.color then
            local c = row.timer.color
            f.swatch:SetColorTexture(c[1] or 1, c[2] or 1, c[3] or 1, 1) -- not a theme colour: the line's colors:
            f.swatch:ClearAllPoints()
            f.swatch:SetPoint("TOPLEFT", x, -5)
            f.swatch:Show()
            x = x + 14
        end
        local right = 4
        if row.display then
            f.display:SetText(row.display)
            f.display:Show()
            right = right + math.ceil(f.display:GetStringWidth() or 0) + 6
        end
        f.info:ClearAllPoints()
        f.info:SetPoint("TOPLEFT", x, -3)
        f.info:SetWidth(math.max(20, width - x - right))
        f.info:SetText(timerInfo(row))
        f.info:Show()
        if el then
            el.TimerRow(f, i) -- the row it follows, on hover
        end
        height = L.infoH
    elseif kind == "kick" then
        local w = Palette.RowLabel(f, kickLabel(row), width)
        height = rowChips(f, i, row, Palette.RowChipsX(w), width - 4, 2) + L.rowGap
    elseif kind == "label" or kind == "invite" then
        local w = Palette.RowLabel(f, kind == "invite" and string.format(TEXT.invite, #W.session:Names(i)) or (CRT.MarkerText(row.label) .. ":"), width)
        -- how many timer lines follow it, right of the label
        local tagW = (el and kind == "label") and el.LabelTag(f, i, 4 + w + 6) or 0
        height = rowChips(f, i, row, Palette.RowChipsX(w, tagW), width - 4, 2) + L.rowGap
    else
        if kind == "blank" then
            height = L.blankH
        else
            local text = row.text or ""
            if row.ready then
                -- a ready check line (Parse.lua's ReadyLine): "Ready check: <names> - <text>", its names class coloured
                text = Model.ReadyText(row.ready, paintName)
            end
            local font = "CRTFontDisableSmall"
            if kind == "heading" or kind == "header" then
                font = "CRTFontNormal"
            end
            f.heading:SetFontObject(_G[font] or font)
            f.heading:SetWidth(width - 8)
            f.heading:SetText(CRT.MarkerText(text))
            if kind == "heading" or kind == "header" then
                f.heading:SetTextColor(UI.Color("heading"))
            else
                f.heading:SetTextColor(UI.Color("muted"))
            end
            f.heading:Show()
            height = L.headingH
        end
    end
    -- an editable row is a drop target: a box, its edge the heading colour when selected for Quick fill
    Palette.PaintRow(f, row.editable, W.session.selected == i)
    if kind == "timer" and lines() then
        lines().Paint(f, i) -- selected for Delete selected: tinted
    end
    return height
end

function Editor.DrawRows()
    if not W.session then
        return
    end
    if W.press then
        Editor.CancelDrag() -- its chip may be filled with another name
    end
    local width = W.rowsWidth or 400
    local y = 0
    -- the Timers heading, over the first timed line: they show what the note has, never changed here
    if not W.timerHeading then
        W.timerHeading = W.rowsChild:CreateFontString(nil, "OVERLAY", "CRTFontNormal")
    end
    W.timerHeading:Hide()
    -- in the order they show: a kick block's groups with no line yet before its end line (Model's Order)
    for _, i in ipairs(W.session:Order()) do
        local row = W.session.rows[i]
        if row.kind == "timer" and not W.timerHeading:IsShown() then
            W.timerHeading:ClearAllPoints()
            W.timerHeading:SetPoint("TOPLEFT", 4, -(y + 2))
            W.timerHeading:SetText(TEXT.timers)
            W.timerHeading:SetTextColor(UI.Color("muted"))
            W.timerHeading:Show()
            y = y + L.headingH
        end
        local f = rowFrame(i)
        local h = drawRow(f, i, row, width)
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", 0, -y)
        f:SetSize(width, h)
        f:Show()
        y = y + h + (row.editable and 2 or 0)
    end
    for i = #W.session.rows + 1, #W.rowFrames do
        W.rowFrames[i]:Hide()
    end
    W.rowsChild:SetHeight(math.max(1, y))
end

-- The palette ------------------------------------------------------------------------------------------------------
-- The note editor's own palette, drawn by Notes/Palette.lua (shared with the Mech Alerts Assign tab).

-- The layout that is the open note's roster (Notes:RosterLayout: the sender's for a shared note, else the one its
-- invite list became on import), if it still exists.
local function linkedLayout()
    if not W.source or W.source.personal then
        return nil
    end
    local id = Notes.RosterLayout and Notes:RosterLayout(Notes:Get(W.source.id)) or nil
    return Palette.FindLayout(id) and id or nil
end

local function pickKey()
    return W.source and (W.source.personal and "personal" or W.source.id)
end

-- The choices of the Players from dropdown (Model.Sources); the personal note has no invite list.
local function sourceChoices()
    return Palette.Choices(linkedLayout(), W.source and W.source.personal)
end

local function validSource(from)
    return Palette.ValidSource(from, W.source and W.source.personal)
end

-- Where the Players come from for the open note, worked out once as it opens: the choice made for it, else its
-- linked layout when you're not in a group, else the current group.
local function openSource()
    local key = pickKey()
    local from = key ~= nil and W.picked[key] or nil
    if not validSource(from) then
        if key ~= nil then
            W.picked[key] = nil
        end
        from = Model.DefaultSource(linkedLayout(), IsInGroup and IsInGroup() or false)
    end
    W.playersFrom = from
end

-- A layout changed: the source stays as it is unless it was a layout deleted since, which falls back as on opening.
local function keepSource()
    if not validSource(W.playersFrom) then
        openSource()
    end
end

-- The palette's players from the source picked (the invite list as the session has it now).
local function sourceRoster()
    local from = W.playersFrom or Model.SOURCE_GROUP
    if from ~= Model.SOURCE_GROUP then
        W.classOf = Palette.ClassLookup()
    end
    return Palette.Roster(from, function()
        return W.session and W.session:InviteNames() or {}
    end, W.classOf)
end

function Editor.DrawPalette()
    if W.press then
        Editor.CancelDrag() -- its chip is about to be filled with another entry
    end
    Palette.Draw(W, sourceRoster(), Palette.InnerWidth(L.paletteW))
end

-- Drag and drop ----------------------------------------------------------------------------------------------------

-- The row under the mouse that takes names, or nil (outside the rows' scroll area there is none).
local function rowAndChip()
    return Palette.RowUnderMouse(W.rowsScroll, W.rowFrames, function(r)
        return W.session.rows[r] ~= nil and W.session.rows[r].editable
    end)
end

local function rowUnderMouse()
    return (rowAndChip()) -- the row only: a drop lands at its end, or (a kick row) at the chip under the mouse
end

-- A drop or a click a kick row refused, for the status line (Refresh); gone at the next change.
local function refused(why)
    W.refused = why
end

local function highlight(target)
    for i, f in ipairs(W.rowFrames) do
        local row = W.session and W.session.rows[i]
        if row and row.editable and f:IsShown() then
            Palette.HighlightRow(f, i == target)
        end
    end
end

function Editor.CancelDrag()
    if W.drag then
        W.drag:Cancel()
    end
end

-- The palette lists the invite list as it is now: drawn again when the session's names change.
local function followInvite()
    if W.playersFrom == Model.SOURCE_INVITE then
        Editor.DrawPalette()
    end
end

-- After a change made in place (a drop, a click, an x): a kick block changed in place is written whole from its rows
-- (Session:Text), which can add or drop lines, so the session's line numbers no longer match its text. A new session
-- over that text then, so a timed line's row is its line again (Notes/EditorLines.lua deletes by line number).
function Editor.Resync()
    local s = W.session
    if s and not s.readOnly and s:KickNames() then
        Editor.ApplyText(s:Text())
        return true
    end
    return false
end

local function changed()
    Editor.Resync()
    Editor.Refresh()
    followInvite()
end

-- A change to the session's names (fn returns whether it changed any), with the timer lines that follow a changed
-- row given its new names.
local function edit(fn)
    local el = links()
    if el then
        return el.Edit(fn)
    end
    return fn()
end

-- The drag of the editor's chips (Notes/Palette.lua): onto the rows, through the session; while Add assignment is
-- open, onto its block's rows instead (Notes/AssignBlock.lua's handlers, W.assignDrag).
local function makeDrag()
    local rows = {
        readOnly = readOnly,
        begin = function(source)
            return W.session:BeginDrag(source)
        end,
        target = rowUnderMouse,
        highlight = highlight,
        cancel = function()
            if W.session then
                W.session:CancelDrag()
            end
        end,
        drop = function(source, target)
            -- drawn again either way, so a refused drop leaves nothing half shown
            local row, at = rowAndChip()
            local why
            if source and source.row then
                Editor.Step("move", shortName(W.session:Names(source.row)[source.index]))
            elseif source then
                Editor.Step("add", shortName(source.token))
            end
            edit(function()
                local ok, no = W.session:Drop(target, row == target and at or nil)
                why = no
                return ok
            end)
            refused(why)
            changed()
        end,
        click = function(source)
            if source.token then
                local why
                Editor.Step("add", shortName(source.token))
                local ok = edit(function()
                    local added, no = W.session:PaletteClick(source.token, source.kind, source.full)
                    why = no
                    return added
                end)
                refused(why)
                if ok or why then
                    changed()
                end
            elseif W.session.quickFill then
                W.session:Select(source.row)
                Editor.DrawRows()
            end
        end,
        remove = function(chip)
            local src = chip.source
            if src and src.row and W.session then
                Editor.Step("remove", shortName(W.session:Names(src.row)[src.index]))
            end
            if src and src.row and W.session and edit(function()
                return W.session:Remove(src.row, src.index)
            end) then
                refused(nil)
                changed()
            end
        end,
    }
    Palette.Drag(W, setmetatable({}, {
        __index = function(_, k)
            local o = (W.assignOn and W.assignDrag) or rows
            return o[k]
        end,
    }))
end

-- Refresh, save, close ---------------------------------------------------------------------------------------------

local layoutLeft -- the rows, the banner over them and the raw text under them (below)
local layoutBanners -- the banners over the rows, within the room they have (below)

-- Send my roster with the note (CRTDB.notes.pushRoster, on unless turned off)
local function rosterOn()
    return CRT.db.notes.pushRoster ~= false
end

-- Whether Push note can share the open note, and why not: never a personal note, nor in combat or a boss fight
-- (Notes.Busy, or the moment one starts: W.fight, set by the window's events), nor when CRT can't share
-- (Comm:CanShare: not in a group, not the leader or an assistant, a share still running).
local function canPush()
    local record = W.source and not W.source.personal and Notes:Get(W.source.id)
    if not record then
        return false, (W.source and not W.source.personal) and TEXT.pushGone or TEXT.pushPersonal
    end
    if record.personal then
        return false, TEXT.pushPersonal
    end
    if W.fight or Notes.Busy() then
        return false, TEXT.pushBusy
    end
    local Comm = CRT.NoteComm
    if Comm and Comm.CanShare then
        local ok, why = Comm:CanShare()
        if not ok then
            return false, why
        end
    end
    return CRT.NotesPage ~= nil and CRT.NotesPage.ShareNote ~= nil
end
Editor.CanPush = canPush

-- Push note greyed, its reason kept for its tooltip.
local function refreshPush()
    local b = W.push
    if not b then
        return
    end
    local ok, why = canPush()
    b:SetEnabled(ok)
    W.pushWhy = not ok and why or nil
end

-- Everything that follows the session: the rows, the raw text, Save and the status line.
function Editor.Refresh()
    if not (W.window and W.session) then
        return
    end
    if undo() then
        undo().Track() -- a changed text is a step to undo
    end
    W.classOf = CRT.NoteRender and CRT.NoteRender.SharedLookup and CRT.NoteRender.SharedLookup() or nil
    -- from the window's own size (set by UI.Window), which is known before the layout runs
    local inset = UI.WINDOW_DEFAULTS and UI.WINDOW_DEFAULTS.inset or 8
    local width = (W.window:GetWidth() or L.width) - 2 * inset - L.paletteW - L.gap - UI.ScrollGutter()
    W.rowsWidth = math.max(200, width)
    W.rowsChild:SetWidth(W.rowsWidth)
    -- the banners over the rows, before the rows that show them
    layoutBanners()
    layoutLeft()
    Editor.DrawRows()
    if W.assignOn and assign() then
        assign().Refresh()
    end
    local text = W.session:Text()
    if W.raw:GetText() ~= text then
        W.raw:SetText(text)
    end
    local dirty = W.session:Dirty()
    -- greyed controls say why (UX rule 5): a raid note you can't change says Notes:CanEditRaid's reason
    local locked = readOnly()
    local _, lockedWhy = Notes:CanEditRaid()
    lockedWhy = locked and lockedWhy or nil
    W.save:SetEnabled(dirty and not locked)
    UI.GreyWhy(W.save, dirty and not locked, lockedWhy or TEXT.noChangesWhy, TEXT.save)
    W.quick:SetEnabled(not locked)
    UI.GreyWhy(W.quick, not locked, lockedWhy, TEXT.quickFill, nil, W.quickText)
    W.quick:SetChecked(W.session.quickFill)
    if W.assignButton then
        W.assignButton:SetEnabled(not locked or W.assignOn == true)
        UI.GreyWhy(W.assignButton, not locked or W.assignOn == true, lockedWhy, TEXT.addAssignment)
    end
    -- Raw text can't show while Add assignment holds the left side: greyed until Done
    W.rawButton:SetEnabled(not W.assignOn)
    UI.GreyWhy(W.rawButton, not W.assignOn, TEXT.rawWhy, W.rawButton:GetText())
    -- Delete selected, left of Add assignment while lines are selected; the status line ends before it
    local del = lines() and W.deleteButton and lines().RefreshButton()
    W.status:SetPoint("RIGHT", del and W.deleteButton or W.assignButton, "LEFT", -8, 0)
    W.roster:SetChecked(rosterOn())
    refreshPush()
    if undo() then
        undo().Refresh()
    end
    local status = ""
    if W.notice then
        status = W.notice
    elseif W.refused then
        status = UI.WarnText(W.refused)
    elseif readOnly() and not W.source.personal then
        local _, why = Notes:CanEditRaid()
        status = UI.WarnText(why or "")
    elseif dirty then
        status = UI.WarnText(TEXT.unsaved)
    elseif W.rosterStatus then
        status = W.rosterStatus -- whether the last push sent the roster, and why not
    end
    W.status:SetText(status)
end

-- The banners over the rows: the timer links (Link), under it Add assignment's (group lists that could be Assign
-- blocks), under them the note check. They stack while they fit; past the room the rows need (L.minRows, and the raw
-- text box under them when it shows), the note check takes its one-line form, then the Link banner its short form
-- (title and buttons), then the note check waits, then Add assignment's banner, until there is room (Not now on one
-- above, Raw text hidden, a bigger window). The Link banner always shows when it has something to say.
function layoutBanners()
    local width = W.rowsWidth + UI.ScrollGutter()
    local el, ea, ec = links(), assign(), noteCheck()
    local h = W.left and W.left:GetHeight()
    local room = math.huge
    if type(h) == "number" and h > 0 then
        room = h - L.minRows - (W.rawShown and (L.rawH + 6) or 0)
    end
    local mode = {}
    -- the links and group lists are worked out once (the first stack); the next ones only draw again
    local function stack(again)
        local y = el and el.Refresh(width, mode.linkShort, again) or 0
        if ea then
            y = y + ea.RefreshBanner(width, y, mode.noAssign, again)
        end
        if ec then
            y = y + ec.RefreshBanner(width, y, mode.checkShort, mode.noCheck)
        end
        return y
    end
    local y = stack()
    for _, step in ipairs({ "checkShort", "linkShort", "noCheck", "noAssign" }) do
        if y <= room then
            break
        end
        mode[step] = true
        y = stack(true)
    end
    W.bannerH = y
end

function layoutLeft()
    -- Add assignment open: its block in place of the rows, the banner and the raw text
    if W.assignFrame then
        W.assignFrame:SetShown(W.assignOn == true)
    end
    W.rowsScroll:SetShown(not W.assignOn)
    if W.assignOn then
        W.rawBox:Hide()
        if W.banner then
            W.banner:Hide()
        end
        W.rawButton:SetText(W.rawShown and TEXT.hideRaw or TEXT.rawText)
        return
    end
    W.rowsScroll:ClearAllPoints()
    W.rowsScroll:SetPoint("TOPLEFT", 0, -(W.bannerH or 0)) -- under the Link banner when it shows
    if W.rawShown then
        W.rawBox:Show()
        W.rowsScroll:SetPoint("BOTTOMRIGHT", W.rawBox, "TOPRIGHT", -UI.ScrollGutter(), 6)
    else
        W.rawBox:Hide()
        W.rowsScroll:SetPoint("BOTTOMRIGHT", -UI.ScrollGutter(), 0)
    end
    W.rawButton:SetText(W.rawShown and TEXT.hideRaw or TEXT.rawText)
end

-- A new session over the saved text.
local function loadSession()
    local text, editable = sourceText()
    -- the note's record: its boss and difficulty name the kick block's groups when the text has no header
    -- players: whose realms come off the names already written when a row is written again (#1280)
    local record = not W.source.personal and Notes:Get(W.source.id) or nil
    W.session = Model.New(text or "", { markdown = W.source.personal, readOnly = not editable, boss = record,
        players = CRT.NoteParser.Players(record) })
    W.notice, W.refused = nil, nil
    if lines() then
        lines().Clear() -- a new session (opened, saved, changed from elsewhere): no lines selected
    end
    if undo() then
        undo().Reset() -- and nothing to undo
    end
    if W.source.personal then
        W.window.strip:SetTitle(TEXT.personalTitle)
    else
        local name = record and record.name or TEXT.untitled
        if record and record.difficulty then
            name = name .. " (" .. record.difficulty .. ")"
        end
        W.window.strip:SetTitle(string.format(TEXT.title, name))
    end
end

-- The session's text replaced by `text` (Add assignment's block, the note check's fixes), as a new session whose base
-- stays the saved text, so it shows unsaved until Save; Quick fill and the selected row kept.
function Editor.ApplyText(text)
    local s = W.session
    local quick, selected = s.quickFill, s.selected
    W.session = Model.New(text, { markdown = s.markdown, readOnly = s.readOnly, base = s.base, players = s.players,
        boss = s.boss }) -- the boss names the kick block's groups when the text has no header
    W.session:SetQuickFill(quick)
    W.session.selected = selected
end

function Editor.Save()
    local s = W.session
    if not s or readOnly() then
        return false
    end
    local text = s:Text()
    if W.source.personal then
        if Notes:Personal() ~= s.base then
            W.notice = UI.BadText(TEXT.changed)
            Editor.Refresh()
            return false
        end
        W.saving = true
        Notes:SetPersonal(text)
        if CRT.NoteAssign then
            CRT.NoteAssign.LinkAll("personal", text)
        end
        W.saving = false
        CRT:Print(TEXT.personalSaved)
    else
        local record = Notes:Get(W.source.id)
        if not record then
            W.notice = UI.BadText(TEXT.gone)
            Editor.Refresh()
            return false
        end
        if not record.personal then
            -- asked again at the click: you may have lost the right since it opened
            local allowed, why = Notes:CanEditRaid()
            if not allowed then
                CRT:Print(why)
                return false
            end
        end
        if (record.raw or "") ~= s.base then
            W.notice = UI.BadText(TEXT.changed)
            Editor.Refresh()
            return false
        end
        W.saving = true
        Notes:UpdateRaw(W.source.id, text)
        -- the assignment blocks' timer lines follow their rows once saved (Notes/Assign.lua)
        if CRT.NoteAssign then
            CRT.NoteAssign.LinkAll(W.source.id, text)
        end
        -- a changed kick block: Interrupts' lists for that boss follow it (Interrupts/NoteBlock.lua)
        if CRT.InterruptNote and CRT.InterruptNote.Saved then
            local ok, err = pcall(CRT.InterruptNote.Saved, W.source.id, s.base, text)
            if not ok and geterrorhandler then
                geterrorhandler()(err)
            end
        end
        W.saving = false
        CRT:Print(TEXT.saved)
    end
    local quick = s.quickFill
    loadSession()
    W.session:SetQuickFill(quick)
    Editor.Refresh()
    followInvite()
    return true
end

-- Push note: unsaved changes saved first (Save; a refused save stops it, its notice or the reason on the status
-- line), then the note shared the way Notes > Share to raid shares it (CRT.NotesPage.ShareNote). Asked again at the
-- click, as Save is. With Send my roster on, that share sends the active Raid Groups layout too (Groups/Share.lua);
-- the status line says whether it went. Returns whether the note was shared.
function Editor.Push()
    local ok, why = canPush()
    if not (ok and W.session) then
        refused(why)
        Editor.Refresh()
        return false
    end
    if W.session:Dirty() then
        if not Editor.Save() then
            if not W.notice then
                local _, no = Notes:CanEditRaid()
                refused(no)
                Editor.Refresh()
            end
            return false
        end
    end
    local sent, line = CRT.NotesPage.ShareNote(W.source.id)
    W.rosterStatus = line and (sent and UI.GoodText(line) or UI.WarnText(line)) or nil
    if undo() then
        undo().Reset() -- pushed: as Save, nothing to undo
    end
    Editor.Refresh()
    return true
end

-- A change from elsewhere (a share, the page, the Timeline, a promotion): an editor with nothing unsaved follows it.
local function onNotesChange()
    if W.saving or not (W.window and W.window:IsShown() and W.session) or W.session:Dirty() then
        return
    end
    local text, editable = sourceText()
    if text == nil then
        W.notice = UI.BadText(TEXT.gone)
        Editor.Refresh()
    elseif text ~= W.session.base or editable == W.session.readOnly then
        local quick = W.session.quickFill
        local before = W.restoring
        W.restoring = nil
        loadSession()
        -- History's restore, made while the editor showed this note: one step, its text before put back by Undo
        if before and undo() and editable and before ~= W.session:Text() then
            undo().Push(before, "restore")
        end
        W.session:SetQuickFill(quick and editable)
        Editor.Refresh()
        followInvite()
    end
end

-- History restores a version of note id (Notes/HistoryWindow.lua calls it just before, and with nil just after): while
-- the editor shows that note with nothing unsaved, the text before is kept for Undo (onNotesChange).
function Editor.Restoring(id)
    local s = W.session
    W.restoring = nil
    if id ~= nil and s and not s.readOnly and W.window and W.window:IsShown() and W.source and not W.source.personal
        and W.source.id == id and not s:Dirty() then
        W.restoring = s:Text()
    end
end

local function onHide(win)
    Editor.CancelDrag()
    local closed = W.discarding or not (W.session and W.session:Dirty())
    if undo() then
        undo().Hidden(closed) -- closed for good: nothing to undo; asking first: the steps stay
    end
    if closed then
        return
    end
    -- unsaved: back up at once, and ask, the question lifted over the editor (UI.LiftOver)
    if not StaticPopupDialogs[POPUP] then
        StaticPopupDialogs[POPUP] = {
            text = TEXT.discard,
            button1 = TEXT.discardButton,
            button2 = CANCEL or "Cancel",
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
            preferredIndex = 3,
            OnAccept = function()
                Editor.Discard()
            end,
        }
    end
    C_Timer.After(0, function()
        win:Show()
        UI.LiftOver(UI.ShownPopup(StaticPopup_Show(POPUP), POPUP))
    end)
end

-- Closes the editor and drops what was not saved.
function Editor.Discard()
    W.discarding = true
    W.session = nil
    if undo() then
        undo().Reset()
    end
    if W.window then
        W.window:Hide()
    end
    W.discarding = false
end

-- Building ---------------------------------------------------------------------------------------------------------

local function buildPalette(c)
    local right = Palette.Build(c, W, {
        width = L.paletteW,
        names = { search = "CowfeeRaidToolsNoteEditorSearch", scroll = "CowfeeRaidToolsNoteEditorPalette" },
        onSearch = function()
            Editor.DrawPalette()
        end,
        choices = sourceChoices,
        get = function()
            return W.playersFrom
        end,
        set = function(key)
            local pick = pickKey()
            if pick ~= nil then
                W.picked[pick] = key
            end
            W.playersFrom = key
            Editor.DrawPalette()
            W.from.refresh()
        end,
    })
    right:SetPoint("TOPRIGHT", 0, 0)
    right:SetPoint("BOTTOMRIGHT", 0, L.footerH + 4 + L.rosterH)
    W.right = right
end

local function buildLeft(c)
    local left = CreateFrame("Frame", nil, c)
    left:SetPoint("TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMRIGHT", -(L.paletteW + L.gap), L.footerH + 4)
    W.left = left
    local el = links()
    if el then
        el.Build(left) -- the Link banner, at the top
    end
    if assign() then
        assign().Build(left) -- Add assignment's block, hidden until opened
    end
    if noteCheck() then
        noteCheck().Build(left) -- the note check's banner
    end
    local scroll = CreateFrame("ScrollFrame", "CowfeeRaidToolsNoteEditorRows", left, "UIPanelScrollFrameTemplate")
    UI:SkinScrollBar(scroll.ScrollBar)
    W.rowsChild = CreateFrame("Frame", nil, scroll)
    W.rowsChild:SetSize(400, 1)
    scroll:SetScrollChild(W.rowsChild)
    W.rowsScroll = scroll
    -- the raw text, as it will be saved: read-only, it can be selected and copied
    local box = CreateFrame("Frame", nil, left, "BackdropTemplate")
    box:SetBackdrop(BACKDROP)
    UI.Tint(box, "SetBackdropColor", "background", 0.6)
    UI.Tint(box, "SetBackdropBorderColor", "border")
    box:SetPoint("BOTTOMLEFT", 0, 0)
    box:SetPoint("BOTTOMRIGHT", 0, 0)
    box:SetHeight(L.rawH)
    local rawScroll = CreateFrame("ScrollFrame", "CowfeeRaidToolsNoteEditorRaw", box, "UIPanelScrollFrameTemplate")
    UI:SkinScrollBar(rawScroll.ScrollBar)
    rawScroll:SetPoint("TOPLEFT", 6, -6)
    rawScroll:SetPoint("BOTTOMRIGHT", -(4 + UI.ScrollGutter()), 6)
    local raw = CreateFrame("EditBox", nil, rawScroll)
    raw:SetMultiLine(true)
    raw:SetAutoFocus(false)
    raw:SetFontObject(_G.CRTFontEditSmall or CRTFontEdit)
    raw:SetWidth(400)
    raw:SetScript("OnTextChanged", function(self, user)
        if user and W.session and self:GetText() ~= W.session:Text() then
            self:SetText(W.session:Text())
        end
    end)
    raw:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    rawScroll:SetScrollChild(raw)
    W.raw, W.rawBox = raw, box
    box:SetScript("OnSizeChanged", function(self, w)
        raw:SetWidth(math.max(100, (w or 400) - 16 - UI.ScrollGutter()))
    end)
end

-- A skinned check box with its label right of it and the label's (?): the box and the label.
local function checkBox(c, label, helpTitle, help, onClick)
    local box = CreateFrame("CheckButton", nil, c, "UICheckButtonTemplate")
    box:SetSize(24, 24)
    UI:SkinCheckButton(box)
    box:SetScript("OnClick", onClick)
    local text = c:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    text:SetPoint("LEFT", box, "RIGHT", 2, 0)
    text:SetText(label)
    UI.HelpRight(text, helpTitle, help)
    return box, text
end

local function buildFooter(c)
    local quick, quickText = checkBox(c, TEXT.quickFill, TEXT.helpTitle, TEXT.help, function(self)
        if W.session then
            W.session:SetQuickFill(self:GetChecked())
            Editor.Refresh()
        end
    end)
    quick:SetPoint("BOTTOMLEFT", -2, 0)
    W.quick, W.quickText = quick, quickText
    -- Send my roster with the note: at the foot of the palette's column, over Push note
    W.roster = checkBox(c, TEXT.roster, TEXT.rosterHelpTitle, TEXT.rosterHelp, function(self)
        Notes:Set(nil, "pushRoster", self:GetChecked() and true or false)
    end)
    W.roster:SetPoint("BOTTOMLEFT", c, "BOTTOMRIGHT", -L.paletteW - 2, L.footerH + 2)
    W.close = UI.PanelButton(c, TEXT.close, 24, function()
        W.window:Hide()
    end)
    W.close:SetPoint("BOTTOMRIGHT", 0, 0)
    -- Push note, between Save and Close: greyed with the reason in its tooltip (refreshPush)
    W.push = UI.PanelButton(c, TEXT.push, 24, function()
        Editor.Push()
    end)
    W.push:SetPoint("RIGHT", W.close, "LEFT", -6, 0)
    if W.push.SetMotionScriptsWhileDisabled then
        W.push:SetMotionScriptsWhileDisabled(true) -- the tooltip says why while it is greyed
    end
    W.push:SetScript("OnEnter", function(self)
        UI.TooltipOwner(GameTooltip, self, "ANCHOR_TOP")
        GameTooltip:SetText(TEXT.push, 1, 1, 1)
        if W.pushWhy then
            UI.DisabledReason(GameTooltip, W.pushWhy) -- in red (UX rule 5)
        else
            GameTooltip:AddLine(TEXT.pushTip, 0.85, 0.85, 0.85, true)
        end
        GameTooltip:Show()
    end)
    W.push:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    W.save = UI.PanelButton(c, TEXT.save, 24, function()
        Editor.Save()
    end)
    W.save:SetPoint("RIGHT", W.push, "LEFT", -6, 0)
    W.rawButton = UI.PanelButton(c, TEXT.hideRaw, 24, function()
        W.rawShown = not W.rawShown
        layoutLeft()
        Editor.Refresh()
    end)
    W.rawButton:SetPoint("RIGHT", W.save, "LEFT", -6, 0)
    W.assignButton = UI.PanelButton(c, TEXT.addAssignment, 24, function()
        if assign() then
            assign().Toggle()
        end
    end)
    W.assignButton:SetPoint("RIGHT", W.rawButton, "LEFT", -6, 0)
    if lines() then
        W.deleteButton = lines().BuildButton(c) -- Delete selected, shown while timed lines are selected
        W.deleteButton:SetPoint("RIGHT", W.assignButton, "LEFT", -6, 0)
    end
    W.status = c:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    W.status:SetPoint("LEFT", quickText, "RIGHT", 30, 0)
    W.status:SetPoint("RIGHT", W.assignButton, "LEFT", -8, 0)
    W.status:SetJustifyH("LEFT")
    W.status:SetWordWrap(false)
    -- the status line is short in a narrow window: cut off, its whole text shows on hover
    local hover = CreateFrame("Frame", nil, c)
    hover:SetAllPoints(W.status)
    hover:EnableMouse(true)
    hover:SetScript("OnEnter", function(self)
        local text = W.status:GetText() or ""
        if text == "" or not (W.status.IsTruncated and W.status:IsTruncated()) then
            return
        end
        UI.TooltipOwner(GameTooltip, self, "ANCHOR_TOP")
        GameTooltip:SetText(text, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    hover:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    W.statusHover = hover
end

-- History in the title bar, left of Reset: the note's earlier versions (Notes/HistoryWindow.lua), the same
-- window as the Raid Notes page's History. Not on the personal note; greyed with no earlier version.
local function refreshHistory()
    local b = W.history
    if not b then
        return
    end
    local id = W.source and not W.source.personal and W.source.id
    b:SetShown(id ~= nil and id ~= false)
    local n = id and Notes:Get(id) and Notes:HistoryCount(id) or 0
    b:SetLabel(string.format(TEXT.history, n))
    b:SetEnabled(n > 0)
    UI.GreyWhy(b, n > 0, TEXT.noHistoryWhy, TEXT.historyTitle, TEXT.historyTip) -- says why it is greyed (UX rule 5)
end
Editor.RefreshHistory = refreshHistory

local function buildHistory(win)
    local b = UI.HeaderButton(win.strip, string.format(TEXT.history, 0), function()
        if W.source and not W.source.personal and CRT.NoteHistory then
            CRT.NoteHistory.Open(W.source.id)
        end
    end, { tipTitle = TEXT.historyTitle, tipText = TEXT.historyTip })
    b:SetPoint("RIGHT", win.reset or win.CloseButton, "LEFT", -4, 0)
    if b.SetMotionScriptsWhileDisabled then
        b:SetMotionScriptsWhileDisabled(true) -- greyed with no earlier version, its tooltip still says what it is
    end
    W.history = b
    Notes:OnChange(refreshHistory)
end

local function build()
    local win = UI.Window("CowfeeRaidToolsNoteEditor", {
        kind = "popout", title = TEXT.personalTitle, layer = "popups",
        saved = function()
            return CRT.db.notes.editor
        end,
        width = L.width, height = L.height, minWidth = L.minWidth, minHeight = L.minHeight,
    })
    W.window = win
    local c = win.content
    buildLeft(c)
    buildPalette(c)
    buildFooter(c)
    buildHistory(win)
    if undo() then
        undo().Build(win) -- Undo and Redo left of History, and the keys
    end
    makeDrag()
    layoutLeft()
    win.refresh = function() -- a theme switch repaints it (UI:RepaintTheme)
        Editor.Refresh()
        Editor.DrawPalette()
    end
    win:SetScript("OnHide", onHide)
    win:SetScript("OnSizeChanged", function()
        if win:IsShown() then
            Editor.Refresh()
        end
    end)
    win:RegisterEvent("GROUP_ROSTER_UPDATE")
    -- combat and a boss fight grey Push note from the moment they start (Notes.Busy may not say so yet), until they end
    for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "ENCOUNTER_START", "ENCOUNTER_END" }) do
        win:RegisterEvent(event)
    end
    -- the group changed: new players in the palette (when it lists the group), and a promotion (or demotion) unlocks
    -- (or locks) a clean editor
    win:SetScript("OnEvent", function(_, event)
        if event ~= "GROUP_ROSTER_UPDATE" then
            W.fight = event == "PLAYER_REGEN_DISABLED" or event == "ENCOUNTER_START"
            if undo() then
                undo().Combat(event) -- the keys let go in combat, taken back after
            end
            if win:IsShown() then
                refreshPush()
            end
        elseif win:IsShown() then
            if W.playersFrom == Model.SOURCE_GROUP then
                Editor.DrawPalette()
            end
            onNotesChange()
            refreshPush()
        end
    end)
    -- a layout saved, renamed, changed or deleted: the dropdown's choices, and the palette when it lists a layout
    if CRT.Groups and CRT.Groups.OnChange then
        CRT.Groups:OnChange(function()
            if not (win:IsShown() and W.session) then
                return
            end
            local before = W.playersFrom
            keepSource()
            W.from.refresh()
            if (before ~= Model.SOURCE_GROUP and before ~= Model.SOURCE_INVITE) or W.playersFrom ~= before then
                Editor.DrawPalette()
            end
        end)
    end
    UI:OnTheme(function()
        if win:IsShown() then
            win.refresh()
        end
    end)
    Notes:OnChange(onNotesChange)
    -- a share starting or ending (Notes/Comm.lua fires the notes' change): Push note follows
    Notes:OnChange(function()
        if win:IsShown() then
            refreshPush()
        end
    end)
end

-- source: { id = a note's id } or { personal = true } (the personal note).
function Editor.Open(source)
    if type(source) ~= "table" or not (source.personal or Notes:Get(source.id)) then
        return false
    end
    if not W.window then
        build()
    end
    local same = W.source and ((source.personal and W.source.personal) or (not source.personal and W.source.id == source.id))
    if W.session and W.session:Dirty() and W.window:IsShown() and not same then
        CRT:Print(TEXT.otherOpen)
        return false
    end
    if not (same and W.window:IsShown() and W.session) then
        W.assignOn = false -- another note: its rows first
        W.rosterStatus = nil
        W.source = { id = source.id, personal = source.personal and true or nil }
        loadSession()
        openSource() -- worked out once for this open; a layout edit later never changes it
    end
    W.from.refresh()
    refreshHistory()
    W.window:Show()
    if W.window.Raise then
        W.window:Raise()
    end
    Editor.Refresh()
    Editor.DrawPalette()
    return true
end

function Editor.IsShown()
    return W.window ~= nil and W.window:IsShown()
end
