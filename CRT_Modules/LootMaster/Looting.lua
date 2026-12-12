local ADDON, CRT = ...

-- CRT Looting on and off. Design: decisions/2026-10-18 Cowfee Raid Tools Loot Master.md ("Turning it on",
-- "Safety") in the vault. When the raid leader with CRT enters a raid instance, CRT asks "Use CRT Looting
-- in this instance?" (LootMaster/LootingPrompt.lua, through LM.AskLooting). Yes turns it on for everyone in
-- the raid with CRT, No leaves it off; the leader can turn it off and on again from the Tonight tab.
-- Raiders can't change it. A party group counts only with "Enable in party" (Settings), on both sides; a
-- finder group never does.
--
-- The leader's Yes is saved per character (CRTDBChar.lootmaster.looting: on, the instance, at, when it
-- was last confirmed: on Yes and each heartbeat in that instance, and resetAt, LM.ResetAt), so it stays on
-- through a /reload, a disconnect or a log out for the raid night (LM.Fresh) until it is turned off or a
-- safety off happens. A loading screen brings it back on, with no prompt, an O and a heartbeat, when you
-- still lead and are in that instance, or in the open world within LM.LOOTING_AWAY of at (a wipe's run
-- back, the time away counted from at). A login in the open world after that is off (raiders are told,
-- "reload") but keeps it: entering that instance again tonight turns it back on. Any other instance, a
-- stale one or not leading clears it. When only the lead can't be told yet (a fresh login), the first
-- group event within LM.RESUME_WAIT seconds decides. The prompt's answer is saved too
-- (CRTDBChar.lootmaster.lootingAsked), so a /reload or login in that instance doesn't ask again tonight.
-- The question and its answer go by one key, the instance key read at the time: a flex raid's difficulty
-- can settle after the loading screen, and a key that changed since is handled as a zone change.
-- Raiders save nothing: after their own /reload their CRT asks what's running (LootMaster/Resync.lua) and
-- the leader answers with a heartbeat.
-- A wipe keeps it on: the leader may be in the open world (dead, released, running back) for up to
-- LM.LOOTING_AWAY seconds, and isn't asked again on the way back in. It turns off (and the saved state is
-- cleared) when the leader stays out longer, enters any other instance (a dungeon, delve, scenario,
-- battleground, arena, house or another raid), leaves the group, loses the lead, or turns it off. Only
-- IsInInstance's "none" is the open world.
--
-- Messages, on LM.PREFIX like the rest of Loot Master (an older CRT drops a kind it doesn't know):
--   O|<version>|<instance>|<filter>              on: the leader said Yes for this instance
--   F|<version>|<why>                            off: no (said No), off (turned off), instance (entered
--                                                another instance), away (out too long), lead (can't
--                                                lead it any more), party (Enable in party turned off),
--                                                reload (the leader's login or /reload, when its
--                                                saved Yes doesn't bring it back on)
--   H|<version>|<instance>|<instance>|<seconds>|<filter>  the heartbeat, every HEARTBEAT_SECONDS while
--                                                on: the instance it said Yes for, where the leader is now
--                                                (that instance, or "world" for the open world), and the
--                                                seconds it has been out
-- <filter> is the leader's loot filter as five fields (LM.FilterFields, since 0.31.0): a raider's CRT
-- passes only items in it (LootMaster/Rolls.lua), and none when it is missing or can't be read.
-- An instance is "<instanceID>-<difficultyID>" (GetInstanceInfo). A raider takes these only from its
-- current raid leader, and forgets the leader's word when the lead moves or the leader goes offline.
-- Combat never stops a heartbeat; only the game's chat lockdown (a boss encounter) holds one, and a fresh
-- one goes out when the encounter ends (tried every BEAT_RETRY seconds while the lockdown lasts, for up
-- to BEAT_RETRIES tries) and when combat ends. A click that needs a message during the lockdown shows red error
-- text and does nothing.
--
-- Nothing here passes a roll: LM:LootingState() collects the facts the auto-pass gate
-- (LootMaster/AutoPass.lua) needs, and the state line says what the gate would say. The game's roll
-- events are handled in LootMaster/Rolls.lua.

local LM = CRT.LootMaster
local AutoPass = LM.AutoPass
local Wire = LM.Wire

LM.HEARTBEAT_SECONDS = 30
LM.LOOTING_TICK = 5 -- seconds between a raider's checks for a quiet or offline leader
LM.QUIET_GRACE = 10 -- seconds after an encounter before a quiet leader is reported in chat
LM.BEAT_RETRY = 2 -- seconds between tries of the heartbeat after an encounter, while chat is still locked
LM.BEAT_RETRIES = 10
LM.RESUME_WAIT = 5 -- seconds a fresh login waits for the group before a saved Yes is given up
LM.SETTLE_SECONDS = 5 -- seconds after an "instance" off in which the key settling back to the Yes'd one turns it on again

local TEXT = CRT.Locale("LootMaster.Looting", {
    line = "CRT Looting: %s",
    raiderOn = "on (leader %s)",
    leaderOn = "on for everyone in the raid with CRT",
    off = "off",
    offWhy = "off: %s",
    saidNo = "you said No",
    turnedOn = "CRT Looting: on for everyone in the raid with CRT.",
    stillOn = "CRT Looting: still on for everyone in the raid with CRT.",
    turnedOff = "CRT Looting: off for everyone.",
    instance = "CRT Looting: off, you entered another instance.",
    away = "CRT Looting: off, you were out of the instance for over 10 minutes.",
    lead = "CRT Looting: off: %s.",
    cant = "CRT Looting: can't turn it on: %s.",
    notLead = "you are not the raid leader",
})

-- Why the leader turned it off, as a raider reads it (F's <why>); anything else is just off.
local OFF_WHY = {
    no = "the raid leader said No",
    off = AutoPass.WHY.off,
    instance = "the raid leader entered another instance",
    away = "the raid leader was out of the instance for over 10 minutes",
    lead = "the raid leader changed",
    party = "Enable in party was turned off",
    reload = "the raid leader reloaded",
}
-- Why a raider forgot the leader's word.
local FORGOT = { lead = OFF_WHY.lead, offline = AutoPass.WHY.offline }

local own = { on = false } -- the leader's choice: on, instance (said Yes for), why (when off), awaySince
local heard -- a raider's last word from the leader: { from, on, version, yes, here, world, away, at, why }
local forgot -- why heard was dropped (FORGOT's keys), until the leader's next word
-- rolls passed (a raider) or rolled (the leader: { type, confirmed }) in the raid instance passedIn
local passed, rolled, passedIn = {}, {}, nil
local lastKey = false -- the raid instance key last seen (false: no loading screen yet since loading)
local lastPlace = false -- where you were last seen: a raid instance's key, "world" or "elsewhere"
local askedFor -- the raid instance the leader was last asked about
local answered = {} -- [key] = { at, resetAt }: the raid instances the leader answered this raid night (LM.Fresh),
                    -- cleared when someone else leads
local offFor -- { instance, at = GetTime() }: the Yes an "instance" off just ended, until an answer or SETTLE_SECONDS
local inEncounter, endedAt = false, nil
local beatTicker, watchTicker
local lastOk -- what a raider's chat line last said: true on, false off

local function secret(v)
    return issecretvalue and issecretvalue(v) or false
end

-- Your raid instance as "<instanceID>-<difficultyID>", or nil outside a raid instance.
function LM.InstanceKey()
    local inside, kind = IsInInstance()
    if secret(inside) or secret(kind) or not inside or kind ~= "raid" then
        return nil
    end
    local _, _, difficulty, _, _, _, _, id = GetInstanceInfo()
    if secret(id) or secret(difficulty) or type(id) ~= "number" or type(difficulty) ~= "number" then
        return nil
    end
    return string.format("%d-%d", id, difficulty)
end

-- Whether you are in the open world: IsInInstance's "none". Anything else (or unreadable) is an instance.
local function openWorld()
    local inside, kind = IsInInstance()
    if secret(inside) or secret(kind) then
        return false
    end
    return not inside and kind == "none"
end

-- Where you are: your raid instance's key, "world" for the open world, or "elsewhere" (any other instance).
local function place()
    return LM.InstanceKey() or (openWorld() and "world" or "elsewhere")
end

-- The fields with your loot filter's five after them (O and H).
local function withFilter(fields)
    for _, v in ipairs(LM.FilterFields(LM:Filter())) do
        fields[#fields + 1] = v
    end
    return fields
end

local function isLeader()
    return IsInGroup() and UnitIsGroupLeader("player") and true or false
end

local function enableInParty()
    local set = LM:Settings()
    return type(set) == "table" and set.enableInParty == true
end

-- Whether you may lead CRT Looting wherever you are: the leader of your own raid (or party, with Enable
-- in party), not a finder group. Returns true, or false and the words why not.
local function canLead()
    if not IsInGroup() then
        return false, AutoPass.WHY.nogroup
    end
    if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then
        return false, AutoPass.WHY.finder
    end
    if not UnitIsGroupLeader("player") then
        return false, TEXT.notLead
    end
    if not IsInRaid() and not enableInParty() then
        return false, AutoPass.WHY.party
    end
    return true
end

-- Whether you can turn CRT Looting on now: you may lead it, and you are in a raid instance.
function LM:CanRunLooting()
    local ok, why = canLead()
    if not ok then
        return false, why
    end
    if not LM.InstanceKey() then
        return false, AutoPass.WHY.notraid
    end
    return true
end

function LM:LootingOn()
    return own.on == true
end

-- Leader -----------------------------------------------------------------------------------------------

-- The leader's saved Yes, per character (CRTDBChar.lootmaster.looting: { on, instance, at }), or nil.
local function saved()
    local s = CRTDBChar and type(CRTDBChar.lootmaster) == "table" and CRTDBChar.lootmaster.looting
    return type(s) == "table" and s or nil
end

-- Saves the leader's on state (own) now, at = time() as its last confirm (and resetAt, LM.ResetAt), or
-- clears it when off.
local function save()
    if own.on then
        CRTDBChar = CRTDBChar or {}
        CRTDBChar.lootmaster = CRTDBChar.lootmaster or {}
        CRTDBChar.lootmaster.looting = { on = true, instance = own.instance, at = time(), resetAt = LM.ResetAt() }
    elseif saved() then
        CRTDBChar.lootmaster.looting = nil
    end
end

-- The raid instance the leader answered for (CRTDBChar.lootmaster.lootingAsked: { instance, at, resetAt }),
-- so a /reload or login there doesn't ask again this raid night. Saved on a click (LM:ChooseLooting) and
-- when a saved Yes comes back; cleared once it is stale or someone else leads.
local function savedAsked()
    local a = CRTDBChar and type(CRTDBChar.lootmaster) == "table" and CRTDBChar.lootmaster.lootingAsked
    if type(a) ~= "table" then
        return nil
    end
    if not LM.Fresh(a.at, a.resetAt) or type(a.instance) ~= "string" then
        CRTDBChar.lootmaster.lootingAsked = nil
        return nil
    end
    return a.instance
end

-- Whether the leader answered for this key this raid night, in this session.
local function wasAnswered(key)
    local a = answered[key]
    if a and not LM.Fresh(a.at, a.resetAt) then
        answered[key], a = nil, nil
    end
    return a ~= nil
end

local function saveAsked(key)
    if key then
        answered[key] = { at = time(), resetAt = LM.ResetAt() }
        offFor = nil -- answered since: a settling key no longer turns an ended Yes back on
    end
    CRTDBChar = CRTDBChar or {}
    CRTDBChar.lootmaster = CRTDBChar.lootmaster or {}
    CRTDBChar.lootmaster.lootingAsked = key and { instance = key, at = time(), resetAt = LM.ResetAt() } or nil
end

local function stopBeat()
    if beatTicker then
        beatTicker:Cancel()
        beatTicker = nil
    end
end

local beat -- set below

-- Turns CRT Looting on or off for everyone (the leader only, in a raid instance, to turn it on). why
-- (when off): one of F's reasons (words: what you lost, for "lead"). Returns whether it changed anything.
-- Called by CRT itself; a click goes through LM:ChooseLooting.
function LM:SetLooting(on, why, words)
    if on then
        local ok, whyNot = self:CanRunLooting()
        if not ok then
            CRT:Print(string.format(TEXT.cant, whyNot))
            return false
        end
        own.on, own.instance, own.why, own.awaySince = true, LM.InstanceKey(), nil, nil
        save()
        LM.SendText(Wire.Encode("O", withFilter({ LM.VERSION, own.instance })))
        if not beatTicker then
            beatTicker = C_Timer.NewTicker(LM.HEARTBEAT_SECONDS, beat)
        end
        CRT:Print(TEXT.turnedOn)
    else
        why = why or "off"
        if why == "instance" and own.on and own.instance then
            -- the Yes'd key's answer is forgotten, so coming back to it asks again instead of leaving it off;
            -- within SETTLE_SECONDS a key settling back to it turns it on again (zoned)
            local ended = own.instance
            answered[ended] = nil
            if savedAsked() == ended then
                saveAsked(nil)
            end
            offFor = { instance = ended, at = GetTime() }
        end
        own.on, own.instance, own.why, own.awaySince = false, nil, why, nil
        save()
        stopBeat()
        LM.SendText(Wire.Encode("F", { LM.VERSION, why }))
        local line = TEXT.turnedOff
        if why == "instance" then
            line = TEXT.instance
        elseif why == "away" then
            line = TEXT.away
        elseif why == "lead" then
            line = TEXT.lead:format(words or TEXT.notLead)
        end
        CRT:Print(line)
    end
    LM:Fire("looting")
    return true
end

-- A click on Yes, No, Turn on or Turn off for everyone: during the chat lockdown of a boss encounter the
-- message can't go, so it shows red error text and does nothing (returns false, "locked").
function LM:ChooseLooting(on, why)
    if LM.ChatLocked() then
        LM.ShowError(LM.LOCKDOWN_ERROR)
        return false, "locked"
    end
    local key = LM.InstanceKey()
    if key and isLeader() then
        askedFor = key
        saveAsked(key) -- answered here: not asked again this raid night, after a /reload or login too
    end
    return self:SetLooting(on, why)
end

-- The new raid group popup's Use Loot Master? (CRT_Core/UI/TeamPopup.lua), answered by the leader. In a raid
-- instance it is answered there and then: Yes turns CRT Looting on (LM:ChooseLooting), No leaves it off and the
-- instance's question isn't asked. Elsewhere the answer is kept for this raid group (CRTDBChar.lootmaster.lootingPlan:
-- { on, group = CRT.Team:GroupKey(), at, resetAt }) and taken, once, instead of the question when you next enter
-- a raid instance while leading this group tonight (LM.Fresh). A Yes inside during a boss encounter's chat lockdown
-- is kept the same way, and used once the lockdown ends (ENCOUNTER_END, combat's end, a loading screen). Nothing
-- else about loot changes.
function LM:PlanLooting(on)
    on = on and true or false
    local key = LM.InstanceKey()
    if key and isLeader() then
        if not on then
            askedFor = key
            saveAsked(key)
            return true
        end
        if not LM.ChatLocked() then
            return self:ChooseLooting(true)
        end
    end
    CRTDBChar = CRTDBChar or {}
    CRTDBChar.lootmaster = CRTDBChar.lootmaster or {}
    local Team = CRT.Team
    CRTDBChar.lootmaster.lootingPlan = { on = on, group = Team and Team.GroupKey and Team:GroupKey() or nil, at = time(), resetAt = LM.ResetAt() }
    return true
end

-- The kept answer, taken once: true (Yes) or false (No), or nil when there is none for this raid group tonight.
local function takePlan()
    local lm = CRTDBChar and type(CRTDBChar.lootmaster) == "table" and CRTDBChar.lootmaster
    local plan = lm and lm.lootingPlan
    if type(plan) ~= "table" then
        return nil
    end
    lm.lootingPlan = nil
    local Team = CRT.Team
    local group = Team and Team.GroupKey and Team:GroupKey() or nil
    if not LM.Fresh(plan.at, plan.resetAt) or plan.group == nil or plan.group ~= group then
        return nil
    end
    return plan.on == true
end
LM.TakeLootingPlan = takePlan

-- Uses a kept answer now, if there is one and you can lead CRT Looting here: in a raid instance, off, out of the
-- chat lockdown. Returns true when one was used (or dropped as stale).
local function applyPlan()
    local lm = CRTDBChar and type(CRTDBChar.lootmaster) == "table" and CRTDBChar.lootmaster
    if not (lm and type(lm.lootingPlan) == "table") or own.on or LM.ChatLocked() then
        return false
    end
    local key = LM.InstanceKey()
    if not key or not LM:CanRunLooting() then
        return false
    end
    local plan = takePlan()
    if plan == nil then
        return false
    end
    askedFor = key
    if plan then
        LM:ChooseLooting(true)
    else
        saveAsked(key)
    end
    return true
end
LM.ApplyLootingPlan = applyPlan

beat = function()
    if not own.on then
        stopBeat()
        return
    end
    local away = own.awaySince and math.max(0, GetTime() - own.awaySince) or 0
    if away > LM.LOOTING_AWAY then
        LM:SetLooting(false, "away")
        return
    end
    local where = place()
    if where == own.instance then
        save() -- confirmed again: in the instance it was said Yes for (in an encounter too)
    end
    if LM.ChatLocked() then
        return -- held messages would pile up; ENCOUNTER_END sends a fresh one
    end
    LM.SendText(Wire.Encode("H", withFilter({ LM.VERSION, own.instance, where ~= "elsewhere" and where or "", math.floor(away) })))
end

-- After an encounter: a heartbeat now, or, while chat is still locked, tried again every BEAT_RETRY
-- seconds, BEAT_RETRIES times at most. A newer encounter's end starts its own tries.
local retryRun = 0
local function beatAfterLockdown()
    retryRun = retryRun + 1
    local run, tries = retryRun, 0
    local function try()
        if run ~= retryRun or not own.on then
            return
        end
        if not LM.ChatLocked() then
            beat()
        elseif tries < LM.BEAT_RETRIES then
            tries = tries + 1
            C_Timer.After(LM.BEAT_RETRY, try)
        end
    end
    try()
end

-- Raider -----------------------------------------------------------------------------------------------

local function stopWatch()
    if watchTicker then
        watchTicker:Cancel()
        watchTicker = nil
    end
end

-- Whether the game says this unit is online: true, false, or nil when it can't tell.
local function online(unit)
    if not unit then
        return nil
    end
    local ok, v = pcall(UnitIsConnected, unit)
    if not ok or secret(v) then
        return nil
    end
    return v == true
end

-- Forgets the leader's word when it no longer counts: the lead moved, or the leader went offline. Only
-- its next word (O or H) turns it back on.
local function checkHeard()
    if not heard then
        return
    end
    local leader = LM.LeaderName()
    if leader ~= nil and heard.from ~= leader then -- a different leader known, not a roster still updating
        heard, forgot = nil, "lead"
    elseif online(LM.UnitOf(leader)) == false then
        heard, forgot = nil, "offline"
    end
    if not heard then
        stopWatch()
    end
end

-- The loot filter in the raid leader's last word, or nil (none sent, or it couldn't be read).
function LM:LeaderFilter()
    return heard and heard.on and heard.filter or nil
end

-- Whether a raider's last word from its raid leader said on: CRT Looting is meant to be on, so a roll it
-- doesn't pass is reported in chat (LootMaster/Rolls.lua). Off, never heard or forgotten: silent.
function LM:LootingHeardOn()
    return heard ~= nil and heard.on == true
end

-- Everything the auto-pass gate and the leader's roll need, read now (AutoPass.lua lists the fields).
function LM:LootingState()
    local leader = LM.LeaderName()
    local h = heard or {}
    local now = GetTime()
    local test = (LM.current and LM.current.test) or (LM.incoming and LM.incoming.test)
    local away
    if h.on and h.here == nil and h.world and type(h.away) == "number" then
        away = h.away + math.max(0, now - h.at)
    end
    return {
        test = test and true or false, me = LM:Me(), leader = leader, myInstance = LM.InstanceKey(),
        finder = IsInGroup(LE_PARTY_CATEGORY_INSTANCE) and true or false, inRaid = IsInRaid() and true or false,
        enableInParty = enableInParty(), on = h.on == true, from = h.from, version = h.version,
        yesInstance = h.yes, leaderOnline = online(leader and LM.UnitOf(leader)), leaderInstance = h.here,
        leaderOpenWorld = h.world == true, leaderAway = away, heartbeatAt = h.on and h.at or nil, now = now, passed = passed,
        leading = own.on == true, leadingInstance = own.on and own.instance or nil, rolled = rolled,
        canLoot = LM:CanLoot() == true,
    }
end

-- The one-line state: "CRT Looting: on (leader X)" or "CRT Looting: off: <why>", whether it is on, and
-- the gate's reason.
function LM:LootingStatus()
    if isLeader() then
        local ok, whyNot = canLead()
        if own.on then
            return TEXT.line:format(TEXT.leaderOn), true, "pass"
        end
        if ok then
            ok, whyNot = self:CanRunLooting()
        end
        if not ok then
            return TEXT.line:format(TEXT.offWhy:format(whyNot)), false, "off"
        elseif own.why == "no" then
            return TEXT.line:format(TEXT.offWhy:format(TEXT.saidNo)), false, "off"
        end
        return TEXT.line:format(TEXT.off), false, "off"
    end
    local state = self:LootingState()
    state.test = false -- the line is about the leader; a test only stops the pass itself
    local ok, why = AutoPass:Ready(state)
    if ok then
        return TEXT.line:format(TEXT.raiderOn:format(Ambiguate(state.leader, "short"))), true, why
    end
    local words = AutoPass.WHY[why] or why
    if why == "off" then
        if heard then
            words = OFF_WHY[heard.why] or AutoPass.WHY.off
        else
            words = FORGOT[forgot] or AutoPass.WHY.unheard
        end
    elseif why == "notleader" then
        words = OFF_WHY.lead
    end
    return TEXT.line:format(TEXT.offWhy:format(words)), false, why
end

-- Says the raider's line in chat when on turns to off or back, and tells the page (force: say it
-- anyway, for the leader's off). Not during an encounter, and a quiet leader not until QUIET_GRACE after
-- one: the heartbeat held by the encounter comes right after it.
local function report(force)
    if isLeader() then
        return
    end
    local line, ok, why = LM:LootingStatus()
    local flipped = ok ~= (lastOk or false)
    if not force then
        if not flipped or inEncounter then
            return
        end
        if why == "quiet" and endedAt and GetTime() - endedAt < LM.QUIET_GRACE then
            return
        end
    end
    lastOk = ok
    CRT:Print(line)
    if flipped then
        LM:Fire("looting")
    end
end

local function watch()
    checkHeard()
    report(false)
    if not (heard and heard.on) then
        stopWatch()
    end
end

-- A message from the leader: only from the current raid leader, never your own coming back.
local function fromLeader(sender)
    return sender and sender ~= LM:Me() and sender == LM.LeaderName()
end

local function hear(entry)
    heard, forgot = entry, nil
    if heard.on and not watchTicker then
        watchTicker = C_Timer.NewTicker(LM.LOOTING_TICK, watch)
    end
    LM:Fire("looting")
    LM:Fire("heard") -- a roll refused for a quiet leader is tried once more (LootMaster/Rolls.lua)
end

LM.Handle("O", function(f, sender)
    if not fromLeader(sender) or (f[2] or "") == "" then
        return
    end
    hear({ from = sender, on = true, version = f[1], yes = f[2], here = f[2], world = false, away = 0, at = GetTime(),
        filter = LM.ParseFilterFields(f, 3) })
    report(false)
end)

LM.Handle("H", function(f, sender)
    if not fromLeader(sender) or (f[2] or "") == "" then
        return
    end
    local world = f[3] == "world"
    local here = (not world and (f[3] or "") ~= "") and f[3] or nil
    hear({ from = sender, on = true, version = f[1], yes = f[2], here = here, world = world, away = tonumber(f[4]),
        at = GetTime(), filter = LM.ParseFilterFields(f, 5) })
    report(false)
end)

LM.Handle("F", function(f, sender)
    if not fromLeader(sender) then
        return
    end
    local wasOn = lastOk == true or (heard ~= nil and heard.on == true)
    hear({ from = sender, on = false, version = f[1], why = f[2], at = GetTime() })
    stopWatch()
    report(wasOn) -- said only to a raider it was on for
end)

-- Events -----------------------------------------------------------------------------------------------

-- Asks the leader once per raid instance (also on becoming the leader inside); a wipe's run back into
-- the same instance doesn't ask again, nor a /reload or login there once it was answered (savedAsked).
-- The new raid group popup asking Use Loot Master? while it shows (CRT_Core/UI/TeamPopup.lua): the instance's
-- question waits, and the popup calls LM.MaybeAskLooting when it closes.
local function popupAsks()
    local P = CRT.TeamPopup
    return P ~= nil and P.AsksLoot ~= nil and P.AsksLoot() == true
end

local zoned -- set below

-- One key: the question is asked about the instance key read now, the key its answer is kept against
-- (LM:ChooseLooting reads it at the click). In a flex raid the difficulty can settle after the loading
-- screen, so a key that changed since the last loading screen is handled as a zone change first (zoned
-- asks again, once, if it is still wanted). A key that can't be read for a moment changes nothing.
local function maybeAsk()
    local key = LM.InstanceKey()
    if key and key ~= lastKey and lastPlace ~= false then
        zoned()
        return
    end
    if key and key == lastKey and askedFor ~= key and not wasAnswered(key) and not own.on and LM:CanRunLooting()
        and savedAsked() ~= key then
        -- answered already on the new raid group popup
        if applyPlan() then
            return
        end
        if popupAsks() then
            return
        end
        askedFor = key
        if LM.AskLooting then
            LM.AskLooting()
        end
    end
end

-- A loading screen while off with a saved Yes (the first after a login or /reload, or a later one): it
-- comes back on (an O when in its instance; the caller sends the heartbeat) if you still lead and it is
-- this raid night's (LM.Fresh), and either you are in its instance, or you are in the open world within
-- LM.LOOTING_AWAY of its last confirm (a wipe's run back). A login in the open world after that keeps it
-- for later: it comes back on when you enter its instance again this raid night (a log out, and back in
-- later outside). Any other instance, a stale one or not leading clears it. Returns whether it is on
-- again, or "pending" when only the lead can't be read yet (a fresh login's group may not be known at the
-- first loading screen) and final isn't set.
local function resume(key, where, final)
    local s = saved()
    if not s or s.on ~= true then
        return false
    end
    if not LM.Fresh(s.at, s.resetAt) or type(s.instance) ~= "string" or s.instance == "" then
        save() -- own is still off: clears it
        return false
    end
    local age = math.max(0, time() - s.at)
    if key ~= s.instance and not (where == "world" and age <= LM.LOOTING_AWAY) then
        if where ~= "world" then
            save() -- another instance: cleared
        end
        return false -- the open world: kept until you enter its instance
    end
    if not canLead() then
        if not final then
            return "pending"
        end
        save()
        return false
    end
    own.on, own.instance, own.why = true, s.instance, nil
    own.awaySince = key ~= s.instance and (GetTime() - age) or nil
    askedFor = s.instance -- not asked there again, even after a later Turn off
    saveAsked(s.instance)
    if key == s.instance and not LM.ChatLocked() then
        LM.SendText(Wire.Encode("O", withFilter({ LM.VERSION, own.instance })))
    end
    if not beatTicker then
        beatTicker = C_Timer.NewTicker(LM.HEARTBEAT_SECONDS, beat)
    end
    CRT:Print(TEXT.stillOn)
    return true
end

-- A saved Yes waiting for the group (resume's "pending"): the first GROUP_ROSTER_UPDATE or
-- PARTY_LEADER_CHANGED within LM.RESUME_WAIT seconds of the loading screen settles it, or the wait's end.
local resuming = false

-- Settles a pending saved Yes: on again with a heartbeat, or cleared (raiders told it starts off).
local function settleResume()
    if not resuming then
        return
    end
    resuming = false
    if resume(LM.InstanceKey(), place(), true) then
        beat()
    elseif canLead() then
        LM.SendText(Wire.Encode("F", { LM.VERSION, "reload" }))
    end
    LM:Fire("looting")
end

-- A key that settled back, within SETTLE_SECONDS, to the Yes an "instance" off just ended (a flex raid's
-- loading screen can read a difficulty that changes a moment later): on again as resume does, with an O
-- (zoned sends the heartbeat) and no question. Off it stays when you can't lead it, or after the window.
local function settledBack(key)
    local o = offFor
    if not o or own.on then
        return
    end
    if GetTime() - o.at > LM.SETTLE_SECONDS then
        offFor = nil
        return
    end
    if key ~= o.instance or not canLead() then
        return
    end
    offFor = nil
    own.on, own.instance, own.why, own.awaySince = true, key, nil, nil
    save()
    if askedFor ~= key and LM.HideLootingPrompt then
        LM.HideLootingPrompt() -- the question about the key read a moment ago
    end
    askedFor = key
    saveAsked(key)
    if not LM.ChatLocked() then
        LM.SendText(Wire.Encode("O", withFilter({ LM.VERSION, own.instance })))
    end
    if not beatTicker then
        beatTicker = C_Timer.NewTicker(LM.HEARTBEAT_SECONDS, beat)
    end
    CRT:Print(TEXT.stillOn)
end

-- A loading screen or a new zone, or a new difficulty inside (PLAYER_DIFFICULTY_CHANGED, or a key maybeAsk
-- found changed). The leader's first one after loading brings a saved Yes back on, or tells raiders it
-- starts off. In the open world the leader stays on (a wipe) and its heartbeat says so; any other instance
-- (another difficulty too) turns it off. Raiders keep the leader's word: the gate checks where they are.
zoned = function()
    local key, where = LM.InstanceKey(), place()
    if where == lastPlace then
        return
    end
    if lastPlace == false then
        local back = resume(key, where)
        if back == "pending" then
            resuming = true
            C_Timer.After(LM.RESUME_WAIT, settleResume)
        elseif not back and canLead() then
            LM.SendText(Wire.Encode("F", { LM.VERSION, "reload" }))
        end
    elseif not own.on and not resuming and saved() then
        resume(key, where, true) -- a Yes kept from a login outside: back on in its instance
    end
    lastKey, lastPlace = key, where
    settledBack(key)
    if key and key ~= passedIn then
        passed, rolled, passedIn = {}, {}, key
    end
    if own.on then
        if key == own.instance then
            own.awaySince = nil
            beat()
        elseif where == "world" then
            own.awaySince = own.awaySince or GetTime()
            beat()
        else
            LM:SetLooting(false, "instance")
        end
    end
    if key ~= askedFor and LM.HideLootingPrompt then
        LM.HideLootingPrompt()
    end
    report(false)
    LM:Fire("looting")
    maybeAsk()
end

-- The group changed (or Enable in party did: from "setting"): a leader who can't lead it any more turns
-- it off, a raider forgets a word that no longer counts.
local function regrouped(from)
    settleResume() -- a saved Yes waiting for the group, if any
    if IsInGroup() and not isLeader() and LM.LeaderName() then
        askedFor = nil -- someone else leads: asked again on getting the lead back
        wipe(answered)
        if savedAsked() then
            saveAsked(nil)
        end
    end
    local ok, whyNot = canLead()
    if own.on and not ok then
        LM:SetLooting(false, (from == "setting" and whyNot == AutoPass.WHY.party) and "party" or "lead", whyNot)
    end
    checkHeard()
    report(false)
    LM:Fire("looting")
    maybeAsk()
end
LM.LootingRecheck = regrouped
LM.MaybeAskLooting = maybeAsk

-- What the instance question goes by, for /crt dev looting: the key at the last zone change, the key last
-- asked about, the saved answer's key, the key read now, whether it is on, and the keys answered this session.
function LM.LootingDebug()
    local keys = {}
    for k in pairs(answered) do
        keys[#keys + 1] = k
    end
    table.sort(keys)
    return { lastKey = lastKey, askedFor = askedFor, savedAsked = savedAsked(), live = LM.InstanceKey(), on = own.on == true,
        answered = table.concat(keys, ",") }
end

-- A raider back from a /reload or login asked what's running (LootMaster/Resync.lua): the heartbeat now,
-- so its auto-pass gate doesn't wait for the next one.
LM:OnChange(function(what)
    if what == "resync" and own.on and not LM.ChatLocked() then
        beat()
    end
end)

local events = CreateFrame("Frame")
-- PLAYER_DIFFICULTY_CHANGED (no payload; the game's own minimap difficulty banner re-reads GetInstanceInfo
-- on it): a difficulty that settles after the loading screen, or changes inside with none. Only after the
-- first loading screen, which decides a saved Yes.
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_DIFFICULTY_CHANGED", "GROUP_ROSTER_UPDATE",
    "PARTY_LEADER_CHANGED", "ENCOUNTER_START", "ENCOUNTER_END", "PLAYER_REGEN_ENABLED" }) do
    events:RegisterEvent(e)
end
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        zoned()
    elseif event == "PLAYER_DIFFICULTY_CHANGED" then
        if lastPlace ~= false then
            zoned()
        end
    elseif event == "ENCOUNTER_START" then
        inEncounter = true
    elseif event == "ENCOUNTER_END" then
        inEncounter, endedAt = false, GetTime()
        beatAfterLockdown()
        applyPlan() -- a Yes held by the lockdown
        report(false)
    elseif event == "PLAYER_REGEN_ENABLED" then
        beat()
        applyPlan()
    else
        regrouped()
    end
end)
