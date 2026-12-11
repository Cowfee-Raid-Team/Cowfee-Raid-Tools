local ADDON, CRT = ...

-- Timeline: builds the lanes the canvas draws. A lane is one row: its label, icon and marks.
-- There are two kinds of timeline. A recorded pull gets the deaths first, then the boss's
-- ability rows with their casts, then "Boss casts (unnamed)" for casts whose spell could not be
-- read or has no row. A reference timeline (a written plan of when the boss does what) gets the
-- deaths lane on top and then one lane per row of the reference, in file order; when a recorded
-- pull is laid over it, that pull's deaths fill the deaths lane and its casts become a row of
-- ticks at the bottom. The Journal rows are cached, so new lane tables are made instead of
-- marking them. Lanes.Build(base, rows, settings, encounterID, overlay, group, order) returns the lanes, the
-- deaths that have no time (listed apart), and extra: the phases, the length, the line where the
-- overlay pull ended, and parts (the part now in each Order phase, by phase index).

local Lanes = {}
CRT.TimelineLanes = Lanes

-- CRT's own white skull for a death (CRT_Media/Media/Skull.tga, drawn by CRT_Dev/Tools/make-media.mjs): the death
-- lanes' icon here, and View.lua's death marks read it from Lanes.SKULL. The fallback is for test harnesses without Core.lua.
local SKULL = (CRT.MEDIA or ("Interface\\AddOns\\" .. ADDON .. "\\CRT_Media\\Media\\")) .. "Skull"
Lanes.SKULL = SKULL
local UNNAMED_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

-- A row's name as rows are matched and hidden by it (timeline.rows[boss].hiddenNames): trimmed, curly
-- apostrophes made plain, lowercase.
local function trimLower(s)
    s = tostring(s or ""):gsub("\226\128\153", "'"):gsub("\226\128\152", "'")
    return (s:gsub("^%s+", ""):gsub("%s+$", "")):lower()
end
Lanes.NameKey = trimLower

