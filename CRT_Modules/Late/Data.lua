local ADDON, CRT = ...

-- The late tracker. A raid night starts from the weekly schedule or from "Start raid now". Everyone
-- in the chosen Raid Groups layout who is not in your group at the start is late, and their clock
-- runs until they join. If they never join, it stops when the raid ends: the group disbands, End raid
-- is pressed, or MAX_HOURS pass. Only the first join counts. The running night is saved in
-- CRTDB.late.current so it survives a reload, and finished nights go to CRTDB.late.history.
-- Times are time() values, so the schedule follows this computer's clock.
-- Team raids: each night is stamped team = true or false, whether the team raid check (CRT.Team,
-- CRT_Core/Team.lua) said team at its start (tonight's team wasn't Pug), and teamName, that team's name; nights
-- saved before have no stamp and count as team raids. With
-- Only record team raids on (CRTDB.late.onlyTeam, the default) the schedule's start waits, within its window,
-- until the group is a team raid, checked again on every tick and when the check's answer changes. Start raid
-- now always starts. History's Team filter keeps one team's nights apart (Late:Nights, Late:TeamFilter).

local Late = { listeners = {} }
CRT.Late = Late

local MAX_HOURS = 8 -- a night still running after this long ends on its own
local AUTO_WINDOW = 5 * 60 -- a scheduled start only fires this soon after the start time
local CHECK_EVERY = 5 -- seconds between schedule and roster checks
local DISBAND_DELAY = 3 -- seconds out of a group before the night counts as disbanded

local function ldb()
    return CRT.db.late
end

function Late:OnChange(fn)
    self.listeners[#self.listeners + 1] = fn
end

function Late:Fire()
    for _, fn in ipairs(self.listeners) do
        fn()
    end
end

function Late:Settings()
    return ldb()
end

function Late:Set(field, value)
    ldb()[field] = value
    self:Fire()
end

function Late:SetDay(wday, on)
    ldb().days[wday] = on or nil
    self:Fire()
end

function Late:Current()
    return ldb().current
end

function Late:History()
    return ldb().history
end

-- Team raids ---------------------------------------------------------------

-- The team raid check, read only here: whether the group is a team raid now. With no check loaded, true.
local function teamNow()
    local Team = CRT.Team
    if not (Team and Team.IsTeam) then
        return true
    end
    local ok, team = pcall(Team.IsTeam, Team)
    return not ok or team == true
end
Late.TeamNow = teamNow

-- Tonight's team's name now in a raid group, or nil (outside one, or with no check loaded).
local function teamNameNow()
    local Team = CRT.Team
    if not (Team and Team.TeamNow) then
        return nil
    end
    local ok, name = pcall(Team.TeamNow, Team)
    return ok and type(name) == "string" and name or nil
end
Late.TeamNameNow = teamNameNow

-- Whether a night was a team raid (saved before team raids: yes).
function Late.IsTeam(night)
    return type(night) == "table" and night.team ~= false
end

-- History's Team filter (CRT_Core/TeamFilter.lua, Season Stats' scopes): "all" (or nil), "team" (Before teams) or a
-- team's name. With no team check loaded, every night is in every scope's list, as before.
local ALL = "all"

-- The saved nights in a scope of the Team filter, by each night's team and teamName stamps.
function Late:Nights(scope)
    local history = ldb().history
    local Team = CRT.Team
    if scope == nil or scope == ALL or not (Team and Team.InFilter) then
        return history
    end
    local out = {}
    for _, night in ipairs(history) do
        if Team.InFilter(scope, night.team, night.teamName) then
            out[#out + 1] = night
        end
    end
    return out
end

-- History's Team filter over the saved nights: the scope in use for the key picked (nil for none: tonight's team
-- while it has nights, else All), the dropdown's entries, and whether it shows (nights of two teams or more).
function Late:TeamFilter(picked)
    local Team = CRT.Team
    if not (Team and Team.FilterPick) then
        return ALL, {}, false
    end
    local history = ldb().history
    return Team:FilterPick(picked, history), Team:FilterOptions(history), Team:FilterUseful(history)
end

-- Schedule ---------------------------------------------------------------

local function dayKey(t)
    return date("%Y-%m-%d", t)
end

