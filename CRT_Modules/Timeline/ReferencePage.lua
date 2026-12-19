local ADDON, CRT = ...

-- The Timeline page's References tab. On the left, a box to paste or write a reference timeline
-- (the text format of Timeline/Reference.lua) with Save, and a status line that says "Saved for ..." or
-- the first errors. On the right, the selected boss's references: yours with Edit and Delete, the
-- shipped ones with Copy, which puts their text in the box to change and save as your own. The
-- Timeline page builds it with Build(parent, ctx) and calls tab:Refresh() when anything changes;
-- ctx gives it selectedBoss(), bossName(), difficulty() (the page's difficulty group, "nh" or
-- "mythic"), references() (the selected boss's references of that group, by the same rule as the
-- boss list) and refresh(). Save stamps the text with the page's difficulty, and each listed
-- reference has a Copy to button that adds a copy for the other group. With more than one listed, In use
-- picks the one the Review tab shows (Timeline:SetChosenReference). Recent(parent, width, pullLabel, toggle, extra)
-- makes the Review tab's Recent pulls list: the boss's saved pulls on the right, where a click picks one
-- and a second click clears it (toggle(pullID)); the page keeps which one, and says with recent:Update;
-- recent:SetTop(y) moves its top. extra.team, UI.Dropdown's opts, is the Team filter under the title, shown while
-- recent:Update says so; extra.detail(pull) gives a pull's tooltip lines (its team, who recorded it). The pulls sit
-- in a scroll frame: a list longer than its height scrolls, its bar shown only then (scrollBarHideable). Under the Journal abilities, a tick per row shows or hides it on your
-- timeline, with a spell ID box to add your own and Hide rows with no casts (see "Your rows").

local Reference = CRT.TimelineReference
local Journal = CRT.TimelineJournal
local UI = CRT.UI
local View = CRT.TimelineView

local ReferencePage = {}
CRT.TimelineReferencePage = ReferencePage

local ROW_H = 46 -- a reference row: name and kind above, its buttons below
local BOX_W = 340
local LIST_X = 364 -- the Journal abilities, the full height of the middle column
local LIST_W = 310
local REFS_X = UI.PAGE_W - 8 - LIST_W -- the boss's references, in the right column, out of the way
local MAX_ERRORS = 3
local ABILITY_H = 20
local USE_W = 70 -- In use's radio button and its word, at the right of a reference's top line
local TEXT_USE = "In use"
local TEXT_USE_TIP = "Sets which ability timeline the Review tab, alert times, Mech Alerts and the Rehearsal use for this boss and difficulty. Until you pick one, your own comes first."

local GROUP_NAMES = CRT.Timeline.GROUP_NAMES
local OTHER_GROUP = { nh = "mythic", mythic = "nh" }

local GRAY = { 0.35, 0.35, 0.35 }
local GOLD = CRT.PALETTE.heading -- the theme's heading colour; refilled in place on a theme switch
local BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
}

local FORMAT_HELP = "One line per thing:\n\n"
    .. "Boss: Nek'zali the Soulcoiler  (required)\n"
    .. "Difficulty: Mythic  (shown in its name; Save writes the difficulty chosen on the Review tab)\n"
    .. "Length: 9:48  (else the last cast plus its bar)\n"
    .. "Encounter: 3001  (the boss's encounter ID, optional)\n"
    .. "Phase: P2 7:20  (a phase line, the label is optional)\n"
    .. "Soulcoil Rite (type raid, lead 7) [spell 123456]: 0:02+45, 1:17, 95\n\n"
    .. "A time is m:ss or seconds; +N after it draws a bar N seconds long. type says what the ability is (the words below): the first colours the row, the others add dots. tags lists the Journal's icons for it, which Export abilities writes for you. lead N draws the cast line N seconds early, color rrggbb overrides the colour, and [spell N] sets the icon and tooltip; without it the row is matched by name. Blank lines and lines starting with # are skipped. Nothing is saved until every line reads.\n\n"
    .. CRT.TimelineReference.Legend()
    .. "\n\nIcons come from the Encounter Journal, which isn't read in combat, so they can be blank until you are out of combat."

local function skin(frame, alpha)
    frame:SetBackdrop(BACKDROP)
    frame:SetBackdropColor(0, 0, 0, alpha or 0.5)
    frame:SetBackdropBorderColor(GRAY[1], GRAY[2], GRAY[3], 1)
end

local function label(parent, text, font)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "CRTFontNormal")
    fs:SetText(text)
    return fs
end

-- A button as wide as its label, measured again when its label or the text size changes (UI.FitButton).
local function button(parent, text)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetNormalFontObject(CRTFontButtonSmall)
    b:SetHighlightFontObject(CRTFontButtonSmallHighlight)
    b:SetDisabledFontObject(CRTFontButtonSmallDisable)
    b:SetText(text)
    b:SetHeight(20)
    UI.FitButton(b)
    return b
end

-- Asks in the game's own confirmation box, then runs accept.
local function confirm(text, arg, acceptText, accept)
    StaticPopup_ShowCustomGenericConfirmation({
        text = text,
        text_arg1 = arg,
        acceptText = acceptText,
        cancelText = CANCEL,
        showAlert = true,
        callback = accept,
    })
end

-- The Recent pulls list -------------------------------------------------------------------------

