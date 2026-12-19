local ADDON, CRT = ...

-- The first run (the UX rules: a new player is told CRT is there and where to begin).
--   Chat line  on the login of a fresh install (no CRTDB before it: CRT.freshInstall in Core.lua), one line in
--              CRT's print colour: /crt to open, /crt help for the commands. A fresh install happens once per
--              account, so the line never shows again.
--   Welcome    a small dialog (UI.Window) over the main window: one sentence on what CRT is, then I'm a raider
--              | I lead or assist (UI.Toggle2, neither lit at first), each showing three next steps, a row each
--              with a button that goes there; Got it closes it. The first time the main window opens after a
--              fresh install it opens by itself (CRTDB.welcome.pending, set by Core.lua on a fresh install and
--              cleared when it closes), so a player upgrading never sees it on their own. Start here's Welcome
--              button and /crt welcome open it any time.
--   Tools for leads  under the leader's steps only: a checkbox per tool raiders don't need (LEAD_TOOLS), each reading
--              and writing its setting through Start here's What's on row of the same key (its path, set and help),
--              so both stay in step; a key What's on doesn't have is skipped. Turn on all (bottom left) ticks them all
--              and greys once they are. Picking a choice changes no setting by itself.
-- welcome is account-wide (Profiles.lua's SHARED) and never in Export settings only, like whatsNew.

local W = {}
CRT.Welcome = W
local UI = CRT.UI

local TEXT = CRT.Locale("UI.Welcome", {
    ready = "Ready. Type |cffffd100/crt|r to open it, or |cffffd100/crt help|r for the commands.",
    title = "Welcome to Cowfee Raid Tools",
    intro = "Cowfee Raid Tools helps your raid with boss alerts, raid notes, ready checks and raid layouts.",
    raider = "I'm a raider",
    leader = "I lead or assist",
    pick = "Pick one to see where to start.",
    gotIt = "Got it",
    leadTitle = "Tools for leads",
    leadAside = "(off for raiders)",
    turnOnAll = "Turn on all",
    turnOnAllTip = "Turns on every tool listed here.",
    allOn = "Every tool here is already on.",
})
W.TEXT = TEXT

-- The next steps for each choice: the step's text, its button's label and where the button goes; spot, for a step
-- that names one setting, the page and key it is registered under (UI:RegisterSpot), spotlighted once there.
local STEPS = {
    raider = {
        -- label() is the button's text while it follows a state; it reads like the title bar's Previews button
        { text = "Place your windows where you want them.", button = "Previews", go = function()
            W.TogglePreviews()
        end, label = function()
            return UI:AnyPreview() and "Previews: ON" or "Previews"
        end },
        { text = "Pick the voice that reads your alerts out.", button = "Alert settings", go = function()
            CRT.NotesPage.Open("alerts")
        end, spot = { "notes", "voice" } },
        { text = "See what's on, and switch off what you don't need.", button = "What's on", go = function()
            UI:Show("start")
        end },
    },
    leader = {
        { text = "Build a raid layout for your groups.", button = "Raid Groups", go = function()
            UI:Show("groups")
        end },
        { text = "Set up the ready check.", button = "Ready Check", go = function()
            UI:Show("readycheck")
        end },
        { text = "Write a note for the next boss.", button = "Raid Notes", go = function()
            CRT.NotesPage.Open("notes")
        end },
    },
}
W.STEPS = STEPS

-- Tools for leads, in order: the What's on row's key, the box's label and its short description.
local LEAD_TOOLS = {
    { key = "requests", label = "Requests", text = "ask who needs a vantus rune" },
    { key = "markerBar", label = "Marker bar", text = "raid and world markers" },
    { key = "combatLog", label = "Combat log", text = "log raid pulls for logs" },
}
W.LEAD_TOOLS = LEAD_TOOLS

-- Every number the window is placed with, in px: its width; the gaps under the intro, the choice and between
-- steps; a step's number column and the gap before its button; the choice's and the buttons' heights.
-- Tools for leads: the gap above its heading, between the heading and (off for raiders), above and under the rule;
-- a tool's checkbox (the box sits 2 px in, as the What's new window's), the gap after it, the gap between the
-- labels' column and the descriptions, and the gap between tool rows.
local L = {
    width = 460, top = 4, introGap = 12, choiceGap = 12, stepGap = 8, number = 18, buttonGap = 10,
    choiceH = 24, button = 22, footerGap = 14, aside = 12,
    leadGap = 14, leadAsideGap = 6, ruleGap = 6, check = 24, checkInset = 2, checkGap = 2, descGap = 10, toolGap = 2,
}
W.LAYOUT = L

local function db()
    return CRT.db and CRT.db.welcome
end

local view = { steps = {}, lead = { rows = {} } }
W.view = view

-- The Previews step: turning them on steps the main window aside (view.hidMain remembers it did), so they show
-- uncovered; turning them off brings it back. A main window the player opened since is theirs: left alone.
function W.TogglePreviews()
    if UI:AnyPreview() then
        local hid = view.hidMain
        view.hidMain = false
        UI:SetPreviews(false)
        if hid and not (UI.frame and UI.frame:IsShown()) then
            UI:Show()
        end
        return
    end
    UI:SetPreviews(true)
    if UI:AnyPreview() then -- in combat they refuse, and the main window stays
        view.hidMain = UI:HideKeepingPreviews()
    end
end

-- The Welcome closing: previews it turned on go off and the main window it hid comes back. If the player opened
-- the main window meanwhile, the previews belong to it (its title bar) and stay.
local function restoreMain()
    local hid = view.hidMain
    view.hidMain = false
    if not hid or (UI.frame and UI.frame:IsShown()) then
        return
    end
    UI:SetPreviews(false)
    UI:Show()
end

-- A frame's edges on screen (its own units times its effective scale), or nil before it is laid out.
local function screenRect(f)
    if type(f) ~= "table" or not f.GetLeft then
        return nil
    end
    local l, r, t, b = f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom()
    if not (tonumber(l) and tonumber(r) and tonumber(t) and tonumber(b)) then
        return nil
    end
    local s = tonumber(f.GetEffectiveScale and f:GetEffectiveScale()) or 1
    return { l = l * s, r = r * s, t = t * s, b = b * s, s = s }
end

local function overlaps(a, b)
    return a.l < b.r and b.l < a.r and a.b < b.t and b.b < a.t
end

-- A step's spotlighted setting under the Welcome (the voice step's Voice row on Alert settings): the Welcome moves
-- beside the main window, right of it or else left, kept on screen, so the box shows. Returns whether it moved.
local function moveAside(target)
    local win = view.win
    local w, c, m, screen = screenRect(win), screenRect(target), screenRect(UI.frame), screenRect(UIParent)
    if not (w and c and m and screen) or not overlaps(w, c) then
        return false
    end
    local width, height = w.r - w.l, w.t - w.b
    local x = m.r + L.aside
    if x + width > screen.r then
        x = m.l - L.aside - width
    end
    x = math.max(screen.l, math.min(x, screen.r - width))
    local top = math.max(screen.b + height, math.min(w.t, screen.t))
    win:ClearAllPoints()
    win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / w.s, top / w.s)
    return true
