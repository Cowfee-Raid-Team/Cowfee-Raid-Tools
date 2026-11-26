local ADDON, CRT = ...

-- A player's class from a name, for every place a note shows names in their class colours: the Raid Notes
-- page and the editor (Render.lua, Palette.lua) and the note windows (Window.lua). No frames to draw.
--   Classes.Sources()        the names known, best first: the live group, the guild roster, names seen before
--   Classes.Lookup(sources)  a function name -> class file, or nil and true when the name means players of two
--                            classes (nil alone: no one known)
--   Classes.Shared()         one such function for everyone, made again only when the names it knows change
--   Classes.Stamp()          a number that changes each time Shared() may answer differently
--   Classes.Changed()        the names may have changed: Shared() reads them all again when next asked
-- The rule: a name with a realm is that player. A name alone is the group's player of that name when the group
-- has one; out of the group it is the one class every known player of that name has, else no class at all
-- (a guild druid and a mage seen in a raid, both of that name, give no colour rather than the first found).

local Classes = { version = 1, builds = 0 }
CRT.NoteClasses = Classes

local function readable(v)
    local T = CRT.Timeline
    if T and T.readable then
        return T.readable(v)
    end
    return not (issecretvalue and issecretvalue(v))
end

local function usable(v)
    return readable(v) and type(v) == "string" and v ~= ""
end

local function fighting()
    return InCombatLockdown and InCombatLockdown() and true or false
end

-- How many times the class cache has changed: CRT.Groups counts each class it saves (Groups/Data.lua).
local function cacheVersion()
    local G = CRT.Groups
    return G and G.classVersion or 0
end

-- The group's or the guild's names (Groups' ReadRoster or ReadGuild), or none in combat, where the group's
-- names may be secret.
local function read(fn)
    local Groups = CRT.Groups
    if not fighting() and Groups and type(Groups[fn]) == "function" then
        local ok, list = pcall(Groups[fn], Groups)
        if ok and type(list) == "table" then
            return list
        end
    end
    return {}
end

-- The Loot Master session's raiders, a list of { key, class }.
local function sessionList()
    local seen = {}
    local LM = CRT.LootMaster
    for _, session in ipairs({ LM and LM.current or false, LM and LM.incoming or false }) do
        if type(session) == "table" and type(session.players) == "table" then
            for name, p in pairs(session.players) do
                if type(p) == "table" then
                    seen[#seen + 1] = { key = name, class = p.class }
                end
            end
        end
    end
    return seen
end

-- Names seen before as a list: the shared class cache, which Raid Groups fills, and the Loot Master session's
-- raiders. Only for Sources(); the shared lookup reads the cache as it is (index's maps).
local function seenList()
    local seen = sessionList()
    for key, class in pairs(CRT.db and CRT.db.classCache or {}) do
        seen[#seen + 1] = { key = key, class = class }
    end
    return seen
end

function Classes.Sources()
    return { read("ReadRoster"), read("ReadGuild"), seenList() }
end

-- Names from lists of { key, class } and then maps key -> class (the class cache, read as it is): by full key
-- ("name-realm", lower case, no spaces) and by name alone. A player named twice keeps the class from the first
-- list. byBase[name] is false when players of that name have more than one class: the name alone means no one.
local function index(lists, maps)
    local byKey, byBase = {}, {}
    local function add(key, class)
        if usable(key) and usable(class) then
            local lower = key:lower():gsub("%s+", "")
            if byKey[lower] == nil then
                byKey[lower] = class
            end
        end
    end
    for _, list in ipairs(lists) do
        for _, e in ipairs(list or {}) do
            if type(e) == "table" then
                add(e.key, e.class)
            end
        end
    end
    for _, map in ipairs(maps or {}) do
        for key, class in pairs(map) do
            add(key, class)
        end
    end
    for lower, class in pairs(byKey) do
        local base = lower:match("^[^-]+") or lower
        if byBase[base] == nil then
            byBase[base] = class
        elseif byBase[base] ~= class then
            byBase[base] = false
        end
    end
    return { byKey = byKey, byBase = byBase }
end

-- The lookup over two tiers: the group alone, then every other source together. Each name is worked out once.
local TWO = "two classes"
local function lookup(group, others)
    local tiers = { group, others }
    local memo = {}
    return function(name)
        if not usable(name) then
            return nil
        end
        local lower = name:lower():gsub("%s+", "")
        local known = memo[lower]
        if known ~= nil then
            if known == TWO then
                return nil, true
            end
            return known or nil
        end
        local hasRealm = lower:find("-", 1, true) ~= nil
        local base = lower:match("^[^-]+") or lower
        local found
        for _, tier in ipairs(tiers) do
            if hasRealm then
                found = tier.byKey[lower]
            else
                found = tier.byBase[base]
            end
            if found ~= nil then
                break -- false: players of two classes, no colour
            end
        end
        if found == false then
            memo[lower] = TWO
            return nil, true
        end
        memo[lower] = found or false
        return found
    end
end

-- sources: lists as Sources() gives them, the group first (Sources() itself when nil).
function Classes.Lookup(sources)
    sources = sources or Classes.Sources()
    local rest = {}
    for i = 2, #sources do
        rest[#rest + 1] = sources[i]
    end
    return lookup(index({ sources[1] }), index(rest))
end

-- The shared lookup's two tiers, each kept until what it read changes: the group's on a roster change, the
-- others' when the class cache changes (or is a new table, as after a profile loads). A roster change reads only
-- the group, never the guild and the whole cache. In combat the group and the guild can't be read (their names
-- may be secret): a tier read before the fight is kept as it is, however stale, and read again once the fight
-- is over, so a pull never loses the group's classes nor walks the cache. Only a tier never read is made in
-- combat, from the names seen before, and read again after.
local group, others, shared = {}, {}, nil

-- A roster change: the group's tier is read again when next asked. Listened for from the first Shared(), as
-- nothing is kept before it.
local events
local function listen()
    events = CreateFrame("Frame")
    events:RegisterEvent("GROUP_ROSTER_UPDATE")
    events:SetScript("OnEvent", function()
        Classes.version = Classes.version + 1
    end)
end

function Classes.Shared()
    if not events then
        listen()
    end
    local combat = fighting()
    if not group.index or ((group.version ~= Classes.version or group.combat) and not combat) then
        group.index, group.version, group.combat = index({ read("ReadRoster") }), Classes.version, combat
        shared = nil
    end
    -- the cache's version taken after the reads: reading the group or the guild saves classes to it
    local from = CRT.db and CRT.db.classCache
    if not others.index or ((others.cache ~= cacheVersion() or others.from ~= from or others.version ~= Classes.othersVersion
        or others.combat) and not combat) then
        others.index = index({ read("ReadGuild"), sessionList() }, { from or {} })
        others.cache, others.from, others.version, others.combat = cacheVersion(), from, Classes.othersVersion, combat
        shared = nil
    end
    if not shared then
        shared = lookup(group.index, others.index)
        Classes.builds = Classes.builds + 1
    end
    return shared
end

function Classes.Stamp()
    Classes.Shared()
    return Classes.builds
end

Classes.othersVersion = 1
function Classes.Changed()
    Classes.version = Classes.version + 1
    Classes.othersVersion = Classes.othersVersion + 1
end
