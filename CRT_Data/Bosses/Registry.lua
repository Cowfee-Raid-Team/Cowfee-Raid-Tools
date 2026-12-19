local ADDON, CRT = ...

-- The boss library: everything the addon ships about each raid boss, in one file per boss, grouped
-- in season packs (Seasons/<season>/). Features never name a boss in their code; once every file has
-- loaded, this fills each feature's shipped table from the bosses of the loaded seasons:
--   references  -> CRT.TimelineDB.references   (Timeline reference timelines, text blocks)
--   phases      -> CRT.AlertPhaseDB[encounterID] (the alerts engine's phase triggers)
--   mechanics   -> CRT.TattleDB.bosses           (Tattlebot's tracked mechanics)
--   markers     -> CRT.MarkerDisplayDB.displays  (marker displays)
--   markerHelp  -> CRT.MarkerDisplayDB.help      (how the marker calls work on the boss, one string)
--   pace        -> CRT.PaceDB.bosses             (pace plans)
--   abilities   -> Bosses:Abilities(encounterID) (the Timeline's ability labels for everyone, below Build)
--                  abilities = { [spellID] = { type = "soak", also = { "spread" }, name = "Adds", row = true,
--                  tags = { "tank", "magic" } } }: by spell ID (a number), every field optional. type is an ability
--                  type's key (Reference.TYPES in Timeline/Reference.lua) and colors the row and its alerts; also
--                  lists its further types, read only with a type (shown as dots, listed in the tooltip; the main
--                  type and doubles are left out); name shows instead of the Journal's; row = true gives the ability a row even with no time;
--                  tags are the Journal icons it shows (Reference.TAGS). A player's own labels win field by field
--                  (Timeline:ApplyAbilities); /crt dev labels and the Timeline's Export labels export them in this
--                  format. An entry, type, tag or field that doesn't read is left out, with a chat line in developer
--                  builds.
-- Three fields are read where they are used, through Bosses:Get, not copied here:
--   units       -> Pace/Display.lua (each pace bar's name): which boss unit is which, { boss1 = "Name", ... },
--                  only units a probe or the default boss frames confirmed. The game hides a boss unit's name in
--                  an encounter, so this names the bar with no secret; a unit left out falls back.
--   special     -> CRT.AlertSpecial (Alerts/Special.lua: the boss's scripted special alerts, on Mech Alerts'
--                  Special list), a list of { key, label, help, type, difficulty, default, when = { row |
--                  spellID | times (a P1 time may be before the pull: "-0:15") }, lead, icon (a spell ID),
--                  iconFile (a texture file ID), who = { mode = "everyone" | "rotation" (rotation = { { 1, 2 }, { 3, 4 } }) |
--                  "roles" (roles = { "tank", "healer" }) | "note" (note = "<label>") }, text, show, markers =
--                  { marks }, ticks = { s }, barTo = "last" | "cast", or bar = { length, ticks, start }, covers =
--                  { spellIDs } }. The full format is at the top of Alerts/Special.lua; an entry that doesn't read
--                  is skipped.
--   interrupts  -> CRT.Interrupts (Interrupts/Data.lua: the boss's kick setups, one per difficulty: groups with
--                  their raid markers and slots, and optional timing; Interrupts/Setup.lua's header has the format);
--                  a block that doesn't read is skipped.
-- Features that don't depend on a boss (the Late Tracker, Raid Groups) never read it. A season's own facts
-- that aren't about a boss (the Gear Checker's enchant, socket and season checks, the upgrade tracks, and the
-- game IDs: consumables, class cooldowns, raid buffs and class interrupts) live in a topic file each (Bosses:SeasonData) and are
-- read through their accessor (Bosses:GearChecks(), Tracks(), Consumables(), Cooldowns(), RaidBuffs(), Kicks()).
-- Every shipped season loads, whichever is active, so an older season's phases, mechanics, pace and markers keep
-- working after a newer one is picked (Alex, 2026-12-11). The active season (Bosses:Current: Start here's pick, else
-- the pack marked current) decides the season-bound views and data: the Timeline's route and ability timelines, Season
-- Stats, the topics above, the Wishlist and Raid Groups. A season is retired by a release that marks its Season.lua
-- archived = true: then it isn't loaded, offered or picked (a saved pick of it falls back to the default), and its saved
-- data is kept as it is, never cleared. A dev build may load the active season only (Dev/SeasonTools.lua,
-- CRTDB.dev.seasons.load = "current"); a player build ignores that setting. See the vault note "Cowfee Raid Tools -
-- Boss Library Design".

local Bosses = { seasons = {}, bosses = {}, order = {}, topics = {}, stores = {}, abilities = {} }
CRT.Bosses = Bosses

-- Per-boss stores ----------------------------------------------------------------------------
-- Every saved table that holds something per boss is declared here once, by the module that owns it, so the dev
-- season purge (Dev/SeasonTools.lua) clears it with the rest and a new store can't be missed:
--   Bosses:DeclareStore(label, getter, bySeason)
-- label names it in the purge's question ("recorded Timeline pulls"). getter(db) returns the table from a profile's
-- saved data (CRT.db), or nil while it isn't made. Its keys are encounter IDs, as numbers or as text (a purge
-- clears both), or season keys when bySeason is true. Long-term data, kept across seasons, is never declared: the
-- list of both kinds is above the defaults in CRT_Core/Core.lua. This file loads before every module.
function Bosses:DeclareStore(label, getter, bySeason)
    assert(type(label) == "string" and type(getter) == "function", "a store needs a label and a getter")
    local store = { label = label, getter = getter, bySeason = bySeason and true or false }
    for i, s in ipairs(self.stores) do
        if s.label == label then
            self.stores[i] = store
            return
        end
    end
    self.stores[#self.stores + 1] = store
end

-- The same for one field of a saved area, CRT.db[area][field], the usual shape.
function Bosses:DeclareField(label, area, field, bySeason)
    self:DeclareStore(label, function(db)
        local t = type(db) == "table" and db[area]
        return type(t) == "table" and t[field] or nil
    end, bySeason)
end

-- The declared stores, in the order they were declared: { { label, getter, bySeason }, ... }.
function Bosses:Stores()
    return self.stores
end

-- A season pack's description, from its Season.lua: { key, name, expansion, order, current, archived, raids,
-- starts } (raids is the route, below; archived = true retires the season, see the top; starts = { us = "2026-09-08",
-- eu = "2026-09-09" } the season's first reset day in each region, read through Bosses:SeasonStart).
function Bosses:Season(def)
    assert(type(def) == "table" and type(def.key) == "string", "a season needs a key")
    self.seasons[def.key] = def
    for _, raid in ipairs(type(def.raids) == "table" and def.raids or {}) do
        for _, entry in ipairs(raid.bosses or {}) do
            self:Stub(def.key, entry)
        end
    end
end

-- The day a season starts in the player's region, as a time() at local noon, or nil when the season has no date for
-- it. Region: GetCurrentRegion (warcraft.wiki.gg, read 2026-12-18: 3 is Europe); 3 reads starts.eu, any other
-- region starts.us.
function Bosses:SeasonStart(seasonKey)
    local def = self.seasons[seasonKey]
    local starts = type(def) == "table" and def.starts
    if type(starts) ~= "table" then
        return nil
    end
    local region = 1
    if GetCurrentRegion then
        local ok, r = pcall(GetCurrentRegion)
        region = ok and r or 1
    end
    local s = starts[region == 3 and "eu" or "us"]
    if type(s) ~= "string" then
        return nil
    end
    local y, m, d = s:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    if not y then
        return nil
    end
    return time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12, min = 0, sec = 0 })
end

-- A route entry's encounter ID: the entry is the ID, or { id = 3501, name = "New Boss" } for a boss with
-- no file of its own yet.
function Bosses.EntryID(entry)
    if type(entry) == "table" then
        return tonumber(entry.id)
    end
    return tonumber(entry)
end

-- A boss named only in the route ({ id, name }, added for a .5 or .7 patch with Boss order's Add boss):
-- registered with just its name and season (stub = true), so every boss list shows it. Its boss file,
-- once it has one (an ability timeline, phases, hidden abilities), replaces it, as Season.lua loads
-- first. A bare ID with no boss file stays skipped.
function Bosses:Stub(seasonKey, entry)
    local id = type(entry) == "table" and self.EntryID(entry)
    local name = type(entry) == "table" and entry.name
    if not (id and type(name) == "string" and name ~= "") or self.bosses[id] then
        return
    end
    self.bosses[id] = { encounterID = id, name = name, season = seasonKey, stub = true }
    self.order[#self.order + 1] = id
end

-- One boss, from its boss file. encounterID, name and season are required.
function Bosses:Register(def)
    assert(type(def) == "table" and type(def.encounterID) == "number", "a boss needs an encounterID")
    assert(type(def.name) == "string" and type(def.season) == "string", "a boss needs a name and a season")
    if not self.bosses[def.encounterID] then
        self.order[#self.order + 1] = def.encounterID
    end
    self.bosses[def.encounterID] = def
end

-- Season data that isn't about one boss: one file per topic in the pack's folder (Seasons/<pack>/<Topic>.lua),
-- each a Bosses:SeasonData(seasonKey, topic, data) call, listed in the .toc after the pack's Season.lua and before its boss files
-- (the store works in any order, but every pack keeps this one).
-- Each topic is read through its own accessor below (GearChecks, Tracks, Consumables, Cooldowns, RaidBuffs), never
-- by name in feature code. The packs load after every module (last in the .toc), so a reader asks its accessor when
-- it needs the data, never while its file loads. A pack
-- may also write a topic as a field of its Season.lua; the topic file wins.
function Bosses:SeasonData(seasonKey, topic, data)
    assert(type(seasonKey) == "string" and type(topic) == "string", "season data needs a season key and a topic")
    self.topics[seasonKey] = self.topics[seasonKey] or {}
    self.topics[seasonKey][topic] = data
end

-- The current season's table for a topic, or nil when it has none.
function Bosses:Topic(topic)
    local def = self:Current()
    if not def then
        return nil
    end
    local own = self.topics[def.key]
    local data = own and own[topic]
    if data == nil then
        data = def[topic]
    end
    return type(data) == "table" and data or nil
end

-- The current season's gear rules (topic gearChecks: which slots take an enchant, where an empty socket
-- counts, and the season's own checks), for the Gear Checker; nil when the season has none. Season data,
-- so a new season brings its own and no feature code names a slot rule or a season item.
function Bosses:GearChecks()
    return self:Topic("gearChecks")
end

-- The current season's upgrade tracks (topic tracks: the tracks in order, lowest first, and which bonus ID
-- puts an item on which track and rank), for the Gear Checker; nil when the season has none.
function Bosses:Tracks()
    return self:Topic("tracks")
end

-- The game IDs that change with the game, not with a boss (topic gameIDs, one file per pack: GameIDs.lua). Each
-- part is read through its own accessor below; nil when the season has none, and each reader then has nothing.
local function gameIDs(self, part)
    local ids = self:Topic("gameIDs")
    return ids and type(ids[part]) == "table" and ids[part] or nil
end

-- The consumables the ready check row and your bar know about ({ expansion, updated, foodBuffs, categories },
-- the format in Consumables/Database.lua).
function Bosses:Consumables()
    return gameIDs(self, "consumables")
end

-- The class cooldowns of the Timeline's Cooldowns row and Healer CDs view (the format in Alerts/CooldownData.lua).
function Bosses:Cooldowns()
    return gameIDs(self, "cooldowns")
end

-- The raid buffs the ready check looks for (the format above Report.BUFFS in ReadyCheck/Report.lua).
function Bosses:RaidBuffs()
    return gameIDs(self, "raidBuffs")
end

-- Each class's interrupt, for the Interrupts reminder's icon: { classes = { WARRIOR = spellID, ... }, specs =
-- { [SpecializationID] = spellID, or false for a spec with none } } (the spec's entry wins).
function Bosses:Kicks()
    return gameIDs(self, "kicks")
end

function Bosses:Get(encounterID)
    return encounterID and self.bosses[encounterID] or nil
end

-- The seasons, sorted by their order: { def, ... }. An archived season is left out unless withArchived is true.
function Bosses:Seasons(withArchived)
    local out = {}
    for _, def in pairs(self.seasons) do
        if withArchived or not def.archived then
            out[#out + 1] = def
        end
    end
    table.sort(out, function(a, b)
        return (a.order or 0) < (b.order or 0)
    end)
    return out
end

-- The season pack marked current = true, whatever was picked on Start here. When that one is archived (or none is
-- marked), the newest season that isn't archived (the highest order), so there is a default while any season loads.
local function shippedCurrent(self)
    local newest
    for _, def in pairs(self.seasons) do
        if not def.archived then
            if def.current then
                return def
            end
            if not newest or (def.order or 0) > (newest.order or 0) then
                newest = def
            end
        end
    end
    return newest
end

-- The season that ships as the default (its pack is marked current), whatever was picked on Start here.
function Bosses:Shipped()
    return shippedCurrent(self)
end

-- The active season: the one picked on Start here > Activate Season (CRTDB.season.active), else the shipped
-- current pack. A pick remembers the shipped current season it was made under (season.pickedUnder); once a
-- release ships another current pack the pick is forgotten, so an old pick never hides a new season.
function Bosses:Current()
    local shipped = shippedCurrent(self)
    local saved = CRT.db and type(CRT.db.season) == "table" and CRT.db.season
    if saved and saved.active ~= nil then
        local selected = type(saved.active) == "string" and self.seasons[saved.active]
        if selected and selected.archived then
            return shipped -- archived since it was picked: the default, and the pick is left saved
        end
        if selected and shipped and saved.pickedUnder == shipped.key then
            return selected
        end
        saved.active, saved.pickedUnder = nil, nil
    end
    return shipped
end

-- Saves the season picked on Start here; it takes effect after the reload the page does. Picking the shipped
-- current season saves nothing, so the next pack marked current takes over by itself.
function Bosses:SetActiveSeason(key)
    if type(key) ~= "string" or not self.seasons[key] or self.seasons[key].archived then
        return false, "invalid"
    end
    if InCombatLockdown and InCombatLockdown() then
        return false, "combat"
    end
    CRT.db = CRT.db or {}
    CRT.db.season = type(CRT.db.season) == "table" and CRT.db.season or {}
    local shipped = shippedCurrent(self)
    if shipped and shipped.key == key then
        CRT.db.season.active, CRT.db.season.pickedUnder = nil, nil
    else
        CRT.db.season.active, CRT.db.season.pickedUnder = key, shipped and shipped.key or nil
    end
    return true
end

-- The bosses of a season (or every boss), in the order their files loaded.
function Bosses:List(seasonKey)
    local out = {}
    for _, id in ipairs(self.order) do
        local def = self.bosses[id]
        if not seasonKey or def.season == seasonKey then
            out[#out + 1] = def
        end
    end
    return out
end

-- The route ----------------------------------------------------------------------------------
-- The order bosses are listed in everywhere: the raid progression route, grouped by raid. It ships in
-- each season's Season.lua as raids = { { key, name, bosses = { encounterID, ... } }, ... }, in route
-- order. The Boss order tool on the Development page (Dev/BossOrder.lua) can lay a different order over
-- it on the dev's own computer (CRTDB.dev.bossRoute[seasonKey], the same shape); it never ships.
-- Every boss list reads Route or RouteList and keeps their order: none sorts bosses itself. A boss with
-- a file but missing from the route goes at the end of the last raid that counts for Progression (see below), so a
-- new boss file is never lost;
-- a route ID with no boss file is skipped, unless it is written { id = 3501, name = "New Boss" }, a boss
-- with only its name (Bosses:Stub). A raid written progression = false (one that doesn't count toward the
-- season's Cutting Edge) stays in the route but is left out of Season Stats > Progression, which reads
-- ProgressionRoute; the flag is the shipped raid's, by its key, even under the dev's own order.

local routeListeners = {}
local seasonLoaded -- defined below, with LoadMode

function Bosses:OnRouteChange(fn)
    routeListeners[#routeListeners + 1] = fn
end

function Bosses:FireRoute()
    for _, fn in ipairs(routeListeners) do
        fn()
    end
end

-- The raids of a season as written, with the dev's order over the shipped one: { { key, name, bosses } }.
function Bosses:Raids(seasonKey)
    local dev = CRT.db and CRT.db.dev and CRT.db.dev.bossRoute
    if dev and type(dev[seasonKey]) == "table" then
        return dev[seasonKey], true
    end
    local def = self.seasons[seasonKey]
    return (def and def.raids) or {}, false
end

-- A raid's progression flag: the shipped raid's (by its key) wins over any copy in the dev's own order
-- (CRTDB.dev.bossRoute); false only when it says progression = false.
local function shippedFlag(self, seasonKey, raid)
    local def = self.seasons[seasonKey]
    for _, shipped in ipairs(def and type(def.raids) == "table" and def.raids or {}) do
        if shipped.key == raid.key then
            return shipped.progression ~= false
        end
    end
    return raid.progression ~= false
end

-- One season's route: { { raid = { key, name, progression }, bosses = { def, ... } }, ... }.
local function seasonRoute(self, seasonKey)
    local out, placed = {}, {}
    for _, raid in ipairs((self:Raids(seasonKey))) do
        local group = { raid = { key = raid.key, name = raid.name, progression = shippedFlag(self, seasonKey, raid) }, bosses = {} }
        for _, entry in ipairs(raid.bosses or {}) do
            self:Stub(seasonKey, entry) -- one the dev added on this computer
            local id = self.EntryID(entry)
            local def = id and self.bosses[id]
            if def and def.season == seasonKey and not placed[id] then
                placed[id] = true
                group.bosses[#group.bosses + 1] = def
            end
        end
        out[#out + 1] = group
    end
    for _, def in ipairs(self:List(seasonKey)) do
        if not placed[def.encounterID] then
            if #out == 0 then
                local season = self.seasons[seasonKey]
                out[1] = { raid = { key = seasonKey, name = season and season.name or seasonKey }, bosses = {} }
            end
            -- the last raid that counts for Progression, so a new boss file is never hidden behind a raid written
            -- progression = false (Season 2 ends with two of those); the last raid when none counts
            local into = out[#out]
            for i = #out, 1, -1 do
                if out[i].raid.progression ~= false then
                    into = out[i]
                    break
                end
            end
            into.bosses[#into.bosses + 1] = def
        end
    end
    return out
end

-- The route: one season's (seasonKey), or every loaded season's in season order (nil).
function Bosses:Route(seasonKey)
    if seasonKey then
        return seasonRoute(self, seasonKey)
    end
    local out = {}
    for _, season in ipairs(self:Seasons()) do
        if seasonLoaded(season.key) then
            for _, group in ipairs(seasonRoute(self, season.key)) do
                out[#out + 1] = group
            end
        end
    end
    return out
end

-- One season's route without the raids written progression = false: what Season Stats > Progression lists.
function Bosses:ProgressionRoute(seasonKey)
    local out = {}
    for _, group in ipairs(self:Route(seasonKey)) do
        if group.raid.progression ~= false then
            out[#out + 1] = group
        end
    end
    return out
end

-- The route as one list of boss definitions, in order.
function Bosses:RouteList(seasonKey)
    local out = {}
    for _, group in ipairs(self:Route(seasonKey)) do
        for _, def in ipairs(group.bosses) do
            out[#out + 1] = def
        end
    end
    return out
end

-- A boss's place in the route (1 first), or nil when it is not a loaded boss. For callers that order
-- their own entries by it.
function Bosses:RouteIndex(encounterID)
    for i, def in ipairs(self:RouteList()) do
        if def.encounterID == encounterID then
            return i
        end
    end
end

-- The route as dropdown options for UI.Dropdown: each raid a heading (title = true), then its bosses,
-- { key = encounterID, label = name }. Only bosses in the library are listed. The first pickable key
-- is FirstKey(options).
function Bosses:Options(seasonKey)
    local out = {}
    for _, group in ipairs(self:Route(seasonKey)) do
        if #group.bosses > 0 then
            out[#out + 1] = { key = "raid:" .. tostring(group.raid.key), label = group.raid.name, title = true }
            for _, def in ipairs(group.bosses) do
                out[#out + 1] = { key = def.encounterID, label = def.name }
            end
        end
    end
    return out
end

function Bosses.FirstKey(options)
    for _, o in ipairs(options) do
        if not o.title then
            return o.key
        end
    end
end

-- Which seasons load: "all" (every season not archived), or "current" (the active one only), which only a dev build
-- can set, in the dev window (CRTDB.dev.seasons.load); a player build always loads them all.
function Bosses:LoadMode()
    local dev = CRT.db and CRT.db.dev
    if rawget(CRT, "Dev") ~= nil and (dev and dev.seasons and dev.seasons.load) == "current" then
        return "current"
    end
    return "all"
end

seasonLoaded = function(key)
    local def = Bosses.seasons[key]
    if def and def.archived then
        return false
    end
    if Bosses:LoadMode() == "all" then
        return true
    end
    local active = Bosses:Current()
    return active and active.key == key or false
end

function Bosses:Loaded(encounterID)
    local def = self.bosses[encounterID]
    return def and seasonLoaded(def.season) or false
end

-- Shipped ability labels --------------------------------------------------------------------------
-- A boss file's abilities field (the format is in the header), read once by Build into Bosses.abilities.

-- A chat line in developer builds only (the CRT_Dev files make CRT.Dev); players never see it.
local function devWarn(msg)
    if rawget(CRT, "Dev") ~= nil and CRT.Print then
        CRT:Print(msg)
    end
end

local LABEL_KEYS = { type = true, also = true, name = true, row = true, tags = true }

-- The further types of a label as written: known type keys, each once, never the main type.
local function readAlso(spellID, def, main, say)
    local Reference = CRT.TimelineReference
    local out, seen = {}, { [main or false] = true }
    for _, key in ipairs(def.also) do
        if not (type(key) == "string" and (not Reference or Reference.TYPES[key])) then
            say(string.format("also %s of spell %d (not an ability type)", tostring(key), spellID))
        elseif not seen[key] then
            seen[key] = true
            out[#out + 1] = key
        end
    end
    return out
end

-- One ability's label as written, or nil when nothing in it reads. say(what) reports a part left out.
local function readLabel(spellID, def, say)
    local Reference = CRT.TimelineReference
    local label = {}
    for key in pairs(def) do
        if not LABEL_KEYS[key] then
            say(string.format("field %s of spell %d", tostring(key), spellID))
        end
    end
    if def.type ~= nil then
        if type(def.type) == "string" and (not Reference or Reference.TYPES[def.type]) then
            label.type = def.type
        else
            say(string.format("type %s of spell %d (not an ability type)", tostring(def.type), spellID))
        end
    end
    if def.also ~= nil and not label.type then
        say(string.format("also of spell %d (no type to go with it)", spellID))
    elseif type(def.also) == "table" then
        label.also = readAlso(spellID, def, label.type, say)
    elseif def.also ~= nil then
        say(string.format("also %s of spell %d (also is a list of types)", tostring(def.also), spellID))
    end
    if type(def.name) == "string" and def.name ~= "" then
        label.name = def.name
    elseif def.name ~= nil then
        say(string.format("name %s of spell %d (a name is text)", tostring(def.name), spellID))
    end
    if def.row == true then
        label.row = true
    elseif def.row ~= nil then
        say(string.format("row %s of spell %d (row is true or left out)", tostring(def.row), spellID))
    end
    if type(def.tags) == "table" then
        label.tags = {}
        for _, tag in ipairs(def.tags) do
            if type(tag) == "string" and (not Reference or Reference.TAGS[tag]) then
                label.tags[#label.tags + 1] = tag
            else
                say(string.format("tag %s of spell %d", tostring(tag), spellID))
            end
        end
    end
    return next(label) and label or nil
end

-- A boss file's abilities field read into { [spellID] = { type, also, name, row, tags } }, or nil for none. What doesn't
-- read is left out, never an error.
function Bosses.ReadAbilities(raw, encounterID)
    if type(raw) ~= "table" then
        return nil
    end
    local function say(what)
        devWarn(string.format("Boss %s, abilities: %s left out.", tostring(encounterID), what))
    end
    local out = {}
    for spellID, def in pairs(raw) do
        if type(spellID) ~= "number" or type(def) ~= "table" then
            say(string.format("entry %s (a spell ID is a number, its label a table)", tostring(spellID)))
        else
            out[spellID] = readLabel(spellID, def, say)
        end
    end
    return next(out) and out or nil
end

-- The boss file's ability labels of a loaded boss, by spell ID, or nil.
function Bosses:Abilities(encounterID)
    return encounterID and self.abilities[encounterID] or nil
end

-- Fills each feature's shipped table from the loaded bosses, in route order, so lists built from those
-- tables (Tattlebot's mechanics) follow the route too. Runs once, after every file loads. Each shipped ability
-- timeline is tagged with its boss's season (TimelineDB.referenceSeasons), so the Timeline shows only the active
-- season's, as every season loads.
function Bosses:Build()
    local timeline = CRT.TimelineDB and CRT.TimelineDB.references
    local referenceSeasons = CRT.TimelineDB and CRT.TimelineDB.referenceSeasons
    local phases = CRT.AlertPhaseDB
    local tattle = CRT.TattleDB and CRT.TattleDB.bosses
    local markers = CRT.MarkerDisplayDB and CRT.MarkerDisplayDB.displays
    local markerHelp = CRT.MarkerDisplayDB and CRT.MarkerDisplayDB.help
    local pace = CRT.PaceDB and CRT.PaceDB.bosses
    for _, def in ipairs(self:RouteList()) do
        if seasonLoaded(def.season) then
            local id = def.encounterID
            if timeline then
                for _, text in ipairs(def.references or {}) do
                    -- As written: a reference names its own boss, and may give an Encounter: line.
                    timeline[#timeline + 1] = text
                    if referenceSeasons then
                        referenceSeasons[#timeline] = def.season
                    end
                end
            end
            if phases and def.phases then
                phases[id] = def.phases
            end
            if tattle and def.mechanics then
                tattle[#tattle + 1] = { boss = def.name, encounterID = id, mechanics = def.mechanics }
            end
            if markers and def.markers then
                markers[id] = def.markers
            end
            if markerHelp and type(def.markerHelp) == "string" then
                markerHelp[id] = def.markerHelp
            end
            if pace and def.pace then
                pace[id] = def.pace
            end
            if def.abilities ~= nil then
                self.abilities[id] = Bosses.ReadAbilities(def.abilities, id)
            end
        end
    end
    self.built = true
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, _, name)
    if name == ADDON then
        self:UnregisterEvent("ADDON_LOADED")
        Bosses:Build()
    end
end)
