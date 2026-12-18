local ADDON, CRT = ...

-- Season Stats > Progression's data and sending (CRT.SeasonProgress; the tab is SeasonStats/ProgressionPage.lua): the
-- raid leader's plan for a season and team, how many pulls (low to high) and raid nights each boss should take, and
-- the team's real pulls and nights to first kill beside it, from the Season Stats counters (SeasonStats/Data.lua).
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
--   plan = { weeks, perWeek, start, bosses = { [encounterID] = { low, high, nights } }, sent }
-- weeks is the season's length (WEEKS_MIN to WEEKS_MAX), perWeek the raid nights a week (1 to 7), start the first raid
-- night as a night key ("2026-12-01", Stats.NightKey). perWeek and start may be missing until set: their defaults are
-- the Late Tracker schedule's ticked days (else 2) and the team's first pull night this season (else the season's first
-- pull, else today). sent, on your own plan only, is { hash, at, team } of the last send. A boss with no values has no
-- plan bar; low = high is a single estimate.
--
-- On the axis, night 1 is the first raid night: a date maps to week (days since start, by 7) * perWeek + its slot
-- among the week's raid nights, the schedule's ticked days counted from start's weekday when there are perWeek of them,
-- else perWeek nights spread over the week; an off-schedule date goes to the nearest slot, a date before start to
-- night 1.
--
-- Sending (raid leader or assist, in a group, out of combat): addon messages under PREFIX through CRT.Comm
-- (CRT_Core/Comm.lua: queue, throttle, encounter lockdown), "<seasonKey>|<team>|<hash>|<part>|<total>|<text>", text a
-- part of Prog.Serialise's plan text and hash its fingerprint (Comm.Fingerprint), so a damaged plan is dropped. Only a
-- plan from the leader or an assist is kept. Game calls (warcraft.wiki.gg): C_ChatInfo.RegisterAddonMessagePrefix,
-- CHAT_MSG_ADDON, Ambiguate, UnitName, InCombatLockdown, FormatShortDate (Blizzard_SharedXML/TimeUtil.lua, read
-- 2026-12-18: FormatShortDate(day, month, year)).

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

local function copyPlan(p)
    local out = { weeks = p.weeks, perWeek = p.perWeek, start = p.start, bosses = {} }
    for id, b in pairs(type(p.bosses) == "table" and p.bosses or {}) do
        out.bosses[id] = { low = b.low, high = b.high, nights = b.nights }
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
    own = shown and copyPlan(shown) or { weeks = Prog.WEEKS, bosses = {} }
    at(pdb().own, seasonKey, team, true)[team] = own
    if self:Shared(seasonKey, team) then
        at(pdb().use, seasonKey, team, true)[team] = Prog.OWN
    end
    return own
end

local function whole(v, low, high)
    v = tonumber(v)
    if not v then
        return nil
    end
    v = math.floor(v + 0.5)
    return math.max(low, math.min(high, v))
end

local function validKey(key)
    return type(key) == "string" and key:match("^%d%d%d%d%-%d%d%-%d%d$") ~= nil
end
Prog.ValidKey = validKey

-- Sets weeks, perWeek or start on your own plan (made if missing).
function Prog:SetField(seasonKey, team, field, value)
    local own = self:EnsureOwn(seasonKey, team)
    if field == "weeks" then
        own.weeks = whole(value, Prog.WEEKS_MIN, Prog.WEEKS_MAX) or own.weeks
    elseif field == "perWeek" then
        own.perWeek = whole(value, 1, Prog.PER_WEEK_MAX) or own.perWeek
    elseif field == "start" and validKey(value) then
        own.start = value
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

-- Sets (or with no values clears) one boss's plan on your own plan. Returns the values kept.
function Prog:SetBoss(seasonKey, team, encounterID, low, high, nights)
    local own = self:EnsureOwn(seasonKey, team)
    own.bosses = type(own.bosses) == "table" and own.bosses or {}
    local v = Prog.BossValues(low, high, nights)
    own.bosses[encounterID] = v
    self:Fire()
    return v
end

-- Dates --------------------------------------------------------------------------------------------------------------

-- A night key's time (noon that day), or nil.
function Prog.KeyTime(key)
    if not validKey(key) then
        return nil
    end
    local y, m, d = key:match("^(%d+)%-(%d+)%-(%d+)$")
    return time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12, min = 0, sec = 0 })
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

-- The first raid night by default: the team's first pull night this season, else the season's first pull (every
-- raid), else today.
function Prog.DefaultStart(seasonKey, scope)
    local first = firstPull(seasonKey, scope) or firstPull(seasonKey, Stats.ALL)
    return Stats.NightKey(first or time())
end

-- A plan with every field filled (a copy; plan nil gives the defaults with no bosses).
function Prog.Effective(plan, seasonKey, scope)
    plan = type(plan) == "table" and plan or {}
    return {
        weeks = whole(plan.weeks, Prog.WEEKS_MIN, Prog.WEEKS_MAX) or Prog.WEEKS,
        perWeek = whole(plan.perWeek, 1, Prog.PER_WEEK_MAX) or Prog.DefaultPerWeek(),
        start = validKey(plan.start) and plan.start or Prog.DefaultStart(seasonKey, scope),
        bosses = type(plan.bosses) == "table" and plan.bosses or {},
    }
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