local RECENT_H = 36 -- a pull's box and the gap under it
local RECENT_TOP = 22 -- the title's row, above the first pull
local TEAM_ROW = 28 -- the Team filter's row, under the title, while it shows
local SCROLL_W = 24 -- the scroll bar's room at the list's right, taken only while the list scrolls
local recentScrolls = 0 -- the scroll frames made, for a name each (the template's bar is found by name)
local TEAM_TEXT = CRT.Locale("Timeline.Recent.Team", {
    label = "Team",
})

function ReferencePage.Recent(f, width, pullLabel, toggle, extra)
    extra = extra or {}
    local frame = CreateFrame("Frame", nil, f)
    frame:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -96)
    frame:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -8, 8)
    frame:SetWidth(width)
    frame:Hide()
    local title = label(frame, "Recent pulls")
    title:SetPoint("TOPLEFT", 4, 0)
    UI.HelpRight(title, "Recent pulls", "This boss's saved pulls on this difficulty, counted per boss and team. Click one to see it over the ability timeline: its deaths in the Deaths row, its casts as ticks in a row of their own, and a line where it ended. Click it again to clear it, or another pull to switch.\n\nA boss with no ability timeline shows the pull itself.\n\nOnce pulls of two teams are saved, Team keeps the list to one team's pulls: the team picked on General Settings > Appearance > Team raids when the pull started. Before teams is the pulls saved before you had teams.")

    local recent, lines = {}, {}
    -- the pulls, in a scroll frame under the title (and the Team filter)
    recentScrolls = recentScrolls + 1
    local scroll = CreateFrame("ScrollFrame", "CowfeeRaidToolsTimelineRecentScroll" .. recentScrolls, frame, "UIPanelScrollFrameTemplate")
    scroll.scrollBarHideable = true -- the bar hides while everything fits (ScrollFrame_OnScrollRangeChanged)
    if type(scroll.ScrollBar) == "table" then
        UI:SkinScrollBar(scroll.ScrollBar)
    end
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(width, 1)
    scroll:SetScrollChild(child)
    recent.scroll = scroll
    -- the Team filter: as wide as the list, its label and the dropdown sharing it
    local teamRow
    if extra.team then
        local o = {}
        for k, v in pairs(extra.team) do
            o[k] = v
        end
        o.labelWidth = o.labelWidth or 36
        o.width = width - o.labelWidth - (UI.DROPDOWN_GAP or 5)
        teamRow = UI.Dropdown(frame, TEAM_TEXT.label, o)
        teamRow:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -RECENT_TOP)
        teamRow:Hide()
        -- the label as wide as its word at every text size; the dropdown takes the rest of the list's width
        local function fitTeam()
            if UI.FitDropdownLabel then
                UI.FitDropdownLabel(teamRow, nil, nil, width)
            end
        end
        fitTeam()
        if UI.OnFonts then
            UI:OnFonts(fitTeam)
        end
    end

    -- Where the list starts, level with the timeline beside it (the Review tab's rows above can grow).
    function recent:SetTop(y)
        frame:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, y)
    end

    -- A row's tooltip: the pull, and what a click does.
    local function lineEnter(self)
        local pull = self.pull
        if not pull then
            return
        end
        UI.TooltipOwner(GameTooltip, self, "ANCHOR_LEFT", nil, nil, "timeline")
        GameTooltip:SetText(pullLabel(pull), 1, 1, 1)
        local n = #(pull.deaths or {})
        GameTooltip:AddLine(n == 1 and "1 death" or (n .. " deaths"), 0.85, 0.85, 0.85)
        for _, line in ipairs(extra.detail and extra.detail(pull) or {}) do
            GameTooltip:AddLine(line, 0.85, 0.85, 0.85)
        end
        GameTooltip:AddLine(self.selected and "Click to clear it." or "Click to see its deaths on the timeline.", 0.85, 0.85, 0.85, true)
        GameTooltip:Show()
    end

    local function lineLeave()
        GameTooltip:Hide()
    end

    -- pulls newest first, each in a box as the Raid Notes list draws its notes; selectedID is the one
    -- picked (the theme's selected fill and a heading border); shown says whether the list shows at all, and
    -- teamShown whether the Team filter does (the pulls under it). A list taller than its room scrolls.
    local last -- the last Update's arguments, drawn again in a new theme's colours
    function recent:Update(pulls, selectedID, shown, teamShown)
        last = { pulls, selectedID, shown, teamShown }
        frame:SetShown(shown)
        teamShown = teamRow ~= nil and teamShown and true or false
        if teamRow then
            teamRow:SetShown(teamShown)
            if teamShown then
                teamRow.refresh()
            end
        end
        local top = RECENT_TOP + (teamShown and TEAM_ROW or 0)
        local h = frame:GetHeight()
        local need = math.max(1, #pulls * RECENT_H - 4)
        local scrolls = type(h) == "number" and h > 0 and need > h - top
        local lineW = scrolls and width - SCROLL_W or width
        scroll:ClearAllPoints()
        scroll:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", scrolls and -SCROLL_W or 0, 0)
        scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -top)
        child:SetSize(lineW, need)
        local count = #pulls
        for i = 1, count do
            local pull = pulls[i]
            local line = lines[i]
            if not line then
                line = CreateFrame("Button", nil, child, "BackdropTemplate")
                line:SetHeight(RECENT_H - 4)
                skin(line, 0.45)
                line.title = label(line, "", "CRTFontSmall")
                line.title:SetPoint("TOPLEFT", 8, -3)
                line.title:SetPoint("RIGHT", line, "RIGHT", -6, 0)
                line.title:SetJustifyH("LEFT")
                line.title:SetWordWrap(false)
                line.deaths = label(line, "", "CRTFontSmall")
                line.deaths:SetPoint("TOPLEFT", 8, -17)
                UI.Tint(line.deaths, "SetTextColor", "bad") -- deaths: the theme's bad colour
                line:SetScript("OnClick", function(self)
                    toggle(self.pullID)
                end)
                line:SetScript("OnEnter", lineEnter)
                line:SetScript("OnLeave", lineLeave)
                lines[i] = line
            end
            line:ClearAllPoints()
            line:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -(i - 1) * RECENT_H)
            line:SetWidth(lineW)
            line.pullID, line.pull = pull.id, pull
            line.selected = pull.id == selectedID
            line.title:SetText(pullLabel(pull))
            local n = #(pull.deaths or {})
            line.deaths:SetText(n == 1 and "1 death" or (n .. " deaths"))
            local c = line.selected and GOLD or GRAY
            line:SetBackdropBorderColor(c[1], c[2], c[3], 1)
            if line.selected then
                line:SetBackdropColor(UI.Color("selected", 0.9))
            else
                line:SetBackdropColor(0, 0, 0, 0.45)
            end
            line:Show()
        end
        for i = count + 1, #lines do
            lines[i]:Hide()
        end
    end
    if UI.OnTheme then
        UI:OnTheme(function()
            if last then
                recent:Update(last[1], last[2], last[3], last[4])
            end
        end)
    end
    return recent
end

-- The Journal abilities' menu ------------------------------------------------------------------------

local TEXT_ROW = "row"
local TEXT_MENU = {
    row = "Show as a timeline row",
    type = "Set type",
    noType = "No type",
    -- a value from the boss file (Bosses:Abilities): yours can't take it away, so the menu says where it comes from
    fromFile = " (boss file)",
    noTypeFromFile = "No type (edit the boss file to remove its type)",
    also = "Also",
    alsoNeedsType = " (set a type first)",
    alsoClear = "Clear",
    alsoFile = "Use the boss file's",
    exportLabels = "Export labels (dev)",
    tags = "Tags",
    journalTags = "Use the Journal's icons",
    addPhase = "Add phase here...",
    addIntermission = "Add intermission here...",
    setStart = "Set start time...",
    removePhase = "Remove this phase",
    intermissionTitle = "Intermission",
    phasePrompt = "When %s starts, m:ss or seconds (leave it empty to fill in later):",
    noTimes = "no times",
    noStart = "no start yet",
    refHeading = "Abilities",
    pullPhase = "Phase 1 (from the pull)",
    rename = "Rename...",
    unname = "Use the Journal's name",
    alert = "Make a Mech Alert",
    renamePrompt = "Your name for %s on the timeline:",
    hide = "Hide from the timeline (dev, ships)",
    hidden = "hidden",
    remove = "Remove",
}

-- Your rows: a Shown tick on each line of the list, your own spells added by ID, and their remove x.
local TEXT_ROWS = {
    abilities = "Journal abilities",
    abilitiesHelp = "The boss's abilities in the Encounter Journal, with their spell IDs; a line whose name matches one gets its icon and tooltip. Click or right-click an ability to give it a row on the timeline, a type, your own name, or a Mech Alert; these are only yours.\n\nUntick an ability to hide its row on your timeline. Spells you add by ID under the list are marked yours; Remove takes one out.\n\nWhile one of your ability timelines is open in the box, this list shows its abilities under its phases: right-click to add a phase or intermission, or set a phase's start. Their ticks hide a row by its name, for the boss picked on the Review tab.\n\nNothing shows in combat or while the Journal window is open.",
    shown = "Shown",
    shownTip = "Untick to hide this row on your timeline. Only yours.",
    yours = "yours",
    remove = "Remove",
    removeTip = "Remove this spell of yours",
    spellID = "spell ID",
    add = "Add",
    addHelp = "Adds a row for a cast the Encounter Journal doesn't list, by its spell ID. It shows on recorded pulls only.",
    typeNumber = "Type a spell ID, a number.",
    pickBoss = "Pick a boss on the Review tab first.",
    noSpell = "No spell with that ID.",
}
local TICK_W = 20 -- the Shown tick, left of the icon
local TICK_SIZE = 18
local ICON_W = 22 -- the icon and the gap after it
local NAME_W = 180
local REMOVE_H = 16 -- Remove on your own rows, at the right end: a small panel button
local REMOVE_GAP = 4 -- between Remove and the spell ID
local DIM = 0.4 -- an unticked row's icon and name
local ADD_ROW_H = 30 -- the spell ID box under the list
local ADD_EDIT_W = 90

