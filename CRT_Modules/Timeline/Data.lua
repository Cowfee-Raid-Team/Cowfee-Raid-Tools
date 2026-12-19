local ADDON, CRT = ...

-- Timeline: the saved pulls of each raid boss, for the Timeline page. This file is the store: it
-- keeps the last few pulls of every boss, per difficulty, in CRTDB.timeline.bosses (a pull is when the boss spells
-- were cast and when players died, in seconds from the pull start), drops the oldest past the
-- keep limit, and answers the questions the page asks (the bosses, a boss's pulls, the deaths of
-- recent pulls). Everything is read from CRT.db.timeline fresh each time, so switching profile
-- gives the new profile's pulls. Change listeners are told when anything is saved or deleted.
-- The bottom half records the pulls: during a raid boss fight it notes each boss spell when its
-- timeline event finishes, and after the fight (out of combat, when the game's damage meter has
-- stopped hiding values) it reads who died and what killed them, then saves the pull.

local Timeline = { listeners = {}, saveListeners = {} }
CRT.Timeline = Timeline

local function tdb()
    return CRT.db.timeline
end

-- The saved tables kept per boss, declared for the dev season purge (Bosses:DeclareStore, CRT_Data/Bosses/Registry.lua).
-- ignored, abilities and the dev lists are keyed by the encounter ID as text.
if CRT.Bosses and CRT.Bosses.DeclareField then
    CRT.Bosses:DeclareField("recorded Timeline pulls", "timeline", "bosses")
    CRT.Bosses:DeclareField("Timeline row settings", "timeline", "rows")
    CRT.Bosses:DeclareField("ability timelines in use", "timeline", "reviewRefs")
    CRT.Bosses:DeclareField("chosen part orders", "timeline", "orders")
    CRT.Bosses:DeclareField("ignored mechanics", "timeline", "ignored")
    CRT.Bosses:DeclareField("ability labels", "timeline", "abilities")
    CRT.Bosses:DeclareField("pull number backups", "timeline", "pullNumberBackup")
    CRT.Bosses:DeclareField("hidden ability drafts", "dev", "hiddenAbilities")
    CRT.Bosses:DeclareField("Mech Alerts hidden drafts", "dev", "mechHidden")
end

