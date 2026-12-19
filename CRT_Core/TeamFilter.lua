local ADDON, CRT = ...

-- The Team filter of the pages that list records stamped with a team: the Late Tracker's nights, Tattlebot's pulls
-- and the Timeline's saved pulls. Built like Season Stats' Team filter (SeasonStats/Data.lua), so a team reads the
-- same on every page. A record is stamped team (false when it wasn't a team raid; nil, from before team raids, counts
-- as one) and teamName (its team's name then; nil from before names).
-- The filter's keys are Season Stats' scopes: "all" (All), "team" (Before teams: records from before your own teams,
-- or of a team removed since) or a team's name (Pug or one of yours). A record is in a scope by Season Stats' one rule,
-- Stats.InScope, which reads a saved name through Team:Find, so "Chaos Born" saved and "ChaosBorn" listed are one team
-- (Team.MatchKey). A record that wasn't a team raid and has no name (outside a raid group) is in All only.
-- Team:FilterOptions(records) gives the dropdown's entries: All, Before teams only while a record reads as it, then
-- each team (Team:Names: Pug, then yours) with a record. Team:FilterUseful(records) says whether the filter has
-- anything to split (records in two scopes or more); a page hides it otherwise. Team:FilterPick(picked, records) is the
-- scope in use: the one picked while it is offered, else tonight's team while it has a record, else All. A page keeps
-- its pick for the session only, as its other filters.

local Team = CRT.Team

Team.FILTER_ALL, Team.FILTER_BEFORE = "all", "team" -- Season Stats' keys (Stats.ALL, Stats.TEAM)

local TEXT = CRT.Locale("Core.TeamFilter", {
    all = "All", -- the Team filter's every record (Season Stats' All too)
})
Team.FILTER_TEXT = TEXT

-- Whether a record stamped team and teamName is in a scope: Season Stats' rule (Stats.InScope), the one place it is
-- written. Season Stats loads after this file and every page asks only once it is shown; without it only All holds
-- anything.
function Team.InFilter(scope, team, name)
    local Stats = CRT.SeasonStats
    if Stats and Stats.InScope then
        return Stats.InScope(scope, team, name) and true or false
    end
    return scope == Team.FILTER_ALL
end

-- The scope a team's name is filtered by: Before teams' key for the built-in Team (from before names, or a team
-- removed since), else the team's name as listed.
local function scopeOf(name)
    local resolved = Team.Resolve(name)
    return resolved == Team.TEAM and Team.FILTER_BEFORE or resolved
end

-- The one scope besides All a record is in, or nil (not a team raid and no team: All only).
function Team.FilterKeyOf(team, name)
    for _, scope in ipairs({ Team.FILTER_BEFORE, Team.PUG, scopeOf(name) }) do
        if Team.InFilter(scope, team, name) then
            return scope
        end
    end
    return nil
end

-- The scopes the records are in: a set of keys (never All).
local function scopesOf(records)
    local has, n = {}, 0
    for _, r in ipairs(records or {}) do
        local key = type(r) == "table" and Team.FilterKeyOf(r.team, r.teamName)
        if key and not has[key] then
            has[key] = true
            n = n + 1
        end
    end
    return has, n
end

-- Whether the records sit in two scopes or more, so the filter has something to split.
function Team:FilterUseful(records)
    local _, n = scopesOf(records)
    return n > 1
end

-- The dropdown's entries, { key, label }: All, Before teams while a record reads as it, then each team with a record
-- in the team list's order.
function Team:FilterOptions(records)
    local has = scopesOf(records)
    local out = { { key = Team.FILTER_ALL, label = TEXT.all } }
    if has[Team.FILTER_BEFORE] then
        out[#out + 1] = { key = Team.FILTER_BEFORE, label = Team.LIST_TEXT.before }
    end
    for _, name in ipairs(self:Names()) do
        if has[name] then
            out[#out + 1] = { key = name, label = name }
        end
    end
    return out
end

-- The scope in use: All while there is nothing to split; else picked (a key, nil for none) while it is offered, a
-- team's name in any spelling read as the team; else tonight's team while it has a record; else All.
function Team:FilterPick(picked, records)
    local has, n = scopesOf(records)
    if n < 2 or picked == Team.FILTER_ALL then
        return Team.FILTER_ALL
    end
    if picked == Team.FILTER_BEFORE and has[Team.FILTER_BEFORE] then
        return Team.FILTER_BEFORE
    end
    local found = picked ~= nil and picked ~= Team.FILTER_BEFORE and self:Find(picked)
    if found and has[found] then
        return found
    end
    local ok, tonight = pcall(self.Tonight, self)
    tonight = ok and type(tonight) == "string" and scopeOf(tonight) or nil -- as Season Stats' Stats:Scope reads it
    if tonight and has[tonight] then
        return tonight
    end
    return Team.FILTER_ALL
end