-- The scheduled start on the day of t, or nil if that is not a raid day.
local function scheduledStart(t)
    local s = ldb()
    local d = date("*t", t)
    if not s.days[d.wday] then
        return nil
    end
    return time({ year = d.year, month = d.month, day = d.day, hour = s.hour, min = s.minute, sec = 0 })
end

-- The next scheduled start from now, within a week, or nil when no day is ticked.
function Late:NextScheduled(now)
    now = now or time()
    for i = 0, 7 do
        local start = scheduledStart(now + i * 86400)
        if start and start >= now then
            return start
        end
    end
    return nil
end

-- The night --------------------------------------------------------------

-- Lowercased, de-duplicated names from the expected layout, or nil and a reason.
local function expectedKeys()
    local preset = CRT.Groups:Find(CRT.Groups:Active())
    if not preset then
        return nil, "Make a layout active on Raid Groups (or pick it on the Late Tracker's Settings tab) first."
    end
    local keys, seen = {}, {}
    for i = 1, CRT.Groups.NUM_SLOTS do
        local key = preset.slots[i]
        if key and key ~= "" and not seen[key:lower()] then
            seen[key:lower()] = true
            keys[#keys + 1] = key
        end
    end
    if #keys == 0 then
        return nil, "The expected roster '" .. preset.name .. "' has no names in it."
    end
    return keys, preset.name
end

-- Marks everyone now in your group as joined at the time given. Only the first join counts.
function Late:Scan(at)
    local night = ldb().current
    if not night then
        return
    end
    local lookup = CRT.Groups.MakeLookup(CRT.Groups:ReadRoster())
    local changed = false
    for _, p in ipairs(night.players) do
        if not p.joinedAt and lookup(p.key) then
            p.joinedAt = at
            changed = true
        end
    end
    if changed then
        self:Fire()
    end
end

-- how is "schedule" or "button". A running night is replaced, not kept.
function Late:Start(how, startedAt)
    local keys, nameOrError = expectedKeys()
    if not keys then
        CRT:Print(nameOrError)
        return false
    end
    local s = ldb()
    local night = {
        id = s.nextId,
        startedAt = startedAt,
        how = how,
        layout = nameOrError,
        grace = s.grace,
        team = teamNow(),
        teamName = teamNameNow(),
        hadGroup = IsInGroup() and true or false,
        players = {},
    }
    s.nextId = s.nextId + 1
    for _, key in ipairs(keys) do
        night.players[#night.players + 1] = { key = key }
    end
    s.current = night
    -- Finished invites don't carry over (Groups/Invite.lua); open ones keep going, so a player invited
    -- before the start still moves to their group when they join.
    if CRT.Invite then
        CRT.Invite:Prune()
    end
    -- A start by hand on a raid day replaces that day's scheduled start.
    s.lastAuto = dayKey(startedAt)
    self:Scan(startedAt)
    self:Fire()
    return true
end

-- reason is "disband", "button", "timeout" or "offline".
function Late:End(reason, at)
    local s = ldb()
    local night = s.current
    if not night then
        return
    end
    night.endedAt = at
    night.endReason = reason
    for _, p in ipairs(night.players) do
        if not p.joinedAt then
            p.never = true
        end
    end
    s.history[#s.history + 1] = night
    s.current = nil
    if CRT.Invite then
        CRT.Invite:Reset()
    end
    self:Fire()
end

-- Editing tonight's roster: the list starts as the expected Raid Groups layout, and these change it
-- for the running night only, never the layout itself.

local function findPlayer(night, key)
    local lower = key:lower()
    for i, p in ipairs(night.players) do
        if p.key:lower() == lower then
            return i, p
        end
    end
end

-- Adds someone who should be here tonight. If they are in your group now, they count as joined now.
-- Returns false and a reason when nothing changed.
function Late:AddPlayer(key)
    local night = ldb().current
    key = CRT.Groups.Normalize(key or "")
    if not night then
        return false, "No raid night is running."
    end
    if key == "" then
        return false, "Type a name first."
    end
    if findPlayer(night, key) then
        return false, Ambiguate(key, "none") .. " is already on tonight's list."
    end
    night.players[#night.players + 1] = { key = key, added = true }
    self:Scan(time())
    self:Fire()
    return true
end

-- Takes someone off tonight's list, so they don't count as late or missing. Returns what Late:RestorePlayer needs to
-- put them back as they were (the page's Undo), or nil when they weren't on it.
function Late:RemovePlayer(key)
    local night = ldb().current
    local i = night and findPlayer(night, key)
    if i then
        local p = night.players[i]
        local undo = { night = night, player = p, index = i, hadList = night.removed ~= nil,
            wasMarked = night.removed and night.removed[p.key:lower()] }
        -- Remembered, so a later update from the layout doesn't put them back.
        night.removed = night.removed or {}
        night.removed[p.key:lower()] = true
        table.remove(night.players, i)
        self:Fire()
        return undo
    end
end

-- Puts a removed player back where they were on tonight's list, join time and all. False when that night isn't
-- running any more or they are on the list again.
function Late:RestorePlayer(undo)
    local night = undo and ldb().current
    if not (night and night == undo.night) or findPlayer(night, undo.player.key) then
        return false
    end
    table.insert(night.players, math.min(undo.index, #night.players + 1), undo.player)
    if night.removed then
        night.removed[undo.player.key:lower()] = undo.wasMarked
        if not undo.hadList and next(night.removed) == nil then
            night.removed = nil -- as it was before the first removal
        end
    end
    self:Fire()
    return true
end

-- Brings tonight's list in line with the expected roster layout as it is saved now, keeping the
-- clock and everyone's join times. A name new to the layout is added: on time if they are in your
-- group now (a last-minute roster change), else not here with the clock from the start. A name gone
-- from the layout is taken off, unless it was added by hand. Names removed by hand stay off.
-- Returns how many were added and removed, or nil and a reason.
function Late:SyncLayout()
    local night = ldb().current
    if not night then
        return nil, "No raid night is running."
    end
    local keys, nameOrError = expectedKeys()
    if not keys then
        return nil, nameOrError
    end
    local wanted = {}
    for _, key in ipairs(keys) do
        wanted[key:lower()] = key
    end
    local lookup = CRT.Groups.MakeLookup(CRT.Groups:ReadRoster())
    local added, removed = 0, 0
    for lower, key in pairs(wanted) do
        if not findPlayer(night, key) and not (night.removed and night.removed[lower]) then
            local p = { key = key }
            if lookup(key) then
                p.joinedAt = night.startedAt
            end
            night.players[#night.players + 1] = p
            added = added + 1
        end
    end
    for i = #night.players, 1, -1 do
        local p = night.players[i]
        if not p.added and not wanted[p.key:lower()] then
            table.remove(night.players, i)
            removed = removed + 1
        end
    end
    night.layout = nameOrError
    if added + removed > 0 then
        self:Fire()
    end
    return added, removed
end

-- Counts someone as here on time, for a player who was here under another name or excused.
function Late:SetOnTime(key)
    local night = ldb().current
    if not night then
        return
    end
    local _, p = findPlayer(night, key)
    if p then
        p.joinedAt = night.startedAt
        p.never = nil
        self:Fire()
    end
end

function Late:Delete(id)
    local history = ldb().history
    for i, night in ipairs(history) do
        if night.id == id then
            table.remove(history, i)
            self:Fire()
            return
        end
    end
end

function Late:Find(id)
    for _, night in ipairs(ldb().history) do
        if night.id == id then
            return night
        end
    end
end

-- Seconds a player was late, from the start until they joined, or until the night ended or now. A player
-- marked Not expected (p.excluded) was never late.
function Late.Seconds(night, p, now)
    if p.excluded then
        return 0
    end
    local stop = p.joinedAt or night.endedAt or now or time()
    return math.max(0, stop - night.startedAt)
end

-- Late means joined (or still missing) more than the night's grace minutes after the start.
function Late.IsLate(night, p, now)
    return Late.Seconds(night, p, now) > (night.grace or 0) * 60
end

-- How a player did on a night: "ontime", "late" (joined after the grace) or "noshow" (never joined,
-- and the night ran past the grace). This is the one rule for the History, the Totals and the Raider
-- Score. A player who never joined a night that ended inside the grace is on time, as nothing shows
-- they were late, even though the saved night marks them never joined (p.never).
-- Meant for ended nights. On a running night "noshow" only means "not here yet", so the Tonight view
-- keeps its own wording and does not use this.
-- A player marked Not expected on the History's Edit night is "excluded": left out of the night's lists, counts,
-- totals and scores (read the night's players through Late.Counted).
function Late.Status(night, p, now)
    if p.excluded then
        return "excluded"
    end
    if not Late.IsLate(night, p, now) then
        return "ontime"
    end
    return p.joinedAt and "late" or "noshow"
end

-- A night's players who count: everyone but those marked Not expected, in saved order.
function Late.Counted(night)
    local out = {}
    for _, p in ipairs(night.players or {}) do
        if not p.excluded then
            out[#out + 1] = p
        end
    end
    return out
end

-- Editing a saved night (History > Edit night) ----------------------------------------------------
-- The first edit of a player keeps the tracker's own join time as p.recordedAt (nil if they never joined), so Late can
-- be picked again later, and marks them p.edited. Saved nights from before have neither field and read as they did.

-- The join time the tracker recorded for a player: p.recordedAt once edited, else their join time. nil if they never
-- joined.
function Late.RecordedJoin(p)
    if p.edited then
        return p.recordedAt
    end
    return p.joinedAt
end

-- Whether Late can be picked for a player: the tracker recorded a join after the night's grace.
function Late.CanBeLate(night, p)
    local at = Late.RecordedJoin(p)
    return at ~= nil and at - night.startedAt > (night.grace or 0) * 60
end

local EDIT_STATUS = { ontime = true, late = true, noshow = true, excluded = true }

-- Sets how a player did on a saved night: "ontime" (joined at the start), "late" (joined at the recorded time),
-- "noshow" (never joined) or "excluded" (Not expected: left out of the night). Any choice but "excluded" puts a
-- Not expected player back. Returns false and a reason when nothing changed.
function Late:SetStatus(nightId, key, status)
    local night = self:Find(nightId)
    if not night then
        return false, "That night isn't saved."
    end
    local _, p = findPlayer(night, key or "")
    if not p then
        return false, "That player isn't on the night."
    end
    if not EDIT_STATUS[status] then
        return false, "Pick On time, Late, No-show or Not expected."
    end
    if status == "late" and not Late.CanBeLate(night, p) then
        return false, "No join time after the grace was recorded for " .. Ambiguate(p.key, "none") .. "."
    end
    if Late.Status(night, p) == status then
        return true
    end
    if p.recordedAt == nil and not p.edited then
        p.recordedAt = p.joinedAt
    end
    p.edited = true
    if status == "excluded" then
        p.excluded = true
    else
        p.excluded = nil
        if status == "ontime" then
            p.joinedAt = night.startedAt
            p.never = nil
        elseif status == "late" then
            p.joinedAt = p.recordedAt
            p.never = nil
        else
            -- as Late:End marks a player who never joined
            p.joinedAt = nil
            p.never = true
        end
    end
    self:Fire()
    return true
end

-- One row per player across the saved nights (in a scope of the Team filter, Late:Nights; all of them by default), by
-- Late.Status: nights expected, nights late (no-shows included), no-shows, and total seconds late. Sorted most
-- late first. Players marked Not expected are left out.
function Late:Totals(scope)
    local byKey, out = {}, {}
    for _, night in ipairs(self:Nights(scope)) do
        for _, p in ipairs(Late.Counted(night)) do
            local lower = p.key:lower()
            local t = byKey[lower]
            if not t then
                t = { key = p.key, nights = 0, late = 0, never = 0, seconds = 0 }
                byKey[lower] = t
                out[#out + 1] = t
            end
            t.nights = t.nights + 1
            local status = Late.Status(night, p)
            if status ~= "ontime" then
                t.late = t.late + 1
                t.seconds = t.seconds + Late.Seconds(night, p)
                if status == "noshow" then
                    t.never = t.never + 1
                end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.late ~= b.late then
            return a.late > b.late
        end
        if a.seconds ~= b.seconds then
            return a.seconds > b.seconds
        end
        return a.key:lower() < b.key:lower()
    end)
    return out
end

-- Checks ------------------------------------------------------------------

local waitedForTeam -- the day the schedule's start waited for a team raid

function Late:Tick()
    local s = ldb()
    local now = time()
    local night = s.current
    if night then
        if now - night.startedAt >= MAX_HOURS * 3600 then
            self:End("timeout", night.startedAt + MAX_HOURS * 3600)
        else
            if IsInGroup() then
                night.hadGroup = true
            end
            self:Scan(now)
        end
        return
    end
    local today = dayKey(now)
    if s.lastAuto == today then
        return
    end
    local start = scheduledStart(now)
    if not start or now < start then
        return
    end
    if now - start <= AUTO_WINDOW and IsInGroup() then
        if s.onlyTeam and not teamNow() then
            -- Only record team raids: wait, within the window, for the group to be one
            waitedForTeam = today
            return
        end
        if self:Start("schedule", start) then
            CRT:Print("Raid night started from the schedule. Late Tracker: /crt late")
        else
            s.lastAuto = today
        end
    elseif now - start > AUTO_WINDOW then
        -- Without a group at the start time there is no way to tell who was on time.
        s.lastAuto = today
        if waitedForTeam == today then
            CRT:Print(format("Tonight's %s start passed while the group wasn't a team raid, so it is not tracked. Press Start raid now on the Late Tracker page to track from now.", date("%H:%M", start)))
        else
            CRT:Print(format("Tonight's %s start passed while you were not in a group, so it is not tracked. Press Start raid now on the Late Tracker page to track from now.", date("%H:%M", start)))
        end
    end
end

local disbandToken = 0

local function onRosterUpdate()
    local night = ldb().current
    if not night then
        return
    end
    if IsInGroup() then
        night.hadGroup = true
        Late:Scan(time())
        return
    end
    if not night.hadGroup then
        return
    end
    -- Wait a moment so a loading screen or a brief roster gap does not end the night.
    disbandToken = disbandToken + 1
    local token = disbandToken
    local leftAt = time()
    C_Timer.After(DISBAND_DELAY, function()
        if token == disbandToken and ldb().current == night and not IsInGroup() then
            Late:End("disband", leftAt)
            CRT:Print("The raid group disbanded, so tonight's late tracking ended.")
        end
    end)
end

-- During a raid night, tonight's list follows the active layout straight away: when another layout
-- is made active, and when the active one is saved with changes (Raid Groups saves edits to the
-- layout when Keep changes is ticked). Clocks and join times are kept.
CRT.Groups:OnChange(function()
    local night = ldb().current
    if not night or not CRT.Groups:Active() then
        return
    end
    local added, removed = Late:SyncLayout()
    if added and added + removed > 0 then
        CRT:Print(format("Tonight's late list follows %s: %d added, %d taken off. The clock keeps running.", night.layout or "the roster", added, removed))
    end
end)

-- The group became a team raid (or stopped being one): a scheduled start waiting for it is checked at once.
if CRT.Team and CRT.Team.OnChange then
    CRT.Team:OnChange(function()
        if CRT.db and not ldb().current then
            Late:Tick()
        end
    end)
end

-- Merging a team into another (Team:Merge, CRT_Core/TeamList.lua): every night stamped with from's name, saved or
-- running, is stamped with into's (restamp, Team.Restamp, handed in by Team:Merge). Returns how many.
function Late:MergeTeam(from, into, restamp)
    if type(restamp) ~= "function" then
        return 0
    end
    local s = ldb()
    local nights = { s.current }
    for _, night in ipairs(s.history or {}) do
        nights[#nights + 1] = night
    end
    local n = 0
    for _, night in ipairs(nights) do
        if restamp(night, from, into) then
            n = n + 1
        end
    end
    if n > 0 then
        self:Fire()
    end
    return n
end

if CRT.Team and CRT.Team.OnTeamData then
    CRT.Team:OnTeamData({
        merge = function(from, into, restamp)
            return { nights = Late:MergeTeam(from, into, restamp) }
        end,
    })
end

local driver = CreateFrame("Frame")
driver:RegisterEvent("PLAYER_LOGIN")
driver:RegisterEvent("GROUP_ROSTER_UPDATE")
driver:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        C_Timer.NewTicker(CHECK_EVERY, function()
            Late:Tick()
        end)
        -- If the group disbanded while you were logged out, end the night now.
        C_Timer.After(10, function()
            local night = ldb().current
            if night and night.hadGroup and not IsInGroup() then
                Late:End("offline", time())
            end
        end)
    elseif event == "GROUP_ROSTER_UPDATE" then
        onRosterUpdate()
    end
end)
