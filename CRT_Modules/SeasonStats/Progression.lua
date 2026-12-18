local ADDON, CRT = ...

-- Season Stats > Progression's data and sending (CRT.SeasonProgress; the tab is SeasonStats/ProgressionPage.lua): the
-- raid leader's plan for a season and team, how many pulls (low to high) and raid nights each boss should take, and
-- the team's real pulls and nights to first kill beside it, from the Season Stats counters (SeasonStats/Data.lua) or
-- from first kills typed in from the logs.
--
-- Saved long term, under CRTDB.longTerm.progression (defaults in CRT_Core/Core.lua; never declared for the season
-- purge, so a finished or archived season keeps its plans):
--   own[seasonKey][team]     your own plan
--   shared[seasonKey][team]  { plan, from, at }: the last plan the raid leader or an assist sent (from: their name
--                            without realm, at: time() it arrived). Read-only.
--   use[seasonKey][team]     "own" while you look at your own plan though the team's exists; a new plan from the
--                            leader clears it, so the team's shows again
-- team is the Team filter's key (Stats:Scope: "all", "team" for Before teams, or a team's name); a received plan's
-- team goes through Prog.TeamKey, so a look-alike spelling lands on your own team and a team you don't have keeps its
-- name (the tab then shows it beside your kills from all raids).
--   plan = { weeks, perWeek, groups = { [group] = { startWeek, bosses, kills, order } }, sent }
--     bosses[encounterID] = { low, high, nights }   the plan for a boss; low = high is a single estimate
--     kills[encounterID]  = { at, pulls, nights }   a first kill typed in from the logs: at is KILL_HOUR on the day
--                                                   typed, pulls and nights optional. It wins over what CRT recorded
--                                                   for that boss (Prog.Actual).
--     order = { encounterID, ... }                  the order the team does the bosses in (Prog.Ordered); missing
--                                                   or partial, the rest follow in the season's route order
-- weeks is the season's length (WEEKS_MIN to WEEKS_MAX) and perWeek the raid nights a week (1 to 7), shared by the
-- difficulties. Each difficulty group (Stats.GROUPS: nh, mythic) has its own bosses, kills and startWeek, the week its
-- plan starts (START_WEEK by default: Heroic 1, Mythic 3). perWeek may be missing until set: its default is the Late
-- Tracker schedule's ticked days, else 2. sent, on your own plan only, is { hash, at, team } of the last send. A plan
-- saved before there were groups (bosses on the plan itself, and a start field) is the Mythic plan from week 1
-- (Prog.GroupPlan); editing it copies its bosses into groups.mythic and leaves the old fields as they were, unread.
--
-- The season's first day is season data (Bosses:SeasonStart, the season pack's starts), not part of the plan; a
-- season without it starts on the team's first pull night this season (else the season's first pull, else today).
-- On the axis, night 1 is the first raid night of that week: a date maps to week (days since start, by 7) * perWeek +
-- its slot among the week's raid nights, the schedule's ticked days counted from start's weekday when there are
-- perWeek of them, else perWeek nights spread over the week; an off-schedule date goes to the nearest slot, a date
-- before start to night 1.
--
-- Sending (raid leader or assist, in a group, out of combat): addon messages under PREFIX through CRT.Comm
-- (CRT_Core/Comm.lua: queue, throttle, encounter lockdown), "<seasonKey>|<team>|<hash>|<part>|<total>|<text>", text a
-- part of Prog.Serialise's plan text and hash its fingerprint (Comm.Fingerprint), so a damaged plan is dropped. Only a
-- plan from the leader or an assist is kept. Game calls (warcraft.wiki.gg): C_ChatInfo.RegisterAddonMessagePrefix,
-- CHAT_MSG_ADDON, Ambiguate, UnitName, InCombatLockdown, FormatShortDate (Blizzard_SharedXML/TimeUtil.lua, read
-- 2026-12-18: FormatShortDate(day, month, year), in the locale's SHORTDATE order).

local Stats = CRT.SeasonStats
local Prog = { listeners = {} }
CRT.SeasonProgress = Prog

local TEXT = CRT.Locale("SeasonStats.Progression", {
    what = "the progression plan", locked = "Progression plans",
    received = "%s sent the progression plan for %s, %s. See Season Stats > Progression.",
    damaged = "A progression plan from %s arrived damaged. Ask them to send it again.",
    unreadable = "A progression plan from %s could not be read.",
    sent = "Sent the progression plan for %s to the group.",
    noGroup = "Join a group to send the plan.",
    notLead = "Only the raid leader or an assist can send the plan.",
    combat = "You can't send the plan during combat.",
    pickTeam = "Pick a team in Team to send its plan.",
    nothing = "There is no plan to send yet. Edit plan first.",
    editLead = "Only the raid leader or an assist can edit the plan while you're in a group.",
})
Prog.TEXT = TEXT

Prog.PREFIX = "CRTProg1"
Prog.WEEKS_MIN, Prog.WEEKS_MAX, Prog.WEEKS = 4, 40, 16
Prog.PER_WEEK_MAX, Prog.PER_WEEK = 7, 2
Prog.MAX_PULLS, Prog.MAX_NIGHTS = 9999, 99
Prog.OWN = "own"
Prog.START_WEEK = { nh = 1, mythic = 3 } -- the week a difficulty's plan starts, by default
Prog.LEGACY_GROUP = "mythic" -- a plan from before the groups is this group's, from week 1
Prog.KILL_HOUR = 20 -- an entered kill's time on the day typed
Prog.KILL_EARLY_DAYS = 7 -- a first kill may be dated at most this many days before the season's start (regions differ)
Prog.MAX_ID_DIGITS = 9 -- a received encounter ID has 1 to this many digits
Prog.RECEIVED_SLACK_DAYS = 1 -- a received kill may be this many days after today (the sender's day rolled over first)
local CHUNK = 150 -- plan text per message, leaving room for the season key and team name in 255
local MAX_PARTS = 40
local DAY = 86400

if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    C_ChatInfo.RegisterAddonMessagePrefix(Prog.PREFIX)
end

-- Saved data -------------------------------------------------------------------------------------------------------

local function pdb()
    local lt = CRT.db.longTerm
    if type(lt) ~= "table" then
        lt = {}
        CRT.db.longTerm = lt
    end
    local p = lt.progression
    if type(p) ~= "table" then
        p = {}
        lt.progression = p
    end
    for _, k in ipairs({ "own", "shared", "use" }) do
        if type(p[k]) ~= "table" then
            p[k] = {}
        end
    end
    return p
end
Prog.DB = pdb

-- t[seasonKey][team], made when make is set
local function at(t, seasonKey, team, make)
    if seasonKey == nil or team == nil then
        return nil
    end
    local s = t[seasonKey]
    if type(s) ~= "table" then
        if not make then
            return nil
        end
        s = {}
        t[seasonKey] = s
    end
    return s
end

function Prog:OnChange(fn)
    self.listeners[#self.listeners + 1] = fn
end

function Prog:Fire()
    for _, fn in ipairs(self.listeners) do
        local ok, err = pcall(fn)
        if not ok and geterrorhandler then
            geterrorhandler()(err)
        end
    end
end

function Prog:Own(seasonKey, team)
    local s = at(pdb().own, seasonKey, team)
    return s and s[team] or nil
end

function Prog:Shared(seasonKey, team)
    local s = at(pdb().shared, seasonKey, team)
    return s and s[team] or nil
end

function Prog:Use(seasonKey, team)
    local s = at(pdb().use, seasonKey, team)
    return s and s[team] or nil
end

-- "own" to look at your own plan though the team's exists; anything else the team's.
function Prog:SetUse(seasonKey, team, use)
    local s = at(pdb().use, seasonKey, team, true)
    if s then
        s[team] = (use == Prog.OWN) and Prog.OWN or nil
    end
    self:Fire()
end

-- The plan shown for a season and team, and where it is from: "own", "team" (the received one, with its record) or
-- nil (none yet).
function Prog:InUse(seasonKey, team)
    local own, shared = self:Own(seasonKey, team), self:Shared(seasonKey, team)
    if own and (self:Use(seasonKey, team) == Prog.OWN or not shared) then
        return own, "own"
    end
    if shared and type(shared.plan) == "table" then
        return shared.plan, "team", shared
    end
    return nil
end

local function whole(v, low, high)
    v = tonumber(v)
    if not v then
        return nil
    end
    v = math.floor(v + 0.5)
    return math.max(low, math.min(high, v))
end

local function tableOr(t)
    return type(t) == "table" and t or {}
end

-- One difficulty's part of a plan, read only: { startWeek, bosses, kills } (the plan's own tables). A plan with no
-- groups (saved before them, or a v1 text) is the Mythic plan from week 1; a group not set yet is empty from its
-- START_WEEK. startWeek stays within the plan's weeks.
function Prog.GroupPlan(plan, group)
    plan = tableOr(plan)
    local weeks = whole(plan.weeks, Prog.WEEKS_MIN, Prog.WEEKS_MAX) or Prog.WEEKS
    local sw, bosses, kills, order = Prog.START_WEEK[group] or 1, {}, {}, {}
    if type(plan.groups) == "table" then
        local g = plan.groups[group]
        if type(g) == "table" then
            sw = whole(g.startWeek, 1, Prog.WEEKS_MAX) or sw
            bosses, kills = tableOr(g.bosses), tableOr(g.kills)
            order = Prog.CleanOrder(g.order)
        end
    elseif group == Prog.LEGACY_GROUP then
        sw, bosses = 1, tableOr(plan.bosses)
    end
    return { startWeek = math.min(sw, weeks), bosses = bosses, kills = kills, order = order }
end

-- A boss order as saved or received, kept to whole encounter IDs, each once.
function Prog.CleanOrder(list)
    local out, seen = {}, {}
    for _, id in ipairs(tableOr(list)) do
        id = tonumber(id)
        if id and id >= 1 and id == math.floor(id) and not seen[id] then
            seen[id] = true
            out[#out + 1] = id
        end
    end
    return out
end

-- The season route's rows (any list of { encounterID, ... }) in a boss order: the bosses the order names first, in
-- its order, then the rest in the route's order. A boss the order names that isn't in the route is left out.
function Prog.Ordered(rows, order)
    local byID, out, used = {}, {}, {}
    for _, r in ipairs(rows) do
        byID[r.encounterID] = r
    end
    for _, id in ipairs(order or {}) do
        local r = byID[id]
        if r and not used[id] then
            used[id] = true
            out[#out + 1] = r
        end
    end
    for _, r in ipairs(rows) do
        if not used[r.encounterID] then
            out[#out + 1] = r
        end
    end
    return out
end

-- One difficulty's part of a plan to change, made when missing. A plan from before the groups gets them first: its
-- bosses become the Mythic plan's, from week 1.
function Prog.EditGroup(plan, group)
    if type(plan.groups) ~= "table" then
        local bosses = {}
        for id, b in pairs(tableOr(plan.bosses)) do
            if type(b) == "table" then
                bosses[id] = { low = b.low, high = b.high, nights = b.nights }
            end
        end
        plan.groups = { [Prog.LEGACY_GROUP] = { startWeek = 1, bosses = bosses, kills = {} } }
    end
    local g = plan.groups[group]
    if type(g) ~= "table" then
        g = { startWeek = Prog.START_WEEK[group] or 1 }
        plan.groups[group] = g
    end
    g.bosses, g.kills = tableOr(g.bosses), tableOr(g.kills)
    return g
end

local function copyPlan(p)
    local out = { weeks = p.weeks, perWeek = p.perWeek, groups = {} }
    for _, group in ipairs(Stats.GROUPS) do
        local gp = Prog.GroupPlan(p, group)
        local g = { startWeek = gp.startWeek, bosses = {}, kills = {} }
        for id, b in pairs(gp.bosses) do
            g.bosses[id] = { low = b.low, high = b.high, nights = b.nights }
        end
        for id, k in pairs(gp.kills) do
            g.kills[id] = { at = k.at, pulls = k.pulls, nights = k.nights }
        end
        if #gp.order > 0 then
            g.order = gp.order
        end
        out.groups[group] = g
    end
    return out
end

-- Your own plan for a season and team, made the first time from the plan shown (the team's, as a copy) or empty;
-- from then on it is the one shown.
function Prog:EnsureOwn(seasonKey, team)
    local own = self:Own(seasonKey, team)
    if own then
        if self:Shared(seasonKey, team) then
            at(pdb().use, seasonKey, team, true)[team] = Prog.OWN
        end
        return own
    end
    local shown = self:InUse(seasonKey, team)
    own = shown and copyPlan(shown) or { weeks = Prog.WEEKS, groups = {} }
    at(pdb().own, seasonKey, team, true)[team] = own
    if self:Shared(seasonKey, team) then
        at(pdb().use, seasonKey, team, true)[team] = Prog.OWN
    end
    return own
end

local function validKey(key)
    return type(key) == "string" and key:match("^%d%d%d%d%-%d%d%-%d%d$") ~= nil
end
Prog.ValidKey = validKey

-- Sets weeks or perWeek, or a difficulty's startWeek (group), on your own plan (made if missing).
function Prog:SetField(seasonKey, team, field, value, group)
    local own = self:EnsureOwn(seasonKey, team)
    if field == "weeks" then
        own.weeks = whole(value, Prog.WEEKS_MIN, Prog.WEEKS_MAX) or own.weeks
    elseif field == "perWeek" then
        own.perWeek = whole(value, 1, Prog.PER_WEEK_MAX) or own.perWeek
    elseif field == "startWeek" then
        local g = Prog.EditGroup(own, group or Prog.LEGACY_GROUP)
        g.startWeek = whole(value, 1, Prog.WEEKS_MAX) or g.startWeek
    end
    self:Fire()
end

-- One boss's values, made whole and in range: low at least 1, high at least low (one given alone stands for both),
-- nights at least 1 (1 when missing). No pulls: nil, no plan for that boss.
function Prog.BossValues(low, high, nights)
    low, high = whole(low, 1, Prog.MAX_PULLS), whole(high, 1, Prog.MAX_PULLS)
    nights = whole(nights, 1, Prog.MAX_NIGHTS)
    if not low and not high then
        return nil
    end
    low = low or high
    high = math.max(high or low, low)
    return { low = low, high = high, nights = nights or 1 }
end

-- Sets (or with no values clears) one boss's plan in a difficulty (group, Mythic when nil) of your own plan.
-- Returns the values kept.
function Prog:SetBoss(seasonKey, team, encounterID, low, high, nights, group)
    local g = Prog.EditGroup(self:EnsureOwn(seasonKey, team), group or Prog.LEGACY_GROUP)
    local v = Prog.BossValues(low, high, nights)
    g.bosses[encounterID] = v
    self:Fire()
    return v
end

-- Moves one boss a place up (dir -1) or down (dir 1) in a difficulty's boss order on your own plan. ids: the order
-- shown (every route boss, Prog.Ordered); the whole order is saved, so it stays as shown. Returns the new order.
function Prog:MoveBoss(seasonKey, team, group, ids, encounterID, dir)
    local list = Prog.CleanOrder(ids)
    local i
    for n, id in ipairs(list) do
        if id == encounterID then
            i = n
        end
    end
    local j = i and i + (dir or 0)
    if not (i and j >= 1 and j <= #list and j ~= i) then
        return list
    end
    list[i], list[j] = list[j], list[i]
    local g = Prog.EditGroup(self:EnsureOwn(seasonKey, team), group or Prog.LEGACY_GROUP)
    g.order = list
    self:Fire()
    return list
end

-- An entered kill made whole: { at, pulls (1 up, or nil), nights (1 up, or nil) }, or nil with no time.
function Prog.KillValues(when, pulls, nights)
    if type(when) ~= "number" then
        return nil
    end
    return { at = when, pulls = whole(pulls, 1, Prog.MAX_PULLS), nights = whole(nights, 1, Prog.MAX_NIGHTS) }
end

-- Sets (or with no time clears) one boss's entered first kill in a difficulty of your own plan. Returns it.
function Prog:SetKill(seasonKey, team, group, encounterID, when, pulls, nights)
    local g = Prog.EditGroup(self:EnsureOwn(seasonKey, team), group or Prog.LEGACY_GROUP)
    local k = Prog.KillValues(when, pulls, nights)
    g.kills[encounterID] = k
    self:Fire()
    return k
end

-- Dates --------------------------------------------------------------------------------------------------------------

local function dayTime(key, hour)
    if not validKey(key) then
        return nil
    end
    local y, m, d = key:match("^(%d+)%-(%d+)%-(%d+)$")
    y, m, d = tonumber(y), tonumber(m), tonumber(d)
    if m < 1 or m > 12 or d < 1 or d > 31 then
        return nil
    end
    local t = time({ year = y, month = m, day = d, hour = hour, min = 0, sec = 0 })
    -- a day that doesn't exist (2026-02-30) rolls over: not a date
    local back = t and date("*t", t)
    if not (back and back.year == y and back.month == m and back.day == d) then
        return nil
    end
    return t
end

-- A night key's time (noon that day), or nil.
function Prog.KeyTime(key)
    return dayTime(key, 12)
end

-- An entered kill's time: KILL_HOUR on the day of a night key, or nil.
function Prog.KillTime(key)
    return dayTime(key, Prog.KILL_HOUR)
end

-- Whole days from one night key to another (negative when to is earlier).
function Prog.DayDiff(from, to)
    local a, b = Prog.KeyTime(from), Prog.KeyTime(to)
    if not (a and b) then
        return nil
    end
    return math.floor((b - a) / DAY + 0.5)
end

function Prog.AddDays(key, n)
    local t = Prog.KeyTime(key)
    if not t then
        return key
    end
    local d = date("*t", t)
    return date("%Y-%m-%d", time({ year = d.year, month = d.month, day = d.day + n, hour = 12, min = 0, sec = 0 }))
end

-- The game's short date (FormatShortDate, two-digit year), else "2026-12-18".
function Prog.ShortDate(t)
    if type(t) ~= "number" then
        return ""
    end
    local d = date("*t", t)
    if FormatShortDate then
        local ok, s = pcall(FormatShortDate, d.day, d.month, d.year % 100)
        if ok and type(s) == "string" and s ~= "" then
            return s
        end
    end
    return date("%Y-%m-%d", t)
end

-- The order of day, month and year in the game's short date ("mdy" in the US, "dmy" with the European form), read
-- from FormatShortDate of a date whose parts all differ; "mdy" when it can't be read.
function Prog.DateOrder()
    if FormatShortDate then
        local ok, s = pcall(FormatShortDate, 23, 11, 99)
        if ok and type(s) == "string" then
            local pd, pm, py = s:find("23", 1, true), s:find("11", 1, true), s:find("99", 1, true)
            if pd and pm and py then
                local list = { { pd, "d" }, { pm, "m" }, { py, "y" } }
                table.sort(list, function(a, b)
                    return a[1] < b[1]
                end)
                return list[1][2] .. list[2][2] .. list[3][2]
            end
        end
    end
    return "mdy"
end

local function keyOf(y, m, d)
    if not (y and m and d) then
        return nil
    end
    if y < 100 then
        y = 2000 + y
    end
    local key = string.format("%04d-%02d-%02d", y, m, d)
    return Prog.KeyTime(key) and key or nil
end

-- Whether a first kill's day (a night key) can be: not after today, nor more than Prog.KILL_EARLY_DAYS before the
-- season's first day (earliest, a night key; nil when the season has none). slack: days after today still taken (a
-- received plan's sender may be a day ahead). Returns the key, or nil and why: "future" or "early".
function Prog.KillDay(key, earliest, slack)
    if key > date("%Y-%m-%d", time() + (slack or 0) * DAY) then
        return nil, "future"
    end
    local d = earliest and Prog.DayDiff(key, earliest)
    if d and d > Prog.KILL_EARLY_DAYS then
        return nil, "early"
    end
    return key
end

-- A typed first kill date as a night key, or nil and why ("bad", "future" or "early", Prog.KillDay; earliest: the
-- season's first day, or nil): the game's short date ("12/18/26", or day first with the European form), m/d/yy, a
-- year-first "2026-12-18", or day and month only (this year, or last year when that would be ahead of today).
function Prog.ParseDate(text, earliest)
    local key = Prog.ReadDate(text)
    if not key then
        return nil, "bad"
    end
    return Prog.KillDay(key, earliest)
end

-- A typed date as a night key, or nil (Prog.ParseDate without the kill's limits).
function Prog.ReadDate(text)
    if type(text) ~= "string" then
        return nil
    end
    text = text:gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" or not text:match("^[%d%s/%.%-]+$") then
        return nil
    end
    local n, lens = {}, {}
    for part in text:gmatch("%d+") do
        n[#n + 1] = tonumber(part)
        lens[#lens + 1] = #part
    end
    if #n == 3 and lens[1] == 4 then
        return keyOf(n[1], n[2], n[3])
    end
    if #n ~= 2 and #n ~= 3 then
        return nil
    end
    local function read(order)
        local v, i = {}, 0
        for c in order:gmatch("%a") do
            if c ~= "y" or #n == 3 then
                i = i + 1
                v[c] = n[i]
                if c == "y" and lens[i] ~= 2 and lens[i] ~= 4 then
                    return nil
                end
            end
        end
        if #n == 2 then
            local today = date("%Y-%m-%d", time())
            v.y = tonumber(today:sub(1, 4))
            local key = keyOf(v.y, v.m, v.d)
            if key and key > today then
                v.y = v.y - 1
            end
        end
        return keyOf(v.y, v.m, v.d)
    end
    return read(Prog.DateOrder()) or read("mdy")
end

-- Defaults -----------------------------------------------------------------------------------------------------------

-- The Late Tracker schedule's ticked weekdays (1 Sunday to 7 Saturday), in order.
function Prog.ScheduleDays()
    local Late = CRT.Late
    local s = Late and Late.Settings and Late:Settings()
    local out = {}
    for wday = 1, 7 do
        if type(s) == "table" and type(s.days) == "table" and s.days[wday] then
            out[#out + 1] = wday
        end
    end
    return out
end

function Prog.DefaultPerWeek()
    local n = #Prog.ScheduleDays()
    return n > 0 and n or Prog.PER_WEEK
end

-- The first pull of the season's route bosses in a scope, any difficulty, as a time, or nil.
local function firstPull(seasonKey, scope)
    local first
    for _, group in ipairs(Stats.GROUPS) do
        for _, row in ipairs(Stats:Rows(seasonKey, group, scope)) do
            local c = row.counters
            if c and type(c.first) == "number" then
                first = math.min(first or c.first, c.first)
            end
        end
    end
    return first
end

-- The first raid night when the season has no start date: the team's first pull night this season, else the season's
-- first pull (every raid), else today.
function Prog.DefaultStart(seasonKey, scope)
    local first = firstPull(seasonKey, scope) or firstPull(seasonKey, Stats.ALL)
    return Stats.NightKey(first or time())
end

-- The season's first day from its season pack (Bosses:SeasonStart) as a night key, or nil when it has none.
function Prog.SeasonStart(seasonKey)
    local B = CRT.Bosses
    local t = B and B.SeasonStart and B:SeasonStart(seasonKey)
    return type(t) == "number" and date("%Y-%m-%d", t) or nil
end

-- A plan with every field filled (plan nil gives the defaults with no bosses): weeks, perWeek, start (the season's
-- first day, else Prog.DefaultStart; startFrom "season" or "pulls") and groups[group] (Prog.GroupPlan).
function Prog.Effective(plan, seasonKey, scope)
    plan = type(plan) == "table" and plan or {}
    local start = Prog.SeasonStart(seasonKey)
    local eff = {
        weeks = whole(plan.weeks, Prog.WEEKS_MIN, Prog.WEEKS_MAX) or Prog.WEEKS,
        perWeek = whole(plan.perWeek, 1, Prog.PER_WEEK_MAX) or Prog.DefaultPerWeek(),
        start = start or Prog.DefaultStart(seasonKey, scope),
        startFrom = start and "season" or "pulls",
        groups = {},
    }
    for _, group in ipairs(Stats.GROUPS) do
        eff.groups[group] = Prog.GroupPlan(plan, group)
    end
    return eff
end

-- Nights on the axis ---------------------------------------------------------------------------------------------------

-- The day offsets (0 to 6, from start's weekday) of a week's perWeek raid nights: the schedule's days when there are
-- perWeek of them, else spread over the week.
function Prog.Slots(perWeek, start, days)
    local out = {}
    days = days or Prog.ScheduleDays()
    local t = Prog.KeyTime(start)
    if t and #days == perWeek then
        local w0 = date("*t", t).wday
        for i, wday in ipairs(days) do
            out[i] = (wday - w0) % 7
        end
        table.sort(out)
        return out
    end
    for i = 1, perWeek do
        out[i] = math.floor((i - 1) * 7 / perWeek)
    end
    return out
end

-- The night a date (a night key) falls on, 1 = the first raid night. eff: an Effective plan; slots: Prog.Slots.
function Prog.NightIndex(key, eff, slots)
    local d = Prog.DayDiff(eff.start, key)
    if not d then
        return nil
    end
    if d < 0 then
        return 1
    end
    local week, off = math.floor(d / 7), d % 7
    local best, gap = 1, nil
    for i, s in ipairs(slots) do
        local g = math.abs(off - s)
        if gap == nil or g < gap then
            best, gap = i, g
        end
    end
    return week * eff.perWeek + best
end

-- The date (a time, noon) of a night on the axis.
function Prog.NightTime(index, eff, slots)
    local t = Prog.KeyTime(eff.start)
    if not (t and index and index >= 1) then
        return nil
    end
    local week, slot = math.floor((index - 1) / eff.perWeek), (index - 1) % eff.perWeek + 1
    return Prog.KeyTime(Prog.AddDays(eff.start, week * 7 + (slots[slot] or 0)))
end

-- The rows ----------------------------------------------------------------------------------------------------------

-- Sorted runs of night indices, { { from, to }, ... }, joined where they touch.
local function runsOf(indices)
    table.sort(indices)
    local runs = {}
    for _, i in ipairs(indices) do
        local last = runs[#runs]
        if last and i <= last.to + 1 then
            last.to = math.max(last.to, i)
        else
            runs[#runs + 1] = { from = i, to = i }
        end
    end
    return runs
end
Prog.Runs = runsOf

-- The night keys with pulls in counters up to and including killKey (all with none), sorted, and their pulls.
local function nightsUpTo(c, killKey)
    local keys, pulls = {}, 0
    for key, night in pairs(type(c) == "table" and type(c.nights) == "table" and c.nights or {}) do
        if not killKey or key <= killKey then
            keys[#keys + 1] = key
            pulls = pulls + (type(night) == "table" and tonumber(night.pulls) or 0)
        end
    end
    table.sort(keys)
    return keys, pulls
end

-- The recorded first kill's time in counters, or nil.
local function recordedKill(c)
    if type(c) == "table" and (c.kills or 0) > 0 and c.firstKillPull ~= nil and type(c.firstKillAt) == "number" then
        return c.firstKillAt
    end
    return nil
end

-- The night keys from night from to night to on the axis.
local function nightKeys(from, to, eff, slots)
    local keys = {}
    for i = from, to do
        local t = Prog.NightTime(i, eff, slots)
        if t then
            keys[#keys + 1] = date("%Y-%m-%d", t)
        end
    end
    return keys
end

-- The last night with pulls in counters, as a night key, or nil.
local function lastNight(c)
    local last
    for key in pairs(type(c) == "table" and type(c.nights) == "table" and c.nights or {}) do
        if not last or key > last then
            last = key
        end
    end
    return last
end

-- A boss's real progress, on the staircase: { killed, entered, pulls (to first kill, or so far; nil when an entered
-- kill has none and CRT has none), nights, killAt, killIndex, keys (the nights its bar covers), runs (one: the bar's
-- span), from, to }, or nil with no pulls and no kill.
-- prevIndex: the night of the kill before it in kill order (base for the first); base: the night before the
-- difficulty's start week's first (0 when nil), so no bar starts in the shaded weeks.
-- A kill (entered, Prog.KillValues, which wins; else CRT's recorded first kill) ends on its night, never before
-- prevIndex's. It starts the night after the kill before it, or on that same night when both fell on one night; the
-- first kill starts on the start week's first night. Entered nights win (the bar runs back from the kill by them) but
-- never start before the kill before it's night. nights is the bar's count, never more than the plan's nights (weeks *
-- perWeek); nightsEntered is true when that is the entered count as typed (not cut short by the kill before). Pulls: the entered pulls, else CRT's to the first kill, else CRT's up to that night.
-- A boss pulled but not killed runs from the night after the last kill (prevIndex) to its last pulled night (today's
-- when CRT knows no night), at least one night; its pulls are CRT's so far.
function Prog.Actual(c, eff, slots, entry, prevIndex, base)
    base = base or 0
    prevIndex = math.max(prevIndex or base, base)
    local first = base + 1
    local most = math.max(1, (eff.weeks or Prog.WEEKS) * (eff.perWeek or Prog.PER_WEEK))
    entry = type(entry) == "table" and type(entry.at) == "number" and entry or nil
    local killAt = entry and entry.at or recordedKill(c)
    if killAt then
        local killKey = Stats.NightKey(killAt)
        local k = math.max(Prog.NightIndex(killKey, eff, slots) or first, prevIndex, first)
        local from
        if prevIndex <= base then
            from = first
        elseif k == prevIndex then
            from = k
        else
            from = prevIndex + 1
        end
        if entry and entry.nights then
            from = math.max(k - entry.nights + 1, prevIndex, first)
        end
        from = math.max(from, k - most + 1)
        local _, recorded = nightsUpTo(c, killKey)
        local pulls
        if entry and entry.pulls then
            pulls = entry.pulls
        elseif not entry and type(c) == "table" and c.firstKillPull then
            pulls = c.firstKillPull
        elseif recorded > 0 then
            pulls = recorded
        end
        -- nights: the bar's count; an entered count shows as typed only when the bar could draw it whole
        local drawn = k - from + 1
        return { killed = true, entered = entry and true or false, pulls = pulls, nights = drawn,
            nightsEntered = entry and entry.nights == drawn or false, killAt = killAt, killIndex = k,
            keys = nightKeys(from, k, eff, slots), runs = { { from = from, to = k } }, from = from, to = k }
    end
    if type(c) ~= "table" or (c.pulls or 0) <= 0 then
        return nil
    end
    local from = prevIndex + 1
    local last = lastNight(c) or Stats.NightKey(time())
    local to = math.max(from, Prog.NightIndex(last, eff, slots) or from)
    -- killed with no time recorded for it: killed, its bar where a boss in progress would be
    local killed = (c.kills or 0) > 0 and c.firstKillPull ~= nil
    return { killed = killed, pulls = killed and c.firstKillPull or c.pulls, nights = to - from + 1,
        keys = nightKeys(from, to, eff, slots),
        runs = { { from = from, to = to } }, from = from, to = to }
end

-- One row per boss of the season's route, in the difficulty's boss order (Prog.Ordered), for a difficulty group:
-- { encounterID, name, counters, plan = { low, high, nights, from, to } or nil, entry (an entered kill) or nil,
-- actual (Prog.Actual) or nil }. Plan bars run one after another in that order from the first night of the group's
-- start week; actual bars make a staircase in kill order (Prog.Actual). Also returns the slots and the group's plan
-- (Prog.GroupPlan).
function Prog.Rows(seasonKey, group, scope, eff)
    local slots = Prog.Slots(eff.perWeek, eff.start)
    local gp = Prog.GroupPlan(eff, group)
    local base = (gp.startWeek - 1) * eff.perWeek -- the night before the start week's first
    local out, night = {}, base
    for _, r in ipairs(Prog.Ordered(Stats:Rows(seasonKey, group, scope), gp.order)) do
        local row = { encounterID = r.encounterID, name = r.name, counters = r.counters }
        local b = gp.bosses[r.encounterID]
        local v = type(b) == "table" and Prog.BossValues(b.low, b.high, b.nights)
        if v then
            v.from, v.to = night + 1, night + v.nights
            night = v.to
            row.plan = v
        end
        local k = gp.kills[r.encounterID]
        row.entry = type(k) == "table" and Prog.KillValues(k.at, k.pulls, k.nights) or nil
        out[#out + 1] = row
    end
    -- the kills in order, entered or recorded, each placed after the one before it
    local kills = {}
    for i, row in ipairs(out) do
        local when = row.entry and row.entry.at or recordedKill(row.counters)
        if when then
            kills[#kills + 1] = { row = row, at = when, i = i }
        end
    end
    table.sort(kills, function(x, y)
        if x.at ~= y.at then
            return x.at < y.at
        end
        return x.i < y.i
    end)
    local prev = base
    for _, k in ipairs(kills) do
        k.row.prevIndex = prev
        k.row.actual = Prog.Actual(k.row.counters, eff, slots, k.row.entry, prev, base)
        prev = k.row.actual.killIndex
    end
    -- the bosses not killed yet: from the night after the last kill
    for _, row in ipairs(out) do
        if not row.prevIndex then
            row.actual = Prog.Actual(row.counters, eff, slots, nil, prev, base)
        end
    end
    return out, slots, gp
end

-- The summary under the chart: { planned (nights), total (raid nights from the group's start week to the season's
-- end), startWeek, over (planned past total, 0 when it fits), killed, bosses, nights, pulls, against = { delta, name }
-- or nil }. nights and pulls count progression only: each boss's pulls and nights up to its first kill (all of them for
-- a boss still in progress), a night two bosses share counted once; farm pulls after a first kill are left out.
-- against compares the latest kill's night with its boss's planned last night: delta > 0 nights ahead, < 0 behind.
-- group nil: the plan starts in week 1.
function Prog.Summary(rows, eff, group)
    local sw = group and Prog.GroupPlan(eff, group).startWeek or 1
    local s = { planned = 0, total = math.max(0, eff.weeks - sw + 1) * eff.perWeek, startWeek = sw, killed = 0,
        bosses = #rows, nights = 0, pulls = 0 }
    local seen, latest = {}, nil
    for _, row in ipairs(rows) do
        if row.plan then
            s.planned = s.planned + row.plan.nights
        end
        local a = row.actual
        if a then
            s.pulls = s.pulls + (a.pulls or 0)
            for _, key in ipairs(a.keys or {}) do
                if not seen[key] then
                    seen[key] = true
                    s.nights = s.nights + 1
                end
            end
        end
        if a and a.killed then
            s.killed = s.killed + 1
            if row.plan and a.killIndex and (not latest or (a.killAt or 0) > (latest.actual.killAt or 0)) then
                latest = row
            end
        end
    end
    s.over = math.max(0, s.planned - s.total)
    if latest then
        s.against = { delta = latest.plan.to - latest.actual.killIndex, name = latest.name }
    end
    return s
end

-- Killed bosses in kill order (n numbered from 1), then the rest in the rows' (boss) order, each { n, encounterID,
-- name, killAt, pulls, nights, entered, status = "killed", "progress" (pulled) or "none" }.
function Prog.KillOrder(rows)
    local killed, rest = {}, {}
    for i, row in ipairs(rows) do
        local a = row.actual
        if a and a.killed then
            killed[#killed + 1] = { encounterID = row.encounterID, name = row.name, killAt = a.killAt, pulls = a.pulls,
                nights = a.nights, nightsEntered = a.nightsEntered, entered = a.entered, status = "killed", route = i }
        else
            rest[#rest + 1] = { encounterID = row.encounterID, name = row.name, status = a and "progress" or "none",
                pulls = a and a.pulls or 0, nights = a and a.nights or 0 }
        end
    end
    -- a kill with no time recorded goes after the dated ones
    table.sort(killed, function(x, y)
        local a, b = x.killAt or math.huge, y.killAt or math.huge
        if a ~= b then
            return a < b
        end
        return x.route < y.route
    end)
    for i, k in ipairs(killed) do
        k.n = i
    end
    for _, r in ipairs(rest) do
        killed[#killed + 1] = r
    end
    return killed
end

-- The First kills table: one entry per boss in the rows' (boss) order, { n (kill order, killed only), encounterID,
-- name, status, killAt, pulls, nights, entered, plannedBy (the time of the plan's last night) or nil, delta (the
-- planned last night less the kill's: > 0 ahead) or nil }.
function Prog.Table(rows, eff, slots)
    local byID = {}
    for _, k in ipairs(Prog.KillOrder(rows)) do
        byID[k.encounterID] = k
    end
    local out = {}
    for _, row in ipairs(rows) do
        local k = byID[row.encounterID] or {}
        local a = row.actual
        local t = { n = k.n, encounterID = row.encounterID, name = row.name, status = k.status or "none" }
        if a then
            t.killAt, t.pulls, t.nights, t.entered = a.killAt, a.pulls, a.nights, a.entered
            t.nightsEntered = a.nightsEntered
        end
        if row.plan then
            t.plannedBy = Prog.NightTime(row.plan.to, eff, slots)
            if a and a.killed and a.killIndex then
                t.delta = row.plan.to - a.killIndex
            end
        end
        out[#out + 1] = t
    end
    return out
end

-- Plan text --------------------------------------------------------------------------------------------------------
-- v3: "v3;w16;n2;gnh:1;b;k;o;gmythic:3;b3129:45:65:2,3130:11:11:1;k3129:2026-09-11:5:-;o3130,3129": weeks, nights a
-- week, then each difficulty group (Stats.GROUPS order) with its start week, its bosses with values and its entered
-- kills (date, pulls, nights; - for none), in encounter ID order, and its boss order (empty: the route's). v2 (the same
-- without the o parts, #1340) and v1 (#1338: "v1;w16;n2;s2026-12-01;b...", the Mythic plan from week 1, its start date
-- ignored) are still read.

local function sortedIDs(t, keep)
    local ids = {}
    for id, v in pairs(t) do
        if type(id) == "number" and type(v) == "table" and keep(v) then
            ids[#ids + 1] = id
        end
    end
    table.sort(ids)
    return ids
end

local function dash(n)
    return n and tostring(n) or "-"
end

local function hasValues(v)
    return Prog.BossValues(v.low, v.high, v.nights) ~= nil
end

local function hasTime(v)
    return type(v.at) == "number"
end

function Prog.Serialise(eff)
    local out = { "v3", "w" .. (whole(eff.weeks, Prog.WEEKS_MIN, Prog.WEEKS_MAX) or Prog.WEEKS),
        "n" .. (whole(eff.perWeek, 1, Prog.PER_WEEK_MAX) or Prog.PER_WEEK) }
    for _, group in ipairs(Stats.GROUPS) do
        local gp = Prog.GroupPlan(eff, group)
        local b, k = {}, {}
        for _, id in ipairs(sortedIDs(gp.bosses, hasValues)) do
            local v = gp.bosses[id]
            v = Prog.BossValues(v.low, v.high, v.nights)
            b[#b + 1] = string.format("%d:%d:%d:%d", id, v.low, v.high, v.nights)
        end
        for _, id in ipairs(sortedIDs(gp.kills, hasTime)) do
            local v = gp.kills[id]
            v = Prog.KillValues(v.at, v.pulls, v.nights)
            k[#k + 1] = string.format("%d:%s:%s:%s", id, Stats.NightKey(v.at), dash(v.pulls), dash(v.nights))
        end
        out[#out + 1] = string.format("g%s:%d", group, gp.startWeek)
        out[#out + 1] = "b" .. table.concat(b, ",")
        out[#out + 1] = "k" .. table.concat(k, ",")
        local o = {}
        for _, id in ipairs(gp.order) do
            o[#o + 1] = tostring(id)
        end
        out[#out + 1] = "o" .. table.concat(o, ",")
    end
    return table.concat(out, ";")
end

-- an encounter ID from a received plan: 1 to Prog.MAX_ID_DIGITS digits, else nil
local function readID(id)
    return id and #id <= Prog.MAX_ID_DIGITS and tonumber(id) or nil
end

local function readBosses(list, into)
    for id, low, high, nights in list:gmatch("(%d+):(%d+):(%d+):(%d+)") do
        local vals = readID(id) and Prog.BossValues(low, high, nights)
        if vals then
            into[tonumber(id)] = vals
        end
    end
end

local GROUP_PART = { [2] = ";g(%a+):(%d+);b([%d:,]*);k([%d:,%-]*)", [3] = ";g(%a+):(%d+);b([%d:,]*);k([%d:,%-]*);o([%d,]*)" }

-- A plan from its text, or nil and why. earliest: the season's first day (a night key) or nil; a kill dated after
-- today (a day's slack, Prog.RECEIVED_SLACK_DAYS) or well before it is left out (Prog.KillDay).
function Prog.Parse(text, earliest)
    if type(text) ~= "string" then
        return nil, "no text"
    end
    local v = tonumber(text:match("^v(%d+);"))
    if not v then
        return nil, "not a plan"
    end
    if v > 3 then
        return nil, "a newer plan version"
    end
    if v == 1 then
        local w, n, s, b = text:match("^v1;w(%d+);n(%d+);s([%d%-]+);b([%d:,]*)$")
        if not w then
            return nil, "not a plan"
        end
        if not validKey(s) then
            return nil, "a bad start date"
        end
        -- no groups: the Mythic plan from week 1 (Prog.GroupPlan); the start date is the season's now
        local plan = { weeks = whole(w, Prog.WEEKS_MIN, Prog.WEEKS_MAX), perWeek = whole(n, 1, Prog.PER_WEEK_MAX), bosses = {} }
        readBosses(b, plan.bosses)
        return plan
    end
    local w, n, rest = text:match("^v%d+;w(%d+);n(%d+)(.*)$")
    local part = GROUP_PART[v]
    if not (w and part) or rest:gsub(part, "") ~= "" then
        return nil, "not a plan"
    end
    local plan = { weeks = whole(w, Prog.WEEKS_MIN, Prog.WEEKS_MAX), perWeek = whole(n, 1, Prog.PER_WEEK_MAX), groups = {} }
    local known = {}
    for _, group in ipairs(Stats.GROUPS) do
        known[group] = true
    end
    for group, sw, b, k, o in rest:gmatch(part) do
        if known[group] then -- a group this version doesn't know is left out
            local g = { startWeek = whole(sw, 1, Prog.WEEKS_MAX), bosses = {}, kills = {} }
            local order = {}
            for id in (o or ""):gmatch("%d+") do
                order[#order + 1] = readID(id)
            end
            order = Prog.CleanOrder(order)
            if #order > 0 then
                g.order = order
            end
            readBosses(b, g.bosses)
            for entry in k:gmatch("[^,]+") do
                local id, day, pulls, nights = entry:match("^(%d+):(%d%d%d%d%-%d%d%-%d%d):([%d%-]+):([%d%-]+)$")
                local kill = readID(id) and Prog.KillDay(day, earliest, Prog.RECEIVED_SLACK_DAYS) and Prog.KillValues(Prog.KillTime(day), pulls, nights)
                if kill then
                    g.kills[tonumber(id)] = kill
                end
            end
            plan.groups[group] = g
        end
    end
    return plan
end

function Prog.Hash(text)
    return CRT.Comm.Fingerprint(text)
end

-- Received plans ------------------------------------------------------------------------------------------------------

-- The key a received team name is kept under, or nil for a name that can't be a team: cleaned as a saved team name
-- (Team.Clean: at most Team.MAX_NAME characters, no | or control characters), never All or Team (Before teams) in any
-- spelling (Team.RESERVED by Team.MatchKey). A team you have, in any look-alike spelling (Team:Find: "ChaosBorn" is
-- your "Chaos Born"), is kept under its Team filter key (Stats.ScopeOf); one you don't have under its own name.
function Prog.TeamKey(name)
    local Team = CRT.Team
    if type(name) ~= "string" or name:find("%c") or name:find("|", 1, true) then
        return nil
    end
    local clean = Team and Team.Clean and Team.Clean(name) or name
    if not clean or clean == "" or #clean > ((Team and Team.MAX_NAME) or 24) then
        return nil
    end
    local match = Team and Team.MatchKey and Team.MatchKey(clean) or clean:lower()
    local reserved = Team and Team.RESERVED or { all = true, team = true }
    if not match or reserved[match] or clean:lower() == Stats.ALL or clean:lower() == Stats.TEAM then
        return nil
    end
    local found = Team and Team.Find and Team:Find(clean)
    if found then
        return Stats.ScopeOf(found)
    end
    return clean
end

-- Whether a team key is one Season Stats counts under: All, Before teams, or a team you have (Team:Find). With no
-- team list loaded, every key is.
function Prog.KnownTeam(key)
    if key == Stats.ALL or key == Stats.TEAM then
        return true
    end
    local Team = CRT.Team
    if not (Team and Team.Find) then
        return true
    end
    return Team:Find(key) ~= nil
end

-- Keeps a plan text from the leader or an assist (from: their name without realm) as the team's plan for a season,
-- shown from now on (a pick of your own is cleared); team is the sender's name for it, kept under Prog.TeamKey.
-- Returns the plan and the key, or nil and why.
function Prog:Receive(seasonKey, team, text, from)
    local plan, err = Prog.Parse(text, Prog.SeasonStart(seasonKey))
    if not plan then
        return nil, err
    end
    team = Prog.TeamKey(team)
    if not team then
        return nil, "not a team"
    end
    at(pdb().shared, seasonKey, team, true)[team] = { plan = plan, from = from, at = time() }
    local use = at(pdb().use, seasonKey, team)
    if use then
        use[team] = nil
    end
    self:Fire()
    return plan, team
end

-- Sending --------------------------------------------------------------------------------------------------------------

-- Who may change the plan: anyone outside a group (their own copy), the leader or an assist in one.
function Prog.CanEdit()
    local Comm = CRT.Comm
    if not (Comm and Comm.Channel and Comm.Channel()) then
        return true
    end
    if Comm.IsLeaderOrAssist("player") then
        return true
    end
    return false, TEXT.editLead
end

-- Whether the plan shown for a season and team can be sent now: ok, or false and why.
function Prog:CanSend(seasonKey, team)
    local Comm = CRT.Comm
    if not (Comm and Comm.Channel and Comm.Channel()) then
        return false, TEXT.noGroup
    end
    if not Comm.IsLeaderOrAssist("player") then
        return false, TEXT.notLead
    end
    if InCombatLockdown and InCombatLockdown() then
        return false, TEXT.combat
    end
    if team == Stats.ALL or team == Stats.TEAM then
        return false, TEXT.pickTeam
    end
    if not self:InUse(seasonKey, team) then
        return false, TEXT.nothing
    end
    return true
end

-- The messages for a plan text: "<seasonKey>|<team>|<hash>|<part>|<total>|<text part>".
function Prog.Messages(seasonKey, team, text)
    local hash = Prog.Hash(text)
    local parts = {}
    for pos = 1, #text, CHUNK do
        parts[#parts + 1] = text:sub(pos, pos + CHUNK - 1)
    end
    local out = {}
    for i, part in ipairs(parts) do
        out[i] = table.concat({ seasonKey, team, hash, i, #parts, part }, "|")
    end
    return out, hash
end

-- Sends the plan shown for a season and team (label: the team's name for the chat line). Your own plan keeps its
-- defaults as sent (perWeek) and when it went. Returns true when it was queued.
function Prog:Send(seasonKey, team, label)
    local ok, why = self:CanSend(seasonKey, team)
    if not ok then
        CRT:Print(why)
        return false
    end
    local plan, source = self:InUse(seasonKey, team)
    local eff = Prog.Effective(plan, seasonKey, team)
    local text = Prog.Serialise(eff)
    local list, hash = Prog.Messages(seasonKey, team, text)
    if source == "own" then
        plan.perWeek, plan.weeks = eff.perWeek, eff.weeks
        plan.sent = { hash = hash, at = time(), team = label or team }
    end
    CRT.Comm:Send(Prog.PREFIX, list, { what = TEXT.what, locked = TEXT.locked })
    CRT:Print(TEXT.sent:format(label or team))
    self:Fire()
    return true
end

-- Your own plan's state against its last send: "new" (never sent), "changed" or "sent", and the send record.
function Prog:SentState(seasonKey, team)
    local own = self:Own(seasonKey, team)
    if not own then
        return nil
    end
    local sent = type(own.sent) == "table" and own.sent or nil
    if not sent then
        return "new"
    end
    -- an own plan sent in the v1 text (#1338's builds, never released) reads "changed" now: its text is v2
    local text = Prog.Serialise(Prog.Effective(own, seasonKey, team))
    return Prog.Hash(text) == sent.hash and "sent" or "changed", sent
end

local incoming = {} -- sender|season|team|hash -> { total, parts, count }

local function readable(v)
    return CRT.Comm.Readable(v)
end

-- One addon message (the CHAT_MSG_ADDON handler's arguments). Returns the plan when one was completed and kept.
function Prog:Hear(prefix, message, sender)
    if not (readable(prefix) and readable(message) and readable(sender)) or prefix ~= Prog.PREFIX then
        return nil
    end
    if type(message) ~= "string" or type(sender) ~= "string" then
        return nil
    end
    local short = Ambiguate and Ambiguate(sender, "none") or sender
    if short == UnitName("player") or not CRT.Comm.IsLeaderOrAssist(short) then
        return nil
    end
    local seasonKey, team, hash, part, total, data = message:match("^([^|]+)|([^|]+)|(%x+)|(%d+)|(%d+)|(.*)$")
    part, total = tonumber(part), tonumber(total)
    if not (seasonKey and team and hash and part and total) or part < 1 or part > total or total > MAX_PARTS then
        return nil
    end
    local key = table.concat({ sender, seasonKey, team, hash }, "|")
    local buffer = incoming[key]
    -- a message of the same plan with another count of parts starts it again
    if not buffer or buffer.total ~= total then
        buffer = { total = total, parts = {}, count = 0 }
        incoming[key] = buffer
    end
    if not buffer.parts[part] then
        buffer.parts[part] = data
        buffer.count = buffer.count + 1
    end
    if buffer.count < buffer.total then
        return nil
    end
    incoming[key] = nil
    local text = table.concat(buffer.parts, "", 1, buffer.total)
    local name = CRT.ShortName and CRT.ShortName(short) or short
    if Prog.Hash(text) ~= hash then
        CRT:Print(TEXT.damaged:format(name))
        return nil
    end
    local plan = self:Receive(seasonKey, team, text, name)
    if not plan then
        CRT:Print(TEXT.unreadable:format(name))
        return nil
    end
    CRT:Print(TEXT.received:format(name, team, Stats.SeasonName(seasonKey)))
    return plan
end

local events = CreateFrame("Frame")
events:RegisterEvent("CHAT_MSG_ADDON")
events:SetScript("OnEvent", function(_, _, prefix, message, _, sender)
    Prog:Hear(prefix, message, sender)
end)
Prog.events = events
