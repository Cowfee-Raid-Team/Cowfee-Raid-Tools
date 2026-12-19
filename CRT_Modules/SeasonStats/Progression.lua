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
--   plan = { weeks, perWeek, days, groups = { [group] = { startWeek, startNight, bosses, kills, order } }, off, sent }
--     days = { weekday, ... }                       the raid weekdays (1 Sunday to 7 Saturday, Prog.CleanDays): kept
--                                                   from the Late Tracker schedule when the plan is sent, so every
--                                                   raider gets the leader's night columns; missing, your own
--     off = { { from, to, extra, label }, ... }     the team's off nights (holidays, breaks) and extra nights
--                                                   (extra = true, one day), shared by the difficulties: night keys,
--                                                   to nil for one day, label optional (Prog.CleanOff). Typed in
--                                                   Edit plan, sent with the plan.
--     notOff = { "YYYY-MM-DD", ... }                scheduled nights with no pulls the leader said were raided
--                                                   (Raided in Edit plan), so they aren't suggested as off again: your
--                                                   own plan only, never in the plan text (Prog.CleanNotOff)
--     bosses[encounterID] = { low, high, nights }   the plan for a boss; low = high is a single estimate
--     kills[encounterID]  = { at, pulls, nights }   a first kill typed in from the logs: at is KILL_HOUR on the day
--                                                   typed, pulls and nights optional. It wins over what CRT recorded
--                                                   for that boss (Prog.Actual).
--     order = { encounterID, ... }                  the order the team does the bosses in (Prog.Ordered); missing
--                                                   or partial, the rest follow in the season's route order
-- weeks is the season's length (WEEKS_MIN to WEEKS_MAX) and perWeek the raid nights a week (1 to 7), shared by the
-- difficulties. Each difficulty group (Stats.GROUPS: nh, mythic) has its own bosses, kills and startWeek, the week its
-- plan starts (START_WEEK by default: Heroic 1, Mythic 3), and startNight, the raid night of that week it starts on (1
-- to perWeek; missing, 1: the week's first night; Prog.StartIndex). perWeek may be missing until set: its default is the Late
-- Tracker schedule's ticked days, else 2. sent, on your own plan only, is { hash, at, team } of the last send. A plan
-- saved before there were groups (bosses on the plan itself, and a start field) is the Mythic plan from week 1
-- (Prog.GroupPlan); editing it copies its bosses into groups.mythic and leaves the old fields as they were, unread.
--
-- The season's first day is season data (Bosses:SeasonStart, the season pack's starts), not part of the plan; a
-- season without it starts on the team's first pull night this season (else the season's first pull, else today).
-- On the axis (Prog.Axis), night 1 is the first raid night of that week, and every raid night is one column. The
-- scheduled nights are perWeek a week: the schedule's ticked days counted from start's weekday when there are perWeek
-- of them, else perWeek nights spread over the week. A kill (entered or recorded), a pull night or a typed extra night
-- (off list, "+") on a day that isn't a scheduled night adds an extra raid night on that day, so a week with one has
-- more columns. Any other date goes to the next raid night on or after it (never an earlier one), a date before start
-- to night 1. Off nights (typed) are scheduled nights only; they never move or break a bar on the axis and are only left
-- out of the counts (a bar's raid nights, a plan bar's length, Fits, Killed and Against plan). Extra nights count. A
-- scheduled night with no recorded pulls still counts as a raid night (CRT may not have been running): Edit plan lists
-- those nights (Prog.Suggestions) for the leader to mark off or dismiss as raided (plan.notOff).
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
    -- a raid night's name (Prog.NightLabel): the weekday's short name (1 Sunday to 7 Saturday), then the date
    days = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" }, nightLabel = "%s %s",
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
-- A kill before this time after midnight (local) is the night before's (a late last pull, not a new raid night); from it
-- on it is that day's, so a kill at Saturday 02:30 on a Thursday and Friday schedule adds an extra night on Saturday.
-- Only for kill times: typed dates are days, and pull nights keep Season Stats' own NightKey (a later shift).
Prog.NIGHT_CUTOFF = 2 * 3600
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

-- One difficulty's part of a plan, read only: { startWeek, startNight, bosses, kills } (the plan's own tables). A plan
-- with no groups (saved before them, or a v1 text) is the Mythic plan from week 1; a group not set yet is empty from
-- its START_WEEK. startWeek stays within the plan's weeks, startNight within its raid nights a week (1 when missing).
function Prog.GroupPlan(plan, group)
    plan = tableOr(plan)
    local weeks = whole(plan.weeks, Prog.WEEKS_MIN, Prog.WEEKS_MAX) or Prog.WEEKS
    local perWeek = whole(plan.perWeek, 1, Prog.PER_WEEK_MAX) or Prog.PER_WEEK_MAX
    local sw, sn, bosses, kills, order = Prog.START_WEEK[group] or 1, 1, {}, {}, {}
    if type(plan.groups) == "table" then
        local g = plan.groups[group]
        if type(g) == "table" then
            sw = whole(g.startWeek, 1, Prog.WEEKS_MAX) or sw
            sn = whole(g.startNight, 1, Prog.PER_WEEK_MAX) or 1
            bosses, kills = tableOr(g.bosses), tableOr(g.kills)
            order = Prog.CleanOrder(g.order)
        end
    elseif group == Prog.LEGACY_GROUP then
        sw, bosses = 1, tableOr(plan.bosses)
    end
    return { startWeek = math.min(sw, weeks), startNight = math.min(sn, perWeek), bosses = bosses, kills = kills, order = order }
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
        local g = { startWeek = gp.startWeek, startNight = gp.startNight > 1 and gp.startNight or nil, bosses = {}, kills = {} }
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
    local off = Prog.CleanOff(p.off)
    out.off = #off > 0 and off or nil
    local days = Prog.CleanDays(p.days)
    out.days = #days > 0 and days or nil
    local notOff = Prog.CleanNotOff(p.notOff)
    out.notOff = #notOff > 0 and notOff or nil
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

