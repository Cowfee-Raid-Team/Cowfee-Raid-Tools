local ADDON, CRT = ...

-- Your season (Season Stats > Your season): each character's own season, week by week, recorded on this PC only
-- (nothing is sent). The game's events come in through SeasonStats/RecapRecord.lua; the tab is
-- SeasonStats/RecapPage.lua. This file is the store and the sums, with no frames.
--
-- CRTRecapDB, its own account-wide saved variable (so CRTDB stays small):
--   version   the schema (SCHEMA); Migrate brings an older one up to date
--   chars     ["Name-Realm"] = {
--     slots     [inventory slot] = { id, ilvl, t }: what was worn there at the last read (t), to tell a new piece
--               from the same one
--     recv      { { t, id, ilvl, source, from, team }, ... }: items received lately and where from (drop, vault),
--               newest last, kept RECV_KEEP long and RECV_DAYS old, so a piece equipped later still knows its source;
--               the same item reported twice within DEDUPE seconds is one entry (the one naming where it came from kept)
--     seasons   [seasonKey] = { seen = { ["itemID:ilvl"] = true }, weeks = { [resetTime] = week } }
--     class     the character's class file ("MAGE"), kept when it records, for the All characters view's colours;
--               none on data saved before it was kept, until that character records again }
-- Times are the server's (GetServerTime). resetTime is the week's end: the time plus C_DateAndTime.GetSecondsUntilWeeklyReset() when it was recorded, rounded to
-- the minute (and to a saved week's end within SNAP seconds, so readings either side of a second agree). The game's own
-- reset, so each region's week ends where the game's does. A week:
--   ilvl, ilvlStart   the last and first equipped average item level read this week (GetAverageItemLevel)
--   items     { { t, slot, item, ilvl, prev, source, from, two, team }, ... }: each new piece worn (item its item
--             string, prev the item level it replaced, source one of SOURCES, from a boss or key when known, two for a
--             two-hander with the off hand empty, which counts as two slots, team a drop's team stamp)
--   kills     [difficultyID] = raid bosses killed; killList { { t, enc, diff, size, got, team }, ... } each kill, with
--             the group's size and how many drops you got from it (for luck)
--   bossDrops raid drops you got (only items Loot History would keep: its minimum quality, so luck compares like with
--             like); what a raider would expect from the same kills is worked out from Loot History when the tab
--             draws, never saved. dropList { { t, enc, team }, ... } each of them from version 2 on
--   teams     [team name] = true: the teams you raided with this week (a pull, a kill or a drop), from version 2 on
--   dungeons  { runs, keys, best, drops }: dungeons finished, keystones finished, the best key level, dungeon drops
--   vault     Great Vault rewards claimed
-- Teams (version 2 on): a kill, a raid drop and a drop's received entry and piece carry team, the team stamp: the
-- team's name (CRT.Team's at the pull, Team:PullTeam, as Season Stats stamps a pull), false outside a raid group (no
-- team: Raid Finder, a party, solo, and every dungeon drop) and none on what was saved before (Before teams, as Season
-- Stats' pulls from before teams). kills and bossDrops still count every one, so All reads as it did; a team's part is
-- the stamped entries, and Before teams' the counts less every stamped entry. Keystones, dungeons and the Great Vault
-- have no team: they show under All only.
-- The season a week belongs to is CRT's shipped season when it was recorded (CRT.Bosses:Shipped(), Alex 2026-12-18),
-- not a season picked on Start here, so every player's weeks land in the same season. Weeks are numbered by the
-- season's calendar (R:WeekNumber): week 1 is the reset week the season started in (the pack's starts, through
-- Bosses:SeasonStart), so a character first recorded in week 18 starts at week 18. A season with no start date, or
-- data from before it, is numbered from its first week with data instead.

local R = { listeners = {} }
CRT.SeasonRecap = R

local SCHEMA = 2
-- [version] = function(db) taking it to version + 1
local MIGRATIONS = {
    -- 1 to 2: team stamps begin. What was saved before keeps no team, which reads as Before teams: nothing to change.
    [1] = function() end,
}

R.WEEK = 7 * 86400
R.SOURCES = { "drop", "vault", "crafted", "upgrade", "other" } -- bottom to top in the chart's bars
R.SLOTS = 16 -- the slots the equipped item level averages over (Gear.SLOTS)
R.RECV_KEEP, R.RECV_DAYS = 40, 14
R.SNAP = 300
R.KILL_BEFORE, R.KILL_AFTER = 120, 1800 -- Loot History records this long around a kill are its drops
R.DROP_MATCH = 1800 -- a drop belongs to the newest kill of its boss this many seconds old at most
R.DEDUPE = 120 -- the same item reported twice this close together is one drop
-- The game's raid difficulty IDs (DifficultyID: Raid Finder, Normal, Heroic, Mythic), in the order they're listed
R.DIFFS = { 17, 14, 15, 16 }
R.CRAFTED_CONTEXT = 13 -- Enum.ItemCreationContext TradeSkill, an item string's itemContext
R.ALL, R.BEFORE = "all", "team" -- Season Stats' scopes (Stats.ALL, Stats.TEAM): every raid, and Before teams
R.ALL_CHARS = "*all" -- the Character pick for All characters (a "Name-Realm" never starts with *)

local function secret(v)
    return issecretvalue and issecretvalue(v) or false
end
R.Secret = secret

local function number(v)
    return not secret(v) and type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- Now, on the server's clock (GetServerTime), else the PC's.
function R.Now()
    if GetServerTime then
        local ok, t = pcall(GetServerTime)
        if ok and number(t) then
            return t
        end
    end
    return time()
end

-- Store --------------------------------------------------------------------------------------------------------------

function R:Migrate()
    CRTRecapDB = type(CRTRecapDB) == "table" and CRTRecapDB or {}
    local d = CRTRecapDB
    d.version = tonumber(d.version) or SCHEMA
    while d.version < SCHEMA do
        if MIGRATIONS[d.version] then
            MIGRATIONS[d.version](d)
        end
        d.version = d.version + 1
    end
    d.chars = type(d.chars) == "table" and d.chars or {}
    return d
end

local function db()
    if type(CRTRecapDB) ~= "table" or type(CRTRecapDB.chars) ~= "table" then
        return R:Migrate()
    end
    return CRTRecapDB
end

function R:OnChange(fn)
    self.listeners[#self.listeners + 1] = fn
end

function R:Fire()
    for _, fn in ipairs(self.listeners) do
        local ok, err = pcall(fn)
        if not ok and geterrorhandler then
            geterrorhandler()(err)
        end
    end
end

-- Teams -------------------------------------------------------------------------------------------------------------

-- The team stamp for a raid boss: the team its pull started with (CRT.Team's snapshot, Team:PullTeam), false out of a
-- raid group (no team), nil with no team check loaded.
function R.TeamAt(enc)
    local Team = CRT.Team
    if not (Team and Team.PullTeam) then
        return nil
    end
    local ok, name = pcall(Team.PullTeam, Team, number(enc) and enc or nil, nil)
    if not ok then
        return nil
    end
    return type(name) == "string" and name or false
end

-- Tonight's team in a raid group (Team:TeamNow), else nil.
function R.TeamNow()
    local Team = CRT.Team
    if not (Team and Team.TeamNow) then
        return nil
    end
    local ok, name = pcall(Team.TeamNow, Team)
    return ok and type(name) == "string" and name or nil
end

-- The scope a team's name counts in (Season Stats' Stats.ScopeOf: Before teams for the built-in Team or a team
-- removed since).
local function scopeOf(name)
    local Stats = CRT.SeasonStats
    if Stats and Stats.ScopeOf then
        return Stats.ScopeOf(name)
    end
    return name
end

-- Whether an entry with a team stamp is in a scope: everything in All; no stamp (saved before teams) in Before teams;
-- false (no team) in All only; a name in its team's scope.
function R.InScope(scope, stamp)
    if scope == nil or scope == R.ALL then
        return true
    end
    if stamp == nil then
        return scope == R.BEFORE
    end
    if type(stamp) ~= "string" then
        return false
    end
    return scopeOf(stamp) == scope
end

-- Your character as "Name-Realm", or nil before the game knows it.
function R.Me()
    local okN, name = pcall(UnitName, "player")
    if not okN or secret(name) or type(name) ~= "string" or name == "" then
        return nil
    end
    local realm = GetNormalizedRealmName and GetNormalizedRealmName()
    if type(realm) ~= "string" or realm == "" then
        return nil
    end
    return name .. "-" .. realm
end

-- Your class file (UnitClass's second value, "MAGE"), or nil.
local function myClass()
    if not UnitClass then
        return nil
    end
    local ok, _, file = pcall(UnitClass, "player")
    return ok and not secret(file) and type(file) == "string" and file ~= "" and file or nil
end

-- A character's record (yours when key is nil), made when create. Yours keeps your class (class), for the All
-- characters view's colours.
function R:Char(key, create)
    local mine = key == nil
    key = key or R.Me()
    if not key then
        return nil
    end
    local chars = db().chars
    if not chars[key] and create then
        chars[key] = { slots = {}, recv = {}, seasons = {} }
    end
    local c = chars[key]
    if c then
        c.slots, c.recv, c.seasons = c.slots or {}, c.recv or {}, c.seasons or {}
        if mine and create and c.class == nil then
            c.class = myClass()
        end
    end
    return c
end

function R.SeasonKey()
    local def = CRT.Bosses and CRT.Bosses.Shipped and CRT.Bosses:Shipped()
    return def and def.key or nil
end

function R:SeasonOf(char, seasonKey, create)
    seasonKey = seasonKey or R.SeasonKey()
    if not (char and seasonKey) then
        return nil
    end
    if not char.seasons[seasonKey] and create then
        char.seasons[seasonKey] = { seen = {}, weeks = {} }
    end
    local s = char.seasons[seasonKey]
    if s then
        s.seen, s.weeks = s.seen or {}, s.weeks or {}
    end
    return s
end

-- The week's end for a moment and the seconds left to the reset then, rounded to the minute, or a saved week's end
-- within SNAP seconds of it.
function R.WeekKey(now, left, weeks)
    local key = math.floor((now + left) / 60 + 0.5) * 60
    for k in pairs(weeks or {}) do
        if math.abs(k - key) <= R.SNAP then
            return k
        end
    end
    return key
end

-- Seconds to the game's weekly reset, or nil when the game can't say.
function R.SecondsLeft()
    if not (C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset) then
        return nil
    end
    local ok, left = pcall(C_DateAndTime.GetSecondsUntilWeeklyReset)
    if not ok or not number(left) or left < 0 then
        return nil
    end
    return left
end

local function newWeek()
    return { items = {}, kills = {}, killList = {}, dropList = {}, bossDrops = 0, dungeons = { runs = 0, keys = 0, best = 0, drops = 0 }, vault = 0 }
end

-- This week's table for your character in the current season (made when create), the character and the season.
-- Nothing is made while the game can't say when the week ends, or who you are.
function R:Week(create)
    local left = R.SecondsLeft()
    if not (left and R.Me() and R.SeasonKey()) then
        return nil
    end
    local char = self:Char(nil, create)
    local season = self:SeasonOf(char, nil, create)
    if not season then
        return nil
    end
    local key = R.WeekKey(R.Now(), left, season.weeks)
    if not season.weeks[key] and create then
        season.weeks[key] = newWeek()
    end
    local w = season.weeks[key]
    if w then
        w.items, w.kills, w.killList, w.dropList = w.items or {}, w.kills or {}, w.killList or {}, w.dropList or {}
        w.dungeons = w.dungeons or { runs = 0, keys = 0, best = 0, drops = 0 }
        w.bossDrops, w.vault = w.bossDrops or 0, w.vault or 0
    end
    return w, char, season, key
end

-- Recording ----------------------------------------------------------------------------------------------------------

-- The equipped average item level read now: the week keeps its first and its last.
function R:SetIlvl(v)
    if not number(v) or v <= 0 then
        return false
    end
    local w = self:Week(true)
    if not w then
        return false
    end
    v = math.floor(v * 100 + 0.5) / 100
    w.ilvlStart = w.ilvlStart or v
    if w.ilvl ~= v then
        w.ilvl = v
        self:Fire()
    end
    return true
end

-- An item received (at item level ilvl when known) and where from, so the piece knows its source when it is worn. The
-- same item reported again within DEDUPE seconds (a boss's loot event and its loot toast) is the same entry: it only
-- fills in where it came from (and its team, a name over none or false) when the first report didn't say.
function R:Receive(itemID, source, from, ilvl, team)
    local char = number(itemID) and self:Char(nil, true)
    if not char then
        return
    end
    local now = R.Now()
    local list = char.recv
    for i = #list, 1, -1 do
        local e = list[i]
        if e.id == itemID and now - (e.t or 0) <= R.DEDUPE then
            e.from = e.from or from
            e.ilvl = e.ilvl or (number(ilvl) and ilvl or nil)
            if team ~= nil and type(e.team) ~= "string" then
                e.team = team
            end
            return
        end
    end
    list[#list + 1] = { t = now, id = itemID, ilvl = number(ilvl) and ilvl or nil, source = source, from = from, team = team }
    while #list > R.RECV_KEEP or (list[1] and now - (list[1].t or 0) > R.RECV_DAYS * 86400) do
        table.remove(list, 1)
    end
end

-- The newest received entry for a piece, taken off the list: its source, from and team, or nil. When the slot held the same
-- item (old), only an entry received after the slot's last read, or at the piece's own item level, is a new copy;
-- an older one is the copy already worn, so the piece is an upgrade of it.
function R:TakeReceived(char, p, old)
    local list = char and char.recv or {}
    for i = #list, 1, -1 do
        local e = list[i]
        if e.id == p.id then
            local fresh = not (old and old.id == p.id) or (e.t or 0) > (old.t or 0) or (e.ilvl ~= nil and e.ilvl == p.ilvl)
            if fresh then
                table.remove(list, i)
                return e.source, e.from, e.team
            end
        end
    end
    return nil
end

-- Whether an item string is a crafted item's: its crafter's GUID is set, or its item context is TradeSkill (the
-- ItemLink page, warcraft.wiki.gg: item:itemID:enchantID:gem1:gem2:gem3:gem4:suffixID:uniqueID:linkLevel:
-- specializationID:modifiersMask:itemContext:numBonusIDs[:bonusIDs]:numModifiers[:type:value]:relic1NumBonusIDs[:ids]:
-- relic2...:relic3...:crafterGUID:extraEnchantID).
function R.IsCrafted(itemString)
    if secret(itemString) or type(itemString) ~= "string" or not itemString:match("^item:%d") then
        return false
    end
    local f = {}
    for field in (itemString .. ":"):gmatch("([^:]*):") do
        f[#f + 1] = field
    end
    -- f[1] is "item", so itemContext is f[13]
    if tonumber(f[13] or "") == R.CRAFTED_CONTEXT then
        return true
    end
    -- the crafter's GUID comes after the counted lists; it is the only field that is a player's GUID, so any field
    -- after itemContext that reads as one is it (counting the lists would go wrong on one odd count)
    for i = 14, #f do
        if f[i]:match("^Player%-") then
            return true
        end
    end
    return false
end

-- Where a newly worn piece came from: what it was received as, else an upgrade of the piece it replaced (the same item
-- at a higher item level), else crafted, else other.
function R:SourceFor(char, p, old)
    local source, from, team = self:TakeReceived(char, p, old)
    if source then
        return source, from, team
    end
    if old and old.id == p.id and p.ilvl > (old.ilvl or 0) then
        return "upgrade"
    end
    if R.IsCrafted(p.itemString) then
        return "crafted"
    end
    return "other"
end

-- Whether a piece takes both hands (the gear engine's Gear.TWO_HAND_LOCS by its equip location).
function R.TwoHanded(p)
    local Gear = CRT.Gear
    if not (Gear and Gear.EquipLoc and Gear.TWO_HAND_LOCS) then
        return false
    end
    local ok, loc = pcall(Gear.EquipLoc, p)
    return ok and type(loc) == "string" and Gear.TWO_HAND_LOCS[loc] == true or false
end

-- Your worn pieces read now (Gear:MineAll(): { slot, id, itemString, ilvl }): a piece that isn't what was worn in its
-- slot before (another item, or the same at a higher item level) and that this season hasn't seen worn is new gear
-- this week. A slot never read before only remembers its piece, so the first read of a character adds nothing. A piece
-- whose item level isn't loaded yet waits for the next read. Returns how many pieces were new.
function R:Scan(pieces)
    local w, char, season = self:Week(true)
    if not w then
        return 0
    end
    local added, now = 0, R.Now()
    local offHand = false
    for _, p in ipairs(type(pieces) == "table" and pieces or {}) do
        offHand = offHand or (type(p) == "table" and p.slot == 17)
    end
    for _, p in ipairs(type(pieces) == "table" and pieces or {}) do
        if type(p) == "table" and number(p.slot) and number(p.id) and number(p.ilvl) then
            local old = char.slots[p.slot]
            local key = p.id .. ":" .. math.floor(p.ilvl)
            if old and not season.seen[key] and (old.id ~= p.id or p.ilvl > (old.ilvl or 0)) then
                local source, from, team = self:SourceFor(char, p, old)
                w.items[#w.items + 1] = { t = now, slot = p.slot, item = type(p.itemString) == "string" and p.itemString or ("item:" .. p.id),
                    ilvl = p.ilvl, prev = old.ilvl, source = source, from = from, two = (p.slot == 16 and not offHand and R.TwoHanded(p)) or nil,
                    team = team }
                added = added + 1
            end
            season.seen[key] = true
            if old and number(old.id) and number(old.ilvl) then
                season.seen[old.id .. ":" .. math.floor(old.ilvl)] = true
            end
            char.slots[p.slot] = { id = p.id, ilvl = p.ilvl, t = now }
        end
    end
    if added > 0 then
        self:Fire()
    end
    return added
end

-- Notes a team you raided with this week (a name; none or false notes nothing).
function R:MarkTeam(name, w)
    if type(name) ~= "string" or name == "" then
        return false
    end
    w = w or self:Week(true)
    if not w then
        return false
    end
    w.teams = type(w.teams) == "table" and w.teams or {}
    if w.teams[name] then
        return false
    end
    w.teams[name] = true
    return true
end

-- A raid boss killed: counted by difficulty, with the group's size for luck and the team it was killed with.
function R:AddKill(enc, diff, size)
    local w = self:Week(true)
    if not (w and number(enc) and number(diff)) then
        return false
    end
    local team = R.TeamAt(enc)
    w.kills[diff] = (w.kills[diff] or 0) + 1
    w.killList[#w.killList + 1] = { t = R.Now(), enc = enc, diff = diff, size = number(size) and size > 0 and size or 1, got = 0, team = team }
    self:MarkTeam(team, w)
    self:Fire()
    return true
end

-- The newest kill of a boss in a week at most DROP_MATCH seconds before now, or nil.
local function killFor(w, enc, now)
    for i = #(w and w.killList or {}), 1, -1 do
        local k = w.killList[i]
        if k.enc == enc and now - (k.t or 0) <= R.DROP_MATCH then
            return k
        end
    end
    return nil
end

-- A raid drop's team: the kill's it came from, else the boss's pull's (TeamAt).
local function dropTeam(w, enc, now)
    local k = killFor(w, enc, now)
    if k then
        return k.team
    end
    return R.TeamAt(enc)
end

local lastDrop = {} -- itemID -> time, this session: the same item from two events is one drop

-- An item you got from a boss (kind "raid") or in a dungeon (kind "dungeon": a boss or a keystone's chest). A raid
-- drop counts for the newest kill of its boss (for luck). from is where it came from, shown with the piece; ilvl the
-- item's level when known. counts false: only remember where it came from (an item below Loot History's quality).
function R:AddDrop(kind, enc, itemID, from, ilvl, counts)
    if not number(itemID) then
        return false
    end
    local now = R.Now()
    if counts == false then
        self:Receive(itemID, "drop", from, ilvl, kind == "raid" and dropTeam(self:Week(false), enc, now) or false)
        return false
    end
    if lastDrop[itemID] and now - lastDrop[itemID] <= R.DEDUPE then
        return false
    end
    local w = self:Week(true)
    if not w then
        return false
    end
    lastDrop[itemID] = now
    local team = false
    if kind == "raid" then
        w.bossDrops = w.bossDrops + 1
        local k = killFor(w, enc, now)
        if k then
            k.got = (k.got or 0) + 1
        end
        team = dropTeam(w, enc, now)
        w.dropList[#w.dropList + 1] = { t = now, enc = number(enc) and enc or nil, team = team }
        self:MarkTeam(team, w)
    else
        w.dungeons.drops = (w.dungeons.drops or 0) + 1
    end
    self:Receive(itemID, "drop", from, ilvl, team)
    self:Fire()
    return true
end

-- A keystone finished at a level; a dungeon finished through the Dungeon Finder (level nil).
function R:AddRun(level)
    local w = self:Week(true)
    if not w then
        return false
    end
    local d = w.dungeons
    d.runs = (d.runs or 0) + 1
    if number(level) and level > 0 then
        d.keys = (d.keys or 0) + 1
        d.best = math.max(d.best or 0, level)
    end
    self:Fire()
    return true
end

-- A Great Vault reward claimed, with the items it gave.
function R:AddVault(itemIDs)
    local w = self:Week(true)
    if not w then
        return false
    end
    w.vault = w.vault + 1
    for _, id in ipairs(type(itemIDs) == "table" and itemIDs or {}) do
        self:Receive(id, "vault")
    end
    self:Fire()
    return true
end

-- Reading ------------------------------------------------------------------------------------------------------------

-- A character's class file ("MAGE"), saved with its data when it last recorded, or nil (data from before it was kept).
function R:ClassOf(key)
    local c = key and db().chars[key]
    return type(c) == "table" and type(c.class) == "string" and c.class or nil
end

-- The characters with any season recorded: yours first, then by name.
function R:Characters()
    local me, out = R.Me(), {}
    for key, c in pairs(db().chars) do
        if type(c) == "table" and type(c.seasons) == "table" and next(c.seasons) and key ~= me then
            out[#out + 1] = key
        end
    end
    table.sort(out)
    local mine = me and db().chars[me]
    if mine and type(mine.seasons) == "table" and next(mine.seasons) then
        table.insert(out, 1, me)
    end
    return out
end

-- A character's seasons with weeks (any character's for R.ALL_CHARS): the current season first, then the newest by
-- the packs' order.
function R:SeasonsOf(key)
    local keys = key == R.ALL_CHARS and self:Characters() or { key }
    local out, seen = {}, {}
    for _, k in ipairs(keys) do
        local c = k and db().chars[k]
        for s, rec in pairs(type(c) == "table" and type(c.seasons) == "table" and c.seasons or {}) do
            if not seen[s] and type(rec) == "table" and type(rec.weeks) == "table" and next(rec.weeks) then
                seen[s] = true
                out[#out + 1] = s
            end
        end
    end
    local current = R.SeasonKey()
    local B = CRT.Bosses
    local function order(s)
        local def = B and B.seasons and B.seasons[s]
        return def and def.order or 0
    end
    table.sort(out, function(a, b)
        if (a == current) ~= (b == current) then
            return a == current
        end
        if order(a) ~= order(b) then
            return order(a) > order(b)
        end
        return a < b
    end)
    return out
end

-- Deleting a season ----------------------------------------------------------------------------------------------------
-- Nothing is ever cleared by itself: a player deletes one character's season with the tab's Delete season, and Undo
-- puts it back.

-- Whether a character has weeks in a season (never for R.ALL_CHARS: a season is deleted one character at a time).
function R:HasSeason(key, seasonKey)
    local c = key and seasonKey and key ~= R.ALL_CHARS and db().chars[key]
    local s = type(c) == "table" and type(c.seasons) == "table" and c.seasons[seasonKey]
    return type(s) == "table" and type(s.weeks) == "table" and next(s.weeks) ~= nil
end

-- Takes one character's season out (its weeks and the pieces it has seen); its other seasons, its last worn gear
-- and every other character stay. Returns the table taken, as it was, for RestoreSeason; nil when there was none.
function R:TakeSeason(key, seasonKey)
    local c = key and seasonKey and db().chars[key]
    local s = type(c) == "table" and type(c.seasons) == "table" and c.seasons[seasonKey]
    if not s then
        return nil
    end
    c.seasons[seasonKey] = nil
    self:Fire()
    return s
end

-- Puts back what TakeSeason took, the same table. Weeks recorded in that season since are kept with it.
function R:RestoreSeason(key, seasonKey, rec)
    if not (key and seasonKey) or type(rec) ~= "table" then
        return false
    end
    local chars = db().chars
    local c = chars[key]
    if type(c) ~= "table" then
        c = { slots = {}, recv = {}, seasons = {} }
        chars[key] = c
    end
    c.seasons = type(c.seasons) == "table" and c.seasons or {}
    local since = c.seasons[seasonKey]
    c.seasons[seasonKey] = rec
    if type(since) == "table" and since ~= rec then
        rec.weeks, rec.seen = rec.weeks or {}, rec.seen or {}
        for k, w in pairs(type(since.weeks) == "table" and since.weeks or {}) do
            if rec.weeks[k] == nil then
                rec.weeks[k] = w
            end
        end
        for k, v in pairs(type(since.seen) == "table" and since.seen or {}) do
            rec.seen[k] = rec.seen[k] or v
        end
    end
    self:Fire()
    return true
end

-- Loot History's records by "encounterID-difficultyID": { time, ... } (read through its own accessors), or nil when
-- Loot History isn't loaded.
function R.LootIndex()
    local Loot = CRT.Loot
    if not (Loot and Loot.Each and Loot.R) then
        return nil
    end
    local F = Loot.R
    local idx = {}
    local ok = pcall(Loot.Each, Loot, function(rec)
        local k = tostring(rec[F.ENC]) .. "-" .. tostring(rec[F.DIFF])
        idx[k] = idx[k] or {}
        local list = idx[k]
        list[#list + 1] = rec[F.TIME]
    end)
    return ok and idx or nil
end

-- Luck over a list of weeks: your raid drops against what a raider would expect from the same kills (the items Loot
-- History saw the group get at each kill over the group's size). Only kills Loot History has records for count.
-- { value (nil with no such kill), got, expected, kills (counted), all (every kill), weeks = { [week] = expected } }.
-- scope: only the kills in it (R.InScope), every kill for none or All. Only read: nothing is saved while the tab draws.
-- Loot History's items at one kill (its records within KILL_BEFORE and KILL_AFTER of it).
local function itemsAt(k, idx)
    local n = 0
    for _, t in ipairs(idx and idx[k.enc .. "-" .. k.diff] or {}) do
        if type(t) == "number" and t >= k.t - R.KILL_BEFORE and t <= k.t + R.KILL_AFTER then
            n = n + 1
        end
    end
    return n
end

function R.Luck(weeks, idx, scope)
    local out = { got = 0, expected = 0, kills = 0, all = 0, weeks = {} }
    for _, w in ipairs(weeks) do
        local expected = 0
        for _, k in ipairs(w.killList or {}) do
            local n = R.InScope(scope, k.team) and itemsAt(k, idx)
            out.all = out.all + (n and 1 or 0)
            if n and n > 0 then
                expected = expected + n / math.max(k.size or 1, 1)
                out.got = out.got + (k.got or 0)
                out.kills = out.kills + 1
            end
        end
        out.weeks[w] = expected
        out.expected = out.expected + expected
    end
    out.value = out.expected > 0 and out.got / out.expected or nil
    return out
end

-- The raid kills of a week as "8 H, 3 M" (Raid Finder, Normal, Heroic, Mythic order), "" when none.
function R.KillsText(kills, letters)
    local parts = {}
    for _, d in ipairs(R.DIFFS) do
        local n = kills and kills[d]
        if n and n > 0 then
            parts[#parts + 1] = n .. " " .. (letters[d] or "?")
        end
    end
    return table.concat(parts, ", ")
end

-- A saved week's number (weekKey its end, a time) in a season. By the season's calendar: week 1 ends a week after the
-- season's first reset day (Bosses:SeasonStart, local noon that day), so the number is the whole weeks from that day to
-- the week's end, rounded to the nearest (DST and the snap to a saved week move it by hours, never a week). When the
-- season has no start date, or firstKey (the first week with data, the week itself when nil) ends before week 1 does,
-- weeks are numbered 1, 2, ... from firstKey instead. Every view numbers its weeks with this.
function R:WeekNumber(seasonKey, weekKey, firstKey)
    firstKey = firstKey or weekKey
    if not (number(weekKey) and number(firstKey)) then
        return 1
    end
    local B = CRT.Bosses
    local start
    if seasonKey and B and B.SeasonStart then
        local ok, t = pcall(B.SeasonStart, B, seasonKey)
        start = ok and number(t) and t or nil
    end
    local function calendar(k)
        return math.floor((k - start) / R.WEEK + 0.5)
    end
    if start and calendar(firstKey) >= 1 then
        return calendar(weekKey)
    end
    return 1 + math.floor((weekKey - firstKey) / R.WEEK + 0.5)
end

local function sum(t)
    local n = 0
    for _, v in pairs(t or {}) do
        n = n + (tonumber(v) or 0)
    end
    return n
end

-- A piece's share of the equipped item level: what it added over the piece it replaced, over the 16 slots.
function R.PieceGain(item)
    if not (number(item.ilvl) and number(item.prev)) or item.ilvl <= item.prev then
        return 0
    end
    -- a two-hander with the off hand empty counts twice in the equipped average
    return (item.ilvl - item.prev) * (item.two and 2 or 1) / R.SLOTS
end

-- A character's season to draw: { weeks = { row, ... } oldest first, now, since (from the first week with data), effort,
-- luck, best } or nil with nothing recorded. A row: { n (week number, R:WeekNumber), reset, week, ilvl, base (the item level it started from: the week
-- before's last, or its own first), gain, bySource = { [source] = item levels }, kills, bosses, keys, best, runs,
-- drops, vault, items }.
-- scope: Season Stats' Team filter (Stats:Scope: "all", "team" for Before teams, or a team's scope). None or All is the
-- whole season; a team's is split (R.Split). key R.ALL_CHARS is every character's (R:ViewAll).
function R:View(key, seasonKey, scope)
    if key == R.ALL_CHARS then
        return self:ViewAll(seasonKey, scope)
    end
    local c = key and db().chars[key]
    local s = c and type(c.seasons) == "table" and c.seasons[seasonKey]
    if not (s and type(s.weeks) == "table" and next(s.weeks)) then
        return nil
    end
    local keys = {}
    for k in pairs(s.weeks) do
        keys[#keys + 1] = k
    end
    table.sort(keys)
    local out = { weeks = {}, effort = { kills = {}, bosses = 0, keys = 0, best = 0, runs = 0, vault = 0, drops = 0, dungeonDrops = 0 } }
    local e, prevIlvl, list = out.effort, nil, {}
    for _, k in ipairs(keys) do
        local w = s.weeks[k]
        list[#list + 1] = w
        local d = w.dungeons or {}
        local row = { n = self:WeekNumber(seasonKey, k, keys[1]), reset = k, week = w, ilvl = w.ilvl, kills = w.kills or {},
            bosses = sum(w.kills), keys = d.keys or 0, best = d.best or 0, runs = d.runs or 0, vault = w.vault or 0,
            drops = (w.bossDrops or 0) + (d.drops or 0), items = w.items or {}, bySource = {} }
        row.base = prevIlvl or w.ilvlStart
        if row.ilvl and row.base then
            row.gain = row.ilvl - row.base
        end
        for _, item in ipairs(row.items) do
            local src = item.source or "other"
            row.bySource[src] = (row.bySource[src] or 0) + R.PieceGain(item)
        end
        for diff, n in pairs(row.kills) do
            e.kills[diff] = (e.kills[diff] or 0) + n
        end
        e.bosses, e.keys, e.runs = e.bosses + row.bosses, e.keys + row.keys, e.runs + row.runs
        e.best, e.vault, e.drops = math.max(e.best, row.best), e.vault + row.vault, e.drops + row.drops
        e.dungeonDrops = e.dungeonDrops + (d.drops or 0)
        if row.ilvl then
            prevIlvl = row.ilvl
            out.now = row.ilvl
        end
        if not out.best or (row.gain or 0) > (out.best.gain or 0) then
            out.best = (row.gain or 0) > 0 and row or out.best
        end
        out.weeks[#out.weeks + 1] = row
    end
    local first = out.weeks[1]
    local start = first.week.ilvlStart or first.ilvl
    if out.now and start then
        out.since = out.now - start
    end
    out.luck = R.Luck(list, R.LootIndex())
    for _, row in ipairs(out.weeks) do
        row.raidAvg = out.luck.weeks[row.week]
    end
    if scope ~= nil and scope ~= R.ALL then
        return R.Split(out, scope)
    end
    return out
end

-- Whether a week counts in a team's scope: a kill, a raid drop or a team noted in it is the team's; for Before teams, a
-- kill or raid drop counted with no stamp (saved before teams) or a dropped piece with none.
local function weekIn(w, scope, part)
    if part.bosses > 0 or part.drops > 0 then
        return true
    end
    for _, k in ipairs(w.killList or {}) do
        if R.InScope(scope, k.team) then
            return true
        end
    end
    for name in pairs(type(w.teams) == "table" and w.teams or {}) do
        if R.InScope(scope, name) then
            return true
        end
    end
    return #part.items > 0
end

-- A week's part in a team's scope: { kills = { [diff] = n }, bosses, drops (raid drops), items (the dropped pieces) }.
-- A team's: its stamped kills, drops and pieces. Before teams' also has the counts less every stamped entry, and the
-- dropped pieces with no stamp (a stamp of a team removed since reads as Before teams too).
local function weekPart(w, scope)
    local part = { kills = {}, bosses = 0, drops = 0, items = {} }
    local stamped = {}
    for _, k in ipairs(w.killList or {}) do
        if k.team ~= nil then
            stamped[k.diff] = (stamped[k.diff] or 0) + 1
        end
        if k.team ~= nil and R.InScope(scope, k.team) then
            part.kills[k.diff] = (part.kills[k.diff] or 0) + 1
        end
    end
    local stampedDrops = 0
    for _, d in ipairs(w.dropList or {}) do
        if d.team ~= nil then
            stampedDrops = stampedDrops + 1
            part.drops = part.drops + (R.InScope(scope, d.team) and 1 or 0)
        end
    end
    if scope == R.BEFORE then
        for diff, n in pairs(w.kills or {}) do
            local left = (tonumber(n) or 0) - (stamped[diff] or 0)
            if left > 0 then
                part.kills[diff] = (part.kills[diff] or 0) + left
            end
        end
        part.drops = part.drops + math.max(0, (w.bossDrops or 0) - stampedDrops)
    end
    part.bosses = sum(part.kills)
    for _, item in ipairs(w.items or {}) do
        if item.source == "drop" and R.InScope(scope, item.team) then
            part.items[#part.items + 1] = item
        end
    end
    return part
end

-- The season in a team's scope ("Everything split"): only the weeks raided with the team (week numbers stay the
-- season's), each with only that team's kills, raid drops and dropped pieces, its bar only those pieces' item levels
-- (row.split: no Other for the rest); effort is bosses and raid drops, luck only the team's kills. Keystones, dungeons
-- and the Great Vault have no team: zeros, with out.split so the tab says so. now is the last such week's item level,
-- since what the team's drops added (the bars' sum), best the week they added most.
function R.Split(all, scope)
    local out = { weeks = {}, split = true, scope = scope, effort = { kills = {}, bosses = 0, keys = 0, best = 0, runs = 0, vault = 0, drops = 0, dungeonDrops = 0 } }
    local e, list = out.effort, {}
    for _, src in ipairs(all.weeks) do
        local w = src.week
        local part = weekPart(w, scope)
        if weekIn(w, scope, part) then
            local row = { n = src.n, reset = src.reset, week = w, ilvl = src.ilvl, base = src.base, gain = src.gain, split = true,
                kills = part.kills, bosses = part.bosses, keys = 0, best = 0, runs = 0, vault = 0, drops = part.drops, items = part.items,
                bySource = { drop = 0 } }
            for _, item in ipairs(part.items) do
                row.bySource.drop = row.bySource.drop + R.PieceGain(item)
            end
            row.teamGain = 0
            for _, seg in ipairs(R.BarSegments(row)) do
                row.teamGain = row.teamGain + (seg.to - seg.from)
            end
            for diff, n in pairs(row.kills) do
                e.kills[diff] = (e.kills[diff] or 0) + n
            end
            e.bosses, e.drops = e.bosses + row.bosses, e.drops + row.drops
            if row.ilvl then
                out.now = row.ilvl
            end
            out.since = (out.since or 0) + row.teamGain
            if row.teamGain > 0 and (not out.best or row.teamGain > out.best.teamGain) then
                out.best = row
            end
            list[#list + 1] = w
            out.weeks[#out.weeks + 1] = row
        end
    end
    if #out.weeks == 0 then
        return nil
    end
    out.luck = R.Luck(list, R.LootIndex(), scope)
    for _, row in ipairs(out.weeks) do
        row.raidAvg = out.luck.weeks[row.week]
    end
    return out
end

-- The teams a character raided with in a season (the names stamped on its weeks; any character's for R.ALL_CHARS),
-- sorted; for the Team dropdown.
function R:TeamsOf(key, seasonKey)
    local seen, out = {}, {}
    local function add(name)
        if type(name) == "string" and not seen[name] then
            seen[name] = true
            out[#out + 1] = name
        end
    end
    for _, ck in ipairs(key == R.ALL_CHARS and self:Characters() or { key }) do
        local c = ck and db().chars[ck]
        local s = type(c) == "table" and type(c.seasons) == "table" and c.seasons[seasonKey]
        for _, w in pairs(type(s) == "table" and type(s.weeks) == "table" and s.weeks or {}) do
            for name in pairs(type(w.teams) == "table" and w.teams or {}) do
                add(name)
            end
            for _, k in ipairs(w.killList or {}) do
                add(k.team)
            end
        end
    end
    table.sort(out)
    return out
end

-- All characters -------------------------------------------------------------------------------------------------------

-- Every character's season in one (the Character pick All characters), in a Team scope as R:View: { all = true,
-- chars = { { key, class, view, now, since }, ... } (each character with weeks in the scope, yours first), weeks (every
-- character's rows, each with row.char its key), effort (summed; best the highest key), luck (summed: every
-- character's drops against its own kills), now and nowChar (the highest current item level and whose), best and
-- bestChar (the week that rose most, and whose: a team's drops in a team's view), first and cols (the first and last
-- week's numbers), split } or nil when no character has weeks in it. Item level never sums: each character keeps its
-- own line. Each row is numbered again (row.n, R:WeekNumber) with the first week any character has as the fallback's
-- week 1, so a week is the same week on every line.
function R:ViewAll(seasonKey, scope)
    local out = { all = true, chars = {}, weeks = {}, cols = 0,
        effort = { kills = {}, bosses = 0, keys = 0, best = 0, runs = 0, vault = 0, drops = 0, dungeonDrops = 0 },
        luck = { got = 0, expected = 0, kills = 0, all = 0, weeks = {} } }
    local first
    for _, key in ipairs(self:Characters()) do
        local v = self:View(key, seasonKey, scope)
        if v then
            out.chars[#out.chars + 1] = { key = key, class = self:ClassOf(key), view = v, now = v.now, since = v.since }
            out.split = out.split or v.split
            for _, row in ipairs(v.weeks) do
                first = math.min(first or row.reset, row.reset)
            end
        end
    end
    if #out.chars == 0 then
        return nil
    end
    local e, luck = out.effort, out.luck
    for _, ch in ipairs(out.chars) do
        local v = ch.view
        for _, row in ipairs(v.weeks) do
            row.n = self:WeekNumber(seasonKey, row.reset, first)
            row.char = ch.key
            out.cols = math.max(out.cols, row.n)
            out.first = math.min(out.first or row.n, row.n)
            out.weeks[#out.weeks + 1] = row
        end
        local ve = v.effort
        for diff, n in pairs(ve.kills) do
            e.kills[diff] = (e.kills[diff] or 0) + n
        end
        for _, f in ipairs({ "bosses", "keys", "runs", "vault", "drops", "dungeonDrops" }) do
            e[f] = e[f] + (ve[f] or 0)
        end
        e.best = math.max(e.best, ve.best or 0)
        for _, f in ipairs({ "got", "expected", "kills", "all" }) do
            luck[f] = luck[f] + (v.luck[f] or 0)
        end
        if v.now and (not out.now or v.now > out.now) then
            out.now, out.nowChar = v.now, ch
        end
        local b = v.best
        local gain = b and (v.split and b.teamGain or b.gain) or 0
        if b and gain > 0 and (not out.best or gain > out.bestGain) then
            out.best, out.bestChar, out.bestGain = b, ch, gain
        end
    end
    luck.value = luck.expected > 0 and luck.got / luck.expected or nil
    return out
end

-- A week's bar: the item levels it rose by (from its base to its last reading), split by source in SOURCES order:
-- { { source, from, to }, ... } bottom to top, empty when it didn't rise. Each source's share is what its pieces added
-- (PieceGain), scaled down when they add up to more than the rise; any rise they don't explain is other, except on a
-- team's split row (only its pieces show).
function R.BarSegments(row)
    local out = {}
    if not (row.ilvl and row.base) or row.ilvl <= row.base then
        return out
    end
    local rise = row.ilvl - row.base
    local total = 0
    for _, src in ipairs(R.SOURCES) do
        total = total + (row.bySource[src] or 0)
    end
    local scale = total > rise and rise / total or 1
    local y = row.base
    for _, src in ipairs(R.SOURCES) do
        local part = (row.bySource[src] or 0) * scale
        if src == "other" and total * scale < rise and not row.split then
            part = part + (rise - total * scale)
        end
        if part > 0 then
            out[#out + 1] = { source = src, from = y, to = y + part }
            y = y + part
        end
    end
    return out
end
