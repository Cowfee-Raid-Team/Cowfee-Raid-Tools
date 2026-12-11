local ADDON, CRT = ...

-- Developer builds only: the Healer CDs tour (/crt dev tour healers), a scene of the tour mode (CRT_Dev/Dev/Tour.lua).
-- A made-up raid of 20 with five healers, one per healing spec, all named after coffee; you are the Holy Paladin
-- (Mochabrew) and, for the last step, the raid lead (Arabica, a tank). The boss is a Season 2 boss with a shipped
-- ability timeline; a made-up raid note gives each healer their major cooldowns at the boss's raid damage, one of
-- yours too soon, so its red edge shows. Every cast's spell is the spec's nth major cooldown in the season's own list
-- (HealerView.Majors), so no spell ID is written here. Everything lives in the tour's copy of the saved data and in
-- the readers it stands in for while it runs (ctx:Hook): the roster and the group (AlertRoster:Players,
-- Groups:ReadRoster), who you are and your spec (HealerView.SelfKey, PlayerSpec, NoteShifts.Me), whether you may
-- change the raid note (Notes:CanEditRaid) and the raid lead's proposed changes (NoteProposals.list).
-- The steps (each puts the whole state of its step, so Back works the same as Next):
--   1 the Timeline popped out on the boss         5 your cast moved: the dashed outline and "2:51 to 3:05"
--   2 the title strip's toggle on Healer CDs      6 the moved-casts bar with Send to raid lead
--   3 your name, spec and rows, the red edge      7 the right-click menu on your name, a check box per spell
--   4 the hover shadow on your row, then the cast 8 as the raid lead: Proposed changes, the healer order kept

local Tour = CRT.TourDev
if not Tour then
    return
end
local UI = CRT.UI

local TEXT = CRT.Locale("Dev.TourHealers", {
    title = "Healer CDs",
    noBoss = "the Season 2 boss it shows isn't loaded.",
    noTimeline = "the Timeline isn't loaded.",
    s1 = "The Timeline, popped out",
    c1 = "Pop out the Timeline to see the boss's whole fight in a window of its own.",
    s2 = "Healer CDs",
    c2 = "Switch the toggle in the title strip to Healer CDs to see each healer's cooldowns under the boss's abilities.",
    s3 = "Your cooldown rows",
    c3 = "Your name and spec, then a row for each major cooldown. A red edge means a cast comes before that cooldown is ready.",
    s4 = "Place a cooldown",
    c4a = "Hover your row: the faint shadow shows where a click puts the cast.",
    c4b = "Click, and the cast is placed as one of your own reminders.",
    s5 = "Move your cast",
    c5 = "Drag your cast to a new time. It moves for you only; the dashed outline keeps the raid note's time.",
    s6 = "Send to raid lead",
    c6 = "Your moved casts gather in one bar. Send to raid lead proposes them; Reset mine puts them back.",
    s7 = "Pick your rows",
    c7 = "Right-click your name to choose which cooldowns get a row.",
    s8 = "The raid lead's side",
    c8 = "The raid lead sees your change under Proposed changes, with Accept, Decline and Show on Timeline. Their healer order goes out with the note.",
    hotWindow = "the Timeline window",
    hotToggle = "the Healer CDs toggle",
    hotRows = "your name and cooldown rows",
    hotShadow = "the hover shadow",
    hotPlaced = "the placed cast",
    hotMoved = "the moved cast and its label",
    hotBar = "the moved-casts bar",
    hotMenu = "your name's menu",
    hotProposals = "Proposed changes",
})

