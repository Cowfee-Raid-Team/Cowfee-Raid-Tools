local ADDON, CRT = ...

-- Send reminders: your Only me reminders sent straight to one group member, who accepts or declines them. The
-- Share reminders window's Export tab (Timeline/ImportWindow.lua) has the Send to dropdown and the Send button;
-- the reminders and the name swap are Timeline/ExportReminders.lua's (Export.Payload: CRT's own alert code,
-- Alerts/Share.lua, Mech Alerts only); the merge is Alerts/Share.lua's Read and Apply.
--
-- Sending (Share.Send(name, opts)): never in combat or a boss fight; only to a member of your group. Your name
-- in each reminder's text and Say instead words becomes theirs. The code goes as an addon message to that player
-- alone (CRT.Comm:Send with a target: WHISPER), in parts with a hash. The status line (Share.Status, told to
-- Share.OnStatus's listener) says "Sent to Bram: 36 reminders. Waiting for an answer...", then "Bram accepted." or
-- "Bram declined."; with no word from their CRT within ANSWER_WAIT seconds, "No answer from Bram. They may have an
-- older CRT." Their CRT answers "got" as soon as the reminders arrive, so a slow click on their popup is no "no answer".
-- Receiving (Share.Receive): only a WHISPER from a member of your group, addressed to you (the text's first line is
-- your name); parts that don't all arrive within TIMEOUT seconds or don't add up to their hash are dropped. A popup
-- asks: "Solex sent you 36 reminders for 8 bosses (Mythic)." with Accept and Decline, held until you are out of
-- combat, one at a time (a newer send from the same player replaces the one waiting). Decline, Escape and closing
-- it are Decline. Accept reads the code again and merges it (Apply): new ones added, one for the same ability or
-- text replaces yours, your others stay. One of yours saved as Raid note is never changed: the incoming one is
-- added beside it. Chat: "Added 36 reminders from Solex (4 replaced)."
--
-- Messages under PREFIX: a part "<hash>|<part>|<total>|<data>" (as Timeline/HealerOrderShare.lua's), the whole
-- text "<receiver's name>\n<alert code>"; an answer "A|<hash>|got", "A|<hash>|yes" or "A|<hash>|no".
-- Game calls (warcraft.wiki.gg, read 2026-12-12): C_ChatInfo.RegisterAddonMessagePrefix(prefix), at most 16
-- characters; C_ChatInfo.SendAddonMessage(prefix, text, "WHISPER", target) through CRT.Comm; CHAT_MSG_ADDON
-- (prefix, text, channel, sender), channel "WHISPER" for a message to you alone; IsInRaid, GetNumGroupMembers,
-- UnitName(unit) -> name, realm (nil for your own realm), UnitIsUnit, Ambiguate(name, "none"), InCombatLockdown,
-- PLAYER_REGEN_ENABLED, GetTime, C_Timer.After. The popup is the game's StaticPopup with CRT's own dialog
-- (Gethe/wow-ui-source live, Blizzard_StaticPopup/StaticPopup.lua): button2 and Escape run OnCancel(dialog, data,
-- "clicked"); the game hiding it for another runs it with "override" (it is asked again); StaticPopup_Hide runs no
-- OnCancel.

local Shared = CRT.Comm

local Share = {}
CRT.ReminderShare = Share

local PREFIX = "CRTRemind1"
local CHUNK = 200 -- data bytes a part; the header is at most 21 characters, so a message stays under 255
local MAX_PARTS = 80
local TIMEOUT = 30 -- seconds a receiver waits for every part
local ANSWER_WAIT = 20 -- seconds a sender waits for the receiver's CRT to answer
local RETRY = 1 -- seconds before a popup the game hid for another is asked again
local POPUP = "CRT_SHARE_REMINDERS"
Share.PREFIX, Share.CHUNK, Share.MAX_PARTS, Share.TIMEOUT, Share.ANSWER_WAIT, Share.POPUP =
    PREFIX, CHUNK, MAX_PARTS, TIMEOUT, ANSWER_WAIT, POPUP

-- Some keys below format two or more values (%s, %d) in a fixed order: a translation keeps that order (see Locale.lua).
local TEXT = CRT.Locale("Timeline.ShareReminders", {
    sent = "Sent to %s: %s. Waiting for an answer...",
    accepted = "%s accepted.",
    declined = "%s declined.",
    noAnswer = "No answer from %s. They may have an older CRT.",
    notSent = "Not sent.",
    busy = "Can't send during combat or a boss fight.",
    tooLong = "Too many reminders to send at once. Pick one boss.",
    noMember = "Pick a group member to send to.",
    offer = "%s sent you %s for %s (%s).",
    offerNote = "%s in their text becomes your name. They go on your Personal notes row.",
    reminders = { "%d reminder", "%d reminders" },
    bosses = { "%d boss", "%d bosses" },
    groups = { nh = "Normal/Heroic", mythic = "Mythic" },
    bothGroups = "Normal/Heroic and Mythic",
    anyDifficulty = "any difficulty",
    accept = "Accept",
    decline = "Decline",
    added = { "Added %d reminder from %s (%d replaced).", "Added %d reminders from %s (%d replaced)." },
    combat = "Can't add reminders during combat. You'll be asked again after combat.",
    unread = "Reminders from %s could not be read: %s",
    what = "the reminders",
})
Share.TEXT = TEXT

if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
end

local status = { text = "", color = nil } -- the sender's status line
local listener -- the window's: function(text, color)
local waiting = {} -- hash -> { name, full, got } of a send that waits for its answer
local incoming = {} -- sender -> { hash, total, parts, count, started }
local offers = {} -- received sends waiting for the popup, oldest first
local showing -- the offer the popup shows
local WHAT = { what = TEXT.what, dropped = function()
    wipe(waiting)
    Share.SetStatus(TEXT.notSent, "bad")
end }

local function plural(pair, n)
    return (n == 1 and pair[1] or pair[2]):format(n)
end

local function lower(s)
    return (tostring(s or ""):gsub("%s", ""):lower())
end

-- The status line ---------------------------------------------------------------------------------------------

function Share.SetStatus(text, color)
    status.text, status.color = text or "", color
    if listener then
        listener(status.text, status.color)
    end
end

function Share.Status()
    return status.text, status.color
end

-- The one listener (the Export tab's status line), told each change.
function Share.OnStatus(fn)
    listener = fn
end

-- Who -------------------------------------------------------------------------------------------------------------

local function plain(v)
    return not Shared.IsSecret(v)
end

-- Your name, without the realm, or nil.
function Share.MyName()
    local ok, name = pcall(UnitName, "player")
    return ok and plain(name) and type(name) == "string" and name ~= "" and name or nil
end

local function isMe(unit)
    local ok, me = pcall(UnitIsUnit, unit, "player")
    return ok and plain(me) and me == true
end

-- Your group's members but you, by name: { name (no realm), full (the name to send to: "Name", or "Name-Realm"
-- from another realm), unit }. None out of a group.
function Share.Members()
    local out = {}
    local okRaid, raid = pcall(IsInRaid)
    raid = okRaid and raid == true
    local okN, n = pcall(GetNumGroupMembers)
    n = okN and plain(n) and type(n) == "number" and n or 0
    local count = raid and n or (n - 1)
    for i = 1, count do
        local unit = (raid and "raid" or "party") .. i
        if not isMe(unit) then
            local ok, name, realm = pcall(UnitName, unit)
            if ok and plain(name) and plain(realm) and type(name) == "string" and name ~= "" then
                local full = (type(realm) == "string" and realm ~= "") and (name .. "-" .. realm) or name
                out[#out + 1] = { name = name, full = full, unit = unit }
            end
        end
    end
    table.sort(out, function(a, b)
        return a.name:lower() < b.name:lower()
    end)
    return out
end

-- The member a name is ("Name" or "Name-Realm", as a message's sender or a Send to pick), or nil.
function Share.Member(name)
    if type(name) ~= "string" or name == "" then
        return nil
    end
    local want = lower(Ambiguate and Ambiguate(name, "none") or name)
    for _, m in ipairs(Share.Members()) do
        if lower(m.full) == want or lower(m.full) == lower(name) then
            return m
        end
    end
    return nil
end

-- Sending ------------------------------------------------------------------------------------------------------

-- The messages for a text, in order, and its hash.
function Share.Pack(text)
    local hash = Shared.Fingerprint(text)
    local parts = {}
    for pos = 1, #text, CHUNK do
        parts[#parts + 1] = text:sub(pos, pos + CHUNK - 1)
    end
    local out = {}
    for i, part in ipairs(parts) do
        out[i] = hash .. "|" .. i .. "|" .. #parts .. "|" .. part
    end
    return out, hash
end

local function busy()
    local Notes = CRT.Notes
    if Notes and Notes.Busy then
        return Notes.Busy()
    end
    return InCombatLockdown and InCombatLockdown() or false
end

-- Sends opts' reminders ({ boss, difficulty }, as Export.Payload's) to a group member (their full name, or their
-- name). Returns true, or false and why; the status line says either.
function Share.Send(name, opts)
    local function refuse(why)
        Share.SetStatus(why, "bad")
        return false, why
    end
    if busy() then
        return refuse(TEXT.busy)
    end
    local m = Share.Member(name)
    if not m then
        return refuse(TEXT.noMember)
    end
    opts = opts or {}
    local code, info = CRT.TimelineExport.Payload({ boss = opts.boss, difficulty = opts.difficulty,
        from = Share.MyName(), to = m.name })
    if not code then
        return refuse(info)
    end
    local messages, hash = Share.Pack(m.name .. "\n" .. code)
    if #messages > MAX_PARTS then
        return refuse(TEXT.tooLong)
    end
    local w = { name = m.name, full = m.full }
    waiting[hash] = w
    if not Shared:Send(PREFIX, messages, WHAT, m.full) then
        waiting[hash] = nil
        return false, TEXT.notSent -- WHAT.dropped said so
    end
    Share.SetStatus(TEXT.sent:format(m.name, plural(TEXT.reminders, info.reminders)))
    C_Timer.After(ANSWER_WAIT, function()
        if waiting[hash] == w and not w.got then
            waiting[hash] = nil
            Share.SetStatus(TEXT.noAnswer:format(w.name), "warn")
        end
    end)
    return true
end

local function answer(full, hash, word)
    Shared:Send(PREFIX, { "A|" .. hash .. "|" .. word }, WHAT, full)
end

-- An answer to one of your sends, from the member it went to.
local function answered(m, hash, word)
    local w = waiting[hash]
    if not w or lower(w.full) ~= lower(m.full) then
        return
    end
    if word == "got" then
        w.got = true
    elseif word == "yes" or word == "no" then
        waiting[hash] = nil
        Share.SetStatus((word == "yes" and TEXT.accepted or TEXT.declined):format(w.name), word == "yes" and "good" or "warn")
    end
end

-- Receiving -----------------------------------------------------------------------------------------------------

-- A read code's reminders only; one that would replace a reminder of yours saved as Raid note is added as new
-- beside it, so the raid note is never changed.
local function prepare(info)
    local R = CRT.AlertReminders
    local items = {}
    for _, it in ipairs(info.items) do
        if it.kind == "reminder" then
            if it.target and R.InNote(R:Get(it.enc, it.target)) then
                it.status, it.target = "new", nil
            end
            items[#items + 1] = it
        end
    end
    info.items = items
    return info
end

-- The difficulty an offer's reminders are for, in words.
local function difficultyOf(info)
    local seen = {}
    for _, it in ipairs(info.items) do
        seen[it.group] = true
    end
    if seen.nh and seen.mythic then
        return TEXT.bothGroups
    elseif seen.nh or seen.mythic then
        return TEXT.groups[seen.nh and "nh" or "mythic"]
    end
    return TEXT.anyDifficulty
end

-- The popup's text: who sent how many for how many bosses, then the muted line.
function Share.OfferText(o)
    local line = TEXT.offer:format(o.from, plural(TEXT.reminders, #o.info.items), plural(TEXT.bosses, #o.info.bosses),
        difficultyOf(o.info))
    local UI = CRT.UI
    local note = TEXT.offerNote:format(o.from)
    return line .. "\n\n" .. (UI and UI.ColorText and UI.ColorText(note, "muted") or note)
end

local function inCombat()
    return InCombatLockdown and InCombatLockdown() or false
end

local function dialog()
    local d = StaticPopupDialogs[POPUP]
    if not d then
        d = {
            text = "", -- text_arg1 is shown as it is
            hideOnEscape = 1,
            noCancelOnReuse = 1,
            timeout = 0,
            whileDead = 1,
            OnAccept = function(_, data)
                Share.Answer(data, true)
            end,
            OnCancel = function(_, data, reason)
                if reason == "clicked" then
                    Share.Answer(data, false) -- Decline, Escape
                else
                    Share.Requeue(data) -- the game hid it for another: asked again
                end
            end,
        }
        StaticPopupDialogs[POPUP] = d
    end
    d.button1, d.button2 = TEXT.accept, TEXT.decline
    return d
end

-- Shows the oldest waiting offer, unless one shows or you are in combat (then PLAYER_REGEN_ENABLED does).
function Share.ShowNext()
    if showing or #offers == 0 or inCombat() then
        return false
    end
    if not (StaticPopupDialogs and StaticPopup_Show) then
        return false
    end
    local o = table.remove(offers, 1)
    showing = o
    dialog()
    local ok, frame = pcall(StaticPopup_Show, POPUP, Share.OfferText(o), nil, o)
    if not ok or type(frame) ~= "table" then
        showing = nil
        table.insert(offers, 1, o) -- no free dialog: asked again after the next combat
        return false
    end
    local UI = CRT.UI
    if UI and UI.LiftOver and UI.ShownPopup then
        UI.LiftOver(UI.ShownPopup(frame, POPUP))
    end
    return true
end

-- A new offer: one waiting (or showing) from the same player goes, and this one takes its place in the line.
function Share.Offer(o)
    local at
    for i = #offers, 1, -1 do
        if lower(offers[i].full) == lower(o.full) then
            table.remove(offers, i)
            at = i
        end
    end
    if showing and lower(showing.full) == lower(o.full) then
        showing = nil
        at = 1
        if StaticPopup_Hide then
            StaticPopup_Hide(POPUP) -- runs no OnCancel
        end
    end
    table.insert(offers, at or (#offers + 1), o)
    return Share.ShowNext()
end

-- The offer the game hid goes back to the front, and is asked again a moment later.
function Share.Requeue(o)
    if o and showing == o then
        showing = nil
        table.insert(offers, 1, o)
        C_Timer.After(RETRY, Share.ShowNext)
    end
end

-- Accept (yes) merges the offer's reminders and says so; Decline doesn't. Either answers the sender, and the next
-- offer shows. Accept in combat holds it until combat ends.
function Share.Answer(o, yes)
    if not o then
        return
    end
    if showing == o then
        showing = nil
    end
    if yes then
        local AS = CRT.AlertShare
        local info, err = AS:Read(o.code, { defs = false })
        if not info then
            CRT:Print(TEXT.unread:format(o.from, tostring(err)))
            answer(o.full, o.hash, "no")
            return Share.ShowNext()
        end
        prepare(info)
        local n = AS:Apply(info, function(item)
            return item.kind == "reminder"
        end)
        if not n then
            table.insert(offers, 1, o)
            CRT:Print(TEXT.combat)
            return
        end
        local replaced = 0
        for _, it in ipairs(info.items) do
            if it.status == "replace" then
                replaced = replaced + 1
            end
        end
        CRT:Print((n == 1 and TEXT.added[1] or TEXT.added[2]):format(n, o.from, replaced))
    end
    answer(o.full, o.hash, yes and "yes" or "no")
    Share.ShowNext()
end

-- A whole text arrived: addressed to you, a code that reads: an offer.
local function received(m, hash, text)
    local to, code = text:match("^([^\n]*)\n(.*)$")
    local me = Share.MyName()
    if not (to and me and to:lower() == me:lower()) then
        return
    end
    local info, err = CRT.AlertShare:Read(code, { defs = false })
    if not info then
        CRT:Print(TEXT.unread:format(m.name, tostring(err)))
        return
    end
    prepare(info)
    if #info.items == 0 then
        return
    end
    answer(m.full, hash, "got")
    Share.Offer({ from = m.name, full = m.full, hash = hash, code = code, info = info })
end

function Share.Receive(prefix, message, channel, sender)
    if Shared.IsSecret(prefix) or Shared.IsSecret(message) or Shared.IsSecret(channel) or Shared.IsSecret(sender) then
        return
    end
    if prefix ~= PREFIX or type(message) ~= "string" or type(sender) ~= "string" or channel ~= "WHISPER" then
        return
    end
    local m = Share.Member(sender)
    if not m then
        return -- not from your group (and never from you)
    end
    local ahash, word = message:match("^A|(%x+)|(%a+)$")
    if ahash then
        return answered(m, ahash, word)
    end
    local hash, part, total, data = message:match("^(%x+)|(%d+)|(%d+)|(.*)$")
    part, total = tonumber(part), tonumber(total)
    if not (hash and part and total) or total < 1 or total > MAX_PARTS or part < 1 or part > total or #data > CHUNK then
        return
    end
    local now = GetTime()
    for key, buffer in pairs(incoming) do
        if now - buffer.started > TIMEOUT then
            incoming[key] = nil
        end
    end
    local key = lower(m.full)
    local buffer = incoming[key]
    if not buffer or buffer.hash ~= hash or buffer.total ~= total then
        buffer = { hash = hash, total = total, parts = {}, count = 0, started = now }
        incoming[key] = buffer
    end
    if not buffer.parts[part] then
        buffer.parts[part] = data
        buffer.count = buffer.count + 1
    end
    if buffer.count < buffer.total then
        return
    end
    incoming[key] = nil
    local text = table.concat(buffer.parts, "", 1, buffer.total)
    if Shared.Fingerprint(text) ~= hash then
        return
    end
    received(m, hash, text)
end

-- For tests: the offers waiting and the one shown.
function Share.Offers()
    return offers, showing
end

local events = CreateFrame("Frame")
events:RegisterEvent("CHAT_MSG_ADDON")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event, prefix, message, channel, sender)
    if event == "PLAYER_REGEN_ENABLED" then
        Share.ShowNext()
    else
        Share.Receive(prefix, message, channel, sender)
    end
end)