-- A name as the lanes compare it, the key of a reference row hidden by name (timeline.rows[boss].hiddenNames).
local nameKey = CRT.TimelineLanes.NameKey

-- A row of an ability timeline is hidden by its name, or by the spell the lanes give it (its [spell] or
-- its Journal match by name) when that spell is hidden. boss: the page's boss key, where hiddenNames is
-- kept; eid: the encounter ID the Journal knows it by.
local function refRowHidden(row, boss, eid)
    local all = CRT.Timeline:Settings().rows
    local mine = all and all[boss]
    local spellID = CRT.TimelineLanes.RowSpell(row, eid)
    return (mine and mine.hiddenNames and mine.hiddenNames[nameKey(row.name)])
        or (spellID ~= 0 and Journal:IsHidden(eid, spellID)) or false
end

-- Hides or shows it by name; showing it also shows its spell when that was hidden.
local function setRefRowHidden(row, hidden, boss, eid)
    local s = CRT.Timeline:Settings()
    s.rows = s.rows or {}
    s.rows[boss] = s.rows[boss] or {}
    local mine = s.rows[boss]
    mine.hiddenNames = mine.hiddenNames or {}
    mine.hiddenNames[nameKey(row.name)] = hidden or nil
    local spellID = CRT.TimelineLanes.RowSpell(row, eid)
    if not hidden and spellID ~= 0 and Journal:IsHidden(eid, spellID) then
        Journal:SetHidden(eid, spellID, false)
    end
    CRT.Timeline:Fire()
end

-- A line's Shown tick: a Journal ability by its spell (Journal:SetHidden), a row of the open ability
-- timeline by its name (refRowHidden). l.boss is the encounter ID the list is for, l.pageBoss the page's.
local function lineShown(l)
    if l.refRow then
        return not refRowHidden(l.row, l.pageBoss, l.boss)
    end
    return not Journal:IsHidden(l.boss, l.row.spellID)
end

local function tickClicked(self)
    local l = self.line
    local shown = self:GetChecked() and true or false
    if l.refRow then
        setRefRowHidden(l.row, not shown, l.pageBoss, l.boss)
    else
        Journal:SetHidden(l.boss, l.row.spellID, not shown)
    end
end

local function tipEnter(self)
    UI.TooltipOwner(GameTooltip, self, "ANCHOR_RIGHT", nil, nil, "timeline")
    GameTooltip:SetText(self.tipTitle, 1, 1, 1)
    if self.tipText then
        GameTooltip:AddLine(self.tipText, 0.85, 0.85, 0.85, true)
    end
    GameTooltip:Show()
end

local function tipLeave()
    GameTooltip:Hide()
end

-- The tick and Remove of a line of the list (abilityLine).
local function addRowControls(l)
    l.check = CreateFrame("CheckButton", nil, l, "UICheckButtonTemplate")
    l.check:SetSize(TICK_SIZE, TICK_SIZE)
    l.check:SetPoint("LEFT", 0, 0)
    l.check.line = l
    l.check.tipTitle, l.check.tipText = TEXT_ROWS.shown, TEXT_ROWS.shownTip
    l.check:SetScript("OnClick", tickClicked)
    l.check:SetScript("OnEnter", tipEnter)
    l.check:SetScript("OnLeave", tipLeave)
    -- a small panel button, sized from its label in the small button font
    l.remove = UI.PanelButton(l, TEXT_ROWS.remove, REMOVE_H, function()
        Journal:RemoveCustom(l.boss, l.row.spellID)
    end)
    l.remove:SetNormalFontObject(CRTFontButtonSmall)
    l.remove:SetHighlightFontObject(CRTFontButtonSmallHighlight)
    l.remove:SetDisabledFontObject(CRTFontButtonSmallDisable)
    local text = l.remove:GetFontString()
    l.removeW = UI.PanelButtonWidth(text and text:GetStringWidth() or 0)
    l.remove:SetWidth(l.removeW)
    l.remove:SetPoint("RIGHT", 0, 0)
    l.remove.tipTitle = TEXT_ROWS.removeTip
    l.remove.line = l
    l.remove:SetScript("OnEnter", tipEnter)
    l.remove:SetScript("OnLeave", tipLeave)
end

-- The tick, the dimming and Remove for what the line now shows. tick: whether it gets a tick.
local function showRowControls(l, tick)
    local own = tick and not l.refRow and l.row and l.row.own and true or false
    l.check:SetShown(tick)
    local shown = not tick or lineShown(l)
    l.check:SetChecked(shown)
    local alpha = shown and 1 or DIM
    l.icon:SetAlpha(alpha)
    l.name:SetAlpha(alpha)
    l.remove:SetShown(own)
    l.id:ClearAllPoints()
    l.id:SetPoint("RIGHT", own and -(l.removeW + REMOVE_GAP) or 0, 0)
end
local RENAME_ABILITY = "COWFEERAIDTOOLS_RENAME_ABILITY"
local abilityMenu -- set in Build, where the list is

local function acceptAbilityName(edit, data)
    if edit and data then
        CRT.Timeline:SetAbility(data.boss, data.spellID, "name", strtrim(edit:GetText() or ""))
    end
end

-- A popup with an edit box for your name of a Journal ability; an empty name goes back to the Journal's.
local function askAbilityName(boss, row, current)
    if not StaticPopupDialogs then
        return
    end
    if not StaticPopupDialogs[RENAME_ABILITY] then
        StaticPopupDialogs[RENAME_ABILITY] = {
            text = "%s",
            button1 = ACCEPT or "Accept",
            button2 = CANCEL or "Cancel",
            hasEditBox = true,
            maxLetters = 48,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
            preferredIndex = 3,
            OnShow = function(dialog, data)
                local edit = CRT.UI.PopupEditBox(dialog)
                if edit then
                    edit:SetText(data and data.current or "")
                    edit:HighlightText()
                end
            end,
            OnAccept = function(dialog, data)
                acceptAbilityName(CRT.UI.PopupEditBox(dialog), data)
            end,
            EditBoxOnEnterPressed = function(edit, data)
                local parent = edit:GetParent()
                acceptAbilityName(edit, data or (parent and parent.data))
                StaticPopup_Hide(RENAME_ABILITY)
            end,
            EditBoxOnEscapePressed = function()
                StaticPopup_Hide(RENAME_ABILITY)
            end,
        }
    end
    StaticPopup_Show(RENAME_ABILITY, string.format(TEXT_MENU.renamePrompt, row.name or ""), nil,
        { boss = boss, spellID = row.spellID, current = current or row.name })
end