end
W.MoveAside = moveAside

-- One step row: its number, its text and its button, made the first time it is needed.
local function stepRow(i, c)
    local r = view.steps[i]
    if not r then
        r = {}
        r.number = c:CreateFontString(nil, "OVERLAY", "CRTFontNormal")
        r.number:SetJustifyH("LEFT")
        r.text = c:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
        r.text:SetJustifyH("LEFT")
        r.text:SetWordWrap(true)
        r.button = UI.PanelButton(c, "", L.button, function()
            if r.go then
                r.go()
            end
            if r.spot and UI.GoToSpot then
                local target = UI:GoToSpot(r.spot[1], r.spot[2])
                if target then
                    -- now, and again on the next frame once the page that just opened is laid out
                    moveAside(target)
                    if C_Timer and C_Timer.After then
                        C_Timer.After(0, function()
                            if UI.spotlight and UI.spotlight.target == target then
                                moveAside(target)
                            end
                        end)
                    end
                end
            end
        end)
        view.steps[i] = r
    end
    return r
end

local function textHeight(fs)
    return math.ceil(fs:GetStringHeight() or 0)
end

-- What's on's row for a key (Start here: its path, set and help), or nil when What's on doesn't have it.
local function whatsOnRow(key)
    local start = CRT.StartPage
    for _, section in ipairs(start and start.WHATS_ON or {}) do
        for _, row in ipairs(section) do
            if row.key == key then
                return row
            end
        end
    end
    return nil
