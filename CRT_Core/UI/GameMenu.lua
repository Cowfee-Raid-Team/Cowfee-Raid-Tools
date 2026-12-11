local ADDON, CRT = ...

-- The addon's button in the game's Escape menu (GameMenuFrame): "Cowfee Raid Tools", in a section of its own right under
-- Shop, or under Options when the game shows no Shop. A click closes the menu and opens the main window. General
-- Settings can hide it (CRTDB.gameMenu.hide); the change shows the next time the menu opens.
--
-- How the menu works (Gethe/wow-ui-source live, Blizzard_GameMenu/Shared/GameMenuFrame.lua and Blizzard_SharedXML/
-- Shared/Frame/MainMenuFrameTemplates.lua): every time it opens, InitButtons starts self.buttons afresh, releases its
-- pooled buttons and adds them again in order, each with the next whole layoutIndex and a topPadding of 20 on the
-- first button after a section break. The menu is a vertical layout frame (Blizzard_SharedXML/LayoutFrame.lua): it lays
-- out every shown child that has a layoutIndex and no ignoreInLayout, sorted by layoutIndex, with topPadding as the gap
-- above each.
--
-- So CRT never adds to the menu's own buttons (those are reused for Log Out and Exit Game, and must stay free of addon
-- code). It makes one button of its own, a child of the menu with the menu's button template, and after each
-- InitButtons gives it the layoutIndex half a step past Shop's, with a section gap above it. Blizzard's buttons keep
-- their own indexes and gaps untouched, and the button after CRT's keeps the section gap Blizzard gave it. The hook body
-- runs in a pcall, so a change on Blizzard's side can never break the Escape menu.
--
-- A second hook runs after each layout pass (the menu's Layout). Another addon may move the menu's buttons after the
-- layout, and the layout anchors every child to the menu itself, so CRT's button would stay behind. After the pass CRT
-- anchors its button to the top of the button after it, so it follows that button wherever it goes.

local UI = CRT.UI
local GameMenu = {}
CRT.GameMenu = GameMenu

local TEXT = CRT.Locale("UI.GameMenu", {
    brand = "Cowfee", -- shown in the theme's accent colour
    name = "Raid Tools",
})

local ICON = (CRT.MEDIA or ("Interface\\AddOns\\" .. ADDON .. "\\CRT_Media\\Media\\")) .. "Icon" -- the minimap button's file
local ICON_SIZE, ICON_GAP = 20, 6

local SECTION_GAP = 20 -- MainMenuFrameMixin:AddSection's gap
local STEP = 0.5 -- past Shop's index and before the next whole one, so no index is ever shared

local button
local hooked

local function settings()
    return CRT.db and CRT.db.gameMenu
end

function GameMenu:IsHidden()
    local s = settings()
    return s ~= nil and s.hide == true
end

function GameMenu:SetHidden(hide)
    settings().hide = hide and true or false
end

-- Closes the game menu the way its own buttons do, then opens the main window (UI:Show: opens it, or restores it when
-- minimized; never closes it as /crt would). In combat the game's HideUIPanel refuses addon code: it shows the
-- blocked-action message and returns without hiding (UIParentPanelManager.lua, CheckProtectedFunctionsAllowed). So in
-- combat the menu is hidden directly; the panel manager repairs its state the next time a panel shows
-- (FramePositionDelegate:RepairUIPanelState).
local function open()
    local menu = _G.GameMenuFrame
    if PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION then
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION)
    end
    if menu then
        local combat = InCombatLockdown and InCombatLockdown()
        if combat or not (HideUIPanel and pcall(HideUIPanel, menu)) then
            menu:Hide()
        end
    end
    UI:Show()
end

-- The menu's button CRT goes under: Shop, else Options, else the first one; only buttons with a number layoutIndex.
local function anchorOf(menu)
    local list = menu.buttons
    if type(list) ~= "table" then
        return nil
    end
    local options, first
    for _, b in ipairs(list) do
        if type(b) == "table" and type(b.layoutIndex) == "number" then
            local text = b:GetText()
            if BLIZZARD_STORE and text == BLIZZARD_STORE then
                return b
            end
            if not options and GAMEMENU_OPTIONS and text == GAMEMENU_OPTIONS then
                options = b
            end
            first = first or b
        end
    end
    return options or first
