local ADDON, CRT = ...

-- The ready check window: one row per player and one column per check (food, flask, runes, the raid
-- buffs, durability), with each player's ready answer. It opens on a ready check for raid leaders and
-- assistants (a setting), stays for 30 seconds (a setting), and closes early on a right-click. It
-- refreshes every second while open, so it follows people eating and buffing.
--
-- Durability is not something the game shows about other players, so every player running this
-- addon sends their own over an addon message when a ready check starts: "D:<percent>" under the
-- prefix CRTReady. Opening the window by hand sends "Q", which asks everyone to send theirs. Your own
-- is read live. Players without the addon show a blank.
--
-- Weapon oils and stones are the same: they are temporary weapon enchants, not buffs, so the game
-- never shows another player's to addons. Each player sends theirs with their durability as
-- "W:<main hand>:<off hand>", each the seconds left, "x" for one with no timer, or "n" for none.
-- Versions before 0.13.2 ignore it.
-- The same prefix carries "J:<n>" or "J:off", how many ready check reminders a player was shown (ReadyCheck/JobsTab.lua
-- sends and reads it); this file reads only D:, W: and Q, so it ignores them.

local Report = CRT.RaidReport
local Window = {}
CRT.ReadyCheckWindow = Window

local PREFIX = "CRTReady"
local NAME_W = 130
local READY_W = 26
local ROLE_W = 20 -- the role icon, between the ready icon and the name
local LEAD_W = READY_W + ROLE_W

-- The same role art as the Raid Groups page.
local ROLE_TEXTURE = "Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES"
local ROLE_COORDS = {
    TANK = { 0, 19 / 64, 22 / 64, 41 / 64 },
    HEALER = { 20 / 64, 39 / 64, 1 / 64, 20 / 64 },
    DAMAGER = { 20 / 64, 39 / 64, 22 / 64, 41 / 64 },
}
local COL_W = 46
local PLAYER_HEADING = "Player" -- over the names; not a column, so it has no click, drag, order or show/hide
local TITLE_MARGIN = 8 -- the title's room from the window edge and from the timer text
local TITLE_GAP = 4
local ROW_H = 20
local TOP_H = 50 -- title and column headings
local ICON = 16
local DURABILITY_LOW = 30 -- a shift-clicked Dur heading posts players under this percent
-- Past its seconds, with "Keep it open while my mouse is over it" on, it stays while the mouse is over it and closes
-- this many seconds after the mouse leaves.
local HOVER_GRACE = 1
Window.HOVER_GRACE = HOVER_GRACE
-- A pull timer fades it out over this many seconds (fadeOnPull). With "Keep it open while my mouse is over it" on,
-- the mouse over it stops the fade, and the mouse leaving starts it again from the start.
local PULL_FADE = 2
Window.PULL_FADE = PULL_FADE

local READY_ICONS = {
    ready = "Interface\\RaidFrame\\ReadyCheck-Ready",
    notready = "Interface\\RaidFrame\\ReadyCheck-NotReady",
    waiting = "Interface\\RaidFrame\\ReadyCheck-Waiting",
}

-- The columns before the raid buffs, in order; Durability comes last.
local FIRST_COLUMNS = {
    { key = "food", short = "Food", label = "Food" },
    { key = "flask", short = "Flask", label = "Flask" },
    { key = "weapon", short = "Oil", label = "Weapon oil" },
    { key = "rune", short = "Rune", label = "Augment rune" },
    { key = "vantus", short = "Vantus", label = "Vantus rune" },
}
local DURABILITY_COLUMN = { key = "durability", short = "Dur", label = "Durability" }