-- A boss's real progress from its counters: { killed, pulls (to first kill, or so far), nights (with pulls, up to and
-- including the first kill's), killAt, keys (those nights), runs (their places on the axis), from, to }, or nil with
-- no pulls.
function Prog.Actual(c, eff, slots)
    if type(c) ~= "table" or (c.pulls or 0) <= 0 then
        return nil
    end
    local killed = (c.kills or 0) > 0 and c.firstKillPull ~= nil
    local killKey = killed and type(c.firstKillAt) == "number" and Stats.NightKey(c.firstKillAt) or nil
    local keys = {}
    for key in pairs(type(c.nights) == "table" and c.nights or {}) do
        if not killKey or key <= killKey then
            keys[#keys + 1] = key
        end
    end
    table.sort(keys)
    local seen, indices = {}, {}
    for _, key in ipairs(keys) do
        local i = Prog.NightIndex(key, eff, slots)
        if i and not seen[i] then
            seen[i] = true
            indices[#indices + 1] = i
        end
    end
    local a = { killed = killed, pulls = killed and c.firstKillPull or c.pulls, nights = #keys, killAt = killed and c.firstKillAt or nil,
        keys = keys, runs = runsOf(indices) }
    if killKey then
        a.killIndex = Prog.NightIndex(killKey, eff, slots)
    end
    if #a.runs > 0 then
        a.from, a.to = a.runs[1].from, a.runs[#a.runs].to
    end
    return a
end

-- One row per boss of the season's route, in route order: { encounterID, name, counters, plan = { low, high, nights,
-- from, to } or nil, actual (Prog.Actual) or nil }. Plan bars run one after another from night 1.
function Prog.Rows(seasonKey, group, scope, eff)
    local slots = Prog.Slots(eff.perWeek, eff.start)
    local out, night = {}, 0
    for _, r in ipairs(Stats:Rows(seasonKey, group, scope)) do
        local row = { encounterID = r.encounterID, name = r.name, counters = r.counters }
        local b = eff.bosses[r.encounterID]
        local v = type(b) == "table" and Prog.BossValues(b.low, b.high, b.nights)
        if v then
            v.from, v.to = night + 1, night + v.nights
            night = v.to
            row.plan = v
        end
        row.actual = Prog.Actual(r.counters, eff, slots)
        out[#out + 1] = row
    end
    return out, slots
end

-- The summary under the chart: { planned (nights), total (weeks * perWeek), over (planned past total, 0 when it fits),
-- killed, bosses, nights, pulls, against = { delta, name } or nil }. nights and pulls count progression only: each boss's
-- pulls and nights up to its first kill (all of them for a boss still in progress), a night two bosses share counted
-- once; farm pulls after a first kill are left out. against compares the latest kill's night with its boss's planned
-- last night: delta > 0 nights ahead, < 0 behind.
function Prog.Summary(rows, eff)
    local s = { planned = 0, total = eff.weeks * eff.perWeek, killed = 0, bosses = #rows, nights = 0, pulls = 0 }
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

-- The First kills list: killed bosses in kill order (n numbered from 1), then the rest in route order, each
-- { n, name, killAt, pulls, nights, status = "killed", "progress" (pulled) or "none" }.
function Prog.KillOrder(rows)
    local killed, rest = {}, {}
    for i, row in ipairs(rows) do
        local a = row.actual
        if a and a.killed then
            killed[#killed + 1] = { name = row.name, killAt = a.killAt, pulls = a.pulls, nights = a.nights, status = "killed", route = i }
        else
            rest[#rest + 1] = { name = row.name, status = a and "progress" or "none", pulls = a and a.pulls or 0, nights = a and a.nights or 0 }
        end
    end
    table.sort(killed, function(x, y)
        local a, b = x.killAt or 0, y.killAt or 0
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

-- Plan text --------------------------------------------------------------------------------------------------------
-- "v1;w16;n2;s2026-12-01;b3129:45:65:2,3130:11:11:1": weeks, nights a week, start, then each boss with values in
-- encounter ID order. Only an Effective plan's values (every field filled) are written.

function Prog.Serialise(eff)
    local ids = {}
    for id, b in pairs(eff.bosses or {}) do
        if type(id) == "number" and type(b) == "table" and Prog.BossValues(b.low, b.high, b.nights) then
            ids[#ids + 1] = id
        end
    end
    table.sort(ids)
    local parts = {}
    for _, id in ipairs(ids) do
        local v = Prog.BossValues(eff.bosses[id].low, eff.bosses[id].high, eff.bosses[id].nights)
        parts[#parts + 1] = string.format("%d:%d:%d:%d", id, v.low, v.high, v.nights)
    end
    return string.format("v1;w%d;n%d;s%s;b%s", eff.weeks, eff.perWeek, eff.start, table.concat(parts, ","))
end

-- A plan from its text, or nil and why.
function Prog.Parse(text)
    if type(text) ~= "string" then
        return nil, "no text"
    end
    local v, w, n, s, b = text:match("^v(%d+);w(%d+);n(%d+);s([%d%-]+);b([%d:,]*)$")
    if not v then
        return nil, "not a plan"
    end
    if tonumber(v) ~= 1 then
        return nil, "a newer plan version"
    end
    if not validKey(s) then
        return nil, "a bad start date"
    end
    local plan = { weeks = whole(w, Prog.WEEKS_MIN, Prog.WEEKS_MAX), perWeek = whole(n, 1, Prog.PER_WEEK_MAX), start = s, bosses = {} }
    for id, low, high, nights in b:gmatch("(%d+):(%d+):(%d+):(%d+)") do
        local vals = Prog.BossValues(low, high, nights)
        if vals then
            plan.bosses[tonumber(id)] = vals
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
    local plan, err = Prog.Parse(text)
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
-- defaults as sent (perWeek, start) and when it went. Returns true when it was queued.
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
        plan.perWeek, plan.start, plan.weeks = eff.perWeek, eff.start, eff.weeks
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
