local ADDON, CRT = ...

-- Ready check reminders for players (#1332): on a ready check, your own ready check lines (the raid note's
-- "tag:..;assign:..;" lines, Notes/Parse.lua's ReadyLine and ReadyFor) show big in the middle of the screen, like a
-- raid warning: a small muted title, then each line, the part before its first colon in the theme's heading colour and
-- the rest in the text colour. No background; an outline and a shadow keep it readable.
--   Which note   the active note (Notes:Active), the one the raid note window shows, read the same way as the
--                leader's view of who has reminders, so their counts agree. No active note: nothing.
--   When         on READY_CHECK (anyone's) with CRTDB.readycheck.jobs.call on and lines for you, never in combat. It
--                stays its seconds (jobs.seconds), even after you click Ready; a pull timer (START_PLAYER_COUNTDOWN) or
--                a right-click on it fades it out early, combat starting (PLAYER_REGEN_DISABLED) hides it at once. A
--                second ready check starts it again. Left clicks and drags pass through it to the world.
--   Markup       raid markers and colour codes as every note display draws them (CRT.MarkerText, CRT_Core/MarkerText.lua;
--                colour codes are the game's own); {spell:ID} as the spell's icon (Notes:SpellInfo).
--   Place        the shared helper's (UI/Placement.lua), saved in CRTDB.readycheck.jobs.point; jobs.size scales it. Held
--                by its bottom, above the game's ready check dialog, so more lines grow it upward. At most MAX_SCREEN of
--                the screen's width: a longer line wraps.
--   Preview      "readyjobs": your lines for the current note (else a sample line), unlocked to drag, until stopped.
--   Jobs:Test()  /crt check reminders: the same lines now, locked and timed.

local UI = CRT.UI

local Jobs = {}
CRT.ReadyJobs = Jobs

local TEXT = CRT.Locale("ReadyCheck.Jobs", {
    title = "Ready check: your jobs",
    place = "Ready check reminders",
    drag = "%s: drag to move",
    sample = "Pick up egg: Melee edge",
    combat = "Ready check reminders can't show in combat.",
})
Jobs.TEXT = TEXT

local PREVIEW_KEY = "readyjobs"
local LINE_SIZE = 26 -- the lines' font size, before Size
local TITLE_SIZE = 13 -- the title's
local LINE_GAP = 4 -- between lines
local TITLE_GAP = 6 -- under the title
local MIN_WIDTH = 200 -- the least width, so the drag box always fits
local FADE_IN = 0.25 -- seconds
local FADE_OUT = 0.4 -- seconds
-- centred, its bottom above the game's ready check dialog (ReadyCheckFrame: CENTER, y -10, 112 high, so its top is at +46)
-- (an offset is in its own scale: 80 clears that top at Size 0.6 too)
local DEFAULT_POSITION = { point = "BOTTOM", relativePoint = "CENTER", x = 0, y = 80 }
local MAX_SCREEN = 0.7 -- the most of the screen's width it takes, at any Size
local FALLBACK_FONT = "Fonts\\FRIZQT__.TTF"

local frame, handle
local title
local lineStrings = {}
local shownLines -- the raw texts shown, drawn again on a theme switch
local mode -- nil, "call" (timed) or "preview" (until stopped)
local previewOn = false
local elapsed, fading = 0, false
local passThroughSet = false -- the pass-through buttons are set (out of combat only)

local function settings()
    return CRT.db.readycheck.jobs
end

local function inCombat()
    return InCombatLockdown and InCombatLockdown() and true or false
end

-- Which note, and your lines ------------------------------------------------------------------------------------------

-- The id of the note a ready check reads (see the top of this file), or nil.
function Jobs.NoteId()
    local Notes = CRT.Notes
    if not Notes then
        return nil
    end
    return (Notes:Active())
end

-- Your ready check lines' texts in that note, in note order (Parser.ReadyFor); {} when none.
function Jobs.Lines()
    local id = Jobs.NoteId()
    local note = id and CRT.Notes:Parsed(id)
    local Parser = CRT.NoteParser
    if not (note and Parser and Parser.ReadyFor) then
        return {}
    end
    return Parser.ReadyFor(note)
end

-- Markup --------------------------------------------------------------------------------------------------------------

-- A line split at its first colon outside braces ({spell:ID}) and links (|H...|h): the heading part with its colon, and
-- the rest. No colon, or nothing but spaces before it: nil and the whole line.
function Jobs.Split(text)
    local i, depth, n = 1, 0, #text
    while i <= n do
        local c = text:sub(i, i)
        if c == "|" and text:sub(i + 1, i + 1) == "H" then
            local close = text:find("|h", i + 2, true)
            i = close and close + 1 or n -- a link's own colons never split it
        elseif c == "{" then
            depth = depth + 1
        elseif c == "}" then
            depth = math.max(0, depth - 1)
        elseif c == ":" and depth == 0 then
            if text:sub(1, i - 1):find("%S") then
                return text:sub(1, i), text:sub(i + 1)
            end
            return nil, text
        end
        i = i + 1
    end
    return nil, text
end

-- {spell:ID} as the spell's icon, as tall as the text; a spell the game hasn't named stays as written.
local function spellIcons(s)
    return (s:gsub("{[Ss][Pp][Ee][Ll][Ll]:(%d+)}", function(id)
        local info = CRT.Notes and CRT.Notes:SpellInfo(tonumber(id))
        if info and info.icon then
            return "|T" .. tostring(info.icon) .. ":0|t"
        end
        return nil
    end))
end

local function draw(s)
    return CRT.MarkerText(spellIcons(s))
end

-- A line as it shows: the heading part in the heading colour, the rest as the line's own colour (the text colour).
function Jobs.Markup(text)
    local head, rest = Jobs.Split(text)
    if head then
        return UI.HeadingText(draw(head)) .. draw(rest)
    end
    return draw(text)
end

-- The display ---------------------------------------------------------------------------------------------------------

local build

local function fontFace()
    local large = _G.CRTFontLarge
    local face = large and large.GetFont and (large:GetFont()) or nil
    return face or STANDARD_TEXT_FONT or FALLBACK_FONT
end

-- Its place, drag, nudge, reset and anchor are the shared helper's (UI/Placement.lua). Its place is saved as
-- readycheck.jobs.point, read and written here as the helper's store().position.
local placeStore = setmetatable({}, {
    __index = function(_, k)
        if k == "position" then
            return settings().point
        end
    end,
    __newindex = function(_, k, v)
        if k == "position" then
            settings().point = v
        end
    end,
})

local placement = UI.Placement.Define("readyjobs", {
    title = TEXT.place,
    store = function()
        return placeStore
    end,
    default = DEFAULT_POSITION,
    point = "BOTTOM", -- held by its bottom, so more lines grow it upward, away from the ready check dialog
    build = function()
        build()
    end,
    settings = function()
        if CRT.ReadyCheckPage then
            CRT.ReadyCheckPage.Open("auto")
        end
    end,
})

local function lineString(i)
    local fs = lineStrings[i]
    if not fs then
        fs = frame:CreateFontString(nil, "OVERLAY")
        fs:SetJustifyH("CENTER")
        fs:SetWordWrap(true)
        fs:SetShadowOffset(2, -2)
        fs:SetShadowColor(0, 0, 0, 1)
        lineStrings[i] = fs
    end
    return fs
end

-- The widest it may be, in its own scale: MAX_SCREEN of the screen's width at any Size.
local function maxWidth()
    local screen = UIParent and UIParent:GetWidth() or 0
    if not (type(screen) == "number" and screen > 0) then
        screen = 1024
    end
    return math.floor(screen * MAX_SCREEN / (settings().size or 1))
end

-- A font string's text as wide as it reads unwrapped.
local function naturalWidth(fs)
    return fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth() or 0
end

-- Draws the lines and sizes the frame round them: the title on top, each line centred under it, a line wider than
-- maxWidth wrapped.
local function render()
    local face, cap = fontFace(), maxWidth()
    local width = 0
    local strings = { title }
    title:SetFont(face, TITLE_SIZE, "OUTLINE")
    title:SetTextColor(UI.Color("muted"))
    title:SetText(TEXT.title)
    for i, text in ipairs(shownLines or {}) do
        local fs = lineString(i)
        fs:SetFont(face, LINE_SIZE, "OUTLINE")
        fs:SetTextColor(UI.Color("text"))
        fs:SetText(Jobs.Markup(text))
        fs:Show()
        strings[#strings + 1] = fs
    end
    for i = #(shownLines or {}) + 1, #lineStrings do
        lineStrings[i]:Hide()
    end
    for _, fs in ipairs(strings) do
        width = math.max(width, naturalWidth(fs))
    end
    width = math.min(cap, math.max(MIN_WIDTH, math.ceil(width) + 8))
    local y = 0
    for i, fs in ipairs(strings) do
        fs:SetWidth(width)
        fs:ClearAllPoints()
        fs:SetPoint("TOP", frame, "TOP", 0, -y)
        y = y + (fs:GetStringHeight() or 0) + (i == 1 and TITLE_GAP or LINE_GAP)
    end
    frame:SetSize(width, math.ceil(y))
end

local function finish()
    mode, fading = nil, false
    UI.CancelFade(frame)
    frame:Hide()
end

-- Hides it: fade true fades it out (FADE_OUT), else at once.
function Jobs:Hide(fade)
    if not frame or not frame:IsShown() then
        mode, fading = nil, false
        return
    end
    if fade then
        if fading then
            return
        end
        fading = true
        UI.FadeOut(frame, FADE_OUT, finish)
    else
        finish()
    end
end

-- Shows these raw lines: how "call" (timed, locked) or "preview" (until stopped, unlocked).
-- Every mouse button but the right one passes through it to the world (ScriptRegion:SetPassThroughButtons). The game
-- refuses that in combat, so it waits for the first time it is built or shown out of combat.
local function setPassThrough()
    if passThroughSet or inCombat() or not frame.SetPassThroughButtons then
        return
    end
    passThroughSet = pcall(frame.SetPassThroughButtons, frame, "LeftButton", "MiddleButton", "Button4", "Button5")
end

local function showLines(lines, how)
    build()
    setPassThrough()
    shownLines, mode = lines, how
    UI.CancelFade(frame)
    fading, elapsed = false, 0
    frame:SetScale(settings().size or 1)
    render()
    placement:Apply()
    handle:SetShown(how == "preview")
    frame:SetAlpha(how == "preview" and 1 or 0)
    frame:Show()
end

-- Your lines, or the sample line when you have none (the preview and /crt check reminders).
local function linesOrSample()
    local lines = Jobs.Lines()
    if #lines == 0 then
        lines = { TEXT.sample }
    end
    return lines
end

-- /crt check reminders: the call now, locked and timed; never in combat.
function Jobs:Test()
    if inCombat() then
        CRT:Print(TEXT.combat)
        return
    end
    showLines(linesOrSample(), "call")
end

-- Size or Seconds changed (the Settings tab): a shown call takes the new size at once.
function Jobs:Apply()
    if frame and frame:IsShown() then
        frame:SetScale(settings().size or 1)
        render() -- the widest it may be follows the size
        placement:Apply()
    end
end

local function onUpdate(_, dt)
    if mode ~= "call" or fading then
        return
    end
    elapsed = elapsed + dt
    frame:SetAlpha(math.min(1, elapsed / FADE_IN))
    if elapsed >= (settings().seconds or 8) then
        Jobs:Hide(true)
    end
end

function build()
    if frame then
        return
    end
    frame = CreateFrame("Frame", "CowfeeRaidToolsReadyJobs", UIParent)
    frame:SetSize(MIN_WIDTH, TITLE_SIZE)
    UI:RegisterLayer("alert", frame)
    frame:SetClampedToScreen(true)
    -- a right-click on it fades it out (not while it is being placed); every other button passes through to the world
    -- (setPassThrough), and it takes no hovering
    frame:EnableMouse(true)
    frame:SetMouseMotionEnabled(false)
    setPassThrough()
    frame:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" and mode == "call" then
            Jobs:Hide(true)
        end
    end)
    frame:SetScript("OnUpdate", onUpdate)

    title = frame:CreateFontString(nil, "OVERLAY")
    title:SetPoint("TOP")
    title:SetJustifyH("CENTER")
    title:SetWordWrap(true)
    title:SetShadowOffset(1, -1)
    frame.title, frame.lineStrings = title, lineStrings

    handle = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    handle:SetHeight(20)
    handle:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    UI:RegisterThemed(handle, { bg = { 0.3, 0.25, 0.05, 0.9 }, border = { 0.78, 0.63, 0.31 } })
    local text = handle:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
    text:SetPoint("LEFT", 6, 0)
    text:SetText(format(TEXT.drag, TEXT.place))
    local reset = UI.ResetButton(handle, function()
        placement:Reset()
    end)
    reset:SetPoint("RIGHT", -2, 0)
    UI.Placement.FitHandle(handle, frame, text)
    handle:Hide()
    frame:Hide()
    placement:Attach(frame, handle, { reset = reset })
end

UI:RegisterPreview(PREVIEW_KEY, function(on)
    build()
    previewOn = on and true or false
    if previewOn then
        showLines(linesOrSample(), "preview")
    else
        handle:Hide()
        if mode == "preview" then
            Jobs:Hide()
        end
    end
end)

-- A theme switch draws a shown call again in the new colours, a font change in the new font.
local function redraw()
    if frame and frame:IsShown() and shownLines then
        render()
    end
end
UI:OnTheme(redraw)
if UI.OnFonts then
    UI:OnFonts(redraw)
end

-- Events --------------------------------------------------------------------------------------------------------------

function Jobs.HandleEvent(event)
    if event == "READY_CHECK" then
        local s = settings()
        if not s.call or inCombat() or previewOn then
            return
        end
        local lines = Jobs.Lines()
        if #lines > 0 then
            showLines(lines, "call")
        end
    elseif event == "START_PLAYER_COUNTDOWN" then
        if mode == "call" then
            Jobs:Hide(true)
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        if mode == "call" then
            Jobs:Hide()
        end
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("READY_CHECK")
events:RegisterEvent("START_PLAYER_COUNTDOWN")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:SetScript("OnEvent", function(_, event)
    if CRT.db then
        Jobs.HandleEvent(event)
    end
end)
