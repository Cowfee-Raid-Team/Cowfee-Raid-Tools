local ADDON, CRT = ...

-- The Export tab of the Share reminders window (Timeline/ImportWindow.lua makes the window and its tabs). Edit Mode
-- style rows (UI.Dropdown, one label width): Boss (All bosses, in route order, or one), Difficulty (Normal/Heroic,
-- Mythic or Both) and For (Anyone, or a member of your group: their name is the line's tag, and your name in the
-- text becomes theirs). Under them a read-only box with the text (Timeline/ExportReminders.lua's Export.Text),
-- selected for Ctrl+C and written again when a choice changes, and a status line: how many reminders and bosses,
-- and how many were left out (they follow a boss ability). Then a divider, Send to (your group's members) with a
-- Send button and its own status line (Timeline/ShareReminders.lua's Share.Send and Share.OnStatus): the
-- reminders of the Boss and Difficulty picked go to that player, whatever For says.
-- The choices last for the session; nothing is saved.

local UI = CRT.UI

local T = {}
CRT.TimelineExportTab = T

-- Some keys below format two or more values (%s, %d) in a fixed order: a translation keeps that order (see Locale.lua).
local TEXT = CRT.Locale("Timeline.ExportTab", {
    boss = "Boss",
    allBosses = "All bosses",
    difficulty = "Difficulty",
    difficulties = { nh = "Normal/Heroic", mythic = "Mythic", both = "Both" },
    forWho = "For",
    anyone = "Anyone",
    forHelp = {
        { "Anyone", "the lines are for everyone who imports them." },
        { "A group member", "the lines are for that player, and your name in their text becomes theirs." },
    },
    copy = "%s, %s. Press Ctrl+C to copy.",
    leftOut = "%d left out: they follow a boss ability (Send keeps them).",
    noTime = "%d left out: no time.",
    none = "No reminders to export for that choice.",
    reminders = { "%d reminder", "%d reminders" },
    bosses = { "%d boss", "%d bosses" },
    sendTo = "Send to",
    send = "Send",
    sendHelp = "Sends your reminders for the Boss and Difficulty above to a group member who has CRT. They choose Accept or Decline. Reminders that follow a boss ability go too, and your name in their text becomes theirs. Not during combat or a boss fight.",
    noMembers = "No one in your group",
})
T.TEXT = TEXT

local ALL = "all"
local L = {
    labelW = 80, dropW = 240,
    codeH = 220, statusH = 30, gap = 6, buttonH = 22, buttonGap = 6, divider = 1,
}
L.rowH = UI.CONTROL_ROW_H or 32
T.L = L

-- boss: ALL or an encounter ID; difficulty: a key of Export.GROUPS; forWho: nil (anyone) or a member's full name;
-- sendTo: a member's full name; text: the box's text
local state = { boss = ALL, difficulty = "both", forWho = nil, sendTo = nil, text = "" }
local tab -- the built tab: its rows, box and lines

local function plural(pair, n)
    return (n == 1 and pair[1] or pair[2]):format(n)
end

local function setLine(fs, text, color)
    fs:SetText(color and UI.ColorText(text, color) or text)
end

local function Share()
    return CRT.ReminderShare
end

local function members()
    return Share() and Share().Members() or {}
end

-- The member a full name is, or nil (they left the group).
local function memberOf(full)
    return full and Share() and Share().Member(full) or nil
end

-- The choices as Export.Text and Export.Payload take them.
function T.Options()
    local m = memberOf(state.forWho)
    return { boss = state.boss ~= ALL and state.boss or nil, difficulty = state.difficulty,
        tag = m and m.name or nil, from = m and Share().MyName() or nil, to = m and m.name or nil }
end

-- The box and the status line from the choices; select (the player opened the tab, or changed a choice) selects
-- the text for Ctrl+C while the tab shows, so a redraw (a theme switch) never takes the keyboard.
local function writeText(select)
    local text, info = CRT.TimelineExport.Text(T.Options())
    state.text = text
    local edit = tab.code.edit
    edit:SetText(text)
    local parts = {}
    if info.reminders > 0 then
        parts[1] = TEXT.copy:format(plural(TEXT.reminders, info.reminders), plural(TEXT.bosses, info.bosses))
        if select and tab.pane:IsShown() then
            edit:SetFocus()
            edit:HighlightText()
        end
    else
        parts[1] = TEXT.none
    end
    if info.leftOut > 0 then
        parts[#parts + 1] = TEXT.leftOut:format(info.leftOut)
    end
    if info.noTime > 0 then
        parts[#parts + 1] = TEXT.noTime:format(info.noTime)
    end
    setLine(tab.status, table.concat(parts, " "), info.reminders == 0 and "warn" or nil)
    return info
end

local function paintSend()
    local ok = memberOf(state.sendTo) ~= nil
    tab.sendBtn:SetEnabled(ok)
end

-- Reads everything again: a member who left is no longer picked; the box, the dropdowns and Send. select: the tab
-- opened or a choice the player changed (writeText).
function T.Refresh(select)
    if not tab then
        return
    end
    if state.forWho and not memberOf(state.forWho) then
        state.forWho = nil
    end
    if state.sendTo and not memberOf(state.sendTo) then
        state.sendTo = nil
    end
    for _, row in ipairs({ tab.boss, tab.difficulty, tab.forWho, tab.sendTo }) do
        if row.refresh then
            row.refresh()
        end
    end
    writeText(select)
    paintSend()
    local text, color = Share().Status()
    setLine(tab.sendStatus, text, color)
end

local function bossOptions()
    local out = { { key = ALL, label = TEXT.allBosses } }
    local Bosses = CRT.Bosses
    for _, o in ipairs(Bosses and Bosses.Options and Bosses:Options() or {}) do
        out[#out + 1] = o
    end
    return out
end

local function difficultyOptions()
    local out = {}
    for _, key in ipairs({ "nh", "mythic", "both" }) do
        out[#out + 1] = { key = key, label = TEXT.difficulties[key] }
    end
    return out
end

-- Your group's members but you, as dropdown choices (no realm shown); first, when given, a choice of its own.
local function memberOptions(first)
    local out = { first }
    for _, m in ipairs(members()) do
        out[#out + 1] = { key = m.full, label = m.name }
    end
    if #out == 0 then
        out[1] = { key = "", label = TEXT.noMembers, disabled = true }
    end
    return out
end

local function dropdown(pane, label, top, opts)
    opts.labelWidth, opts.width = L.labelW, L.dropW
    local row = UI.Dropdown(pane, label, opts)
    row:SetPoint("TOPLEFT", 0, -top)
    return row
end

local function buildRows(pane)
    tab.boss = dropdown(pane, TEXT.boss, 0, { options = bossOptions,
        get = function()
            return state.boss
        end,
        set = function(key)
            if key == ALL or type(key) == "number" then
                state.boss = key
                T.Refresh(true)
            end
        end })
    tab.difficulty = dropdown(pane, TEXT.difficulty, L.rowH, { options = difficultyOptions,
        get = function()
            return state.difficulty
        end,
        set = function(key)
            state.difficulty = CRT.TimelineExport.GROUPS[key] and key or state.difficulty
            T.Refresh(true)
        end })
    tab.forWho = dropdown(pane, TEXT.forWho, 2 * L.rowH, {
        options = function()
            return memberOptions({ key = ALL, label = TEXT.anyone })
        end,
        get = function()
            return state.forWho or ALL
        end,
        set = function(key)
            state.forWho = key ~= ALL and key ~= "" and key or nil
            T.Refresh(true)
        end })
    UI.HelpRight(tab.forWho, TEXT.forWho, TEXT.forHelp)
end

local function buildSend(pane, top)
    tab.divider = pane:CreateTexture(nil, "ARTWORK")
    tab.divider:SetPoint("TOPLEFT", 0, -top)
    tab.divider:SetPoint("TOPRIGHT", 0, -top)
    tab.divider:SetHeight(L.divider)
    UI.Tint(tab.divider, "SetColorTexture", "border")
    top = top + L.divider + L.gap
    tab.sendTo = dropdown(pane, TEXT.sendTo, top, {
        options = function()
            return memberOptions(nil)
        end,
        get = function()
            return state.sendTo
        end,
        set = function(key)
            state.sendTo = key ~= "" and key or nil
            paintSend()
        end })
    tab.sendBtn = UI.PanelButton(pane, TEXT.send, L.buttonH, function()
        local o = T.Options()
        Share().Send(state.sendTo, { boss = o.boss, difficulty = o.difficulty })
    end)
    tab.sendBtn:SetPoint("LEFT", tab.sendTo, "RIGHT", L.buttonGap, 0)
    UI.HelpRight(tab.sendBtn, TEXT.send, TEXT.sendHelp)
    top = top + L.rowH
    tab.sendStatus = pane:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    tab.sendStatus:SetPoint("TOPLEFT", 4, -top)
    tab.sendStatus:SetPoint("RIGHT", pane, "RIGHT", -4, 0)
    tab.sendStatus:SetHeight(L.statusH)
    tab.sendStatus:SetJustifyH("LEFT")
    tab.sendStatus:SetJustifyV("TOP")
    tab.sendStatus:SetWordWrap(true)
    Share().OnStatus(function(text, color)
        setLine(tab.sendStatus, text, color)
    end)
    return top + L.statusH
end

-- Builds the tab in its pane (width: the window's content width). Returns { Refresh, ... } with its parts.
function T.Build(pane, width)
    tab = { pane = pane, Refresh = T.Refresh }
    buildRows(pane)
    local top = 3 * L.rowH + L.gap
    -- the text is read-only: typing in the box puts it back
    tab.code = UI.CodeBox(pane, "CowfeeRaidToolsTimelineExportCode", width, function(edit)
        edit:SetText(state.text or "")
        edit:HighlightText()
    end)
    tab.code:SetPoint("TOPLEFT", 0, -top)
    tab.code:SetPoint("TOPRIGHT", 0, -top)
    tab.code:SetHeight(L.codeH)
    top = top + L.codeH + L.gap
    tab.status = pane:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    tab.status:SetPoint("TOPLEFT", 4, -top)
    tab.status:SetPoint("RIGHT", pane, "RIGHT", -4, 0)
    tab.status:SetHeight(L.statusH)
    tab.status:SetJustifyH("LEFT")
    tab.status:SetJustifyV("TOP")
    tab.status:SetWordWrap(true)
    top = top + L.statusH + L.gap
    tab.bottom = buildSend(pane, top)
    return tab
end

-- For tests: the choices, and setting them as the dropdowns do.
function T.State()
    return state
end
