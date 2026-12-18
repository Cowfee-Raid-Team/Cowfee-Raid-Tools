local ADDON, CRT = ...

-- Spec words: a note line's tag word that names a spec, as a class word names a class (Parse.lua). The one table
-- of them, read by the alerts (Notes/Engine.lua IsMine), the rendered note (Notes/Render.lua) and Healer CDs'
-- healer slots (Timeline/HealerSlots.lua, Timeline/HealerView.lua):
--   Specs.List()                  every spec word's entry, in menu order: { word, spec, class, label }
--   Specs.ByID(spec)              the entry of a SpecializationID, or nil
--   Specs.Read(word)              the entry a word names and its slot number, or nil: "RestoDruid",
--                                 "restodruid" and "RESTODRUID2" (slot 2) in any case; a number of 0 is no slot
--   Specs.ReadTag(tag)            Read for a note line's tag: nil when the tag is a group member's name, so a
--                                 player named Mistweaver keeps their own lines
--   Specs.Word(spec, n)           the word written for it: "RestoDruid", or "RestoDruid2" for slot 2
--   Specs.Label(spec, n)          the words shown for it: "Resto Druid", "Resto Druid 2"
--   Specs.Players(spec)           the roster's players known to play it: you by the game, anyone else by the
--                                 spec seen last (Groups.CachedSpec); unknown spec is nobody's
--   Specs.Matching(e, n, info)    who a spec word means (below)
--   Specs.Mark(note)              gives a parsed note's timers with a spec word the note's slot counts (Parse.lua),
--                                 and its ready check lines with one (note.ready) the same table; only timers count
--   Specs.Named(p, spec, info)    whether the note names player p for one of spec's major healing cooldowns
-- Who a word means: a word with no number means every player of that spec, as a class word does. A numbered word
-- ("RestoDruid2") is a healer slot no player was assigned to yet (an assigned slot writes its player's name), so it
-- means a player only when that is not in doubt: the one player of that spec in the raid, while the note names only one
-- slot number of that spec, and the note doesn't name them for a listed cooldown of the class (a named healer is not
-- the open slot, #1293). Only the note counts, so every raider reads it the same way, whoever planned it.
-- More specs are more rows of SPECS, never more code. SpecializationIDs are from
-- warcraft.wiki.gg/wiki/SpecializationID, as the season's GameIDs.lua cites them.

local Specs = {}
CRT.NoteSpecs = Specs

local SPECS = {
    { word = "RestoDruid", spec = 105, class = "DRUID", label = "Resto Druid" },
    { word = "PresEvoker", spec = 1468, class = "EVOKER", label = "Preservation Evoker" },
    { word = "Mistweaver", spec = 270, class = "MONK", label = "Mistweaver Monk" },
    { word = "HolyPaladin", spec = 65, class = "PALADIN", label = "Holy Paladin" },
    { word = "DiscPriest", spec = 256, class = "PRIEST", label = "Disc Priest" },
    { word = "HolyPriest", spec = 257, class = "PRIEST", label = "Holy Priest" },
    { word = "RestoShaman", spec = 264, class = "SHAMAN", label = "Resto Shaman" },
}

local byWord, byID = {}, {}
for _, e in ipairs(SPECS) do
    byWord[e.word:lower()] = e
    byID[e.spec] = e
end

local KEEP_SECONDS = 5 -- how long the players of each spec are kept, as Engine.lua keeps the words that match you

local function readable(v)
    return not (issecretvalue and issecretvalue(v))
end

local function usable(v)
    return readable(v) and type(v) == "string" and v ~= ""
end

function Specs.List()
    return SPECS
end

function Specs.ByID(spec)
    return type(spec) == "number" and byID[spec] or nil
end

function Specs.Read(word)
    if not usable(word) then
        return nil
    end
    local base, digits = word:match("^(%a+)(%d*)$")
    local e = base and byWord[base:lower()]
    if not e then
        return nil
    end
    local n = digits ~= "" and tonumber(digits) or nil
    if n == 0 then
        return nil
    end
    return e, n
end

function Specs.Word(spec, n)
    local e = byID[spec]
    return e and (e.word .. (n and tostring(n) or "")) or nil
end

function Specs.Label(spec, n)
    local e = byID[spec]
    return e and (e.label .. (n and (" " .. tostring(n)) or "")) or nil
end

-- The players ------------------------------------------------------------------------------------------

local kept, keptAt = nil, nil -- { [spec] = players, names = { [name or key, lower case] = true } }

-- Forgets the players kept, so the next question reads the roster and the specs again.
function Specs.Reset()
    kept, keptAt = nil, nil
end

local function now()
    return GetTime and GetTime() or 0
end

-- Your own key ("Name-Realm", lower case), or nil.
local function selfKey()
    local Groups = CRT.Groups
    if not (Groups and Groups.Normalize and UnitName) then
        return nil
    end
    local ok, name = pcall(UnitName, "player")
    if not (ok and usable(name)) then
        return nil
    end
    local key = Groups.Normalize(name)
    return key ~= "" and key:lower() or nil
end

-- spec -> { { key, name, class, me } } for every roster player whose spec is known.
local function readPlayers()
    local Roster, Groups = CRT.AlertRoster, CRT.Groups
    local out = {}
    if not (Roster and Roster.Players and Groups) then
        return out
    end
    local ok, list = pcall(Roster.Players, Roster)
    local me = selfKey()
    out.names = {}
    for _, p in ipairs(ok and type(list) == "table" and list or {}) do
        local isMe = me ~= nil and p.key:lower() == me
        out.names[p.key:lower()] = true
        if usable(p.name) then
            out.names[p.name:lower()] = true
        end
        local spec
        if isMe and Groups.PlayerSpecID then
            spec = Groups.PlayerSpecID()
        elseif Groups.CachedSpec then
            spec = Groups.CachedSpec(p.key)
        end
        if spec and byID[spec] then
            out[spec] = out[spec] or {}
            local bucket = out[spec]
            bucket[#bucket + 1] = { key = p.key, name = p.name, class = p.class or byID[spec].class, me = isMe }
        end
    end
    return out
end

local function players()
    if not (kept and keptAt and now() - keptAt < KEEP_SECONDS) then
        kept, keptAt = readPlayers(), now()
    end
    return kept
end

function Specs.Players(spec)
    return players()[spec] or {}
end

function Specs.ReadTag(tag)
    if not usable(tag) then
        return nil
    end
    local names = players().names
    if names and names[tag:lower()] then
        return nil
    end
    return Specs.Read(tag)
end

-- How many slot numbers of spec the note names. info is the note's (Specs.Mark), or nil.
local function slotCount(spec, info)
    return info and info.counts and info.counts[spec] or 0
end

-- Whether the note names player p by name for one of spec's major healing cooldowns (info.named, Specs.Mark).
local function namedInNote(p, spec, info)
    local named = info and info.named
    if not named then
        return false
    end
    for _, k in ipairs({ p.key, p.name, type(p.key) == "string" and (p.key:gsub("%-.*$", "")) or nil }) do
        local specs = usable(k) and named[k:lower()]
        if specs and specs[spec] then
            return true
        end
    end
    return false
end
Specs.Named = namedInNote

-- The players spec word e (slot n, or nil for no number) means: every player of its spec, or for a numbered word
-- the one player of its spec while the boss has one slot of it, else nobody. A numbered word never means a player the
-- note names for one of the spec's major healing cooldowns (a named healer, not the open slot, #1293): it means nobody
-- until a player is assigned. info: the note's (Mark). Healer CDs' slot hints read it too (Timeline/HealerSlots.lua).
function Specs.Matching(e, n, info)
    local players = Specs.Players(e.spec)
    if n == nil then
        return players
    end
    if #players == 1 and slotCount(e.spec, info) <= 1 and not namedInNote(players[1], e.spec, info) then
        return players
    end
    return {}
end

-- How a note shows spec word `word` (the rendered note, Notes/Render.lua, and the timers window, Notes/Window.lua):
-- the one player it means when exactly one is known, else its label, with the class to colour it in. Returns the
-- text, the class file and the player ({ key, name, class, me }) or nil; nil for any other word. info: the note's
-- slot counts; who (optional): Matching's stand-in.
function Specs.Display(word, info, who)
    local e, n = Specs.ReadTag(word)
    if not e then
        return nil
    end
    local list = (who or Specs.Matching)(e, n, info)
    local p = #list == 1 and usable(list[1].name) and list[1] or nil
    if p then
        return p.name, p.class or e.class, p
    end
    return Specs.Label(e.spec, n), e.class, nil
end

-- spellID -> { [healer spec] = true } for the season's major healing cooldowns (CRT.Bosses:Cooldowns(): an entry
-- with major set, for the specs its spec field lists), as Healer CDs' slots have rows for (HealerView's
-- HV.Majors(class, spec, true)). A utility cooldown (no major) is none.
local function majorSpecs()
    local B, out = CRT.Bosses, {}
    local ok, list = false, nil
    if B and B.Cooldowns then
        ok, list = pcall(B.Cooldowns, B)
    end
    for _, c in ipairs(ok and type(list) == "table" and list or {}) do
        if type(c) == "table" and c.major and type(c.spellID) == "number" then
            local specs = type(c.spec) == "table" and c.spec or { c.spec }
            for _, spec in ipairs(specs) do
                local e = byID[spec]
                if e and e.class == c.class then
                    out[c.spellID] = out[c.spellID] or {}
                    out[c.spellID][spec] = true
                end
            end
        end
    end
    return out
