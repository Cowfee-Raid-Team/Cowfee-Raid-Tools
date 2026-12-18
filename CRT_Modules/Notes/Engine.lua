local ADDON, CRT = ...

-- Runs a note's timers on the alerts engine (Alerts/Engine.lua). On ENCOUNTER_START the engine asks this
-- file for the note that matches the boss, and every timer counts down from the start of its phase.
-- There is no phase-change event an addon can use in Midnight, so phases after the first start when
-- someone presses Next phase (or /crt note next). /crt note test starts the active note at once, to try
-- it out of an encounter. The note is the engine's "note" block: one item per timer.

local Notes = CRT.Notes
local Alerts = CRT.Alerts
local Rules = CRT.AlertRules
local Engine = { running = false, runId = 0 }
CRT.NoteEngine = Engine

local note       -- the parsed note being run
local noteRunId  -- the engine run the note belongs to; any other run drops it
local claiming   -- true while Engine:Start starts the engine run for its note

local TOKEN_SECONDS = 5 -- how long the words that match you (or the player previewed as) are kept

-- Melee specializations, used for the "melee" and "ranged" tags (Engine.Position): the melee damage specs, and the
-- two melee healers. A spec not listed counts as ranged.
local MELEE_SPECS = {
    [70] = true, -- Retribution Paladin
    [71] = true, [72] = true, -- Arms, Fury Warrior
    [251] = true, [252] = true, -- Frost, Unholy Death Knight
    [259] = true, [260] = true, [261] = true, -- Rogue
    [269] = true, -- Windwalker Monk
    [577] = true, -- Havoc Demon Hunter
    [103] = true, -- Feral Druid
    [255] = true, -- Survival Hunter
    [263] = true, -- Enhancement Shaman
}
-- The melee healers, Holy Paladin and Mistweaver Monk, by their spec words' SpecializationIDs (Notes/SpecWords.lua,
-- which loads first), so each ID is written in one place.
for _, word in ipairs({ "HolyPaladin", "Mistweaver" }) do
    local e = CRT.NoteSpecs and CRT.NoteSpecs.Read and CRT.NoteSpecs.Read(word)
    if e then
        MELEE_SPECS[e.spec] = true
    end
end
Engine.MELEE_SPECS = MELEE_SPECS

-- Melee or ranged, for everyone (Alex, 2026-10-31): every tank is melee; a healer or a DPS (or a role not known) is
-- melee when its spec is in MELEE_SPECS, else ranged. The one rule for the note alerts' "melee" and "ranged" tags
-- and the reminders' importer (Timeline/ImportReminders.lua).
function Engine.Position(role, specID)
    if role == "TANK" then
        return "melee"
    end
    return (specID and MELEE_SPECS[specID]) and "melee" or "ranged"
end

local function specIdAndRole()
    local info = C_SpecializationInfo
    local getSpec = (info and info.GetSpecialization) or GetSpecialization
    local getInfo = (info and info.GetSpecializationInfo) or GetSpecializationInfo
    if not (getSpec and getInfo) then
        return nil, nil
    end
    local ok, index = pcall(getSpec)
    if not ok or not index then
        return nil, nil
    end
    local ok2, id, _, _, _, role = pcall(getInfo, index)
    if ok2 then
        return id, role
    end
    return nil, nil
end

-- Adds the tag words for one of Parse.lua's ROLE_WORDS keys ("everyone", "tank", "melee", ...) to t.
local function addRoleWords(t, key)
    for _, w in ipairs(CRT.NoteParser.ROLE_WORDS[key]) do
        t[w] = true
    end
end

-- The words that match you: your name, your role, and melee or ranged (Engine.Position, every role).
local myTokens, tokensAt
local function tokens()
    if myTokens and tokensAt and GetTime() - tokensAt < TOKEN_SECONDS then
        return myTokens
    end
    local t = {}
    addRoleWords(t, "everyone")
    local name = UnitName("player")
    if name then
        t[name:lower()] = true
    end
    local specId, specRole = specIdAndRole()
    local role = UnitGroupRolesAssigned("player")
    if not role or role == "NONE" then
        role = specRole
    end
    if role == "TANK" then
        addRoleWords(t, "tank")
    elseif role == "HEALER" then
        addRoleWords(t, "healer")
    else
        addRoleWords(t, "dps")
    end
    addRoleWords(t, Engine.Position(role, specId))
    myTokens, tokensAt = t, GetTime()
    return t
