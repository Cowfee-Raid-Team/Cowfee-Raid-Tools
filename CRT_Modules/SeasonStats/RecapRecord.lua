local ADDON, CRT = ...

-- Your season's recorder: the game's events into the store (SeasonStats/RecapData.lua). Only your own character, and
-- nothing is sent. Every value the game made secret is skipped.
--   Item level      GetAverageItemLevel() (its second value, the equipped average) a few seconds after entering the
--                   world, after your gear changes (the gear engine's Gear:OnChange, read at most every SCAN_DELAY
--                   seconds) and at logout; after combat when it changed in combat
--   New gear        the same reads hand your worn pieces (Gear:MineAll) to SeasonRecap:Scan
--   Raid kills      ENCOUNTER_END (encounterID, encounterName, difficultyID, groupSize, success) with success 1 in a raid
--   Teams           each kill and raid drop carries the team its pull started with (SeasonRecap.TeamAt, CRT.Team's
--                   snapshot); ENCOUNTER_START (encounterID, encounterName, difficultyID, groupSize) in a raid notes
--                   tonight's team (Team:TeamNow) as one raided with this week, so a night of wipes counts too. A drop
--                   from anything but a raid boss has no team (false)
--   Drops           ENCOUNTER_LOOT_RECEIVED (encounterID, itemID, itemLink, quantity, playerName, className) for you;
--                   SHOW_LOOT_TOAST (typeIdentifier, itemLink, ...) for an item within KEY_WINDOW seconds of a keystone
--                   finishing is its chest's; in an instance otherwise it only marks the item as a drop. A drop counts
--                   only when Loot History would keep it (its minimum quality, Loot:Settings().minQuality, epic by
--                   default), so luck compares like with like; any drop still marks where the item came from. The item
--                   is loaded first (Item:CreateFromItemLink, ContinueOnItemLoad), with its level from
--                   C_Item.GetDetailedItemLevelInfo(link)
--   Keystones       CHALLENGE_MODE_COMPLETED (no payload), then C_ChallengeMode.GetChallengeCompletionInfo().level
--                   (a practice run is left out); LFG_COMPLETION_REWARD (no payload) in a dungeon is a run too
--   Great Vault     C_WeeklyRewards.ClaimReward(claimID), hooked after it runs (Blizzard's vault calls it from its
--                   confirm dialog): the claimed activity's item rewards from C_WeeklyRewards.GetActivities()
--                   (each { claimID, rewards = { { type, id, quantity, itemDBID } } }, Enum.CachedRewardType.Item 1).
--                   No event is documented as the server's confirmation of a claim, so it counts at the call, and
--                   the whole hook runs in pcall so it can never break the vault
-- Read on warcraft.wiki.gg and in Blizzard's UI source (Blizzard_WeeklyRewards.lua), 2026-12-18.

local R = CRT.SeasonRecap
local Record = {}
R.Record = Record

Record.SCAN_DELAY = 2 -- seconds: a burst of gear changes is read once
Record.LOGIN_DELAY = 3 -- seconds after entering the world, so the gear is loaded
Record.KEY_WINDOW = 120 -- seconds after a keystone finishes that a loot toast is its chest's

local secret = R.Secret
local scanning, pending = false, false
local keyEnded, keyLevel -- GetTime() and level of the last keystone finished

local function readable(...)
    for i = 1, select("#", ...) do
        if secret((select(i, ...))) then
            return false
        end
    end
    return true
end

local function inCombat()
    return InCombatLockdown and InCombatLockdown() or false
end

local function instanceType()
    local ok, name, kind = pcall(GetInstanceInfo)
    if not ok or not readable(name, kind) then
        return nil
    end
    return kind, name
end

-- Your item level and pieces, read now (or after combat).
function Record.Read()
    if inCombat() then
        pending = true
        return false
    end
    pending = false
    local Gear = CRT.Gear
    if Gear and Gear.MineAll then
        local ok, pieces = pcall(Gear.MineAll, Gear)
        if ok then
            R:Scan(pieces)
        end
    end
    if GetAverageItemLevel then
        local ok, _, equipped = pcall(GetAverageItemLevel)
        if ok then
            R:SetIlvl(equipped)
        end
    end
    return true
end

-- A read SCAN_DELAY (or delay) seconds from now, once for a burst.
function Record.Schedule(delay)
    if scanning then
        return
    end
    if not (C_Timer and C_Timer.After) then
        Record.Read()
        return
    end
    scanning = true
    C_Timer.After(delay or Record.SCAN_DELAY, function()
        scanning = false
        Record.Read()
    end)
end

-- Whether a name from an event is you (it may carry your realm or none).
function Record.IsMe(name)
    if secret(name) or type(name) ~= "string" or name == "" then
        return false
    end
    local me = R.Me()
    if not me then
        return false
    end
    if name:find("-", 1, true) then
        return name == me
    end
    return me:match("^(.-)%-") == name
end

-- Loot History's minimum quality (epic by default).
local function minQuality()
    local Loot = CRT.Loot
    local ok, s = pcall(function()
        return Loot and Loot.Settings and Loot:Settings()
    end)
    return ok and type(s) == "table" and tonumber(s.minQuality) or 4
end

