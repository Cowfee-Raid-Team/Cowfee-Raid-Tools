local ADDON, CRT = ...

-- Export reminders: your Only me reminders written as timeline reminder text, the format Import reminders reads
-- (Timeline/ImportReminders.lua: its header and its key:value lines), so a friend pastes them in their Import tab.
-- And the same reminders as CRT's own alert code (Alerts/Share.lua) for Send (Timeline/ShareReminders.lua).
-- Pure: nothing here draws or sends. The Export tab of the Share reminders window is Timeline/ImportWindow.lua.
--
-- Which reminders: only yours in CRT.db.alerts.reminders (Shareable): never a raid note line, never one imported
-- for someone else (import.forOther), never one saved as Raid note (raidNote, Notes/MechNote.lua). A reminder on
-- any difficulty (an older one, no group) goes with both difficulty groups.
-- Each typed time of a reminder is one line; it counts as one reminder however many lines and groups it has. A
-- reminder that follows a boss ability's casts has no time of its own: the text can't hold it, so it is left out and
-- counted (Send keeps it: the code carries the whole reminder). One with no time that reads is counted apart.
--
-- A line is the inverse of Import's mapping (Import.Speech, Import.Display, Import.Times, Import.Warn):
--   ph, time    the phase and seconds: phase 1 from the pull, a later phase from its start (as typed times are)
--   tag         "everyone", or the player it is for (For a member)
--   dur         Show from (warn, 5 when none)
--   text        the reminder's text (";" written as ",", line breaks as spaces, so the line still reads)
--   colors      "r g b a", four decimals, when it has a colour
--   spellid     its spell
--   TTS         true when it reads the text out, or its Say instead words in place of true
--   countdown   where Count down starts (CountFrom), when it counts
--   TTSTimer    0 for At 0, or Before 0's seconds (SpeakBefore), when it reads the text out
--   DisplayType Circle when it shows the circle, else Text when it shows the text
-- The header is "EncounterID:<id>;Difficulty:<Heroic or Mythic>;Name:<boss>", Normal/Heroic written as Heroic
-- (Import reads Normal and Heroic as one group); a blank line between bosses.
--
--   Export.Shareable(r)              whether a reminder is one of yours to share
--   Export.Rename(text, from, to)    from's name (no realm), whole word, any case, as to's; and how many
--   Export.Text(opts)                the text and { reminders, bosses, leftOut, noTime, lines }
--   Export.Payload(opts)             the alert code for Send and { reminders, bosses, groups }, or nil and why
-- opts: { boss = encounter ID (nil: every boss, in route order), difficulty = "nh", "mythic" or "both",
--         tag = a player's name (nil: everyone), from = your name, to = the name yours becomes (nil: none) }

local Export = {}
CRT.TimelineExport = Export

local TEXT = CRT.Locale("Timeline.ExportReminders", {
    nothing = "No reminders to send for that choice.",
})
Export.TEXT = TEXT

Export.EVERYONE = "everyone"
-- the difficulty choices and the groups each takes
Export.GROUPS = { nh = { "nh" }, mythic = { "mythic" }, both = { "nh", "mythic" } }
-- the header's difficulty for each group
Export.DIFFICULTY = { nh = "Heroic", mythic = "Mythic" }

local function trim(s)
    return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function R()
    return CRT.AlertReminders
end

-- Whether a reminder is one of yours to share: not on a Raid note, not imported for someone else.
function Export.Shareable(r)
    if type(r) ~= "table" then
        return false
    end
    if R().InNote(r) then
        return false
    end
    return not (type(r.import) == "table" and r.import.forOther)
end

-- Whether a reminder goes with a difficulty group: its own group, or none (any difficulty).
local function inGroup(r, group)
    local g = R().GroupOf(r)
    return g == nil or g == group
end

-- A byte that is part of a word: a letter, a digit, or any byte of a non-ASCII letter (UTF-8).
local function wordByte(b)
    return b ~= nil and (b >= 128 or (b >= 48 and b <= 57) or (b >= 65 and b <= 90) or (b >= 97 and b <= 122))
end

local function shortName(name)
    return CRT.ShortName and CRT.ShortName(name) or (tostring(name):match("^([^%-]+)%-") or name)
end

-- Your realm, read on each call: GetNormalizedRealmName, or when it gives nothing (early in loading) UnitFullName's
-- second value; "" when neither has one. A secret value or an error counts as none.
function Export.MyRealm()
    local function text(v)
        return not (issecretvalue and issecretvalue(v)) and type(v) == "string" and v ~= "" and v or nil
    end
    local realm
    if GetNormalizedRealmName then
        local ok, r = pcall(GetNormalizedRealmName)
        realm = ok and text(r) or nil
    end
    if not realm and UnitFullName then
        local ok, _, r = pcall(UnitFullName, "player")
        realm = ok and text(r) or nil
    end
    return realm or ""
end

-- A realm as two spellings of it compare: no spaces, hyphens or apostrophes, lower case.
local function squashRealm(s)
    return (tostring(s or ""):gsub("[%s%-']", ""):lower())
end

-- The end of a "-Realm" right after a name ending at e, when that realm is yours (realm, compared squashed:
-- "Area52", "Area 52", "Azjol-Nerub", "Kil'jaeden"); else e. The realm runs over letters, digits, apostrophes,
-- hyphens and spaces, and ends at a word's end.
local function realmEnd(text, e, realm)
    local want = squashRealm(realm)
    if want == "" or text:byte(e + 1) ~= 45 then
        return e
    end
    local found, i = e, e + 1
    while true do
        local b = text:byte(i + 1)
        if not (wordByte(b) or b == 39 or b == 45 or b == 32) then
            break
        end
        i = i + 1
        if wordByte(text:byte(i)) and not wordByte(text:byte(i + 1)) and squashRealm(text:sub(e + 2, i)) == want then
            found = i
        end
        if #squashRealm(text:sub(e + 2, i)) > #want then
            break
        end
    end
    return found
end

-- from's name in text as to's: whole words only, in any case (lower() folds ASCII letters only, as Import's
-- name match does), the realm of either left off; a "-Realm" written after the name goes with it when it is your
-- realm (realm, default Export.MyRealm(): "Solex-Area52" becomes "Bram"); another stays ("Solex-Tess" becomes
-- "Bram-Tess"). Returns the text and how many it changed.
function Export.Rename(text, from, to, realm)
    if type(text) ~= "string" or type(from) ~= "string" or type(to) ~= "string" then
        return text, 0
    end
    from, to = shortName(trim(from)), shortName(trim(to))
    if from == "" or to == "" then
        return text, 0
    end
    realm = realm or Export.MyRealm()
    local low, want = text:lower(), from:lower()
    local out, i, n = {}, 1, 0
    while true do
        local s, e = low:find(want, i, true)
        if not s then
            break
        end
        if not wordByte(text:byte(s - 1)) and not wordByte(text:byte(e + 1)) then
            out[#out + 1] = text:sub(i, s - 1)
            out[#out + 1] = to
            n = n + 1
            i = realmEnd(text, e, realm) + 1
        else
            out[#out + 1] = text:sub(i, s)
            i = s + 1
        end
    end
    out[#out + 1] = text:sub(i)
    return table.concat(out), n
end

-- A value as a line can hold it: no ";" (it ends a pair) and no line break.
local function clean(s)
    return (tostring(s or ""):gsub(";", ","):gsub("[\r\n]+", " "))
end

-- Seconds on the tenth, with one decimal ("135.5", "188.0"), as the sample writes them.
local function tenths(t)
    return ("%.1f"):format(math.floor(t * 10 + 0.5) / 10)
end

local function number(v)
    return ("%.10g"):format(v)
end

-- What a reminder reads out, as the line's TTS, countdown and TTSTimer (the inverse of Import.Speech).
local function speechPairs(r, words, out)
    local o = r.outputs or {}
    if o.speech == false then
        return
    end
    local mode = r.speech or "text"
    local speak = mode ~= "count"
    local count = mode == "textcount" or mode == "count"
    if speak then
        out[#out + 1] = "TTS:" .. (words and clean(words) or "true")
    end
    if count then
        out[#out + 1] = "countdown:" .. number(R().CountFrom(r))
    end
    if speak and r.speakAt == "zero" then
        out[#out + 1] = "TTSTimer:0"
    elseif speak and r.speakAt == "before" then
        out[#out + 1] = "TTSTimer:" .. number(R().SpeakBefore(r))
    end
end

-- One line of a reminder at one time. opts as Export.Text's.
function Export.Line(r, ph, t, opts)
    local text, words = trim(r.text), type(r.speakText) == "string" and trim(r.speakText) or ""
    if opts.from and opts.to then
        text = Export.Rename(text, opts.from, opts.to)
        words = Export.Rename(words, opts.from, opts.to)
    end
    local out = { "ph:" .. tostring(ph), "time:" .. tenths(t), "tag:" .. clean(opts.tag or Export.EVERYONE),
        "dur:" .. number(type(r.warn) == "number" and r.warn or 5), "text:" .. clean(text) }
    local c = r.color
    if type(c) == "table" and type(c[1]) == "number" and type(c[2]) == "number" and type(c[3]) == "number" then
        out[#out + 1] = ("colors:%.4f %.4f %.4f %s"):format(c[1], c[2], c[3], number(type(c[4]) == "number" and c[4] or 1))
    end
    if type(r.spellID) == "number" and r.spellID > 0 then
        out[#out + 1] = "spellid:" .. number(r.spellID)
    end
    speechPairs(r, words ~= "" and words or nil, out)
    local o = r.outputs or {}
    if o.circle then
        out[#out + 1] = "DisplayType:Circle"
    elseif o.text then
        out[#out + 1] = "DisplayType:Text"
    end
    return table.concat(out, ";") .. ";"
end

-- The bosses to write: the one picked, else every boss in route order (bosses off the route after).
local function bossList(opts)
    if type(opts.boss) == "number" then
        return { opts.boss }
    end
    return CRT.AlertShare.BossList({})
end

local function bossName(enc)
    return clean(CRT.AlertShare.BossName(enc))
end

-- One boss and group: its lines (each typed time of each shareable reminder). Each reminder's id goes in
-- counts.written, counts.ability (it follows a boss ability's casts, so has no time of its own) or counts.noTime
-- (no typed time, or typed times that don't read), keyed so one on both difficulty groups counts once.
local function bossLines(enc, group, opts, counts)
    local lines = {}
    for _, e in ipairs(R():List(enc)) do
        local r = e.r
        if Export.Shareable(r) and inGroup(r, group) then
            local times, source = R():Times(enc, r, nil, group)
            local n = 0
            if source == "typed" then
                for _, t in ipairs(times) do
                    if type(t.t) == "number" and t.t >= 0 and type(t.ph) == "number" then
                        lines[#lines + 1] = Export.Line(r, t.ph, t.t, opts)
                        n = n + 1
                    end
                end
            end
            local key = tostring(enc) .. ":" .. tostring(e.id)
            if n > 0 then
                counts.written[key] = true
            elseif source == "reference" then
                counts.ability[key] = true
            else
                counts.noTime[key] = true
            end
        end
    end
    return lines
end

local function size(set)
    local n = 0
    for _ in pairs(set) do
        n = n + 1
    end
    return n
end

-- The text of opts' reminders, and { reminders (written, each once however many lines and groups), bosses (with
-- a line), leftOut (left out: they follow a boss ability), noTime (left out: no time that reads), lines }.
function Export.Text(opts)
    opts = opts or {}
    local groups = Export.GROUPS[opts.difficulty] or Export.GROUPS.both
    local blocks, info = {}, { bosses = 0, lines = 0 }
    local counts = { written = {}, ability = {}, noTime = {} }
    for _, enc in ipairs(bossList(opts)) do
        local any = false
        for _, group in ipairs(groups) do
            local lines = bossLines(enc, group, opts, counts)
            info.lines = info.lines + #lines
            if #lines > 0 then
                any = true
                local head = ("EncounterID:%d;Difficulty:%s;Name:%s"):format(enc, Export.DIFFICULTY[group], bossName(enc))
                blocks[#blocks + 1] = head .. "\n" .. table.concat(lines, "\n")
            end
        end
        if any then
            info.bosses = info.bosses + 1
        end
    end
    -- a reminder written in one group and left out in the other counts as written
    for key in pairs(counts.written) do
        counts.ability[key], counts.noTime[key] = nil, nil
    end
    info.reminders, info.leftOut, info.noTime = size(counts.written), size(counts.ability), size(counts.noTime)
    return table.concat(blocks, "\n\n"), info
end

-- The saved reminder a share part names ("r:<enc>:<id>", Alerts/Share.lua's eachPart).
local function partReminder(part)
    local id = type(part.id) == "string" and part.id:match("^r:[^:]+:(.+)$")
    for _, e in ipairs(id and R():List(part.enc) or {}) do
        if tostring(e.id) == id then
            return e.r
        end
    end
    return nil
end

-- The alert code (Alerts/Share.lua's payload, Mech Alerts only) of opts' reminders, with from's name in each
-- text and Say instead words as to's, and { reminders, bosses, groups = { nh, mythic } (the groups it holds) };
-- or nil and why. Reminders that follow a boss ability go too.
function Export.Payload(opts)
    opts = opts or {}
    local AS = CRT.AlertShare
    local want = {}
    for _, g in ipairs(Export.GROUPS[opts.difficulty] or Export.GROUPS.both) do
        want[g] = true
    end
    local payload, n = AS:Collect({ bosses = bossList(opts), reminders = true, pick = function(part)
        return part.kind == "reminder" and (want[part.group] or part.group == "any")
            and Export.Shareable(partReminder(part))
    end })
    if n == 0 then
        return nil, TEXT.nothing
    end
    local info = { reminders = 0, bosses = 0, groups = {} }
    for _, byGroup in pairs(payload.boss) do
        info.bosses = info.bosses + 1
        for group, slot in pairs(byGroup) do
            for _, r in ipairs(slot.reminders or {}) do
                info.reminders = info.reminders + 1
                if group == "any" then
                    for g in pairs(want) do
                        info.groups[g] = true
                    end
                else
                    info.groups[group] = true
                end
                if opts.from and opts.to then
                    r.text = Export.Rename(r.text, opts.from, opts.to)
                    if type(r.speakText) == "string" then
                        r.speakText = Export.Rename(r.speakText, opts.from, opts.to)
                    end
                end
            end
        end
    end
    local code, err = CRT.Share.Encode(AS.KIND, AS.VERSION, payload)
    if not code then
        return nil, err
    end
    return code, info
end
