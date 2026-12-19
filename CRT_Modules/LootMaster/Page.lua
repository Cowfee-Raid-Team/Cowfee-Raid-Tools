local ADDON, CRT = ...

-- The Loot Master page (/crt loot settings), with five tabs (Wishlists, the raiders' saved wishlists, is
-- LootMaster/WishlistTab.lua, before Settings):
--   Tonight       My Loot on the left, for everyone: a card that opens your loot popup and All loot rolls;
--                 Master loot on the right, the looter's side: CRT Looting, the session, its buttons, Held
--                 boss loot, Add from bags and the session's items (LootMaster/Tonight.lua builds both)
--   Raider Score  every player's score from the Late Tracker's nights (LootMaster/Score.lua), with a Team filter
--   Loot filter   which items open a loot session (LootMaster/FilterTab.lua, rules in Filter.lua)
--   Settings      the response buttons raiders see (label, colour, weight, icon, order), how long they
--                 have to answer, the award message, the Raider Score weights, loot authority, the
--                 leader's Sync master loot (LootMaster/Sync.lua), and where tooltips open (two
--                 dropdowns, each with its spot picker)
-- Laid out for the main window's page area (UI.PAGE_W x UI.PAGE_H, 1026 x 612) with nothing scrolling but the score list.
-- Layout numbers are in L; wording in TEXT.

local LM = CRT.LootMaster
local UI = CRT.UI

local L = {
    tabH = 26, tabTop = -36, body = -66,
    col1 = 8, col2 = 430, col3 = 724,
    respRow = 30, respTop = -30,
    label = 104, weight = 40, icon = 120,
    sliderLabel = 118, sliderW = 110,
    scoreRow = 20,
    scoreTeamGap = 30, scoreTeamW = 130, -- the Team filter right of the score list: past its scroll bar, its dropdown's width
    authorityRows = LM.AUTHORITY_MAX, -- named players with loot authority
    -- the Loot authority Add row: "Add", the guild dropdown, then a box filling the rest of the column
    addLabel = 30, addPick = 146, addGap = 12, addEdge = 4, -- addGap: the box's border art starts ~5 left of it
    dropdownGap = 5, -- UI.Dropdown's gap between its label and the dropdown
    previewLines = 4, -- the award preview is cut after this many lines, so it never reaches Sync
    -- Sync master loot, in the second column under the award message: "Sync to", the dropdown, a box
    syncTop = -306, syncLabel = 46, syncPick = 124,
    -- Tooltips, in the first column under the response buttons (which end near -322 with all eight): two
    -- dropdown rows, each with its spot picker beside it (UI.SPOT_PICKER_H, 70, high), the last ending near
    -- -488, above the tab's bottom at -494. The pickers end near x 421, before the second column.
    tooltipTop = -328, tooltipLabel = 110, tooltipPick = 160, tooltipPairGap = 2,
    -- Items a raider can't use, under Sync master loot (which ends near -410), its long line wrapped in two
    specsTop = -416,
    -- CRT Looting starts under Loot authority's Add row; the third column's places are in SettingsLayout.lua
}
L.col3W = UI.PAGE_W - L.col3 - 8 -- the third column, to the page's right margin
L.col2W = L.col3 - L.col2 - 12 -- the second column, with a gap before the third