-- Sets a difficulty's start (group, Mythic when nil) on your own plan (made if missing): week, and night, the raid night
-- of that week (1 to Prog.PER_WEEK_MAX; 1 saves no field, as plans from before start nights).
function Prog:SetStart(seasonKey, team, group, week, night)
    local g = Prog.EditGroup(self:EnsureOwn(seasonKey, team), group or Prog.LEGACY_GROUP)
    g.startWeek = whole(week, 1, Prog.WEEKS_MAX) or g.startWeek
    local n = whole(night, 1, Prog.PER_WEEK_MAX) or 1
    g.startNight = n > 1 and n or nil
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

-- The raid night (a night key) a kill at time t belongs to: the day before before Prog.NIGHT_CUTOFF, else that day.
function Prog.KillNight(t)
    return date("%Y-%m-%d", t - Prog.NIGHT_CUTOFF)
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

-- A raid night's name, "Fri 9/11": the weekday's short name and the game's short date without the year
-- (FormatShortDate with no year, in the locale's SHORTDATENOYEAR order), else "9/11". key: a night key.
function Prog.NightLabel(key)
    local t = Prog.KeyTime(key)
    if not t then
        return ""
    end
    local d = date("*t", t)
    local day
    if FormatShortDate then
        local ok, s = pcall(FormatShortDate, d.day, d.month)
        if ok and type(s) == "string" and s ~= "" then
            day = s
        end
    end
    day = day or string.format("%d/%d", d.month, d.day)
    return TEXT.nightLabel:format(Prog.DayName(key), day)
end

-- A night key's weekday, short ("Fri"), or "".
function Prog.DayName(key)
    local t = Prog.KeyTime(key)
    return t and TEXT.days[date("*t", t).wday] or ""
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

-- A typed date as a night key, or nil (Prog.ParseDate without the kill's limits). base (a night key, optional): a date
-- with day and month only is the first on or after it, else (none given) this year's, or last year's when ahead of today.
function Prog.ReadDate(text, base)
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
        if #n == 2 and validKey(base) then
            v.y = tonumber(base:sub(1, 4))
            local key = keyOf(v.y, v.m, v.d)
            if key and key < base then
                v.y = v.y + 1
            end
        elseif #n == 2 then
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

-- Raid days as saved or received, kept to whole weekdays 1 to 7, each once, in order; a list of more than 7 is none.
function Prog.CleanDays(list)
    local out, seen = {}, {}
    if type(list) ~= "table" or #list > 7 then
        return out
    end
    for _, d in ipairs(list) do
        d = tonumber(d)
        if d and d >= 1 and d <= 7 and d == math.floor(d) and not seen[d] then
            seen[d] = true
            out[#out + 1] = d
        end
    end
    table.sort(out)
    return out
end

function Prog.DefaultPerWeek()
    local n = #Prog.ScheduleDays()
    return n > 0 and n or Prog.PER_WEEK
end

-- Season Stats' rows (Stats:Rows) for the bosses Progression lists: those of the season's ProgressionRoute, in route
-- order, so a raid written progression = false (it doesn't count toward Cutting Edge) is left out of everything here:
-- the chart, First kills, the plan and its edit table, the cards, the summary line, the pop-out and the Recap, and the
-- raid nights its pulls alone would make. A plan's saved values for those bosses stay in the saved data, unread.
-- The encounter IDs Progression lists, { [id] = true } (Bosses:ProgressionRoute), or nil to keep every boss (no
-- registry or season).
local function progressionIDs(seasonKey)
    local B = CRT.Bosses
    if not (B and B.ProgressionRoute and seasonKey) then
        return nil
    end
    local keep = {}
    for _, g in ipairs(B:ProgressionRoute(seasonKey)) do
        for _, def in ipairs(g.bosses) do
            keep[def.encounterID] = true
        end
    end
    return keep
end
Prog.ProgressionIDs = progressionIDs

function Prog.BossRows(seasonKey, group, scope)
    local keep = progressionIDs(seasonKey)
    if not keep then
        return Stats:Rows(seasonKey, group, scope)
    end
    local out = {}
    for _, row in ipairs(Stats:Rows(seasonKey, group, scope)) do
        if keep[row.encounterID] then
            out[#out + 1] = row
        end
    end
    return out
end

-- The first pull of the season's Progression bosses in a scope, any difficulty, as a time, or nil.
local function firstPull(seasonKey, scope)
    local first
    for _, group in ipairs(Stats.GROUPS) do
        for _, row in ipairs(Prog.BossRows(seasonKey, group, scope)) do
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
-- first day, else Prog.DefaultStart; startFrom "season" or "pulls"), groups[group] (Prog.GroupPlan), off
-- (Prog.CleanOff) and days, the raid weekdays: the plan's (the leader's, kept when it was sent, so every raider gets
-- the same night columns), else your own Late Tracker schedule's. perWeek's default is the number of those days.
function Prog.Effective(plan, seasonKey, scope)
    plan = type(plan) == "table" and plan or {}
    local start = Prog.SeasonStart(seasonKey)
    local days = Prog.CleanDays(plan.days)
    if #days == 0 then
        days = Prog.ScheduleDays()
    end
    local eff = {
        weeks = whole(plan.weeks, Prog.WEEKS_MIN, Prog.WEEKS_MAX) or Prog.WEEKS,
        perWeek = whole(plan.perWeek, 1, Prog.PER_WEEK_MAX) or (#days > 0 and #days) or Prog.PER_WEEK,
        days = days,
        start = start or Prog.DefaultStart(seasonKey, scope),
        startFrom = start and "season" or "pulls",
        groups = {},
        off = Prog.CleanOff(plan.off),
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

-- The first night on the axis on or after a date (a night key), 1 = the first raid night; past the last, the one after
-- it. eff: an Effective plan; slots: Prog.Slots; axis: Prog.Axis, else the scheduled nights only.
function Prog.NightIndex(key, eff, slots, axis)
    if axis then
        if axis.byKey[key] then
            return axis.byKey[key]
        end
        for i, n in ipairs(axis) do
            if n.key >= key then
                return i
            end
        end
        return #axis + 1
    end
    local d = Prog.DayDiff(eff.start, key)
    if not d then
        return nil
    end
    if d < 0 then
        return 1
    end
    -- the first of the week's raid nights on or after the date, else next week's first (slots are in order)
    local week, off = math.floor(d / 7), d % 7
    for i, s in ipairs(slots) do
        if s >= off then
            return week * eff.perWeek + i
        end
    end
    return (week + 1) * eff.perWeek + 1
end

-- The date (a time, noon) of a night on the axis (Prog.Axis, else the scheduled nights only).
function Prog.NightTime(index, eff, slots, axis)
    if axis and index and axis[index] then
        return Prog.KeyTime(axis[index].key)
    end
    local t = Prog.KeyTime(eff.start)
    if not (t and index and index >= 1) then
        return nil
    end
    local week, slot = math.floor((index - 1) / eff.perWeek), (index - 1) % eff.perWeek + 1
    return Prog.KeyTime(Prog.AddDays(eff.start, week * 7 + (slots[slot] or 0)))
end

-- Off nights and extra nights -------------------------------------------------------------------------------------------

Prog.OFF_MAX = 40 -- off and extra night entries a plan keeps
Prog.OFF_LABEL_MAX = 24 -- characters in an entry's name

-- An entry's name: no control characters, |, ; or , (the plan text's separators), no leading dash or colon, at most
-- OFF_LABEL_MAX bytes (never ending in half a character), or nil.
local function cleanLabel(label)
    if type(label) ~= "string" then
        return nil
    end
    label = label:gsub("[%c|;,]", ""):gsub("^[%s%-:]+", ""):gsub("%s+$", "")
    if #label > Prog.OFF_LABEL_MAX then
        label = label:sub(1, Prog.OFF_LABEL_MAX):gsub("[\192-\255][\128-\191]*$", ""):gsub("%s+$", "")
    end
    return label ~= "" and label or nil
end
Prog.CleanLabel = cleanLabel

-- Off and extra nights as saved or received, kept to real dates: { { from, to, extra, label }, ... } sorted by from.
-- An off entry is a day (to nil) or a range; an extra night (extra = true) is one day, never a range. A range ending
-- before it starts is left out; at most OFF_MAX.
function Prog.CleanOff(list)
    local out = {}
    for _, e in ipairs(tableOr(list)) do
        if type(e) == "table" and validKey(e.from) and Prog.KeyTime(e.from) then
            local to = e.to
            if to == e.from or e.extra then
                to = nil
            end
            if to == nil or (validKey(to) and Prog.KeyTime(to) and to > e.from) then
                out[#out + 1] = { from = e.from, to = to, extra = e.extra and true or nil, label = cleanLabel(e.label) }
            end
        end
    end
    table.sort(out, function(a, b)
        if a.from ~= b.from then
            return a.from < b.from
        end
        if (a.extra or false) ~= (b.extra or false) then
            return b.extra == true
        end
        return (a.to or a.from) < (b.to or b.from)
    end)
    for i = #out, Prog.OFF_MAX + 1, -1 do
        out[i] = nil
    end
    return out
end

-- Sets your own plan's off and extra nights (made if missing); an empty list clears them. Returns the list kept.
function Prog:SetOff(seasonKey, team, list)
    local own = self:EnsureOwn(seasonKey, team)
    local off = Prog.CleanOff(list)
    own.off = #off > 0 and off or nil
    self:Fire()
    return off
end

-- The season's first and last day on the axis (night keys) of an Effective plan.
function Prog.SeasonDays(eff)
    return eff.start, Prog.AddDays(eff.start, eff.weeks * 7 - 1)
end

-- One typed entry split into its date, its range's end (or nil) and the rest (the name), or nil when it doesn't start
-- with a date. A date is the game's short date ("11/26/26", "26.11.26") or year first ("2026-11-26").
local function splitEntry(s)
    local a, b, rest = s:match("^(%d%d%d%d%-%d%d?%-%d%d?)%s*%-%s*(%d%d%d%d%-%d%d?%-%d%d?)(.*)$")
    if not a then
        a, rest = s:match("^(%d%d%d%d%-%d%d?%-%d%d?)(.*)$")
    end
    if not a then
        a, b, rest = s:match("^([%d/%.]+)%s*%-%s*([%d/%.]+)(.*)$")
    end
    if not a then
        a, rest = s:match("^([%d/%.]+)(.*)$")
    end
    if not a or (rest ~= "" and not rest:match("^%s")) then
        return nil
    end
    return a, b, rest
end

-- Typed off and extra nights: one entry a line or comma separated. An off entry is a date or a from-to range, then an
-- optional name ("11/26/26 Thanksgiving", "12/24/26-1/1/27 Holiday break", "9/3/26"); an extra night starts with +
-- ("+9/12/26 Weekend push"), one day. first and last: the season's days (night keys, Prog.SeasonDays); a date with no
-- year is the first after first. Returns the entries read (Prog.CleanOff) and those not read, { { line, why } }: why
-- "bad" (not a date), "order" (a range ending before it starts), "range" (an extra night given as a range), "before" or
-- "after" (outside the season), "many" (past OFF_MAX).
function Prog.ParseOff(text, first, last)
    local list, bad = {}, {}
    local all = type(text) == "string" and text:gsub(",", "\n") or ""
    for line in all:gmatch("[^\r\n]+") do
        local s = line:gsub("^%s+", ""):gsub("%s+$", "")
        if s ~= "" then
            local extra = s:sub(1, 1) == "+"
            local a, b, rest = splitEntry(extra and s:sub(2):gsub("^%s+", "") or s)
            local from = a and Prog.ReadDate(a, first)
            local to = b and Prog.ReadDate(b, from or first)
            local why
            if not from or (b and not to) then
                why = "bad"
            elseif extra and b then
                why = "range"
            elseif to and to < from then
                why = "order"
            elseif first and from < first then
                why = "before"
            elseif last and (to or from) > last then
                why = "after"
            elseif #list >= Prog.OFF_MAX then
                why = "many"
            end
            if why then
                bad[#bad + 1] = { line = s, why = why }
            else
                list[#list + 1] = { from = from, to = to, extra = extra or nil, label = cleanLabel(rest) }
            end
        end
    end
    return Prog.CleanOff(list), bad
end

-- Off and extra nights as text, one a line, as Prog.ParseOff reads them back: "11/26/26 Thanksgiving", "+09/12/26".
function Prog.OffText(list)
    local lines = {}
    for _, e in ipairs(Prog.CleanOff(list)) do
        local s = (e.extra and "+" or "") .. Prog.ShortDate(Prog.KeyTime(e.from))
        if e.to then
            s = s .. "-" .. Prog.ShortDate(Prog.KeyTime(e.to))
        end
        lines[#lines + 1] = e.label and (s .. " " .. e.label) or s
    end
    return table.concat(lines, "\n")
end

local function skipped(axis, i)
    local m = axis and axis[i]
    return m and m.skip or false
end

-- The raid nights from night from to night to that count: every one but those marked skip (Prog.Axis).
local function counted(axis, from, to)
    local n = 0
    for i = from, to do
        if not skipped(axis, i) then
            n = n + 1
        end
    end
    return n
end
Prog.Counted = counted

-- A plan's last night against a kill's, in raid nights: > 0 the kill came that many counted nights before it, < 0 after.
local function raidDelta(axis, planned, actual)
    if planned >= actual then
        return counted(axis, actual + 1, planned)
    end
    return -counted(axis, planned + 1, actual)
end
Prog.RaidDelta = raidDelta

-- Against plan, how the First kills cards, table, the Chart's summary line and the Recap compare kills with the plan:
-- "plan" (Whole plan, the default) each kill's night against the night the plan had it, counting everything before it;
-- "boss" (Per boss) each boss's own raid nights against the nights planned for it, so a long boss doesn't make every
-- later one look behind. Saved per player as CRTDB.seasonStats.againstPlan (default in CRT_Core/Core.lua).
Prog.AGAINST_BOSS, Prog.AGAINST_PLAN = "boss", "plan"

function Prog.AgainstMode()
    local s = CRT.db and CRT.db.seasonStats
    return (type(s) == "table" and s.againstPlan == Prog.AGAINST_BOSS) and Prog.AGAINST_BOSS or Prog.AGAINST_PLAN
end

function Prog:SetAgainstMode(mode)
    local s = CRT.db.seasonStats
    if type(s) ~= "table" then
        s = {}
        CRT.db.seasonStats = s
    end
    s.againstPlan = mode == Prog.AGAINST_PLAN and Prog.AGAINST_PLAN or Prog.AGAINST_BOSS
    self:Fire()
end

-- Colour by plan, the Chart's switch (on the tab and the pop-out): the actual bars coloured by their pulls against the plan's pull range
-- (SeasonStats/ProgressionChart.lua, D.PlanKey). Off unless saved on, per player as CRTDB.seasonStats.colourByPlan
-- (default in CRT_Core/Core.lua).
function Prog.ColourByPlan()
    local s = CRT.db and CRT.db.seasonStats
    return type(s) == "table" and s.colourByPlan == true
end

function Prog:SetColourByPlan(on)
    local s = CRT.db.seasonStats
    if type(s) ~= "table" then
        s = {}
        CRT.db.seasonStats = s
    end
    s.colourByPlan = on and true or false
    self:Fire()
end

-- A boss against its own plan (Per boss): { planned (its planned raid nights), nights (its bar's raid nights, the
-- staircase's count), delta (planned - nights: > 0 nights under, < 0 over), killed }, or nil with no plan or no bar.
function Prog.BossDelta(row)
    local a = row and row.actual
    if not (row.plan and a and a.nights) then
        return nil
    end
    return { planned = row.plan.nights, nights = a.nights, delta = row.plan.nights - a.nights, killed = a.killed and true or false }
end

-- The team's raid activity this season in a scope, every difficulty: { [night key] = true } for each pull night and
-- each recorded first kill's night of the bosses Progression lists, the first pull night (their first recorded pull),
-- and other ({ [night key] = true }): the same for the bosses it leaves out (a raid written progression = false). Such
-- a night was still raided (no "no pulls recorded" suggestion, never skipped as off) but never adds an extra night.
local function activity(seasonKey, scope)
    local set, first, other = {}, nil, {}
    local keep = progressionIDs(seasonKey)
    for _, group in ipairs(Stats.GROUPS) do
        for _, row in ipairs(Stats:Rows(seasonKey, group, scope)) do
            local counts = not keep or keep[row.encounterID]
            local into = counts and set or other
            local c = row.counters
            for key in pairs(type(c) == "table" and type(c.nights) == "table" and c.nights or {}) do
                if validKey(key) then
                    into[key] = true
                    if counts and (not first or key < first) then
                        first = key
                    end
                end
            end
            if type(c) == "table" and (c.kills or 0) > 0 and type(c.firstKillAt) == "number" then
                into[Prog.KillNight(c.firstKillAt)] = true
            end
        end
    end
    return set, first, other
end

-- The nights an off entry covers among the scheduled nights (keys in order, from Prog.Axis's build): those dated within
-- it; an entry covering none (a day off the schedule) is the next scheduled night's, never an earlier one's.
local function offCovers(e, scheduled)
    local last, out = e.to or e.from, {}
    for _, key in ipairs(scheduled) do
        if key >= e.from and key <= last then
            out[#out + 1] = key
        end
    end
    if #out == 0 then
        for _, key in ipairs(scheduled) do
            if key >= e.from then
                out[1] = key
                break
            end
        end
    end
    return out
end

-- The raid nights an off entry covers on an axis (Prog.Axis's scheduled nights; offCovers), for the Read as list.
function Prog.OffCount(e, axis)
    local scheduled = {}
    for _, n in ipairs(axis or {}) do
        if not n.extra then
            scheduled[#scheduled + 1] = n.key
        end
    end
    return #offCovers(e, scheduled)
end

-- The axis's nights in date order: axis[i] = { key, week, extra (not a scheduled night), label (a typed extra night's
-- name), off (the off entry covering a scheduled night), raided (activity that day), quiet (no pulls recorded: a
-- suggestion, still counted), skip (left out of the counts) }, axis.byKey[key] = i, axis.weeks[w] = { from, to } (its
-- nights), axis.first (the team's first pull night) and axis.total. Activity (pull nights and recorded kills in scope,
-- entered kills in eff, typed extra nights; only the bosses Progression lists) on a day that isn't scheduled adds an
-- extra night that day, inside the season's weeks. A scheduled night with pulls only on bosses it leaves out is still
-- raided (activity's other), never quiet or skipped. quiet: a scheduled night after the first pull night, before today, with no activity and not off; only
-- when the scheduled nights are the plan's or the Late Tracker schedule's days (spread nights are a guess at the raid
-- days). skip: an off night with no activity (scheduled nights only); a night with no pulls is never skipped by itself.
function Prog.Axis(seasonKey, scope, eff, slots)
    local first, last = Prog.SeasonDays(eff)
    local set, firstPull, other = activity(seasonKey, scope)
    local keep = progressionIDs(seasonKey)
    for _, g in pairs(eff.groups or {}) do
        for id, k in pairs(type(g) == "table" and tableOr(g.kills) or {}) do
            -- an entered kill of a boss Progression leaves out is unread: no night of its own
            if type(k) == "table" and type(k.at) == "number" and (not keep or keep[id]) then
                set[Prog.KillNight(k.at)] = true
            end
        end
    end
    local off = Prog.CleanOff(eff.off)
    local labels = {}
    for _, e in ipairs(off) do
        if e.extra then
            set[e.from] = true
            labels[e.from] = labels[e.from] or e.label or false
        end
    end
    local nights, scheduled, isScheduled = {}, {}, {}
    for i = 1, eff.weeks * eff.perWeek do
        local t = Prog.NightTime(i, eff, slots)
        local key = t and date("%Y-%m-%d", t)
        if key and not isScheduled[key] then
            isScheduled[key] = true
            scheduled[#scheduled + 1] = key
            nights[#nights + 1] = { key = key }
        end
    end
    for key in pairs(set) do
        if validKey(key) and not isScheduled[key] and key >= first and key <= last then
            nights[#nights + 1] = { key = key, extra = true }
        end
    end
    table.sort(nights, function(a, b)
        return a.key < b.key
    end)
    local offAt = {}
    for _, e in ipairs(off) do
        if not e.extra then
            for _, key in ipairs(offCovers(e, scheduled)) do
                offAt[key] = offAt[key] or e
            end
        end
    end
    local infer = firstPull ~= nil and #(eff.days or Prog.ScheduleDays()) == eff.perWeek
    local today = Stats.NightKey(time())
    local axis = { byKey = {}, weeks = {}, first = firstPull, total = #nights }
    for i, n in ipairs(nights) do
        n.week = math.floor(Prog.DayDiff(eff.start, n.key) / 7) + 1
        n.label = labels[n.key] or nil
        n.raided = set[n.key] or (not n.extra and other[n.key]) or false
        if not n.extra then
            n.off = offAt[n.key]
            n.quiet = infer and not n.off and not n.raided and n.key >= firstPull and n.key < today or false
        end
        n.skip = n.off ~= nil and not n.raided
        axis[i] = n
        axis.byKey[n.key] = i
        local w = axis.weeks[n.week]
        if w then
            w.to = i
        else
            axis.weeks[n.week] = { from = i, to = i }
        end
    end
    return axis
end

-- Nights with no pulls --------------------------------------------------------------------------------------------------

Prog.NOT_OFF_MAX = 60 -- dismissed nights a plan keeps (the latest)

-- Dismissed nights as saved: night keys, each once, in date order, at most NOT_OFF_MAX (the latest kept).
function Prog.CleanNotOff(list)
    local out, seen = {}, {}
    for _, key in ipairs(tableOr(list)) do
        if validKey(key) and Prog.KeyTime(key) and not seen[key] then
            seen[key] = true
            out[#out + 1] = key
        end
    end
    table.sort(out)
    while #out > Prog.NOT_OFF_MAX do
        table.remove(out, 1)
    end
    return out
end

-- Raided in Edit plan: keeps keys (night keys) on your own plan's notOff (made if missing), so they aren't suggested
-- again. Leader-only bookkeeping: never sent, never in the plan text.
function Prog:DismissNights(seasonKey, team, keys)
    local own = self:EnsureOwn(seasonKey, team)
    local list = Prog.CleanNotOff(own.notOff)
    for _, key in ipairs(tableOr(keys)) do
        list[#list + 1] = key
    end
    list = Prog.CleanNotOff(list)
    own.notOff = #list > 0 and list or nil
    self:Fire()
    return list
end

-- The scheduled nights with no pulls recorded (Prog.Axis's quiet nights) not dismissed in notOff, for Edit plan:
-- { { from, to (nil for one night), keys = { night key, ... } }, ... } in date order, nights side by side on the axis
-- in the same week joined into one range (a long gap stays a line a week, so no line runs for months).
function Prog.Suggestions(axis, notOff)
    local dismissed = {}
    for _, key in ipairs(Prog.CleanNotOff(notOff)) do
        dismissed[key] = true
    end
    local out, lastIndex = {}, nil
    for i, n in ipairs(axis or {}) do
        if n.quiet and not dismissed[n.key] then
            local last = out[#out]
            if last and lastIndex == i - 1 and axis[lastIndex].week == n.week then
                last.to = n.key
                last.keys[#last.keys + 1] = n.key
            else
                out[#out + 1] = { from = n.key, keys = { n.key } }
            end
            lastIndex = i
        end
    end
    return out
end

-- The nights before a week's first on the axis (0 for week 1).
function Prog.NightsBefore(axis, week)
    local n = 0
    for _, night in ipairs(axis or {}) do
        if night.week < week then
            n = n + 1
        end
    end
    return n
end

-- The nights a plan may start on in a week, as axis indices in order: the week's scheduled nights (an extra night,
-- which any difficulty's pulls can add, never shifts which night a start night names). axis: Prog.Axis.
function Prog.StartNights(axis, week)
    local out = {}
    local w = axis and axis.weeks and axis.weeks[week]
    if w then
        for i = w.from, w.to do
            if not axis[i].extra then
                out[#out + 1] = i
            end
        end
    end
    return out
end

-- The night a difficulty's plan starts on (gp: Prog.GroupPlan), the one place that turns its startWeek and startNight
-- into a night: on the axis, night n (1 too) is the start week's n-th scheduled night, its last when it has fewer, never
-- an extra night (one before it is shaded like the nights before the start); a week with no scheduled night starts on
-- its first night; with no axis, the scheduled nights. Every night before it is shaded, and no plan or actual bar starts
-- there (Prog.Rows' base is the night before it).
function Prog.StartIndex(axis, gp, eff)
    local sw, sn = gp and gp.startWeek or 1, gp and gp.startNight or 1
    if axis then
        local list = Prog.StartNights(axis, sw)
        return list[math.min(math.max(sn, 1), #list)] or (Prog.NightsBefore(axis, sw) + 1)
    end
    local perWeek = (eff and eff.perWeek) or Prog.PER_WEEK
    return (sw - 1) * perWeek + math.min(math.max(1, sn), perWeek)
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

-- The night keys from night from to night to on the axis that count (an off night left out).
local function nightKeys(from, to, eff, slots, axis)
    local keys = {}
    for i = from, to do
        local t = Prog.NightTime(i, eff, slots, axis)
        if t and not skipped(axis, i) then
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

-- Whether counters hold pulls on a night (a night key).
local function pulledOn(c, key)
    local n = key and type(c) == "table" and type(c.nights) == "table" and c.nights[key]
    return type(n) == "table" and (tonumber(n.pulls) or 0) > 0
end

-- The night key of night index on the axis (else the scheduled nights), or nil.
local function indexKey(index, eff, slots, axis)
    local t = index and index >= 1 and Prog.NightTime(index, eff, slots, axis)
    return t and date("%Y-%m-%d", t) or nil
end

-- A boss's real progress, on the staircase: { killed, entered, pulls (to first kill, or so far; nil when an entered
-- kill has none and CRT has none), nights, offNights, killAt, killIndex, keys (the nights its bar counts), runs (one:
-- the bar's span, { from, to, fromPart, toPart }: Prog.Rows sets the parts), from, to }, or nil with no pulls and no
-- kill.
-- prevIndex: the night of the kill before it in kill order (base for the first); base: the night before the
-- difficulty's start night (Prog.StartIndex; 0 when nil), so no bar starts in the shaded nights. axis: Prog.Axis (nil: the
-- scheduled nights, none left out).
-- A kill (entered, Prog.KillValues, which wins; else CRT's recorded first kill) ends on its night, never before
-- prevIndex's. It starts the night after the kill before it, or on that same night when both fell on one night; the
-- first kill starts on the start night. A boss with pulls on the night of the kill before it starts on
-- that night too (the night is shared: Prog.Rows splits it), as does an entered kill whose Nights are more than the
-- raid nights since the kill before it. So the staircase never has a gap: every bar starts where the kill before it
-- ended (#1346). The bar is one unbroken span. nights counts its raid nights (off nights left out,
-- offNights of them), never more than the axis's nights; an entered kill's Nights wins there, as typed (nightsEntered
-- true), for the table, the tooltip and the plan comparisons, but never moves the bar's start.
-- Pulls: the entered pulls, else CRT's to the first kill, else CRT's up to that night.
-- A boss pulled but not killed runs from the night after the last kill (prevIndex), or that night when it was pulled
-- on it, to its last pulled night (today's when CRT knows no night), at least one night; its pulls are CRT's so far.
function Prog.Actual(c, eff, slots, entry, prevIndex, base, axis)
    base = base or 0
    prevIndex = math.max(prevIndex or base, base)
    local first = base + 1
    local most = math.max(1, axis and axis.total or (eff.weeks or Prog.WEEKS) * (eff.perWeek or Prog.PER_WEEK))
    entry = type(entry) == "table" and type(entry.at) == "number" and entry or nil
    local killAt = entry and entry.at or recordedKill(c)
    if killAt then
        local killKey = Prog.KillNight(killAt)
        local k = math.max(Prog.NightIndex(killKey, eff, slots, axis) or first, prevIndex, first)
        local from
        if prevIndex <= base then
            from = first
        elseif k == prevIndex or pulledOn(c, indexKey(prevIndex, eff, slots, axis)) then
            from = prevIndex
        else
            from = prevIndex + 1
        end
        if entry and entry.nights and from > prevIndex and prevIndex > base then
            -- more nights entered than the nights since the kill before it leave: the boss was pulled on that kill's
            -- night too, so its bar starts there (shared, split). Never later than the night after it.
            local j, n = k, 0
            while j > prevIndex do
                if not skipped(axis, j) then
                    n = n + 1
                end
                j = j - 1
            end
            if entry.nights > n then
                from = prevIndex
            end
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
        -- nights: the entered count as typed, else the bar's raid nights
        local raid = counted(axis, from, k)
        local typed = entry and entry.nights or nil
        return { killed = true, entered = entry and true or false, pulls = pulls, nights = typed or math.max(1, raid),
            offNights = (k - from + 1) - raid, nightsEntered = typed ~= nil,
            killAt = killAt, killIndex = k, keys = nightKeys(from, k, eff, slots, axis),
            runs = { { from = from, to = k } }, from = from, to = k }
    end
    if type(c) ~= "table" or (c.pulls or 0) <= 0 then
        return nil
    end
    local from = prevIndex + 1
    if prevIndex > base and pulledOn(c, indexKey(prevIndex, eff, slots, axis)) then
        from = prevIndex
    end
    local last = lastNight(c) or Stats.NightKey(time())
    local to = math.max(from, Prog.NightIndex(last, eff, slots, axis) or from)
    -- killed with no time recorded for it: killed, its bar where a boss in progress would be
    local killed = (c.kills or 0) > 0 and c.firstKillPull ~= nil
    local raid = counted(axis, from, to)
    return { killed = killed, pulls = killed and c.firstKillPull or c.pulls, nights = math.max(1, raid),
        offNights = (to - from + 1) - raid, keys = nightKeys(from, to, eff, slots, axis),
        runs = { { from = from, to = to } }, from = from, to = to }
end

-- One row per boss of the season's route, in the difficulty's boss order (Prog.Ordered), for a difficulty group:
-- { encounterID, name, counters, plan = { low, high, nights, offNights, from, to } or nil, entry (an entered kill) or
-- nil, actual (Prog.Actual) or nil }. Plan bars run one after another in that order from the group's start night
-- (Prog.StartIndex), each unbroken: nights raid nights plus the off nights among them (offNights). Actual bars
-- make a staircase in kill order (Prog.Actual). Also returns the slots, the group's plan (Prog.GroupPlan) and the axis
-- (Prog.Axis).
function Prog.Rows(seasonKey, group, scope, eff)
    local slots = Prog.Slots(eff.perWeek, eff.start, eff.days)
    local axis = Prog.Axis(seasonKey, scope, eff, slots)
    local gp = Prog.GroupPlan(eff, group)
    local base = Prog.StartIndex(axis, gp, eff) - 1 -- the night before the start night
    local out, night = {}, base
    for _, r in ipairs(Prog.Ordered(Prog.BossRows(seasonKey, group, scope), gp.order)) do
        local row = { encounterID = r.encounterID, name = r.name, counters = r.counters }
        local b = gp.bosses[r.encounterID]
        local v = type(b) == "table" and Prog.BossValues(b.low, b.high, b.nights)
        if v then
            local to, n = night, 0
            while n < v.nights do
                to = to + 1
                if not skipped(axis, to) then
                    n = n + 1
                end
            end
            v.from, v.to = night + 1, to
            v.offNights = (v.to - v.from + 1) - v.nights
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
        k.row.actual = Prog.Actual(k.row.counters, eff, slots, k.row.entry, prev, base, axis)
        prev = k.row.actual.killIndex
    end
    -- the bosses not killed yet: from the night after the last kill
    local seq = {}
    for _, k in ipairs(kills) do
        seq[#seq + 1] = k.row.actual
    end
    for _, row in ipairs(out) do
        if not row.prevIndex then
            row.actual = Prog.Actual(row.counters, eff, slots, nil, prev, base, axis)
            seq[#seq + 1] = row.actual
        end
    end
    Prog.SplitShared(seq)
    return out, slots, gp, axis
end

-- Bars never overlap in time: a kill night that also holds another boss's bar (the next boss pulled after the kill,
-- or two kills that night) is split between the bars on it in kill order (seq: the staircase's actuals, Prog.Actual,
-- kills in order then the bosses in progress), each its equal part: CRT keeps a boss's pulls per night, not which part
-- of the night they took, so it can't split by pulls. A bar ending there ends at its part's end (toPart, 0 to 1 of the
-- night), one starting there starts at its part's start (fromPart). Every other bar runs whole nights (fromPart 0,
-- toPart 1). Only the drawing splits: the night still counts whole for each boss on it.
function Prog.SplitShared(seq)
    local killNights, onNight = {}, {}
    for _, a in ipairs(seq) do
        if a and a.killIndex then
            killNights[a.killIndex] = true
        end
    end
    for _, a in ipairs(seq) do
        local run = a and a.runs and a.runs[1]
        if run then
            run.fromPart, run.toPart = 0, 1
            for _, i in ipairs(run.from == run.to and { run.from } or { run.from, run.to }) do
                if killNights[i] then
                    onNight[i] = onNight[i] or {}
                    table.insert(onNight[i], run)
                end
            end
        end
    end
    for i, runs in pairs(onNight) do
        if #runs > 1 then
            for j, run in ipairs(runs) do
                if run.from == i then
                    run.fromPart = (j - 1) / #runs
                end
                if run.to == i then
                    run.toPart = j / #runs
                end
            end
        end
    end
    for _, a in ipairs(seq) do
        local run = a and a.runs and a.runs[1]
        if run then
            a.fromPart, a.toPart = run.fromPart, run.toPart
        end
    end
end

-- The summary under the chart: { planned (nights), total (raid nights from the group's start night to the season's
-- end), startWeek, startNight, over (planned past total, 0 when it fits), killed, bosses, nights, pulls, against = { delta, name }
-- or nil }. nights and pulls count progression only: each boss's pulls and nights up to its first kill (all of them for
-- a boss still in progress), a night two bosses share counted once; farm pulls after a first kill are left out.
-- against compares the latest kill's night with its boss's planned last night in raid nights (Prog.RaidDelta): delta >
-- 0 nights ahead, < 0 behind. total counts the axis's raid nights from the start night (extra nights in, off nights
-- out: offNights of them, extra of the extra nights). group nil: the plan starts in week 1. axis: Prog.Axis, or
-- nil for the scheduled nights with none left out. perBoss (Against plan's Per boss, Prog.BossDelta over the killed
-- bosses with a plan) = { over (their overruns' sum, in raid nights), overBosses (how many ran over), under, underBosses
-- (the same for those under their plan), bosses }, or nil with none killed.
function Prog.Summary(rows, eff, group, axis)
    local gp = group and Prog.GroupPlan(eff, group) or { startWeek = 1, startNight = 1 }
    local sw = gp.startWeek
    local s = { planned = 0, total = math.max(0, eff.weeks * eff.perWeek - Prog.StartIndex(nil, gp, eff) + 1),
        startWeek = sw, startNight = gp.startNight, killed = 0, bosses = #rows, nights = 0, pulls = 0, offNights = 0, extra = 0 }
    if axis then
        local from = Prog.StartIndex(axis, gp, eff)
        s.total = counted(axis, from, axis.total)
        s.offNights = math.max(0, axis.total - from + 1 - s.total)
        for i = from, axis.total do
            if axis[i].extra then
                s.extra = s.extra + 1
            end
        end
    end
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
            local own = Prog.BossDelta(row)
            if own then
                local pb = s.perBoss or { over = 0, overBosses = 0, under = 0, underBosses = 0, bosses = 0 }
                s.perBoss = pb
                pb.bosses = pb.bosses + 1
                if own.delta < 0 then
                    pb.over, pb.overBosses = pb.over - own.delta, pb.overBosses + 1
                elseif own.delta > 0 then
                    pb.under, pb.underBosses = pb.under + own.delta, pb.underBosses + 1
                end
            end
        end
    end
    s.over = math.max(0, s.planned - s.total)
    if latest then
        s.against = { delta = raidDelta(axis, latest.plan.to, latest.actual.killIndex), name = latest.name }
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
-- name, status, killAt, pulls, nights, entered, hasPlan (true when the plan has the boss), planLow and planHigh (its pull range), plannedBy (the time of the
-- plan's last night) or nil, delta (the
-- planned last night against the kill's in raid nights, Prog.RaidDelta: > 0 ahead) or nil, own (the boss against its
-- own planned nights, Prog.BossDelta; a boss in progress too) or nil }. axis: Prog.Axis or nil.
function Prog.Table(rows, eff, slots, axis)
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
            t.hasPlan = true
            t.plannedBy = Prog.NightTime(row.plan.to, eff, slots, axis)
            if a and a.killed and a.killIndex then
                t.delta = raidDelta(axis, row.plan.to, a.killIndex)
            end
            t.own = Prog.BossDelta(row)
            t.planLow, t.planHigh = row.plan.low, row.plan.high -- the plan's pull range
        end
        out[#out + 1] = t
    end
    return out
end

-- Plan text --------------------------------------------------------------------------------------------------------
-- v4: "v4;w16;n2;d5,6;f2026-11-26:-:Thanksgiving,2026-12-24:2027-01-01:Holiday break,2026-09-12:+:;gnh:1;b;k;o;gmythic:3;
-- b3129:45:65:2,3130:11:11:1;k3129:2026-09-11:5:-;o3130,3129": weeks, nights a week, the raid weekdays (1 Sunday to
-- 7 Saturday, maybe none: a received plan's win over the raider's own schedule), the off and extra nights (from, then
-- to, - for one day or + for an extra night, then the name, maybe empty), then each difficulty group (Stats.GROUPS
-- order) with its start week, its bosses with values and its entered kills (date, pulls, nights; - for none), in
-- encounter ID order, and its boss order (empty: the route's). A difficulty starting past its week's first raid night
-- adds an entry to the f part, "s<group>:<night>" (like "smythic:2"), after the off nights: it starts with no date, so
-- a CRT from before start nights skips it and reads the plan from the week's first night, and a plan starting on its
-- week's first night has the same text as before (its sent state holds). v3 (the same without the d and f parts, #1341), v2
-- (without the o parts too, #1340) and v1 (#1338: "v1;w16;n2;s2026-12-01;b...", the Mythic plan from week 1, its start
-- date ignored) are still read.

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
    local out = { "v4", "w" .. (whole(eff.weeks, Prog.WEEKS_MIN, Prog.WEEKS_MAX) or Prog.WEEKS),
        "n" .. (whole(eff.perWeek, 1, Prog.PER_WEEK_MAX) or Prog.PER_WEEK) }
    out[#out + 1] = "d" .. table.concat(Prog.CleanDays(eff.days), ",")
    local f = {}
    for _, e in ipairs(Prog.CleanOff(eff.off)) do
        f[#f + 1] = e.from .. ":" .. (e.extra and "+" or e.to or "-") .. ":" .. (e.label or "")
    end
    for _, group in ipairs(Stats.GROUPS) do
        local sn = Prog.GroupPlan(eff, group).startNight
        if sn > 1 then
            f[#f + 1] = string.format("s%s:%d", group, sn)
        end
    end
    out[#out + 1] = "f" .. table.concat(f, ",")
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
GROUP_PART[4] = GROUP_PART[3]

-- A received plan's off and extra nights (its f part), a day well before the season's start (earliest) left out.
local function readOff(text, earliest)
    local list = {}
    for entry in text:gmatch("[^,]+") do
        local from, to, label = entry:match("^(%d%d%d%d%-%d%d%-%d%d):([%d%-%+]+):(.*)$")
        local early = from and earliest and (Prog.DayDiff(from, earliest) or 0) > Prog.KILL_EARLY_DAYS
        if from and not early then
            list[#list + 1] = { from = from, to = (to ~= "-" and to ~= "+") and to or nil, extra = to == "+" or nil, label = label }
        end
    end
    return Prog.CleanOff(list)
end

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
    if v > 4 then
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
    local offText, dayText
    if w and v >= 4 then
        dayText, offText, rest = rest:match("^;d([%d,]*);f([^;]*)(.*)$")
    end
    local part = GROUP_PART[v]
    if not (w and part and rest) or (v >= 4 and not offText) or rest:gsub(part, "") ~= "" then
        return nil, "not a plan"
    end
    local plan = { weeks = whole(w, Prog.WEEKS_MIN, Prog.WEEKS_MAX), perWeek = whole(n, 1, Prog.PER_WEEK_MAX), groups = {} }
    local off = readOff(offText or "", earliest)
    plan.off = #off > 0 and off or nil
    -- the start nights in the f part (a group's entry, "smythic:2")
    local startNights = {}
    for entry in (offText or ""):gmatch("[^,]+") do
        local group, n = entry:match("^s(%a+):(%d)$")
        if group then
            startNights[group] = whole(n, 1, Prog.PER_WEEK_MAX)
        end
    end
    local days = {}
    for d in (dayText or ""):gmatch("[^,]+") do
        days[#days + 1] = #d == 1 and tonumber(d) or false -- a weekday is one digit; anything else is left out
    end
    days = Prog.CleanDays(days)
    plan.days = #days > 0 and days or nil
    local known = {}
    for _, group in ipairs(Stats.GROUPS) do
        known[group] = true
    end
    for group, sw, b, k, o in rest:gmatch(part) do
        if known[group] then -- a group this version doesn't know is left out
            local sn = startNights[group]
            local g = { startWeek = whole(sw, 1, Prog.WEEKS_MAX), startNight = sn and sn > 1 and sn or nil, bosses = {}, kills = {} }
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
        plan.days = #eff.days > 0 and eff.days or nil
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
    -- an own plan sent in an older text (v1 to v3) reads "changed" now: its text is v4, so Send to team sends it again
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
