local ADDON, CRT = ...

-- The Ready Check page's Reminders tab (#1333): the leader's view of everyone's ready check reminders, the raid note's
-- ready check lines (Notes/Parse.lua's ReadyLine, "tag:Abu;assign:Pick up egg;"). Optional: the tab shows only while
-- CRTDB.readycheck.jobs.leader is on (the Settings tab's "Leader view of ready check reminders", off by default).
-- One row per group member, then one per name the note's ready lines name who isn't in the group:
--   Player   class coloured, without the realm
--   Job      their lines joined, the first two then "+N" (every line in the row's tooltip); "no reminders" when none
--   Shown    what their CRT said it showed on the last ready check (below)
-- Shown, over the addon message: on every ready check each player's CRT sends "J:<n>" under the ready check window's
-- prefix (Window.lua's CRTReady and its send), n the ready check lines the note in use gives them (Parser.ReadyFor,
-- the count the players' call shows), or "J:off" while their "Show my ready check reminders" (jobs.call) is off. Every
-- player sends, whether or not anyone has the leader view on: one short message per ready check, so a leader who turns
-- it on sees answers. Versions before this one ignore the message (Window.lua's receive handler reads only D:, W: and
-- Q); this one ignores anything that isn't exactly J:<number> or J:off. Read as:
--   yes      n is the count the leader's note gives them
--   n of m   another count: their note is not the leader's (an older one); muted with a "?" when their lines use
--            spec, melee or ranged words and their spec isn't known here (Groups.CachedSpec), so the count may be off
--   off      their reminders are turned off
--   no answer  nothing within ANSWER_SECONDS of the ready check: no CRT, an old version, or the game held the message
--   -        no ready check yet
-- With no note in use, or a note without ready check lines, the tab says so and lists no one.
-- The note is the one the raid note window shows (Notes:Active()), as the players' call reads it.
-- Game API: READY_CHECK, CHAT_MSG_ADDON (prefix, text, channel, sender), GROUP_ROSTER_UPDATE, PLAYER_LOGIN,
-- GetRaidRosterInfo, UnitName, UnitClass, C_Timer.After, issecretvalue (a sender or text the game hides is ignored).

local UI = CRT.UI
local Tab = {}
CRT.ReadyJobsTab = Tab

local TEXT = CRT.Locale("ReadyCheck.JobsTab", {
    tab = "Reminders",
    title = "Ready check reminders",
    helpTitle = "Ready check reminders",
    help = {
        "What each player is shown on a ready check: the raid note's ready check lines (tag:names;assign:text;) for them.",
        { "Job", "their lines; hover a row for all of them." },
        { "Shown", "what their CRT showed on the last ready check." },
        { "yes", "they saw every line your note gives them." },
        { "2 of 4", "they saw a different number of lines, so their note isn't yours." },
        { "2 of 4?", "the same, but their spec isn't known here and their lines use spec, melee or ranged words, so the count may be off." },
        { "off", "they turned their reminders off." },
        { "no answer", "no reply within 5 seconds: no CRT, or the game held addon messages (for example during an encounter)." },
    },
    player = "Player",
    job = "Job",
    shown = "Shown",
    noReminders = "no reminders",
    notInGroup = "not in group",
    yes = "yes",
    nOfM = "%d of %d",
    nOfMUnsure = "%d of %d?",
    unsureTip = "Their spec isn't known here, and their lines use spec, melee or ranged words, so this count may be off.",
    off = "off",
    noAnswer = "no answer",
    noAnswerTip = "No reply: no CRT, or the game held addon messages (for example during an encounter).",
    waiting = "...",
    none = "-",
    more = "+%d",
    noLines = "The raid note has no ready check lines.",
    noNote = "No raid note in use.",
})
Tab.TEXT = TEXT

local PREFIX = "CRTReady" -- Window.lua's
local ANSWER_SECONDS = 5 -- after a ready check, a player with no answer yet shows "no answer"
Tab.ANSWER_SECONDS = ANSWER_SECONDS
local SHOWN_LINES = 2 -- lines written out in the Job column before "+N"
local MAX_COUNT = 99 -- a J: count above this is no CRT's
local NOT_IN_GROUP = 99 -- the sort group of a name the note names who isn't in the group: after everyone else
-- The tab's layout: the title line, the column headings under it, then the list box to the tab's bottom.
local L = {
    pad = 8,
    titleY = -8,
    headY = -34,
    boxY = -52,
    playerW = 150,
    shownW = 110,
    rowPad = 6, -- added to a row's text height
    gap = 8,
}

local answers = {} -- lower-case name without realm -> count or "off", from this ready check
local checkAt -- GetTime() of the last ready check, nil before one
local timerId = 0
local view -- the built tab, or nil
local hooked = false

local function isSecret(v)
    return issecretvalue and issecretvalue(v) or false
end

local function usable(v)
    return not isSecret(v) and type(v) == "string" and v ~= ""
end

local function jobs()
    return CRT.db.readycheck.jobs
end

local function keyOf(name)
    local short = CRT.ShortName(name)
    return usable(short) and short:lower() or nil
end

-- The note in use: the one the raid note window shows.
local function currentNote()
    local Notes = CRT.Notes
    if not (Notes and Notes.Active) then
        return nil
    end
    local _, _, note = Notes:Active()
    return note
end

-- The group as rows need it: { unit, name (short), full ("Name-Realm" from another realm), class, subgroup } in raid
-- order; names the game hides are left out.
function Tab.ReadGroup()
    local out = {}
    local function add(unit, name, class, subgroup, realm)
        local short = CRT.ShortName(name)
        if usable(short) then
            local full = (usable(realm) and not name:find("-", 1, true)) and (name .. "-" .. realm) or name
            out[#out + 1] = { unit = unit, name = short, full = full, class = usable(class) and class or nil,
                subgroup = subgroup or 1 }
        end
    end
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            local ok, name, _, subgroup, _, _, class = pcall(GetRaidRosterInfo, i)
            if ok then
                add("raid" .. i, name, class, (not isSecret(subgroup) and type(subgroup) == "number") and subgroup or 1)
            end
        end
    else
        local units = { "player" }
        for i = 1, (GetNumSubgroupMembers and GetNumSubgroupMembers() or 0) do
            units[#units + 1] = "party" .. i
        end
        for _, unit in ipairs(units) do
            local name, realm = UnitName(unit)
            local _, class = UnitClass(unit)
            add(unit, name, class, 1, realm)
        end
    end
    return out
end

-- The player names a ready line's tags hold, without realms: Parse.lua's PlayerTags, spec words left out, and only
-- words with a letter.
local function namesIn(tags)
    local out = {}
    for _, word in ipairs(CRT.NoteParser.PlayerTags(tags, true)) do
        if usable(word) and word:find("[%a\128-\255]") then
            out[#out + 1] = CRT.ShortName(word)
        end
    end
    return out
end

-- Whether a note's ready lines use a spec, melee or ranged word: a member whose spec isn't known may then count
-- differently from their own CRT.
-- Made on first use: Notes/Parse.lua loads after this file.
local POSITION_WORDS
local function usesSpecWords(note)
    local Specs = CRT.NoteSpecs
    if not POSITION_WORDS then
        POSITION_WORDS = {}
        for _, key in ipairs({ "melee", "ranged" }) do
            for _, w in ipairs(CRT.NoteParser.ROLE_WORDS[key]) do
                POSITION_WORDS[w] = true
            end
        end
    end
    for _, r in ipairs(type(note) == "table" and note.ready or {}) do
        for _, tag in ipairs(r.tags or {}) do
            if usable(tag) and (POSITION_WORDS[tag:lower()] or (Specs and Specs.Read and Specs.Read(tag))) then
                return true
            end
        end
    end
    return false
end

-- A member's spec as last seen, or nil.
local function knownSpec(name)
    local Groups = CRT.Groups
    if not (Groups and Groups.CachedSpec and usable(name)) then
        return nil
    end
    local ok, spec = pcall(Groups.CachedSpec, name)
    return ok and not isSecret(spec) and type(spec) == "number" and spec or nil
end

-- The rows for a parsed note and a group (Tab.ReadGroup's shape): { name, class, subgroup, texts, notInGroup, unsure },
-- members by group then name, then the names the note's ready lines hold who aren't in the group, by name. unsure: the
-- note uses spec, melee or ranged words and the member's spec isn't known here, so their count may differ. None
-- without a note or ready check lines.
function Tab.Rows(note, group)
    local Parser = CRT.NoteParser
    local rows, seen = {}, {}
    if type(note) ~= "table" or #(note.ready or {}) == 0 then
        return rows
    end
    local specWords = usesSpecWords(note)
    local me = keyOf(UnitName("player"))
    for _, m in ipairs(group or {}) do
        local key = keyOf(m.name)
        if key and not seen[key] then
            seen[key] = true
            -- the unit, so their role, group and spec words match as their own CRT matches them
            rows[#rows + 1] = { name = m.name, class = m.class, subgroup = m.subgroup or 1,
                texts = Parser.ReadyFor(note, m.unit or m.name),
                unsure = specWords and key ~= me and knownSpec(m.full or m.name) == nil or nil }
        end
    end
    for _, r in ipairs(type(note) == "table" and note.ready or {}) do
        for _, name in ipairs(namesIn(r.tags or {})) do
            local key = keyOf(name)
            if key and not seen[key] then
                seen[key] = true
                local class = CRT.AlertRoster and CRT.AlertRoster.ClassOf and CRT.AlertRoster:ClassOf(name) or nil
                rows[#rows + 1] = { name = name, class = usable(class) and class or nil, subgroup = NOT_IN_GROUP,
                    texts = Parser.ReadyFor(note, name), notInGroup = true }
            end
        end
    end
    table.sort(rows, function(a, b)
        if a.subgroup ~= b.subgroup then
            return a.subgroup < b.subgroup
        end
        return a.name:lower() < b.name:lower()
    end)
    return rows
end

-- The Job column's text: the first SHOWN_LINES lines, then "+N"; "no reminders" (warn) for none. Markers as icons.
function Tab.JobText(texts)
    if #texts == 0 then
        return UI.WarnText(TEXT.noReminders)
    end
    local parts = {}
    for i = 1, math.min(SHOWN_LINES, #texts) do
        parts[i] = texts[i]
    end
    if #texts > SHOWN_LINES then
        parts[#parts + 1] = TEXT.more:format(#texts - SHOWN_LINES)
    end
    return CRT.MarkerText(table.concat(parts, ", "))
end

-- The Shown column for a row: text, its theme key, and a line for the row's tooltip when it needs one.
function Tab.Shown(row, now)
    if row.notInGroup then
        return TEXT.notInGroup, "muted"
    end
    if not checkAt then
        return TEXT.none, "muted"
    end
    local got = answers[keyOf(row.name) or ""]
    if got == "off" then
        return TEXT.off, "muted"
    end
    if type(got) == "number" then
        if got == #row.texts then
            return TEXT.yes, "good"
        end
        if row.unsure then
            return TEXT.nOfMUnsure:format(got, #row.texts), "muted", TEXT.unsureTip
        end
        return TEXT.nOfM:format(got, #row.texts), "warn"
    end
    if (now or GetTime()) - checkAt >= ANSWER_SECONDS then
        return TEXT.noAnswer, "muted", TEXT.noAnswerTip
    end
    return TEXT.waiting, "muted"
end

-- What you send on a ready check: "J:<your lines>", or "J:off" while your reminders are off.
function Tab.MyAnswer()
    if not jobs().call then
        return "J:off"
    end
    return "J:" .. math.min(MAX_COUNT, #CRT.NoteParser.ReadyFor(currentNote()))
end

-- A J: message's count or "off", nil for anything else.
function Tab.ReadAnswer(text)
    if not usable(text) then
        return nil
    end
    if text == "J:off" then
        return "off"
    end
    local n = text:match("^J:(%d%d?)$")
    return n and tonumber(n) or nil
end

-- Drawing ------------------------------------------------------------------------------------------------------

local function classColor(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c and c.r then
        return c.r, c.g, c.b
    end
    return UI.Color("text")
end

local function rowEnter(row)
    local data = row.data
    if not data then
        return
    end
    UI.TooltipOwner(GameTooltip, row, "ANCHOR_RIGHT")
    GameTooltip:SetText(data.name, classColor(data.class))
    if #data.texts == 0 then
        GameTooltip:AddLine(TEXT.noReminders, UI.Color("warn"))
    end
    for _, text in ipairs(data.texts) do
        GameTooltip:AddLine(CRT.MarkerText(text), 1, 1, 1, true)
    end
    local _, _, why = Tab.Shown(data)
    if why then
        GameTooltip:AddLine(why, UI.Color("muted"))
    end
    GameTooltip:Show()
end

local function rowLeave()
    GameTooltip:Hide()
end

local function makeRow(v, i)
    local row = CreateFrame("Frame", nil, v.child)
    row:EnableMouse(true)
    row:SetScript("OnEnter", rowEnter)
    row:SetScript("OnLeave", rowLeave)
    local function cell(x, w, justify)
        local fs = row:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
        fs:SetPoint("LEFT", x, 0)
        fs:SetWidth(w)
        fs:SetJustifyH(justify or "LEFT")
        fs:SetWordWrap(false)
        return fs
    end
    local jobW = v.innerW - L.playerW - L.shownW - 2 * L.gap
    row.nameText = cell(0, L.playerW)
    row.jobText = cell(L.playerW + L.gap, jobW)
    row.shownText = cell(L.playerW + L.gap + jobW + L.gap, L.shownW)
    v.rows[i] = row
    return row
end

-- Draws the rows again from the note, the group and the answers. Only while the tab is in view.
local function draw()
    local v = view
    if not v or not v.frame:IsVisible() then
        return
    end
    local note = currentNote()
    local rows = Tab.Rows(note, Tab.ReadGroup())
    local now = GetTime()
    local y = 0
    for i, data in ipairs(rows) do
        local row = v.rows[i] or makeRow(v, i)
        row.data = data
        row.nameText:SetText(data.name)
        row.nameText:SetTextColor(classColor(data.class))
        row.jobText:SetText(Tab.JobText(data.texts))
        local text, key = Tab.Shown(data, now)
        row.shownText:SetText(UI.ColorText(text, key))
        -- as tall as its text at the current font size
        local h = math.ceil(math.max(row.nameText:GetStringHeight() or 0, row.jobText:GetStringHeight() or 0)) + L.rowPad
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetSize(v.innerW, h)
        row:Show()
        y = y + h
    end
    for i = #rows + 1, #v.rows do
        v.rows[i].data = nil
        v.rows[i]:Hide()
    end
    v.child:SetSize(v.innerW, math.max(1, y))
    -- no note, or no ready check lines: the message alone, no rows (Tab.Rows gives none)
    local empty = not note and TEXT.noNote or (#(note.ready or {}) == 0 and TEXT.noLines) or nil
    v.empty:SetText(empty and UI.ColorText(empty, "muted") or "")
    v.empty:SetShown(empty ~= nil)
    for _, h in ipairs(v.headings) do
        h:SetText(UI.HeadingText(h.label))
    end
    v.shownRows = rows
end
Tab.Draw = draw

local function hookNotes()
    if hooked or not (CRT.Notes and CRT.Notes.OnChange) then
        return
    end
    hooked = true
    CRT.Notes:OnChange(draw)
end

-- Builds the tab in frame f (Page.lua, the first time the tab opens). Returns a control with .refresh for the page.
function Tab.Build(f)
    hookNotes()
    local title = f:CreateFontString(nil, "OVERLAY", "CRTFontNormal")
    title:SetPoint("TOPLEFT", L.pad, L.titleY)
    title:SetText(TEXT.title)
    UI.HelpRight(title, TEXT.helpTitle, TEXT.help)

    local width = UI.PAGE_W - 2 * L.pad
    local box = UI.ScrollBox(f, nil, width)
    box:SetPoint("TOPLEFT", L.pad, L.boxY)
    box:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -L.pad, L.pad)
    local child = CreateFrame("Frame", nil, box.scroll)
    child:SetSize(box.innerW, 1)
    box.scroll:SetScrollChild(child)

    local inner = L.pad + UI.SCROLL_BOX_PAD
    local jobW = box.innerW - L.playerW - L.shownW - 2 * L.gap
    local headings = {}
    local function heading(text, x)
        local fs = f:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
        fs:SetPoint("TOPLEFT", inner + x, L.headY)
        fs.label = text
        fs:SetText(UI.HeadingText(text))
        headings[#headings + 1] = fs
        return fs
    end
    heading(TEXT.player, 0)
    heading(TEXT.job, L.playerW + L.gap)
    heading(TEXT.shown, L.playerW + L.gap + jobW + L.gap)

    local empty = child:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    empty:SetPoint("TOPLEFT", 0, 0)
    empty:Hide()

    view = { frame = f, box = box, child = child, innerW = box.innerW, rows = {}, empty = empty, headings = headings }
    f:HookScript("OnShow", draw)
    UI:OnFonts(draw)
    UI:OnTheme(draw) -- the headings' and the Shown column's colours
    return { refresh = draw }
end

-- Events -------------------------------------------------------------------------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("READY_CHECK")
events:RegisterEvent("CHAT_MSG_ADDON")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:SetScript("OnEvent", function(_, event, ...)
    if not CRT.db then
        return
    end
    if event == "PLAYER_LOGIN" then
        hookNotes()
    elseif event == "READY_CHECK" then
        hookNotes()
        answers = {}
        checkAt = GetTime()
        local mine = Tab.MyAnswer()
        local me = keyOf(UnitName("player"))
        if me then
            answers[me] = Tab.ReadAnswer(mine) -- yours, without waiting for the message to come back
        end
        local send = CRT.ReadyCheckWindow and CRT.ReadyCheckWindow.Send
        if send then
            send(mine)
        end
        timerId = timerId + 1
        local id = timerId
        if C_Timer and C_Timer.After then
            C_Timer.After(ANSWER_SECONDS, function()
                if id == timerId then
                    draw()
                end
            end)
        end
        draw()
    elseif event == "CHAT_MSG_ADDON" then
        local prefix, text, _, sender = ...
        if prefix ~= PREFIX or isSecret(text) or not usable(sender) or not checkAt then
            return
        end
        local got = Tab.ReadAnswer(text)
        local key = got ~= nil and keyOf(sender)
        if key then
            answers[key] = got
            draw()
        end
    elseif event == "GROUP_ROSTER_UPDATE" then
        draw()
    end
end)
