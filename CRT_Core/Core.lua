local ADDON, CRT = ...

_G.CRT = CRT
CRT.name = ADDON
-- The shipped textures' folder (CRT_Media/Media), for every file that loads one.
CRT.MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\CRT_Media\\Media\\"
CRT.version = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version")) or "dev"

-- Saved data by how long it lives. Never rename a store below: old saved data must still load.
-- Per season (declared, so the dev season purge, Dev/SeasonTools.lua, clears them for a finished season's bosses):
-- each module declares its tables kept per boss with Bosses:DeclareStore or DeclareField (CRT_Data/Bosses/Registry.lua).
--   timeline.bosses, rows, reviewRefs, orders, ignored, abilities, pullNumberBackup (Timeline/Data.lua)
--   timeline.healerSlots (Healer CDs' healer slots per boss, Timeline/HealerSlots.lua)
--   timeline.healerOrder (Healer CDs' healer order per boss, Timeline/HealerOrder.lua)
--   alerts.reminders, anyBackup (Alerts/Reminders.lua), alerts.phases (Alerts/Phases.lua), alerts.special (Alerts/Special.lua),
--   alerts.shieldPulls (Alerts/ShieldPulls.lua)
--   pace.own, shared, use, disabled (Pace/Data.lua); markers.disabled (Markers/Display.lua)
--   interrupts.own, shared, use (Interrupts/Data.lua)
--   dev.hiddenAbilities, mechHidden (Timeline/Data.lua), dev.markerDisplays (Dev/MarkerEditor.lua),
--   dev.bossRoute[seasonKey] (Dev/BossOrder.lua, kept by season)
-- A new table kept per boss is declared the same way, by the module that writes it.
-- Long term (never declared, so a purge never touches them; they outlast a season):
--   seasonStats (counters per boss, read by season; /crt dev seasons clearstats <key> clears one season's)
--   tattle.history, tattle.current, tattle.custom (Tattlebot's nights, with each night's season name and team stamp)
--   late.history (the Late Tracker's nights, team stamped), notes.list and notes.history (raid notes and their
--   earlier texts), CRTLootDB (Loot History, its own saved variable), timeline.references (your own ability timelines)
--   and timeline.droppedReferences (the extra copies of them folded away, kept so nothing is lost)
--   notes.personalShifts (your own Healer CDs times, by note id: they follow the notes and go with a deleted note)
--   timeline.healerRows (the spell rows you showed or hid per player on Healer CDs, Timeline/HealerRows.lua)
--   timeline.healerSpellOrder (the order of each healer's spell rows on Healer CDs, Timeline/HealerOrder.lua)
--   longTerm: the area for new long-term data. Anything new that should outlast a season goes under it, never
--   declared; the stores above stay where they are. In it so far:
--   longTerm.progression (Season Stats > Progression's plans by season and team, SeasonStats/Progression.lua)

local defaults = {
    window = { point = "CENTER", x = 0, y = 0, scale = 100 }, -- the main panel; scale is a percent, 50 to 200
    -- The General Settings page. font is "default" (the game's own) or a name from CRT.FONTS, outline is
    -- "", "OUTLINE" or "THICKOUTLINE", fontSize the body text size in points (set the first time from
    -- textSize, the percent used before 0.17.2). bgAlpha is the opacity of every window's background in percent (30 to
    -- 100, 100 solid; UI:ApplyOpacity in UI/Panel.lua). An old profile may still hold style, a window style choice that is no longer read. layers holds a
    -- frame strata for each kind of window moved off its default (UI.LAYERS in UI/Panel.lua).
    -- soundChannel is the game sound channel every sound the addon plays goes through (CRT:PlaySound).
    -- theme is the look picked from the title bar (UI:SetTheme in UI/Panel.lua, CRT.THEME_LIST in Themes.lua);
    -- modern is kept in step with it: off for "blizzard" (Classic), on for the others. Data from before themes
    -- has no theme: CRT:ResolveTheme gives it one from modern before these defaults are filled in.
    -- hideRealms leaves realm names out of the Late Tracker, on screen, in chat and in exports (every other name is
    -- drawn without its realm anyway, CRT.ShortName in Names.lua).
    -- tooltipMode is where the addon's tooltips open: "spot" next to what you hover, on tooltipSpot ("auto",
    -- each tooltip on its own side, or a key of UI.TOOLTIP_SPOTS), "game" the game's tooltip spot, "cursor"
    -- following the cursor (UI.TooltipOwner in UI/Tooltip.lua). They replaced tooltipAnchor, which is read
    -- once on load (below) and kept.
    ui = { font = "default", outline = "", textSize = 100, bgAlpha = 90, layers = {}, soundChannel = "Master", hideRealms = false, modern = false, theme = "blizzard", tooltipMode = "spot", tooltipSpot = "auto" },
    -- the page the main window opens on: Start here for a new profile (UI/StartPage.lua); a saved page is kept
    lastPage = "start",
    -- The season picked with Start here > Activate Season: active (its key) and pickedUnder (the shipped current
    -- season's key when it was picked; Bosses:Current drops the pick once another pack ships as current). Empty: the
    -- season marked current is used.
    season = {},
    -- The minimap button (UI/Minimap.lua): angle is its place around the minimap, in degrees.
    minimap = { hide = false, angle = 225 },
    -- The button in the game's Escape menu (UI/GameMenu.lua), shown unless hide is set.
    gameMenu = { hide = false },
    classCache = {},
    roleCache = {},
    -- The last spec seen per player, [name-realm in lower case] = SpecializationID (Groups.CacheSpec), for the
    -- Timeline's death icons. Shared by every profile, like the class cache.
    specCache = {},
    -- The macros the addon made in General Macros (Macros.lua): owned[setKey][name] = { body } for each one, so
    -- only those are ever edited or removed. Shared by every profile, like the game's macro list (Profiles.lua).
    -- Those it made in a character's macros are kept the same way in CRTDBChar.macros.owned.
    macros = { owned = {} },
    groups = {
        -- active is the id of the layout the raid runs with (Groups:Active), which the Late Tracker
        -- expects; selected is the layout being edited. A layout the leader or an assistant sent with a note
        -- (Groups/Share.lua) has from = their Name-Realm, one per sender (Groups:StoreFrom).
        presets = {},
        nextId = 1,
        keepChanges = true,
        source = "raid",
        working = {},
        -- roles set by hand on a slot's Set role (Groups.HandRole): [key in lower case] = "TANK", "HEALER" or "DAMAGER"
        roles = {},
        -- Sort by's method (Groups/Sort.lua: "roles", "melee", "spread" or "sides"), and whether Arrange groups posts
        -- who is new in each group to raid chat when it is done (Groups/Apply.lua)
        sortMethod = "roles",
        postChanges = false,
    },
    -- The consumables list ships in each season pack's GameIDs.lua. Players choose the order
    -- (categoryOrder is the icon order, itemOrder[category] is which item is used first) and
    -- may add their own items. An older "categories" key from version 0.2.0 may remain in
    -- saved data and is ignored.
    consumables = {
        enabled = true,
        notStarter = false, -- true hides your bar on a ready check you started yourself
        lowMinutes = 10,
        categoryOrder = {},
        itemOrder = {},
        extra = {}, -- the player's own additions, { { item, name }, ... } per category
        learned = {}, -- buffs worked out from use, itemId -> spellId
        -- position = { point, relativePoint, x, y } is added when the bar is moved. Without it the
        -- bar sits above the ready check dialog.
    },
    -- The Ready Check page: the raid report of everyone's consumables and raid buffs. output is
    -- "self", "raid" or "officer". food is "any" or "best". flaskWarn is minutes, 0 for off.
    readycheck = {
        tab = "window",
        auto = true,
        onPull = false,
        output = "self",
        raidsOnly = true,
        notLFR = true,
        include = { food = true, flask = true, rune = true, vantus = false, buffs = true },
        buffLock = true, -- grey out your Ready button until everyone has your class's raid buff
        fadeOnPull = true, -- fade out your bar and the ready check window when a pull timer starts
        earlyPull = true, -- report who entered combat first when it happens before a pull timer ends
        earlyPullOutput = "self", -- where that report goes: "self", "raid" or "officer"
        food = "any", -- before 0.13.2: "best" counted only the best food. Ignored now.
        flaskWarn = 5,
        lowFlask = true,
        -- The ready check window. columns[key] shows that column, order is their left-to-right order.
        -- position is added when it is moved.
        window = {
            enabled = true,
            leadOnly = true, -- only open it for the raid leader and assistants
            seconds = 30,
            scale = 100, -- percent
            groupBuffsOnly = true, -- raid buff columns only for buffs your group can give
            order = {}, -- column keys left to right, filled in when a column is moved
            sort = "group", -- players by "group", "role" or "name"
            nameAlign = "LEFT", -- the players' names in their column: "LEFT", "CENTER" or "RIGHT"
            classBars = true, -- a class colored bar behind each player's row
            locked = false, -- true: moved only in Previews; false: dragged anywhere while it is open
            holdOnHover = true, -- past its seconds, it stays open while the mouse is over it
            opacity = 90, -- its background, percent: 100 is solid, 0 leaves only the text, icons and bars
            border = true, -- the 1 px edge around it
            columns = {
                food = true, flask = true, rune = true, vantus = false,
                intellect = true, stamina = true, attack = true, versatility = true, mastery = true, movement = true,
                durability = true,
                weapon = true, -- weapon oil or stone, for players running the addon (0.13.2)
            },
        },
        -- Ready check reminders: the raid note's ready check lines (Notes/Parse.lua's ReadyLine, "tag:..;assign:..;").
        -- point is added when it is moved.
        jobs = {
            call = true, -- show your ready check reminders in the middle of the screen on a ready check
            seconds = 8, -- how long they stay
            size = 1, -- their scale
            -- point: their saved place, nil until moved
            leader = false, -- the leader's Ready check reminders tab; off by default
        },
    },
    -- The debuff panel, shown in and out of combat while it is on. Every player has their own copy of
    -- these in their own saved variables, so nothing here is shared between players. position is
    -- added when it is moved. A new default reaches new players only: a saved value is never changed.
    debuffs = {
        enabled = true,
        size = 44, -- icon size in pixels
        maxCount = 4, -- how many to show at once
        dispelIcon = false, -- show the dispel type icon on each debuff
        dispelIconScale = 0.35, -- that icon's size, as a fraction of the debuff icon (0.2 to 1)
        maxDuration = 300, -- leave out debuffs longer than this many seconds; 0 shows every length
        privateSlots = false, -- also the game's boss debuff slots, as a second row (a fallback)
        -- The look: a dark frame, a big yellow countdown on the icon and outlined stacks (fonts,
        -- colors and sizes in CRT_Modules/Debuffs/Panel.lua's LOOK table).
        swipe = true, -- the muted dark swipe that grows over the icon as the debuff runs out
        swipeEdge = false, -- the bright line on the swipe's edge; off by default since 20261020-debuffs-swipe (a saved true stays)
        -- The timer: center (big, on the icon), below, above, left or right (smaller, beside it),
        -- numbers (the game's countdown numbers on the swipe instead) or hidden. A countdownNumbers
        -- key saved before 0.13.1 may remain and is ignored.
        timerPosition = "center",
        timerX = 0, -- nudges the timer text, in pixels
        timerY = 0,
        borderScale = 2, -- the frame is the icon plus 5 x this many pixels (half on each side), 0 to 6
        spacing = 4, -- pixels between two icons' borders, 0 to 20; the border's own width is added to it
        grow = "right", -- the row grows "right" (left to right) or "left" (right to left, from the panel's right end)
        dispelBorder = false, -- unused since the frame always takes the dispel color (20261020-debuffs-look); kept, as saved data only grows
        dispelGlow = false, -- a soft glow in the dispel color around a dispellable debuff's frame
        tooltips = false, -- the game's tooltip on hovering a debuff; off keeps the panel click-through
        -- Where those tooltips open (the "debuffs" area, UI/Tooltip.lua): "general" follows General Settings
        tooltipMode = "general",
        tooltipSpot = "auto",
        ignored = {}, -- your own debuffs to leave out, { [spellID] = true }, beside the built-in Debuffs.EXCLUDED_SPELLS
    },
    -- Raid notes. list[id] holds each imported or received note. window and alert hold the
    -- note window and personal alert settings, with position added when they are moved.
    notes = {
        list = {},
        nextId = 1,
        history = {}, -- each note's last 5 earlier texts, by note id (Notes/Data.lua); never shared or exported
        -- which timer lines follow which assignment line in the note editor, by note id ("personal" for the
        -- personal note), and whether its Link banner was put off (Notes/Links.lua); never shared or exported
        links = {},
        showOutsideRaid = false, -- true also shows the three note windows outside a raid instance
        trustedOnly = true, -- only accept shared notes from the raid leader or assistants
        -- Healer CDs (Notes/Shifts.lua, Notes/Proposals.lua): your own times for your raid note cooldowns, by
        -- note and line, kept on this computer; and whether healers' proposed changes are accepted at once
        personalShifts = {},
        autoAcceptCooldowns = false,
        shareTarget = "crt", -- Share's Send to: "crt", a note target's key (Integrations/), or "all"
        pushRoster = true, -- every note share (Share to raid, Push note) also sends the active Raid Groups layout (Groups/Share.lua)
        -- keepEmpty keeps a window up, blank at its own transparency, while it has nothing to show, so a
        -- note being cleared or shared doesn't make it vanish (Notes/Window.lua).
        window = { -- the timers
            shown = true,
            locked = true,
            keepEmpty = true,
            hidePassed = true,
            onlyMe = false, -- show only your lines: your name, role, raid group, everyone, or no tag
            fontSize = 14,
            alpha = 100, -- percent
            bgAlpha = 50, -- percent
            width = 420,
            height = 300,
            font = "Friz Quadrata",
            align = "LEFT", -- the lines' text and the title: "LEFT", "CENTER" or "RIGHT" (Notes/Window.lua)
        },
        assignments = { -- the note's text that is not a timer
            shown = true,
            locked = true,
            keepEmpty = true,
            fontSize = 14,
            alpha = 100,
            bgAlpha = 50,
            width = 360,
            height = 240,
            font = "Friz Quadrata",
            align = "LEFT", -- the lines' text and the title: "LEFT", "CENTER" or "RIGHT" (Notes/Window.lua)
        },
        personal = { -- your own personal note
            shown = true,
            locked = true,
            keepEmpty = true,
            fontSize = 14,
            alpha = 100,
            bgAlpha = 50,
            width = 300,
            height = 180,
            font = "Friz Quadrata",
            align = "LEFT", -- the lines' text and the title: "LEFT", "CENTER" or "RIGHT" (Notes/Window.lua)
        },
        personalText = "",
        editor = {}, -- the pop-out note editor's place and size once moved (Notes/EditorWindow.lua, UI.Window)
        -- The note callout (Notes/Alert.lua; "Note callout/assignments" on screen), set on Raid Notes > Alert
        -- Settings > Configuration. tts is also the switch for all speech (Alerts/Speech.lua).
        alert = {
            enabled = true,
            seconds = 10, -- show your note lines this many seconds early
            tts = true,
            ttsSeconds = 3, -- read it out at this many seconds left
            ttsVolume = 100,
            ttsRate = 0, -- -10 to 10, the game's speech rate
            iconPosition = "left", -- the spell icon: left, right, above or below the text
            font = "default", -- a CRT:FontList name, or "default": the addon's own font
            fontSize = 20,
            outline = "", -- "", "OUTLINE" or "THICKOUTLINE"
            align = "CENTER", -- the two lines: LEFT, CENTER or RIGHT
        },
    },
    -- Quality of Life options. lowHealth is the experimental low-health alert: threshold is the health
    -- percent at or under which the banner shows. position is added when the banner is moved.
    qol = {
        -- sound turns on the game's own low-health pulse (QoL/LowHealthSound.lua), soundVolume is its
        -- volume, and caaSaved holds the game settings it changed, to put back when it is turned off.
        -- soundChoice is "pulse" (the game's own) or a key of LowHealthSound.CHOICES, soundChannel is
        -- "game" (the game's own output) or a sound channel from CRT.SOUND_CHANNELS.
        -- soundOnce plays the sound one time, in full, each time your health drops under the threshold
        -- (off: it repeats). customSounds lists file names in the addon's Sounds folder that the player
        -- added. A soundLength key from a 0.14.0 test build may remain and is ignored.
        lowHealth = { enabled = false, threshold = 35, sound = false, soundVolume = 100, soundChoice = "pulse", soundChannel = "game", soundOnce = true, customSounds = {} },
        -- The break timer (QoL/BreakTimer.lua): endsAt (a time() value), total seconds and who started it
        -- while a break runs; position once the window is moved.
        breakTimer = {
            formats = {}, -- Also send to: format key -> false when unticked (Integrations/Breaks.lua)
            bridge = false, -- the raid leader's CRT passes a break on in the formats it didn't come in
        },
        -- The battle res icon (QoL/BattleRes.lua): show is "boss" (in boss fights), "combat" (in any combat) or "raid"
        -- (always: the key is kept from when it meant always in a raid), anywhere; groupOnly hides it while solo; timer
        -- shows the time to the next charge; size is a percent, 50 to 200. position once it is moved.
        battleRes = { enabled = false, show = "boss", groupOnly = false, timer = true, size = 100 },
        -- Automatic combat logging (QoL/CombatLog.lua): enabled is the master tick (off: raiders opt in); raid and
        -- dungeon hold the ticks per difficulty (dungeon.normal covers Heroic and Normal dungeons); stopOnLeave stops
        -- a log CRT started when you leave; announce says in chat when logging starts or stops.
        combatLog = { enabled = false, raid = { lfr = true, normal = true, heroic = true, mythic = true }, dungeon = { keys = true, mythic = false, normal = false }, stopOnLeave = true, announce = true },
        -- The marker bar (Markers/Bar.lua): rows is "both", "target" or "world"; show is "lead" (in a group as the
        -- leader or an assistant), "group" or "always"; layout is "rows" or "columns" (one column each); size is a
        -- percent, 50 to 200; labels was the joint title and row names tick, read once by CRT.SplitMarkerBarLabels.
        -- position once it is moved. Off until the player turns it on (Alex, 2026-12-18), new and existing profiles
        -- alike. The look (job 20261219-marker-bar-layout; the defaults are the look from before): title on or off;
        -- rowNames "full", "short" (T and W) or "none"; iconSize in pixels, 16 to 40; spacing between buttons, 0 to 10;
        -- clear shows the two clear buttons; background its opacity in percent; border; iconFrames, a square behind
        -- each icon; fade, faded until the mouse is over it; dimUnplaced dims a world marker that isn't on the ground.
        markerBar = { enabled = false, rows = "both", show = "lead", layout = "rows", size = 100, labels = true, locked = false, title = true, rowNames = "full", iconSize = 24, spacing = 2, clear = true, background = 75, border = true, iconFrames = false, fade = false, dimUnplaced = true },
    },
    -- Loot History's settings (the records are in CRTLootDB, Loot/Store.lua): minQuality (3 rare, 4 epic,
    -- 5 legendary), dungeons (record dungeon bosses too), keepMonths (0 keeps everything), rcEnrich
    -- (match RCLootCouncil's awards, read only).
    loot = {
        minQuality = 4,
        dungeons = false,
        keepMonths = 12,
        rcEnrich = true,
        -- Tooltip position on the Loot History page (UI/Tooltip.lua): "general" (General Settings'), "spot",
        -- "game" or "cursor", and its own spot; personal. They replaced tooltipPosition, read once (below).
        tooltipMode = "general",
        tooltipSpot = "auto",
    },
    -- Loot Master (LootMaster/): window and popup, where the looter window and the raider popup were
    -- last placed (UI.Window keeps point, x, y, and the window's width and height); responseSeconds,
    -- how long raiders have to answer; score, the Raider Score weights (LootMaster/Score.lua);
    -- awardMessage (%i item, %p player, %r roll type or response, %v roll), awardChannel (RAID,
    -- RAID_WARNING, PARTY, GUILD, OFFICER, CHANNEL:<name>, SELF or NONE) and noRoll (what %v says
    -- without a roll). The response buttons are saved in lootmaster.responses only once edited, so they
    -- are not a default here (copyDefaults would refill a deleted button).
    lootmaster = {
        window = {},
        popup = {},
        answers = {}, -- the raider window's place and size
        bossLoot = {}, -- the leader's Boss loot window's place and size
        lootingPrompt = {}, -- the place of the leader's "Use CRT Looting in this instance?" (its on state is per character, CRTDBChar.lootmaster.looting)
        -- the My wishlist window's place and size, the boss picked (boss: an encounter ID or "all") and Only my class
        -- (classOnly); the wishlist itself is per character, CRTDBChar.lootmaster.wishlist (LootMaster/Wishlist.lua)
        wishlistWindow = {},
        -- raiders' wishlists an officer or assist heard, saved (LootMaster/WishlistSaved.lua): [Name-Realm] =
        -- { items = { [itemID] = rank }, at, got, class }; wishlistsAsked, when you last asked the guild for them (time());
        -- wishlistsTab, the Wishlists tab's view, team filter, layout (a Raid Groups preset id; unset: the one in use,
        -- else the first), boss and sort (LootMaster/WishlistTab.lua)
        wishlists = {},
        wishlistsAsked = 0,
        wishlistsTab = {},
        responseSeconds = 60,
        score = { show = true, late = 5, per10 = 1, noShow = 15, recover = 5, weeks = 8 },
        tieOrder = "wish", -- how equal answers are ordered: "wish", "score", "wishonly" or "scoreonly" (LM.TIE_ORDERS)
        awardMessage = "%i awarded to %p for %r with a %v roll.",
        awardChannel = "RAID",
        noRoll = "-",
        -- Tooltip position for every Loot Master tooltip: "general" (General Settings'), "spot", "game" or
        -- "cursor" (UI/Tooltip.lua), and its own spot; itemTooltip, the item tabs': "area" (the same), a side
        -- of the window or "game" (LM.TOOLTIP_ANCHORS). All personal, not synced. itemTooltip replaced
        -- tooltipAnchor, and tooltipMode tooltipPosition; each old field is read once on load (below) and kept.
        tooltipMode = "general",
        tooltipSpot = "auto",
        itemTooltip = "area",
        showAllItems = false, -- this raider sees every item anyway
        enableInParty = false, -- CRT Looting also in a party group, not only a raid (LootMaster/Looting.lua)
        authority = { leader = true, names = {} }, -- who may run loot (the raid leader's list is the one raiders trust)
        sort = {}, -- the looter list's and Raider Score's chosen column and direction
        -- the loot filter: which items open a session (LootMaster/Filter.lua): where it dropped, the lowest
        -- quality (4 Epic) and item level (0 any), and the kinds of items
        filter = {
            boss = true, trash = false, quality = 4, ilvl = 0,
            kinds = { bop = true, tier = true, boe = false, wue = false, toy = false, mount = false, cosmetic = false, other = false },
        },
    },
    -- Gear Checker (GearChecker/): filter, the chip picked on the page (all, issues, gems, enchants,
    -- check:<key>, below); belowTrack, the upgrade track the Below chip lists items under (a key of the
    -- season's Tracks.lua; one the season doesn't have falls back to the season's default); popout, the
    -- pop-out window's place and size once moved (UI.Window keeps point, x, y, width, height); extra, the
    -- Extra filters window's ticks (each adds its chip, extra:<key>) and Item level below's level (0 is off);
    -- quality is Low rank enchants' tick (its old name, kept so saved ticks still load).
    gearChecker = {
        filter = "all",
        belowTrack = "hero",
        popout = {},
        extra = { upgrade = false, ilvl = false, quality = false, empty = false, minIlvl = 0 },
    },
    -- The sound engine (Sound/Engine.lua): custom, your own sound file names typed on Quality of Life >
    -- Sounds (the companion addon CowfeeRaidTools_Media lists more in its Sounds.lua); voice, the voice
    -- that speaks (Sound/Voices.lua): "xavier", "lola" or "tts" for the game's text to speech only.
    sound = {
        custom = {},
        voice = "xavier",
    },
    -- The late tracker. days[wday] is true for raid days (1 is Sunday, as date() counts them), and
    -- hour and minute are the start on this computer's clock. Who is expected is the active Raid
    -- Groups layout (Groups:Active); layoutId, its old pick, is read once to set that. current is the
    -- running night, history the finished ones.
    late = {
        days = {},
        hour = 20,
        minute = 0,
        grace = 0, -- minutes after the start before someone counts as late
        onlyTeam = true, -- Only record team raids: the schedule's start waits for a team raid (Team.lua); nights are stamped team
        history = {},
        nextId = 1,
        lastAuto = "", -- the day the schedule last started (or skipped) a night
    },
    -- Tattlebot. After each boss pull it reads the game's damage meter for the spells in
    -- Tattlebot/Database.lua. current is tonight, { id, startedAt, lastAt, pulls }, and each pull has
    -- players[key] = { class, spells = { [spellID] = damage } }. history holds the finished nights.
    -- output is "self", "raid" or "officer". maxPlayers is no longer used: chat posts list every
    -- player, on more lines when needed. Each pull keeps every spell's damage (pull.all), and the
    -- reports pick out the tracked ones.
    -- onlyTeam: Only record team raids (Team.lua); each night and pull is stamped team, and data from before counts
    -- as team raids.
    tattle = {
        enabled = true,
        raidsOnly = true,
        onlyTeam = true,
        avoidable = false, -- also count what the game's meter marks as avoidable damage
        autoPost = false, -- post each pull's report when it is read (to chat only for the raid leader)
        output = "self",
        maxPlayers = 10,
        custom = {}, -- the player's own tracked spells, [spellID] = mechanic name ("" for the spell's name)
        -- the season name you typed for new nights (the History filter's seasons); "" follows the current season pack's
        -- name (Tattle:SeasonName). Profiles from before hold the old default, Tattle.DEFAULT_SEASON, which follows it too.
        season = "",
        history = {},
        nextId = 1,
    },
    -- Timeline. Boss pulls recorded for the Timeline page (Timeline/Data.lua). bosses[encounterID] =
    -- { name, pulls = { newest last }, counts = { nh = N, mythic = N }, teamCounts = { [team key] = { nh, mythic } } },
    -- and each pull has the boss casts and the deaths in seconds from the pull start, its id (the store's key, unique
    -- across bosses), its team (team, teamName) and recordedBy ("Name-Realm"), and its number (its count on its boss,
    -- difficulty group and team from 1, shown as "Pull N"; counts holds every pull per group, teamCounts the last
    -- number given per team). rows[encounterID] holds the player's hidden and added spell rows.
    timeline = {
        record = true,
        minPull = 15, -- seconds; shorter pulls are not kept
        keep = 10, -- pulls kept per boss, difficulty and team: the one place the number is written (Timeline.KEEP reads it)
        bosses = {},
        rows = {}, -- [encounterID] = { hidden = { [spellID] = true }, custom = { spellID, ... } }
        span = 300, -- seconds visible
        grid = "auto", -- seconds between axis labels, or "auto" by the zoom (View.Ticks)
        iconSize = 22,
        -- the Personal notes row's flags and height (Timeline/View.lua's View.PersonalNoteSize); 0 follows iconSize until
        -- the Personal note size slider is moved
        personalNoteSize = 0,
        deathRows = "combined", -- or "player"
        roles = { TANK = true, HEALER = true, DAMAGER = true },
        firstDeaths = 0, -- show only the first N deaths, 0 for all
        overlay = 3, -- how many pulls the death overlay covers
        overlayOn = false, -- draw the deaths of recent pulls over the shown one
        hideEmpty = false, -- hide rows that have no casts in the shown pull
        -- Tooltip position for every Timeline tooltip, docked or popped out: "general" (General Settings'),
        -- "spot", "game" or "cursor" (UI/Tooltip.lua), and its own spot; personal.
        tooltipMode = "general",
        tooltipSpot = "auto",
        -- The pop-out window (Timeline/Page.lua): its size and position once it is moved or sized, and userSized
        -- (true once the player sized it with the grip, false once Page.lua sized it). No default for userSized:
        -- left out, Page.lua works it out from a size saved before it existed. Each view keeps its own size in
        -- popout.abilities and popout.healers ({ width, height, userSized }); no default for them either: Page.lua
        -- makes both the first time, from the older single size. Abilities opens at 1200 x 600, Healer CDs at
        -- 1600 x 900 within the screen and taller for every healer row, until the player sizes that view.
        popout = {},
        -- the pop-out's view (its title strip's toggle): "abilities" (the ability timeline) or "healers" (Healer CDs)
        popView = "abilities",
        references = {}, -- the player's own reference timelines, { id, text, saved } (saved: time() of the last change, optional; Timeline/Reference.lua)
        -- your ability timelines' old texts, never read again: the extra copies folded away when references became
        -- one per boss and difficulty group, and the text a save wrote over (Reference:Add). { id, text, saved,
        -- dropped } (dropped: time() it was set aside), the newest 200 kept (Timeline/Reference.lua, keepDropped)
        droppedReferences = {},
        nextRef = 1,
        nextId = 1,
        -- the ability timeline In use per boss and difficulty, picked on the Advanced tab:
        -- [encounterID] = { nh = key, mythic = key } (Timeline:ChosenReference; none: the group's first, yours first)
        reviewRefs = {},
        -- Healer CDs' rows you picked per player: [player key in lower case][spellID] = true (shown) or false
        -- (hidden); a spell not there is as by default (Timeline/HealerRows.lua). Long term, never shared.
        healerRows = {},
        -- Healer CDs' healer slots per boss, every difficulty: [encounterID] = { { spec = SpecializationID, n = number,
        -- player = "Name-Realm" or nil } } (Timeline/HealerSlots.lua). Per season, declared for the purge.
        healerSlots = {},
        -- Healer CDs' healer order per boss: [encounterID] = { healer key, ... } (Timeline/HealerOrder.lua). Per season,
        -- declared for the purge. A pushed note from the raid leader or an assistant replaces it (HealerOrderShare.lua).
        healerOrder = {},
        -- Healer CDs' spell row order per healer, on every boss: [player key in lower case, or "spec:<SpecializationID>"
        -- for an open slot] = { spellID, ... } (Timeline/HealerOrder.lua). Long term.
        healerSpellOrder = {},
        -- Import reminders (Timeline/ImportWindow.lua): the window's place, and its Replace what I imported before tick
        importWindow = {},
        importReplace = true,
    },
    -- Team raids (Team.lua, TeamList.lua): list is your own team names, in the order added (Team and Pug are built
    -- in, never saved here); popup is the place of the new raid group popup (TeamPopup.lua). Tonight's team and the
    -- group's lock are per character, in CRTDBChar.team. threshold, the share of the raid that once had to run CRT,
    -- is no longer read and stays only so old saved data keeps its shape. keepApart is the look-alike teams you
    -- chose to keep apart (UI/TeamLookAlike.lua): ["winner|loser"] = true, both names in lower case.
    team = { threshold = 0.75, list = {}, popup = {}, keepApart = {} },
    -- The Addon check (CRT_Core/AddonCheck.lua): announceTo is where Announce posts ("self", "raid", "warning" or "officer").
    addonCheck = { announceTo = "raid" },
    -- Season Stats (SeasonStats/Data.lua): the raid's own counters per boss and difficulty group, counted from each
    -- pull the Timeline saves. bosses[encounterID] = { name, nh = counters, mythic = counters }; filled is true once
    -- they were filled from the Timeline's saved pulls. Data only: never in Export settings only. boss[group] counts team
    -- raids and boss.all[group] every raid; scoped is true once the counters from before were copied into all (they
    -- count as both), and show is the page's Show, "team" or "all". progressWindow keeps the Progression pop-out's place
    -- and size (SeasonStats/ProgressionWindow.lua; UI.Window keeps point, x, y, width, height). recapLeaveOff and
    -- recapShowPlan are the Progression > Recap switches, Leave out off nights and Show the plan
    -- (SeasonStats/ProgressionRecap.lua). againstPlan is Progression's Against plan: "plan" (Whole plan, the default: each kill
    -- against the night the plan had it; Prog.AgainstMode) or "boss" (Per boss, each boss against its own planned
    -- nights). againstMigrated: CRT.WholePlanOnce has run.
    -- colourByPlan is the Chart's Colour by plan switch (Prog.ColourByPlan): the actual bars good ahead of the plan, bad
    -- behind it, accent on it, by the Against plan result; off by default.
    -- yourSeasonTeam is Your season's own Team pick ("all", "team" for Before teams,
    -- or a team's name; SeasonStats/RecapPage.lua), All until that tab's dropdown changes it.
    seasonStats = {
        filled = false,
        scoped = false,
        show = "team",
        bosses = {},
        progressWindow = {},
        recapLeaveOff = true,
        recapShowPlan = true,
        againstPlan = "plan",
        againstMigrated = 1,
        colourByPlan = false,
        yourSeasonTeam = "all",
    },
    -- Long-term data that outlasts a season (the list at the top of this file): never declared, so the season purge
    -- keeps it. Data only, never in Export settings only.
    -- progression: Season Stats > Progression's plans (SeasonStats/Progression.lua): own[seasonKey][team] your own plan,
    -- shared[seasonKey][team] = { plan, from, at } the last one the raid leader or an assist sent, use[seasonKey][team]
    -- "own" to look at yours though the team's exists. A plan: { weeks, perWeek, days, groups = { [nh or mythic] =
    -- { startWeek, startNight (the raid night of that week; missing = 1), bosses = { [encounterID] = { low, high,
    -- nights } }, kills = { [encounterID] = { at, pulls,
    -- nights } }, order } }, off = { { from, to, extra, label } } (the team's off and extra nights, may be missing),
    -- sent }; one saved before the groups (start, bosses) reads as the Mythic plan from week 1. team is
    -- Season Stats' Team filter key.
    longTerm = {
        progression = { own = {}, shared = {}, use = {} },
    },
    -- Alerts. Reminders, phase events and bar settings for the alerts engine (Alerts/Engine.lua).
    -- reminders are the player's own timed reminders, phases the phase events they set up, overrides
    -- their changes to shared packs, and nextId numbers them. The bars window position is added when moved.
    -- areas are the icon, text, circle and timeline areas' settings (Alerts/Areas.lua); position is added when moved.
    -- Marker displays (Markers/Display.lua): disabled[encounterID] is true for a boss whose display
    -- you turned off on the Reminders tab; position is added when the window is moved.
    markers = { disabled = {} },
    -- Pace (Pace/): own[encounterID] is your own plan, used in place of the shipped one;
    -- disabled[encounterID] turns a boss's pace window off; shown turns the window off everywhere;
    -- shared[encounterID] is the raid's plan, shared by the raid leader or an assistant (Pace/Comm.lua),
    -- and use[encounterID] = "own" uses your own plan in place of it.
    pace = { disabled = {}, own = {}, shared = {}, use = {}, shown = true },
    -- Interrupts (Interrupts/): enabled is the module's one switch, off until the player ticks Enable Interrupts on
    -- Start here > What's on; off, the page, its events, received kick lists and its Addon check column are all off.
    -- kicks[encounterID][difficultyID] holds the kick lists by group key: your own, the raid's and which is in use
    -- (Interrupts/Data.lua); own, shared and use[encounterID] are the lists from before group keys, read into kicks
    -- once and kept. setups[encounterID][difficultyID] are your own kick setups (Edit setup, Interrupts/SetupEditor.lua). accept takes lists from the leader and assistants;
    -- whoWindow keeps the Who has it pop-out's place and size (Interrupts/WhoWindow.lua). playersFrom is the Players
    -- panel's Players from (Interrupts/PagePalette.lua): "group" (Notes/EditModel.lua's Model.SOURCE_GROUP, the current
    -- group) or a Raid Groups layout's id.
    -- test is Test on trash, set off at every login. plates are the numbers above the nameplates (box and number
    -- sizes, height above the plate, your pair's colours and the others'), reminder the countdown before your kick.
    -- The reminder's place is per character, in CRTDBChar.interrupts.reminder.
    interrupts = { enabled = false, own = {}, shared = {}, use = {}, kicks = {}, setups = {}, whoWindow = {}, playersFrom = "group", accept = true, test = false,
        plates = { on = true, all = true, size = 50, font = 24, offset = 20,
            mineBox = { 0, 1, 0, 1 }, mineText = { 1, 0, 0, 1 }, box = { 1, 0, 0, 1 }, text = { 1, 1, 1, 1 } }, -- saved, the player's to change: not a theme colour
        reminder = { on = true, sound = "none", size = 48, align = "CENTER" } }, -- align: the line under the icon, "LEFT", "CENTER" or "RIGHT"
    -- Requests (Requests/): enabled is the module's one switch, off until the player ticks Enable Requests on Start
    -- here > What's on; off, the page is hidden and asking is refused. Answering an ask never needs it.
    requests = { enabled = false },
    -- Assignment highlights (Highlights/; settings on Raid Notes > Notes settings and Start here > What's on): enabled
    -- is the one switch, on from a fresh install. name and group mark the raid note lines that name you or your raid
    -- group; glow makes a line glow when a new version of the note changes your part (Added, Removed, Moved). windows
    -- says which note windows show them: the assignments window by default; the timers and personal note windows only
    -- once ticked (Alex, 2026-11-11). migrated: CRT.SwitchOnHighlightsOnce has run (a fresh profile never needs it).
    highlights = { enabled = true, name = true, group = true, glow = true, windows = { assignments = true, timers = false, personal = false }, migrated = 1 },
    alerts = {
        bars = { shown = true, noteLines = true, cap = 5, ahead = 20, width = 240, height = 20, spacing = 4, border = "none", font = "Friz Quadrata", fontSize = 13,
            barColor = { 0.44, 0.31, 0.22, 1 }, bgColor = { 0, 0, 0, 0.6 }, textColor = { 0.95, 0.90, 0.84, 1 }, showType = true, align = "LEFT" }, -- saved, the player's to change: not a theme colour
        areas = {
            icons = { shown = true, cap = 5, size = 44, font = "Friz Quadrata", fontSize = 20, outline = "OUTLINE", grow = "down", showText = true, fade = true },
            texts = { shown = true, cap = 3, font = "Friz Quadrata", fontSize = 36, outline = "THICKOUTLINE", grow = "down", align = "CENTER" },
            circles = { shown = true, cap = 3, size = 64, thickness = "medium", ringColor = { 1, 1, 1, 0.9 }, font = "Friz Quadrata", fontSize = 16, grow = "right" },
            -- the timeline (Alerts/TimelineArea.lua): ticks is a list of seconds as text ("3,5"), so an empty list
            -- stays empty; lineColor is added only when picked (the theme's accent until then). gameMode
            -- ("standalone", "add" or "replace") and gameAlsoHere are the game's boss timeline (Alerts/GameTimeline.lua)
            timeline = { shown = true, cap = 5, direction = "down", side = "right", length = 300, seconds = 10, size = 32, thickness = 2,
                showNames = true, showCountdown = true, tenths = 0, badges = true, ticks = "5", nowEffect = "flash", nowText = "NOW!",
                nowTime = 1, stack = true, font = "Friz Quadrata", fontSize = 14,
                gameMode = "standalone", gameAlsoHere = false },
        },
        -- Where the player's own note lines without show: also display (the note callout, Bar and speech
        -- keep their own switches); off until chosen.
        noteLines = { text = false, icon = false, circle = false, timeline = false },
        -- Use custom colours (Raid Notes > Alerts): off, every alert is in its ability type's colour and your own
        -- colours (the areas', your reminders') stay saved but unused. A raid note's colour always shows.
        customColors = false,
        speechNotice = false, -- the one-time "your note lines are now read out" line has been shown
        reminders = {},
        phases = {},
        overrides = {},
        nextId = 1,
        -- Saved alerts (Alerts/Saved.lua): one alert's setup without its time, numbered by nextSavedId.
        saved = {},
        nextSavedId = 1,
        -- The Timeline's Cooldowns row (Alerts/Cooldowns.lua): which cooldowns it lists.
        cooldownFilter = "mine",
        -- Special alerts (Alerts/Special.lua): your choices per boss and alert, special[encounterID][key] =
        -- { on, show, speak, markers }. specialView ("mechanics" or "special") and specialViewPicked were Mech
        -- Alerts' last pick; kept for older saves, no longer read: the tab opens on Special every time.
        special = {},
        -- Instantly release after wipe (Alerts/InstantRelease.lua, the tick on Mech Alerts > Special), per boss:
        -- instantReleaseBosses[encounterID] = true for each boss the player ticked, the same on every difficulty; off
        -- for every boss until ticked, as it acts on their character. A raid wipe only, never a kill. (A boolean
        -- instantRelease from a test build is left unread.)
        instantReleaseBosses = {},
        -- Debuff lists (Alerts/DebuffList.lua), the special alerts of kind debuffList: your looks per boss and entry,
        -- debuffLists[encounterID][key] = { groups = { [side] = { 1, 3 } }, colors = { [side] = { on, off } }, showAll,
        -- sortByRole, barHeight, barWidth, position }, each kept only while it differs from the boss file's; what a
        -- pull or /crt dev aura last saw of each debuff, debuffTiers[encounterID][spellID] = { tier, at, seen } (tier
        -- readable, secret, private or unreadable; seen once someone had it), for the Looks tab; and the pull being
        -- followed, debuffPull = { encounterID, difficultyID }, so a /reload mid-pull picks it up again.
        debuffLists = {},
        debuffTiers = {},
        debuffPull = {},
        -- Last pull's shields (Alerts/ShieldPulls.lua): shieldPulls[encounterID] = { at, units = { boss2 = seconds } },
        -- the time each boss unit's shield first went up on the boss's last pull; never its amount.
        shieldPulls = {},
        specialView = "mechanics",
        specialViewPicked = false,
    },
    -- The settings as they were before the last settings-only import (Profiles:ApplySettings in Profiles.lua):
    -- { from, saved, values = { [path] = value }, unset = { [path] = true } }, empty when there is none.
    -- Each profile keeps its own. Undo last import puts it back and empties it.
    importBackup = {},
    -- What's new (WhatsNew/WhatsNew.lua): show is Show after updates; seen, the last version whose window was
    -- closed (or that had nothing to show), is saved only once known, so it has no default; window is the
    -- window's place once moved. Account-wide (Profiles.lua's SHARED), never in Export settings only.
    whatsNew = { show = true, window = {} },
    -- The Welcome (UI/Welcome.lua): pending opens it the first time the main window opens. It is set on a fresh
    -- install only (below), so a player upgrading never sees it by themselves (a default fills only a missing key,
    -- so the default must be off), and cleared when it closes; window is its place once moved. Account-wide
    -- (Profiles.lua's SHARED), never in Export settings only.
    welcome = { pending = false, window = {} },
}

-- Profiles.lua reads these to know which keys a profile holds and to start a profile afresh.
CRT.defaults = defaults

local function copyDefaults(src, dst)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then
                dst[k] = {}
            end
            copyDefaults(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

-- The fonts the addon offers: on the General Settings page for all its text, and for each note window.
-- These four ship with the game. CRT:FontList adds the fonts other addons share through
-- LibSharedMedia-3.0, when one of them has loaded it. Cowfee Raid Tools does not ship the library.
CRT.FONTS = {
    { name = "Friz Quadrata", path = "Fonts\\FRIZQT__.TTF" },
    { name = "Arial Narrow", path = "Fonts\\ARIALN.TTF" },
    { name = "Morpheus", path = "Fonts\\MORPHEUS.TTF" },
    { name = "Skurri", path = "Fonts\\SKURRI.TTF" },
}

-- LibSharedMedia-3.0, if another addon loaded it. Its documented calls are List(mediatype) and
-- Fetch(mediatype, key, noDefault), with the media type "font".
local function sharedMedia()
    if not LibStub then
        return nil
    end
    local ok, lib = pcall(LibStub.GetLibrary, LibStub, "LibSharedMedia-3.0", true)
    return ok and lib or nil
end

local function samePath(path)
    return ((path or ""):lower():gsub("/", "\\"))
end

-- Every font to choose from: { name, path, shared }. The game's four first, then the shared ones in
-- LibSharedMedia's sorted order, leaving out any that is the same file as one already listed.
function CRT:FontList()
    local out, seen, names = {}, {}, {}
    for _, font in ipairs(self.FONTS) do
        out[#out + 1] = { name = font.name, path = font.path }
        seen[samePath(font.path)] = true
        names[font.name] = true
    end
    local lib = sharedMedia()
    if lib then
        local ok, list = pcall(lib.List, lib, "font")
        if ok and type(list) == "table" then
            for _, name in ipairs(list) do
                local okPath, path = pcall(lib.Fetch, lib, "font", name, true)
                if okPath and type(path) == "string" and not seen[samePath(path)] and not names[name] then
                    out[#out + 1] = { name = name, path = path, shared = true }
                    seen[samePath(path)] = true
                    names[name] = true
                end
            end
        end
    end
    return out
end

-- The file for a font name, or nil for "default" or a shared font that is no longer loaded.
function CRT:FontPath(name)
    if not name or name == "default" then
        return nil
    end
    for _, font in ipairs(self:FontList()) do
        if font.name == name then
            return font.path
        end
    end
    return nil
end

-- The Modern colours are CRT.PALETTE, the theme in use (Themes.lua). UI/Panel.lua paints the windows with
-- them and CRT:ApplyFonts colours the text.
-- The Modern look's font, when the font setting is the default.
CRT.MODERN_FONT = "Fonts\\ARIALN.TTF"

-- Shared font objects: Blizzard's fonts scaled up so every label, button and list is easier to read.
-- Every text the addon draws uses one of these, so CRT:ApplyFonts changes all of it at once.
CRT.FONT_SCALE = 1.2
-- The smallest any shared font is drawn, in points, at every text size (UX rule 9: no text under 10 pt). At the
-- smallest text size (8) the body, small and button fonts all sit on it; the large font is 11 (12 in Modern).
CRT.FONT_FLOOR = 10
-- The most the large font (page titles, CRTFontLarge) grows to, so a title stays above its page's tabs at the largest
-- text size (UX rule 7). The outlined large font (CRTFontLargeOutline) has no ceiling.
CRT.FONT_LARGE_MAX = 26
local fonts = {} -- { object, path, size, flags }: each font object and the game font it started as

-- minSize, when given, is the smallest it is ever drawn, whatever the text size setting (never under
-- CRT.FONT_FLOOR); maxSize, when given, the largest. outline, when given ("OUTLINE"), replaces the source's flags: an
-- outlined font keeps its outline unless the General Settings outline picks another.
local function makeFont(name, source, scale, minSize, outline, maxSize)
    local font = CreateFont(name)
    font:CopyFontObject(source)
    local path, size, flags = font:GetFont()
    flags = outline or flags
    minSize = math.max(minSize or 0, CRT.FONT_FLOOR)
    size = math.max(minSize, math.floor(size * (scale or CRT.FONT_SCALE) + 0.5))
    -- SetFont's third argument is no longer optional (12.0.5), so pass "" when there are no flags.
    font:SetFont(path, size, flags or "")
    local r, g, b = font:GetTextColor()
    fonts[#fonts + 1] = { object = font, path = path, size = size, flags = flags or "", color = { r, g, b }, min = minSize, max = maxSize }
    return font
end

-- Applies the General Settings page's font, outline and text size to every shared font. Text drawn
-- with them changes straight away.
function CRT:ApplyFonts()
    local s = self.db and self.db.ui
    if not s then
        return
    end
    -- Text size is fontSize, the body text size in points (8 to 22); headings and small text keep
    -- their sizes relative to it, never under CRT.FONT_FLOOR (titles never over CRT.FONT_LARGE_MAX). Before 0.17.2 it was textSize, a percent, which becomes the nearest
    -- point size the first time.
    if not s.fontSize then
        s.fontSize = math.max(8, math.min(22, math.floor(self.BODY_SIZE * (s.textSize or 100) / 100 + 0.5)))
    end
    local factor = s.fontSize / self.BODY_SIZE
    local modern = s.modern
    -- Arial Narrow is drawn smaller than the game's font at the same size, so Modern sizes it up a step.
    local modernDefault = modern and not self:FontPath(s.font)
    for _, f in ipairs(fonts) do
        local path = self:FontPath(s.font) or (modern and self.MODERN_FONT) or f.path
        local flags = s.outline or ""
        if flags == "" then
            flags = f.flags
        end
        local size = f.size * factor * (modernDefault and 1.1 or 1)
        f.object:SetFont(path, math.min(f.max or math.huge, math.max(f.min or self.FONT_FLOOR, math.floor(size + 0.5))), flags)
        -- Modern: the game's gold text turns the label colour and its white text the text colour; grey stays grey.
        local r, g, b = f.color[1], f.color[2], f.color[3]
        if modern and r and r > 0.9 then
            local c = (g > 0.9 and b > 0.9) and self.PALETTE.text or (b < 0.2 and self.PALETTE.label) or nil
            if c then
                r, g, b = c[1], c[2], c[3]
            end
        end
        if r then
            f.object:SetTextColor(r, g, b)
        end
    end
    -- The note windows keep their own font objects, so they redraw with the new font and outline.
    if self.Notes and self.Notes.Fire and self.ready then
        self.Notes:Fire()
    end
    -- Skinned controls size themselves from their text (header buttons), so they measure again.
    local UI = self.UI
    if UI and UI.skinned then
        local modern = UI:IsModern()
        for _, control in ipairs(UI.skinned) do
            control.crtSkin(modern)
        end
    end
    -- Every button and tab sized from its label measures again, and the rows they sit in re-flow (UI/Fonts.lua).
    if UI and UI.RefitText then
        UI:RefitText()
    end
end

-- Sets the font for everything the addon draws, the note windows included, from the General Settings
-- page after its confirmation box. Each note window can still be given its own font afterwards.
function CRT:SetAddonFont(name)
    self.db.ui.font = name
    local notes = self.db.notes
    for _, key in ipairs({ "window", "assignments", "personal" }) do
        if type(notes[key]) == "table" then
            notes[key].font = name
        end
    end
    self:ApplyFonts()
end

makeFont("CRTFontNormal", GameFontNormal)
-- The body text size in points at the default text size: the game's normal font scaled up.
CRT.BODY_SIZE = fonts[1].size
makeFont("CRTFontHighlight", GameFontHighlight)
makeFont("CRTFontDisable", GameFontDisable)
makeFont("CRTFontSmall", GameFontHighlightSmall)
makeFont("CRTFontDisableSmall", GameFontDisableSmall)
-- a step under the small text, for fine print such as the Raid Notes note's details
makeFont("CRTFontDisableTiny", GameFontDisableSmall, CRT.FONT_SCALE * 0.85)
makeFont("CRTFontLarge", GameFontNormalLarge, nil, nil, nil, CRT.FONT_LARGE_MAX)
-- the large font outlined, for text drawn over a coloured bar in any theme (the break timer)
makeFont("CRTFontLargeOutline", GameFontNormalLarge, nil, nil, "OUTLINE")
-- The game's own sizes, unscaled, for the small title-bar and page buttons, the standard buttons,
-- the dropdown and slider text, and the edit boxes. They follow the General Settings font too.
makeFont("CRTFontButtonSmall", GameFontNormalSmall, 1)
makeFont("CRTFontButtonSmallHighlight", GameFontHighlightSmall, 1)
makeFont("CRTFontButtonSmallDisable", GameFontDisableSmall, 1)
makeFont("CRTFontStandard", GameFontNormal, 1)
makeFont("CRTFontStandardHighlight", GameFontHighlight, 1)
makeFont("CRTFontStandardDisable", GameFontDisable, 1)
makeFont("CRTFontEdit", ChatFontNormal, 1)
-- the raid note's text: smaller, so more of a note line fits without wrapping, but never under 10 points
makeFont("CRTFontEditSmall", ChatFontNormal, 0.8, 10)

-- The game's sound channels a sound can play through, for the General Settings page.
CRT.SOUND_CHANNELS = {
    { key = "Master", label = "Master" },
    { key = "SFX", label = "Sound effects" },
    { key = "Dialog", label = "Dialog" },
    { key = "Ambience", label = "Ambience" },
    { key = "Music", label = "Music" },
    { key = "Talking Head", label = "Talking head" },
}

-- Plays a sound kit through the channel chosen on the General Settings page, through the sound engine
-- (Sound/Engine.lua). Kept for older callers; new code calls CRT.Sound:Play. Returns the handle.
function CRT:PlaySound(kit)
    if CRT.Sound then
        return (CRT.Sound:Play("kit:" .. tostring(kit)))
    end
    local channel = (self.db and self.db.ui and self.db.ui.soundChannel) or "Master"
    local ok, willPlay, handle = pcall(PlaySound, kit, channel)
    if ok and willPlay then
        return handle
    end
    return nil
end

-- Whether the Development page is open (/crt dev). Players never have it. Asked when needed: pages register
-- after this file loads, and SetPageHidden turns it on and off. Developer-only features gate on this.
function CRT.DevMode()
    local pages = type(CRT.UI) == "table" and rawget(CRT.UI, "pages")
    local page = type(pages) == "table" and rawget(pages, "dev")
    return type(page) == "table" and not page.hidden
end

function CRT:Print(msg)
    print("|cffc8a050Cowfee Raid Tools|r: " .. tostring(msg))
end

-- Before the defaults, once: Tooltip position moved to tooltipMode and tooltipSpot (UI/Tooltip.lua). General
-- Settings' old ui.tooltipAnchor: "game" stays the game's spot, anything else is next to what you hover on
-- the default spot, auto (each tooltip on its own side, as before). An area's old tooltipPosition (Loot
-- History in loot, Loot Master in lootmaster): "owner" becomes "spot", "general", "game" and "cursor" stay.
-- The old fields are kept as they were, and never read again once the new one is saved.
function CRT.ReadOldTooltipSettings(db)
    local ui = db.ui
    if type(ui) == "table" and ui.tooltipMode == nil and type(ui.tooltipAnchor) == "string" then
        ui.tooltipMode = ui.tooltipAnchor == "game" and "game" or "spot"
    end
    local area = { owner = "spot", general = "general", game = "game", cursor = "cursor" }
    for _, key in ipairs({ "loot", "lootmaster" }) do
        local t = db[key]
        if type(t) == "table" and t.tooltipMode == nil and area[t.tooltipPosition] then
            t.tooltipMode = area[t.tooltipPosition]
        end
    end
end

-- The note callout's size and outline are new settings (notes.alert.fontSize, outline); before them it was drawn
-- in the addon's large font. A save from before, one with a notes.alert but no fontSize, keeps that look, once:
-- CalloutNeedsLook(db), read before the defaults fill in 20, says so, and SeedCalloutLook(db), after
-- CRT:ApplyFonts has sized the large font to the text size, copies its size and General Settings' outline. A new
-- install takes the defaults.
local CALLOUT_OUTLINES = { [""] = true, OUTLINE = true, THICKOUTLINE = true }
local CALLOUT_MIN, CALLOUT_MAX = 10, 60 -- Notes/Alert.lua's Size range

function CRT.CalloutNeedsLook(db)
    local notes = db.notes
    return type(notes) == "table" and type(notes.alert) == "table" and notes.alert.fontSize == nil
end

function CRT.SeedCalloutLook(db)
    local alert = db.notes.alert
    local _, size = CRTFontLargeOutline:GetFont() -- the large font's size without the titles' ceiling
    alert.fontSize = math.max(CALLOUT_MIN, math.min(CALLOUT_MAX, math.floor((tonumber(size) or 20) + 0.5)))
    local outline = type(db.ui) == "table" and db.ui.outline
    alert.outline = CALLOUT_OUTLINES[outline] and outline or ""
end

-- Assignment highlights, once (Alex, 2026-11-11: "Merge, switch on once"). build#006 saved highlights.enabled = false,
-- its default then, into every profile it loaded, before highlights.windows existed. A profile like that is switched
-- on once; one with windows saved and off was turned off by its player and stays off. highlights.migrated records that
-- it ran, so it never runs again and a player who turns highlights off afterwards stays off. Runs before the defaults
-- fill in windows. Returns true when it switched highlights on.
function CRT.SwitchOnHighlightsOnce(db)
    local h = type(db) == "table" and db.highlights
    if type(h) ~= "table" or h.migrated ~= nil then
        return false
    end
    h.migrated = 1
    if h.enabled == false and h.windows == nil then
        h.enabled = true
        return true
    end
    return false
end

-- The marker bar's joint "title and row names" tick split in two, once (job 20261219-marker-bar-layout): a save with
-- labels off and no title yet gets the title off and no row names. Runs before the defaults fill in title, so it never
-- runs again; labels is kept as it was and not read again.
function CRT.SplitMarkerBarLabels(db)
    local qol = type(db) == "table" and db.qol
    local bar = type(qol) == "table" and qol.markerBar
    if type(bar) ~= "table" or bar.title ~= nil then
        return
    end
    if bar.labels == false then
        bar.title = false
        bar.rowNames = "none"
    end
end

-- Against plan's default became Whole plan, once (Alex, 2026-12-19): a save from before has "boss", the old default,
-- filled in by the defaults, so it is switched to "plan" once. seasonStats.againstMigrated records that it ran, so a
-- player who picks Per boss afterwards keeps it. Runs before the defaults fill in the new field. Returns true when it
-- switched the setting.
function CRT.WholePlanOnce(db)
    local s = type(db) == "table" and db.seasonStats
    if type(s) ~= "table" or s.againstMigrated ~= nil then
        return false
    end
    s.againstMigrated = 1
    if s.againstPlan == "boss" then
        s.againstPlan = "plan"
        return true
    end
    return false
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        -- no saved data before this login: a fresh install (What's new records the version and shows nothing)
        CRT.freshInstall = CRTDB == nil
        CRTDB = CRTDB or {}
        -- Puts this character's profile on top of CRTDB before anything reads it.
        CRT.Profiles:Load()
        -- before the defaults, so data from before themes keeps its look
        if type(CRTDB.ui) == "table" then
            CRT:ResolveTheme(CRTDB.ui)
        end
        -- before the defaults, once: the Loot Master item tabs' tooltip setting moved from tooltipAnchor to
        -- itemTooltip. Left, the old default, becomes "area" (Loot Master's Tooltip position: on auto, the
        -- default, next to the icon on the window's outer side, as before); Default tooltip becomes
        -- "game"; the other sides stay. The old field is kept as it was.
        local lm = CRTDB.lootmaster
        if type(lm) == "table" and lm.itemTooltip == nil and type(lm.tooltipAnchor) == "string" then
            local old = lm.tooltipAnchor
            lm.itemTooltip = (old == "left" and "area") or (old == "default" and "game") or old
        end
        CRT.ReadOldTooltipSettings(CRTDB)
        local seedCallout = CRT.CalloutNeedsLook(CRTDB) -- before the defaults fill in its size
        CRT.SwitchOnHighlightsOnce(CRTDB) -- before the defaults fill in highlights.windows
        CRT.WholePlanOnce(CRTDB) -- before the defaults fill in seasonStats.againstMigrated
        CRT.SplitMarkerBarLabels(CRTDB) -- before the defaults fill in qol.markerBar.title
        copyDefaults(defaults, CRTDB)
        if CRT.freshInstall then
            CRTDB.welcome.pending = true -- the first /crt opens the Welcome (UI/Welcome.lua)
        end
        CRT:UseTheme(CRT:ResolveTheme(CRTDB.ui))
        -- once: the old default of axis labels every 30 seconds becomes Auto, which follows the zoom
        local tl = CRTDB.timeline
        if tl and not tl.gridAutoOnce then
            tl.gridAutoOnce = true
            if tl.grid == 30 then
                tl.grid = "auto"
            end
        end
        CRT.db = CRTDB
        CRT:ApplyFonts()
        if seedCallout then
            CRT.SeedCalloutLook(CRTDB) -- the large font is at the text size now
        end
        self:UnregisterEvent("ADDON_LOADED")
        self:RegisterEvent("PLAYER_LOGIN")
    elseif event == "PLAYER_LOGIN" then
        -- Every addon has loaded by now, so a font shared through LibSharedMedia can be found.
        CRT.ready = true
        CRT:ApplyFonts()
    end
end)