local TEXT = CRT.Locale("LootMaster.Page", {
    title = "Loot Master",
    help = {
        "Run the loot: the raid leader gives each boss item out from one window, and every raider with CRT answers from a popup.",
        { "Tonight", "My Loot opens your popup; Master loot is the looter's side." },
        { "Loot filter", "picks which items open a session." },
        { "Settings", "has the raiders' buttons." },
        "/crt loot test tries it with sample items.",
    },
    tonight = "Tonight",
    score = "Raider Score",
    filter = "Loot filter",
    wishlists = "Wishlists",
    settings = "Settings",
    crtLooting = "CRT Looting",
    scoreHelp = "From the Late Tracker's saved nights: everyone starts at 100, a late arrival or a no-show costs points, and points come back every week. The weights are on the Settings tab. Players with no night counted have no score.",
    scoreEmpty = "No Late Tracker nights in the time counted yet.",
    scoreTeam = "Team",
    scoreTeamHelp = {
        "Keeps the scores to one team's nights: the team picked on General Settings > Appearance > Team raids when "
            .. "the night started.",
        { "All", "every team raid night." },
        { "Before teams", "nights from before you had teams of your own." },
        "The Master loot window scores by tonight's team. Shown once nights of two teams are counted.",
    },
    responses = "Response buttons",
    responsesHelp = {
        "The buttons raiders see, in this order. Click the colour to change it.",
        { "Weight", "sorts the looter's list, higher first." },
        { "Icon", "adds one of the game's loot icons." },
        "At most 8; the last one (Pass) weighs 0 and can't be removed, only renamed. Every answer gets a roll, and an item can be given for any answer. Raiders always see the leader's set.",
    },
    add = "Add", reset = "Defaults",
    looting = "Looting",
    lootingHelp = "How long raiders have to answer an item before its popup closes.",
    responseTime = "Time to answer",
    scoreSettings = "Raider Score",
    scoreSettingsHelp = {
        "For each night counted where a player was expected:",
        { "No-show", "the points a no-show costs." },
        { "Late", "the points a late arrival costs, plus Per 10 min for every full ten minutes." },
        { "Back each week", "how much each penalty shrinks every week." },
        { "Count the last", "only the last weeks you pick count." },
    },
    showScore = "Show the Score column",
    tieOrder = "Order equal answers by",
    tieOrderHelp = {
        "How the Master loot window orders players who gave the same answer.",
        { "Wishlist, then Raider Score", "a Big upgrade first, then the higher score, then the higher roll. This is the default." },
        { "Raider Score, then wishlist", "the higher score first, then the better wishlist rank, then the roll." },
        { "Wishlist only", "the wishlist rank, then the roll." },
        { "Raider Score only", "the score, then the roll." },
        "A header you click in the loot window still sorts first.",
    },
    authority = "Loot authority",
    authorityHelp = "Who may run loot: start a session, give items out, show popups again, roll again and end it. Everyone else gets the raider window only. Raiders accept a session only from the raid leader or a name on the leader's list, so your list counts while you lead.",
    authorityLeader = "The raid leader",
    authorityAlso = "Also these players:",
    authorityAdd = "Add",
    authorityPick = "Pick a guild member",
    authorityType = "Type a name",
    authorityNone = "(nobody yet)",
    late = "Late", per10 = "Per 10 min", noShow = "No-show", recover = "Back each week", weeks = "Count the last",
    colLabel = "Label", colWeight = "Weight", colIcon = "Icon",
    noIcon = "No icon",
    guildStream = "Guild: %s",
    specs = "Items a raider can't use",
    specsHelp = "Each raider's own CRT answers an item for them when they can't use it: no spec of theirs is listed for it, a Classes line without their class, another class's armour type, or a weapon type the game marks red for them. It is left off their popup, and the Master loot window shows it with an 'auto' tag and why. The answer is always Transmog and gets a roll. Only a clear answer from the game counts; anything unclear shows the item as normal. Raiders who tick Show me items I can't use see them with their buttons off. Flasks, potions and other items you don't wear are open to everyone, unless they have a Classes line.",
    showAll = "Show me items I can't use (greyed out, just for you)",
    partyHelp = "CRT Looting is for raids. With Enable in party on, a party leader can turn it on in a raid instance too, and your CRT follows a party leader who did. Finder groups never count.",
    enableInParty = "Enable in party",
    award = "Award message",
    awardHelp = "Sent when you give an item out: %i is the item, %p the player, %r their answer and %v their roll. Your guild's channels are listed too; picking one adds it to your chat. When the place isn't open to you (Raid out of a raid, chat locked in a fight), only you see it, with the reason.",
    awardVars = "%i item   %p player   %r answer   %v roll",
    channel = "Send to",
    noRoll = "If no roll, %v is",
    preview = "Preview:",
    tooltip = "Tooltips",
    tooltipHelp = {
        "Tooltip position is where every Loot Master tooltip opens: on this page, in both loot windows, the popup and Boss loot.",
        { "Use the general setting", "follows General Settings." },
        { "Outside the window", "puts it just past the edge of the window you are in, on the spot you click in the box beside it. Clicking the lit spot again goes back to each tooltip on its own side." },
        "Item tabs is where an item's tooltip opens when you hover its icon in the Master loot window and All loot rolls.",
        { "Same as above", "follows Tooltip position." },
        { "Next to the window", "puts it on the side of the window you click in the box beside it; a corner puts it flush with that corner of the window." },
        "Clicking a spot also picks it in the dropdown.",
    },
    lootWindow = "Master loot window",
    itemTabs = "Item tabs",
    -- why a greyed control can't be used (UX rule 5), on its tooltip
    scoreOffWhy = "Tick Show the Score column to change this.",
    syncLeaderWhy = "Only the group leader can sync Master Loot.",
    pickerWhy = "Used with Next to the window under Item tabs. Click a side to switch to it.",
    channels = {
        { key = "RAID", label = "Raid" }, { key = "RAID_WARNING", label = "Raid warning" }, { key = "PARTY", label = "Party" },
        { key = "GUILD", label = "Guild" }, { key = "OFFICER", label = "Officer" }, { key = "SELF", label = "Only you" },
        { key = "NONE", label = "Don't send" },
    },
    sync = "Sync master loot",
    syncHelp = "Only the raid leader can sync. It sends your Loot Master settings to the player you pick and to everyone on your Loot authority list who is in the group, replacing theirs: buttons, Time to answer, the award message, the Raider Score weights, the loot filter and the authority list. Their window places and sort stay their own. The line under the button says who got it.",
    syncTo = "Sync to",
    syncPickOne = "Pick a player",
    syncNobody = "(no one with CRT found yet)",
    syncType = "Type a name",
})

local page
local tabButtons, tabFrames = {}, {}
local currentTab = "tonight"
local refreshers = {}

local function skin(frame, alpha)
    frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    frame:SetBackdropColor(0, 0, 0, alpha or 0.5)
    frame:SetBackdropBorderColor(0.35, 0.35, 0.35, 1)
end

-- A button as wide as its label, measured again when its label or the text size changes (UI.FitButton).
local function makeButton(parent, label)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetNormalFontObject(CRTFontStandard)
    b:SetHighlightFontObject(CRTFontStandardHighlight)
    b:SetDisabledFontObject(CRTFontStandardDisable)
    b:SetText(label)
    b:SetHeight(24)
    UI.FitButton(b)
    return b
end

local function heading(f, x, y, text, help)
    local h = f:CreateFontString(nil, "OVERLAY", "CRTFontNormal")
    h:SetPoint("TOPLEFT", x, y)
    h:SetText(text)
    if help then
        UI.HelpRight(h, text, help)
    end
    return h
end