-- Calls fn(quality, ilvl) once an item from a link is loaded (at once when it can't be loaded: quality nil).
function Record.WithItem(link, fn)
    local function level()
        if not (C_Item and C_Item.GetDetailedItemLevelInfo) then
            return nil
        end
        local ok, v = pcall(C_Item.GetDetailedItemLevelInfo, link)
        return ok and not secret(v) and type(v) == "number" and v or nil
    end
    local ok, item = pcall(function()
        return Item and Item.CreateFromItemLink and Item:CreateFromItemLink(link)
    end)
    if not ok or type(item) ~= "table" or item:IsItemEmpty() then
        fn(nil, level())
        return
    end
    item:ContinueOnItemLoad(function()
        local okQ, q = pcall(item.GetItemQuality, item)
        fn(okQ and not secret(q) and type(q) == "number" and q or nil, level())
    end)
end

-- A drop for you: counted when Loot History would keep it, else only remembered as a drop.
local function drop(kind, enc, itemID, link, from)
    if secret(link) or type(link) ~= "string" then
        R:AddDrop(kind, enc, itemID, from, nil, false)
        return
    end
    Record.WithItem(link, function(quality, ilvl)
        R:AddDrop(kind, enc, itemID, from, ilvl, quality ~= nil and quality >= minQuality())
    end)
end

local function itemIDOf(link)
    if secret(link) or type(link) ~= "string" then
        return nil
    end
    return tonumber(link:match("item:(%d+)"))
end

-- The items of the vault activity a claim was made from.
function Record.VaultItems(claimID)
    local ids = {}
    if not (C_WeeklyRewards and C_WeeklyRewards.GetActivities) or secret(claimID) then
        return ids
    end
    local ok, activities = pcall(C_WeeklyRewards.GetActivities)
    if not ok or type(activities) ~= "table" then
        return ids
    end
    local ITEM = Enum and Enum.CachedRewardType and Enum.CachedRewardType.Item or 1
    for _, a in ipairs(activities) do
        if type(a) == "table" and a.claimID ~= nil and a.claimID == claimID then
            for _, reward in ipairs(type(a.rewards) == "table" and a.rewards or {}) do
                if reward.type == ITEM and type(reward.id) == "number" then
                    ids[#ids + 1] = reward.id
                end
            end
        end
    end
    return ids
end

-- The game's events (the harness calls this too).
function Record.OnEvent(event, ...)
    if event == "ADDON_LOADED" then
        if ... == ADDON then
            R:Migrate()
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        Record.Schedule(Record.LOGIN_DELAY)
    elseif event == "PLAYER_LOGOUT" then
        if GetAverageItemLevel then
            local ok, _, equipped = pcall(GetAverageItemLevel)
            if ok then
                R:SetIlvl(equipped)
            end
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if pending then
            Record.Schedule()
        end
    elseif event == "ENCOUNTER_START" then
        -- noted without a redraw: nothing shown changes in combat, and the next change (the kill) redraws
        if instanceType() == "raid" then
            R:MarkTeam(R.TeamNow())
        end
    elseif event == "ENCOUNTER_END" then
        local enc, _, diff, size, success = ...
        if readable(enc, diff, size, success) and success == 1 and instanceType() == "raid" then
            R:AddKill(enc, diff, size)
        end
    elseif event == "ENCOUNTER_LOOT_RECEIVED" then
        local enc, itemID, link, _, player = ...
        if not (readable(enc, itemID, player) and Record.IsMe(player)) then
            return
        end
        local kind, name = instanceType()
        if kind == "raid" then
            local boss = CRT.Loot and CRT.Loot.Boss and CRT.Loot:Boss(enc)
            drop("raid", enc, itemID, link, boss or name)
        elseif kind == "party" then
            drop("dungeon", enc, itemID, link, name)
        else
            R:Receive(itemID, "drop", nil, nil, false)
        end
    elseif event == "CHALLENGE_MODE_COMPLETED" then
        if not (C_ChallengeMode and C_ChallengeMode.GetChallengeCompletionInfo) then
            return
        end
        local ok, info = pcall(C_ChallengeMode.GetChallengeCompletionInfo)
        if not ok or type(info) ~= "table" or not readable(info.level, info.practiceRun) or info.practiceRun then
            return
        end
        if type(info.level) == "number" and info.level > 0 then
            keyEnded, keyLevel = GetTime(), info.level
            R:AddRun(info.level)
        end
    elseif event == "LFG_COMPLETION_REWARD" then
        if instanceType() == "party" then
            R:AddRun(nil)
        end
    elseif event == "SHOW_LOOT_TOAST" then
        local kind, link = ...
        if not readable(kind, link) or kind ~= "item" then
            return
        end
        local itemID = itemIDOf(link)
        if keyEnded and GetTime() - keyEnded <= Record.KEY_WINDOW then
            drop("dungeon", nil, itemID, link, keyLevel and ("+" .. keyLevel) or nil)
        elseif itemID and instanceType() ~= "none" then
            -- the same item's loot event, just before, keeps its boss and team (Receive's dedupe)
            R:Receive(itemID, "drop", nil, nil, false)
        end
    end
end

local events = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_LOGOUT", "PLAYER_REGEN_ENABLED", "ENCOUNTER_START", "ENCOUNTER_END",
    "ENCOUNTER_LOOT_RECEIVED", "CHALLENGE_MODE_COMPLETED", "LFG_COMPLETION_REWARD", "SHOW_LOOT_TOAST" }) do
    pcall(events.RegisterEvent, events, e)
end
events:SetScript("OnEvent", function(_, event, ...)
    Record.OnEvent(event, ...)
end)
Record.frame = events

if CRT.Gear and CRT.Gear.OnChange then
    CRT.Gear:OnChange(function()
        Record.Schedule()
    end)
end

-- the vault's claim, after Blizzard's own call has run
if hooksecurefunc and type(C_WeeklyRewards) == "table" and type(C_WeeklyRewards.ClaimReward) == "function" then
    pcall(hooksecurefunc, C_WeeklyRewards, "ClaimReward", function(claimID)
        local ok, err = pcall(function()
            R:AddVault(Record.VaultItems(claimID))
        end)
        if not ok and geterrorhandler then
            geterrorhandler()(err)
        end
    end)
end