end

local function readable(v)
    local T = CRT.Timeline
    if T and T.readable then
        return T.readable(v)
    end
    return true
end

-- Your class file ("DEATHKNIGHT"). Which words name it ("Death Knight", "DEATHKNIGHT", the client's own name)
-- is Parse.lua's class words, the one table of them.
-- Only IsMine and assignment lines read it: a class word is common in ordinary sentences, so it never marks
-- other free text as yours.
local myClass, classAt
local function myClassFile()
    if classAt and GetTime() - classAt < TOKEN_SECONDS then
        return myClass
    end
    local file
    if UnitClass then
        local ok, _, f = pcall(UnitClass, "player")
        if ok and readable(f) and type(f) == "string" and f ~= "" then
            file = f
        end
    end
    myClass, classAt = file, GetTime()
    return file
end

-- Your raid group number. In a party or solo you count as group 1.
local function mySubgroup()
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            if UnitIsUnit("raid" .. i, "player") then
                local _, _, subgroup = GetRaidRosterInfo(i)
                return subgroup
            end
        end
    end
    return 1
end

-- The group number a tag names: "G1", "Grp1" or "Group1" in one word, or "G", "Grp" or "Group"
-- followed by a number as the next word, so "Group 1" works too. Returns the number and how many
-- words it used, or nil. The words are Parse.lua's GROUP_WORDS.
local function groupTag(word, nextWord)
    local GROUP_WORDS = CRT.NoteParser.GROUP_WORDS
    local prefix, number = word:match("^(%a+)(%d)$")
    if prefix and GROUP_WORDS[prefix] then
        return tonumber(number), 1
    end
    if GROUP_WORDS[word] and nextWord and nextWord:match("^%d$") then
        return tonumber(nextWord), 2
    end
    return nil
end

-- Preview as (a rehearsal): the words that match another player, their name and, when CRT.AlertRoster
-- knows it, their class. Their role, spec and group can't be known, so those tags never match them.
-- Kept for a few seconds per name, as your own are, since the windows ask for every line.
local preview = {}
local function previewTokens(name)
    if preview.name == name and preview.at and GetTime() - preview.at < TOKEN_SECONDS then
        return preview.t, preview.class
    end
    local t = {}
    addRoleWords(t, "everyone")
    local short = name:lower():gsub("%-.*$", "")
    t[short] = true
    local Roster = CRT.AlertRoster
    local class = Roster and Roster.ClassOf and Roster:ClassOf(name) or nil
    if not (readable(class) and type(class) == "string") then
        class = nil
    end
    preview.name, preview.at, preview.t, preview.class = name, GetTime(), t, class
    return t, class
end

-- Forgets the words kept for you and for Preview as, so the next question reads them again: your role,
-- spec or group just changed (the note windows call it on those events).
function Engine:ResetTokens()
    myTokens, classAt, preview.at = nil, nil, nil
    local Specs = CRT.NoteSpecs
    if Specs and Specs.Reset then
        Specs.Reset()
    end
end

-- Whether spec word e (slot n, or nil) is you, or the player previewed as (as): a word with no number when you
-- play that spec now (their spec seen last, Groups.CachedSpec, for the one previewed); a numbered word when you
-- are the one player it means (Notes/SpecWords.lua's Matching, with the note's slot counts info). An unknown
-- spec is never a match.
local function specIsMine(e, n, info, as)
    local Groups, Specs = CRT.Groups, CRT.NoteSpecs
    if n == nil then
        local spec
        if as then
            spec = Groups and Groups.CachedSpec and Groups.CachedSpec(as)
        else
            spec = specIdAndRole()
        end
        return readable(spec) and spec ~= nil and spec == e.spec
    end
    local list = Specs.Matching(e, n, info)
    if #list ~= 1 then
        return false
    end
    if not as then
        return list[1].me and true or false
    end
    local key = Groups and Groups.Normalize and Groups.Normalize(as) or as
    return list[1].key:lower() == key:lower()
end

-- Whether a timer is for you: your name, your role, your class, your spec (a spec word, specIsMine), everyone,
-- or your raid group. A name in a tag may carry a realm, which is ignored. A class name of several words may be
-- split over them, and is read as one class first, so "Demon Hunter" is never a Hunter's (Parse.lua's class words).
-- In a rehearsal, Preview as decides instead: "*" takes every tagged line (an untagged line is for no
-- one, so it still shows only in the timers window), and a player's name takes their lines.
local tagsMatch
function Engine:IsMine(item)
    local as = Alerts.PreviewAs and Alerts:PreviewAs()
    if as == "*" then
        return #item.tags > 0
    end
    return tagsMatch(item, as)