end

local function make(menu)
    button = CreateFrame("Button", nil, menu, menu.buttonTemplate or "GameMenuFrameButtonTemplate")
    -- the icon sits left of the label; the label is shifted right by half of icon + gap, so the pair stays centred
    -- SetText first: a button can make its font string only on its first SetText; with none, no icon (plain label)
    button:SetText(TEXT.name)
    local label = button:GetFontString()
    if label then
        local icon = button:CreateTexture(nil, "ARTWORK")
        icon:SetTexture(ICON)
        icon:SetSize(ICON_SIZE, ICON_SIZE)
        icon:SetPoint("RIGHT", label, "LEFT", -ICON_GAP, 0)
        label:ClearAllPoints()
        label:SetPoint("CENTER", button, "CENTER", (ICON_SIZE + ICON_GAP) / 2, 0)
    end
    button:SetScript("OnClick", open)
    button:Hide()
end

-- After each InitButtons: CRT's button out of the layout first, then back in under its anchor unless hidden.
local function place(menu)
    if button then
        button:Hide()
        button.layoutIndex = nil
    end
    if GameMenu:IsHidden() then
        return
    end
    local anchor = anchorOf(menu)
    if not anchor then
        return
    end
    if not button then
        make(menu)
    end
    button:SetText(UI.ColorText(TEXT.brand, "accent") .. " " .. TEXT.name) -- each open, so a theme switch shows
    button.layoutIndex = anchor.layoutIndex + STEP
    button.topPadding = SECTION_GAP
    -- no MarkDirty: every button InitButtons added already marked the menu, and OnShow lays it out right after
    -- InitButtons; calling it from here would write the menu's dirty flag and OnUpdate from addon code
    button:Show()
end

-- After each layout pass: CRT's button anchors to the top of the next button in layout order (the menu's button with the
-- smallest number layoutIndex above CRT's), so it moves with that button wherever anything later puts it. With no
-- button after it, the layout's own anchor stays. The button stays in the layout, so the menu's height counts it.
local function follow(menu)
    if not button or GameMenu:IsHidden() or not button:IsShown() or type(button.layoutIndex) ~= "number" then
        return
    end
    local list = menu.buttons
    if type(list) ~= "table" then
        return
    end
    local nextButton
    for _, b in ipairs(list) do
        local index = type(b) == "table" and b.layoutIndex
        if type(index) == "number" and index > button.layoutIndex
            and (not nextButton or index < nextButton.layoutIndex) then
            nextButton = b
        end
    end
    if nextButton then
        button:ClearAllPoints()
        button:SetPoint("BOTTOM", nextButton, "TOP", 0, nextButton.topPadding or 0)
    end
end

-- Hooks the menu's InitButtons once. Returns true when hooked; a client without the menu or its InitButtons is skipped.
function GameMenu:Install()
    if hooked then
        return true
    end
    local menu = _G.GameMenuFrame
    if type(menu) ~= "table" or type(menu.InitButtons) ~= "function" or not hooksecurefunc then
        return false
    end
    hooksecurefunc(menu, "InitButtons", function(self)
        local ok, err = pcall(place, self)
        if not ok then
            GameMenu.lastError = err -- kept for /dump; the menu builds as Blizzard made it
            if button then
                button:Hide()
                button.layoutIndex = nil
            end
        end
    end)
    -- After each layout pass: another addon may move the menu's buttons after the layout, so CRT anchors to the
    -- button after it and follows wherever that button goes. Skipped on a client whose menu has no Layout.
    if type(menu.Layout) == "function" then
        hooksecurefunc(menu, "Layout", function(self)
            local ok, err = pcall(follow, self)
            if not ok then
                GameMenu.lastError = err
            end
        end)
    end
    hooked = true
    return true
end

-- The game's own menu loads before addons, so this hooks at once; PLAYER_LOGIN tries again in case it came later.
GameMenu:Install()
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function()
    GameMenu:Install()
end)