end

-- The boxes show their settings now; Turn on all greys once every tool shown is on.
local function refreshLead()
    local start, lead = CRT.StartPage, view.lead
    local anyOff = false
    for _, r in ipairs(lead.rows) do
        if r.def then
            local on = start.Get(r.def) and true or false
            r.check:SetChecked(on)
            anyOff = anyOff or not on
        end
    end
    if lead.all then
        lead.all:SetEnabled(anyOff)
    end
end
W.RefreshLead = refreshLead

-- A tool turned on or off here: through its What's on row, so Start here's box follows.
local function setTool(row, on)
    local start = CRT.StartPage
    start.Set(row, on)
    refreshLead()
    if start.Refresh then
        start.Refresh()
    end
end

local function turnOnAll()
    local start = CRT.StartPage
    for _, r in ipairs(view.lead.rows) do
        if r.def and not start.Get(r.def) then
            start.Set(r.def, true)
        end
    end
    refreshLead()
    if start.Refresh then
        start.Refresh()
    end
end

-- One tool's row: the skinned checkbox, its label (the box's click reaches over it) and its muted description.
local function leadRow(i, c)
    local r = view.lead.rows[i]
    if not r then
        r = { key = LEAD_TOOLS[i].key }
        r.check = CreateFrame("CheckButton", nil, c, "UICheckButtonTemplate")
        r.check:SetSize(L.check, L.check)
        UI:SkinCheckButton(r.check)
        r.check:SetScript("OnClick", function(self)
            if r.def then
                setTool(r.def, self:GetChecked())
            end
        end)
        r.label = c:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
        r.label:SetJustifyH("LEFT")
        r.label:SetWordWrap(false)
        r.label:SetPoint("LEFT", r.check, "RIGHT", L.checkGap, 0)
        r.desc = c:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
        r.desc:SetJustifyH("LEFT")
        r.desc:SetWordWrap(true)
        UI.Tint(r.desc, "SetTextColor", "muted")
        view.lead.rows[i] = r
    end
    return r
end

-- Places Tools for leads from y (under the leader's steps; hidden otherwise or when What's on has none of the tools).
-- Returns the y under it, with a step's gap after it as the steps leave.
local function placeLead(c, inner, y)
    local lead = view.lead
    local labelW, any = 0, false
    for i, tool in ipairs(LEAD_TOOLS) do
        local r = leadRow(i, c)
        r.def = view.picked == "leader" and whatsOnRow(tool.key) or nil
        r.label:SetText(tool.label)
        r.desc:SetText(tool.text)
        if r.def and r.def.help and not r.help then
            r.help = UI.HelpRight(r.label, r.def.help[1], r.def.help[2])
        end
        for _, part in ipairs({ r.check, r.label, r.desc }) do
            part:SetShown(r.def ~= nil)
        end
        if r.help then
            r.help:SetShown(r.def ~= nil and r.def.help ~= nil)
        end
        if r.def then
            any = true
            local help = r.def.help and (UI.HELP_GAP + UI.HELP_SIZE) or 0
            labelW = math.max(labelW, math.ceil(r.label:GetStringWidth() or 0) + help)
        end
    end
    for _, part in ipairs({ lead.heading, lead.aside, lead.rule, lead.all }) do
        part:SetShown(any)
    end
    if not any then
        return y
    end
    y = y - L.stepGap + L.leadGap
    lead.heading:ClearAllPoints()
    lead.heading:SetPoint("TOPLEFT", c, "TOPLEFT", 0, -y)
    lead.aside:ClearAllPoints()
    lead.aside:SetPoint("LEFT", lead.heading, "RIGHT", L.leadAsideGap, 0)
    y = y + math.max(textHeight(lead.heading), textHeight(lead.aside)) + L.ruleGap
    lead.rule:ClearAllPoints()
    lead.rule:SetPoint("TOPLEFT", c, "TOPLEFT", 0, -y)
    lead.rule:SetPoint("TOPRIGHT", c, "TOPRIGHT", 0, -y)
    y = y + 1 + L.ruleGap
    local descX = L.check - L.checkInset + L.checkGap + labelW + L.descGap
    for _, r in ipairs(lead.rows) do
        if r.def then
            r.desc:SetWidth(math.max(1, inner - descX))
            local h = math.max(L.check, textHeight(r.desc), textHeight(r.label))
            r.check:ClearAllPoints()
            r.check:SetPoint("TOPLEFT", c, "TOPLEFT", -L.checkInset, -(y + (h - L.check) / 2))
            r.desc:ClearAllPoints()
            r.desc:SetPoint("TOPLEFT", c, "TOPLEFT", descX, -(y + (h - textHeight(r.desc)) / 2))
            r.check:SetHitRectInsets(0, -(L.checkGap + math.ceil(r.label:GetStringWidth() or 0)), 0, 0)
            r.top, r.h = y, h
            y = y + h + L.toolGap
        end
    end
    local fs = lead.all:GetFontString()
    lead.all:SetWidth(UI.PanelButtonWidth(fs and fs:GetStringWidth() or 0))
    refreshLead()
    return y - L.toolGap + L.stepGap
