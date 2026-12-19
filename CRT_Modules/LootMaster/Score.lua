local ADDON, CRT = ...

-- Raider Score, from the Late Tracker's saved team raid nights (CRTDB late.history, read through CRT.Late; a
-- night stamped team = false is left out, one saved before team raids counts), so there is no tracking of its own. Everyone starts at 100. In each night of the last `weeks` weeks where a player
-- was expected, a no-show costs `noShow`, and a late arrival `late` plus `per10` for every full ten minutes.
-- Each penalty shrinks by `recover` a week after its night, down to nothing. Settings are in CRTDB
-- lootmaster.score (the Settings tab). A player with no night in the window has no score (nil).
-- The scores are worked out once per scope and kept until the Late Tracker or a setting changes (ScoreChanged), or
-- the team list does.
-- Sharing nights between officers comes later; for now the score is from your own Late Tracker.
--
-- By team: a score is of one scope of the Team filter (CRT_Core/TeamFilter.lua, Season Stats' scopes): "all" (every
-- team raid night, the score as it always was), "team" (Before teams) or a team's name, read through
-- Late:Nights(scope). Pug's nights aren't team raids, so Pug never has a score of its own. With no scope given (a live
-- loot session's Score column) the score is tonight's team's while it has a night counted, else All's: the Raider
-- Score tab's own default (LM.ScoreFilter).

local LM = CRT.LootMaster

local WEEK = 7 * 86400
local START = 100
local ALL = "all" -- Team.FILTER_ALL

local cache = {} -- scope -> lowercased name -> { name, score, nights, late, never, lastMiss }
local filter -- { counted = the nights the score counts, picks = tonight's name -> the scope in use }, or nil
local teamsKey -- the team list the caches were worked out with

local function cfg()
    return LM:Settings().score or {}
end

-- The start of the time counted: the last `weeks` weeks.
local function windowStart()
    return time() - (tonumber(cfg().weeks) or 8) * WEEK
end

-- Whether a night counts: in the time counted, and a team raid (a night that wasn't one, team = false, never costs
-- anyone; older nights have no stamp and count).
local function counts(night, from)
    return night.startedAt and night.startedAt >= from and night.team ~= false
end

-- The team list as one string: a team added, renamed or removed moves nights between scopes, so the kept scores go.
local function teamList()
    local Team = CRT.Team
    if not (Team and Team.Names) then
        return ""
    end
    local ok, names = pcall(Team.Names, Team)
    return ok and type(names) == "table" and table.concat(names, "\1") or ""
end

local function forget()
    cache, filter = {}, nil
end

local function fresh()
    local key = teamList()
    if key ~= teamsKey then
        teamsKey = key
        forget()
    end
end

local function compute(scope)
    local c = cfg()
    local out = {}
    local Late = CRT.Late
    local history
    if Late and Late.Nights then
        history = Late:Nights(scope)
    else
        history = Late and Late.History and Late:History()
    end
    local now = time()
    local from = windowStart()
    for _, night in ipairs(history or {}) do
        if counts(night, from) then
            local weeksSince = math.max(0, (now - night.startedAt) / WEEK)
            for _, p in ipairs(night.players or {}) do
                local key = p.key and p.key:lower()
                -- a player marked Not expected on the night (History > Edit night) isn't counted at all
                if key and not p.excluded then
                    local t = out[key]
                    if not t then
                        t = { name = p.key, penalty = 0, nights = 0, late = 0, never = 0 }
                        out[key] = t
                    end
                    t.nights = t.nights + 1
                    -- The Late Tracker's own rule, so the score never disagrees with its History.
                    local status = Late.Status(night, p)
                    local penalty = 0
                    if status == "noshow" then
                        penalty = tonumber(c.noShow) or 0
                        t.never = t.never + 1
                    elseif status == "late" then
                        local minutes = Late.Seconds(night, p) / 60
                        penalty = (tonumber(c.late) or 0) + (tonumber(c.per10) or 0) * math.floor(minutes / 10)
                        t.late = t.late + 1
                    end
                    if penalty > 0 then
                        t.penalty = t.penalty + math.max(0, penalty - (tonumber(c.recover) or 0) * math.floor(weeksSince))
                        t.lastMiss = math.max(t.lastMiss or 0, night.startedAt)
                    end
                end
            end
        end
    end
    for _, t in pairs(out) do
        t.score = math.max(0, math.floor(START - t.penalty + 0.5))
    end
    return out
end

-- The nights the Team filter splits: the ones the score counts, kept with the scores.
local function counted()
    fresh()
    if not filter then
        local Late = CRT.Late
        local list, from = {}, windowStart()
        for _, night in ipairs(Late and Late.History and Late:History() or {}) do
            if counts(night, from) then
                list[#list + 1] = night
            end
        end
        filter = { counted = list, picks = {} }
    end
    return filter
end

-- The Raider Score tab's Team filter: the scope in use for the key picked (nil for none: tonight's team while it has
-- a night counted, else All), the dropdown's entries, and whether it shows (nights counted of two scopes or more).
function LM.ScoreFilter(picked)
    local Team = CRT.Team
    if not (Team and Team.FilterPick) then
        return ALL, {}, false
    end
    local nights = counted().counted
    return Team:FilterPick(picked, nights), Team:FilterOptions(nights), Team:FilterUseful(nights)
end

-- The scope a score with none given is of: tonight's team while it has a night counted, else All. Kept per tonight's
-- team, which can change with no event the score hears.
local function defaultScope()
    local Team = CRT.Team
    if not (Team and Team.FilterPick) then
        return ALL
    end
    local ok, tonight = pcall(Team.Tonight, Team)
    local key = ok and type(tonight) == "string" and tonight or ""
    local f = counted()
    if not f.picks[key] then
        f.picks[key] = Team:FilterPick(nil, f.counted)
    end
    return f.picks[key]
end

-- A scope as the cache keys it: a team's name in any spelling reads as the team (Team:Find), so one team is one
-- entry; none given is the default above.
local function scopeKey(scope)
    if scope == nil then
        return defaultScope()
    end
    local Team = CRT.Team
    if scope == ALL or not (Team and Team.Find) or scope == Team.FILTER_BEFORE then
        return scope
    end
    local ok, found = pcall(Team.Find, Team, scope)
    return ok and type(found) == "string" and found or scope
end

local function scores(scope)
    fresh()
    scope = scopeKey(scope)
    if not cache[scope] then
        cache[scope] = compute(scope)
    end
    return cache[scope]
end

function LM.ScoreChanged()
    forget()
    if LM.Fire then
        LM:Fire("scores")
    end
end

-- A player's score in a scope (nil: tonight's team, as above), or nil (no nights in the window, or the score is
-- turned off).
function LM.Score(name, scope)
    if not cfg().show or type(name) ~= "string" then
        return nil
    end
    local t = scores(scope)[name:lower()]
    return t and t.score or nil
end

function LM.ScoreDetails(name, scope)
    return type(name) == "string" and scores(scope)[name:lower()] or nil
end

-- Every scored player in a scope (nil: tonight's team, as above), lowest score first, for the Raider Score tab.
function LM.ScoreList(scope)
    local list = {}
    for _, t in pairs(scores(scope)) do
        list[#list + 1] = t
    end
    table.sort(list, function(a, b)
        if a.score ~= b.score then
            return a.score < b.score
        end
        return a.name:lower() < b.name:lower()
    end)
    return list
end

-- The scores follow the Late Tracker's changes. The hook is made at once when the Late Tracker has loaded (the
-- .toc loads it first), else on this addon's ADDON_LOADED, once every file has, so it doesn't matter which loads
-- first.
local function hookLate()
    if CRT.Late and CRT.Late.OnChange then
        CRT.Late:OnChange(LM.ScoreChanged)
    end
end
if not CRT.Late and CreateFrame then
    local loaded = CreateFrame("Frame")
    loaded:RegisterEvent("ADDON_LOADED")
    loaded:SetScript("OnEvent", function(self, _, name)
        if name == ADDON then
            self:UnregisterEvent("ADDON_LOADED")
            hookLate()
        end
    end)
else
    hookLate()
end