-- The boss: a Season 2 boss (CRT_Data/Seasons/Midnight-S2) whose shipped Heroic ability timeline has no phase lines,
-- so every time in the note is time into the fight.
local ENCOUNTER, GROUP, DIFFICULTY = 3379, "nh", "Heroic"
-- name, class, role, spec (a SpecializationID, Notes/SpecWords.lua, for the healers)
local ROSTER = {
    { "Mochabrew", "PALADIN", "HEALER", 65 },
    { "Latteleaf", "DRUID", "HEALER", 105 },
    { "Espressa", "PRIEST", "HEALER", 256 },
    { "Frappetide", "SHAMAN", "HEALER", 264 },
    { "Cortadragon", "EVOKER", "HEALER", 1468 },
    { "Arabica", "WARRIOR", "TANK" },
    { "Robusta", "DEATHKNIGHT", "TANK" },
    { "Ristretto", "ROGUE", "DAMAGER" },
    { "Lungo", "MAGE", "DAMAGER" },
    { "Doppio", "HUNTER", "DAMAGER" },
    { "Macchiato", "WARLOCK", "DAMAGER" },
    { "Affogato", "DEMONHUNTER", "DAMAGER" },
    { "Cappuccino", "MONK", "DAMAGER" },
    { "Americano", "WARRIOR", "DAMAGER" },
    { "Cuppa", "PRIEST", "DAMAGER" },
    { "Crema", "SHAMAN", "DAMAGER" },
    { "Barista", "DRUID", "DAMAGER" },
    { "Kettle", "PALADIN", "DAMAGER" },
    { "Percolator", "DEATHKNIGHT", "DAMAGER" },
    { "Siphon", "EVOKER", "DAMAGER" },
}
local YOU, LEAD = "Mochabrew", "Arabica"
-- every made-up player's realm, so Groups.Normalize adds none of yours to their keys
local REALM = "Tour"
-- The raid note: { healer, the spec's nth major cooldown, seconds }. Your first cooldown at 0:43 and 3:17 is too soon.
local CASTS = {
    { "Espressa", 1, 10 }, { "Mochabrew", 1, 43 }, { "Frappetide", 1, 43 }, { "Latteleaf", 1, 87 },
    { "Cortadragon", 1, 87 }, { "Latteleaf", 3, 153 }, { "Espressa", 2, 153 }, { "Frappetide", 2, 153 },
    { "Mochabrew", 2, 171 }, { "Mochabrew", 1, 197 }, { "Espressa", 1, 197 }, { "Frappetide", 1, 263 },
    { "Cortadragon", 2, 263 }, { "Latteleaf", 1, 307 }, { "Mochabrew", 2, 373 }, { "Frappetide", 2, 373 },
    { "Cortadragon", 1, 373 }, { "Latteleaf", 3, 417 }, { "Espressa", 2, 483 }, { "Cortadragon", 2, 483 },
}
local PLACE = { major = 3, t = 307 } -- step 4: your third major cooldown at 5:07
local MOVE = { major = 2, from = 171, to = 185 } -- step 5: your second, 2:51 to 3:05

local scene = { key = "healers", title = TEXT.title, encounterID = ENCOUNTER }
local persona -- who you are now: { name, key, spec, lead }
local you, lead

local function byName(name)
    for _, r in ipairs(ROSTER) do
        if r[1] == name then
            return r
        end
    end
end

-- The spellID of a healer's nth major cooldown in the season's list, or nil.
local function major(name, n)
    local r = byName(name)
    local e = r and CRT.TimelineHealerView.Majors(r[2], r[4])[n]
    return e and e.spellID or nil
end

local function copyList(list)
    local out = {}
    for i, e in ipairs(list) do
        local c = {}
        for k, v in pairs(e) do
            c[k] = v
        end
        out[i] = c
    end
    return out
end

function scene.Check()
    if not (CRT.Bosses and CRT.Bosses:Get(ENCOUNTER)) then
        return false, TEXT.noBoss
    end
    local T = CRT.Timeline
    if not (T and T.SetPageState and CRT.TimelineHealerView and CRT.NoteShifts and CRT.NoteProposals) then
        return false, TEXT.noTimeline
    end
    return true
end

-- The made-up data, in the tour's copy of the saved data (CRT.db now), and the readers stood in for.
local function buildData(db)
    local Groups, Bosses = CRT.Groups, CRT.Bosses
    local def = Bosses:Get(ENCOUNTER)
    -- the boss's season is the one shown (Start here's pick, in the copy)
    local current, shipped = Bosses:Current(), Bosses:Shipped()
    if not (current and current.key == def.season) then
        db.season = { active = def.season, pickedUnder = shipped and shipped.key or nil }
    end
    -- only the scene's own data for the boss: no pulls, notes, reminders, times or picks of yours
    db.notes.list, db.notes.history, db.notes.links, db.notes.personalShifts = {}, {}, {}, {}
    db.alerts.reminders[ENCOUNTER] = nil
    local tl = db.timeline
    tl.bosses, tl.references, tl.healerSlots, tl.healerRows, tl.healerSpellOrder = {}, {}, {}, {}, {}
    tl.popout, tl.popView = {}, "abilities" -- the pop-out at its default place and size
    db.groups.roles = {}
    db.specCache = type(db.specCache) == "table" and db.specCache or {}
    local live, players, order = {}, {}, {}
    for i, r in ipairs(ROSTER) do
        local key = Groups.Normalize(r[1] .. "-" .. REALM)
        live[#live + 1] = { key = key, subgroup = math.floor((i - 1) / 5) + 1, class = r[2], role = r[3] }
        players[#players + 1] = { key = key, name = r[1], class = r[2] }
        db.classCache[key:lower()], db.roleCache[key:lower()] = r[2], r[3]
        if r[4] then
            db.specCache[key:lower()] = r[4]
            order[#order + 1] = key:lower()
        end
    end
    table.sort(players, function(a, b)
        return a.name:lower() < b.name:lower()
    end)
    tl.healerOrder = { [ENCOUNTER] = order } -- you first: the raid lead's order, sent with the note
    you = { name = YOU, key = YOU .. "-" .. REALM, spec = byName(YOU)[4] }
    lead = { name = LEAD, key = LEAD .. "-" .. REALM, lead = true }
    scene.you = you
    -- the raid note
    local lines = { "EncounterID:" .. ENCOUNTER .. ";Difficulty:" .. DIFFICULTY .. ";Name:" .. def.name }
    for _, c in ipairs(CASTS) do
        local spell = major(c[1], c[2])
        if spell then
            lines[#lines + 1] = string.format("time:%d;ph:1;tag:%s;spellid:%d;", c[3], c[1], spell)
            if c[1] == YOU and c[2] == MOVE.major and c[3] == MOVE.from then
                scene.moveLine = #lines
            end
        end
    end
    local id = db.notes.nextId or 1
    db.notes.nextId = id + 1
    scene.noteText = table.concat(lines, "\n")
    db.notes.list[id] = { raw = scene.noteText, name = def.name, encounterID = ENCOUNTER, difficulty = DIFFICULTY,
        updated = date("%Y-%m-%d %H:%M"), updatedBy = LEAD, via = "CRT" }
    db.notes.active = id
    scene.noteID, scene.placeRow, scene.placeT = id, major(YOU, PLACE.major), PLACE.t
    scene.moveFrom, scene.moveTo, scene.moveSpell = MOVE.from, MOVE.to, major(YOU, MOVE.major)
    return live, players
end

function scene.Build(ctx, db)
    local live, players = buildData(db)
    local HV, Shifts = CRT.TimelineHealerView, CRT.NoteShifts
    persona = you
    ctx:Hook(CRT.AlertRoster, "Players", function()
        return copyList(players)
    end)
    ctx:Hook(CRT.Groups, "ReadRoster", function()
        return copyList(live)
    end)
    ctx:Hook(HV, "SelfKey", function()
        return persona.key:lower()
    end)
    ctx:Hook(HV, "PlayerSpec", function()
        return persona.spec
    end)
    ctx:Hook(Shifts, "Me", function()
        return Shifts.PlayerKey(persona.key)
    end)
    ctx:Hook(CRT.Notes, "CanEditRaid", function()
        return persona.lead == true
    end)
    ctx:Hook(CRT.NoteProposals, "list", {})
end

-- The view and its parts ------------------------------------------------------------------------------------------

local function parts()
    return CRT.Timeline:PopoutParts()
end

-- The lane (and its index) with that key on the pop-out's view.
local function lane(key)
    local v = parts().view
    for i, l in ipairs(v and v.lanes or {}) do
        if l.key == key then
            return l, i
        end
    end
end

local function yourKey(spellID)
    return "healers:" .. you.key:lower() .. (spellID and (":" .. spellID) or "")
end

-- The label frames of your name row and your spell rows.
local function yourLabels()
    local v, out = parts().view, {}
    local prefix = yourKey()
    for i, l in ipairs(v and v.lanes or {}) do
        if l.key == prefix or l.key:sub(1, #prefix + 1) == prefix .. ":" then
            out[#out + 1] = v.labels[i]
        end
    end
    return out
end

-- The flags drawn for marks that pass test.
local function flags(test)
    local v, out = parts().view, {}
    for _, f in ipairs(v and v.flags or {}) do
        if f:IsShown() and f.mark and test(f.mark) then
            out[#out + 1] = f
        end
    end
    return out
end

-- A step's whole state -----------------------------------------------------------------------------------------------

-- The proposed change the raid lead sees: your move of step 5, as Notes/Proposals.lua keeps one it heard.
local function proposal()
    local P, Shifts = CRT.NoteProposals, CRT.NoteShifts
    local raw = CRT.Notes:RawLines(scene.noteID)[scene.moveLine]
    local e = P.Decode(P.Encode({ encounterID = ENCOUNTER, difficulty = DIFFICULTY, hash = Shifts.Key(raw), occ = 1,
        spellID = scene.moveSpell, oldPh = 1, oldT = MOVE.from, newPh = 1, newT = MOVE.to }))
    e.sender, e.who, e.short = you.key, Shifts.PlayerKey(you.key), CRT.ShortName(you.key)
    return e
end

-- Puts the scene in a state: s = { view = "abilities" or "healers", home, placed, moved, lead, bottom }.
local function stage(ctx, s)
    local T, db = CRT.Timeline, CRT.db
    persona = you
    db.alerts.reminders[ENCOUNTER] = nil
    db.notes.personalShifts = {}
    ctx:Hook(CRT.NoteProposals, "list", {})
    if s.moved then
        CRT.NoteShifts:Set(scene.noteID, scene.moveLine, 1, MOVE.to, scene.moveSpell)
    end
    CRT.Alerts:Fire()
    CRT.Notes:Fire()
    if s.home then
        db.timeline.popout = {} -- step 1: the pop-out at its default place and size, wherever it was dragged
    end
    Tour.BuildPage("timeline") -- the main window stays hidden (Tour.lua)
    T:SetPageState({ boss = ENCOUNTER, group = GROUP, tab = "review", popped = true })
    T:SetPopView(s.view)
    local v = parts().view
    if s.placed then
        CRT.TimelineHealerView.DoubleClick(v, PLACE.t, lane(yourKey(scene.placeRow)))
    end
    if s.lead then
        persona = lead
        ctx:Hook(CRT.NoteProposals, "list", { proposal() })
    end
    T:Fire()
    v:ClearSelection()
    if v.vscroll and v.vscroll.SetVerticalScroll then
        v.vscroll:SetVerticalScroll(s.bottom and (v.vscroll:GetVerticalScrollRange() or 0) or 0)
    end
    return v
end

local function step(state)
    return function(ctx)
        stage(ctx, state)
    end
end

-- Step 4: the shadow a click would place, held on your row at its time whatever the mouse does.
local function shadow(ctx)
    local v = stage(ctx, { view = "healers" })
    local HV = CRT.TimelineHealerView
    local realShadow, realHover = HV.ShadowAt, HV.Hover
    ctx:StepHook(HV, "ShadowAt", function(view)
        if view == v then
            return lane(yourKey(scene.placeRow)), PLACE.t
        end
        return realShadow(view)
    end)
    ctx:StepHook(HV, "Hover", function(view, over)
        return realHover(view, over or view == v)
    end)
    HV.Hover(v, true)
end

-- Step 7: your name's menu, opened by your name rather than at the mouse.
local function menu(ctx)
    local v = stage(ctx, { view = "healers", placed = true, moved = true })
    local realMenu = rawget(UI, "ContextMenu")
    scene.menu = nil
    ctx:StepHook(UI, "ContextMenu", function(owner, fill, anchor)
        scene.menu = realMenu(owner, fill, anchor or { "TOPLEFT", owner, "TOPRIGHT", 4, 0 })
        return scene.menu
    end)
    local _, i = lane(yourKey())
    if i then
        v:LabelMenu(v.labels[i])
    end
end

-- Hotspots: a name for it and the regions it covers.
local function hot(name, regions)
    return function()
        return name, regions()
    end
end

local function one(get)
    return function()
        local r = get()
        return r and { r } or {}
    end
end

scene.steps = {
    { label = TEXT.s1, parts = { { caption = TEXT.c1, apply = step({ view = "abilities", home = true }),
        hotspot = hot(TEXT.hotWindow, one(function() return parts().window end)) } } },
    { label = TEXT.s2, parts = { { caption = TEXT.c2, apply = step({ view = "healers" }),
        hotspot = hot(TEXT.hotToggle, one(function() return parts().toggle and parts().toggle.buttons[2] end)) } } },
    { label = TEXT.s3, parts = { { caption = TEXT.c3, apply = step({ view = "healers" }),
        hotspot = hot(TEXT.hotRows, yourLabels) } } },
    { label = TEXT.s4, parts = {
        { caption = TEXT.c4a, apply = shadow,
            hotspot = hot(TEXT.hotShadow, one(function() return parts().view.hvShadow and parts().view.hvShadow.icon end)) },
        { caption = TEXT.c4b, apply = step({ view = "healers", placed = true }),
            hotspot = hot(TEXT.hotPlaced, function()
                return flags(function(m) return m.kind == "mine" and m.spellID == scene.placeRow end)
            end) },
    } },
    { label = TEXT.s5, parts = { { caption = TEXT.c5, apply = step({ view = "healers", placed = true, moved = true }),
        hotspot = hot(TEXT.hotMoved, function()
            local out = flags(function(m) return m.moved ~= nil end)
            local labels = parts().view.hvMoveLabels
            out[#out + 1] = labels and labels[1]
            return out
        end) } } },
    { label = TEXT.s6, parts = { { caption = TEXT.c6, apply = step({ view = "healers", placed = true, moved = true, bottom = true }),
        hotspot = hot(TEXT.hotBar, one(function() return parts().view.hvBar end)) } } },
    { label = TEXT.s7, parts = { { caption = TEXT.c7, apply = menu,
        hotspot = hot(TEXT.hotMenu, function()
            return { scene.menu or yourLabels()[1] }
        end) } } },
    { label = TEXT.s8, parts = { { caption = TEXT.c8, apply = step({ view = "healers", lead = true, bottom = true }),
        hotspot = hot(TEXT.hotProposals, function()
            local v = parts().view
            return { v.hvHead, v.hvProps and v.hvProps[1] }
        end) } } },
}

Tour:Register(scene)