end

local fill

-- Tools for leads' fixed parts: the heading with (off for raiders), the rule under it and Turn on all.
local function buildLead(c)
    local lead = view.lead
    lead.heading = c:CreateFontString(nil, "OVERLAY", "CRTFontNormal")
    lead.heading:SetJustifyH("LEFT")
    UI.ThemedText(lead.heading, function()
        return UI.HeadingText(TEXT.leadTitle)
    end)
    lead.aside = c:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    lead.aside:SetJustifyH("LEFT")
    lead.aside:SetText(TEXT.leadAside)
    UI.Tint(lead.aside, "SetTextColor", "muted")
    lead.rule = c:CreateTexture(nil, "ARTWORK")
    lead.rule:SetHeight(1)
    UI.Tint(lead.rule, "SetColorTexture", "border")
    lead.all = UI.PanelButton(c, TEXT.turnOnAll, L.button, turnOnAll)
    lead.all:SetPoint("BOTTOMLEFT", 0, 0)
    -- greyed, it still shows its tooltip, with the reason
    if lead.all.SetMotionScriptsWhileDisabled then
        lead.all:SetMotionScriptsWhileDisabled(true)
    end
    lead.all:HookScript("OnEnter", function(self)
        if self:IsEnabled() then
            UI.TooltipOwner(GameTooltip, self, "ANCHOR_RIGHT")
            GameTooltip:SetText(TEXT.turnOnAll, 1, 1, 1)
            UI.AddTooltipText(GameTooltip, TEXT.turnOnAllTip)
            GameTooltip:Show()
        else
            UI.DisabledTooltip(self, TEXT.turnOnAll, TEXT.turnOnAllTip, TEXT.allOn)
        end
    end)
    lead.all:HookScript("OnLeave", function()
        GameTooltip:Hide()
    end)
end

local function build()
    local win = UI.Window("CRTWelcome", {
        kind = "dialog", title = TEXT.title, width = L.width, height = 200,
        saved = function()
            local d = db()
            return d and d.window
        end,
    })
    local c = win.content
    view.intro = c:CreateFontString(nil, "OVERLAY", "CRTFontNormal")
    view.intro:SetJustifyH("LEFT")
    view.intro:SetWordWrap(true)
    view.intro:SetText(TEXT.intro)
    view.choice = UI.Toggle2(c, { { key = "raider", label = TEXT.raider }, { key = "leader", label = TEXT.leader } }, function(key)
        view.picked = key
        fill()
    end, { h = L.choiceH, font = "CRTFontNormal" })
    view.pick = c:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    view.pick:SetJustifyH("LEFT")
    view.pick:SetText(TEXT.pick)
    view.got = UI.PanelButton(c, TEXT.gotIt, L.button, function()
        win:Hide()
    end)
    view.got:SetPoint("BOTTOMRIGHT", 0, 0)
    buildLead(c)
    -- closed any way (Got it, X, Escape): it no longer opens by itself
    win:HookScript("OnHide", function(self)
        if not self:IsShown() then
            restoreMain()
            local d = db()
            if d then
                d.pending = false
            end
        end
    end)
    view.win = win
    -- previews turned on or off anywhere (title bar, /crt previews, the main window closing): the button's label
    -- follows, and the row is placed again for its new width
    UI:OnPreviewChange(function()
        if not UI:AnyPreview() then
            view.hidMain = false
        end
        if win:IsShown() and view.picked then
            fill()
        end
    end)