-- Puts the deaths of each source on the lanes: one combined lane, or one lane per player. Deaths
-- with no time go to unknown, but only the first source's (the shown pull's, not an older one's).
-- A source laid over a reference marks its deaths, so their tooltip always names the pull.
local function addDeaths(lanes, unknown, sources, settings, combined)
    local Timeline = CRT.Timeline
    local deathLane
    if combined then
        deathLane = { key = "deaths", label = "Deaths", icon = SKULL, kind = "deaths", marks = {} }
        lanes[1] = deathLane
    end
    local byName = {}
    for i, source in ipairs(sources) do
        for _, death in ipairs(Timeline.FilterDeaths(source.deaths, settings)) do
            if type(death.t) ~= "number" then
                if i == 1 then
                    unknown[#unknown + 1] = death
                end
            else
                local lane = deathLane
                if not combined then
                    -- one lane per full name (two realms' players of one name stay two); the label drawn without the realm
                    local name = death.name or "Unknown"
                    lane = byName[name]
                    if not lane then
                        lane = { key = "death:" .. name, label = CRT.ShortName(name), name = name, class = death.class, icon = SKULL,
                            kind = "deaths", marks = {} }
                        byName[name] = lane
                        lanes[#lanes + 1] = lane
                    end
                end
                lane.marks[#lane.marks + 1] = { t = death.t, spellID = death.spellID or 0, death = death, age = i - 1, pull = source.pull, overlay = source.overlay }
            end
        end
    end
end

-- The lanes of a recorded pull, top to bottom: deaths, the ability rows that are not hidden, and
-- the unnamed casts.
local function pullLanes(pull, rows, settings, encounterID, group, opts)
    local lanes, unknown = {}, {}
    local Timeline = CRT.Timeline

    -- Deaths: the shown pull at age 0, then (with the overlay) the pulls before it at age 1, 2, ...
    local sources = { { pull = pull, deaths = pull.deaths or {} } }
    if settings.overlayOn and encounterID and pull.id then
        local recent = Timeline:RecentDeaths(encounterID, settings.overlay or 3, pull.id, group, opts and opts.seasonKey)
        if recent[1] and recent[1].pull.id == pull.id then
            sources = recent
        end
    end
    addDeaths(lanes, unknown, sources, settings, settings.deathRows ~= "player")

    -- Ability rows. A cast on a hidden row is not drawn, and does not count as unnamed either.
    local byID, shown = {}, {}
    for _, row in ipairs(rows or {}) do
        local lane = { key = "spell:" .. row.spellID, label = row.name, icon = row.icon, spellID = row.spellID, kind = "spell", marks = {},
            tags = row.tags, sectionID = row.sectionID }
        byID[row.spellID] = lane
        if not CRT.TimelineJournal:IsHidden(encounterID, row.spellID) then
            shown[#shown + 1] = lane
        end
    end
    local unnamed = { key = "unnamed", label = "Boss casts (unnamed)", icon = UNNAMED_ICON, spellID = 0, kind = "unnamed", marks = {} }
    for _, cast in ipairs(pull.casts or {}) do
        if type(cast.t) == "number" then
            local id = cast.spellID or 0
            local lane = (id ~= 0 and byID[id]) or unnamed
            lane.marks[#lane.marks + 1] = { t = cast.t, spellID = id, dur = cast.dur, age = 0 }
        end
    end
    for _, lane in ipairs(shown) do
        if #lane.marks > 0 or not settings.hideEmpty then
            lanes[#lanes + 1] = lane
        end
    end
    if #unnamed.marks > 0 then
        lanes[#lanes + 1] = unnamed
    end
    return lanes, unknown, { phases = {}, length = pull.length or 0 }
end

-- The spell of a reference row: its own [spell], else the spell of the boss's Journal row with the
-- same name (trimmed, any case), else 0. A given [spell] is never matched by name. rows is the
-- boss's Journal rows when the caller has them; the page leaves it out.
function Lanes.RowSpell(row, encounterID, rows)
    if row.spellID and row.spellID ~= 0 then
        return row.spellID
    end
    local key = trimLower(row.name)
    for _, r in ipairs(rows or CRT.TimelineJournal:Rows(encounterID)) do
        if trimLower(r.name) == key then
            return r.spellID or 0
        end
    end
    return 0
end

-- Moved phase lines: a cast belongs to the phase it was planned in (by the planned phase times),
-- moves by as much as that phase's line moved, and is hidden (not dropped from the reference) while
-- it would land at or after the next phase's start. With no moved line every cast stays where it is.
-- Returns place(t): a written cast time to where it lands now, or nil when hidden. The one rule for
-- where a reference's casts land: the Timeline's rows, the Rehearsal and the alerts' reference times
-- (Alerts/Reminders.lua FromReference) all go through it, so they always agree.
function Lanes.Placer(ref)
    local phases = ref and ref.phases or {}
    return function(t)
        local k = 0
        for i, phase in ipairs(phases) do
            if t >= (phase.planned or phase.t) then
                k = i
            end
        end
        local shifted = t
        if k > 0 then
            shifted = t + (phases[k].t - (phases[k].planned or phases[k].t))
        end
        local nextPhase = phases[k + 1]
        if nextPhase and shifted >= nextPhase.t then
            return nil
        end
        return shifted
    end
end

-- The lanes of a reference timeline: deaths, one lane per reference row in file order, and with an
-- overlay a row of ticks for that pull's casts. A row gets its spell and icon from its own [spell],
-- else from the Journal row of the same name. The deaths: a pull laid over it (picked on Recent pulls)
-- shows only its own; with none, and when the caller asks for them (opts.recentDeaths: the Review tab's
-- view), Deaths from recent pulls (settings.overlayOn) shows the group's newest settings.overlay pulls,
-- the newest at age 0 and older ones faded by age; else there are none.
local function referenceLanes(ref, rows, settings, encounterID, overlay, group, order, opts)
    local lanes, unknown = {}, {}
    local sources = {}
    local deathsLength = 0
    if overlay then
        sources[1] = { pull = overlay, deaths = overlay.deaths or {}, overlay = true }
    elseif opts and opts.recentDeaths and settings.overlayOn and type(encounterID) == "number" then
        sources = CRT.Timeline:RecentDeaths(encounterID, settings.overlay or 3, nil, group, opts.seasonKey)
        -- a pull that ran longer than the ability timeline lengthens the view past its end, so its
        -- late deaths are not cut off (the timeline's casts stop at its own length)
        for _, source in ipairs(sources) do
            deathsLength = math.max(deathsLength, source.pull.length or 0)
        end
    end
    addDeaths(lanes, unknown, sources, settings, settings.deathRows ~= "player")

    -- a boss listed only by its reference has a string key; the reference's Encounter line, or its
    -- boss found in the Journal by name, then stands in for the Journal lookups
    local eid = encounterID
    if type(eid) ~= "number" then
        local found = CRT.TimelineJournal:ResolveID(encounterID, ref)
        if found then
            eid = found
            rows = CRT.TimelineJournal:Rows(eid)
        end
    end
    local byID = {}
    for _, row in ipairs(rows or {}) do
        if byID[row.spellID] == nil then
            byID[row.spellID] = row
        end
    end
    -- rows you hid by name on the Advanced tab: a developer build only (Timeline.DevBuild)
    local mine = CRT.Timeline.DevBuild() and settings.rows and settings.rows[encounterID]
    local hiddenNames = mine and mine.hiddenNames

    local phases = ref.phases or {}
    local place = Lanes.Placer(ref)
    -- a chosen order (see Reference.PartMover) moves a part's casts to its new window first
    local move, parts = CRT.TimelineReference.PartMover(ref, order)
    local maskedCasts = 0
    for _, row in ipairs(ref.rows or {}) do
        -- on Normal/Heroic a Mythic-only row is left out entirely, its casts included
        local skip = group == "nh" and CRT.TimelineReference.MythicOnly(row)
        if not skip then
            local key = trimLower(row.name)
            local spellID = Lanes.RowSpell(row, eid, rows)
            local match = spellID ~= 0 and byID[spellID] or nil
            local icon = match and match.icon
            if not icon and spellID ~= 0 and C_Spell and C_Spell.GetSpellTexture then
                local ok, tex = pcall(C_Spell.GetSpellTexture, spellID)
                icon = ok and tex or nil
            end
            local hidden = (spellID ~= 0 and CRT.TimelineJournal:IsHidden(eid, spellID))
                or (hiddenNames and hiddenNames[key])
            if not hidden then
                local marks = {}
                for _, cast in ipairs(row.casts or {}) do
                    local moved = move(row, cast.t)
                    local at = moved and place(moved)
                    if at then
                        marks[#marks + 1] = { t = at, dur = cast.dur }
                    else
                        maskedCasts = maskedCasts + 1
                    end
                end
                lanes[#lanes + 1] = {
                    key = "ref:" .. row.name, label = row.name, color = CRT.TimelineReference.RowColor(row), lead = row.lead, kind = "reference",
                    types = row.types, spellID = spellID, icon = icon or UNNAMED_ICON, marks = marks,
                    tags = row.tags or (match and match.tags) or nil, -- the Journal's icons
                    sectionID = row.sectionID or (match and match.sectionID) or nil, -- where its Journal text is (AbilityTip)
                }
            end
        end
    end

    local extra = { phases = phases, parts = parts, masked = maskedCasts, length = math.max(ref.length or 0, overlay and overlay.length or 0, deathsLength) }
    if overlay then
        local ticks = { key = "overlay", label = "Pull " .. tostring(CRT.Timeline.PullNumber(overlay)) .. " casts", kind = "ticks", marks = {} }
        for _, cast in ipairs(overlay.casts or {}) do
            if type(cast.t) == "number" then
                ticks.marks[#ticks.marks + 1] = { t = cast.t }
            end
        end
        lanes[#lanes + 1] = ticks
        extra.endLine = overlay.length
        -- how it ended, for the end line's colour and tag: "kill", "wipe", or nil when no result was saved
        extra.endResult = (overlay.kill == true and "kill") or (overlay.kill == false and "wipe") or nil
    end
    return lanes, unknown, extra
end

-- group ("nh" or "mythic") is the difficulty shown: "nh" leaves out Mythic-only reference rows
-- and takes the death overlay from that group's pulls. Nil leaves everything in. order is the
-- chosen order of a reference's parts (a list of part names); nil draws the written order. opts
-- (optional): { recentDeaths = true, seasonKey = key } draws season-scoped recent deaths on a reference or pull;
-- timedOnly (AsShown, the Review timeline) leaves out an ability timeline's rows with no times unless labelled row = true.
function Lanes.Build(base, rows, settings, encounterID, overlay, group, order, opts)
    if not base then
        return {}, {}, { phases = {}, length = 0 }
    end
    if base.reference then
        return referenceLanes(base.reference, rows, settings, encounterID, overlay, group, order, opts)
    end
    return pullLanes(base, rows, settings, encounterID, group, opts)
end

-- The lanes as the Timeline shows them: Build, then the ability labels (yours, then the boss file's), without the
-- hidden abilities (the boss file's hidden list) and with your ignored mechanics apart. The one list the
-- view, the Rehearsal and the Mech Alerts tab all read, so they agree. Returns the lanes, the deaths with
-- no time, extra (see Build) and the ignored lanes. With opts.keepIgnored (Mech Alerts, which lists them grey) the
-- ignored lanes stay in their place in the lanes, each marked ignored = true, and are returned apart too.
function Lanes.AsShown(base, rows, settings, encounterID, overlay, group, order, opts)
    local lanes, unknown, extra = Lanes.Build(base, rows, settings, encounterID, overlay, group, order, opts)
    local Timeline = CRT.Timeline
    if Timeline.ApplyAbilities then
        lanes = Timeline:ApplyAbilities(lanes, encounterID, rows)
    end
    if opts and opts.timedOnly then
        -- the Review timeline leaves out an ability timeline's rows with no times yet, unless the ability is labelled
        -- with a row of its own (row = true); every other lane (Deaths, a recorded pull's, a Journal row) stays
        local labels = Timeline.Labels and Timeline:Labels(encounterID) or {}
        local timed = {}
        for _, lane in ipairs(lanes) do
            local label = lane.spellID and labels[lane.spellID]
            if lane.kind ~= "reference" or #(lane.marks or {}) > 0 or (label and label.row) then
                timed[#timed + 1] = lane
            end
        end
        lanes = timed
    end
    if Timeline.WithoutHidden then
        lanes = Timeline:WithoutHidden(lanes, encounterID)
    end
    local shown, ignored = Timeline:WithoutIgnored(lanes, encounterID)
    if opts and opts.keepIgnored then
        for _, lane in ipairs(ignored or {}) do
            lane.ignored = true
        end
        return lanes, unknown, extra, ignored or {}
    end
    return shown, unknown, extra, ignored or {}
end
