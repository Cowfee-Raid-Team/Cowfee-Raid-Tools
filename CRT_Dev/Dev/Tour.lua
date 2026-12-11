local ADDON, CRT = ...

-- Developer builds only: tour mode, for the Demo Platform's click-through tours. /crt dev tour <name> puts CRT in
-- each state of a scene in turn, one step at a time, on a flat black screen, so each step can be captured as a
-- screenshot. A scene registers itself (Tour:Register, CRT_Dev/Dev/TourHealers.lua is the first): its steps, each
-- a label and one or more parts, each part a caption, apply (puts CRT in that state) and hotspot (what to point at).
--   /crt dev tour <name>   starts a tour        /crt dev tour next, back   steps
--   /crt dev tour off      ends it (or Esc)     /crt dev tour bar          shows the step bar again after Hide
--   /crt dev tour export   the steps' captions and hotspots as JSON in a copy box
-- Nothing it shows is saved or sent:
--   * the saved data: while it runs CRT.db is a copy of it (the scene writes its made-up data into the copy), so
--     every write lands in the copy and CRTDB stays as it was; a logout or /reload mid-tour puts CRTDB back first
--     (PLAYER_LOGOUT fires before the game writes the saved variables). CRTDBChar is never touched.
--   * the readers the copy can't cover (the group, who you are, whether you lead) are stood in for by the scene
--     through ctx:Hook, which keeps the function it replaced and puts that very one back when the tour ends.
--   * every way CRT shares with the group from here is stood in for too (SENDS below): a line in chat and
--     Tour.blocked say what was not sent.
--   * the Timeline's Undo gets lists of its own for the tour's length, so Ctrl+Z after it never reaches the copy.
-- When it ends, the Timeline page, its pop-out and view, the main window and the layers go back as they were, put
-- back on a second copy of the saved data, so nothing written on the way out reaches CRTDB either; then CRTDB is
-- CRT.db again and every change event fires, so each page and cache reads it.
-- It won't start in combat, during a boss encounter or in a group (so no real note or proposal can arrive into the
-- copy), and ends itself when combat or an encounter starts. While it runs the main window stays hidden: /crt, the
-- minimap button and the game menu's button (UI:Show, UI:Toggle) only say to end the tour first.
-- The screen: the backdrop is a full-screen black frame on DIALOG, over the game's own frames, and for the tour CRT's
-- main window and Timeline window go on FULLSCREEN and the pop-ups on FULLSCREEN_DIALOG (in the copy of the
-- settings; UI:ApplyLayers draws them), so they and the step bar (a pop-up, UI:RegisterLayer) draw over it. Menus
-- open on TOOLTIP (UI.MenuOnTop), as do tooltips; a dragged cast or row is part of the Timeline window.
-- Each step shown writes its caption and hotspot (a frame's name and its rect in screen pixels, from the top left) to
-- chat and to CRT.Dev.TourLog, kept for the session only.
-- Game calls (warcraft.wiki.gg, read 2026-12-11): GetPhysicalScreenSize, InCombatLockdown, PLAYER_REGEN_DISABLED,
-- ENCOUNTER_START, PLAYER_LOGOUT, Menu.GetManager():CloseMenus() (Blizzard_Menu's MenuManagerProxyMixin).

local UI = CRT.UI
local Tour = { scenes = {}, order = {}, blocked = {} }
CRT.TourDev = Tour

local log = {} -- every step shown, one entry per tour, step and part
Tour.log = log
if CRT.Dev then
    CRT.Dev.TourLog = log
end

-- Some keys below format two or more values (%s, %d) in a fixed order: a translation keeps that order (see Locale.lua).
local TEXT = CRT.Locale("Dev.Tour", {
    usage = "/crt dev tour %s starts a tour; off ends it, next and back step, bar shows the step bar again, export copies the steps.",
    noScene = "No tour named %s. The tours: %s.",
    combat = "A tour can't start in combat or during a boss encounter.",
    inGroup = "A tour can't start in a group: leave it first, so no real note or proposal reaches the tour.",
    endFirst = "End the tour first (/crt dev tour off).",
    running = "A tour is running. /crt dev tour off ends it.",
    notRunning = "No tour is running.",
    started = "The %s tour started. Nothing it shows is saved or sent. Esc or /crt dev tour off ends it.",
    ended = "The tour ended. Everything is back as it was.",
    endedCombat = "Combat started, so the tour ended. Everything is back as it was.",
    failed = "The tour couldn't start: %s",
    step = "Step %d of %d: %s",
    chat = "Tour step %d of %d: %s. %s Hotspot: %s.",
    notSent = "Tour: %s not sent. A tour sends nothing.",
    back = "Back",
    next = "Next",
    hide = "Hide",
    barTitle = "Tour",
    barHelp = "Back and Next step through the tour. Hide keeps this bar out of the screenshot: move the mouse here to bring it back, or type /crt dev tour bar. Esc or /crt dev tour off ends the tour and puts everything back.",
    exportTitle = "Tour steps",
    exportEmpty = "No tour steps yet: run a tour first.",
    sends = {
        comm = "a message to the group",
        note = "a raid note",
        proposals = "moved casts to the raid lead",
        order = "a healer order",
        check = "an addon check",
    },
})
Tour.TEXT = TEXT

local BACKDROP_STRATA = "DIALOG"
-- The layers lifted over the backdrop for the tour, and how high (only ever up)
local LIFT = { panel = "FULLSCREEN", timeline = "FULLSCREEN", popups = "FULLSCREEN_DIALOG" }
local BAR_H, BAR_Y, BUTTON_H, PAD, GAP = 30, 40, 22, 8, 8
local EXPORT_W, EXPORT_H = 640, 420

-- Every way CRT shares with the group from what a tour shows: module, function, what it sends, and what it returns
-- when it sends nothing.
local SENDS = {
    { "Comm", "Send", "comm", false },
    { "NoteComm", "Share", "note", nil },
    { "NoteTargets", "Share", "note", nil }, -- a note sent on into the note targets (CRT_Core/Integrations)
    { "NoteProposals", "Send", "proposals", 0 },
    { "HealerOrderShare", "Push", "order", nil },
    { "AddonCheck", "Check", "check", false },
}

local active -- the running tour: { key, scene, states, index, real, hooks, stepHooks, ui, undo }
local ending = false
local lastScene

-- Helpers -------------------------------------------------------------------------------------------------------

local function deepCopy(v)
    if type(v) ~= "table" then
        return v
    end
    local out = {}
    for k, x in pairs(v) do
        out[k] = deepCopy(x)
    end
    return out
end

local function report(err)
    local handler = geterrorhandler and geterrorhandler()
    if handler then
        handler(err)
    else
        CRT:Print(tostring(err))
    end
end

-- In combat or a boss encounter (Notes/Data.lua's Busy, the one check of both).
local function busy()
    local Notes = CRT.Notes
    if Notes and Notes.Busy then
        return Notes.Busy()
    end
    return InCombatLockdown and InCombatLockdown() or false
end

-- Stands v in for t[k], keeping what was there (once) in list, to put back by unhook.
local function hookIn(list, t, k, v)
    if type(t) ~= "table" then
        return
    end
    local had = false
    for _, h in ipairs(list) do
        had = had or (h.t == t and h.k == k)
    end
    if not had then
        list[#list + 1] = { t = t, k = k, old = rawget(t, k) }
    end
    rawset(t, k, v)
end

local function unhook(list)
    for i = #list, 1, -1 do
        rawset(list[i].t, list[i].k, list[i].old)
        list[i] = nil
    end
end

-- Closes any open menu (a step's right-click menu).
local function closeMenus()
    if Menu and Menu.GetManager then
        pcall(function()
            Menu.GetManager():CloseMenus()
        end)
    end
end

-- Every change event, so each page and window draws the data CRT.db holds now.
local function fireAll()
    for _, fire in ipairs({
        function() CRT.Notes:Fire() end,
        function() CRT.Alerts:Fire() end,
        function() CRT.Timeline:Fire() end,
        function() CRT.Groups:Fire() end,
        function() CRT.Bosses:FireRoute() end,
    }) do
        local ok, err = pcall(fire)
        if not ok then
            report(err)
        end
    end
end

-- CRT.db becomes db. Inside the Timeline Undo's Quietly, so the change is never an undo step and Undo's copy is
-- taken from db.
local function swap(db)
    local Undo = CRT.TimelineUndo
    if Undo and Undo.Quietly then
        local ok, err = pcall(Undo.Quietly, Undo, function()
            CRT.db = db
        end)
        if not ok then
            report(err)
        end
    end
    CRT.db = db
end

-- The context a scene's Build and steps get.
local ctx = {}

-- Stands v in for t[k] until the tour ends; the very one that was there goes back.
function ctx:Hook(t, k, v)
    hookIn(active.hooks, t, k, v)
end

-- The same, until the step changes.
function ctx:StepHook(t, k, v)
    hookIn(active.stepHooks, t, k, v)
end

-- Says in chat (and in Tour.blocked) that something was not sent.
local function blocked(kind)
    local what = TEXT.sends[kind] or kind
    Tour.blocked[#Tour.blocked + 1] = { what = what, tour = active and active.key }
    CRT:Print(string.format(TEXT.notSent, what))
end

local function blockSends()
    for _, s in ipairs(SENDS) do
        local mod, fn, kind, ret = CRT[s[1]], s[2], s[3], s[4]
        if type(mod) == "table" and type(mod[fn]) == "function" then
            hookIn(active.hooks, mod, fn, function()
                blocked(kind)
                return ret
            end)
        end
    end
end

-- The layers lifted over the backdrop, in the copy of the settings.
local function lift(db)
    local rank = {}
    for i, s in ipairs(UI.STRATA) do
        rank[s.key] = i
    end
    db.ui = db.ui or {}
    db.ui.layers = db.ui.layers or {}
    for key, strata in pairs(LIFT) do
        if (rank[UI:Layer(key)] or 0) < rank[strata] then
            db.ui.layers[key] = strata
        end
    end
end

-- The rect -------------------------------------------------------------------------------------------------------

local function scaleOf(r)
    local ok, s = pcall(function()
        return r:GetEffectiveScale()
    end)
    if ok and type(s) == "number" then
        return s
    end
    local parent = r.GetParent and r:GetParent()
    return parent and scaleOf(parent) or 1
end

-- The rect around regions, in screen pixels from the top left ({ x, y, w, h }); in the game's units, from the
-- bottom left, when the screen's size can't be read. Nil when none of them has a place.
local function rectOf(regions)
    local l, b, r, t
    for _, f in ipairs(regions or {}) do
        local fl, fb, fw, fh = f:GetLeft(), f:GetBottom(), f:GetWidth(), f:GetHeight()
        if type(fl) == "number" and type(fb) == "number" and type(fw) == "number" and type(fh) == "number" then
            local s = scaleOf(f)
            fl, fb, fw, fh = fl * s, fb * s, fw * s, fh * s
            l, b = math.min(l or fl, fl), math.min(b or fb, fb)
            r, t = math.max(r or (fl + fw), fl + fw), math.max(t or (fb + fh), fb + fh)
        end
    end
    if not l then
        return nil
    end
    local pw, ph = GetPhysicalScreenSize and GetPhysicalScreenSize()
    local uh = (UIParent:GetHeight() or 0) * scaleOf(UIParent)
    local function round(n)
        return math.floor(n + 0.5)
    end
    if type(pw) ~= "number" or type(ph) ~= "number" or uh <= 0 then
        return { x = round(l), y = round(b), w = round(r - l), h = round(t - b), units = "ui" }
    end
    local k = ph / uh
    return { x = round(l * k), y = round(ph - t * k), w = round((r - l) * k), h = round((t - b) * k), units = "px",
        screenW = round(pw), screenH = round(ph) }
end

-- JSON -----------------------------------------------------------------------------------------------------------

local function jsonString(s)
    s = tostring(s):gsub('[%c"\\]', function(c)
        local named = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }
        return named[c] or string.format("\\u%04x", c:byte())
    end)
    return '"' .. s .. '"'
end

local function json(v, indent)
    indent = indent or ""
    if type(v) == "number" then
        return (v == math.floor(v)) and string.format("%d", v) or string.format("%.3f", v)
    elseif type(v) == "boolean" then
        return tostring(v)
    elseif type(v) ~= "table" then
        return v == nil and "null" or jsonString(v)
    end
    local inner, parts = indent .. "  ", {}
    if #v > 0 or next(v) == nil then
        for _, x in ipairs(v) do
            parts[#parts + 1] = inner .. json(x, inner)
        end
        return #parts == 0 and "[]" or ("[\n" .. table.concat(parts, ",\n") .. "\n" .. indent .. "]")
    end
    local keys = {}
    for k in pairs(v) do
        keys[#keys + 1] = tostring(k)
    end
    table.sort(keys)
    for _, k in ipairs(keys) do
        parts[#parts + 1] = inner .. jsonString(k) .. ": " .. json(v[k], inner)
    end
    return "{\n" .. table.concat(parts, ",\n") .. "\n" .. indent .. "}"
end
Tour.JSON = json

-- The screen: backdrop and step bar ---------------------------------------------------------------------------------

local function backdrop()
    local f = Tour.backdrop
    if f then
        return f
    end
    f = CreateFrame("Frame", "CowfeeRaidToolsTourBackdrop", UIParent)
    f:SetAllPoints(UIParent)
    -- not a window, so not a layer: under the lifted CRT windows (see the top), over the game's frames
    f:SetFrameStrata(BACKDROP_STRATA)
    f:EnableMouse(true) -- a click on the black never reaches the world or a frame under it
    f.tex = f:CreateTexture(nil, "BACKGROUND")
    f.tex:SetAllPoints()
    f.tex:SetColorTexture(0, 0, 0, 1)
    f:Hide()
    Tour.backdrop = f
    return f
end

-- The bar's width from its parts: Back, the label and its (?), Next, Hide.
local function layBar(bar)
    local w = PAD + (bar.back:GetWidth() or 0) + GAP + (bar.label:GetStringWidth() or 0) + (UI.HELP_GAP or 4)
        + (UI.HELP_SIZE or 16) + GAP + (bar.nextButton:GetWidth() or 0) + GAP + (bar.hideButton:GetWidth() or 0) + PAD
    bar:SetWidth(w)
end

local function showBar()
    local bar = Tour.bar
    if bar then
        bar.userHidden = false
        bar.peek:Hide()
        bar:Show()
    end
end

local function hideBar()
    local bar = Tour.bar
    if bar then
        bar.userHidden = true
        bar:Hide()
        bar.peek:Show()
    end
end

local function buildBar()
    if Tour.bar then
        return Tour.bar
    end
    local white = "Interface\\Buttons\\WHITE8X8"
    local bar = CreateFrame("Frame", "CowfeeRaidToolsTourBar", UIParent, "BackdropTemplate")
    bar:SetBackdrop({ bgFile = white, edgeFile = white, edgeSize = 1 })
    UI.Tint(bar, "SetBackdropColor", "background", 0.95)
    UI.Tint(bar, "SetBackdropBorderColor", "accent")
    bar:SetHeight(BAR_H)
    bar:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, BAR_Y)
    bar:EnableMouse(true)
    UI:RegisterLayer("popups", bar)
    bar.back = UI.PanelButton(bar, TEXT.back, BUTTON_H, function()
        Tour:Back()
    end)
    bar.back:SetPoint("LEFT", bar, "LEFT", PAD, 0)
    bar.label = bar:CreateFontString(nil, "OVERLAY", "CRTFontNormal")
    bar.label:SetPoint("LEFT", bar.back, "RIGHT", GAP, 0)
    UI.Tint(bar.label, "SetTextColor", "text")
    bar.help = UI.HelpRight(bar.label, TEXT.barTitle, TEXT.barHelp, { parent = bar })
    bar.hideButton = UI.PanelButton(bar, TEXT.hide, BUTTON_H, hideBar)
    bar.hideButton:SetPoint("RIGHT", bar, "RIGHT", -PAD, 0)
    bar.nextButton = UI.PanelButton(bar, TEXT.next, BUTTON_H, function()
        Tour:Next()
    end)
    bar.nextButton:SetPoint("RIGHT", bar.hideButton, "LEFT", -GAP, 0)
    bar:Hide() -- before its OnHide: a new frame is shown, and hiding it now must not end anything
    -- Esc hides it (UISpecialFrames), which ends the tour; Hide only puts it out of the shot
    bar:SetScript("OnHide", function()
        if active and not ending and not bar.userHidden then
            Tour:Stop()
        end
    end)
    tinsert(UISpecialFrames, "CowfeeRaidToolsTourBar")
    -- where it was: the mouse there brings it back
    local peek = CreateFrame("Frame", nil, UIParent)
    peek:SetAllPoints(bar)
    UI:RegisterLayer("popups", peek)
    peek:EnableMouse(true)
    peek:SetScript("OnEnter", showBar)
    peek:Hide()
    bar.peek = peek
    Tour.bar = bar
    return bar
end

-- The main window: hidden for the tour, its pages still built for the steps ---------------------------------------

-- Builds a page (its frame and controls) without showing the main window, for a step that needs it.
function Tour.BuildPage(key)
    UI:Create()
    local page = UI.pages[key]
    if page and not page.frame then
        UI:BuildPage(page)
    end
end

local guarded = false
-- The main window hidden, and kept hidden while the tour runs, however it is asked to show.
local function holdMainWindow()
    local f = UI:Create()
    if not guarded then
        guarded = true
        f:HookScript("OnShow", function(self)
            if active and not ending then
                UI:HideKeepingPreviews()
            end
        end)
    end
    if f:IsShown() then
        UI:HideKeepingPreviews()
    end
    local function refuse()
        CRT:Print(TEXT.endFirst)
    end
    hookIn(active.hooks, UI, "Show", refuse)
    hookIn(active.hooks, UI, "Toggle", refuse)
end

-- Events: combat, an encounter, a logout ---------------------------------------------------------------------------

local events = CreateFrame("Frame")
Tour.events = events
local EVENTS = { "PLAYER_REGEN_DISABLED", "ENCOUNTER_START", "PLAYER_LOGOUT" }

-- A logout or /reload: the saved data back before the game writes it, nothing else.
local function stopForLogout()
    local a = active
    if not a then
        return
    end
    unhook(a.stepHooks)
    unhook(a.hooks)
    local Undo = CRT.TimelineUndo
    if Undo and a.undo then
        Undo.past, Undo.future = a.undo.past, a.undo.future
    end
    CRT.db = a.real
    active = nil
    for _, e in ipairs(EVENTS) do
        events:UnregisterEvent(e)
    end
end

events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGOUT" then
        stopForLogout()
    else
        Tour:Stop(true)
    end
end)

-- The UI as it was ------------------------------------------------------------------------------------------------

local function saveUI()
    local s = { shown = UI.frame and UI.frame:IsShown() and true or false, minimized = UI.minimized and true or false,
        page = CRT.db.lastPage, hidden = {} }
    for key, page in pairs(UI.pages) do
        if page.closeHides then
            s.hidden[key] = page.hidden and true or false
        end
    end
    local T = CRT.Timeline
    s.timeline = T and T.PageState and T:PageState() or nil
    return s
end

local function restoreUI(s)
    local T = CRT.Timeline
    if s.timeline and T and T.SetPageState then
        T:SetPageState(s.timeline)
    end
    if s.shown then
        UI:Show(s.page)
        UI:SetMinimized(s.minimized)
    elseif UI.frame and UI.frame:IsShown() then
        UI:HideKeepingPreviews()
    end
    for key, hidden in pairs(s.hidden) do
        if UI.pages[key] and (UI.pages[key].hidden and true or false) ~= hidden then
            UI:SetPageHidden(key, hidden)
        end
    end
    UI:ApplyLayers()
end

-- A closed Timeline window ends the tour too (Esc while the bar is hidden).
local watched = setmetatable({}, { __mode = "k" })
local function watchWindow()
    local T = CRT.Timeline
    local win = T and T.PopoutParts and T:PopoutParts().window
    if win and not watched[win] then
        watched[win] = true
        win:HookScript("OnHide", function()
            if active and not ending and not active.stepping then
                Tour:Stop()
            end
        end)
    end
end

-- Steps -----------------------------------------------------------------------------------------------------------

-- A scene's steps as one list of states: { step, of, part, parts, label, caption, apply, hotspot }.
local function flatten(scene)
    local out = {}
    for i, step in ipairs(scene.steps) do
        for p, part in ipairs(step.parts) do
            out[#out + 1] = { step = i, of = #scene.steps, part = p, parts = #step.parts, label = step.label,
                caption = part.caption, apply = part.apply, hotspot = part.hotspot }
        end
    end
    return out
end

-- Logs a state shown: in chat, and in the log (replacing the same tour, step and part).
local function record(st)
    local name, regions = "none", nil
    if st.hotspot then
        local ok, n, r = pcall(st.hotspot, ctx)
        if ok then
            name, regions = n or name, r
        else
            report(n)
        end
    end
    local rect = rectOf(regions) or { x = 0, y = 0, w = 0, h = 0, units = "none" }
    rect.frame = name
    local entry = { tour = active.key, title = active.scene.title, step = st.step, of = st.of, part = st.part,
        parts = st.parts, label = st.label, caption = st.caption, hotspot = rect }
    local at = #log + 1
    for i, e in ipairs(log) do
        if e.tour == entry.tour and e.step == entry.step and e.part == entry.part then
            at = i
        end
    end
    log[at] = entry
    table.sort(log, function(a, b)
        if a.tour ~= b.tour then
            return a.tour < b.tour
        end
        if a.step ~= b.step then
            return a.step < b.step
        end
        return a.part < b.part
    end)
    CRT:Print(string.format(TEXT.chat, st.step, st.of, st.label, st.caption,
        string.format("%s at %d, %d, %d x %d", name, rect.x, rect.y, rect.w, rect.h)))
end

function Tour:Go(i)
    if not active then
        CRT:Print(TEXT.notRunning)
        return false
    end
    local states = active.states
    i = math.max(1, math.min(#states, i or 1))
    closeMenus()
    unhook(active.stepHooks)
    active.index = i
    local st = states[i]
    active.stepping = true
    local ok, err = pcall(st.apply, ctx, st)
    active.stepping = false
    if not ok then
        report(err)
    end
    watchWindow()
    local bar = Tour.bar
    bar.label:SetText(string.format(TEXT.step, st.step, st.of, st.label))
    layBar(bar)
    record(st)
    return true
end

function Tour:Next()
    return self:Go(active and active.index + 1)
end

function Tour:Back()
    return self:Go(active and active.index - 1)
end

-- Starting and ending -----------------------------------------------------------------------------------------------

-- A scene: { key, title, Check() -> ok, reason; Build(ctx, db) on the copy of the saved data, once it is CRT.db;
-- steps = { { label, parts = { { caption, apply(ctx, state), hotspot(ctx) -> name, regions } } } } }.
function Tour:Register(scene)
    if not self.scenes[scene.key] then
        self.order[#self.order + 1] = scene.key
    end
    self.scenes[scene.key] = scene
end

function Tour:Names()
    return table.concat(self.order, ", ")
end

function Tour:IsActive()
    return active ~= nil
end

-- The state shown: { step, of, part, parts, label, caption }, or nil.
function Tour:Current()
    return active and active.states[active.index] or nil
end

-- The running tour's scene, else the last one run (its made-up data's names, for the tests).
function Tour.Scene()
    return active and active.scene or lastScene
end

function Tour:Start(key)
    if active then
        CRT:Print(TEXT.running)
        return false
    end
    local scene = self.scenes[key]
    if not scene then
        CRT:Print(string.format(TEXT.noScene, tostring(key), self:Names()))
        return false
    end
    if busy() then
        CRT:Print(TEXT.combat)
        return false
    end
    if IsInGroup and IsInGroup() then
        CRT:Print(TEXT.inGroup)
        return false
    end
    if scene.Check then
        local ok, why = scene.Check()
        if not ok then
            CRT:Print(string.format(TEXT.failed, tostring(why)))
            return false
        end
    end
    local real = CRT.db
    active = { key = key, scene = scene, states = flatten(scene), index = 1, real = real, hooks = {}, stepHooks = {} }
    lastScene = scene
    active.ui = saveUI()
    local Undo = CRT.TimelineUndo
    if Undo then
        active.undo = { past = Undo.past, future = Undo.future }
        Undo.past, Undo.future = {}, {}
    end
    blockSends()
    holdMainWindow()
    local copy = deepCopy(real)
    lift(copy)
    if type(copy.welcome) == "table" then
        copy.welcome.pending = false -- never the Welcome over the tour
    end
    swap(copy)
    local ok, err = pcall(scene.Build, ctx, copy)
    if not ok then
        report(err)
        self:Stop()
        CRT:Print(string.format(TEXT.failed, tostring(err)))
        return false
    end
    fireAll()
    UI:ApplyLayers()
    backdrop():Show()
    buildBar()
    showBar()
    for _, e in ipairs(EVENTS) do
        events:RegisterEvent(e)
    end
    CRT:Print(string.format(TEXT.started, scene.title))
    self:Go(1)
    return true
end

-- Ends the tour and puts everything back. combat: it ended because combat or an encounter started.
function Tour:Stop(combat)
    local a = active
    if not a or ending then
        return false
    end
    ending = true
    closeMenus()
    unhook(a.stepHooks)
    unhook(a.hooks)
    -- the UI put back on a second copy of the saved data: what it writes on the way goes nowhere
    swap(deepCopy(a.real))
    local ok, err = pcall(function()
        fireAll()
        restoreUI(a.ui)
    end)
    if not ok then
        report(err)
    end
    -- Undo's copy is of that second copy, equal to the saved data; then the real lists and the saved data back
    swap(CRT.db)
    local Undo = CRT.TimelineUndo
    if Undo and a.undo then
        Undo.past, Undo.future = a.undo.past, a.undo.future
    end
    CRT.db = a.real
    fireAll() -- every page and cache reads the saved data again
    for _, e in ipairs(EVENTS) do
        events:UnregisterEvent(e)
    end
    if Tour.backdrop then
        Tour.backdrop:Hide()
    end
    local bar = Tour.bar
    if bar then
        bar.userHidden = false
        bar.peek:Hide()
        bar:Hide()
    end
    active = nil
    ending = false
    CRT:Print(combat and TEXT.endedCombat or TEXT.ended)
    return true
end

-- Export ------------------------------------------------------------------------------------------------------------

function Tour:Export()
    local win = self.exportWin
    if not win then
        win = UI.Window("CowfeeRaidToolsTourExport", { kind = "dialog", title = TEXT.exportTitle, width = EXPORT_W,
            height = EXPORT_H })
        local inset = UI.WINDOW_DEFAULTS and UI.WINDOW_DEFAULTS.inset or 8
        win.box = UI.CodeBox(win.content, "CowfeeRaidToolsTourExportScroll", EXPORT_W - 2 * inset)
        win.box:SetAllPoints(win.content)
        self.exportWin = win
    end
    if #log == 0 then
        CRT:Print(TEXT.exportEmpty)
    end
    win.box.edit:SetText(json(log))
    win:Show()
    win.box.edit:SetFocus()
    win.box.edit:HighlightText()
end

-- /crt dev tour ... (CRT_Core/Slash.lua's do-not-package block). False for any other command.
function Tour:Command(msg)
    local rest = msg:match("^dev%s+tour%s*(.-)%s*$")
    if not rest then
        return false
    end
    if rest == "" then
        CRT:Print(string.format(TEXT.usage, "<" .. self:Names() .. ">"))
    elseif rest == "off" then
        if not self:Stop() then
            CRT:Print(TEXT.notRunning)
        end
    elseif rest == "next" then
        self:Next()
    elseif rest == "back" then
        self:Back()
    elseif rest == "bar" then
        if active then
            showBar()
        else
            CRT:Print(TEXT.notRunning)
        end
    elseif rest == "export" then
        self:Export()
    else
        self:Start(rest)
    end
    return true
end