function Timeline:OnChange(fn)
    self.listeners[#self.listeners + 1] = fn
end

-- Calls each listener with the arguments given; one failing (an error report) never stops the others or the recording.
local function callEach(list, ...)
    for _, fn in ipairs(list) do
        local ok, err = pcall(fn, ...)
        if not ok and geterrorhandler then
            geterrorhandler()(err)
        end
    end
end

function Timeline:Fire()
    callEach(self.listeners)
end

-- fn(pull) is called once for every pull SavePull stores, after it is numbered and stored, before the change
-- listeners: Season Stats (SeasonStats/Data.lua) counts its pulls here, so a pull is counted once, from the
-- one save path, and never from the encounter events a second time.
function Timeline:OnSaved(fn)
    self.saveListeners[#self.saveListeners + 1] = fn
end

function Timeline:Settings()
    return tdb()
end

function Timeline:Set(field, value)
    tdb()[field] = value
    self:Fire()
end

-- How many pulls Deaths from recent pulls may cover (settings.overlay): the range of the Settings tab's
-- Overlay pulls slider and of the Review tab's pill, one setting.
Timeline.OVERLAY_PULLS = { min = 2, max = 5 }

-- Ignored mechanics: boss mechanics you hide from your own timeline, per boss, by name (a reference row
-- and a recorded pull's spell row of the same ability share it), in timeline.ignored[boss][name in
-- lower case] = the name as shown. Yours alone: nothing shared or saved elsewhere changes. The view lists
-- them under Ignored mechanics, and the Rehearsal leaves them out too. Since #1292 an ignored mechanic also
-- plays none of CRT's mechanic alerts for you: its Mech Alerts (your reminders) and the special alerts on it
-- are left out of every run (Alerts/Engine.lua, through IgnoreMatcher below), and Mech Alerts lists it grey.
-- Raid note lines and your personal note still play, even on that mechanic's spell.

local function ignoreKey(name)
    return tostring(name or ""):lower()
end

-- Whether a lane is a boss mechanic that can be ignored (not deaths, notes or overlay ticks).
function Timeline.Ignorable(lane)
    return lane ~= nil and (lane.kind == "reference" or lane.kind == "spell" or lane.kind == "journal")
        and lane.label ~= nil
end

-- The name a lane is ignored by: its own, not one you gave it (ApplyAbilities keeps it as baseLabel).
function Timeline.IgnoreName(lane)
    return lane and (lane.baseLabel or lane.label)
end

function Timeline:Ignored(encounterID, name)
    local all = tdb().ignored
    local list = all and all[tostring(encounterID)]
    return (list and list[ignoreKey(name)] ~= nil) or false
end

function Timeline:SetIgnored(encounterID, name, on)
    if encounterID == nil or name == nil then
        return
    end
    local db = tdb()
    db.ignored = db.ignored or {}
    local boss = tostring(encounterID)
    db.ignored[boss] = db.ignored[boss] or {}
    db.ignored[boss][ignoreKey(name)] = on and name or nil
    if next(db.ignored[boss]) == nil then
        db.ignored[boss] = nil
    end
    self:Fire()
end

-- lanes split into the ones to draw and the ignored ones, each in its order.
function Timeline:WithoutIgnored(lanes, encounterID)
    local shown, hidden = {}, {}
    for _, lane in ipairs(lanes or {}) do
        if self.Ignorable(lane) and self:Ignored(encounterID, self.IgnoreName(lane)) then
            hidden[#hidden + 1] = lane
        else
            shown[#shown + 1] = lane
        end
    end
    return shown, hidden
end

-- A boss's ignored list as one text, "" when nothing is ignored: it changes whenever the list does, so a reader
-- (the alerts' run) can tell a change of the list from any other Timeline change.
function Timeline:IgnoredKey(encounterID)
    local all = tdb().ignored
    local list = all and all[tostring(encounterID)]
    if not list then
        return ""
    end
    local keys = {}
    for k in pairs(list) do
        keys[#keys + 1] = k
    end
    table.sort(keys)
    return table.concat(keys, "\n")
end

-- The alerts' test for a boss's ignored mechanics, or nil when none is ignored: matcher(spellID, name) is true when
-- the mechanic named name is ignored, or the ability of spellID is. A spell counts by every name its ability is shown
-- by, as the rows of the Timeline share one ignore name: the rows of ref (the ability timeline the run reads) whose
-- spell it is, the boss's Journal row with it, and the spell's own name (a recorded pull's spell row). The list is
-- read once, here: a reader builds it again when IgnoredKey changes. Values the game hides never match.
function Timeline:IgnoreMatcher(encounterID, ref)
    local all = tdb().ignored
    local saved = all and all[tostring(encounterID)]
    if not saved or next(saved) == nil then
        return nil
    end
    local list = {}
    for k in pairs(saved) do
        list[k] = true
    end
    local readable = Timeline.readable or function() return true end
    local journal = {}
    local J = CRT.TimelineJournal
    if J and J.Rows then
        local ok, rows = pcall(J.Rows, J, encounterID)
        journal = ok and type(rows) == "table" and rows or {}
    end
    -- the spells whose row on ref, or whose Journal row, has an ignored name
    local spells = {}
    local Lanes = CRT.TimelineLanes
    for _, row in ipairs(type(ref) == "table" and ref.rows or {}) do
        if list[ignoreKey(row.name)] and Lanes and Lanes.RowSpell then
            local ok, id = pcall(Lanes.RowSpell, row, encounterID, journal)
            if ok and readable(id) and type(id) == "number" and id > 0 then
                spells[id] = true
            end
        end
    end
    for _, row in ipairs(journal) do
        if list[ignoreKey(row.name)] and readable(row.spellID) and type(row.spellID) == "number" then
            spells[row.spellID] = true
        end
    end
    local named = {}
    local function spellNamed(id)
        if named[id] == nil then
            named[id] = false
            if C_Spell and C_Spell.GetSpellName then
                local ok, n = pcall(C_Spell.GetSpellName, id)
                if ok and readable(n) and type(n) == "string" then
                    named[id] = list[ignoreKey(n)] or false
                end
            end
        end
        return named[id]
    end
    return function(spellID, name)
        if readable(name) and type(name) == "string" and name ~= "" and list[ignoreKey(name)] then
            return true
        end
        if readable(spellID) and type(spellID) == "number" and spellID > 0 then
            return spells[spellID] or spellNamed(spellID) or false
        end
        return false
    end
end

-- Whether this is a developer build: the CRT_Dev files are loaded (CRT_Dev/Dev/LayoutEditor.lua makes
-- CRT.Dev), whether or not /crt dev is open. A packaged build leaves them out. Asked when needed, never at
-- load, since the Dev files load after the modules. A packaged build doesn't read your own timeline layers,
-- which only the Advanced tab manages: hidden Journal rows (Journal:IsHidden), rows hidden by name (Lanes),
-- your own spells (Journal:Rows) and your own ability labels (ownLabels, below: the boss file's labels still
-- apply). Nothing saved is removed: a developer build reads it all again.
function Timeline.DevBuild()
    return rawget(CRT, "Dev") ~= nil
end

-- Whether this is a developer build with the Development page open (/crt dev). Players never have it:
-- the page and every Dev file are left out of the package.
function Timeline.DevMode()
    return CRT.DevMode()
end

-- Hidden abilities: boss mechanics taken off the timeline for everyone, unlike ignored mechanics, which
-- are one player's and listed to bring back. They ship as the boss file's hidden list of names
-- (Bosses:Register({ ..., hidden = { "Disgusting Fish" } })). A developer build sets them from the
-- right-click menu of a row (Review tab, pop-out, Advanced tab) while /crt dev is open, saved on that
-- computer as dev.hiddenAbilities[boss][name in lower case] = the name (hidden) or false (shown though
-- shipped hidden), until the list is copied into the boss file (/crt dev hidden prints it). Hidden rows
-- leave the Review tab, the pop-out and the Rehearsal; alerts, notes and reminders are untouched.

-- The same pattern serves a second list, hidden from the Mech Alerts tab (Notes/Reminders.lua) and not from
-- the timeline: the boss file's mechHidden list, dev.mechHidden on a developer's computer, printed by
-- /crt dev mechhidden. Each list is { field in the boss file, store under CRTDB.dev }.
local HIDDEN = { field = "hidden", store = "hiddenAbilities" }
local MECH_HIDDEN = { field = "mechHidden", store = "mechHidden" }

local function shippedList(encounterID, list)
    local def = CRT.Bosses and CRT.Bosses.Get and CRT.Bosses:Get(encounterID)
    local names = def and def[list.field]
    return type(names) == "table" and names or {}
end

local function shippedHidden(encounterID, key, list)
    for _, name in ipairs(shippedList(encounterID, list)) do
        if ignoreKey(name) == key then
            return true
        end
    end
    return false
end

local function devHidden(encounterID, list, make)
    local db = CRT.db
    if not db then
        return nil
    end
    local boss = tostring(encounterID)
    if make then
        db.dev = db.dev or {}
        db.dev[list.store] = db.dev[list.store] or {}
        db.dev[list.store][boss] = db.dev[list.store][boss] or {}
    end
    local all = db.dev and db.dev[list.store]
    return all and all[boss]
end

local function isHidden(encounterID, name, list)
    if encounterID == nil or name == nil then
        return false
    end
    local key = ignoreKey(name)
    local mine = devHidden(encounterID, list)
    if mine and mine[key] ~= nil then
        return mine[key] ~= false
    end
    return shippedHidden(encounterID, key, list)
end

-- names: one name or a list of them, saved with one Fire.
local function setHidden(encounterID, names, on, list)
    if encounterID == nil or names == nil then
        return
    end
    local mine = devHidden(encounterID, list, true)
    for _, name in ipairs(type(names) == "table" and names or { names }) do
        local key = ignoreKey(name)
        if (on and true or false) == shippedHidden(encounterID, key, list) then
            mine[key] = nil -- the same as shipped: nothing to keep
        else
            mine[key] = on and name or false
        end
    end
    if next(mine) == nil then
        CRT.db.dev[list.store][tostring(encounterID)] = nil
    end
    Timeline:Fire()
end

-- The names hidden for a boss as they should ship: the boss file's list in its order, less any this
-- computer shows again, then this computer's own.
local function hiddenNames(encounterID, list)
    local out, seen = {}, {}
    for _, name in ipairs(shippedList(encounterID, list)) do
        local key = ignoreKey(name)
        if not seen[key] and isHidden(encounterID, name, list) then
            seen[key] = true
            out[#out + 1] = name
        end
    end
    local extra = {}
    for key, name in pairs(devHidden(encounterID, list) or {}) do
        if name and not seen[key] then
            extra[#extra + 1] = name
        end
    end
    table.sort(extra)
    for _, name in ipairs(extra) do
        out[#out + 1] = name
    end
    return out
end

function Timeline:Hidden(encounterID, name)
    return isHidden(encounterID, name, HIDDEN)
end

-- Developer builds only (the menus offer it in DevMode).
function Timeline:SetHidden(encounterID, name, on)
    setHidden(encounterID, name, on, HIDDEN)
end

function Timeline:HiddenNames(encounterID)
    return hiddenNames(encounterID, HIDDEN)
end

-- Hidden from the Mech Alerts list for everyone (players still keep a reminder they made on one).
function Timeline:MechHidden(encounterID, name)
    return isHidden(encounterID, name, MECH_HIDDEN)
end

-- Developer builds only (the Mech Alerts tab's menu offers it in DevMode). names: one or a list.
function Timeline:SetMechHidden(encounterID, names, on)
    setHidden(encounterID, names, on, MECH_HIDDEN)
end

function Timeline:MechHiddenNames(encounterID)
    return hiddenNames(encounterID, MECH_HIDDEN)
end

-- lanes without the hidden boss mechanics.
function Timeline:WithoutHidden(lanes, encounterID)
    local shown = {}
    for _, lane in ipairs(lanes or {}) do
        if not (self.Ignorable(lane) and self:Hidden(encounterID, self.IgnoreName(lane))) then
            shown[#shown + 1] = lane
        end
    end
    return shown
end

-- Ability labels: what a boss's Encounter Journal abilities show as on the Timeline, per spell ID, { row = true,
-- type = "soak", also = { "spread" }, name = "Tank buster", tags = { "tank", "magic" } }. row gives the ability a
-- row of its own on the timeline even when nothing has a time for it, type colors its row (and its alerts) as a
-- reference type does, also lists its further types (dots on the row, lines in the tooltip, the Mech Alerts list's
-- types: LabelTypes), name shows instead of the Journal's, and tags are the Journal's icons it shows. Two layers,
-- read field by field: your own first, then the boss file's, then (on a reference row) the ability timeline's own
-- (type ...).
--   Your own: set from the right-click menu of an ability (Advanced tab; Review, the pop-out and the Mech Alerts
--     list with /crt dev open), saved per boss as timeline.abilities[boss][spellID]. Only what you see, like
--     ignored mechanics, and read in a developer build only (Timeline.DevBuild). /crt dev labels and the Timeline's
--     Export labels (Dev/AbilityLabels.lua) export them in the boss-file format; the window clears them once they ship.
--   The boss file's: its abilities field (Bosses:Abilities, Registry.lua), shipped to everyone, every build.
-- Ability gives both laid together; OwnAbility and OwnAbilities only yours.

local LABEL_FIELDS = { "row", "type", "also", "name", "tags" }

-- Your labels for a boss (a developer build only), by spell ID, or nil.
local function ownLabels(encounterID)
    if not Timeline.DevBuild() then
        return nil
    end
    local all = tdb().abilities
    return all and all[tostring(encounterID)] or nil
end

-- The boss file's labels for a boss, by spell ID, or nil. A boss listed only by its reference (a text key) has none.
local function shippedLabels(encounterID)
    local Bosses = CRT.Bosses
    local id = tonumber(encounterID)
    return id and Bosses and Bosses.Abilities and Bosses:Abilities(id) or nil
end

-- One ability's label from both layers, each field yours when you set it, else the boss file's; nil for neither.
local function layered(own, shipped)
    if own == nil and shipped == nil then
        return nil
    end
    local out = {}
    for _, field in ipairs(LABEL_FIELDS) do
        local v = own and own[field]
        if v == nil and shipped then
            v = shipped[field]
        end
        out[field] = v
    end
    return out
end

-- The label an ability shows with, both layers laid together (a new table), or nil.
function Timeline:Ability(encounterID, spellID)
    local own, shipped = ownLabels(encounterID), shippedLabels(encounterID)
    return layered(own and own[spellID], shipped and shipped[spellID])
end

-- Only your own label for an ability (nil in a packaged build).
function Timeline:OwnAbility(encounterID, spellID)
    local own = ownLabels(encounterID)
    return own and own[spellID] or nil
end

-- All your own labels for a boss, by spell ID, or nil (nil in a packaged build).
function Timeline:OwnAbilities(encounterID)
    return ownLabels(encounterID)
end

-- Every label of a boss, both layers laid together, by spell ID (empty for none).
function Timeline:Labels(encounterID)
    local own, shipped = ownLabels(encounterID), shippedLabels(encounterID)
    local out = {}
    for spellID, s in pairs(shipped or {}) do
        out[spellID] = layered(own and own[spellID], s)
    end
    for spellID, o in pairs(own or {}) do
        if out[spellID] == nil then
            out[spellID] = layered(o, nil)
        end
    end
    return out
end

-- Drops all your own labels for a boss, so it shows the boss file's (/crt dev labels, once they ship).
function Timeline:ClearAbilities(encounterID)
    local all = tdb().abilities
    if encounterID == nil or not (all and all[tostring(encounterID)]) then
        return
    end
    all[tostring(encounterID)] = nil
    self:Fire()
end

-- list without key (a new list), and whether key was in it.
local function without(list, key)
    local out, had = {}, false
    for _, k in ipairs(list) do
        if k == key then
            had = true
        else
            out[#out + 1] = k
        end
    end
    return out, had
end

-- Sets one field of your own label. field: "row", "type", "also", "name" or "tags"; nil (or "") clears it. A main
-- type that is among the ability's further types leaves them (yours then hold the rest), and also never holds the
-- main type; an empty also is kept (no further types, over the boss file's).
function Timeline:SetAbility(encounterID, spellID, field, value)
    if encounterID == nil or type(spellID) ~= "number" then
        return
    end
    local shown = self:Ability(encounterID, spellID)
    local db = tdb()
    db.abilities = db.abilities or {}
    local boss = tostring(encounterID)
    db.abilities[boss] = db.abilities[boss] or {}
    local a = db.abilities[boss][spellID] or {}
    if value == "" or value == false then
        value = nil
    end
    if field == "type" and value ~= nil and shown and type(shown.also) == "table" then
        local rest, had = without(shown.also, value)
        if had then
            a.also = rest
        end
    elseif field == "also" and type(value) == "table" then
        value = without(value, shown and shown.type)
    end
    a[field] = value
    db.abilities[boss][spellID] = next(a) and a or nil
    if next(db.abilities[boss]) == nil then
        db.abilities[boss] = nil
    end
    self:Fire()
end

-- Every type a labelled ability shows with, main first, over base (the types it has without the label: an ability
-- timeline row's, or the Journal icons'): the label's type, else base's first; then the label's also, else (the
-- label giving no type) base's further types. Known types only, each once. Nil when the label changes no type, or
-- when there is no main type to go with its also. The Timeline's lanes (ApplyAbilities) and the alerts' colours and
-- the Mech Alerts list (Alerts/Colors.lua) read it, so they agree.
function Timeline.LabelTypes(a, base)
    local Reference = CRT.TimelineReference
    if type(a) ~= "table" or not Reference then
        return nil
    end
    local main = type(a.type) == "string" and Reference.TYPES[a.type] and a.type or nil
    local also = type(a.also) == "table" and a.also or nil
    if not (main or also) then
        return nil
    end
    base = type(base) == "table" and base or {}
    local out, seen = {}, {}
    local function add(key)
        if type(key) == "string" and Reference.TYPES[key] and not seen[key] then
            seen[key] = true
            out[#out + 1] = key
        end
    end
    add(main or base[1])
    if not out[1] then
        return nil
    end
    if also then
        for _, key in ipairs(also) do
            add(key)
        end
    elseif not main then
        for i = 2, #base do
            add(base[i])
        end
    end
    return out
end

-- lanes with the ability labels laid on (Labels: yours, then the boss file's, field by field): each lane of a
-- labelled ability takes its name, types (LabelTypes) and icons over the lane's own (an ability timeline's
-- (type ...)), and each ability given a row that has no lane yet gets an empty one (after the boss's rows, kind
-- "journal"). rows are the boss's Journal rows (Journal:Rows). Returns the new list.
function Timeline:ApplyAbilities(lanes, encounterID, rows)
    local list = self:Labels(encounterID)
    if next(list) == nil then
        return lanes
    end
    local Reference = CRT.TimelineReference
    local function dress(lane, a)
        if a.name then
            lane.baseLabel = lane.baseLabel or lane.label
            lane.label = a.name
        end
        local types = Timeline.LabelTypes(a, lane.types)
        if types then
            lane.types = types
        end
        local t = a.type and Reference and Reference.TYPES[a.type]
        if t then
            lane.color = t.color
        end
        if type(a.tags) == "table" then
            lane.tags = a.tags -- your choice of the Journal's icons, in place of the Journal's own
        end
    end
    local out, has = {}, {}
    for _, lane in ipairs(lanes or {}) do
        local a = lane.spellID and list[lane.spellID]
        if a and self.Ignorable(lane) then
            dress(lane, a)
        end
        if lane.spellID then
            has[lane.spellID] = true
        end
        out[#out + 1] = lane
    end
    for _, row in ipairs(rows or {}) do
        local a = row.spellID and list[row.spellID]
        if a and a.row and not has[row.spellID] then
            has[row.spellID] = true
            local lane = { key = "journal:" .. row.spellID, label = row.name, kind = "journal", spellID = row.spellID,
                icon = row.icon, marks = {}, tags = row.tags, sectionID = row.sectionID }
            dress(lane, a)
            out[#out + 1] = lane
        end
    end
    return out
end

-- The raid's chosen order of a boss's parts (see Reference.PartMover), per boss and difficulty group,
-- saved as its Reference.OrderKey ("Iku > Gebbo > Nama") in timeline.orders[encounterID][group]. Nil
-- means the order the reference was written in. Setting nil clears it.
function Timeline:Order(encounterID, group)
    local orders = tdb().orders
    return orders and orders[encounterID] and orders[encounterID][group or "nh"]
end

function Timeline:SetOrder(encounterID, group, key)
    if encounterID == nil then
        return
    end
    local db = tdb()
    db.orders = db.orders or {}
    db.orders[encounterID] = db.orders[encounterID] or {}
    db.orders[encounterID][group or "nh"] = key
    self:Fire()
end

-- The game's own name for Mythic raids (GetDifficultyInfo(16), else PLAYER_DIFFICULTY6), lower case, or nil:
-- what an older reminder saved from the game's words reads as on a client in another language. Read once
-- a session, the first time the game gives it.
local mythicName
local function gameMythicName()
    if mythicName then
        return mythicName
    end
    local name
    if GetDifficultyInfo then
        local ok, n = pcall(GetDifficultyInfo, 16)
        if ok and Timeline.readable(n) and type(n) == "string" and n ~= "" then
            name = n
        end
    end
    if not name and type(PLAYER_DIFFICULTY6) == "string" and PLAYER_DIFFICULTY6 ~= "" then
        name = PLAYER_DIFFICULTY6
    end
    mythicName = name and name:lower() or nil
    return mythicName
end

-- The difficulty group of a difficulty's name ("Mythic", "Heroic", "Normal", as notes write it, or the
-- game's own name for Mythic in the client's language): "mythic" for Mythic, "nh" for anything else.
function Timeline:GroupFor(difficultyName)
    if type(difficultyName) ~= "string" then
        return "nh"
    end
    local name = difficultyName:lower()
    if name:find("mythic", 1, true) or name == gameMythicName() then
        return "mythic"
    end
    return "nh"
end

-- The difficulty group of a run: by its difficultyID (Timeline.DifficultyGroup: 16 is Mythic), which reads
-- the same on every client language; with no readable ID (older data, a test) by the name (GroupFor), and
-- nil when there is neither.
function Timeline:GroupOf(difficultyID, difficultyName)
    if Timeline.readable(difficultyID) and type(difficultyID) == "number" then
        return Timeline.DifficultyGroup(difficultyID)
    end
    if type(difficultyName) == "string" and difficultyName ~= "" then
        return self:GroupFor(difficultyName)
    end
    return nil
end

-- The one picker of a boss's ability timeline on a difficulty group, used by the Timeline's alert flags,
-- the Rehearsal (RehearsalSourceFor), the alerts' times (Alerts/Reminders.lua), their type colours
-- (Alerts/Colors.lua) and the chosen order (OrderShift): the boss's first reference of the group, yours
-- first as Reference:List orders them. A reference with no Encounter: line is the boss's by name:
-- bossName, else the boss library's name for encounterID, else the name its pulls were saved under.
-- prefer (optional) is a Difficulty line's text ("Normal") that wins inside the group. found (optional)
-- is the boss's references a caller already read (Reference:ForBoss), so the boss is read once. The
-- entry ({ key, ref, own, ... }) or nil.
function Timeline:ReferenceFor(encounterID, group, bossName, prefer, found)
    local Reference = CRT.TimelineReference
    if not Reference then
        return nil
    end
    local name = bossName
    if type(name) ~= "string" or name == "" then
        local def = CRT.Bosses and CRT.Bosses.Get and CRT.Bosses:Get(encounterID)
        local boss = tdb().bosses and tdb().bosses[encounterID]
        name = (def and def.name) or (boss and boss.name) or nil
    end
    if type(found) ~= "table" then
        found = Reference:ForBoss(encounterID, name)
    end
    group = group == "mythic" and "mythic" or "nh"
    local list = Reference:ForGroup(found, group)
    -- the one In use (picked on the Advanced tab), while it is still one of the boss's. One of yours is
    -- matched by its own key alone; only a shipped pick reads the shipped blocks' keys (cached by text)
    local chosen
    local want = self:ChosenReference(encounterID, group)
    if type(want) == "string" and Reference.ChoiceKey then
        local mine = want:find("^own:") ~= nil
        for _, entry in ipairs(list) do
            if (mine and entry.own and entry.key == want) or (not mine and not entry.own and Reference.ChoiceKey(entry) == want) then
                chosen = entry
                break
            end
        end
    end
    if type(prefer) == "string" then
        local wanted = prefer:lower()
        local function fits(entry)
            return type(entry.ref.difficulty) == "string" and entry.ref.difficulty:lower() == wanted
        end
        if chosen and fits(chosen) then
            return chosen
        end
        for _, entry in ipairs(list) do
            if fits(entry) then
                return entry
            end
        end
    end
    return chosen or list[1]
end

-- The ability timeline picked for a boss and difficulty group when it has more than one (the Advanced
-- tab's "In use"): Reference.ChoiceKey of it, saved in timeline.reviewRefs[encounterID][group]. Nil
-- (the default) takes the group's first, yours first. ReferenceFor reads it, so the Review tab, the
-- alerts' times and the Rehearsal all follow the one choice. SetChosenReference(encounterID, group, nil)
-- clears it.
function Timeline:ChosenReference(encounterID, group)
    local picks = tdb().reviewRefs
    local mine = picks and picks[encounterID]
    return mine and mine[group == "mythic" and "mythic" or "nh"] or nil
end

-- After an edit of a shipped ability timeline was saved into your copy (key): when an ability timeline
-- is picked In use for the boss and group, the pick moves to your copy, so the Timeline shows the edit
-- (a moved phase line, a line edited on the Advanced tab). With no pick yours is shown first anyway.
function Timeline:PickCopy(encounterID, group, key)
    local Reference = CRT.TimelineReference
    local entry = Reference and key and Reference:Find(key)
    if entry and self:ChosenReference(encounterID, group) then
        self:SetChosenReference(encounterID, group, Reference.ChoiceKey(entry))
    end
end

function Timeline:SetChosenReference(encounterID, group, key)
    if encounterID == nil then
        return
    end
    local db = tdb()
    db.reviewRefs = db.reviewRefs or {}
    db.reviewRefs[encounterID] = db.reviewRefs[encounterID] or {}
    db.reviewRefs[encounterID][group == "mythic" and "mythic" or "nh"] = key
    self:Fire()
end

-- For the alerts: how the raid's chosen order moves a line's time. Nil when the boss's reference for
-- the group (your own first, else the shipped one) has no Order line, or the chosen order is the
-- written one. Otherwise a function(spellID, text, t) giving t moved as Reference.PartMover moves a
-- cast of the part row the line belongs to: found by spellID, else by a row name in the text. A line
-- of no part row keeps t; a line that would run past its new window gives false. The second result,
-- unshift(spellID, text, t), is the reverse, for a time picked on the drawn timeline: back to the
-- written order, or false when t is outside the part's chosen window.
function Timeline:OrderShift(encounterID, group)
    local Reference = CRT.TimelineReference
    -- the reference the Timeline shows for the group (ReferenceFor); its Order line, if it has one
    local entry = self:ReferenceFor(encounterID, group or "nh")
    local ref = entry and entry.ref.order and entry.ref or nil
    if not ref then
        return nil
    end
    local chosen = Reference.ResolveOrder(ref, self:Order(encounterID, group))
    if Reference.OrderKey(chosen) == Reference.OrderKey(ref.order.parts) then
        return nil
    end
    local move, _, unmove = Reference.PartMover(ref, chosen)
    local function partRow(spellID, text)
        local found
        for _, row in ipairs(ref.rows) do
            if row.part and spellID and spellID ~= 0 and CRT.TimelineLanes.RowSpell(row, encounterID) == spellID then
                found = row
                break
            end
        end
        if not found and type(text) == "string" then
            local lower = text:lower()
            for _, row in ipairs(ref.rows) do
                if row.part and lower:find(row.name:lower(), 1, true) then
                    found = row
                    break
                end
            end
        end
        return found
    end
    return function(spellID, text, t)
        local row = partRow(spellID, text)
        if not row then
            return t
        end
        return move(row, t)
    end, function(spellID, text, t)
        local row = partRow(spellID, text)
        if not row then
            return t
        end
        return unmove(row, t)
    end
end

-- The name of each group, as the dropdowns and messages show it.
Timeline.GROUP_NAMES = { nh = "Normal/Heroic", mythic = "Mythic" }

-- The difficulty group a difficultyID belongs to: Mythic (16) is "mythic", every other
-- difficulty (or none) is "nh" (Normal/Heroic).
function Timeline.DifficultyGroup(difficultyID)
    return difficultyID == 16 and "mythic" or "nh"
end

local groupOf = Timeline.DifficultyGroup

-- True when a pull belongs in the asked group; no group asks for every pull.
local function inGroup(pull, group)
    return group == nil or groupOf(pull.difficultyID) == group
end

-- Pull numbers: what the page shows as "Pull N" counts each boss's pulls on its own, Normal/Heroic and
-- Mythic apart, from 1. pull.number is given when the pull is saved, from the boss's counter for its group
-- (boss.counts[group], the last number given), so deleting or trimming pulls never renumbers the rest.
-- pull.id stays the store's own key, unique across bosses. A boss saved before numbers existed (no
-- counts) is numbered once, the first time it is read: its pulls are first copied to
-- timeline.pullNumberBackup[encounterID] ({ id, startedAt, difficultyID } each, in stored order), then
-- each group's pulls are numbered by start time, oldest first.

local function startOf(pull)
    return type(pull.startedAt) == "number" and pull.startedAt or 0
end

local function numberBoss(encounterID, boss)
    if type(boss) ~= "table" or type(boss.pulls) ~= "table" or type(boss.counts) == "table" then
        return boss
    end
    local db = tdb()
    -- the backup is only for recovery by hand (editing the SavedVariables file): no code reads it back
    db.pullNumberBackup = db.pullNumberBackup or {}
    if db.pullNumberBackup[encounterID] == nil then
        local copy = {}
        for i, p in ipairs(boss.pulls) do
            copy[i] = { id = p.id, startedAt = p.startedAt, difficultyID = p.difficultyID, number = p.number }
        end
        db.pullNumberBackup[encounterID] = copy
    end
    local counts, todo = {}, {}
    for _, p in ipairs(boss.pulls) do
        local group = groupOf(p.difficultyID)
        if type(p.number) == "number" then
            counts[group] = math.max(counts[group] or 0, p.number)
        else
            todo[#todo + 1] = p
        end
    end
    table.sort(todo, function(a, b)
        if startOf(a) ~= startOf(b) then
            return startOf(a) < startOf(b)
        end
        return (tonumber(a.id) or 0) < (tonumber(b.id) or 0)
    end)
    for _, p in ipairs(todo) do
        local group = groupOf(p.difficultyID)
        counts[group] = (counts[group] or 0) + 1
        p.number = counts[group]
    end
    boss.counts = counts
    return boss
end

-- The boss's saved table with its pulls numbered (see above), or nil.
local function bossOf(encounterID)
    return numberBoss(encounterID, tdb().bosses[encounterID])
end

-- The number a pull is shown by: its own count on its boss, else (a pull never saved) its id.
function Timeline.PullNumber(pull)
    return type(pull) == "table" and (pull.number or pull.id) or nil
end

-- Teams: each pull SavePull stores is stamped with the team it started with, as Season Stats and Tattlebot stamp
-- theirs: team (false when it wasn't a team raid) and teamName, CRT.Team's snapshot at its ENCOUNTER_START
-- (Team:PullIsTeam, Team:PullTeam); and recordedBy, the character that recorded it ("Name-Realm", shown without the
-- realm). Pulls saved before have none of these and read as Before teams. A pull's team key is the Team filter's
-- scope it is in (CRT_Core/TeamFilter.lua: "team" for Before teams, Pug, a team's name), or NO_TEAM for one outside
-- a raid group (in All only). The keep limit and the pull numbers are per team: a new pull drops only the oldest of
-- its own team's pulls on that boss and difficulty group, and a stamped pull is numbered from
-- boss.teamCounts[team key][group], so an alt's team never pushes out or renumbers another team's pulls. The first
-- team counted on a boss and group carries on from boss.counts (the pulls before teams); any other starts at 1.
-- boss.counts[group] still counts every pull (Timeline:PullCount) and numbers a pull with no stamp (no team check
-- loaded), as before. With no team check (or no Season Stats rule) loaded every pull has one key, as before.
-- Pulls kept per boss, difficulty group and team: the saved setting (timeline.keep) wins; its default in
-- CRT_Core/Core.lua (defaults load before this file) is the one place the number is written, and Timeline.KEEP is
-- that default, for a store with no setting saved. With neither (a harness with no defaults), nothing is dropped.
Timeline.KEEP = CRT.defaults and CRT.defaults.timeline and CRT.defaults.timeline.keep
local NO_TEAM = "" -- the team key of a pull outside a raid group

-- The team check (CRT.Team), read only here.
local function teamCheck()
    local Team = CRT.Team
    return Team
end

-- A pull's team key (see above).
local function teamKey(pull)
    local Team = teamCheck()
    if not (Team and Team.FilterKeyOf) then
        return NO_TEAM
    end
    return Team.FilterKeyOf(pull.team, pull.teamName) or NO_TEAM
end
Timeline.TeamKey = teamKey

-- Your character as "Name-Realm", or nil when the game gives no readable name.
local function playerKey()
    local readable = Timeline.readable -- the recording's, below
    if not (UnitFullName and readable) then
        return nil
    end
    local ok, name, realm = pcall(UnitFullName, "player")
    if not ok or not readable(name) or not readable(realm) or type(name) ~= "string" or name == "" then
        return nil
    end
    if type(realm) ~= "string" or realm == "" then
        realm = GetNormalizedRealmName and GetNormalizedRealmName() or nil
        if not readable(realm) or type(realm) ~= "string" or realm == "" then
            return name
        end
    end
    return name .. "-" .. realm
end

-- Stamps a pull being saved with its team at the start and the character recording it; a stamp it has is kept.
local function stamp(pull)
    local Team = teamCheck()
    if pull.team == nil and Team and Team.PullIsTeam and Team.PullTeam then
        local okTeam, isTeam = pcall(Team.PullIsTeam, Team, pull.encounterID, pull.startedAt)
        local okName, name = pcall(Team.PullTeam, Team, pull.encounterID, pull.startedAt)
        if okTeam then
            pull.team = isTeam == true
            pull.teamName = okName and type(name) == "string" and name or nil
        end
    end
    if pull.recordedBy == nil then
        pull.recordedBy = playerKey()
    end
end

-- Saves a finished pull under its boss, stamps and numbers it, and keeps only the newest `keep` pulls of its team
-- and difficulty group for that boss (another group's or team's pulls are never dropped).
function Timeline:SavePull(pull)
    local db = tdb()
    -- the pull keeps its boss's season, so it shows with that season's bosses; a boss no pack knows takes
    -- the active season's
    local Bosses = CRT.Bosses
    local def = Bosses and Bosses.Get and Bosses:Get(pull.encounterID)
    local season = def and def.season or (Bosses and Bosses.Current and Bosses:Current() or {}).key
    if type(season) == "string" then
        pull.seasonKey = season
    end
    local boss = bossOf(pull.encounterID)
    if not boss then
        boss = { name = pull.name, pulls = {}, counts = {} }
        db.bosses[pull.encounterID] = boss
    end
    boss.name = pull.name or boss.name
    pull.id = db.nextId
    db.nextId = db.nextId + 1
    stamp(pull)
    local group = groupOf(pull.difficultyID)
    local key = teamKey(pull)
    local before = boss.counts[group] or 0
    boss.counts[group] = before + 1
    if pull.team == nil then
        pull.number = boss.counts[group]
    else
        boss.teamCounts = boss.teamCounts or {}
        local counts = boss.teamCounts[key] or {}
        boss.teamCounts[key] = counts
        if counts[group] == nil then
            -- the first team counted on this boss and group carries on from the pulls before teams (Pull 38 after
            -- 37, Alex 2026-12-18); every team after it starts at 1
            local first = true
            for _, other in pairs(boss.teamCounts) do
                if other ~= counts and other[group] ~= nil then
                    first = false
                end
            end
            counts[group] = first and before or 0
        end
        counts[group] = counts[group] + 1
        pull.number = counts[group]
    end
    boss.pulls[#boss.pulls + 1] = pull
    local function mine(p)
        return groupOf(p.difficultyID) == group and teamKey(p) == key
    end
    local inGroupCount = 0
    for _, p in ipairs(boss.pulls) do
        if mine(p) then
            inGroupCount = inGroupCount + 1
        end
    end
    local keep = db.keep or Timeline.KEEP or math.huge
    local i = 1
    while inGroupCount > keep and i <= #boss.pulls do
        if mine(boss.pulls[i]) then
            table.remove(boss.pulls, i)
            inGroupCount = inGroupCount - 1
        else
            i = i + 1
        end
    end
    callEach(self.saveListeners, pull)
    self:Fire()
    return pull.id
end

-- How many pulls a boss has had in a difficulty group: its counter (the last pull number given), which trimming
-- and deleting never lower; 0 for a boss with none.
function Timeline:PullCount(encounterID, group)
    local boss = bossOf(encounterID)
    return boss and boss.counts and boss.counts[group] or 0
end

-- Every boss with saved pulls, by name. With a group, count is that group's pull count (a boss
-- with pulls only in the other group is still listed, with count 0).
function Timeline:Bosses(group)
    local list = {}
    for encounterID, boss in pairs(tdb().bosses) do
        local count = #boss.pulls
        if group then
            count = 0
            for _, pull in ipairs(boss.pulls) do
                if inGroup(pull, group) then
                    count = count + 1
                end
            end
        end
        list[#list + 1] = { encounterID = encounterID, name = boss.name or "", count = count }
    end
    table.sort(list, function(a, b)
        if a.name ~= b.name then
            return a.name < b.name
        end
        return a.encounterID < b.encounterID
    end)
    return list
end

-- The season a pull belongs to when it has no seasonKey (saved before pulls were stamped): its boss's season.
-- Nil when there is no boss library (a module loaded on its own: every pull counts); false for a boss no pack knows.
local function bossSeason(encounterID)
    local Bosses = CRT.Bosses
    if not (Bosses and Bosses.Get) then
        return nil
    end
    local def = Bosses:Get(encounterID)
    return def and def.season or false
end

local function pullInSeason(pull, seasonKey, owner)
    if type(pull.seasonKey) == "string" and pull.seasonKey ~= "" then
        return pull.seasonKey == seasonKey
    end
    if owner == nil then
        return true
    end
    return owner == seasonKey
end

-- Whether a pull is in a scope of the Team filter ("all" or nil: every pull; "team": Before teams; a team's name),
-- by its team and teamName stamps (CRT_Core/TeamFilter.lua). With no team check loaded, every pull is.
function Timeline.InTeam(pull, scope)
    local Team = teamCheck()
    if scope == nil or scope == "all" or not (Team and Team.InFilter) then
        return true
    end
    return Team.InFilter(scope, pull.team, pull.teamName)
end

-- A boss's pulls, newest first; with a group, only that group's pulls. With a season key, only that
-- season's pulls: a pull's own seasonKey (its boss's season when saved), else (a pull saved before seasons
-- were stamped) its boss's season. With a team scope (Timeline.InTeam), only that team's pulls.
function Timeline:Pulls(encounterID, group, seasonKey, team)
    local list = {}
    local boss = bossOf(encounterID)
    if boss then
        local owner = seasonKey and bossSeason(encounterID)
        for i = #boss.pulls, 1, -1 do
            local pull = boss.pulls[i]
            if inGroup(pull, group) and (not seasonKey or pullInSeason(pull, seasonKey, owner)) and Timeline.InTeam(pull, team) then
                list[#list + 1] = pull
            end
        end
    end
    return list
end

-- The Recent pulls list's Team filter over a boss's pulls in a group and season: the scope in use for the key
-- picked (nil for none: tonight's team while it has pulls, else All), the dropdown's entries, and whether it shows
-- (pulls of two teams or more).
function Timeline:TeamFilter(encounterID, group, seasonKey, picked)
    local Team = teamCheck()
    if not (Team and Team.FilterPick) then
        return "all", {}, false
    end
    local pulls = self:Pulls(encounterID, group, seasonKey)
    return Team:FilterPick(picked, pulls), Team:FilterOptions(pulls), Team:FilterUseful(pulls)
end

-- Merging a team into another (Team:Merge, CRT_Core/TeamList.lua): every saved pull stamped with from's name is
-- stamped with into's (restamp, Team.Restamp, handed in by Team:Merge), as Tattlebot's and the Late Tracker's are. Pull
-- numbers stay as they were. Returns how many.
function Timeline:MergeTeam(from, into, restamp)
    if type(restamp) ~= "function" then
        return 0
    end
    local n = 0
    for _, boss in pairs(tdb().bosses or {}) do
        for _, pull in ipairs(type(boss) == "table" and boss.pulls or {}) do
            if restamp(pull, from, into) then
                n = n + 1
            end
        end
    end
    if n > 0 then
        self:Fire()
    end
    return n
end

do
    local Team = teamCheck()
    if Team and Team.OnTeamData then
        Team:OnTeamData({
            merge = function(from, into, restamp)
                return { timelinePulls = Timeline:MergeTeam(from, into, restamp) }
            end,
        })
    end
end

function Timeline:Pull(encounterID, id, seasonKey)
    local boss = bossOf(encounterID)
    if boss then
        local owner = seasonKey and bossSeason(encounterID)
        for _, pull in ipairs(boss.pulls) do
            if pull.id == id and (not seasonKey or pullInSeason(pull, seasonKey, owner)) then
                return pull
            end
        end
    end
end

function Timeline:DeleteBoss(encounterID)
    tdb().bosses[encounterID] = nil
    self:Fire()
end

-- The deaths of pull fromID (the newest pull when nil) and of the count - 1 pulls saved before it,
-- newest first, for drawing earlier pulls' deaths over the shown one. With a group, only that
-- group's pulls are counted and walked.
function Timeline:RecentDeaths(encounterID, count, fromID, group, seasonKey)
    local list = {}
    local boss = bossOf(encounterID)
    if not boss then
        return list
    end
    local owner = seasonKey and bossSeason(encounterID)
    local start = #boss.pulls
    if fromID then
        start = 0
        for i, pull in ipairs(boss.pulls) do
            if pull.id == fromID and (not seasonKey or pullInSeason(pull, seasonKey, owner)) then
                start = i
            end
        end
    end
    for i = start, 1, -1 do
        if #list >= count then
            break
        end
        local pull = boss.pulls[i]
        if inGroup(pull, group) and (not seasonKey or pullInSeason(pull, seasonKey, owner)) then
            list[#list + 1] = { pull = pull, deaths = pull.deaths or {} }
        end
    end
    return list
end

-- Keeps the deaths whose role is switched on (a death with role "NONE" is always kept), in time
-- order with deaths of unknown time last, and cuts to the first firstDeaths when that is above 0.
function Timeline.FilterDeaths(deaths, settings)
    local kept = {}
    for _, death in ipairs(deaths) do
        local role = death.role
        if role == nil or role == "NONE" or settings.roles[role] then
            kept[#kept + 1] = death
        end
    end
    table.sort(kept, function(a, b)
        if a.t == nil or b.t == nil then
            return a.t ~= nil and b.t == nil
        end
        return a.t < b.t
    end)
    local limit = settings.firstDeaths or 0
    if limit > 0 then
        for i = #kept, limit + 1, -1 do
            kept[i] = nil
        end
    end
    return kept
end

-- Recording ---------------------------------------------------------------------------------------

local READ_DELAY = 1 -- seconds after combat ends before reading, so the meter has the whole fight
local RETRY_DELAY = 2
local RETRIES = 5

local function enum(group, key, fallback)
    local e = Enum and Enum[group]
    return (e and e[key]) or fallback
end

-- The values from the game's documentation, used if the Enum table is missing.
local CURRENT = enum("DamageMeterSessionType", "Current", 1)
local DEATHS = enum("DamageMeterType", "Deaths", 9)
local ENCOUNTER = enum("EncounterTimelineEventSource", "Encounter", 0)
local FINISHED = enum("EncounterTimelineEventState", "Finished", 2)
local CANCELED = enum("EncounterTimelineEventState", "Canceled", 3)

-- False for a secret value, which can't be compared, used as a key or added up.
local function readable(v)
    if issecretvalue then
        local ok, secret = pcall(issecretvalue, v)
        if not ok or secret then
            return false
        end
    end
    return true
end
Timeline.readable = readable

-- Seconds to a tenth (Lua 5.1 has no math.round).
local function round1(x)
    return math.floor(x * 10 + 0.5) / 10
end

local current -- the pull being recorded: its fields plus startTime and pending = { [eventID] = { dur, spellID } }
local awaiting = {} -- ended pulls waiting for combat to end before their deaths are read
local unsaved = {} -- every ended pull not yet saved (waiting, in READ_DELAY or retrying)
local done = setmetatable({}, { __mode = "k" }) -- pulls already saved, so queued callbacks skip them

function Timeline:Recording()
    return current
end

local function inRaid()
    local ok, _, kind = pcall(GetInstanceInfo)
    return ok and kind == "raid"
end

-- Role of everyone in the group, by GUID and by name.
local function groupRoles()
    local byGuid, byName = {}, {}
    local units = {}
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            units[#units + 1] = "raid" .. i
        end
    else
        units[1] = "player"
        for i = 1, 4 do
            units[#units + 1] = "party" .. i
        end
    end
    for _, unit in ipairs(units) do
        local ok, role = pcall(UnitGroupRolesAssigned, unit)
        if ok and type(role) == "string" and readable(role) then
            local okGuid, guid = pcall(UnitGUID, unit)
            if okGuid and readable(guid) and guid then
                byGuid[guid] = role
            end
            local okName, name = pcall(UnitName, unit)
            if okName and type(name) == "string" and readable(name) then
                byName[name] = role
            end
        end
    end
    return byGuid, byName
end

-- The spell that killed a player: the first readable spell in their death recap (the game lists
-- recap events newest first, so the first is the killing blow), else the first spell the meter
-- marks as deadly, else 0.
local function killingBlow(recapID, sourceGUID)
    local ok, events = pcall(C_DeathRecap.GetRecapEvents, recapID)
    if ok and type(events) == "table" then
        for i = 1, #events do
            local id = events[i] and events[i].spellId
            if readable(id) and id and type(id) == "number" and id > 0 then
                return id
            end
        end
    end
    if readable(sourceGUID) and sourceGUID then
        local okSrc, src = pcall(C_DamageMeter.GetCombatSessionSourceFromType, CURRENT, DEATHS, sourceGUID)
        if okSrc and type(src) == "table" and type(src.combatSpells) == "table" then
            for _, spell in ipairs(src.combatSpells) do
                local id, deadly = spell.spellID, spell.isDeadly
                if readable(deadly) and deadly and readable(id) and id and type(id) == "number" then
                    return id
                end
            end
        end
    end
    return 0
end

-- A dead player's spec at the fight and the meter's spec icon (a file ID, 0 for none, so nil): the spec of
-- that icon, else your own spec read live, else the last spec the spec cache saw for the name (CRT.Groups:
-- a hello, an inspect). Nil for what isn't known. The meter's source has specIconID and isLocalPlayer
-- (Gethe live DamageMeterDocumentation.lua, both NeverSecret; Blizzard_DamageMeter draws specIconID as the
-- row's icon), still checked.
local function deathSpec(src, name)
    local icon = src.specIconID
    if not (readable(icon) and type(icon) == "number" and icon > 0) then
        icon = nil
    end
    local Groups = CRT.Groups
    if not Groups then
        return nil, icon
    end
    local function ask(fn, ...)
        if type(fn) ~= "function" then
            return nil
        end
        local ok, v = pcall(fn, ...)
        return ok and readable(v) and type(v) == "number" and v > 0 and v or nil
    end
    local spec = icon and ask(Groups.SpecOfIcon, icon)
    local mine = src.isLocalPlayer
    if not spec and readable(mine) and mine == true then
        spec = ask(Groups.PlayerSpecID)
    end
    if not spec and name then
        spec = ask(Groups.CachedSpec, name)
    end
    return spec, icon
end

-- The deaths in the meter's current session. The second return is true when a name or a time was
-- still secret.
local function readDeaths()
    local deaths, secret = {}, false
    local ok, session = pcall(C_DamageMeter.GetCombatSessionFromType, CURRENT, DEATHS)
    if not ok or type(session) ~= "table" or type(session.combatSources) ~= "table" then
        return deaths, false
    end
    local byGuid, byName = groupRoles()
    for _, src in ipairs(session.combatSources) do
        local recapID = src.deathRecapID
        if readable(recapID) and recapID and type(recapID) == "number" and recapID ~= 0 then
            local death = { recapID = recapID }
            local name = src.name
            if type(name) == "string" and readable(name) then
                death.name = name
            else
                secret = true
            end
            local class = src.classFilename
            if type(class) == "string" and readable(class) then
                death.class = class
            end
            local at = src.deathTimeSeconds
            if type(at) == "number" and readable(at) and at >= 0 then
                death.t = round1(at)
            else
                secret = true
            end
            local guid = src.sourceGUID
            local role = readable(guid) and guid and byGuid[guid]
            death.role = role or (death.name and byName[death.name]) or "NONE"
            death.spec, death.specIcon = deathSpec(src, death.name)
            death.spellID = killingBlow(recapID, guid)
            deaths[#deaths + 1] = death
        end
    end
    return deaths, secret
end

-- Saves an ended pull once. A saved pull ignores any timer or regen callback still queued for it.
local function save(pull)
    if done[pull] then
        return
    end
    done[pull] = true
    pull.startTime = nil
    pull.pending = nil
    for i, p in ipairs(awaiting) do
        if p == pull then
            table.remove(awaiting, i)
            break
        end
    end
    for i, p in ipairs(unsaved) do
        if p == pull then
            table.remove(unsaved, i)
            break
        end
    end
    Timeline:SavePull(pull)
end

-- Reads the deaths into the ended pull and saves it, trying again while values are still secret.
local function finish(pull, attempt)
    if done[pull] then
        return
    end
    local deaths, secret = readDeaths()
    pull.deaths = deaths -- kept as the last completed read, in case a new pull forces a save
    if secret and attempt < RETRIES then
        C_Timer.After(RETRY_DELAY, function()
            finish(pull, attempt + 1)
        end)
        return
    end
    save(pull)
end

local function scheduleRead(pull)
    C_Timer.After(READ_DELAY, function()
        finish(pull, 0)
    end)
end

-- Saves every ended pull still waiting for its death read, with the deaths of its last completed
-- read. Used when new combat starts, because the meter's current session then becomes the new
-- fight's.
local function saveUnsaved()
    for i = #unsaved, 1, -1 do
        if unsaved[i] then
            save(unsaved[i])
        end
    end
end

local function startPull(encounterID, name, difficultyID)
    saveUnsaved()
    current = nil
    if not tdb().record or not inRaid() or not readable(encounterID) or type(encounterID) ~= "number" then
        return
    end
    current = {
        encounterID = encounterID,
        name = readable(name) and name or nil,
        difficultyID = readable(difficultyID) and difficultyID or nil,
        startedAt = time(),
        startTime = GetTime(),
        pending = {},
        casts = {},
        deaths = {},
    }
end

local function endPull(encounterID, success)
    local pull = current
    if not pull or not readable(encounterID) or encounterID ~= pull.encounterID then
        return
    end
    current = nil
    pull.length = round1(GetTime() - pull.startTime)
    pull.kill = readable(success) and success == 1
    if pull.length < (tdb().minPull or 15) then
        return
    end
    unsaved[#unsaved + 1] = pull
    if InCombatLockdown() then
        awaiting[#awaiting + 1] = pull
    else
        scheduleRead(pull)
    end
end

local function eventState(eventID)
    local ok, state = pcall(C_EncounterTimeline.GetEventState, eventID)
    if ok and readable(state) and state ~= nil then
        return state
    end
end

-- The driver's OnEvent body, exposed so tests can drive it.
function Timeline.HandleEvent(event, ...)
    if event == "ENCOUNTER_START" then
        startPull(...)
    elseif event == "ENCOUNTER_END" then
        local encounterID, _, _, _, success = ...
        endPull(encounterID, success)
    elseif event == "PLAYER_REGEN_DISABLED" then
        saveUnsaved()
    elseif event == "PLAYER_REGEN_ENABLED" then
        local list = awaiting
        awaiting = {}
        for _, pull in ipairs(list) do
            scheduleRead(pull)
        end
    elseif current then
        local pending = current.pending
        if event == "ENCOUNTER_TIMELINE_EVENT_ADDED" then
            local info = ...
            if type(info) == "table" and info.source == ENCOUNTER and info.id ~= nil then
                local spell = info.spellID
                pending[info.id] = { dur = info.duration, spellID = readable(spell) and spell or 0 }
            end
        elseif event == "ENCOUNTER_TIMELINE_EVENT_STATE_CHANGED" then
            local eventID = ...
            local entry = pending[eventID]
            if entry then
                local state = eventState(eventID)
                if state == FINISHED then
                    local casts = current.casts
                    casts[#casts + 1] = { t = round1(GetTime() - current.startTime), dur = entry.dur, spellID = entry.spellID }
                    pending[eventID] = nil
                elseif state == CANCELED then
                    pending[eventID] = nil
                end
            end
        elseif event == "ENCOUNTER_TIMELINE_EVENT_REMOVED" then
            local eventID = ...
            pending[eventID] = nil
        end
    end
end

local driver = CreateFrame("Frame")
for _, event in ipairs({ "ENCOUNTER_START", "ENCOUNTER_END", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "ENCOUNTER_TIMELINE_EVENT_ADDED", "ENCOUNTER_TIMELINE_EVENT_STATE_CHANGED", "ENCOUNTER_TIMELINE_EVENT_REMOVED" }) do
    driver:RegisterEvent(event)
end
driver:SetScript("OnEvent", function(_, event, ...)
    Timeline.HandleEvent(event, ...)
end)