local function check(f, x, y, text, get, set)
    local c = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    c:SetSize(24, 24)
    c:SetPoint("TOPLEFT", x, y)
    c.label = f:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    c.label:SetPoint("LEFT", c, "RIGHT", 2, 0)
    c.label:SetText(text)
    c:SetScript("OnClick", function(self)
        set(self:GetChecked() and true or false)
    end)
    refreshers[#refreshers + 1] = function()
        c:SetChecked(get() and true or false)
    end
    return c
end

-- placeholder (optional): grey text shown in the empty box while it doesn't have focus.
local function editBox(parent, width, onCommit, placeholder)
    local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    e:SetAutoFocus(false)
    e:SetFontObject(CRTFontHighlight)
    e:SetSize(width, 20)
    local hint
    local function showHint()
        if hint then
            hint:SetShown(not e:HasFocus() and (e:GetText() or "") == "")
        end
    end
    local function commit(self)
        self:ClearFocus()
        onCommit(strtrim(self:GetText() or ""))
    end
    e:SetScript("OnEnterPressed", commit)
    e:SetScript("OnEditFocusLost", function(self)
        onCommit(strtrim(self:GetText() or ""))
        showHint()
    end)
    e:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    if placeholder then
        hint = e:CreateFontString(nil, "OVERLAY", "CRTFontHighlight")
        hint:SetPoint("LEFT", 1, 0)
        hint:SetTextColor(0.5, 0.5, 0.5)
        hint:SetText(placeholder)
        e:HookScript("OnEditFocusGained", showHint) -- hooked: the template's own handlers still run
        e:HookScript("OnTextChanged", showHint)
        e.showHint = showHint
    end
    return e
end

-- Makes an edit box as tall as another control, its template's border art too (the art keeps its own
-- height otherwise). Art the template doesn't have is skipped.
local function matchHeight(e, h)
    e:SetHeight(h)
    for _, key in ipairs({ "Left", "Middle", "Right" }) do
        local art = e[key]
        if type(art) == "table" and art.SetHeight then
            art:SetHeight(h)
        end
    end
end

-- Tonight -------------------------------------------------------------------------------------------

-- Tonight's two columns, My Loot and Master loot, are built by LootMaster/Tonight.lua.
local function buildTonight(f)
    LM.BuildTonight(f, { heading = heading, refreshers = refreshers })
end

-- Raider Score ----------------------------------------------------------------------------------------

local SCORE_COLS = {
    { key = "name", x = 4, w = 180, title = "Player" },
    { key = "score", x = 188, w = 60, title = "Score" },
    { key = "nights", x = 252, w = 60, title = "Nights" },
    { key = "late", x = 316, w = 60, title = "Late" },
    { key = "never", x = 380, w = 70, title = "No-show" },
    { key = "last", x = 454, w = 110, title = "Last miss" },
}

local SCORE_VALUES = {
    name = function(t) return t.name:lower() end,
    score = function(t) return t.score end,
    nights = function(t) return t.nights end,
    late = function(t) return t.late end,
    never = function(t) return t.never end,
    last = function(t) return t.lastMiss or 0 end,
}

local refresh -- the page's refresh, set below
-- The Team filter's key picked (LM.ScoreFilter), nil for none: tonight's team while it has nights counted, else All.
-- Kept for the session, as the Late Tracker's.
local scorePick

-- The Team filter right of the list (CRT_Core/TeamFilter.lua's entries, as the Late Tracker's History), there only
-- while the nights counted are of two teams or more. The label as wide as its word at every text size.
local function buildScoreTeam(f, box)
    local dropdown = UI.Dropdown(f, TEXT.scoreTeam, {
        options = function()
            return select(2, LM.ScoreFilter(scorePick))
        end,
        labelWidth = 40,
        width = L.scoreTeamW,
        get = function()
            return (LM.ScoreFilter(scorePick))
        end,
        set = function(key)
            scorePick = key
            refresh()
        end,
    })
    dropdown:SetPoint("TOPLEFT", box, "TOPRIGHT", L.scoreTeamGap, 0)
    local help = UI.HelpRight(dropdown, TEXT.scoreTeam, TEXT.scoreTeamHelp)
    local function fit()
        if UI.FitDropdownLabel then
            UI.FitDropdownLabel(dropdown, nil, L.scoreTeamW)
        end
    end
    fit()
    if UI.OnFonts then
        UI:OnFonts(fit)
    end
    local inner = dropdown.refresh
    dropdown.refresh = function()
        fit()
        local on = select(3, LM.ScoreFilter(scorePick))
        dropdown:SetShown(on)
        if help and help.SetShown then
            help:SetShown(on)
        end
        inner()
    end
    return dropdown
end

