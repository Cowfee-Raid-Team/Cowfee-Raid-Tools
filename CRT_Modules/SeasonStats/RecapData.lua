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
--     recv      { { t, id, ilvl, source, from }, ... }: items received lately and where from (drop, vault), newest
--               last, kept RECV_KEEP long and RECV_DAYS old, so a piece equipped later still knows its source; the same
--               item reported twice within DEDUPE seconds is one entry (the one naming where it came from kept)
--     seasons   [seasonKey] = { seen = { ["itemID:ilvl"] = true }, weeks = { [resetTime] = week } } }
-- Times are the server's (GetServerTime). resetTime is the week's end: the time plus C_DateAndTime.GetSecondsUntilWeeklyReset() when it was recorded, rounded to
-- the minute (and to a saved week's end within SNAP seconds, so readings either side of a second agree). The game's own
-- reset, so each region's week ends where the game's does. A week:
--   ilvl, ilvlStart   the last and first equipped average item level read this week (GetAverageItemLevel)
--   items     { { t, slot, item, ilvl, prev, source, from, two }, ... }: each new piece worn (item its item string, prev
--             the item level it replaced, source one of SOURCES, from a boss or key when known, two for a two-hander
--             with the off hand empty, which counts as two slots)
--   kills     [difficultyID] = raid bosses killed; killList { { t, enc, diff, size, got }, ... } each kill, with the
--             group's size and how many drops you got from it (for luck)
--   bossDrops raid drops you got (only items Loot History would keep: its minimum quality, so luck compares like with
--             like); what a raider would expect from the same kills is worked out from Loot History when the tab
--             draws, never saved
--   dungeons  { runs, keys, best, drops }: dungeons finished, keystones finished, the best key level, dungeon drops
--   vault     Great Vault rewards claimed
-- The season a week belongs to is CRT's shipped season when it was recorded (CRT.Bosses:Shipped(), Alex 2026-12-18),
-- not a season picked on Start here, so every player's weeks land in the same season. Week 1 is the first
-- week of the season this character has data for: the packs hold no season start date.

local R = { listeners = {} }
CRT.SeasonRecap = R

local SCHEMA = 1
local MIGRATIONS = {} -- [version] = function(db) taking it to version + 1; none yet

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

function R:Char(key, create)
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
    return { items = {}, kills = {}, killList = {}, bossDrops = 0, dungeons = { runs = 0, keys = 0, best = 0, drops = 0 }, vault = 0 }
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
        w.items, w.kills, w.killList = w.items or {}, w.kills or {}, w.killList or {}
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
-- fills in where it came from when the first report didn't say.
function R:Receive(itemID, source, from, ilvl)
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
            return
        end
    end
    list[#list + 1] = { t = now, id = itemID, ilvl = number(ilvl) and ilvl or nil, source = source, from = from }
    while #list > R.RECV_KEEP or (list[1] and now - (list[1].t or 0) > R.RECV_DAYS * 86400) do
        table.remove(list, 1)
    end
end

-- The newest received entry for a piece, taken off the list: its source and from, or nil. When the slot held the same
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
                return e.source, e.from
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
    local source, from = self:TakeReceived(char, p, old)
    if source then
        return source, from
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
                local source, from = self:SourceFor(char, p, old)
                w.items[#w.items + 1] = { t = now, slot = p.slot, item = type(p.itemString) == "string" and p.itemString or ("item:" .. p.id),
                    ilvl = p.ilvl, prev = old.ilvl, source = source, from = from, two = (p.slot == 16 and not offHand and R.TwoHanded(p)) or nil }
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

-- A raid boss killed: counted by difficulty, with the group's size for luck.
function R:AddKill(enc, diff, size)
    local w = self:Week(true)
    if not (w and number(enc) and number(diff)) then
        return false
    end
    w.kills[diff] = (w.kills[diff] or 0) + 1
    w.killList[#w.killList + 1] = { t = R.Now(), enc = enc, diff = diff, size = number(size) and size > 0 and size or 1, got = 0 }
    self:Fire()
    return true
end

local lastDrop = {} -- itemID -> time, this session: the same item from two events is one drop

-- An item you got from a boss (kind "raid") or in a dungeon (kind "dungeon": a boss or a keystone's chest). A raid
-- drop counts for the newest kill of its boss (for luck). from is where it came from, shown with the piece; ilvl the
-- item's level when known. counts false: only remember where it came from (an item below Loot History's quality).
function R:AddDrop(kind, enc, itemID, from, ilvl, counts)
    if not number(itemID) then
        return false
    end
    if counts == false then
        self:Receive(itemID, "drop", from, ilvl)
        return false
    end
    local now = R.Now()
    if lastDrop[itemID] and now - lastDrop[itemID] <= R.DEDUPE then
        return false
    end
    local w = self:Week(true)
    if not w then
        return false
    end
    lastDrop[itemID] = now
    if kind == "raid" then
        w.bossDrops = w.bossDrops + 1
        for i = #w.killList, 1, -1 do
            local k = w.killList[i]
            if k.enc == enc and now - k.t <= R.DROP_MATCH then
                k.got = (k.got or 0) + 1
                break
            end
        end
    else
        w.dungeons.drops = (w.dungeons.drops or 0) + 1
    end
    self:Receive(itemID, "drop", from, ilvl)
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

-- A character's seasons with weeks: the current season first, then the newest by the packs' order.
function R:SeasonsOf(key)
    local c = key and db().chars[key]
    local out = {}
    for s, rec in pairs(c and c.seasons or {}) do
        if type(rec) == "table" and type(rec.weeks) == "table" and next(rec.weeks) then
            out[#out + 1] = s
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

-- Whether a character has weeks in a season.
function R:HasSeason(key, seasonKey)
    local c = key and seasonKey and db().chars[key]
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
-- Only read: nothing is saved while the tab draws.
function R.Luck(weeks, idx)
    local out = { got = 0, expected = 0, kills = 0, all = 0, weeks = {} }
    for _, w in ipairs(weeks) do
        local expected = 0
        for _, k in ipairs(w.killList or {}) do
            out.all = out.all + 1
            local n = 0
            for _, t in ipairs(idx and idx[k.enc .. "-" .. k.diff] or {}) do
                if type(t) == "number" and t >= k.t - R.KILL_BEFORE and t <= k.t + R.KILL_AFTER then
                    n = n + 1
                end
            end
            if n > 0 then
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

-- A character's season to draw: { weeks = { row, ... } oldest first, now, since, effort, luck, best } or nil with
-- nothing recorded. A row: { n (week number), reset, week, ilvl, base (the item level it started from: the week
-- before's last, or its own first), gain, bySource = { [source] = item levels }, kills, bosses, keys, best, runs,
-- drops, vault, items }.
function R:View(key, seasonKey)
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
        local row = { n = 1 + math.floor((k - keys[1]) / R.WEEK + 0.5), reset = k, week = w, ilvl = w.ilvl, kills = w.kills or {},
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
    return out
end

-- A week's bar: the item levels it rose by (from its base to its last reading), split by source in SOURCES order:
-- { { source, from, to }, ... } bottom to top, empty when it didn't rise. Each source's share is what its pieces added
-- (PieceGain), scaled down when they add up to more than the rise; any rise they don't explain is other.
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
        if src == "other" and total * scale < rise then
            part = part + (rise - total * scale)
        end
        if part > 0 then
            out[#out + 1] = { source = src, from = y, to = y + part }
            y = y + part
        end
    end
    return out
end