end

-- Places everything from the top and sizes the window to fit, for the choice picked (none at first).
fill = function()
    local win, c = view.win, view.win.content
    local D = UI.WINDOW_DEFAULTS
    local inner = L.width - 2 * D.inset
    local y = L.top
    view.intro:SetWidth(inner)
    view.intro:ClearAllPoints()
    view.intro:SetPoint("TOPLEFT", c, "TOPLEFT", 0, -y)
    y = y + textHeight(view.intro) + L.introGap
    view.choice:Size(inner)
    view.choice:PlaceLeft(0, -y)
    view.choice:Select(view.picked)
    y = y + L.choiceH + L.choiceGap
    local steps = STEPS[view.picked]
    view.pick:SetShown(steps == nil)
    if not steps then
        view.pick:ClearAllPoints()
        view.pick:SetPoint("TOPLEFT", c, "TOPLEFT", 0, -y)
        y = y + textHeight(view.pick) + L.stepGap
    end
    for i, step in ipairs(steps or {}) do
        local r = stepRow(i, c)
        r.go, r.spot = step.go, step.spot
        r.number:SetText(i .. ".")
        r.button:SetText(step.label and step.label() or step.button)
        local fs = r.button:GetFontString()
        r.button:SetWidth(UI.PanelButtonWidth(fs and fs:GetStringWidth() or 0))
        r.text:SetWidth(math.max(1, inner - L.number - L.buttonGap - r.button:GetWidth()))
        r.text:SetText(step.text)
        local h = math.max(L.button, textHeight(r.text))
        r.number:ClearAllPoints()
        r.number:SetPoint("TOPLEFT", c, "TOPLEFT", 0, -(y + (h - textHeight(r.number)) / 2))
        r.text:ClearAllPoints()
        r.text:SetPoint("TOPLEFT", c, "TOPLEFT", L.number, -(y + (h - textHeight(r.text)) / 2))
        r.button:ClearAllPoints()
        r.button:SetPoint("TOPRIGHT", c, "TOPRIGHT", 0, -(y + (h - L.button) / 2))
        for _, part in ipairs({ r.number, r.text, r.button }) do
            part:Show()
        end
        r.top, r.h = y, h
        y = y + h + L.stepGap
    end
    for i = #(steps or {}) + 1, #view.steps do
        local r = view.steps[i]
        r.number:Hide()
        r.text:Hide()
        r.button:Hide()
    end
    y = placeLead(c, inner, y)
    view.height = math.ceil(D.titleHeight + 4 + y - L.stepGap + L.footerGap + L.button + D.inset)
    win:SetSize(L.width, view.height)
end
W.Fill = function()
    fill()
end

-- Opens the Welcome (Start here's button, /crt welcome), with neither choice picked.
function W:Open()
    if not view.win then
        build()
    end
    view.picked = nil
    fill()
    if not view.win:IsShown() then
        view.win:Show()
    end
    view.win:Raise()
end

-- The main window just opened (UI:Show): the first time after a fresh install, the Welcome opens over it.
function W:FirstOpen()
    local d = db()
    if d and d.pending == true and not (view.win and view.win:IsShown()) then
        self:Open()
    end
end

-- /crt welcome
if CRT.Slash then
    CRT.Slash:Register("welcome", {
        run = function(rest)
            if rest ~= "" then
                return false
            end
            W:Open()
        end,
        help = { "[/crt welcome] - the Welcome: where to start as a raider or as a leader" },
        top = true,
    })
end

-- The chat line, on the login of a fresh install.
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event)
    if event ~= "PLAYER_LOGIN" then
        return
    end
    self:UnregisterEvent("PLAYER_LOGIN")
    if CRT.freshInstall then
        CRT:Print(TEXT.ready)
    end
end)