end

-- A player TagsMatch was given as a table (resolveWho): the words that match them, their name, role words, melee or
-- ranged when it can be told (a tank, or a known spec: Engine.Position), and their class file (any spelling the class
-- words read, Parse.lua's ClassOf). A field they lack matches nothing.
local function personTokens(p)
    local t = {}
    addRoleWords(t, "everyone")
    if type(p.name) == "string" and p.name ~= "" then
        t[(p.name:lower():gsub("%-.*$", ""))] = true
    end
    local role = p.role
    if role == "TANK" then
        addRoleWords(t, "tank")
    elseif role == "HEALER" then
        addRoleWords(t, "healer")
    elseif role == "DAMAGER" then
        addRoleWords(t, "dps")
    end
    if role == "TANK" or type(p.spec) == "number" then
        addRoleWords(t, Engine.Position(role, p.spec))
    end
    local class = type(p.class) == "string" and CRT.NoteParser.ClassOf(p.class) or nil
    return t, class
end

-- Whether spec word e (slot n) is the player p of a table: a word with no number when p.spec is that spec; a numbered
-- word when p is the one player it means (specIsMine by their name). No spec, no name: no match.
local function personSpec(e, n, info, p)
    if n == nil then
        return type(p.spec) == "number" and p.spec == e.spec
    end
    return type(p.name) == "string" and p.name ~= "" and specIsMine(e, n, info, p.name)
end

-- Whether a line's tags (item: { tags, specInfo }, a timer or a ready check line) name you (as nil), the player named
-- as (Preview as: a name), or a player as a table (TagsMatch's resolveWho), the one rule IsMine and Parse.lua's
-- ReadyFor share.
function tagsMatch(item, as)
    local tags = item.tags
    local mine, myFile
    local person = type(as) == "table" and as or nil
    if person then
        mine, myFile = personTokens(person)
    elseif as then
        mine, myFile = previewTokens(as)
    else
        mine, myFile = tokens(), myClassFile()
    end
    local subgroup
    local classAtWord = CRT.NoteParser.ClassAt
    local readSpec = CRT.NoteSpecs and CRT.NoteSpecs.ReadTag
    local i = 1
    while i <= #tags do
        local word = tags[i]:lower():gsub("%-.*$", "")
        if mine[word] then
            return true
        end
        local spec, slot = nil, nil
        if readSpec then
            spec, slot = readSpec(tags[i])
        end
        local class, n = classAtWord(tags, i)
        local number, used = groupTag(word, tags[i + 1])
        if spec then
            if person then
                if personSpec(spec, slot, item.specInfo, person) then
                    return true
                end
            elseif specIsMine(spec, slot, item.specInfo, as) then
                return true
            end
            i = i + 1
        elseif class then
            if class == myFile then
                return true
            end
            i = i + n -- the whole class name: its last word is not read again as a class of its own
        elseif number then
            -- another player's group can't be known (a table may give it), so a group tag never matches them
            if person then
                if person.group == number then
                    return true
                end
            elseif not as then
                subgroup = subgroup or mySubgroup()
                if number == subgroup then
                    return true
                end
            end
            i = i + used
        else
            i = i + 1
        end
    end
    return false
end

-- Whether a timer stays when "Show only me" is on: it is yours, or it has no tag, which means everyone.
function Engine:IsForMe(item)
    return #item.tags == 0 or self:IsMine(item)
end

-- A value the game gives, or nil when it is secret or not of type kind.
local function plain(v, kind)
    if readable(v) and type(v) == kind then
        return v
    end
    return nil
end

-- Whether name (any realm) is yours.
local function isMyName(name)
    local mine = plain(UnitName and UnitName("player"), "string")
    return mine ~= nil and (name:lower():gsub("%-.*$", "")) == mine:lower()
end

-- A unit token's player as a table: name ("Name-Realm" from another realm, so a numbered spec word finds them), class
-- file, role, raid group (a party is group 1, as mySubgroup counts it) and spec as last seen (Groups.CachedSpec, so
-- melee, ranged and spec words match them as their own CRT does), each nil when unknown or secret. nil without a name.
local function unitPerson(unit)
    local ok, name, realm = pcall(UnitName, unit)
    name = ok and plain(name, "string") or nil
    if not name or name == "" then
        return nil
    end
    realm = plain(realm, "string")
    if realm and realm ~= "" then
        name = name .. "-" .. realm -- no realm, or "": your own realm, as Groups.Normalize reads a bare name
    end
    local p = { name = name }
    local Groups = CRT.Groups
    if Groups and Groups.CachedSpec then
        local oks, spec = pcall(Groups.CachedSpec, name)
        p.spec = oks and plain(spec, "number") or nil
    end
    if UnitClass then
        local okc, _, file = pcall(UnitClass, unit)
        p.class = okc and plain(file, "string") or nil
    end
    if UnitGroupRolesAssigned then
        local okr, role = pcall(UnitGroupRolesAssigned, unit)
        role = okr and plain(role, "string") or nil
        p.role = role ~= "NONE" and role or nil
    end
    local index = tonumber(unit:match("^raid(%d+)$"))
    if index and GetRaidRosterInfo then
        local okg, _, _, subgroup = pcall(GetRaidRosterInfo, index)
        p.group = okg and plain(subgroup, "number") or nil
    elseif unit:find("^party%d$") then
        p.group = 1
    end
    return p
end

-- TagsMatch's who as tagsMatch takes it: nil for you, a name, or a player table; false when it can't be read. A unit
-- that is you, or a name (or a table's name) that is yours, is you.
local function resolveWho(who)
    if who == nil then
        return nil
    end
    if type(who) == "table" then
        local name = plain(who.name, "string")
        if name and name ~= "" and isMyName(name) then
            return nil
        end
        return { name = name, class = plain(who.class, "string"), role = plain(who.role, "string"),
            group = plain(who.group, "number"), spec = plain(who.spec, "number") }
    end
    if not (plain(who, "string") and who ~= "") then
        return false
    end
    if who == "player" or who:find("^raid%d+$") or who:find("^party%d$") then
        local ok, me = pcall(UnitIsUnit, who, "player")
        if who == "player" or (ok and plain(me, "boolean")) then
            return nil
        end
        return unitPerson(who) or false
    end
    if isMyName(who) then
        return nil
    end
    return who
end

-- Whether a ready check line (Parse.lua's ReadyLine) is for who (Preview as never applies: a ready check is no
-- rehearsal). who: nil, a unit or a name that is yours: you; a unit token ("raid5", "party2"): that player's name,
-- class, role and raid group; a name ("Abu", "Abu-Realm"): that player, their class when CRT.AlertRoster knows it
-- (previewTokens) and their spec as last seen (Groups.CachedSpec), never their role or group; a table { name, class, role, group, spec } (class a class file
-- or name, role "TANK", "HEALER" or "DAMAGER", group 1 to 8, spec a SpecializationID): those, a missing field matching
-- nothing. No tag means everyone. Parse.lua's ReadyFor asks it.
function Engine:TagsMatch(item, who)
    local tags = type(item) == "table" and item.tags
    if type(tags) ~= "table" then
        return false
    end
    if #tags == 0 then
        return true
    end
    local as = resolveWho(who)
    if as == false then
        return false
    end
    return tagsMatch(item, as)
end

-- Words that also appear in ordinary sentences, so they never mark a line of free text as yours.
local NOT_IN_TEXT = { all = true, everyone = true, raid = true, range = true, heal = true, damager = true }

-- Whether a word of a note's free text is your name or your role, such as "Tanks" or "Melee".
function Engine:WordIsMe(word)
    local w = word:lower():gsub("%-.*$", "")
    if NOT_IN_TEXT[w] then
        return false
    end
    return tokens()[w] and true or false
end

-- Whether an assignment line ("Orb Soak 1: Demon Hunter Warlock", a label Parse.lua's LooksLikeLabel takes)
-- names your class, as your name or role would (Alex, 2026-10-21). Its classes are the ones Parse.lua's
-- AssignmentClasses counts, so "Demon Hunter" is never a Hunter's, "Soak: priest, monk" is a Priest's and
-- "Note: the Hunter kites" is no one's. Any other line is never yours by class, a ready check line (Parse.lua's
-- ReadyLine) included.
function Engine:ClassLineIsMine(line)
    local Parser = CRT.NoteParser
    if Parser.ReadyLine(line) then
        return false
    end
    local label, rest = line:match("^([^:]+):(.*)$")
    local file = label and Parser.LooksLikeLabel(label) and myClassFile()
    if not file then
        return false
    end
    for _, item in ipairs(Parser.AssignmentClasses(rest)) do
        if item.counts and item.class == file then
            return true
        end
    end
    return false
end

function Engine:Note()
    return note
end

-- Starts a run of the note. Inside a pull (the engine's onPull hook) the run is already starting and
-- collects the note's items right after, so the engine is only started here for a test run.
function Engine:Start(parsedNote, reason)
    if not parsedNote then
        return
    end
    note = parsedNote
    self.reason = reason
    myTokens, classAt = nil, nil
    if Alerts.starting then
        noteRunId = Alerts.runId
    else
        claiming = true
        Alerts:Start(parsedNote.encounterID, nil, reason)
        claiming = false
    end
end

function Engine:Stop()
    Alerts:Stop()
end

-- Starts the next phase of the alerts run now, with or without a note (a pull may run only
-- reminders). Returns the phase that started, or nil.
function Engine:NextPhase()
    if not Alerts.running then
        return nil
    end
    return Alerts:NextPhase()
end

-- The phase Next phase would start, or nil. Starts nothing.
function Engine:PeekNextPhase()
    return Alerts:PeekNextPhase()
end

function Engine:PhaseStarted(ph)
    return Alerts:PhaseStart(ph) ~= nil
end

function Engine:CurrentPhase()
    return Alerts:CurrentPhase()
end

-- Seconds since the pull.
function Engine:Elapsed()
    if not self.running or not note then
        return nil
    end
    return Alerts:Elapsed()
end

-- Seconds until a timer, or nil if its phase has not started. Negative once it has passed.
-- Whether a later phase has started before this line's time (the phase mask, Alerts:IsCut).
-- Also true when the raid's chosen order moves the line past its part's new window.
function Engine:IsCut(item)
    local t = Alerts:OrderTime(item.spellId, item.text, item.ph, item.time)
    if t == false then
        return true
    end
    return Alerts:IsCut(item.ph, t)
end

function Engine:Remaining(item)
    local start = Alerts:PhaseStart(item.ph)
    if not start then
        return nil
    end
    local t = Alerts:OrderTime(item.spellId, item.text, item.ph, item.time)
    return start + (t or item.time) - (Alerts.Now and Alerts:Now() or GetTime())
end

-- The note block -----------------------------------------------------------------------------

-- The note a run uses: the one running for the current run, or (for any other run, such as the
-- Phases tab asking which phases a boss has) the note saved for that boss.
local function noteFor(run)
    if run == nil or run == Alerts.run then
        return note
    end
    if run.encounterID then
        local id = Notes:FindForEncounter(run.encounterID, run.difficultyName)
        if id then
            return Notes:Parsed(id)
        end
    end
    return nil
end

-- The alert item of one timer, `index` its place in the note and `mine` whether it is for you. Your
-- timers alert, show as bars and are read out, or, when the line has show:, use exactly the displays it
-- names; anyone else's only show in the timers window, so they carry no outputs. Used by the block and by
-- the alert editor's Test of a note line.
function Engine.ItemFor(t, index, mine)
    local s = Notes:Alert() or {}
    local info = t.kind == "spell" and Notes:SpellInfo(t.spellId) or nil
    local item = {
        id = "note:" .. index,
        ph = t.ph,
        time = t.time,
        spellID = t.spellId,
        icon = info and info.icon,
        text = t.kind == "spell" and (info and info.name or ("Spell " .. tostring(t.spellId))) or (t.text or ""),
        color = t.color,
    }
    -- A line with show: is labelled by its text: when it has one, as a reminder is; the spell gives the
    -- icon. A line without show: keeps the spell's name. ownLabel tells the note callout to show the
    -- item's own text, icon and colour, as the areas do.
    if t.show then
        item.ownLabel = true
    end
    if t.show and type(t.text) == "string" and t.text ~= "" then
        item.text = t.text
    end
    if t.show and type(t.iconID) == "number" and t.iconID > 0 then
        item.icon = t.iconID
    end
    if not mine then
        return item
    end
    item.priority = Rules.Priority(2, t.prio or "normal") -- prio: high or low (a Mech Alert's priority)
    -- shield: makes the line's bar a shield bar (Alerts/Absorb.lua), its window from the line's Show from
    local a = type(t.absorb) == "table" and t.absorb
    if a and type(a.unit) == "string" and type(a.length) == "number" then
        item.absorb = { unit = a.unit, length = a.length }
    end
    if t.show then
        local show = t.show
        local speaks = (t.tts or t.count) and true or false
        -- its own speech setting (tts:, count:): it speaks even with Read them out off (Alerts/Speech.lua readOutOnly)
        item.ownSpeech = speaks or nil
        -- and its own sound (sound:): its cue plays with Read them out off too
        item.ownSound = t.sound and true or nil
        item.outputs = {
            alert = show.alert and true or false,
            text = show.text and true or false,
            icon = show.icon and true or false,
            bar = show.bar and true or false,
            circle = show.circle and true or false,
            timeline = show.timeline and true or false,
            speech = speaks,
        }
        item.warn = t.warn or s.seconds or 10
        item.hold = math.max(0.5, t.linger or t.dur or 0)
        item.sound = t.sound
        item.glow = t.glow and true or nil
        -- say: in place of the text, countfrom: and ttsbefore: as a reminder reads them (Alerts/Reminders.lua), and the
        -- line shows at least as early as its first spoken part, as a reminder does
        local R = CRT.AlertReminders
        local lineWarn = item.warn -- the bar and its ticks keep the line's own Show from
        local said = (type(t.speakText) == "string" and t.speakText ~= "") and t.speakText or item.text
        item.speech = Rules.SpeechItems(said, item.warn, t.tts and true or false, t.count and true or false,
            t.speakAt == "zero", R and { countFrom = R.CountFrom({ countFrom = t.countFrom }),
                before = t.speakAt == "before" and R.SpeakBefore({ speakBefore = t.speakBefore }) or nil } or nil)
        if speaks then
            for _, sp in ipairs(item.speech) do
                item.warn = math.max(item.warn, sp.offset or 0)
            end
        end
        if item.absorb then
            item.absorb.lead = lineWarn -- its shield window opens at the line's Show from (Alerts/Absorb.lua), as a reminder's
        end
        -- ticks:, fill: and countto: (a Mech Alert's bar, Notes/MechNote.lua): the bar from Show from to the line's
        -- time with its impact ticks on it, as a reminder's (Alerts/Reminders.lua BarTicks); a shield bar has none
        local Reminders = CRT.AlertReminders
        local ticks = not item.absorb and Reminders and Reminders.BarTicks and Reminders.BarTicks(t.ticks, lineWarn) or nil
        item.ticks = ticks
        item.barStart = ticks and -lineWarn or nil
        item.barEnd = ticks and 0 or nil
        item.countTo = ticks and t.countTo or nil
        item.fill = not item.absorb and t.fill or nil
        return item
    end
    local settings = Alerts:Settings() or {}
    local bars = settings.bars or {}
    item.outputs = {
        alert = s.enabled and true or false,
        bar = (bars.shown and bars.noteLines) and true or false,
        -- Read out wherever the line shows, with or without the note callout (ruling B2).
        speech = s.tts and true or false,
    }
    -- Where else the player sends their own note lines (Raid Notes > Alerts); each is off unless chosen,
    -- so the outputs stay as they were for anyone who has not.
    local routing = type(settings.noteLines) == "table" and settings.noteLines or {}
    for _, area in ipairs({ "text", "icon", "circle", "timeline" }) do
        if routing[area] then
            item.outputs[area] = true
        end
    end
    item.warn = s.seconds or 10
    -- A spell shows for half a second after its time, a text line for its dur:.
    item.hold = t.kind == "text" and (t.dur or 0) or 0.5
    -- ttsat:0 reads it out at its time, as a line with show: does
    item.speech = { { offset = t.speakAt == "zero" and 0 or (s.ttsSeconds or 3), text = info and info.name or t.text or "" } }
    return item
end

-- Whether a note is for another difficulty group than the run's: the one rule for its lines (entries) and its shield
-- watches (noteWatches). False when either group is unknown (a note for any difficulty, a run with no difficulty).
-- A pull of the other group with no note of its own reads that note (Notes:FindForEncounter): its Mech Alerts lines
-- (mech:, Notes/MechNote.lua), written for exactly the note's difficulty, then neither run nor watch a shield, so their
-- times never run on the other group's pull (beside your own alert of the ability there); its other lines run as ever.
local function otherGroup(n, run)
    local T = CRT.Timeline
    local diff = type(n.difficulty) == "string" and n.difficulty:match("%S") and n.difficulty or nil
    local group = Alerts.RunGroup and Alerts:RunGroup(run) or nil
    if not (diff and group and T and T.GroupFor) then
        return false
    end
    return T:GroupFor(diff) ~= group
end

-- One item per timer. A line of yours you moved to your own time on the Timeline's Healer CDs
-- (Notes/Shifts.lua) runs at that time; everyone else's lines, and the note itself, keep theirs.
local function entries(run)
    local n = noteFor(run)
    if not n then
        return {}
    end
    local Shifts = CRT.NoteShifts
    local id = Shifts and Notes.IdOf and Notes:IdOf(n)
    local moved = id and Shifts:ByLine(id)
    local skipMech = otherGroup(n, run or Alerts.run)
    local out = {}
    for index, t in ipairs(n.timers) do
        if not (skipMech and t.mech) then
            local mine = Engine:IsMine(t)
            local item = Engine.ItemFor(t, index, mine)
            local own = mine and moved and moved[t.line]
            if own then
                item.ph, item.time = own.ph, own.t
            end
            out[#out + 1] = item
        end
    end
    return out
end

-- Whether an item of this block is the note line a rehearsal's test replaces (see Alerts:Collect): { noteID, line },
-- the run's note is that note and the item's timer (its index, "note:<n>") is on that line; or { mech }, a Mech Alert
-- saved as Raid note, whose saved version is every line with its marker (Notes/MechNote.lua).
local function replaces(run, rep, item)
    local n = noteFor(run)
    local index = type(item.id) == "string" and tonumber(item.id:match("^note:(%d+)$"))
    local t = n and index and n.timers[index]
    if t == nil then
        return false
    end
    if rep.mech ~= nil then
        return t.mech ~= nil and t.mech == tostring(rep.mech):lower()
    end
    return Engine.noteId ~= nil and Engine.noteId == rep.noteID and t.line == rep.line
end

Alerts:RegisterBlock("note", { label = "Raid note", group = false, Entries = entries, Replaces = replaces })

-- Your personal note for the run's boss (Notes:PersonalFor): every line of it is yours, alerting as your
-- own note lines do, on every pull of that boss whichever shared note runs. Never shared.
local function personalEntries(run)
    run = run or Alerts.run
    if not (run and run.encounterID) then
        return {}
    end
    local id = Notes.PersonalFor and Notes:PersonalFor(run.encounterID, run.difficultyName)
    local n = id and Notes:Parsed(id)
    if not n then
        return {}
    end
    local out = {}
    for index, t in ipairs(n.timers) do
        local item = Engine.ItemFor(t, index, true)
        item.id = "personal:" .. index
        out[#out + 1] = item
    end
    return out
end

-- own: your personal note is yours alone, so a Rehearsal previewing as another player leaves it out
Alerts:RegisterBlock("personal", { label = "Your personal note", group = false, own = true, Entries = personalEntries })

-- The untimed shield bars of a pull (Alerts/Absorb.lua), as Special:AbsorbWatches gives a special alert's: one watch
-- per line of yours with shield: whose bar shows, in the raid note the pull runs and in your personal note. A note for
-- the pull's difficulty group (or for any difficulty) gives one to every such line; a note for the other group (the
-- boss had none for this one, otherGroup) only to a line with "any", never to a raid note's Mech Alerts line, as its
-- lines skip them (entries). Only a boss pull has them. {} when none.
local function noteWatches(out, n, prefix, run, all)
    if not n then
        return
    end
    local other = otherGroup(n, run)
    local skipMech = other and prefix == "note:"
    for index, t in ipairs(n.timers) do
        local a = t.absorb
        if a and (not other or a.anyDifficulty) and not (skipMech and t.mech) and (all or Engine:IsMine(t)) then
            local item = Engine.ItemFor(t, index, true)
            if item.absorb and item.outputs and item.outputs.bar then
                out[#out + 1] = { id = "absorb:" .. prefix .. index, key = prefix .. index, block = prefix:sub(1, -2),
                    unit = a.unit, length = a.length, text = item.text, icon = item.icon, color = item.color,
                    priority = item.priority, timed = true }
            end
        end
    end
end

function Engine:AbsorbWatches(run)
    local out = {}
    if not (run and run.reason == "encounter" and run == Alerts.run) then
        return out
    end
    noteWatches(out, note, "note:", run, false)
    local id = run.encounterID and Notes.PersonalFor and Notes:PersonalFor(run.encounterID, run.difficultyName)
    noteWatches(out, id and Notes:Parsed(id), "personal:", run, true)
    return out
end

-- On a pull, the note for the boss (preferring the same difficulty) becomes the note in use and runs.
Alerts.onPull[#Alerts.onPull + 1] = function(run)
    note = nil
    local id = Notes:FindForEncounter(run.encounterID, run.difficultyName)
    if id then
        Notes:SetActive(id)
        Engine:Start(Notes:Parsed(id), "encounter")
    end
end

-- A rehearsal runs the boss's note (preferring the same difficulty) without making it the active one,
-- and without the pull's hooks.
Alerts.onRehearsal = Alerts.onRehearsal or {}
-- Engine.noteId is the rehearsed note's id (the timers window shows that note, not the active one); it is
-- cleared whenever the note is dropped.
Alerts.onRehearsal[#Alerts.onRehearsal + 1] = function(run)
    note = nil
    Engine.noteId = nil
    local id = Notes:FindForEncounter(run.encounterID, run.difficultyName)
    if id then
        note = Notes:Parsed(id)
        noteRunId = Alerts.runId
        Engine.noteId = id
        Engine.reason = "rehearsal"
    end
    preview.at = nil -- the roster may have changed since the last rehearsal
end

-- running and runId follow the engine; running is only true while the engine runs a note, so a pull
-- of a boss with no note shows as not running, as before. When the engine stops (Stop, or the end of
-- the encounter) or another run replaces the note's (such as the reminder editor's Test), the note is
-- dropped. Every change tells the note windows and pages.
Alerts:OnChange(function()
    if claiming and Alerts.running then
        noteRunId = Alerts.runId
    end
    if not Alerts.running or Alerts.runId ~= noteRunId then
        note = nil
    end
    if not note or not (Alerts.IsRehearsal and Alerts:IsRehearsal()) then
        Engine.noteId = nil
    end
    Engine.running = Alerts.running and note ~= nil
    Engine.runId = Alerts.runId
    Notes:Fire()
end)