end

-- Gives every timer of a parsed note whose tags hold a spec word the note's slot counts, one table for the note, also
-- kept as note.specInfo: { encounterID, counts = { [spec] = how many slot numbers the note names }, named = { [a tag
-- that is no spec word, lower case, with and without its realm] = { [spec] = true for each spec one of whose major
-- healing cooldowns the note gives it } } }. A ready check line with a spec word (note.ready, Parse.lua's ReadyLine)
-- gets the same table but never counts: a slot number only there leaves the timers meaning whom they meant. Nothing
-- else changes.
function Specs.Mark(note)
    local info = { encounterID = note.encounterID, counts = {}, named = {} }
    note.specInfo = info
    local seen, any = {}, false
    local majors
    for _, t in ipairs(note.timers or {}) do
        for _, tag in ipairs(t.tags or {}) do
            local e, n = Specs.Read(tag)
            if not e and usable(tag) and type(t.spellId) == "number" then
                majors = majors or majorSpecs()
                for spec in pairs(majors[t.spellId] or {}) do
                    for _, k in ipairs({ tag:lower(), (tag:lower():gsub("%-.*$", "")) }) do
                        info.named[k] = info.named[k] or {}
                        info.named[k][spec] = true
                    end
                end
            end
            if e then
                t.specInfo, any = info, true
                if n then
                    seen[e.spec] = seen[e.spec] or {}
                    if not seen[e.spec][n] then
                        seen[e.spec][n] = true
                        info.counts[e.spec] = (info.counts[e.spec] or 0) + 1
                    end
                end
            end
        end
    end
    for _, r in ipairs(note.ready or {}) do
        for _, tag in ipairs(r.tags or {}) do
            if Specs.Read(tag) then
                r.specInfo, any = info, true
            end
        end
    end
    return any
end