-- Every column the window can show, in order, and the same by key. The raid buff columns come from the season's
-- raid buffs (Report.Buffs()), so the list is built when first asked (the season packs load after this file) and
-- again when the season's list changes.
local columns, byKey, columnsOf = nil, nil, nil
function Window:Columns()
    local buffs = Report.Buffs()
    if columnsOf ~= buffs then
        columns, byKey, columnsOf = {}, {}, buffs
        for _, col in ipairs(FIRST_COLUMNS) do
            columns[#columns + 1] = col
        end
        for _, buff in ipairs(buffs) do
            columns[#columns + 1] = { key = buff.key, short = buff.short, label = buff.label, buff = buff }
        end
        columns[#columns + 1] = DURABILITY_COLUMN
        for _, col in ipairs(columns) do
            byKey[col.key] = col
        end
    end
    return columns, byKey
end

local frame
local shownUntil, previewOn = 0, false
local stayOpen = false -- opened by /crt check: no timer, closes on a right-click
local checkActive = false -- a ready check is running, between READY_CHECK and READY_CHECK_FINISHED
local sampleOn = false -- opened by Show it now: sample players, closes like the real one
local readyState = {} -- short name -> "ready" | "notready" | "waiting"
local durability = {} -- short name -> percent
local weapons = {} -- short name -> { mh, oh, at }: seconds left when received (true: no timer, nil: none)

local function settings()
    return CRT.db.readycheck.window
end

-- Name align (window.nameAlign, the Window tab): where the players' names sit in their column. Anything else saved
-- is Left, as the names sat before the setting.
local NAME_ALIGNS = { LEFT = true, CENTER = true, RIGHT = true }
function Window.NameAlign()
    local value = settings().nameAlign
    return NAME_ALIGNS[value] and value or "LEFT"
end

local function isSecret(value)
    return issecretvalue and issecretvalue(value) or false
end

-- Durability --------------------------------------------------------------------------

-- Your average durability across equipped items, as a whole percent.
local function myDurability()
    local current, maximum = 0, 0
    for slot = 1, 18 do
        local cur, max = GetInventoryItemDurability(slot)
        if cur and max and max > 0 then
            current, maximum = current + cur, maximum + max
        end
    end
    if maximum == 0 then
        return 100
    end
    return math.floor(current / maximum * 100 + 0.5)
end

local function groupChannel()
    if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then
        return "INSTANCE_CHAT"
    elseif IsInRaid() then
        return "RAID"
    elseif IsInGroup() then
        return "PARTY"
    end
end

if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
end

local function send(text)
    local channel = groupChannel()
    if channel and C_ChatInfo and C_ChatInfo.SendAddonMessage then
        pcall(C_ChatInfo.SendAddonMessage, PREFIX, text, channel)
    end
end
-- The Reminders tab (JobsTab.lua) sends its "J:" answers on this prefix and channel too.
Window.Send = send

-- Weapon oil ----------------------------------------------------------------------------------

-- The temporary enchant on one weapon slot: seconds left, true for one with no timer, or nil for none.
-- C_PaperDollInfo.GetTemporaryEnchantmentInfo replaces GetWeaponEnchantInfo (deprecated in 12.1.0).
local function slotEnchant(slot)
    if C_PaperDollInfo and C_PaperDollInfo.GetTemporaryEnchantmentInfo then
        local ok, info = pcall(C_PaperDollInfo.GetTemporaryEnchantmentInfo, slot)
        if ok and type(info) == "table" then
            local ms = info.remainingTimeMs
            if info.hasExpirationTime ~= false and type(ms) == "number" then
                return ms / 1000
            end
            return true
        end
        return nil
    end
    if GetWeaponEnchantInfo then
        local hasMain, mainMs, _, _, hasOff, offMs = GetWeaponEnchantInfo()
        if slot == (INVSLOT_MAINHAND or 16) and hasMain then
            return type(mainMs) == "number" and mainMs / 1000 or true
        elseif slot == (INVSLOT_OFFHAND or 17) and hasOff then
            return type(offMs) == "number" and offMs / 1000 or true
        end
    end
    return nil
end

local function myWeapons()
    return { mh = slotEnchant(INVSLOT_MAINHAND or 16), oh = slotEnchant(INVSLOT_OFFHAND or 17), at = GetTime() }
end

local function encodeHand(left)
    if left == true then
        return "x"
    elseif type(left) == "number" then
        return tostring(math.floor(left))
    end
    return "n"
end

local function decodeHand(text)
    if text == "x" then
        return true
    end
    return tonumber(text)
end

-- The oil icon for other players: the first oil or stone in the consumables list.
local function oilIcon()
    local first = CRT.Consumables:Entries("weapon")[1]
    return first and CRT.Consumables:ItemIcon(first.item) or CRT.Consumables.QUESTION_MARK
end

-- A Weapon oil cell from what a player has: { mh, oh, at } or nil when they don't run the addon.
local function weaponCell(w, icon)
    if not w then
        return { state = "none" }
    end
    local function left(v)
        if type(v) == "number" then
            return math.max(0, v - (GetTime() - w.at))
        end
        return v
    end
    local mh, oh = left(w.mh), left(w.oh)
    if not mh and not oh then
        return { state = "missing" }
    end
    local best, name = mh, "Main hand"
    if not mh then
        best, name = oh, "Off hand"
    end
    local cell = { state = "ok", icon = icon or oilIcon(), name = name }
    if type(best) == "number" then
        cell.left = best
        local warn = CRT.db.readycheck.flaskWarn or 0
        if warn > 0 and best < warn * 60 then
            cell.state = "low"
        end
    end
    if mh and oh then
        cell.extra = "Off hand: " .. (type(oh) == "number" and (CRT.ConsumablesBar.LongTime(oh) .. " left") or "no time limit")
    end
    return cell
end

local lastSent = 0
local function sendDurability()
    lastSent = GetTime()
    send("D:" .. myDurability())
    local w = myWeapons()
    send("W:" .. encodeHand(w.mh) .. ":" .. encodeHand(w.oh))
end

-- Answers a request for durability, at most once every 5 seconds so a burst of requests is one reply.
local function answerRequest()
    if GetTime() - lastSent >= 5 then
        sendDurability()
    end
end

-- Columns and data ------------------------------------------------------------------------

-- Every column in the player's order (CRTDB.readycheck.window.order). Columns added in a later
-- version, and so missing from a saved order, go at the end.
function Window:OrderedColumns()
    local all, byKey = self:Columns()
    local out, seen = {}, {}
    for _, key in ipairs(settings().order or {}) do
        if byKey[key] and not seen[key] then
            out[#out + 1] = byKey[key]
            seen[key] = true
        end
    end
    for _, col in ipairs(all) do
        if not seen[col.key] then
            out[#out + 1] = col
        end
    end
    return out
end

-- Moves a column to a place in the order, 1 being leftmost.
function Window:MoveColumnTo(key, index)
    local keys = {}
    for _, col in ipairs(self:OrderedColumns()) do
        if col.key ~= key then
            keys[#keys + 1] = col.key
        end
    end
    table.insert(keys, math.max(1, math.min(#keys + 1, index)), key)
    settings().order = keys
    self:Apply()
end

-- The columns to draw: ticked in settings, and for raid buffs only those your group can give when
-- "Only buffs my group can give" is on.
local function visibleColumns(classes)
    local s = settings()
    local out = {}
    for _, col in ipairs(Window:OrderedColumns()) do
        if s.columns[col.key] and not (col.buff and s.groupBuffsOnly and classes and not classes[col.buff.class]) then
            out[#out + 1] = col
        end
    end
    return out
end

-- Drawing -----------------------------------------------------------------------------------
-- A table is the column headings and one row per player, drawn inside a frame dressed by
-- Window.Dress. The ready check window draws one. The Window tab of the Ready Check page draws
-- another with sample players in edit mode, where a heading is dragged to move its column and
-- clicked to show or hide it, so what you arrange there is exactly what the window shows.

local function classColor(class)
    local c = class and RAID_CLASS_COLORS[class]
    if c then
        return c.r, c.g, c.b
    end
    return 1, 1, 1
end

local function sampleIcon(key)
    local buff = Report.Buff(key)
    if buff then
        return C_Spell.GetSpellTexture(buff.spell)
    end
    if key == "weapon" then
        return oilIcon()
    end
    return CRT.Consumables.QUESTION_MARK
end

-- Sample players for the previews: { name, class, ready, dur, cells[key] = { state, icon, left } }.
function Window.SampleMembers()
    local list = {
        { name = "Solex", class = "PALADIN", role = "HEALER", subgroup = 2, ready = "ready", dur = 90, states = { weapon = "ok", food = "ok", flask = "low", rune = "ok", vantus = "ok", intellect = "ok", stamina = "ok", attack = "ok", versatility = "ok", mastery = "ok", movement = "ok" } },
        { name = "Rixxy", class = "MAGE", role = "DAMAGER", subgroup = 1, ready = "waiting", dur = 100, states = { weapon = "low", food = "ok", flask = "ok", intellect = "ok", stamina = "missing", attack = "ok", versatility = "ok", mastery = "ok", movement = "missing" } },
        { name = "Gadios", class = "ROGUE", role = "DAMAGER", subgroup = 2, ready = "notready", dur = 42, states = { food = "missing", flask = "ok", rune = "missing", intellect = "ok", stamina = "ok", attack = "ok", versatility = "missing", mastery = "ok", movement = "ok" } },
        { name = "Abu", class = "DRUID", role = "TANK", subgroup = 1, ready = "ready", states = { weapon = "none", food = "unknown", flask = "unknown", rune = "unknown", vantus = "unknown", intellect = "unknown", stamina = "unknown", attack = "unknown", versatility = "unknown", mastery = "unknown", movement = "unknown" } },
    }
    for i, m in ipairs(list) do
        m.order = i
        m.cells = {}
        for _, col in ipairs((Window:Columns())) do
            m.cells[col.key] = { state = m.states[col.key] or "missing", icon = sampleIcon(col.key), left = (m.states[col.key] == "low") and 240 or 2460, name = col.label .. " (sample)", why = "sample player" }
        end
    end
    return list
end

-- Every frame dressed by Window.Dress (the window and the Window tab's copy), restyled by Window.ApplyLook.
local dressed = {}
local DEFAULT_OPACITY = 90 -- Core.lua's default, for a missing or broken saved value

-- The window's look on every dressed frame: its background's alpha is "Background opacity" (window.opacity, 0 to
-- 100; 100 is solid), and "Show a border" (window.border) shows or hides its 1 px edge. Only the backdrop changes,
-- so text, icons and the class bars stay at full alpha, and a hidden edge keeps its room, so nothing moves. The values
-- go in the frame's themed colours (UI:RegisterThemed), so a theme switch repaints with them in every theme.
function Window.ApplyLook()
    local s = CRT.db and settings()
    if not s then
        return
    end
    local opacity = tonumber(s.opacity) or DEFAULT_OPACITY
    local alpha = math.max(0, math.min(100, opacity)) / 100
    local edge = (s.border == false) and 0 or 1
    for _, f in ipairs(dressed) do
        f.crtClassic.bg[4] = alpha
        f.crtClassic.border[4] = edge
        CRT.UI:ApplyThemed(f)
    end
end

-- Gives a frame the window's look: backdrop (Window.ApplyLook), title and the time line in the corner. The frame
-- must be made with BackdropTemplate.
function Window.Dress(f)
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    CRT.UI:RegisterThemed(f, { bg = { 0.05, 0.05, 0.07, DEFAULT_OPACITY / 100 }, border = { 0.78, 0.63, 0.31, 1 } })
    dressed[#dressed + 1] = f
    Window.ApplyLook()
    f.title = f:CreateFontString(nil, "OVERLAY", "CRTFontNormal")
    f.title:SetPoint("TOPLEFT", 8, -6)
    f.timer = f:CreateFontString(nil, "OVERLAY", "CRTFontDisableSmall")
    f.timer:SetPoint("TOPRIGHT", -8, -8)
end

-- Centres the title on the frame, on its line, unless that would run into the timer text and whatever sits right of
-- it (the X, or the gear and Reset). Then it moves left to end before them, and is cut short if it still does not
-- fit. Call it after the title and timer texts are set; sizes are in the frame's own units, so scale does not matter.
function Window.FitTitle(f)
    local title = f.title
    title:SetWordWrap(false)
    title:SetJustifyH("LEFT")
    title:SetWidth(0)
    local width = f:GetWidth() or 0
    local right = TITLE_MARGIN + (f.timer:GetStringWidth() or 0) + TITLE_GAP
    if f.close and f.close:IsShown() then
        right = right + 28
    end
    if f.gear and f.gear:IsShown() then
        right = right + (f.reset and f.reset:GetWidth() or 0) + (f.gear:GetWidth() or 0) + 12
    end
    local text = title:GetStringWidth() or 0
    local x = (width - text) / 2
    local room = width - right
    if x + text > room then
        x = math.max(TITLE_MARGIN, room - text)
    end
    text = math.min(text, math.max(0, room - x))
    title:SetWidth(text)
    title:ClearAllPoints()
    title:SetPoint("TOPLEFT", f, "TOPLEFT", x, -6)
end

-- Sorting -------------------------------------------------------------------------------------

Window.SORTS = {
    { key = "group", label = "Group" },
    { key = "role", label = "Role" },
    { key = "name", label = "Name" },
}

local ROLE_ORDER = { TANK = 1, HEALER = 2, DAMAGER = 3 }

-- Sorts players in place by the window's "sort" setting: group (raid group, then raid order), role
-- (tanks, healers, damage, then no role, each by name) or name. Ties fall back to raid order.
function Window.Sort(members)
    local mode = settings().sort or "group"
    table.sort(members, function(a, b)
        if mode == "group" and (a.subgroup or 9) ~= (b.subgroup or 9) then
            return (a.subgroup or 9) < (b.subgroup or 9)
        end
        if mode == "role" then
            local ra, rb = ROLE_ORDER[a.role] or 4, ROLE_ORDER[b.role] or 4
            if ra ~= rb then
                return ra < rb
            end
        end
        if (mode == "role" or mode == "name") and a.name ~= b.name then
            return a.name:lower() < b.name:lower()
        end
        return (a.order or 0) < (b.order or 0)
    end)
    return members
end

local Table = {}
Table.__index = Table

-- parent is a frame dressed by Window.Dress. edit turns on dragging and clicking the headings, and
-- onEdit is called after a column is moved, shown or hidden. Without edit, onShiftClick(key) is called
-- when a heading is shift-clicked, and a right-click on a heading closes the window like anywhere else.
function Window.NewTable(parent, edit, onEdit, onShiftClick)
    local t = setmetatable({ parent = parent, edit = edit, onEdit = onEdit, onShiftClick = onShiftClick, rows = {}, headers = {}, count = 0, rowCount = 0 }, Table)
    if edit then
        t.marker = parent:CreateTexture(nil, "OVERLAY")
        CRT.UI.Tint(t.marker, "SetColorTexture", "heading")
        t.marker:SetWidth(2)
        t.marker:Hide()
    end
    return t
end

local function columnX(j)
    return 6 + LEAD_W + NAME_W + (j - 1) * COL_W
end

-- The column index under the cursor, 1 to count.
function Table:IndexAtCursor()
    local scale = self.parent:GetEffectiveScale()
    local x = GetCursorPosition() / scale - self.parent:GetLeft()
    return math.max(1, math.min(self.count, math.floor((x - columnX(1)) / COL_W) + 1))
end

local function headerClick(self)
    local columns = settings().columns
    columns[self.key] = not columns[self.key]
    Window:Apply()
    self.owner.onEdit()
end

local function headerDragStart(self)
    self.owner.dragKey = self.key
    self.text:SetTextColor(CRT.UI.Color("heading"))
end

local function headerDragStop(self)
    local t = self.owner
    t.dragKey = nil
    t.marker:Hide()
    Window:MoveColumnTo(self.key, t:IndexAtCursor())
    t.onEdit()
end

-- While a heading is dragged, a gold line marks where the column will land.
local function headerUpdate(self)
    local t = self.owner
    if t.dragKey ~= self.key then
        return
    end
    local index = t:IndexAtCursor()
    local x = columnX(index) + (index > self.index and COL_W or 0)
    t.marker:ClearAllPoints()
    t.marker:SetPoint("TOP", t.parent, "TOPLEFT", x, -TOP_H + 22)
    t.marker:SetHeight(t.rowCount * ROW_H + 24)
    t.marker:Show()
end

local function headerEnter(self)
    CRT.UI.TooltipOwner(GameTooltip, self, "ANCHOR_TOP")
    GameTooltip:SetText(self.label, 1, 1, 1)
    GameTooltip:AddLine("Click to show or hide this column. Drag it left or right to move it.", 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
end

function Table:Header(j)
    local h = self.headers[j]
    if h then
        return h
    end
    h = CreateFrame("Button", nil, self.parent)
    h:SetSize(COL_W, 20) -- fixed width: a column header, as wide as its column
    h.owner = self
    h.text = h:CreateFontString(nil, "OVERLAY", "CRTFontDisableSmall")
    h.text:SetPoint("CENTER")
    if self.edit then
        local hl = h:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.12)
        h:RegisterForClicks("LeftButtonUp")
        h:RegisterForDrag("LeftButton")
        h:SetScript("OnClick", headerClick)
        h:SetScript("OnDragStart", headerDragStart)
        h:SetScript("OnDragStop", headerDragStop)
        h:SetScript("OnUpdate", headerUpdate)
        h:SetScript("OnEnter", headerEnter)
        h:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)
    else
        h:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        -- A drag on a heading moves the window like a drag anywhere else on it (unlocked, or in Previews). A drag
        -- with a registered button fires no OnClick (Frame:RegisterForDrag), so it never posts or closes.
        h:RegisterForDrag("LeftButton")
        h:SetScript("OnDragStart", function()
            Window:BeginDrag()
        end)
        h:SetScript("OnDragStop", function()
            Window:EndDrag()
        end)
        h:SetScript("OnClick", function(self, button)
            if button == "RightButton" then
                Window:Hide()
            elseif IsShiftKeyDown() and self.owner.onShiftClick then
                self.owner.onShiftClick(self.key)
            end
        end)
        h:SetScript("OnEnter", function(self)
            CRT.UI.TooltipOwner(GameTooltip, self, "ANCHOR_TOP")
            GameTooltip:SetText(self.label, 1, 1, 1)
            if self.key == "durability" then
                GameTooltip:AddLine("Shift-click to post who is under " .. DURABILITY_LOW .. "% durability to raid chat.", 0.8, 0.8, 0.8, true)
            else
                GameTooltip:AddLine("Shift-click to post who is missing this to raid chat.", 0.8, 0.8, 0.8, true)
            end
            GameTooltip:Show()
        end)
        h:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)
    end
    self.headers[j] = h
    return h
end

function Table:Row(i)
    local row = self.rows[i]
    if row then
        return row
    end
    row = CreateFrame("Frame", nil, self.parent)
    row:SetHeight(ROW_H)
    row:SetPoint("TOPLEFT", 6, -TOP_H - (i - 1) * ROW_H)
    row:SetPoint("RIGHT", self.parent, "RIGHT", -6, 0)
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints()
    row.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.04 or 0)
    row.ready = row:CreateTexture(nil, "ARTWORK")
    row.ready:SetSize(ICON, ICON)
    row.ready:SetPoint("LEFT", 4, 0)
    row.name = row:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    row.role = row:CreateTexture(nil, "ARTWORK")
    row.role:SetSize(ICON, ICON)
    row.role:SetPoint("LEFT", READY_W, 0)
    row.role:SetTexture(ROLE_TEXTURE)
    row.name:SetPoint("LEFT", LEAD_W, 0)
    row.name:SetWidth(NAME_W - 4)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.cells = {}
    self.rows[i] = row
    return row
end

-- A cell's tooltip: the player and the check, then the buff and its time left, or why it is missing. Table:Draw
-- leaves what it shows on the cell itself (tipPlayer, tipLabel, tipDurability, tipCell), so a redraw makes no table
-- per cell.
local function cellEnter(cell)
    if not cell.tipPlayer then
        return
    end
    CRT.UI.TooltipOwner(GameTooltip, cell, "ANCHOR_TOP")
    GameTooltip:SetText(cell.tipPlayer .. ": " .. cell.tipLabel, 1, 1, 1)
    local c = cell.tipCell
    if cell.tipDurability then
        GameTooltip:AddLine("Lowest item durability: " .. cell.tipDurability .. "%", 1, 1, 1)
    elseif not c then
        GameTooltip:AddLine("Durability only shows for players who run Cowfee Raid Tools.", 0.6, 0.6, 0.6, true)
    elseif c.state == "ok" or c.state == "low" then
        local left = c.left and (CRT.ConsumablesBar.LongTime(c.left) .. " left") or "no time limit"
        if c.state == "low" then
            GameTooltip:AddLine((c.name or cell.tipLabel) .. ": " .. left .. " (running low)", 1, 0.82, 0)
        else
            GameTooltip:AddLine((c.name or cell.tipLabel) .. ": " .. left, 0.4, 1, 0.4)
        end
    elseif c.state == "missing" then
        GameTooltip:AddLine("Missing", 1, 0.3, 0.3)
    elseif c.state == "unknown" then
        GameTooltip:AddLine("Couldn't check" .. (c.why and (": " .. c.why) or ""), 0.6, 0.6, 0.6)
    elseif c.state == "none" then
        GameTooltip:AddLine("Weapon oils only show for players who run Cowfee Raid Tools 0.13.2 or later.", 0.6, 0.6, 0.6, true)
    end
    if c and c.extra then
        GameTooltip:AddLine(c.extra, 0.4, 1, 0.4)
    end
    GameTooltip:Show()
end

local function cellLeave()
    GameTooltip:Hide()
end

local function getCell(row, j)
    local cell = row.cells[j]
    if cell then
        return cell
    end
    cell = CreateFrame("Frame", nil, row)
    cell:EnableMouse(true)
    if cell.SetMouseClickEnabled then
        cell:SetMouseClickEnabled(false)
    end
    cell:SetScript("OnEnter", cellEnter)
    cell:SetScript("OnLeave", cellLeave)
    cell:SetSize(COL_W, ROW_H)
    cell:SetPoint("LEFT", LEAD_W + NAME_W + (j - 1) * COL_W, 0)
    cell.icon = cell:CreateTexture(nil, "ARTWORK")
    cell.icon:SetSize(ICON, ICON)
    cell.icon:SetPoint("CENTER")
    cell.text = cell:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    cell.text:SetPoint("CENTER")
    row.cells[j] = cell
    return cell
end

-- The cell a member without one for a column shows. Shared, so it is never changed.
local MISSING = { state = "missing" }

-- c.state: "ok", "low", "missing" or "unknown".
local function drawCell(cell, c)
    cell.icon:Hide()
    cell.text:SetText("")
    if c.state == "ok" or c.state == "low" then
        cell.icon:SetTexture(c.icon or CRT.Consumables.QUESTION_MARK)
        cell.icon:Show()
        if c.state == "low" then
            cell.icon:SetVertexColor(1, 0.6, 0.6)
            cell.text:SetText(CRT.UI.WarnText(c.left and math.max(1, math.floor(c.left / 60 + 0.5)) or "!"))
        else
            cell.icon:SetVertexColor(1, 1, 1)
        end
    elseif c.state == "missing" then
        cell.text:SetText(CRT.UI.BadText("x"))
    elseif c.state == "unknown" then
        cell.text:SetText("|cff888888?|r")
    end
end

local function drawDurability(cell, percent)
    cell.icon:Hide()
    if not percent then
        cell.text:SetText("")
        return
    end
    -- under 50% the theme's bad colour, under 80% its warn colour (the game's red and orange in Classic)
    local text = percent .. "%"
    cell.text:SetText(percent < 50 and CRT.UI.BadText(text) or (percent < 80 and CRT.UI.WarnText(text) or text))
end

-- members: { name, class, ready, dur, cells[key] }. columns: the columns in order. dim[key] fades a
-- column (hidden columns on the Window tab). Sizes the parent and returns how many are ready.
function Table:Draw(members, columns, dim)
    dim = dim or {}
    self.count, self.rowCount = #columns, #members
    self.members, self.columns = members, columns
    for j, col in ipairs(columns) do
        local h = self:Header(j)
        h.key, h.label, h.index = col.key, col.label, j
        h:ClearAllPoints()
        h:SetPoint("BOTTOMLEFT", self.parent, "TOPLEFT", columnX(j), -TOP_H)
        h.text:SetText(col.short)
        if self.dragKey ~= col.key then
            if dim[col.key] then
                h.text:SetTextColor(0.45, 0.45, 0.45)
            else
                h.text:SetTextColor(0.85, 0.85, 0.85)
            end
        end
        h:Show()
    end
    for j = #columns + 1, #self.headers do
        self.headers[j]:Hide()
    end
    self.parent:SetSize(12 + LEAD_W + NAME_W + math.max(#columns, 3) * COL_W, TOP_H + math.max(#members, 1) * ROW_H + 8)
    if not self.playerHeading then
        self.playerHeading = self.parent:CreateFontString(nil, "OVERLAY", "CRTFontDisableSmall")
        self.playerHeading:SetJustifyH("LEFT")
        self.playerHeading:SetText(PLAYER_HEADING)
        self.playerHeading:SetTextColor(0.85, 0.85, 0.85)
    end
    self.playerHeading:ClearAllPoints()
    self.playerHeading:SetPoint("LEFT", self.parent, "TOPLEFT", 6 + LEAD_W, -TOP_H + 10)

    local readyCount = 0
    local nameAlign = Window.NameAlign()
    for i, m in ipairs(members) do
        local row = self:Row(i)
        row:Show()
        if row.nameAlign ~= nameAlign then
            row.nameAlign = nameAlign
            row.name:SetJustifyH(nameAlign)
        end
        row.name:SetText(m.name)
        local r, g, b = classColor(m.class)
        row.name:SetTextColor(r, g, b)
        -- A bar in the class color behind the row, or plain stripes when that is off.
        if settings().classBars then
            row.bg:SetColorTexture(r, g, b, 0.22)
        else
            row.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.04 or 0)
        end
        if m.ready == "ready" then
            readyCount = readyCount + 1
        end
        row.ready:SetTexture(m.ready and READY_ICONS[m.ready] or nil)
        local coords = m.role and ROLE_COORDS[m.role]
        if coords then
            row.role:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
            row.role:Show()
        else
            row.role:Hide()
        end
        for j, col in ipairs(columns) do
            local cell = getCell(row, j)
            cell:Show()
            cell:SetAlpha(dim[col.key] and 0.25 or 1)
            cell.tipPlayer, cell.tipLabel = m.name, col.label
            if col.key == "durability" then
                drawDurability(cell, m.dur)
                cell.tipDurability, cell.tipCell = m.dur, nil
            else
                local c = m.cells[col.key] or MISSING
                drawCell(cell, c)
                cell.tipDurability, cell.tipCell = nil, c
            end
        end
        for j = #columns + 1, #row.cells do
            row.cells[j]:Hide()
        end
    end
    for i = #members + 1, #self.rows do
        self.rows[i]:Hide()
    end
    return readyCount
end

-- The group as the window shows it, with ready answers, cells and durability filled in.
local function liveMembers(members, columns)
    for _, m in ipairs(members) do
        -- Answers come from READY_CHECK and READY_CHECK_CONFIRM. GetReadyCheckStatus has no Warcraft
        -- Wiki page, so it is only used if the game has it.
        if GetReadyCheckStatus then
            local ok, status = pcall(GetReadyCheckStatus, m.unit)
            if ok and status and not isSecret(status) then
                readyState[m.name] = status
            end
        end
        -- Outside a ready check, a window opened with /crt check has no answers to show.
        if checkActive then
            m.ready = readyState[m.name] or "waiting"
        elseif stayOpen then
            m.ready = nil
        else
            m.ready = readyState[m.name] or "waiting"
        end
        local me = UnitIsUnit(m.unit, "player")
        if me then
            m.dur = myDurability()
        else
            m.dur = durability[m.name]
        end
        m.cells = {}
        for _, col in ipairs(columns) do
            if col.key == "weapon" then
                m.cells.weapon = me and weaponCell(myWeapons(), GetInventoryItemTexture("player", INVSLOT_MAINHAND or 16)) or weaponCell(weapons[m.name])
            elseif col.key ~= "durability" then
                m.cells[col.key] = Report.Cell(m, col.key)
            end
        end
    end
    return members
end

local windowTable

-- A refresh reads every player's buffs again, which makes thousands of tables in a raid. A ready check brings two
-- addon replies and an answer from almost every player within a second or two, so those ask for a refresh soon
-- (within REFRESH_SOON seconds, by the window's OnUpdate) instead of one each: a burst of them is one refresh.
local REFRESH_SOON = 0.2
local sinceRefresh = 0 -- seconds since the last refresh; the OnUpdate refreshes at 1
local function refreshSoon()
    sinceRefresh = math.max(sinceRefresh, 1 - REFRESH_SOON)
end

-- Shift-click posting ------------------------------------------------------------------------------

-- One chat line for a column, from what the window shows: who is missing it, whose flask is running
-- out, and whose buffs the game hid.
function Window.ColumnLine(col, members)
    if col.key == "durability" then
        local low = {}
        for _, m in ipairs(members) do
            if m.dur and m.dur < DURABILITY_LOW then
                low[#low + 1] = m.name .. " " .. m.dur .. "%"
            end
        end
        if #low == 0 then
            return "Durability: everyone with the addon is at " .. DURABILITY_LOW .. "% or more"
        end
        return "Durability under " .. DURABILITY_LOW .. "%: " .. table.concat(low, ", ")
    end
    local missing, low, unknown = {}, {}, {}
    for _, m in ipairs(members) do
        local c = m.cells and m.cells[col.key]
        if c then
            if c.state == "missing" then
                missing[#missing + 1] = m.name
            elseif c.state == "low" then
                low[#low + 1] = m.name .. (c.left and (" (" .. math.max(1, math.floor(c.left / 60 + 0.5)) .. " min)") or "")
            elseif c.state == "unknown" then
                unknown[#unknown + 1] = m.name
            end
        end
    end
    local line
    if #missing == 0 and #low == 0 then
        line = col.label .. ": everyone has it"
    elseif #missing > 0 then
        line = col.label .. " missing: " .. table.concat(missing, ", ")
        if #low > 0 then
            line = line .. "; running out: " .. table.concat(low, ", ")
        end
    else
        line = col.label .. " running out: " .. table.concat(low, ", ")
    end
    if #unknown > 0 then
        line = line .. "; couldn't check: " .. table.concat(unknown, ", ")
    end
    return line
end

-- Posts a column to the "Post to" channel on the Settings tab, or raid chat if that is Only me.
-- Sample players (Show it now, Previews) are only printed to you, never posted.
function Window:PostColumn(key)
    local t = windowTable
    if not (t and t.members and t.columns) then
        return
    end
    local col
    for _, c in ipairs(t.columns) do
        if c.key == key then
            col = c
        end
    end
    if not col then
        return
    end
    local line = Window.ColumnLine(col, t.members)
    if previewOn or sampleOn then
        CRT:Print("(sample players, not posted) " .. line)
        return
    end
    local output = CRT.db.readycheck.output
    Report:Output({ line }, (output and output ~= "self") and output or "raid")
end

function Window:Refresh()
    if not frame or not frame:IsShown() then
        return
    end
    sinceRefresh = 0
    local members, columns
    if previewOn or sampleOn then
        members = Window.SampleMembers()
        columns = visibleColumns(nil)
    else
        members = Report:ReadGroup()
        columns = visibleColumns(Report.Classes(members))
        liveMembers(members, columns)
    end
    Window.Sort(members)
    local readyCount = windowTable:Draw(members, columns)
    local left = math.max(0, math.ceil(shownUntil - GetTime()))
    if stayOpen and not checkActive and not previewOn then
        frame.title:SetText(format("Group check  %d %s", #members, #members == 1 and "player" or "players"))
    else
        frame.title:SetText(format("Ready check  %d/%d ready", readyCount, #members))
    end
    if frame.close then
        frame.close:SetShown(not previewOn)
    end
    if previewOn then
        frame.timer:SetText("preview")
    elseif stayOpen then
        frame.timer:SetText("right-click to close")
    else
        frame.timer:SetText(left .. "s, right-click to close")
    end
    Window.FitTitle(frame)
end

-- What the Window tab draws: every column in order, the hidden ones faded, with sample players.
function Window:DrawEditor(t)
    local columns = self:OrderedColumns()
    local dim = {}
    for _, col in ipairs(columns) do
        dim[col.key] = not settings().columns[col.key]
    end
    local members = Window.Sort(Window.SampleMembers())
    local readyCount = t:Draw(members, columns, dim)
    t.parent.title:SetText(format("Ready check  %d/%d ready", readyCount, #members))
    t.parent.timer:SetText((settings().seconds or 30) .. "s, right-click to close")
    Window.FitTitle(t.parent)
end

-- The frame ---------------------------------------------------------------------------------

local build

-- Its place, drag, nudge, reset and anchor are the shared helper's (UI/Placement.lua); the whole window is its drag
-- box. Held by its top, so more rows grow it downwards. Unlocked ("Lock the window in place" off), a drag moves it
-- while it is open too; the gear, Reset, the outline and the arrow keys stay for Previews.
local Placement = CRT.UI.Placement
local placement = Placement.Define("readycheck", {
    title = "Ready check window",
    store = settings,
    default = { point = "TOP", relativePoint = "TOP", x = 0, y = -140 },
    point = "TOP",
    build = function()
        if not frame then
            build()
        end
    end,
    -- it is its own drag box: placed only in Previews, never during a real ready check
    editing = function()
        return previewOn
    end,
    draggable = function()
        return not settings().locked
    end,
})

-- A drag that starts on a heading (a button of its own) moves the window too.
function Window:BeginDrag()
    placement:BeginDrag()
end

function Window:EndDrag()
    placement:EndDrag()
end

-- A pull timer's fade (the shared UI.FadeOut): nil, "running", or "held" while the mouse is over it.
local pullFade
local function startPullFade()
    pullFade = "running"
    CRT.UI.FadeOut(frame, PULL_FADE, function()
        pullFade = nil
        stayOpen = false
        Window:Hide()
    end)
end

-- Every frame while a pull fade is on: the mouse over it (Keep it open on) stops the fade at full alpha, the mouse
-- leaving starts it again from the start. Keep it open turned off while it is held starts it again too.
local function followPullFade()
    if not pullFade then
        return
    end
    if not settings().holdOnHover then
        if pullFade == "held" then
            startPullFade()
        end
        return
    end
    local over = frame:IsMouseOver()
    if over and pullFade == "running" then
        CRT.UI.CancelFade(frame)
        pullFade = "held"
    elseif not over and pullFade == "held" then
        startPullFade()
    end
end

-- Past its seconds: whether it stays open now. It stays while it is being dragged, while a pull fade is on (the fade
-- closes it), and with "Keep it open while my mouse is over it" on, while the mouse is over it and HOVER_GRACE seconds
-- after the mouse leaves.
local hoverUntil = 0
local function heldOpen()
    if Placement.Dragging() == placement or pullFade then
        return true
    end
    if not settings().holdOnHover then
        return false
    end
    local now = GetTime()
    if frame:IsMouseOver() then
        hoverUntil = now + HOVER_GRACE
        return true
    end
    return now < hoverUntil
end

-- Its size (Scale on the Ready Check page), then its place.
local function applyPosition()
    frame:SetScale((settings().scale or 100) / 100)
    placement:Apply()
end

function build()
    frame = CreateFrame("Frame", "CowfeeRaidToolsReadyCheckWindow", UIParent, "BackdropTemplate")
    CRT.UI:RegisterLayer("readycheck", frame)
    frame:SetClampedToScreen(true)
    Window.Dress(frame)
    windowTable = Window.NewTable(frame, false, nil, function(key)
        Window:PostColumn(key)
    end)
    frame:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" and not previewOn then
            Window:Hide()
        end
    end)
    -- An X in the top right closes it too, with the timer text moved to its left.
    frame.close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    frame.close:SetSize(22, 22)
    frame.close:SetPoint("TOPRIGHT", -2, -2)
    frame.close:SetScript("OnClick", function()
        stayOpen = false
        Window:Hide()
    end)
    CRT.UI:SkinCloseButton(frame.close)
    frame.timer:ClearAllPoints()
    frame.timer:SetPoint("RIGHT", frame.close, "LEFT", -4, 0)


    -- Its time is checked every frame, so the mouse leaving is seen at once; it refreshes once a second, or sooner
    -- when refreshSoon asks.
    frame:SetScript("OnUpdate", function(_, dt)
        followPullFade()
        if not previewOn and GetTime() >= shownUntil and not heldOpen() then
            Window:Hide()
            return
        end
        sinceRefresh = sinceRefresh + dt
        if sinceRefresh < 1 then
            return
        end
        Window:Refresh()
    end)
    frame.reset = CRT.UI.ResetButton(frame, function()
        Window:ResetPosition()
    end)
    frame.reset:SetPoint("TOPRIGHT", -4, -4)
    frame.reset:Hide()
    frame:SetScale((settings().scale or 100) / 100)
    frame.gear = placement:Attach(frame, frame, { reset = frame.reset })
    frame.gear:Hide()
    frame:Hide()
end

-- sample shows the sample players from the Window tab instead of your group. stay keeps it open with
-- no timer until it is right-clicked, for /crt check.
function Window:Show(seconds, sample, stay)
    if not frame then
        build()
    end
    sampleOn = sample and true or false
    applyPosition()
    if not sample then
        send("Q") -- ask the group for their durability
    end
    if stay then
        stayOpen = true
        shownUntil = math.huge
    elseif not stayOpen then
        shownUntil = GetTime() + (seconds or settings().seconds or 30)
    end
    hoverUntil, pullFade = 0, nil
    CRT.UI.CancelFade(frame)
    frame:Show()
    self:Refresh()
end

function Window:Hide()
    stayOpen = false
    if frame and not previewOn then
        if pullFade then
            pullFade = nil
            CRT.UI.CancelFade(frame)
        end
        frame:Hide()
    end
end

function Window:ResetPosition()
    placement:Reset()
end

-- Applies changed settings: the look to the window (open or not) and the Window tab's copy, the rest to an open window.
function Window:Apply()
    Window.ApplyLook()
    if frame and frame:IsShown() then
        applyPosition()
        self:Refresh()
    end
end

-- A theme switch redraws the window, so its cells take the theme's warn and bad colours.
CRT.UI:OnTheme(function()
    Window:Apply()
end)

CRT.UI:RegisterPreview("readycheckwindow", function(on)
    if not frame then
        build()
    end
    previewOn = on
    -- a pull fade (running or held) never fades the preview away
    if on then
        pullFade = nil
        CRT.UI.CancelFade(frame)
    end
    frame.reset:SetShown(on and true or false)
    frame.gear:SetShown(on and true or false)
    -- the timer text sits left of whichever is shown: the gear (left of Reset) or the X
    frame.timer:ClearAllPoints()
    frame.timer:SetPoint("RIGHT", on and frame.gear or frame.close, "LEFT", -4, 0)
    if on then
        applyPosition()
        frame:Show()
        Window:Refresh()
    else
        frame:Hide()
    end
end)

-- Events -------------------------------------------------------------------------------------

local function mayShow()
    local s = settings()
    if not s.enabled then
        return false
    end
    if s.leadOnly and not (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) then
        return false
    end
    return true
end

local events = CreateFrame("Frame")
events:RegisterEvent("READY_CHECK")
events:RegisterEvent("READY_CHECK_CONFIRM")
events:RegisterEvent("READY_CHECK_FINISHED")
events:RegisterEvent("CHAT_MSG_ADDON")
events:RegisterEvent("START_PLAYER_COUNTDOWN")
events:SetScript("OnEvent", function(_, event, ...)
    if not CRT.db then
        return
    end
    if event == "READY_CHECK" then
        local initiator = ...
        readyState, durability, weapons = {}, {}, {}
        checkActive = true
        if initiator and not isSecret(initiator) then
            readyState[Ambiguate(initiator, "short")] = "ready"
        end
        durability[UnitName("player")] = myDurability()
        sendDurability()
        if mayShow() then
            Window:Show()
        end
    elseif event == "READY_CHECK_FINISHED" then
        checkActive = false
        Window:Refresh()
    elseif event == "START_PLAYER_COUNTDOWN" then
        -- A pull timer started: the window fades out over PULL_FADE seconds (Ready Check settings); the mouse over it
        -- holds the fade (followPullFade).
        if frame and frame:IsShown() and not previewOn and CRT.db.readycheck.fadeOnPull then
            startPullFade()
        end
    elseif event == "READY_CHECK_CONFIRM" then
        local unit, isReady = ...
        local name = unit and GetUnitName(unit, true)
        if name and not isSecret(name) and not isSecret(isReady) then
            readyState[Ambiguate(name, "short")] = isReady and "ready" or "notready"
        end
        refreshSoon()
    elseif event == "CHAT_MSG_ADDON" then
        local prefix, text, _, sender = ...
        if prefix == PREFIX and type(text) == "string" and sender and not isSecret(sender) then
            local percent = tonumber(text:match("^D:(%d+)$"))
            local mh, oh = text:match("^W:([%dxn]+):([%dxn]+)$")
            if text == "Q" then
                answerRequest()
            elseif percent then
                durability[Ambiguate(sender, "short")] = math.min(100, percent)
                refreshSoon()
            elseif mh then
                weapons[Ambiguate(sender, "short")] = { mh = decodeHand(mh), oh = decodeHand(oh), at = GetTime() }
                refreshSoon()
            end
        end
    end
end)