-- One ability's menu, shared by the Advanced tab's lists and (developer builds, /crt dev open) the Review
-- tab's, the pop-out's and the Mech Alerts list's row names: with its spell, your own labels for it
-- (Timeline:SetAbility: a row, a type, its Also types, the Journal's icons, a name) and Make a Mech Alert, which
-- opens the Mech Alerts tab on it; in DevMode, Hide from the timeline (Timeline:SetHidden), which ships, and
-- Export labels, the boss's labels in the boss-file format (Dev/AbilityLabels.lua). The one place an ability is
-- tagged. row: { name, spellID, tags, types } with the Journal's name and icons and the row's types; hideName: the name it is hidden by (nil
-- for no Hide); opts: { noAlert = true } leaves out Make a Mech Alert (the Mech Alerts list's own menu).
local AbilityMenu = {}
CRT.TimelineAbilityMenu = AbilityMenu

-- The boss file's label for an ability (Bosses:Abilities), or an empty table.
local function shippedLabel(boss, spellID)
    local Bosses = CRT.Bosses
    local list = Bosses and Bosses.Abilities and tonumber(boss) and Bosses:Abilities(tonumber(boss))
    return list and list[spellID] or {}
end

local function has(list, key)
    for _, k in ipairs(type(list) == "table" and list or {}) do
        if k == key then
            return true
        end
    end
    return false
end

-- The Also submenu: a tick box per type but the main one (the further types, dots on the row), the boss file's
-- marked; ticking one sets yours to what shows with it added or taken out. Clear drops yours. The main type is the
-- label's, else the row's own first (rowTypes: an ability timeline's (type ...)); with none, Also is greyed, as
-- Timeline.LabelTypes applies no Also without a main type, unless an Also of yours is left: then it holds only Clear.
local function fillAlso(root, boss, spellID, shipped, get, mine, rowTypes)
    local Timeline = CRT.Timeline
    local main = get("type") or (type(rowTypes) == "table" and rowTypes[1]) or nil
    local function clearEntry(menu)
        if type(mine("also")) == "table" then
            menu:CreateButton(shipped.also and TEXT_MENU.alsoFile or TEXT_MENU.alsoClear, function()
                Timeline:SetAbility(boss, spellID, "also", nil)
            end)
            return true
        end
    end
    if not (main and Reference.TYPES[main]) then
        -- greyed, unless an Also of yours is left to clear
        local off = root:CreateButton(TEXT_MENU.also .. TEXT_MENU.alsoNeedsType)
        if not clearEntry(off) and off and off.SetEnabled then
            off:SetEnabled(false)
        end
        return
    end
    local also = root:CreateButton(TEXT_MENU.also)
    local function shown()
        local a = get("also")
        return type(a) == "table" and a or {}
    end
    for _, key in ipairs(Reference.TYPE_ORDER) do
        if key ~= main then
            local t = Reference.TYPES[key]
            also:CreateCheckbox("|cff" .. t.hex .. t.label .. "|r  " .. t.desc .. (has(shipped.also, key) and TEXT_MENU.fromFile or ""), function()
                return has(shown(), key)
            end, function()
                local out = {}
                for _, k in ipairs(shown()) do
                    if k ~= key then
                        out[#out + 1] = k
                    end
                end
                if not has(shown(), key) then
                    out[#out + 1] = key
                end
                Timeline:SetAbility(boss, spellID, "also", out)
            end)
        end
    end
    clearEntry(also)
end

function AbilityMenu.Fill(root, boss, row, hideName, opts)
    local spellID = boss and row.spellID and row.spellID ~= 0 and row.spellID or nil
    local Timeline = CRT.Timeline
    -- what the ability shows with (yours over the boss file's); mine is only yours, for the buttons that clear it
    local function get(field)
        local a = spellID and Timeline:Ability(boss, spellID)
        return a and a[field]
    end
    local function mine(field)
        local a = spellID and Timeline:OwnAbility(boss, spellID)
        return a and a[field]
    end
    root:CreateTitle((get("name") or row.name or "") .. (get("name") and (" (" .. (row.name or "") .. ")") or ""))
    if spellID then
        -- the boss file's label (shipped to everyone): yours can't take its values away, so they are marked
        local shipped = shippedLabel(boss, spellID)
        local rowBox = root:CreateCheckbox(TEXT_MENU.row .. (shipped.row and TEXT_MENU.fromFile or ""), function()
            return get("row") and true or false
        end, function()
            Timeline:SetAbility(boss, spellID, "row", not get("row") or nil)
        end)
        if shipped.row and rowBox and rowBox.SetEnabled then
            rowBox:SetEnabled(false)
        end
        local types = root:CreateButton(TEXT_MENU.type)
        local noType = types:CreateRadio(shipped.type and TEXT_MENU.noTypeFromFile or TEXT_MENU.noType, function()
            return get("type") == nil
        end, function()
            Timeline:SetAbility(boss, spellID, "type", nil)
        end)
        if shipped.type and noType and noType.SetEnabled then
            noType:SetEnabled(false)
        end
        for _, key in ipairs(Reference.TYPE_ORDER) do
            local t = Reference.TYPES[key]
            types:CreateRadio("|cff" .. t.hex .. t.label .. "|r  " .. t.desc .. (shipped.type == key and TEXT_MENU.fromFile or ""), function()
                return get("type") == key
            end, function()
                Timeline:SetAbility(boss, spellID, "type", key)
            end)
        end
        fillAlso(root, boss, spellID, shipped, get, mine, row.types)
        -- the Journal's icons for it: ticked ones are yours (they start as the Journal's own)
        local tags = root:CreateButton(TEXT_MENU.tags)
        local function current()
            local a = get("tags")
            return type(a) == "table" and a or (row.tags or {})
        end
        for _, key in ipairs(Reference.TAG_ORDER) do
            local t = Reference.TAGS[key]
            local fromFile = false
            for _, k in ipairs(shipped.tags or {}) do
                fromFile = fromFile or k == key
            end
            tags:CreateCheckbox("|A:" .. t.atlas .. ":14:14|a " .. t.label .. (fromFile and TEXT_MENU.fromFile or ""), function()
                for _, k in ipairs(current()) do
                    if k == key then
                        return true
                    end
                end
                return false
            end, function()
                local out, had = {}, false
                for _, k in ipairs(current()) do
                    if k == key then
                        had = true
                    else
                        out[#out + 1] = k
                    end
                end
                if not had then
                    out[#out + 1] = key
                end
                Timeline:SetAbility(boss, spellID, "tags", out)
            end)
        end
        if type(mine("tags")) == "table" then
            tags:CreateButton(TEXT_MENU.journalTags, function()
                Timeline:SetAbility(boss, spellID, "tags", nil)
            end)
        end
        root:CreateButton(TEXT_MENU.rename, function()
            askAbilityName(boss, { name = row.name, spellID = spellID }, get("name"))
        end)
        if mine("name") then
            root:CreateButton(TEXT_MENU.unname, function()
                Timeline:SetAbility(boss, spellID, "name", nil)
            end)
        end
        if not (opts and opts.noAlert) then
            root:CreateButton(TEXT_MENU.alert, function()
                if CRT.NoteReminders and CRT.NoteReminders.Open then
                    CRT.NoteReminders.Open(boss, spellID)
                end
            end)
        end
    end
    local Labels = rawget(CRT, "AbilityLabelsDev") -- Dev/AbilityLabels.lua, developer builds only
    local export = Labels and tonumber(boss)
    if boss and (hideName or export) and Timeline.DevMode() then
        root:CreateDivider()
        if hideName then
            root:CreateCheckbox(TEXT_MENU.hide, function()
                return Timeline:Hidden(boss, hideName)
            end, function()
                Timeline:SetHidden(boss, hideName, not Timeline:Hidden(boss, hideName))
            end)
        end
        if export then
            root:CreateButton(TEXT_MENU.exportLabels, function()
                Labels.ShowBoss(export)
            end)
        end
    end
end

-- Under the Journal abilities: "spell ID [ ] Add (?)", which adds a spell of your own to the boss the
-- list is for (boss(), an encounter ID, or nil) after checking the game knows the ID. Returns the edit
-- box and the Add button.
function ReferencePage.AddSpellRow(f, boss)
    local idLabel = label(f, TEXT_ROWS.spellID, "CRTFontSmall")
    idLabel:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", LIST_X, 8 + 4)
    local edit = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    edit:SetAutoFocus(false)
    edit:SetFontObject(CRTFontHighlight)
    edit:SetNumeric(true)
    edit:SetMaxLetters(8)
    edit:SetSize(ADD_EDIT_W, 20)
    edit:SetPoint("LEFT", idLabel, "RIGHT", 10, 0)
    UI:SkinEditBox(edit)
    local function add()
        local spellID = tonumber(edit:GetText())
        if not spellID or spellID <= 0 or spellID ~= math.floor(spellID) then
            CRT:Print(TEXT_ROWS.typeNumber)
            return
        end
        local id = boss()
        if not id then
            CRT:Print(TEXT_ROWS.pickBoss)
            return
        end
        local ok, name = pcall(C_Spell.GetSpellName, spellID)
        if not ok or not name then
            CRT:Print(TEXT_ROWS.noSpell)
            return
        end
        Journal:AddCustom(id, spellID)
        edit:SetText("")
        edit:ClearFocus()
    end
    edit:SetScript("OnEnterPressed", add)
    edit:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
    end)
    -- sized from its label in the small button font, as the Review tab's buttons are
    local addButton = UI.PanelButton(f, TEXT_ROWS.add, 20, add)
    addButton:SetNormalFontObject(CRTFontButtonSmall)
    addButton:SetHighlightFontObject(CRTFontButtonSmallHighlight)
    addButton:SetDisabledFontObject(CRTFontButtonSmallDisable)
    local text = addButton:GetFontString()
    addButton:SetWidth(UI.PanelButtonWidth(text and text:GetStringWidth() or 0))
    addButton:SetPoint("LEFT", edit, "RIGHT", 8, 0)
    UI.HelpRight(addButton, TEXT_ROWS.add, TEXT_ROWS.addHelp)
    return edit, addButton
end

-- The References tab -----------------------------------------------------------------------------

function ReferencePage.Build(f, ctx)
    local tab = {}
    local editing -- the key of your reference that is in the box, nil for a new one
    local lines = {}

    -- Left: the text box, Save and Clear, and the status line.
    local title = label(f, "Abilities text")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -8)
    UI.HelpRight(title, "Abilities text", FORMAT_HELP)
    local mode = label(f, "", "CRTFontSmall")
    mode:SetPoint("TOPLEFT", f, "TOPLEFT", 160, -10)
    mode:SetWidth(BOX_W - 152)
    mode:SetJustifyH("RIGHT")
    mode:SetWordWrap(false)

    local box = CreateFrame("Frame", nil, f, "BackdropTemplate")
    box:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -30)
    box:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 8, 84)
    box:SetWidth(BOX_W)
    skin(box, 0.4)
    local scroll = CreateFrame("ScrollFrame", "CowfeeRaidToolsTimelineReferenceScroll", box, "UIPanelScrollFrameTemplate")
    UI:SkinScrollBar(scroll.ScrollBar)
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -28, 6)
    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFontObject(CRTFontEdit)
    edit:SetWidth(BOX_W - 40)
    edit:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    scroll:SetScrollChild(edit)
    scroll:SetScript("OnSizeChanged", function(_, width)
        edit:SetWidth(width)
    end)
    -- a click anywhere in the box types, not only on the lines that have text
    local function focus()
        edit:SetFocus()
        edit:SetCursorPosition(#(edit:GetText() or ""))
    end
    for _, frame in ipairs({ box, scroll }) do
        frame:EnableMouse(true)
        frame:SetScript("OnMouseDown", focus)
    end

    local status = label(f, "", "CRTFontSmall")
    status:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -32)
    status:SetWidth(BOX_W)
    status:SetJustifyH("LEFT")

    local function showMode()
        local entry = editing and Reference:Find(editing)
        if not entry then
            editing = nil
        end
        local where = " \194\183 " .. GROUP_NAMES[ctx.difficulty()]
        mode:SetText((entry and ("Editing " .. Reference.Label(entry.ref)) or "New abilities") .. where)
    end

    local refreshAbilities -- set below, with the abilities list; fill uses it

    -- Fills the box. key is your reference being edited, nil for text to save as your copy (Reference:Add:
    -- into the copy you have for its boss and difficulty, else a new one).
    local function fill(text, key)
        editing = key
        edit:SetText(text or "")
        edit:SetCursorPosition(0)
        status:SetText("")
        showMode()
        if refreshAbilities then
            refreshAbilities() -- the middle list shows your reference while it is open here
        end
    end

    local save = button(f, "Save")
    save:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -6)
    save:SetScript("OnClick", function()
        edit:ClearFocus()
        -- What is typed is checked as typed (so an error names the right line); what is saved is
        -- stamped with the difficulty the page shows, and the box then shows it as saved.
        local typed = edit:GetText()
        local text = Reference.StampDifficulty(typed, ctx.difficulty())
        local ok, errors, replaced
        local _, typedErrors = Reference.Parse(typed)
        if typedErrors then
            errors = typedErrors
        elseif editing then
            -- text moved to another boss or group you have a copy of goes into that copy (Update says which)
            local was, kept = editing, nil
            ok, errors, kept = Reference:Update(editing, text)
            editing = kept or editing
            replaced = ok and kept ~= was
        else
            local key, more = Reference:Add(text)
            ok = key ~= nil
            errors = not ok and more or nil
            replaced = ok and more == true
            editing = key or nil -- a second Save changes this one instead of adding another
        end
        if ok then
            edit:SetText(text)
            -- a reference for another boss is not in this boss's list: say where it went
            local saved = Reference.Parse(text)
            local here = false
            for _, entry in ipairs(ctx.references() or {}) do
                here = here or entry.key == editing
            end
            local sameName = saved and ctx.bossName() and saved.boss:lower() == ctx.bossName():lower()
            local where = (here or sameName) and GROUP_NAMES[ctx.difficulty()] or saved.boss
            where = where .. (replaced and ", replaced your copy" or "")
            if saved and saved.warnings then
                status:SetText("Saved for " .. where .. "\n" .. saved.warnings[1])
                status:SetTextColor(UI.Color("warn")) -- saved, with something to look at: in between
            else
                status:SetText("Saved for " .. where)
                status:SetTextColor(UI.Color("good"))
            end
        else
            local shown = {}
            for i = 1, math.min(MAX_ERRORS, #errors) do
                shown[i] = errors[i]
            end
            status:SetText(table.concat(shown, "\n"))
            status:SetTextColor(UI.Color("bad"))
        end
        showMode()
    end)
    local clear = button(f, "Clear")
    clear:SetPoint("LEFT", save, "RIGHT", 8, 0)
    clear:SetScript("OnClick", function()
        fill("", nil)
    end)

    -- Copies a reference to the other difficulty group as your copy there (into the one you have, else
    -- a new one). Mythic-only rows are left out of a Normal/Heroic copy; a reference that is nothing but
    -- those rows has nothing to copy.
    local function copyTo(entry)
        local group = OTHER_GROUP[ctx.difficulty()]
        local text, removed = Reference.CopyTo(entry.text, group)
        local key, replaced = Reference:Add(text)
        if not key then
            status:SetText("Nothing to copy: every row is Mythic-only")
            status:SetTextColor(UI.Color("bad"))
            return
        end
        status:SetText("Copied to " .. GROUP_NAMES[group] .. (replaced == true and ", replaced your copy" or "")
            .. (removed > 0 and (" (" .. removed .. " Mythic-only row" .. (removed == 1 and "" or "s") .. " left out)") or ""))
        status:SetTextColor(UI.Color("good"))
    end

    -- The encounter ID the Journal knows the page's boss by, or nil.
    local function selectedJournalID()
        local selected = ctx.selectedBoss()
        local refs = selected and ctx.references() or {}
        return selected and Journal:ResolveID(selected, refs[1] and refs[1].ref) or nil
    end

    -- The boss whose Journal abilities fit the box: its Boss and Encounter lines when it has them,
    -- else the selected boss. Returns the encounter ID to ask the Journal (or nil) and a name.
    local function journalBoss()
        local boss, encounterID = Reference.Header(edit:GetText())
        if boss or encounterID then
            return Journal:ResolveID(nil, { boss = boss, encounterID = encounterID }), boss or tostring(encounterID)
        end
        return selectedJournalID(), ctx.bossName()
    end

    local fillIDs = button(f, "Fill spell IDs")
    fillIDs:SetPoint("LEFT", clear, "RIGHT", 8, 0)
    fillIDs:SetScript("OnClick", function()
        edit:ClearFocus()
        local id, name = journalBoss()
        local rows = id and Journal:Rows(id) or {}
        if #rows == 0 then
            status:SetText("No Journal abilities found for " .. (name or "this boss") .. ".")
            status:SetTextColor(UI.Color("bad"))
        else
            local text, n = Reference.FillSpellIDs(edit:GetText(), rows)
            edit:SetText(text)
            status:SetText(n > 0 and ("Added IDs to " .. n .. " line" .. (n == 1 and "" or "s") .. ". Save to keep them.")
                or "No more lines match a Journal ability.")
            status:SetTextColor(UI.Color("good"))
        end
        refreshAbilities()
    end)
    UI.HelpRight(fillIDs, "Fill spell IDs", "Adds [spell N] and [section N] to every line whose name matches one of the boss's Journal abilities, so its icon, tooltip and Journal text are fixed. IDs a line already has are kept, and lines that match nothing are left alone. The Journal is read out of combat with its window closed.")

    -- Right: the selected boss's references.
    local listLabel = label(f, "")
    listLabel:SetPoint("TOPLEFT", f, "TOPLEFT", REFS_X, -8)
    listLabel:SetWidth(310)
    listLabel:SetJustifyH("LEFT")
    listLabel:SetWordWrap(false)
    local empty = label(f, "No ability timelines for this boss yet", "CRTFontSmall")
    empty:SetPoint("TOPLEFT", f, "TOPLEFT", REFS_X, -34)

    local function line(i)
        local l = lines[i]
        if l then
            return l
        end
        l = CreateFrame("Frame", nil, f)
        l:SetSize(LIST_W, ROW_H)
        l:SetPoint("TOPLEFT", f, "TOPLEFT", REFS_X, -30 - (i - 1) * ROW_H)
        l.name = label(l, "", "CRTFontSmall")
        l.name:SetPoint("TOPLEFT", 0, -2)
        l.name:SetWidth(150)
        l.name:SetJustifyH("LEFT")
        l.name:SetWordWrap(false)
        l.kind = label(l, "", "CRTFontSmall")
        l.kind:SetPoint("TOPLEFT", 154, -2)
        l.kind:SetTextColor(0.6, 0.6, 0.6)
        l.delete = button(l, "Delete")
        l.delete:SetPoint("BOTTOMRIGHT", 0, 2)
        l.edit = button(l, "Edit")
        l.edit:SetPoint("RIGHT", l.delete, "LEFT", -4, 0)
        l.copy = button(l, "Copy")
        l.copy:SetPoint("BOTTOMRIGHT", 0, 2)
        l.copyTo = button(l, "")
        l.copyTo:SetPoint("RIGHT", l.edit, "LEFT", -4, 0)
        l.copyTo:SetScript("OnClick", function(self)
            local entry = Reference:Find(self.key)
            if entry then
                copyTo(entry)
            end
        end)
        l.edit:SetScript("OnClick", function(self)
            local entry = Reference:Find(self.key)
            if entry then
                fill(entry.text, entry.key)
            end
        end)
        l.copy:SetScript("OnClick", function(self)
            local entry = Reference:Find(self.key)
            if entry then
                fill(entry.text, nil)
            end
        end)
        -- In use: a radio button per line, one on per boss and difficulty: which of the boss's ability
        -- timelines the Review tab, the alert times, Mech Alerts and the Rehearsal use, shown when it has
        -- more than one (Timeline:ReferenceFor reads the pick). The game's radio template, as Raid Groups'
        -- Raid / Guild choice uses it.
        l.use = CreateFrame("CheckButton", nil, l, "UIRadioButtonTemplate")
        l.use:SetPoint("TOPLEFT", LIST_W - USE_W, 0)
        l.use.Label = label(l, TEXT_USE, "CRTFontSmall")
        l.use.Label:SetPoint("LEFT", l.use, "RIGHT", 2, 0)
        l.use:SetScript("OnClick", function(self)
            local entry = Reference:Find(self.key)
            if entry then
                CRT.Timeline:SetChosenReference(ctx.selectedBoss(), ctx.difficulty(), Reference.ChoiceKey(entry))
            end
            self:SetChecked(true) -- a radio: clicking the one on keeps it on; another moves it (Refresh)
        end)
        l.use:SetScript("OnEnter", function(self)
            UI.TooltipOwner(GameTooltip, self, "ANCHOR_RIGHT", nil, nil, "timeline")
            GameTooltip:SetText(TEXT_USE, 1, 1, 1)
            GameTooltip:AddLine(TEXT_USE_TIP, 0.85, 0.85, 0.85, true)
            GameTooltip:Show()
        end)
        l.use:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)
        l.delete:SetScript("OnClick", function(self)
            local key = self.key
            local entry = Reference:Find(key)
            if not entry then
                return
            end
            confirm("Delete your %s?", Reference.Label(entry.ref), "Delete", function()
                if editing == key then
                    editing = nil
                end
                Reference:Delete(key)
            end)
        end)
        lines[i] = l
        UI:SkinTree(l) -- so the Modern look skins the new buttons
        return l
    end

    -- Right, under the references: the boss's Journal abilities with their spell IDs.
    local abilitiesLabel = label(f, "")
    abilitiesLabel:SetWidth(280)
    abilitiesLabel:SetJustifyH("LEFT")
    abilitiesLabel:SetWordWrap(false)
    UI.HelpRight(abilitiesLabel, TEXT_ROWS.abilities, TEXT_ROWS.abilitiesHelp)
    local abilitiesNone = label(f, "", "CRTFontSmall")
    abilitiesNone:SetWidth(300)
    abilitiesNone:SetJustifyH("LEFT")
    local abilitiesScroll = CreateFrame("ScrollFrame", "CowfeeRaidToolsTimelineAbilitiesScroll", f, "UIPanelScrollFrameTemplate")
    UI:SkinScrollBar(abilitiesScroll.ScrollBar)
    -- the abilities take the middle column from the top down, beside the references (refCount is unused
    -- since the references moved to the right column, kept so the callers stay as they are)
    local function placeAbilities(refCount)
        local top = -8
        abilitiesLabel:ClearAllPoints()
        abilitiesLabel:SetPoint("TOPLEFT", f, "TOPLEFT", LIST_X, top)
        abilitiesNone:ClearAllPoints()
        abilitiesNone:SetPoint("TOPLEFT", f, "TOPLEFT", LIST_X, top - 24)
        abilitiesScroll:ClearAllPoints()
        abilitiesScroll:SetPoint("TOPLEFT", f, "TOPLEFT", LIST_X, top - 22)
        abilitiesScroll:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", LIST_X, 8 + ADD_ROW_H)
        abilitiesScroll:SetWidth(LIST_W - 10)
    end
    placeAbilities(0)
    local abilitiesChild = CreateFrame("Frame", nil, abilitiesScroll)
    abilitiesChild:SetSize(290, 1)
    abilitiesScroll:SetScrollChild(abilitiesChild)
    local abilityLines = {}

    local function abilityLine(i)
        local l = abilityLines[i]
        if l then
            return l
        end
        l = CreateFrame("Button", nil, abilitiesChild)
        l:SetSize(290, ABILITY_H)
        l:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        l:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
        local hl = l:GetHighlightTexture()
        if hl then
            UI.Tint(hl, "SetVertexColor", "heading", 0.12)
        end
        l:SetScript("OnClick", function(self)
            abilityMenu(self)
        end)
        l:SetPoint("TOPLEFT", abilitiesChild, "TOPLEFT", 0, -(i - 1) * ABILITY_H)
        l.icon = l:CreateTexture(nil, "ARTWORK")
        l.icon:SetSize(16, 16)
        l.icon:SetPoint("LEFT", TICK_W, 0)
        l.name = label(l, "", "CRTFontSmall")
        l.name:SetPoint("LEFT", TICK_W + ICON_W, 0)
        l.name:SetWidth(NAME_W)
        l.name:SetJustifyH("LEFT")
        l.name:SetWordWrap(false)
        l.id = label(l, "", "CRTFontSmall")
        l.id:SetPoint("RIGHT", 0, 0)
        l.id:SetTextColor(0.6, 0.6, 0.6)
        l.tag = label(l, "", "CRTFontSmall")
        l.tag:SetPoint("RIGHT", l.id, "LEFT", -6, 0)
        l.tag:SetTextColor(0.85, 0.7, 0.4)
        addRowControls(l)
        abilityLines[i] = l
        UI:SkinTree(l) -- so the Modern look skins the new tick
        return l
    end

    -- Edits the reference open in the box (editing) through its text, one line at a time: yours is
    -- updated; a shipped one is saved as your copy (Reference:Add: into the copy you have for its boss and
    -- difficulty, else a new one; shipped references can't change). The box, the list and the Timeline follow.
    local function applyText(text)
        local entry = editing and Reference:Find(editing)
        local ok, errors
        if entry and entry.own then
            local kept
            ok, errors, kept = Reference:Update(editing, text)
            editing = kept or editing
        else
            local key, more = Reference:Add(text)
            ok = key ~= nil
            errors = not ok and more or nil
            editing = key or editing
            if ok then
                -- shown on the Timeline in place of the shipped one, as a moved phase line is
                CRT.Timeline:PickCopy(ctx.selectedBoss(), ctx.difficulty(), key)
            end
        end
        if ok then
            fill(text, editing)
            ctx.refresh()
        else
            status:SetText(errors and errors[1] or "")
            status:SetTextColor(UI.Color("bad"))
        end
    end

    -- A popup for a phase's start: m:ss or seconds, or empty to leave it for later. onDone(text).
    local PHASE_POPUP = "COWFEERAIDTOOLS_PHASE_START"
    local function askPhaseStart(prompt, current, onDone)
        if not StaticPopupDialogs then
            return
        end
        StaticPopupDialogs[PHASE_POPUP] = StaticPopupDialogs[PHASE_POPUP] or {
            text = "%s",
            button1 = ACCEPT or "Accept",
            button2 = CANCEL or "Cancel",
            hasEditBox = true,
            maxLetters = 12,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
            preferredIndex = 3,
            OnShow = function(dialog, data)
                local e = CRT.UI.PopupEditBox(dialog)
                if e then
                    e:SetText(data and data.current or "")
                    e:HighlightText()
                end
            end,
            OnAccept = function(dialog, data)
                local e = CRT.UI.PopupEditBox(dialog)
                if e and data then
                    data.onDone(strtrim(e:GetText() or ""))
                end
            end,
            EditBoxOnEnterPressed = function(e, data)
                local parent = e:GetParent()
                data = data or (parent and parent.data)
                if data then
                    data.onDone(strtrim(e:GetText() or ""))
                end
                StaticPopup_Hide(PHASE_POPUP)
            end,
            EditBoxOnEscapePressed = function()
                StaticPopup_Hide(PHASE_POPUP)
            end,
        }
        StaticPopup_Show(PHASE_POPUP, prompt, nil, { current = current, onDone = onDone })
    end

    -- Puts a phase (or an intermission) before line `before` of the open reference, asking its start.
    local function addPhase(before, intermission)
        local entry = editing and Reference:Find(editing)
        if not entry then
            return
        end
        local label = Reference.NextPhaseLabel(entry.ref, before, intermission)
        local title = intermission and TEXT_MENU.intermissionTitle or nil
        askPhaseStart(string.format(TEXT_MENU.phasePrompt, label), "", function(timeText)
            if timeText ~= "" and not Reference.ParseTime(timeText) then
                status:SetText("Not a time: " .. timeText)
                status:SetTextColor(UI.Color("bad"))
                return
            end
            applyText(Reference.InsertLine(entry.text, before, Reference.PhaseLine(label, timeText, title)))
        end)
    end

    -- The menu on a phase heading of the open reference: its start time, or take it out.
    local function phaseMenu(l)
        local p, entry = l.phase, editing and Reference:Find(editing)
        if not (p and p.line and entry and MenuUtil and MenuUtil.CreateContextMenu) then
            return
        end
        View.OpenMenu(l, function(root)
            root:CreateTitle(p.title or p.label or "")
            root:CreateButton(TEXT_MENU.setStart, function()
                askPhaseStart(string.format(TEXT_MENU.phasePrompt, p.title or p.label or ""), p.t and View.Format(p.t) or "", function(timeText)
                    if timeText ~= "" and not Reference.ParseTime(timeText) then
                        status:SetText("Not a time: " .. timeText)
                        status:SetTextColor(UI.Color("bad"))
                        return
                    end
                    applyText(Reference.ReplaceLine(entry.text, p.line, Reference.PhaseLine(p.label or "P2", timeText, p.title)))
                end)
            end)
            root:CreateButton(TEXT_MENU.removePhase, function()
                applyText(Reference.ReplaceLine(entry.text, p.line, nil))
            end)
        end)
    end

    -- The menu on an ability (left or right click). With its spell: your own labels for it
    -- (Timeline:SetAbility) and Make a Mech Alert, which opens the Mech Alerts tab on it. On a row of the
    -- open reference: also Add phase here and Add intermission here, put just before it.
    abilityMenu = function(l)
        if l.phase then
            phaseMenu(l)
            return
        end
        local boss, row = l.boss, l.row
        if not (row and MenuUtil and MenuUtil.CreateContextMenu) then
            return
        end
        View.OpenMenu(l, function(root)
            AbilityMenu.Fill(root, boss, row, row.name)
            if row.own and not l.refRow then
                root:CreateDivider()
                root:CreateButton(TEXT_MENU.remove, function()
                    Journal:RemoveCustom(boss, row.spellID)
                end)
            end
            if l.refRow and row.line then
                root:CreateDivider()
                root:CreateButton(TEXT_MENU.addPhase, function()
                    addPhase(row.line, false)
                end)
                root:CreateButton(TEXT_MENU.addIntermission, function()
                    addPhase(row.line, true)
                end)
            end
        end)
    end

    -- One line of the list: an ability (its icon, name in its type's color, a tag, its spell ID), or on
    -- the open reference a phase heading (gold, its start or "no start yet").
    local function showAbility(l, id, row, refRow)
        local Timeline = CRT.Timeline
        l.boss, l.row, l.refRow, l.phase = id, row, refRow, nil
        l.pageBoss = ctx.selectedBoss()
        local spellID = row.spellID ~= 0 and row.spellID or nil
        local a = spellID and Timeline.Ability and Timeline:Ability(id, spellID) or nil
        local typeKey = (a and a.type) or (row.types and row.types[1])
        local t = typeKey and Reference.TYPES[typeKey]
        l.icon:SetTexture(row.icon or 134400)
        l.icon:Show()
        l.name:SetPoint("LEFT", TICK_W + ICON_W, 0)
        l.name:SetText((a and a.name) or row.name or "")
        if t then
            l.name:SetTextColor(t.color[1], t.color[2], t.color[3])
        else
            l.name:SetTextColor(1, 1, 1)
        end
        local tag = (row.own and TEXT_ROWS.yours) or (a and a.row and TEXT_ROW) or ""
        if refRow and #(row.casts or {}) == 0 then
            tag = TEXT_MENU.noTimes
        end
        if Timeline.DevMode() and Timeline:Hidden(id, row.name) then
            tag = TEXT_MENU.hidden
        end
        l.tag:SetText(tag)
        l.id:SetText(spellID and tostring(spellID) or "")
        -- a row of the open ability timeline is hidden by name for the page's boss, so it gets a tick
        -- only when the box is that boss's
        showRowControls(l, not refRow or (l.pageBoss ~= nil and id == selectedJournalID()))
        l:Show()
    end

    local function showPhase(l, p)
        l.boss, l.row, l.refRow, l.phase = nil, nil, nil, p
        l.icon:Hide()
        l.name:SetPoint("LEFT", 0, 0)
        showRowControls(l, false)
        l.name:SetText(p.title or p.label or "") -- "Intermission: Ritual of Awakening", not its number
        l.name:SetTextColor(UI.Color("heading"))
        l.tag:SetText("")
        l.id:SetText(p.pull and "" or (p.t and View.Format(p.t) or TEXT_MENU.noStart))
        l:Show()
    end

    local abilitiesFor -- the encounter ID the list was last filled for, so typing doesn't refill it
    local addEdit, addButton = ReferencePage.AddSpellRow(f, function()
        return abilitiesFor
    end)
    refreshAbilities = function()
        local id, name = journalBoss()
        abilitiesFor = id
        local rows = id and Journal:Rows(id) or {}
        local entry = editing and Reference:Find(editing)
        local n = 0
        if entry then
            -- the open reference: its abilities under its phases, in the order they are written
            abilitiesLabel:SetText(TEXT_MENU.refHeading .. (entry.ref.boss and (": " .. entry.ref.boss) or ""))
            local items = {}
            for _, p in ipairs(entry.ref.phases or {}) do
                items[#items + 1] = { line = p.line or 0, phase = p }
            end
            for _, p in ipairs(entry.ref.pending or {}) do
                items[#items + 1] = { line = p.line or 0, phase = p }
            end
            for _, r in ipairs(entry.ref.rows or {}) do
                items[#items + 1] = { line = r.line or 0, row = r }
            end
            table.sort(items, function(x, y)
                return x.line < y.line
            end)
            n = n + 1
            showPhase(abilityLine(n), { label = TEXT_MENU.pullPhase, pull = true })
            local byID = {}
            for _, r in ipairs(rows) do
                byID[r.spellID] = r
            end
            local Lanes = CRT.TimelineLanes
            for _, it in ipairs(items) do
                n = n + 1
                if it.phase then
                    showPhase(abilityLine(n), it.phase)
                else
                    local r = it.row
                    local spellID = Lanes and Lanes.RowSpell(r, id, rows) or r.spellID or 0
                    local j = byID[spellID]
                    showAbility(abilityLine(n), id, {
                        name = r.name, spellID = spellID, types = r.types, tags = r.tags or (j and j.tags),
                        icon = j and j.icon, casts = r.casts, line = r.line,
                    }, true)
                end
            end
        else
            abilitiesLabel:SetText("Journal abilities" .. (name and (": " .. name) or ""))
            for _, row in ipairs(rows) do
                n = n + 1
                showAbility(abilityLine(n), id, row, false)
            end
        end
        for i = n + 1, #abilityLines do
            abilityLines[i]:Hide()
        end
        abilitiesChild:SetHeight(math.max(1, n * ABILITY_H))
        abilitiesNone:SetText(name and "No Journal abilities found" or "No boss picked")
        abilitiesNone:SetShown(n == 0)
        -- your own spells are Journal rows: not while the list shows an open ability timeline
        addEdit:SetEnabled(not entry)
        addButton:SetEnabled(not entry)
    end
    edit:SetScript("OnTextChanged", function()
        local id = journalBoss()
        if id ~= abilitiesFor then
            refreshAbilities()
        end
    end)

    -- Puts text in the box: as new text (Save saves it as your copy for its boss and difficulty,
    -- replacing the one you have), or as your reference key when given (the Journal's Send to
    -- Timeline saves first, then opens it here).
    function tab:Fill(text, key)
        fill(text or "", key)
    end

    function tab:Refresh()
        refreshAbilities()
        local boss = ctx.selectedBoss()
        listLabel:SetText(boss and ("Ability timelines for " .. (ctx.bossName() or tostring(boss)) .. " (" .. GROUP_NAMES[ctx.difficulty()] .. ")") or "Pick a boss on the Review tab")
        local refs = boss and ctx.references() or {}
        -- the one the Review tab shows (the one picker), ticked In use when there is a choice
        local inUse = #refs > 1 and CRT.Timeline:ReferenceFor(boss, ctx.difficulty(), ctx.bossName(), nil, refs) or nil
        -- a reference that is no longer in this list (another difficulty or boss) is not edited any more:
        -- Save then adds a new one and the box keeps its text
        if editing then
            local listed = false
            for _, entry in ipairs(refs) do
                listed = listed or entry.key == editing
            end
            if not listed then
                editing = nil
            end
        end
        for i, entry in ipairs(refs) do
            local l = line(i)
            l.name:SetText(Reference.Label(entry.ref))
            l.kind:SetText(entry.own and "yours" or "shipped")
            l.edit.key, l.delete.key, l.copy.key = entry.key, entry.key, entry.key
            l.edit:SetShown(entry.own)
            l.delete:SetShown(entry.own)
            l.copy:SetShown(not entry.own)
            l.copyTo.key = entry.key
            l.copyTo:SetText("Copy to " .. GROUP_NAMES[OTHER_GROUP[ctx.difficulty()]])
            l.copyTo:ClearAllPoints()
            l.copyTo:SetPoint("RIGHT", entry.own and l.edit or l.copy, "LEFT", -4, 0)
            l.copyTo:Show()
            l.use.key = entry.key
            l.use:SetChecked(inUse ~= nil and inUse.key == entry.key)
            l.use:SetShown(inUse ~= nil)
            l.use.Label:SetShown(inUse ~= nil)
            l:Show()
        end
        for i = #refs + 1, #lines do
            lines[i].use:Hide()
            lines[i].use.Label:Hide()
            lines[i]:Hide()
            lines[i].edit:Hide()
            lines[i].delete:Hide()
            lines[i].copy:Hide()
            lines[i].copyTo:Hide()
        end
        empty:SetShown(boss ~= nil and #refs == 0)
        placeAbilities(#refs)
        showMode()
    end

    f:SetScript("OnShow", function()
        ctx.refresh()
    end)
    return tab
end
