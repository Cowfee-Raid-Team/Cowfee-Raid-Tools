local ADDON, CRT = ...

-- Timeline: the Healer CDs view, the pop-out's other layout (the Abilities | Healer CDs toggle on its title
-- strip, Timeline/Page.lua). The timeline view (Timeline/View.lua) draws it in place of the Abilities layout
-- while view:SetMode("healers"), with the same axis, zoom, scroll, drag-zoom and Fit. Top to bottom:
--   the ability rows  every row the Abilities layout shows, as it shows them (lanes, colours, types, phase
--                     lines, deaths, a picked pull's end line), and its Notes row with the lines no healer row
--                     takes; not its Personal notes row
--   each healer       a row with their name in class colour and their spec, then one row per major cooldown
--                     (the cooldown list's major entries for their spec, else for their class), then one per
--                     other listed cooldown the raid note gives them and one per other spell a note line gives
--                     them alone; a right-click on their rows' labels shows or hides any of these or the rest of
--                     their class's list (Timeline/HealerRows.lua)
--   the panel rows    your moved casts' bar and the raid lead's proposed changes (Timeline/HealerPanel.lua)
-- The healers are the roster's players (Alerts/Roster.lua: the active Raid Groups layout, else the group)
-- whose role is healer: a role set by hand (Groups.HandRole) wins, else the game's role in the group; a
-- player whose role is unknown is left out. Anyone the raid note gives a listed cooldown gets rows too.
-- Your own spec is the game's; anyone else's is the spec seen last (Groups.CachedSpec: an inspect, CRT's hello),
-- else not known, and then they get every major cooldown of their class.
-- Under them, the boss's healer slots (Timeline/HealerSlots.lua): a healer planned by spec, with that spec's major
-- cooldowns only, and the + Add healer row (Timeline/HealerPanel.lua). A slot's assigned player who is on the roster
-- shows once, as the slot. Note lines tagged with a spec word ("RestoDruid2", Notes/SpecWords.lua) go on their slot.
-- The healers (players and slots alike) and each one's spell rows come in your order: a drag on a name or spell row's
-- label sets it (Timeline/HealerOrder.lua); anyone not in it comes after, in the order above.
-- The casts are the raid note's cooldown lines for the boss and difficulty shown (the view's
-- NoteAndReminderMarks, which places its flags), each on the row of its player and spell, with its cooldown
-- shown with no selection needed: a filled band after it and an outlined one before it, red where the next
-- cast on its row falls inside; a cast inside the cooldown of the one before it on its row gets a red edge.
-- A selected or dragged cast shows the view's own bands instead (HV.HideBands).
-- The raid leader and assistants drag any cast to move its note line (the view's flag move, so Undo works).
-- Anyone else drags only their own casts, and only for themselves: the new time is kept on this computer
-- (Notes/Shifts.lua, HV.MovePersonal), your alerts use it, and the raid note stays as it is. A moved cast
-- draws at your time, with the raid's time as a dashed ghost and "2:51 to 3:05" beside it. Other players'
-- casts don't move for them; their name rows say locked. Each cast on a cooldown row is its spell's icon centred
-- on its time in the middle of the row, as tall as its bands, the before band ending at its left edge and the
-- after band starting at its right edge; where a cast's after band reaches the next cast, the filled band runs
-- to that cast's icon and the next cast's outline starts where it ends (HV.Draw). Hovering an empty spot of a
-- cooldown row shows a see-through shadow of its spell and its bands at the cursor's whole second, with
-- "Rewind at 2:14 for Rixxy" in the view's hover readout (HV.Hover); a click there places it for that player
-- (HV.Click: the view's PlaceCooldownAt, by the raid leader and assistant rules), as a double-click does.
-- Built once per refresh (data, zoom, or a roster or role change: HV.Watch); scrolling only moves the track, and
-- resizing the window only draws the built rows again at the new size (View's SizeChanged), never every frame.

local HV = {}
CRT.TimelineHealerView = HV

-- Some keys below format two or more values (%s, %d) in a fixed order: a translation keeps that order (see Locale.lua).
local TEXT = CRT.Locale("Timeline.HealerView", {
    hint = "Click a row to add a cast \194\183 drag a cast to move it \194\183 drag a name to reorder \194\183 drag across "
        .. "the track to zoom",
    -- for someone who may not change the raid note
    hintOwn = "Drag your own casts to move them for yourself \194\183 drag a name to reorder \194\183 red edge: cast while "
        .. "still on cooldown",
    noHealers = "No healers found. Right-click a name on Raid Groups and pick Set role > Healer.",
    classUnknown = "Class unknown until they are seen in a group once.",
    notLead = "Only the raid leader or an assistant can place a cooldown for another player.",
    healer = "Healer",
    healerHand = "Healer (set on Raid Groups)",
    assigned = "Has cooldowns in the raid note",
    cooldown = "Cooldown %d:%02d",
    addCast = "Click this row to add a cast.",
    shadowAt = "%s at %s for %s", -- the hover readout over a cooldown row: its spell, the time, the player
    pickRows = "Right-click to show or hide this player's rows.",
    allHidden = "All rows hidden. Right-click the name to show some.",
    noDefaults = "No rows by default. Right-click the name to add some.",
    yours = "yours",
    locked = "locked",
    ownTip = "Your casts: drag one to move it for you. Your alerts use your time; the raid note stays as it is.",
    lockedTip = "Only %s, the raid leader or an assistant can move these.",
    lockedCast = "Only %s can move this, for themselves. The raid leader or an assistant can move it in the raid note.",
    ownCast = "Yours: drag it to move it for you.",
    raidTime = "Raid note time: %s",
    moved = "%s to %s", -- a moved cast's label: the raid's time, then yours
})
HV.TEXT = TEXT

local DOT = " \194\183 "
local BAND_ALPHA = 0.22 -- a cooldown's band after its cast, in its player's class colour (accent when unknown)
local OUTLINE_ALPHA = 0.7 -- the outline of a cooldown's band before its cast; its far end line is solid
HV.INDENT = 16 -- how far a cooldown row's icon and name sit right of its healer's name row
local NAME_TINT, SPELL_TINT = 0.16, 0.12 -- a healer's block background alpha: the name row, the cooldown rows
local BAND_LINE_W = 1 -- the line where the cooldown is up again
local SAME_MOMENT = 0.05 -- seconds: two casts this close are the same moment, not too soon
local GHOST_ALPHA = 0.25 -- a moved cast's ghost at the raid's time: a faint square where its icon was (HV.CastW())
local GHOST_DASH, GHOST_GAP = 4, 3 -- and a dashed pole down its row
local SHADOW_ICON_ALPHA, SHADOW_LINE_ALPHA = 0.4, 0.35 -- the hover shadow of a cast a click would place
local UNNAMED_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local GROUP_WORD = { "^g%d+$", "^group%d+$" } -- tag words that name a raid group, not a player

-- A cast's icon on a cooldown row: square, as tall as its bands (the view's DrawMarks draws it), the Icon size
-- setting's size as the Abilities layout's icons are (View.IconSize), never taller than its row.
function HV.CastW()
    local View = CRT.TimelineView
    return math.min(View.IconSize(), View.ROW_H)
end

-- The gap between a cast's bands and its row's top and bottom: the bands are as tall as its icon, centred on the row.
function HV.BandInset()
    return (CRT.TimelineView.ROW_H - HV.CastW()) / 2
end

local function readable(v)
    local T = CRT.Timeline
    if T and T.readable then
        return T.readable(v)
    end
    return true
end

local function usable(v)
    return v ~= nil and readable(v) and type(v) == "string" and v ~= ""
end

-- The season's class cooldowns (CRT.Bosses:Cooldowns(), from its GameIDs.lua), or none.
local function list()
    local B = CRT.Bosses
    return (B and B:Cooldowns()) or {}
end

local function spellName(id)
    local Reminders = CRT.AlertReminders
    local name = Reminders and Reminders.SpellName and Reminders.SpellName(id)
    if usable(name) then
        return name
    end
    if C_Spell and C_Spell.GetSpellName then
        local ok, n = pcall(C_Spell.GetSpellName, id)
        if ok and usable(n) then
            return n
        end
    end
    return nil
end

local function spellIcon(id)
    if not (C_Spell and C_Spell.GetSpellTexture and type(id) == "number" and id > 0) then
        return nil
    end
    local ok, tex = pcall(C_Spell.GetSpellTexture, id)
    if ok and tex ~= nil and readable(tex) and (type(tex) == "number" or type(tex) == "string") then
        return tex
    end
    return nil
end

-- A class's colour as { r, g, b, alpha } for a healer's block, or nil for a class the game doesn't know.
-- These are the game's class colours, not theme colours: a class reads the same in every theme.
local function classTint(class, alpha)
    local c = usable(class) and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    return c and { c.r, c.g, c.b, alpha } or nil
end

local function rgba(key, alpha)
    local c = CRT.PALETTE and CRT.PALETTE[key] or { 1, 1, 1 }
    return c[1], c[2], c[3], alpha or 1
end

-- The cooldown data ---------------------------------------------------------------------------------

local function hasSpec(e, spec)
    if type(e.spec) == "table" then
        for _, s in ipairs(e.spec) do
            if s == spec then
                return true
            end
        end
        return false
    end
    return e.spec == spec
end

-- The major healing cooldowns of a class, in list order: those of spec (a SpecializationID) when given and
-- the class has some for it, else all of the class's; with strict (a healer slot), that spec's only.
function HV.Majors(class, spec, strict)
    local out = {}
    for _, e in ipairs(list()) do
        if e.major and e.class == class and (spec == nil or hasSpec(e, spec)) then
            out[#out + 1] = e
        end
    end
    if spec ~= nil and #out == 0 and not strict then
        return HV.Majors(class, nil)
    end
    return out
end

-- The cooldown list's entry for spellID, or nil.
function HV.Listed(spellID)
    if type(spellID) ~= "number" then
        return nil
    end
    for _, e in ipairs(list()) do
        if e.spellID == spellID then
            return e
        end
    end
    return nil
end

local function lengthOf(e)
    if type(e.cd) == "number" and e.cd > 0 then
        return e.cd
    end
    local C = CRT.AlertCooldowns
    local ok, n = false, nil
    if C and C.Length then
        ok, n = pcall(C.Length, C, e.spellID)
    end
    return ok and type(n) == "number" and n > 0 and n or nil
end

-- The spells that can be a row for a player of Build (who: p, class, noteSpells), in the order their menu lists
-- them (Timeline/HealerRows.lua): their class's major cooldowns (a healer's spec ones first), the rest of their
-- class's, then the other spells the raid note gives them. Each is { spellID, entry, label, icon, default }:
-- default is shown unless picked otherwise (a healer's spec majors, as HV.Majors, and every spell the note gives
-- them). A spell the game doesn't name is left out.
function HV.Options(who)
    local out, seen = {}, {}
    local function add(e, default)
        local had = seen[e.spellID]
        if had then
            had.default = had.default or default
            return
        end
        local name = spellName(e.spellID)
        if name then
            local o = { spellID = e.spellID, entry = e, label = name, icon = spellIcon(e.spellID) or UNNAMED_ICON,
                default = default }
            seen[e.spellID] = o
            out[#out + 1] = o
        end
    end
    local class = usable(who.class) and who.class or nil
    if class then
        if who.p.role == "HEALER" then
            for _, e in ipairs(HV.Majors(class, who.p.spec, who.strict)) do
                add(e, true)
            end
        end
        for pass = 1, 2 do
            for _, e in ipairs(list()) do
                if e.class == class and (e.major and true or false) == (pass == 1) then
                    add(e, false)
                end
            end
        end
    end
    for _, e in ipairs(who.noteSpells or {}) do
        add(e, true)
    end
    return out
end

-- The players -----------------------------------------------------------------------------------------

-- Your SpecializationID, when the game gives one.
local function playerSpec()
    local info = C_SpecializationInfo
    local getSpec = (info and info.GetSpecialization) or GetSpecialization
    local getInfo = (info and info.GetSpecializationInfo) or GetSpecializationInfo
    if not (getSpec and getInfo) then
        return nil
    end
    local ok, index = pcall(getSpec)
    if not (ok and readable(index) and type(index) == "number") then
        return nil
    end
    local ok2, id = pcall(getInfo, index)
    if ok2 and readable(id) and type(id) == "number" then
        return id
    end
    return nil
end

-- A spec's name as the game gives it, or nil.
local function specName(spec)
    if type(spec) ~= "number" or not GetSpecializationInfoByID then
        return nil
    end
    local ok, _, name = pcall(GetSpecializationInfoByID, spec)
    return ok and usable(name) and name or nil
end

-- Your own key ("Name-Realm", lower case), or nil.
local function selfKey()
    local Groups = CRT.Groups
    if not (Groups and Groups.Normalize and UnitName) then
        return nil
    end
    local ok, name = pcall(UnitName, "player")
    if not (ok and usable(name)) then
        return nil
    end
    local key = Groups.Normalize(name)
    return key ~= "" and key:lower() or nil
end

-- Read through HV, so a developer tour (CRT_Dev/Dev/Tour.lua) can stand a made-up player in for you while it runs.
HV.SelfKey, HV.PlayerSpec = selfKey, playerSpec

-- The roster's players (AlertRoster:Players) with their role: { key, name, class, role, hand, spec, me }.
-- role is the role set by hand, else the game's role while they are in the group, else nil; hand says it
-- was set by hand. spec is the game's for you, the spec seen last for anyone else (Groups.CachedSpec), or nil.
function HV.Players()
    local Roster, Groups = CRT.AlertRoster, CRT.Groups
    local live = {}
    if Groups and Groups.ReadRoster then
        local ok, got = pcall(Groups.ReadRoster, Groups)
        if ok and type(got) == "table" then
            live = got
        end
    end
    -- the live group read once, for the roster and the roles
    local players = Roster and Roster:Players(live) or {}
    local lookup = Groups and Groups.MakeLookup and Groups.MakeLookup(live)
    local me = HV.SelfKey()
    local out = {}
    for _, p in ipairs(players) do
        local entry = lookup and lookup(p.key)
        local hand = Groups and Groups.HandRole and Groups.HandRole(p.key) or nil
        local game = entry and usable(entry.role) and entry.role or nil
        local q = { key = p.key, name = p.name, class = p.class, role = hand or game, hand = hand ~= nil }
        if me and p.key:lower() == me then
            q.me, q.spec = true, HV.PlayerSpec()
        elseif Groups and Groups.CachedSpec then
            q.spec = Groups.CachedSpec(p.key)
        end
        out[#out + 1] = q
    end
    return out
end

-- tag -> the roster player it names (by name, key, or a name without its realm when only one has it).
local function nameIndex(players)
    local byName, byBase = {}, {}
    for _, p in ipairs(players) do
        local key = p.key:lower()
        byName[key] = p
        byName[p.name:lower()] = p
        local base = key:match("^[^-]+") or key
        if byBase[base] == nil then
            byBase[base] = p
        else
            byBase[base] = false
        end
    end
    return function(tag)
        local l = tag:lower()
        return byName[l] or byBase[l:match("^[^-]+") or l] or nil
    end
end

-- The class names as tag words (the list's tokens and the game's names, spaces taken out, lower case).
local function classWords()
    local words = {}
    for _, e in ipairs(list()) do
        words[e.class:lower()] = true
    end
    local names = LOCALIZED_CLASS_NAMES_MALE
    if type(names) == "table" then
        for token, name in pairs(names) do
            words[tostring(token):lower()] = true
            if usable(name) then
                words[(name:gsub("%s+", "")):lower()] = true
            end
        end
    end
    return words
end

-- Whether a note line's tag word can be a player's name: not a role or raid word, a class, a spec word, or a group.
local function nameWord(tag, classes)
    if not usable(tag) or not tag:match("^[%a\128-\255]") then
        return false
    end
    local Specs = CRT.NoteSpecs
    if Specs and Specs.ReadTag(tag) then
        return false
    end
    local l = tag:lower()
    local Parser = CRT.NoteParser
    if (Parser and Parser.TAG_WORDS and Parser.TAG_WORDS[l]) or classes[l] then
        return false
    end
    for _, pattern in ipairs(GROUP_WORD) do
        if l:match(pattern) then
            return false
        end
    end
    return true
end

-- for the order sent with a pushed note (Timeline/HealerOrderShare.lua), which finds the same healers as HV.Build
HV.NameIndex, HV.NameWord, HV.ClassWords = nameIndex, nameWord, classWords

-- The player a note line's tags name with nothing else beside them (no role, class or group word, no second
-- player), or nil.
local function soleName(m, find, classes)
    local tags = m.tags
    if type(tags) ~= "table" or #tags ~= 1 or not usable(tags[1]) then
        return nil
    end
    local p = find(tags[1])
    if not p and nameWord(tags[1], classes) then
        p = { key = tags[1], name = tags[1] } -- named in the note, not on the roster
    end
    return p
end

-- The lanes ------------------------------------------------------------------------------------------

local function tooltipOwner(owner)
    CRT.UI.TooltipOwner(GameTooltip, owner, "ANCHOR_RIGHT", nil, nil, "timeline")
end

local function headerTip(who)
    return function(l)
        local p = who.p
        tooltipOwner(l)
        GameTooltip:SetText(CRT.ShortName(p.name), CRT.Groups.ClassColor(p.key, who.class))
        local Slots = who.slot and CRT.TimelineHealerSlots
        if Slots then
            for _, line in ipairs(Slots.TipLines()) do
                GameTooltip:AddLine(line, 0.85, 0.85, 0.85, true)
            end
        else
            local line = p.role == "HEALER" and (p.hand and TEXT.healerHand or TEXT.healer) or TEXT.assigned
            GameTooltip:AddLine(line, 0.85, 0.85, 0.85, true)
        end
        if #who.rows == 0 and who.unknownClass then
            GameTooltip:AddLine(TEXT.classUnknown, 0.85, 0.85, 0.85, true)
        end
        if who.marker == TEXT.yours then
            GameTooltip:AddLine(TEXT.ownTip, 0.85, 0.85, 0.85, true)
        elseif who.marker == TEXT.locked then
            GameTooltip:AddLine(string.format(TEXT.lockedTip, CRT.ShortName(p.name)), 0.85, 0.85, 0.85, true)
        end
        if who.menu and #who.menu.options > 0 then
            GameTooltip:AddLine(TEXT.pickRows, 0.85, 0.85, 0.85, true)
        end
        GameTooltip:Show()
    end
end

local function cooldownTip(r)
    return function(l)
        local lines = {}
        if r.cd then
            local secs = math.floor(r.cd + 0.5)
            lines[1] = { string.format(TEXT.cooldown, math.floor(secs / 60), secs % 60), 1, 1, 1 }
        end
        lines[#lines + 1] = { TEXT.addCast, 0.85, 0.85, 0.85 }
        lines[#lines + 1] = { TEXT.pickRows, 0.85, 0.85, 0.85 }
        CRT.AbilityTip:Show(GameTooltip, l, "timeline", { spellID = r.spellID, name = r.label, lines = lines })
    end
end

local function copy(m)
    local c = {}
    for k, v in pairs(m) do
        c[k] = v
    end
    return c
end

-- Whether you may change the raid note now (Notes:CanEditRaid: the raid leader or an assistant).
local function canEditRaid()
    local Notes = CRT.Notes
    return Notes and Notes.CanEditRaid and Notes:CanEditRaid() and true or false
end

-- Whether a note line is in one of your personal notes (yours to edit, never a raid note line).
local function personalNote(m)
    local record = CRT.Notes and CRT.Notes:Get(m.noteID)
    return record and record.personal and true or false
end

-- Who may move a raid note cast on Healer CDs: on your own rows it is yours (hvOwn: a drag keeps your own
-- time, HV.MovePersonal, unless you may change the raid note), drawn at your time when you moved it (moved,
-- with raidT the raid's time for its ghost); on anyone else's it is locked unless you may change the raid
-- note. Each gets its tooltip lines (tipLines, Timeline/View.lua's flag tooltip).
local function claim(view, r, c, lead, length)
    if c.kind ~= "note" or personalNote(c) then
        return
    end
    if not r.player.me then
        if not lead then
            c.hvLocked = true
            c.tipLines = { string.format(TEXT.lockedCast, CRT.ShortName(r.player.name)) }
        end
        return
    end
    c.hvOwn = true
    if not lead then
        c.tipLines = { TEXT.ownCast }
    end
    local Shifts, Reminders = CRT.NoteShifts, CRT.AlertReminders
    local s = Shifts and Shifts:Find(c.noteID, c.line)
    if s and s.raw ~= c.expected then
        s = nil
    end
    local t = s and Reminders.AbsoluteTime(view.pull and view.pull.reference, s.ph, s.t)
    if t then
        t = t + (c.shiftDelta or 0)
        if t >= 0 and t <= length then
            c.raidT, c.moved = c.t, s
            c.t, c.ph, c.time = t, s.ph, s.t
            c.tipLines = c.tipLines or {}
            c.tipLines[#c.tipLines + 1] = string.format(TEXT.raidTime, CRT.TimelineView.Format(c.raidT))
        end
    end
end

-- The view's lanes and flags for Healer CDs, from lanes (the ability rows, as the view built them for the
-- Abilities layout) and the boss's note lines and reminders up to length seconds. Returns the lanes (the
-- ability rows, then each player's header and cooldown rows, then the panel rows) and the marks drawn as
-- flags: a note line once on each row it is for (row set, cd its spell's length, tooSoon when cast inside the
-- cooldown of the one before it on its row); a line for a boss ability on its ability row, as Abilities draws
-- it. Lines for no listed cooldown or no player and no ability row are not drawn. Your own reminders go on your
-- own rows. view.hvNoteIds is the raid notes whose lines are drawn, for the panel.
function HV.Build(view, lanes, length)
    lanes = lanes or {}
    if view.hvDrag and CRT.TimelineHealerOrder then
        CRT.TimelineHealerOrder.Cancel(view) -- a held healer or spell row: its rows are built again
    end
    -- a copy for the marks to find their ability rows in (it may get a Notes row added, never drawn here)
    local rowsFor = {}
    for i, lane in ipairs(lanes) do
        rowsFor[i] = lane
    end
    local marks = view:NoteAndReminderMarks(rowsFor, length)
    local players = HV.Players()
    local find, classes = nameIndex(players), classWords()
    local people, byKey, me = {}, {}, nil
    local function person(p, class)
        local k = p.key:lower()
        local who = byKey[k]
        if not who then
            who = { p = p, key = k, class = p.class or class, rows = {}, bySpell = {}, noteSpells = {} }
            byKey[k] = who
            people[#people + 1] = who
        elseif not usable(who.class) and class then
            who.class = class -- met first without a class (a healer never seen), then by a listed cooldown's
        end
        return who
    end
    local function noteSpell(who, e)
        for _, had in ipairs(who.noteSpells) do
            if had.spellID == e.spellID then
                return
            end
        end
        who.noteSpells[#who.noteSpells + 1] = e
    end
    local function row(who, e)
        local r = who.bySpell[e.spellID]
        if not r then
            local name = spellName(e.spellID)
            if not name then
                return nil -- a spell the game no longer knows
            end
            r = { key = "healers:" .. who.p.key:lower() .. ":" .. e.spellID, kind = "healercd", label = name,
                icon = spellIcon(e.spellID) or UNNAMED_ICON, spellID = e.spellID, player = who.p, entry = e,
                cd = lengthOf(e), marks = {}, casts = {} }
            r.tip = cooldownTip(r)
            who.bySpell[e.spellID] = r
            who.rows[#who.rows + 1] = r
        end
        return r
    end
    for _, p in ipairs(players) do
        if p.me then
            me = p.key:lower()
        end
        if p.role == "HEALER" then
            local who = person(p)
            if not usable(p.class) then
                who.unknownClass = true -- set as healer by hand, never seen in a group: their name row and a hint
            end
        end
    end
    -- the healer slots (Timeline/HealerSlots.lua): an assigned player already here becomes their slot, shown once
    local Slots = CRT.TimelineHealerSlots
    local slots = Slots and Slots.ForView(view:EncounterNumber(), marks) or {}
    view.hvSlots = slots
    for _, s in ipairs(slots) do
        local p, keys = Slots.Person(s, slots, players)
        local who = byKey[keys[1]] or (keys[2] and byKey[keys[2]])
        if who then
            p.me = p.me or who.p.me
            who.p, who.class, who.unknownClass = p, p.class, nil
        else
            who = person(p)
        end
        who.slot, who.strict, s.who = s, true, who
        for _, k in ipairs(keys) do
            byKey[k] = who
        end
    end
    -- the Notes row the Abilities layout adds for lines with no ability row, when it got one
    local notesRow = rowsFor[#lanes + 1] and rowsFor[#lanes + 1].kind == "notes" and #lanes + 1 or nil
    local shown, noteIds, seenNote, onNotes = {}, {}, {}, {}
    local function put(m, r)
        local c = copy(m)
        r.casts[#r.casts + 1] = c
        shown[#shown + 1] = c
        c.hvLane = r
    end
    -- who each note line is for (pending: { m, whos, spellID }), before the rows, since the note adds rows
    local pending, mine, sole = {}, {}, {}
    for _, m in ipairs(marks) do
        local e = HV.Listed(m.spellID)
        if m.kind == "note" and m.noteID ~= nil and not seenNote[m.noteID] and not personalNote(m) then
            seenNote[m.noteID] = true
            noteIds[#noteIds + 1] = m.noteID
        end
        if not e and m.kind == "note" and m.row and m.row <= #lanes then
            shown[#shown + 1] = m -- a line for a boss ability: on its row, as Abilities draws it
        elseif not e and m.kind == "note" and notesRow and m.row == notesRow then
            -- a spell for one player alone: theirs once every line is read (below); any other line stays on Notes
            local p = spellName(m.spellID) and not personalNote(m) and soleName(m, find, classes)
            if p then
                sole[#sole + 1] = { m = m, p = p }
            else
                onNotes[#onNotes + 1] = m
            end
        elseif e and m.kind == "note" then
            local seen, whos = {}, {}
            for _, tag in ipairs(m.tags or {}) do
                local slot = Slots and usable(tag) and Slots.ForTag(slots, tag) -- a spec word: its slot's
                local p = not slot and usable(tag) and find(tag) or nil
                if not p and not slot and nameWord(tag, classes) then
                    p = { key = tag, name = tag } -- named in the note, not on the roster
                end
                local who = slot and slot.who or (p and not seen[p.key:lower()] and person(p, e.class))
                if who and not seen[who.key] then
                    seen[who.key] = true
                    if p then
                        seen[p.key:lower()] = true
                    end
                    noteSpell(who, e)
                    whos[#whos + 1] = who
                end
            end
            pending[#pending + 1] = { m = m, whos = whos, spellID = e.spellID }
        elseif e and m.kind == "mine" then
            mine[#mine + 1] = { m = m, spellID = e.spellID }
        end
    end
    -- a one-player spell line is a row on that player's block only when they have one here (a healer, or someone
    -- the note gives a listed cooldown): this view is for healers; anyone else's stays on Notes
    for _, s in ipairs(sole) do
        local who = byKey[s.p.key:lower()]
        if who then
            noteSpell(who, { spellID = s.m.spellID })
            pending[#pending + 1] = { m = s.m, whos = { who }, spellID = s.m.spellID }
        else
            onNotes[#onNotes + 1] = s.m
        end
    end
    -- each player's rows: the ones that can be (HV.Options, the menu's list) that show (HealerRows.lua's picks)
    local Picks = CRT.TimelineHealerRows
    for _, who in ipairs(people) do
        who.menu = { key = who.key, name = who.p.name, options = HV.Options(who) }
        for _, o in ipairs(who.menu.options) do
            if not Picks or Picks.Shown(who.key, o.spellID, o.default) then
                row(who, o.entry)
            elseif o.default then
                -- picked off (a note spell's among them: its lines aren't drawn, nor moved to Notes)
                who.hidden = who.hidden or {}
                who.hidden[o.spellID] = true
            end
        end
    end
    for _, w in ipairs(pending) do
        local placed, hidden = false, false
        for _, who in ipairs(w.whos) do
            local r = who.bySpell[w.spellID]
            if r then
                put(w.m, r)
                placed = true
            elseif who.hidden and who.hidden[w.spellID] then
                hidden = true -- a row picked off: its casts aren't drawn here (the note keeps them)
            end
        end
        if not placed and not hidden and notesRow and w.m.row == notesRow then
            onNotes[#onNotes + 1] = w.m -- a line for no player's row: on the Notes row, as Abilities draws it
        end
    end
    for _, w in ipairs(mine) do
        local who = me and byKey[me]
        local r = who and who.bySpell[w.spellID]
        if r then
            put(w.m, r)
        end
    end
    -- the ability rows as the Abilities layout shows them, then the healers
    local out = {}
    for _, lane in ipairs(lanes) do
        out[#out + 1] = lane
    end
    -- the Notes row, under the ability rows as in Abilities, with the lines no healer row took
    if #onNotes > 0 then
        out[#out + 1] = rowsFor[notesRow]
        for _, m in ipairs(onNotes) do
            m.row = #out
            shown[#shown + 1] = m
        end
    end
    local abilities = #out
    local lead = canEditRaid()
    -- the healers and each one's spell rows in your order (Timeline/HealerOrder.lua); a drag moves a block by hvOrder
    local Order = CRT.TimelineHealerOrder
    if Order then
        people = Order.Apply(view:EncounterNumber(), people)
    end
    for _, who in ipairs(people) do
        -- every row picked off still leaves the name row, to pick them back
        if #who.rows > 0 or who.unknownClass or #who.menu.options > 0 then
            local p = who.p
            -- a slot's name row: its label and, with no player, the hint on its row (Timeline/HealerSlots.lua)
            local head = who.slot and Slots.Header(who.slot, slots, p.name)
            local spec = not head and specName(p.spec)
            -- yours or locked, for someone who may not change the raid note
            who.marker = not lead and (p.me and TEXT.yours or TEXT.locked) or nil
            local label = (head and head.label or (CRT.ShortName(p.name) .. (spec and (DOT .. spec) or "")))
                .. (who.marker and (DOT .. who.marker) or "")
            local note = head and head.note
            if #who.rows == 0 then
                note = (who.unknownClass and TEXT.classUnknown) or (who.hidden and next(who.hidden) and TEXT.allHidden)
                    or TEXT.noDefaults
            end
            local block = Order and { key = who.key, spellKey = Order.SpellKey(who) } or nil
            out[#out + 1] = { key = "healers:" .. p.key:lower(), kind = "healer", label = label, class = who.class,
                marks = {}, tip = headerTip(who), note = note, noteWarn = head and head.warn and #who.rows > 0 or nil,
                tint = classTint(who.class, NAME_TINT), hvMenu = who.menu, hvSlot = who.slot, hvOrder = block,
                hvPlayer = not who.slot and p or nil }
            for _, r in ipairs(who.rows) do
                r.hvOrder = block
                r.hvMenu = who.menu -- a right-click on any of a player's rows picks their rows (HV.LabelMenu)
                r.indent, r.tint = HV.INDENT, classTint(who.class, SPELL_TINT) -- the view draws both
                out[#out + 1] = r
                r.row = #out
            end
        end
    end
    -- each row's casts (at your own time where you moved one) by time: a cast inside the cooldown of the one
    -- before it is too soon. Each knows its neighbours on its row (hvPrev, hvNext), where its bands meet theirs.
    for _, who in ipairs(people) do
        for _, r in ipairs(who.rows) do
            for _, c in ipairs(r.casts) do
                claim(view, r, c, lead, length)
            end
            table.sort(r.casts, function(a, b)
                return a.t < b.t
            end)
            local prev
            for _, c in ipairs(r.casts) do
                c.row, c.cd, c.tooSoon, c.hvPrev, c.hvNext = r.row, r.cd, nil, prev, nil
                local gap = prev and c.t - prev.t
                if gap and r.cd and gap > SAME_MOMENT and gap < r.cd then
                    c.tooSoon = true
                end
                if prev then
                    prev.hvNext = c
                end
                prev = c
            end
        end
    end
    view.hvEmpty = #out == abilities
    view.hvNoteIds = noteIds
    local Panel = CRT.TimelineHealerPanel
    if Panel then
        Panel.Rows(view, out)
    end
    return out, shown
end

-- A dragged cast of yours let go at phase ph, seconds in, by someone who may not change the raid note: your
-- own time for that line (Notes/Shifts.lua), or back to the raid's when dropped on it. False when the line
-- changed since it was drawn.
function HV.MovePersonal(view, m, ph, seconds)
    local Notes, Shifts = CRT.Notes, CRT.NoteShifts
    local timer, raw = Notes:TimerAt(m.noteID, m.line)
    if not (Shifts and timer and m.expected ~= nil and raw == m.expected) then
        return false
    end
    if ph == timer.ph and seconds == timer.time then
        Shifts:Clear(m.noteID, m.line)
        return true
    end
    return Shifts:Set(m.noteID, m.line, ph, seconds, timer.spellId)
end

-- Drawing --------------------------------------------------------------------------------------------

local function bandTexture(view, n)
    local pool = view.hvBands
    local tex = pool[n]
    if not tex then
        tex = view.hvBandFrame:CreateTexture(nil, "ARTWORK")
        pool[n] = tex
    end
    tex:Show()
    return tex
end

local function moveLabel(view, n)
    view.hvMoveLabels = view.hvMoveLabels or {}
    local fs = view.hvMoveLabels[n]
    if not fs then
        fs = view.hvBandFrame:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
        view.hvMoveLabels[n] = fs
    end
    fs:Show()
    return fs
end

-- The ghosts of your moved casts at the raid's time (a faint square and a dashed pole on the cast's row), each
-- with "2:51 to 3:05" right of the later of the two. n: the band textures used so far; returns the new count
-- and the labels used.
local function drawMoved(view, n, x, length)
    local View = CRT.TimelineView
    local rowH, labels = View.ROW_H, 0
    local r, g, b = rgba("accent")
    for _, m in ipairs(view.marks or {}) do
        if m.moved and m.raidT and m.row then
            local gx, top = x(m.raidT), -(m.row - 1) * rowH
            n = n + 1
            local square = bandTexture(view, n)
            square:SetColorTexture(r, g, b, GHOST_ALPHA)
            square:ClearAllPoints()
            local cw = HV.CastW()
            square:SetPoint("TOPLEFT", view.track, "TOPLEFT", gx - cw / 2, top - HV.BandInset())
            square:SetSize(cw, cw)
            for y = 3, rowH - 3 - GHOST_DASH, GHOST_DASH + GHOST_GAP do
                n = n + 1
                local dash = bandTexture(view, n)
                dash:SetColorTexture(r, g, b, 1)
                dash:ClearAllPoints()
                dash:SetPoint("TOPLEFT", view.track, "TOPLEFT", gx - 1, top - y)
                dash:SetSize(2, GHOST_DASH)
            end
            labels = labels + 1
            local fs = moveLabel(view, labels)
            fs:SetTextColor(rgba("label"))
            fs:SetText(string.format(TEXT.moved, View.Format(m.raidT), View.Format(math.min(length, m.t))))
            fs:ClearAllPoints()
            fs:SetPoint("LEFT", view.track, "TOPLEFT", math.max(gx, x(m.t)) + HV.CastW() / 2 + 4, top - rowH / 2)
        end
    end
    return n, labels
end

-- A band texture at track x0, top, w by h, in r, g, b, a, at ARTWORK sublevel sub. n: its place in the pool.
local function bandRect(view, n, x0, top, w, h, r, g, b, a, sub)
    local tex = bandTexture(view, n)
    tex:SetDrawLayer("ARTWORK", sub)
    tex:SetColorTexture(r, g, b, a)
    tex:ClearAllPoints()
    tex:SetPoint("TOPLEFT", view.track, "TOPLEFT", x0, top)
    tex:SetSize(w, h)
    return tex
end

-- A cooldown row's colour: its player's class colour (accent when unknown), so each block reads as one colour.
local function laneColor(lane)
    local tint = lane.tint
    if tint then
        return tint[1], tint[2], tint[3]
    end
    local r, g, b = rgba("accent")
    return r, g, b
end

-- Where the filled band after cast c on its row ends, in track pixels: when its cooldown is up again, or at the
-- next cast's icon when that comes first (its own bands take over there). x: the track's time to x.
local function fillEnd(c, x, half)
    local xhi = x(c.t + c.cd)
    local nextC = c.hvNext
    if nextC and type(nextC.t) == "number" then
        return math.min(xhi, x(nextC.t) - half), xhi
    end
    return xhi, xhi
end

-- Cast m's cooldown bands on its row, in its row's colour, cut at the timeline's ends and meeting its icon
-- (HV.CastW() wide, centred on its time): after the icon filled up to when its cooldown is up again (or to the
-- next cast's icon), before it an outline only from when it was last up (or from where the cast before's filled
-- band ends, so no outline runs inside a filled band), with a solid line at each far end inside the timeline and
-- not inside another cast's band; red from the icon to the farthest later cast's icon on its row inside its
-- cooldown, so each too-soon pair is red once. n: the band textures used so far; returns the new count and the
-- pair: { tex (all of them), fill, outline, loEnd, hiEnd, red }, the last four nil when not drawn.
local function drawPair(view, n, m, x, length)
    local rowH = CRT.TimelineView.ROW_H
    local r, g, b = laneColor(m.hvLane)
    local t, cd, half = m.t, m.cd, HV.CastW() / 2
    local top, h = -(m.row - 1) * rowH - HV.BandInset(), HV.CastW()
    local p = { tex = {}, outline = {} }
    local function put(x0, y, w, hh, cr, cg, cb, a, sub)
        n = n + 1
        local tex = bandRect(view, n, x0, y, w, hh, cr, cg, cb, a, sub)
        p.tex[#p.tex + 1] = tex
        return tex
    end
    local xt, xlo = x(t), x(t - cd)
    local left, right = xt - half, xt + half -- the icon's edges
    local stop, xhi = fillEnd(m, x, half)
    if stop - right > 0 then
        p.fill = put(right, top, stop - right, h, r, g, b, BAND_ALPHA, 0)
        if stop == xhi and t + cd <= length then
            p.hiEnd = put(xhi - BAND_LINE_W, top, BAND_LINE_W, h, r, g, b, 1, 2)
        end
    end
    local prev = m.hvPrev
    local from = xlo
    if prev and type(prev.t) == "number" and prev.cd then
        from = math.max(xlo, (fillEnd(prev, x, half)))
    end
    if left - from > 0 then
        local w = left - from
        p.outline[1] = put(from, top, w, BAND_LINE_W, r, g, b, OUTLINE_ALPHA, 2)
        p.outline[2] = put(from, top - h + BAND_LINE_W, w, BAND_LINE_W, r, g, b, OUTLINE_ALPHA, 2)
        if from == xlo and t - cd >= 0 then
            p.loEnd = put(xlo, top, BAND_LINE_W, h, r, g, b, 1, 2)
            p.outline[3] = p.loEnd
        end
    end
    local far
    for _, c in ipairs(m.hvLane.casts or {}) do
        if type(c.t) == "number" and c.t - t > SAME_MOMENT and c.t < t + cd and (far == nil or c.t > far) then
            far = c.t
        end
    end
    if far and x(far) - half - right > 0 then
        local red = CRT.TimelineView.BAND_RED
        p.red = put(right, top, x(far) - half - right, h, red[1], red[2], red[3], red[4], 1)
    end
    return n, p
end

-- While the view draws one cast's bands itself (its selection or its drag), that cast's own bands here are
-- hidden; key is View.BandKey's, or nil to show them all again. Show and Hide only: nothing is drawn again.
function HV.HideBands(view, key)
    if view.hvHidden == key then
        return
    end
    local drawn = view.hvPairs or {}
    local old = view.hvHidden and drawn[view.hvHidden]
    for _, tex in ipairs(old and old.tex or {}) do
        tex:Show()
    end
    local new = key and drawn[key]
    for _, tex in ipairs(new and new.tex or {}) do
        tex:Hide()
    end
    view.hvHidden = key
end

-- The hover shadow ---------------------------------------------------------------------------------
-- Over an empty spot of a cooldown row, a see-through cast of its spell at the cursor's whole second: the icon
-- where a cast would sit and its bands outlined faintly. Its parts are made once (view.hvShadow: icon, and lines
-- 1-3 the before band's top, bottom and far end, 4-6 the after band's) and only moved while it shows.

-- The cooldown row under the cursor and the whole second a click there would place its spell at, or nil: not in
-- Healer CDs, off a cooldown row, over a cast on it, in combat, or while a cast, chip, phase line or the track
-- drags or a zoom selection runs.
function HV.ShadowAt(view)
    if view.mode ~= "healers" or not view.pull or view.move or view.chipMove or view.dragX or view.phaseDrag
        or (view.zoomSel and view.zoomSel.started) then
        return nil
    end
    if InCombatLockdown and InCombatLockdown() then
        return nil
    end
    local x, y = view:CursorOnTrack()
    local lane = view:LaneAtY(y)
    if not (lane and lane.kind == "healercd" and lane.player) then
        return nil
    end
    local View = CRT.TimelineView
    local length = math.max(1, view.extra and view.extra.length or 0)
    local trackW = math.max(1, view.trackW or 1)
    local half = HV.CastW() / 2
    for _, c in ipairs(lane.casts or {}) do
        if type(c.t) == "number" and math.abs(x - View.TimeToX(c.t, length, trackW)) <= half then
            return nil
        end
    end
    local t = math.floor(View.XToTime(x, length, trackW) + 0.5)
    return lane, math.max(0, math.min(math.floor(length), t))
end

local function makeShadow(view)
    local bf = view.hvBandFrame
    local sh = { icon = bf:CreateTexture(nil, "OVERLAY"), lines = {} }
    sh.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    sh.icon:SetAlpha(SHADOW_ICON_ALPHA)
    for i = 1, 6 do
        sh.lines[i] = bf:CreateTexture(nil, "ARTWORK", nil, 2)
    end
    view.hvShadow = sh
    return sh
end

local function hideShadow(view)
    local sh = view.hvShadow
    if sh and sh.on then
        sh.icon:Hide()
        for _, tex in ipairs(sh.lines) do
            tex:Hide()
        end
        sh.on, sh.key = false, nil
    end
end

-- One shadow line at track x0, top, w by h, or hidden when it has no width.
local function shadowLine(view, tex, x0, top, w, h, r, g, b)
    if w <= 0 then
        tex:Hide()
        return
    end
    tex:SetColorTexture(r, g, b, SHADOW_LINE_ALPHA)
    tex:ClearAllPoints()
    tex:SetPoint("TOPLEFT", view.track, "TOPLEFT", x0, top)
    tex:SetSize(w, h)
    tex:Show()
end

-- The shadow of lane's spell at t seconds, laid out once per row, second and zoom.
local function placeShadow(view, lane, t)
    local sh = view.hvShadow or makeShadow(view)
    local key = lane.key .. "@" .. t .. "@" .. tostring(view.trackW)
    if sh.on and sh.key == key then
        return
    end
    sh.on, sh.key = true, key
    local View = CRT.TimelineView
    local rowH, cw = View.ROW_H, HV.CastW()
    local length = math.max(1, view.extra and view.extra.length or 0)
    local trackW = math.max(1, view.trackW or 1)
    local function x(s)
        return View.TimeToX(math.max(0, math.min(length, s)), length, trackW)
    end
    local row = lane.row or 1
    local xt, half = x(t), cw / 2
    sh.icon:SetTexture(lane.icon)
    sh.icon:ClearAllPoints()
    sh.icon:SetPoint("CENTER", view.track, "TOPLEFT", xt, -(row - 1) * rowH - rowH / 2)
    sh.icon:SetSize(cw, cw)
    sh.icon:Show()
    local r, g, b = laneColor(lane)
    local top, h, L = -(row - 1) * rowH - HV.BandInset(), cw, sh.lines
    local cd = lane.cd
    if not cd then
        for _, tex in ipairs(L) do
            tex:Hide()
        end
        return
    end
    local xlo, xhi = x(t - cd), x(t + cd)
    shadowLine(view, L[1], xlo, top, xt - half - xlo, BAND_LINE_W, r, g, b)
    shadowLine(view, L[2], xlo, top - h + BAND_LINE_W, xt - half - xlo, BAND_LINE_W, r, g, b)
    shadowLine(view, L[3], xlo, top, t - cd >= 0 and BAND_LINE_W or 0, h, r, g, b)
    shadowLine(view, L[4], xt + half, top, xhi - xt - half, BAND_LINE_W, r, g, b)
    shadowLine(view, L[5], xt + half, top - h + BAND_LINE_W, xhi - xt - half, BAND_LINE_W, r, g, b)
    shadowLine(view, L[6], xhi - BAND_LINE_W, top, t + cd <= length and BAND_LINE_W or 0, h, r, g, b)
end

-- Each frame the cursor is over the track (over) in Healer CDs (the view's OnUpdate): the shadow where a click
-- would place a cast, with what it places in the hover readout; hidden anywhere else.
function HV.Hover(view, over)
    local lane, t
    if over and view.hvBandFrame then
        lane, t = HV.ShadowAt(view)
    end
    if not lane then
        hideShadow(view)
        return
    end
    placeShadow(view, lane, t)
    view.hover:SetText(string.format(TEXT.shadowAt, lane.label, CRT.TimelineView.Format(t), CRT.ShortName(lane.player.name)))
end

-- A left click on the track (the view's TrackClick, not the second of a double-click): on an empty spot of a
-- cooldown row it places the shadow's cast, as HV.DoubleClick does. True when it did (or said why not).
function HV.Click(view)
    local lane, t = HV.ShadowAt(view)
    if not lane then
        return false
    end
    hideShadow(view)
    HV.DoubleClick(view, t, lane)
    return true
end

-- The cooldown bands of the shown casts (drawPair's, at your time for a cast you moved), your moved casts'
-- ghosts, the panel rows (Timeline/HealerPanel.lua) and the hint line under the rows. Hides them all outside
-- Healer CDs. Each cast's bands are kept by View.BandKey in view.hvPairs, for HV.HideBands.
function HV.Draw(view, length)
    local on = view.mode == "healers" and view.pull ~= nil
    local n, labels = 0, 0
    view.hvPairs, view.hvHidden = {}, nil
    hideShadow(view) -- laid out again by the next hover, on what is drawn now
    if on then
        if not view.hvBandFrame then
            local bf = CreateFrame("Frame", nil, view.track)
            bf:SetAllPoints(view.track)
            view.hvBandFrame, view.hvBands = bf, {}
        end
        -- under the flags (DrawMarks puts them 8 above the track) and the selection's bands (7)
        view.hvBandFrame:SetFrameLevel((view.track:GetFrameLevel() or 0) + 6)
        local View = CRT.TimelineView
        local trackW = view.trackW
        length = math.max(1, length or 1)
        local function x(t)
            return View.TimeToX(math.max(0, math.min(length, t)), length, trackW)
        end
        for _, m in ipairs(view.marks or {}) do
            if m.hvLane and m.cd and m.row and type(m.t) == "number" then
                local p
                n, p = drawPair(view, n, m, x, length)
                local key = View.BandKey(m)
                if key then
                    view.hvPairs[key] = p
                end
            end
        end
        n, labels = drawMoved(view, n, x, length)
        view.unknownText:SetText(view.hvEmpty and TEXT.noHealers or (canEditRaid() and TEXT.hint or TEXT.hintOwn))
    end
    for i = n + 1, #(view.hvBands or {}) do
        view.hvBands[i]:Hide()
    end
    for i = labels + 1, #(view.hvMoveLabels or {}) do
        view.hvMoveLabels[i]:Hide()
    end
    local Panel = CRT.TimelineHealerPanel
    if Panel then
        Panel.Draw(view, on)
    end
    local Slots = CRT.TimelineHealerSlots
    if Slots then
        Slots.DrawBorders(view, on) -- each healer slot's name: solid with a player, dashed without
    end
    local Order = CRT.TimelineHealerOrder
    if on and Order then
        Order.Hook(view) -- a left-drag on a name or spell row's label reorders (Timeline/HealerOrder.lua)
    end
    -- a row's muted note on the track, at its start (a healer whose class isn't known yet, a healer slot's hint)
    local notes, rowH = 0, CRT.TimelineView.ROW_H
    for i, lane in ipairs(on and view.lanes or {}) do
        if lane.note then
            notes = notes + 1
            view.hvNotes = view.hvNotes or {}
            local fs = view.hvNotes[notes]
            if not fs then
                fs = view.hvBandFrame:CreateFontString(nil, "OVERLAY", "CRTFontSmall")
                view.hvNotes[notes] = fs
            end
            -- a healer slot's "Pick a player" in the warning colour
            local key = lane.noteWarn and CRT.PALETTE and CRT.PALETTE.warn and "warn"
            fs:SetTextColor(rgba(key or (CRT.PALETTE and CRT.PALETTE.muted and "muted" or "label")))
            fs:SetText(lane.note)
            fs:ClearAllPoints()
            fs:SetPoint("LEFT", view.track, "TOPLEFT", 6, -(i - 1) * rowH - rowH / 2)
            fs:Show()
        end
    end
    for i = notes + 1, #(view.hvNotes or {}) do
        view.hvNotes[i]:Hide()
    end
end

-- Redrawing on a roster or role change ------------------------------------------------------------
-- A view in Healer CDs (view:SetMode watches it) is drawn again when a role is set by hand (Groups:OnChange)
-- or the group or its roles change (GROUP_ROSTER_UPDATE, PLAYER_ROLES_ASSIGNED), once per burst of changes
-- (REDRAW_DELAY), and only while it shows Healer CDs.
local REDRAW_DELAY = 0.2
local watched = setmetatable({}, { __mode = "k" })
local pending, hooked = false, false

local function redraw()
    pending = false
    for v in pairs(watched) do
        if v.mode == "healers" and v.pull and v.frame and v.frame:IsVisible() then
            local ok, err = pcall(v.Refresh, v)
            if not ok and geterrorhandler then
                geterrorhandler()(err)
            end
        end
    end
end

function HV.Changed()
    if pending then
        return
    end
    pending = true
    if C_Timer and C_Timer.After then
        C_Timer.After(REDRAW_DELAY, redraw)
    else
        redraw()
    end
end

function HV.Watch(view)
    watched[view] = true
    if hooked then
        return
    end
    hooked = true
    if CRT.Groups and CRT.Groups.OnChange then
        CRT.Groups:OnChange(HV.Changed)
    end
    local events = CreateFrame("Frame")
    events:RegisterEvent("GROUP_ROSTER_UPDATE")
    events:RegisterEvent("PLAYER_ROLES_ASSIGNED")
    events:SetScript("OnEvent", HV.Changed)
    HV.events = events
end

-- A right-click on a player's name or spell row in the label column (View:LabelMenu): the menu that shows or hides
-- their rows (Timeline/HealerRows.lua), the view drawn again after each pick; on a healer slot's name row, the
-- slot's menu, and on a named healer's, Reassign player, Clear player and Duplicate all CDs above their rows
-- (Timeline/HealerSlots.lua). True when lane was one.
function HV.LabelMenu(view, owner, lane)
    local Slots = CRT.TimelineHealerSlots
    if lane and lane.kind == "healer" and lane.hvSlot and Slots then
        return Slots.HeaderMenu(view, owner, lane)
    end
    if lane and lane.kind == "healer" and lane.hvPlayer and Slots and Slots.PlayerMenu(view, owner, lane) then
        return true
    end
    local Picks = CRT.TimelineHealerRows
    if not (lane and lane.hvMenu and Picks) then
        return false
    end
    return Picks.Menu(owner, lane.hvMenu, function()
        view:Refresh()
    end)
end

-- A click (HV.Click) or double-click on a row of Healer CDs at t seconds: on a cooldown row, that cooldown is
-- placed at once for its player (a raid note line) by someone who may change the raid note. Anyone else places
-- it only on their own row, as one of their reminders (Only me); on another player's row nothing is placed and
-- a chat line says why. On a healer slot's row the line is tagged as the slot's player (its name, else its spec word,
-- Timeline/HealerSlots.lua), and a slot from the note's words is kept for the boss; anyone else's cast on an open
-- slot (no player yet) is one of their reminders, as on their own row. True when the click was this view's (a
-- cooldown, a player's or a panel row).
function HV.DoubleClick(view, t, lane)
    if not lane then
        return false
    end
    if lane.kind == "healer" or lane.kind == "hvpanel" then
        return true
    end
    if lane.kind ~= "healercd" then
        return false
    end
    local e = { spellID = lane.spellID, name = lane.label, class = lane.entry and lane.entry.class }
    local Notes = CRT.Notes
    local raid = Notes and Notes.CanEditRaid and Notes:CanEditRaid()
    local slot, Slots = lane.player.slot, CRT.TimelineHealerSlots
    if raid then
        if slot and Slots and view:EncounterNumber() then
            Slots.Ensure(view:EncounterNumber(), slot)
            if Slots.Tidy then
                Slots.Tidy(Slots.Context(view), slot) -- a lone slot 2's old plain-word lines take its number first
            end
        end
        view:PlaceCooldownAt(t, e, lane.player.tag or lane.player.name)
    elseif lane.player.me or (slot and not slot.player) then
        view:PlaceCooldownAt(t, e) -- your own row or an open slot: one of your reminders, as a dropped cooldown
    else
        CRT:Print(TEXT.notLead)
    end
    return true
end