local function buildScore(f)
    heading(f, L.col1, -8, TEXT.score, TEXT.scoreHelp)
    local sorter = UI.SortHeaders(f, SCORE_COLS, {
        x = L.col1, y = -36,
        get = function()
            local s = LM:Settings().sort
            return s.scoreKey or "score", s.scoreDir or 1
        end,
        set = function(key, dir)
            local s = LM:Settings().sort
            s.scoreKey, s.scoreDir = key, dir
            refresh()
        end,
    })
    local empty = f:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    empty:SetPoint("TOPLEFT", L.col1 + 4, -62)
    empty:SetText(TEXT.scoreEmpty)
    local box = CreateFrame("Frame", nil, f, "WowScrollBoxList")
    box:SetPoint("TOPLEFT", L.col1, -56)
    box:SetSize(580, 1)
    box:SetPoint("BOTTOM", 0, 8)
    local back = CreateFrame("Frame", nil, f, "BackdropTemplate")
    back:SetPoint("TOPLEFT", box, -2, 2)
    back:SetPoint("BOTTOMRIGHT", box, 2, -2)
    back:SetFrameLevel(math.max(0, box:GetFrameLevel() - 1))
    skin(back, 0.35)
    local bar = CreateFrame("EventFrame", nil, f, "MinimalScrollBar")
    UI:SkinScrollBar(bar)
    bar:SetPoint("TOPLEFT", box, "TOPRIGHT", 8, 0)
    bar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 8, 0)
    local v = CreateScrollBoxListLinearView()
    v:SetElementExtent(L.scoreRow)
    v:SetElementInitializer("Frame", function(row, t)
        if not row.cols then
            row.cols = {}
            for _, c in ipairs(SCORE_COLS) do
                local fs = row:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
                fs:SetPoint("LEFT", c.x, 0)
                fs:SetWidth(c.w)
                fs:SetJustifyH("LEFT")
                fs:SetWordWrap(false)
                row.cols[c.key] = fs
            end
        end
        row.cols.name:SetText(Ambiguate(t.name, "short"))
        local s = t.score
        row.cols.score:SetText(s >= 90 and UI.GoodText(s) or (s >= 70 and UI.WarnText(s) or UI.BadText(s)))
        row.cols.nights:SetText(t.nights)
        row.cols.late:SetText(t.late)
        row.cols.never:SetText(t.never)
        row.cols.last:SetText(t.lastMiss and date("%Y-%m-%d", t.lastMiss) or "")
    end)
    ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, v)
    local team = buildScoreTeam(f, box)
    refreshers[#refreshers + 1] = function()
        if not f:IsVisible() then
            return
        end
        team.refresh()
        local list = LM.ScoreList((LM.ScoreFilter(scorePick)))
        local s = LM:Settings().sort
        local key, dir = s.scoreKey or "score", s.scoreDir or 1
        local value = SCORE_VALUES[key]
        if value then
            table.sort(list, function(a, b)
                local x, y = value(a), value(b)
                if x == y then
                    return a.name:lower() < b.name:lower()
                end
                if dir < 0 then
                    return x > y
                end
                return x < y
            end)
        end
        sorter.refresh()
        empty:SetShown(#list == 0)
        box:SetDataProvider(CreateDataProvider(list))
    end
end

-- Settings -------------------------------------------------------------------------------------------

local respRows = {}
local NO_ICON = "~none~" -- the icon dropdown's key for no icon

-- A small square button with a character on it (move up / down).
local function smallButton(parent, text)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(18, 18) -- fixed width: a square with one character (move up / down)
    skin(b, 0.5)
    b.text = b:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    b.text:SetPoint("CENTER", 0, 1)
    b.text:SetText(text)
    b:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
    b:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.15)
    b:SetScript("OnEnable", function(self)
        self.text:SetAlpha(1)
    end)
    b:SetScript("OnDisable", function(self)
        self.text:SetAlpha(0.3)
    end)
    return b
end

local function responseRow(f, i)
    local r = respRows[i]
    if r then
        return r
    end
    r = CreateFrame("Frame", nil, f)
    r:SetSize(400, L.respRow)
    r:SetPoint("TOPLEFT", L.col1, L.respTop - 20 - (i - 1) * L.respRow)
    r.up = smallButton(r, "^")
    r.up:SetPoint("LEFT", 0, 0)
    r.down = smallButton(r, "v")
    r.down:SetPoint("LEFT", r.up, "RIGHT", 2, 0)
    r.swatch = CreateFrame("Button", nil, r, "BackdropTemplate")
    r.swatch:SetSize(20, 20)
    r.swatch:SetPoint("LEFT", r.down, "RIGHT", 8, 0)
    r.swatch:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    r.swatch:SetBackdropBorderColor(0, 0, 0, 1)
    r.label = editBox(r, L.label, function(text)
        if r.key and text ~= "" then
            LM:UpdateResponse(r.key, { label = text })
        end
    end)
    r.label:SetPoint("LEFT", r.swatch, "RIGHT", 10, 0)
    -- 12 letters (LM.LABEL_MAX), so all 8 buttons fit on the raider popup in two rows
    r.label:SetMaxLetters(LM.LABEL_MAX)
    r.weight = editBox(r, L.weight, function(text)
        if r.key and tonumber(text) then
            LM:UpdateResponse(r.key, { weight = tonumber(text) })
        end
    end)
    r.weight:SetPoint("LEFT", r.label, "RIGHT", 10, 0)
    r.weight:SetNumeric(true)
    r.weight:SetMaxLetters(3)
    -- the icon: a dropdown of Blizzard's group loot icons, each shown in the list
    r.icon = UI.Dropdown(r, "", {
        labelWidth = 0, width = L.icon,
        options = function()
            local out = { { key = NO_ICON, label = TEXT.noIcon } }
            for _, ic in ipairs(LM.ICONS) do
                out[#out + 1] = { key = ic.key, label = LM.IconMarkup(ic.key, 16) .. " " .. ic.label }
            end
            return out
        end,
        get = function()
            local resp = r.key and LM:Response(r.key)
            return resp and resp.icon or NO_ICON
        end,
        set = function(v)
            if r.key then
                LM:UpdateResponse(r.key, { icon = v == NO_ICON and "" or v })
            end
        end,
    })
    r.icon:SetPoint("LEFT", r.weight, "RIGHT", 6, 0)
    r.remove = CreateFrame("Button", nil, r, "UIPanelCloseButton")
    r.remove:SetSize(20, 20)
    r.remove:SetPoint("LEFT", r.icon, "RIGHT", 4, 0)
    UI:SkinCloseButton(r.remove)
    r.up:SetScript("OnClick", function()
        LM:MoveResponse(r.key, -1)
    end)
    r.down:SetScript("OnClick", function()
        LM:MoveResponse(r.key, 1)
    end)
    r.remove:SetScript("OnClick", function()
        LM:RemoveResponse(r.key)
    end)
    r.swatch:SetScript("OnClick", function()
        local resp = LM:Response(r.key)
        if resp then
            UI.PickColor(resp.color, function(c)
                LM:UpdateResponse(r.key, { color = { c[1], c[2], c[3] } })
            end)
        end
    end)
    respRows[i] = r
    return r
end

local function slider(f, x, y, text, key, format)
    local lim = LM.LIMITS[key]
    local row = UI.Slider(f, text, {
        min = lim[1], max = lim[2], step = lim[3], labelWidth = L.sliderLabel, width = L.sliderW,
        format = format,
        get = function()
            return LM:Settings().score[key]
        end,
        set = function(v)
            LM:Settings().score[key] = v
            LM.ScoreChanged()
        end,
        enabledIf = function()
            return LM:Settings().score.show and true or false, TEXT.scoreOffWhy
        end,
    })
    row:SetPoint("TOPLEFT", x, y)
    refreshers[#refreshers + 1] = row.refresh
    return row
end

-- Sync master loot: "Sync to" a group member with CRT (or a typed name), and the button; the line under it
-- says who got it. Only the raid leader in a group can use it.
local function buildSync(f)
    heading(f, L.col2, L.syncTop, TEXT.sync, TEXT.syncHelp)
    local picked -- the name picked in the dropdown; a typed name wins over it
    local typed
    local function canSync()
        return LM:CanSync(), TEXT.syncLeaderWhy -- ok, reason (UX rule 5)
    end
    local pick = UI.Dropdown(f, TEXT.syncTo, {
        labelWidth = L.syncLabel, width = L.syncPick, maxHeight = 300,
        options = function()
            local out = { { key = "", label = TEXT.syncPickOne } }
            local targets = LM:SyncTargets()
            for _, name in ipairs(targets) do
                local unit = LM.UnitOf(name)
                local class = unit and select(2, UnitClass(unit))
                if issecretvalue and issecretvalue(class) then
                    class = nil
                end
                local c = class and (C_ClassColor and C_ClassColor.GetClassColor(class) or RAID_CLASS_COLORS[class])
                local label = CRT.ShortName(name) -- drawn without the realm; the key keeps the full name to sync to
                out[#out + 1] = { key = name, label = c and c:WrapTextInColorCode(label) or label }
            end
            if #targets == 0 then
                out[#out + 1] = { key = "~nobody~", label = TEXT.syncNobody, disabled = true }
            end
            return out
        end,
        get = function()
            return picked or ""
        end,
        set = function(v)
            picked = v ~= "" and v or nil
            typed:SetText("")
            typed.showHint()
        end,
        enabledIf = canSync,
    })
    pick:SetPoint("TOPLEFT", L.col2, L.syncTop - 20)
    local boxW = L.col2W - L.syncLabel - L.dropdownGap - L.syncPick - L.addGap - L.addEdge
    typed = editBox(f, boxW, function(text)
        if text ~= "" then
            picked = nil
            pick.refresh()
        end
    end, TEXT.syncType)
    local dropH = pick.Dropdown:GetHeight()
    matchHeight(typed, (dropH and dropH >= 16) and dropH or 26)
    UI:SkinEditBox(typed)
    typed:SetPoint("LEFT", pick.Dropdown, "RIGHT", L.addGap, 0)
    local status = f:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    local button = UI.PanelButton(f, TEXT.sync, 24, function()
        local name = strtrim(typed:GetText() or "")
        LM:SyncTo(name ~= "" and name or picked)
        refresh()
    end)
    button:SetPoint("TOPLEFT", L.col2 + 4, L.syncTop - 58)
    -- greyed out during chat lockdown, with the reason on hover (motion scripts run while disabled)
    button:SetMotionScriptsWhileDisabled(true)
    button:SetScript("OnEnter", function(self)
        -- the reason in red (UX rule 5): not the leader, or chat is locked
        local why = (not LM:CanSync() and TEXT.syncLeaderWhy) or LM:SyncBlocked()
        if why then
            UI.TooltipOwner(GameTooltip, self, "ANCHOR_RIGHT", nil, nil, "lootmaster")
            GameTooltip:SetText(TEXT.sync)
            UI.DisabledReason(GameTooltip, why)
            GameTooltip:Show()
        end
    end)
    button:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    -- a greyed button gets no clicks: during the lockdown a cover over it takes the click and says why in red
    local cover = CreateFrame("Frame", nil, f)
    cover:SetAllPoints(button)
    cover:SetFrameLevel(button:GetFrameLevel() + 5)
    cover:EnableMouse(true)
    cover:SetScript("OnMouseUp", function(_, mouseButton)
        if mouseButton == "LeftButton" then
            LM.ShowError(LM.LOCKDOWN_ERROR)
        end
    end)
    cover:SetScript("OnEnter", function()
        button:GetScript("OnEnter")(button)
    end)
    cover:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    cover:Hide()
    -- the typed name's box, greyed with the dropdown, says why too (UI.DisabledCover)
    local typedWhy = UI.DisabledCover(typed, function()
        return TEXT.syncTo
    end)
    status:SetPoint("TOPLEFT", L.col2, L.syncTop - 90)
    status:SetWidth(L.col2W)
    status:SetJustifyH("LEFT")
    refreshers[#refreshers + 1] = function()
        local on = canSync()
        pick.refresh()
        typed:SetEnabled(on)
        typedWhy:Set(on, TEXT.syncLeaderWhy)
        typed.showHint()
        button:SetEnabled(on and not LM:SyncBlocked())
        cover:SetShown(on and LM:SyncBlocked() ~= nil)
        -- "Synced to": the good colour in a Modern theme, plain in Default: Blizzard, as before themes
        status:SetText(LM:SyncStatus(UI:IsModern() and UI.GoodText or nil) or "") -- not a theme colour
        if on and f:IsVisible() then
            LM:SyncPing() -- who has CRT, for the list (at most every SYNC_PING_SECONDS)
        end
    end
end

-- Tooltips: Tooltip position, the lootmaster area's (UI/Tooltip.lua), and Item tabs, the item tabs' own
-- (LM.TOOLTIP_ANCHORS), each with its spot picker beside it.
local function buildTooltips(f)
    heading(f, L.col1, L.tooltipTop, TEXT.tooltip, TEXT.tooltipHelp)
    local pickerTop = L.tooltipTop - 18
    local rowDrop = (UI.SPOT_PICKER_H - 32) / 2 -- a dropdown row, 32 high, centred on its picker
    local position = UI.TooltipPositionSetting(f, "lootmaster", { labelWidth = L.tooltipLabel, width = L.tooltipPick, beside = true })
    position.row:SetPoint("TOPLEFT", L.col1, pickerTop - rowDrop)
    refreshers[#refreshers + 1] = position.refresh
    pickerTop = pickerTop - UI.SPOT_PICKER_H - L.tooltipPairGap
    local picker
    local tip = UI.Dropdown(f, TEXT.itemTabs, {
        labelWidth = L.tooltipLabel, width = L.tooltipPick,
        options = LM.ITEM_TOOLTIP_CHOICES,
        get = function()
            return LM:ItemTooltipChoice()
        end,
        set = function(v)
            LM:SetItemTooltipChoice(v)
            picker.refresh()
        end,
    })
    tip:SetPoint("TOPLEFT", L.col1, pickerTop - rowDrop)
    -- the window's eight sides; clicking one picks Next to the window
    picker = UI.SpotPicker(f, {
        label = TEXT.lootWindow,
        spots = LM.ItemTooltipSpots(),
        get = function()
            return LM:ItemTooltipSpot()
        end,
        set = function(spot)
            LM:SetItemTooltipSpot(spot)
            tip.refresh()
        end,
        enabledIf = function()
            return LM:ItemTooltipChoice() == "window", TEXT.pickerWhy
        end,
    })
    picker:SetPoint("LEFT", tip, "RIGHT", UI.SPOT_PICKER_GAP, 0)
    refreshers[#refreshers + 1] = tip.refresh
    refreshers[#refreshers + 1] = picker.refresh
end

local function buildSettings(f)
    -- the third column's places (Raider Score, Order equal answers by, Loot authority, CRT Looting)
    local col3 = LM.SettingsLayout.Column3(UI.PAGE_W, {
        sliderLabel = L.sliderLabel, sliderW = L.sliderW, authorityRows = L.authorityRows, tabH = UI.PAGE_H + L.body,
    })
    local at = col3.rects
    heading(f, L.col1, -8, TEXT.responses, TEXT.responsesHelp)
    for _, c in ipairs({ { TEXT.colLabel, 66 }, { TEXT.colWeight, 66 + L.label + 10 }, { TEXT.colIcon, 66 + L.label + 10 + L.weight + 10 } }) do
        local h = f:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
        h:SetPoint("TOPLEFT", L.col1 + c[2], L.respTop)
        h:SetTextColor(0.7, 0.7, 0.7)
        h:SetText(c[1])
    end
    local add = makeButton(f, TEXT.add)
    local reset = makeButton(f, TEXT.reset)
    add:SetScript("OnClick", function()
        LM:AddResponse()
    end)
    reset:SetScript("OnClick", function()
        LM:ResetResponses()
    end)
    refreshers[#refreshers + 1] = function()
        local list = LM:Responses()
        for i = 1, LM.MAX_RESPONSES do
            local r = responseRow(f, i)
            local resp = list[i]
            if resp then
                r.key = resp.key
                r.swatch:SetBackdropColor(resp.color[1], resp.color[2], resp.color[3], 1)
                if not r.label:HasFocus() then
                    r.label:SetText(resp.label)
                end
                if not r.weight:HasFocus() then
                    r.weight:SetText(tostring(resp.weight))
                end
                r.icon.refresh()
                local pass = resp.key == "pass"
                r.weight:SetEnabled(not pass)
                r.remove:SetShown(not pass)
                r.up:SetEnabled(not pass and i > 1)
                r.down:SetEnabled(not pass and i < #list - 1)
                r:Show()
            else
                r.key = nil
                r:Hide()
            end
        end
        local y = L.respTop - 20 - #list * L.respRow - 8
        add:ClearAllPoints()
        add:SetPoint("TOPLEFT", L.col1 + 4, y)
        add:SetEnabled(#list < LM.MAX_RESPONSES)
        reset:SetPoint("LEFT", add, "RIGHT", 6, 0)
    end

    buildTooltips(f)

    heading(f, L.col2, L.specsTop, TEXT.specs, TEXT.specsHelp)
    local showAll = check(f, L.col2 - 2, L.specsTop - 22, TEXT.showAll, function()
        return LM:Settings().showAllItems
    end, function(on)
        LM:Settings().showAllItems = on
    end)
    showAll.label:SetWidth(L.col2W - 30) -- two lines, inside the column
    showAll.label:SetJustifyH("LEFT")

    heading(f, L.col3, col3.lootingTop, TEXT.crtLooting, TEXT.partyHelp)
    check(f, L.col3 + at.lootCheck.x, at.lootCheck.y, TEXT.enableInParty, function()
        return LM:Settings().enableInParty
    end, function(on)
        LM:Settings().enableInParty = on
        LM.LootingRecheck("setting") -- a party leader who had it on turns it off
    end)

    heading(f, L.col2, -8, TEXT.looting, TEXT.lootingHelp)
    local secs = LM.LIMITS.responseSeconds
    local answerTime = UI.Slider(f, TEXT.responseTime, {
        min = secs[1], max = secs[2], step = secs[3], labelWidth = L.sliderLabel, width = L.sliderW,
        format = function(v)
            return v .. " s"
        end,
        get = function()
            return LM:ResponseSeconds()
        end,
        set = function(v)
            LM:Settings().responseSeconds = v
        end,
    })
    answerTime:SetPoint("TOPLEFT", L.col2, -28)
    refreshers[#refreshers + 1] = answerTime.refresh

    heading(f, L.col2, -78, TEXT.award, TEXT.awardHelp)
    local preview
    local message = editBox(f, 280, function(text)
        LM:Settings().awardMessage = LM.CleanAwardMessage(text) -- the same rule as a synced one
        refresh()
    end)
    message:SetPoint("TOPLEFT", L.col2 + 4, -100)
    message:SetMaxLetters(LM.AWARD_MAX)
    message:SetScript("OnTextChanged", function(self, user)
        if user and preview then
            preview.update(self:GetText())
        end
    end)
    local vars = f:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    vars:SetPoint("TOPLEFT", L.col2, -124)
    vars:SetTextColor(0.7, 0.7, 0.7)
    vars:SetText(TEXT.awardVars)
    local channel = UI.Dropdown(f, TEXT.channel, {
        labelWidth = L.sliderLabel - 30, width = 150, maxHeight = 300,
        options = function()
            local out = {}
            for _, c in ipairs(TEXT.channels) do
                out[#out + 1] = c
            end
            -- your guild's own channels (Guild & Communities), joined as chat when picked
            for _, st in ipairs(LM.GuildStreams()) do
                out[#out + 1] = { key = st.key, label = TEXT.guildStream:format(st.name) }
            end
            -- chat channels you have joined: GetChannelList gives id, name, disabled for each (guild
            -- channels added to chat show as Community:..., listed above by their names instead)
            local list = { GetChannelList() }
            for i = 1, #list, 3 do
                local name = list[i + 1]
                if type(name) == "string" and name ~= "" and not name:find("^Community:") then
                    out[#out + 1] = { key = "CHANNEL:" .. name, label = list[i] .. ". " .. name }
                end
            end
            return out
        end,
        get = function()
            return LM:Settings().awardChannel or "RAID"
        end,
        set = function(v)
            LM:Settings().awardChannel = v
            LM.JoinStream(v) -- a guild channel is joined now, so the first award can go there
        end,
    })
    channel:SetPoint("TOPLEFT", L.col2, -142)
    refreshers[#refreshers + 1] = channel.refresh
    local noRoll = UI.Dropdown(f, TEXT.noRoll, {
        labelWidth = L.sliderLabel - 30, width = 150,
        options = function()
            local out = {}
            for _, v in ipairs(LM.NO_ROLL_CHOICES) do
                out[#out + 1] = { key = v, label = '"' .. v .. '"' }
            end
            return out
        end,
        get = function()
            return LM:Settings().noRoll or "-"
        end,
        set = function(v)
            LM:Settings().noRoll = v
            refresh()
        end,
    })
    noRoll:SetPoint("TOPLEFT", L.col2, -174)
    refreshers[#refreshers + 1] = noRoll.refresh
    local previewLabel = f:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    previewLabel:SetPoint("TOPLEFT", L.col2, -214)
    previewLabel:SetTextColor(0.7, 0.7, 0.7)
    previewLabel:SetText(TEXT.preview)
    preview = f:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    preview:SetPoint("TOPLEFT", L.col2, -232)
    preview:SetWidth(285)
    preview:SetMaxLines(L.previewLines)
    preview:SetJustifyH("LEFT")
    preview:SetTextColor(1, 0.5, 0)
    function preview.update(template)
        local set = LM:Settings()
        preview:SetText(LM.FormatAward(template, { item = "[Twisted Horror's Tendril]", player = "Quickstab", response = "BiS", roll = 71 })
            .. "\n" .. LM.FormatAward(template, { item = "[Twisted Horror's Tendril]", player = "Halo", response = "Offspec", noRoll = set.noRoll }))
    end
    refreshers[#refreshers + 1] = function()
        local set = LM:Settings()
        if not message:HasFocus() then
            message:SetText(set.awardMessage or LM.AWARD_DEFAULT)
        end
        preview.update(message:GetText())
    end

    heading(f, L.col3, at.scoreHead.y, TEXT.scoreSettings, TEXT.scoreSettingsHelp)
    check(f, L.col3 + at.showCheck.x, at.showCheck.y, TEXT.showScore, function()
        return LM:Settings().score.show
    end, function(on)
        LM:Settings().score.show = on
        LM.ScoreChanged()
        for _, fn in ipairs(refreshers) do
            fn()
        end
    end)
    for i, spec in ipairs({
        { TEXT.late, "late" }, { TEXT.per10, "per10" }, { TEXT.noShow, "noShow" }, { TEXT.recover, "recover" },
    }) do
        slider(f, L.col3, at["slider" .. i].y, spec[1], spec[2])
    end
    slider(f, L.col3, at.slider5.y, TEXT.weeks, "weeks", function(v)
        return v .. " wk"
    end)

    -- Loot authority: the raid leader, and named players (the leader's list is the one raiders trust)
    local function auth()
        local s = LM:Settings()
        s.authority = s.authority or { leader = true, names = {} }
        s.authority.names = s.authority.names or {}
        return s.authority
    end
    local function changed()
        LM:SendAuthority()
        refresh()
    end
    -- Order equal answers by: its heading and (?), and under them the dropdown, as wide as its longest choice. The
    -- dropdown has no label of its own; its row starts 5 left of the column for its gap, so the box lines up.
    heading(f, L.col3, at.tieHead.y, TEXT.tieOrder, TEXT.tieOrderHelp)
    local tie = UI.Dropdown(f, "", {
        labelWidth = 0, width = col3.tiePick,
        options = LM.TIE_CHOICES,
        get = function()
            local v = LM:Settings().tieOrder
            return LM.TIE_ORDERS[v] and v or LM.TIE_ORDER_DEFAULT
        end,
        set = function(v)
            LM:Settings().tieOrder = v
            LM:Fire("wishlist") -- an open Master loot window redraws its rows
        end,
    })
    tie:SetPoint("TOPLEFT", L.col3 - 5, at.tieRow.y)
    refreshers[#refreshers + 1] = tie.refresh

    local ay = col3.authorityTop
    heading(f, L.col3, ay, TEXT.authority, TEXT.authorityHelp)
    check(f, L.col3 - 2, ay - 18, TEXT.authorityLeader, function()
        return auth().leader ~= false
    end, function(on)
        auth().leader = on
        changed()
    end)
    local also = f:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    also:SetPoint("TOPLEFT", L.col3, ay - 46)
    also:SetTextColor(0.7, 0.7, 0.7)
    also:SetText(TEXT.authorityAlso)
    local rows = {}
    for i = 1, L.authorityRows do
        local r = CreateFrame("Frame", nil, f)
        r:SetSize(260, 18)
        r:SetPoint("TOPLEFT", L.col3 + 8, ay - 60 - (i - 1) * 18)
        r.text = r:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
        r.text:SetPoint("LEFT")
        r.remove = CreateFrame("Button", nil, r, "UIPanelCloseButton")
        r.remove:SetSize(16, 16)
        r.remove:SetPoint("LEFT", 200, 0)
        UI:SkinCloseButton(r.remove)
        r.remove:SetScript("OnClick", function()
            table.remove(auth().names, i)
            changed()
        end)
        rows[i] = r
    end
    local pick
    local function add(name)
        name = LM.NormalizeName(strtrim(name or ""))
        if not name or name == "" then
            return
        end
        for _, n in ipairs(auth().names) do
            if n:lower() == name:lower() then
                return
            end
        end
        if #auth().names < L.authorityRows then
            table.insert(auth().names, name)
            changed()
        end
    end
    pick = UI.Dropdown(f, TEXT.authorityAdd, {
        labelWidth = L.addLabel, width = L.addPick, maxHeight = 300,
        options = function()
            local out = { { key = "", label = TEXT.authorityPick } }
            local Groups = CRT.Groups
            local list = (Groups and Groups.ReadGuild) and Groups:ReadGuild() or {}
            table.sort(list, function(a, b)
                return a.key:lower() < b.key:lower()
            end)
            for _, m in ipairs(list) do
                local c = m.class and (C_ClassColor and C_ClassColor.GetClassColor(m.class) or RAID_CLASS_COLORS[m.class])
                local shown = CRT.ShortName(m.key) -- drawn without the realm; the key keeps the full name
                out[#out + 1] = { key = m.key, label = c and c:WrapTextInColorCode(shown) or shown }
            end
            return out
        end,
        get = function()
            return ""
        end,
        set = function(v)
            add(v)
        end,
    })
    pick:SetPoint("TOPLEFT", rows[1], "BOTTOMLEFT", -8, -2) -- moved under the last name by the refresher
    -- the box fills the rest of the column, as tall as the dropdown and centred on it
    local boxW = L.col3W - L.addLabel - L.dropdownGap - L.addPick - L.addGap - L.addEdge
    local typed = editBox(f, boxW, function(text)
        add(text)
    end, TEXT.authorityType)
    local dropH = pick.Dropdown:GetHeight()
    matchHeight(typed, (dropH and dropH >= 16) and dropH or 26)
    UI:SkinEditBox(typed) -- flat in Modern, like the dropdown beside it
    typed:SetPoint("LEFT", pick.Dropdown, "RIGHT", L.addGap, 0)
    refreshers[#refreshers + 1] = function()
        local names = auth().names
        for i, r in ipairs(rows) do
            r:SetShown(names[i] ~= nil or i == 1)
            r.text:SetText(CRT.ShortName(names[i]) or ("|cff9c8a78" .. TEXT.authorityNone .. "|r")) -- saved full, drawn short
            r.remove:SetShown(names[i] ~= nil)
        end
        -- the Add row sits just under the last name shown
        pick:ClearAllPoints()
        pick:SetPoint("TOPLEFT", rows[math.max(1, math.min(#names, L.authorityRows))], "BOTTOMLEFT", -8, -2)
        if not typed:HasFocus() then
            typed:SetText("")
        end
        typed.showHint()
    end
    buildSync(f)
end

-- The page -------------------------------------------------------------------------------------------

local TABS = {
    { key = "tonight", label = TEXT.tonight, build = buildTonight },
    { key = "score", label = TEXT.score, build = buildScore },
    { key = "filter", label = TEXT.filter, build = function(f)
        LM.BuildFilterTab(f, { heading = heading, check = check, refreshers = refreshers })
    end },
    { key = "settings", label = TEXT.settings, build = buildSettings },
}
-- Wishlists: the raiders' saved wishlists (LootMaster/WishlistTab.lua), before Settings
if LM.BuildWishlistsTab then
    table.insert(TABS, #TABS, { key = "wishlists", label = TEXT.wishlists, build = function(f)
        LM.BuildWishlistsTab(f, { heading = heading, refreshers = refreshers })
    end })
end

refresh = function()
    if not (page and page:IsVisible()) then
        return
    end
    for _, fn in ipairs(refreshers) do
        fn()
    end
end

local function selectTab(key)
    if not tabFrames[key] then
        key = "tonight"
    end
    currentTab = key
    for _, tab in ipairs(TABS) do
        local on = tab.key == key
        tabFrames[tab.key]:SetShown(on)
        UI:SetTabSelected(tabButtons[tab.key], on)
    end
    refresh()
end

local function build(pf)
    page = pf
    local title = pf:CreateFontString(nil, "OVERLAY", "CRTFontLarge")
    title:SetPoint("TOPLEFT", 8, -8)
    title:SetText(TEXT.title)
    UI.HelpRight(title, TEXT.title, TEXT.help)
    tabButtons = UI.TabStrip(pf, TABS, 8, L.tabTop, selectTab, { h = L.tabH })
    for _, tab in ipairs(TABS) do
        local f = CreateFrame("Frame", nil, pf)
        f:SetPoint("TOPLEFT", 0, L.body)
        f:SetPoint("BOTTOMRIGHT", 0, 0)
        f:Hide()
        tabFrames[tab.key] = f
        tab.build(f)
    end
    local line = pf:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.35, 0.35, 0.35, 1)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", 8, L.body + 4)
    line:SetPoint("TOPRIGHT", -8, L.body + 4)
    pf:SetScript("OnShow", function()
        selectTab(currentTab)
    end)
    selectTab(currentTab)
end

LM:OnChange(function(what)
    if what == "responses" or what == "session" or what == "started" or what == "ended" or what == "scores"
        or what == "authority" or what == "sync" or what == "looting" or what == "filter" or what == "bossloot" then
        refresh()
    end
end)

UI:RegisterPage("lootmaster", TEXT.title, build)
