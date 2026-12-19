# Changelog

## 1.12.0 (2026-12-19)

- **Slate: Teal theme:** a new dark grey theme with teal headings, after Blackout: Nitro in the title bar's theme list. Unticked checkboxes have a clearer grey edge in it.
- **Progression: Starts on a raid night:** Edit plan's start is now a raid night, not just a week, so Mythic can start on the Friday of a week you spent Thursday on Heroic. The chart, its shading and the first kill bar all begin on that night. Night 1 is always the week's first scheduled raid night.
- **Colour by plan:** a new switch on the Progression chart (and Pop out). A boss's bar turns green while its pulls are within the plan's range, red once they go past it. Off by default.
- **Against plan:** Whole plan is now the default, comparing each kill with the date the plan had it. Per boss is still in the list.
- **Progression bars:** pull counts sit inside every bar in white, smaller on narrow bars, on the Chart, the Pop out and the Recap's climb. The boss name column is only as wide as the longest name, so the nights get more room.
- **Your season:** weeks are numbered from the season's start, so a week you recorded mid-season shows as its real week (Week 18, not Week 1). The graph starts at your first recorded week.
- **Requests is optional:** turn it on with Enable Requests on Start here > What's on. It's off by default and its page is hidden until you do. Raiders don't need it on to answer: everyone with CRT still gets the popup when a leader or assist asks.
- **Welcome for leads:** picking "I lead or assist" in the Welcome now offers Tools for leads (Requests, Marker bar, Combat log) to switch on, with Turn on all. Raiders never see it.
- Fixed a stray "Ag" in the top-left corner of Season Stats.

## 1.11.0 (2026-12-19)

- **Marker bar:** a new bar of raid markers to click, on Quality of Life > Marker bar. The Target row puts a marker on your target (click again to take it off); the World row places world markers on the ground, with a clear button on each row and key bindings for every world marker. It works in combat and starts switched off; by default it shows only when you're leader or assist in a group.
- **Marker bar look:** turn the title on or off, show row names in full, short (T / W) or not at all, run it across or down, and set icon size, spacing, clear buttons, background, border and icon frames. It can fade until you hover it, and world marker icons dim while that marker isn't placed.
- **Moving things in Previews:** Tab and Shift+Tab step through CRT's elements, so you can select one that's hidden behind other windows. Arrows nudge it 1 pixel (Shift+arrows 10), Enter opens its Placement panel, and the panel has an Element list to switch between them.

## 1.10.0 (2026-12-18)

- **Progression planner:** Season Stats has a new Progression tab. The raid leader plans each boss's pulls (low to high) and raid nights for Heroic and Mythic, each with its own start week, and sends the plan to the team with Send to team. The chart shows the plan beside your real progress as a staircase in kill order. Shared kill nights are split between bosses, so the bars always connect. Type in first kills from before CRT was recording, set the boss order, and pop the chart out into its own resizable window.
- **Off nights and extra nights:** list holidays and breaks in Edit plan. They're shaded on the chart and left out of the night counts. Weekend nights you raided count as extra nights. Raid nights with no recorded pulls appear in Edit plan for you to mark off or keep.
- **Against plan:** compare each boss with its own planned nights (Per boss), or the whole plan with each kill date (Whole plan).
- **Recap:** a new Recap tab sums up the team's season on five cards made for sharing: bosses down per raid, the grind, the wall and the warm-up, the climb, and against the plan. Holidays can be left out.
- **Your season by team and by character:** Your season has its own Team pick (it opens on All). An All characters view adds up your characters, with one item level line each.
- **Team filters:** Late Tracker, Tattlebot, the Timeline's recent pulls, Loot History and Raider Score can now show one team at a time. Loot History adds My characters. Timeline pulls are kept and numbered per team, and an alt's team no longer pushes out your main's pulls.
- **Season 2:** the raid is now spelled The Venomous Abyss. Nymrissa Wavecaller and Kith'ix are left out of Progression (they don't count toward Cutting Edge), and the Raid tab and Timeline still list them.

## 1.9.0 (2026-12-18)

- **Season Stats: Export and Delete season:** both tabs have Export, which opens the season you're looking at as plain text to copy into a doc or spreadsheet. Delete season removes a finished season's data yourself, after asking, with 10 seconds of Undo. It stays greyed until a season is over (older than CRT's default season and not the one you picked). Nothing is ever cleared automatically.
- **Season 3 timelines:** Normal/Heroic ability timelines for Azhemoth, Keth'rezar, Forgewatcher Eccutus, Vixilath, Gemellus Prime, The Oracle and Echo of Archaedas, with phases and mechanic types. Pick Season 3 on Start here to use them; Season 2 stays the default.

## 1.8.0 (2026-12-18)

- **Your season:** Season Stats has a new Your season tab. It charts your equipped item level week by week, with weeks ending at the weekly reset. Each week lists what you equipped and where it came from: raid drops, dungeons, the Great Vault, crafting or upgrades. It also shows how many raid bosses and dungeons you finished. Effort vs luck splits your gains between what you worked for (upgrades, crafting, the vault) and what dropped for you, with drops per boss and per dungeon run. It counts from this version on and stays on your computer.
- **Season Stats:** the Raid tab sits a little lower to make room for the tabs.

## 1.7.0 (2026-12-18)

- **Ready check reminders:** a raid note's ready check lines (`tag:<names>;assign:<text>;`) now show to each named player when a ready check starts: big in the middle of the screen, the part before the colon in gold, raid markers as icons. They stay about 8 seconds, and a right-click, a pull timer or combat hides them. Set them up on Ready Check > Settings (Seconds, Size, and Preview to drag them into place), or switch them off on Start here > What's on. `/crt check reminders` shows yours now.
- **Leader view (optional):** tick Leader view on Ready Check > Settings for a Reminders tab listing everyone's ready check jobs, who has none, and whose CRT showed theirs on the last ready check.
- **Note editor:** ready check lines show as one "Ready check: names - text" row each instead of broken name chips, and Make an Assign block leaves them alone. Sent to Northern Sky Raid Tools, their names lose their realms like every other line.
- **Undo moves up:** the Undo bar now sits just above the window's title bar (under the window when there's no room at the top of the screen).

## 1.6.1 (2026-12-14)

- **Fixes:** the debuff panel no longer throws a Lua error after combat, or between pulls in a dungeon or raid. While the game keeps debuff details hidden, the panel waits and updates its icons once they're shown again.

## 1.6.0 (2026-12-12)

Everything from the 1.6.0 betas, in one release.

- **Season 3 is ready, and Season 2 stays the default:** The Worldcore's eight bosses ship with their ability timelines, gear checks and upgrade tracks. Pick a season on Start here > Activate Season. Every season stays loaded, so Season 2's alerts, Tattlebot, pace and markers keep working while Season 3 is picked, and your saved timers aren't touched.
- **Share your reminders:** the Timeline's Share reminders window has an Export tab. Copy your Only me reminders as timed reminder text, or send them straight to a party or raid member, who gets an Accept popup with your name in the text swapped for theirs.
- **Text alignment:** Left, Center or Right for the note windows, alert bars, ready check names and the kick reminder. In the note windows, times follow the alignment.
- **CRT in the Escape menu:** a Cowfee Raid Tools button under Shop opens CRT. Hide it in General Settings > Minimap and game menu.
- **Fixes:** CRT Looting no longer asks again right after you answer in a Normal or Heroic raid, the alert editor's Export box opens on top, and ability names in a timeline can contain a colon.

## 1.6.0-beta3 (2026-12-12)

- **Share your reminders:** the Timeline's Import reminders button is now Share reminders, with an Export tab. Copy your Only me reminders as timed reminder text, the same format Import reads, for one boss or all of them. Or send them straight to a party or raid member: they get an Accept popup, and your name in the text becomes theirs. Accepting adds to their reminders and never doubles one their raid note already covers.
- **Text alignment:** Left, Center or Right for the note windows, alert bars, ready check names and the kick reminder, each in its own settings. In the note windows, times follow: centred lines keep their time just to the left, and Right puts the times in the right-most column. Pasted raid notes in your personal note work the same way.
- **Fixes:** the alert editor's Export box opens on top of the editor instead of behind it.

## 1.6.0-beta2 (2026-12-12)

- **Fixes:** in a Normal or Heroic raid, CRT Looting no longer asks "Use CRT Looting in this instance?" again right after you answer. After a wipe and run back, it stays on.

## 1.6.0-beta1 (2026-12-11)

- **Season 3 is ready, and Season 2 stays the default:** The Worldcore's eight bosses ship with their ability timelines, gear checks and upgrade tracks. Pick a season on Start here > Activate Season. Every season stays loaded, so Season 2's alerts, Tattlebot, pace and markers keep working while Season 3 is picked, and your saved timers aren't touched. A new Tattlebot night takes the season of the boss you pull.
- **CRT in the Escape menu:** a Cowfee Raid Tools button with CRT's icon sits under Shop, and a click opens CRT. Hide it in General Settings > Minimap and game menu.
- **Fixes:** ability names in a timeline can contain a colon, such as "Constellation: Two From One".

## 1.5.1 (2026-12-01)

- **A header for the main window:** the top of the menu shows the Cowfee Raid Tools cup, its name and the version, and a click opens Start here. The window is a little taller, so the whole menu still fits, and the version has left the title bar.
- **Fixes:** when two players share a name but play different classes, raid notes and their windows show that name without a class colour instead of guessing, and a player in your group always shows their own class colour, even when someone joins or leaves mid-pull.

## 1.5.0 (2026-11-25)

- **Start here and a Welcome:** new players open on Start here, and the first /crt shows a short Welcome with three next steps for raiders or for leaders. Reopen it any time from Start here or /crt welcome. Its Previews button toggles every preview and moves the main window out of the way while they show.
- **What's on:** Start here has a switch for everything CRT draws, plays or speaks. Click the underlined page name to jump to its settings, with a box around the setting it names.
- **Undo:** quick clears and removes offer about 10 seconds of Undo, and deleting something you can't get back asks once, naming what goes. The note editor has Undo and Redo (Ctrl+Z and Ctrl+Y).
- **Greyed-out settings say why:** hover a greyed-out control to see what turns it on.
- **Easier to read:** buttons and tabs fit their labels at every text size up to 22, labels are in sentence case, no text goes under 10 pt, and the consumables bar and Gear Checker mark missing and low items with a symbol as well as a colour.
- **Easier to find:** CRT has an entry in Esc > Options > AddOns, every menu page has a tooltip, /crt help lists the everyday commands and /crt help all lists the rest.
- **Fixes:** a special alert and your own or imported reminder for the same mechanic no longer both play, special alerts no longer use Mythic times on other difficulties, a "%" in an alert name no longer causes a Lua error, and the note windows no longer use memory while idle.

## 1.4.9 (2026-11-21)

- **Names without realms:** player names now show without their realm across CRT, including Timeline death tooltips and death rows, Healer CDs, raid note messages, Tattlebot, the Addon check, Gear Checker, the Loot authority list and the share messages for kick lists, pace plans and healer orders. Raid Groups and the Late Tracker keep realms, and invites and whispers still reach the right player.
- **Late Tracker realm setting:** the General Settings checkbox is now called "Leave realm names out of the Late Tracker". Tattlebot always shows names without realms.

## 1.4.8 (2026-11-21)

- **Sharper Timeline death marks:** single deaths sit in a smooth class-colour ring and grouped deaths show a new crisp skull, at every UI scale. The Deaths lanes use the new skull too. New art needs a full game restart, not a /reload.
- **Lighter ready checks:** the ready check window makes far less garbage, so CRT's memory no longer climbs with every ready check until you reload. Replies from the raid may show up to a fraction of a second later.

## 1.4.7 (2026-11-15)

- **Clean up a note's leftover lines:** in the note editor, right-click a timed line to delete it, or delete every line with the same text for that player. Click, Shift-click and Ctrl-click to select lines, then Delete selected. Deleting one line never asks; deleting several shows what goes first.
- **Note check:** the editor now flags double lines, old lines and lines for players no list names, plus stale lines left at a block's cast times, with a button to remove them. A cast you emptied on purpose is never flagged.
- **Assignment blocks:** a list for one player becomes a block too, block lines keep their raid markers and colours, and Make all turns every list into a block in one go. Nothing is saved until you press Save.
- **Healer CDs:** right-click a named healer to Duplicate all CDs into a new slot, Reassign every line to another player, or Clear the player.
- **Ignored mechanics stay quiet:** untick a mechanic on the Timeline and its Mech Alerts and Special alert no longer play. Raid Notes > Mech Alerts shows it greyed. Lines in the raid note still play.
- **Combat log warning:** if another addon also manages your combat log, CRT asks which one should, and reminds you in chat when you enter an instance.
- **The Coiled Altar:** its ability types and tags now ship with the addon.
- **Fixes:** wishlists show raiders without their server, and Late Tracker's Edit night no longer shows a Lua error.

## 1.4.6 (2026-11-14)

- **Interrupts macros:** Interrupts has a new Macros tab with eight target marker macros, CRT Mk Star to CRT Mk Skull. Each puts its marker on your mouseover, or your target, and pressing it again leaves the marker on. Only the raid leader and assists can mark in a raid.
- **Click to make or remove a macro:** on both macro tabs (Interrupts > Macros and Raid Notes > Marker macros), click a macro to make it and click it again to remove it. If it's on your action bars, CRT asks first. Generate all macros and Remove macros still do the whole set.
- **Automatic combat logging:** Quality of Life has a new Combat log tab. Tick Log combat automatically and CRT starts your combat log in the raids and dungeons you pick (every raid difficulty and Mythic+ keys to start with), and stops it when you leave. It never stops a log you started yourself.
- **Advanced Combat Logging:** ticking Log combat automatically also turns on the game's Advanced Combat Logging, and the tab shows whether it's on, with a button to turn it back on.

## 1.4.5 (2026-11-14)

- **Pick the callout voice:** Raid Notes > Alert Settings has a Voice dropdown, Male01 or Female01, the same setting as Voice under Quality of Life > Sounds. Male01 stays the default.
- **More spoken callouts:** new voice clips for Shield, Frontal, Taunt swap, Debuffs, Mind controls, Waves, Sweep, Submerge, Pre-pot, Platform break, Orb deadline, Hit + knock, Ghosts (interrupt), Eggs and Damage amp. A word a voice has no clip for is still read by the game's text to speech. New sound files need a full game restart, not a /reload.
- **Test speech:** both Test buttons now say "Cowfee Raid Tools".

## 1.4.4 (2026-11-14)

- **The Coiled Altar phase 2:** phase 2 starts by itself when Malacrass joins the fight, so its alerts no longer wait for Next phase.
- **Eternal Nightfall shield bar:** the bar now runs 17 seconds, the length of his cast measured on Mythic, so it ends with the cast.

## 1.4.3 (2026-11-13)

- **No server names in notes:** names CRT writes into a note (assignment blocks, kick setups, healer slots and the player chips you drop in) no longer carry the server, and older note text drops it for players in your group or Raid Groups layout. Raid Groups and the invite list still keep Name-Server.
- **Northern Sky Raid Tools:** notes sent to it no longer include server names, so its name matching works.

## 1.4.2 (2026-11-13)

- **Interrupts marker numbers:** kick setups that use raid markers show their numbers on the marked adds again. Each add keeps its own kick count, and marker setups have no kick reminder.
- **Raid markers in assignments:** type a marker code such as {purple}, {green}, {cross} or {rt3} in an assignment row's label, and the note shows its icon. The colour names yellow, orange, purple, green, blue and red work everywhere CRT reads marker codes.
- **Update an assignment from a pasted list:** when a pasted group list has the same name as an assignment already in the note, Make an Assign block offers Update block. It refreshes that assignment instead of making a copy.
- **Wishlists by layout:** on Loot Master > Wishlists, Team > Raid Groups layout has a Layout dropdown to pick any saved layout, not only the one in use.
- **Late Tracker Discord export:** the export starts with a Late Tracker heading and the dates, ready to paste.

## 1.4.1 (2026-11-12)

- **Battle res icon anywhere:** the icon is no longer raid-only. Pick In boss fights, In any combat or Always on Quality of Life > Battle res, and it works in raids, dungeons, Mythic+ and the open world.
- **Only in a group:** a new tick under Show it, so the icon shows only while you're in a party or raid.
- **No charges, dimmed icon:** battle res charges only exist in a boss fight or a Mythic+ key. Anywhere else the icon shows dimmed with a dash, and it goes back to the dash about a second after a fight or key ends.

## 1.4.0 (2026-11-12)

- **Loot wishlists:** right-click an item in the Adventure Guide and add it to your wishlist as a Big upgrade, Small upgrade or Off spec. The loot master and assists see each raider's pick in the Master Loot window. Nothing is whispered.
- **Saved wishlists:** wishlists sync over the guild channel, and officers and assists keep a saved copy. The new Wishlists tab on Loot Master shows them three ways: Bosses, one boss's items, and Raiders, with a Team filter.
- **Order equal answers:** a Loot Master setting for how the loot window orders players who gave the same answer: Wishlist then Raider Score (the default), Raider Score then wishlist, Wishlist only, or Raider Score only.
- **Raid Groups sorting:** four new ways to arrange the raid: Role blocks, Melee and ranged, Spread duplicates, and Left and right sides. Tick Post group changes to raid chat to post one line per changed group when you Arrange.
- **Battle res icon:** an optional icon that shows the raid's battle res charges and the time to the next one, during raid boss fights. Switch it on on Quality of Life.
- **Assignment highlights:** note lines that name you or your group get a band behind them, and when a new version of the note changes your part, the line glows and says Added, Removed or Moved. Turn it on or off on Raid Notes > Notes Settings > Highlights, and pick the windows with Use highlights in each window's column. On for the assignments window to start with.
- **Interrupts** now sits under Modules in the menu.
- **Pace:** the preview shows one bar per boss, and The Twin Fangs' bars are named Vexhul and Ithraz.
- **Tooltips:** a tooltip that explains several choices gives each its own paragraph, and every tooltip names the full path to the setting it mentions.

## 1.3.5 (2026-11-10)

- **Ready check window opacity:** a Background opacity slider on the Ready Check page's Window tab. 100% is solid; it starts at 90%, close to how it looked before. Only the background fades: names, icons and class bars stay sharp.
- **Ready check window border:** untick Show a border on the Window tab to hide the gold edge. Nothing shifts when it's hidden.
- **Ready check window header:** the title is centred, and a Player heading sits over the names like the other columns.
- **Interrupts players:** the Players panel works like the note editor's: Search, Players from (your group or any Raid Groups layout, remembered), then Players, General, Groups and Classes. Drop a group, role or class chip on a kick row to add every matching player from the chosen roster, in order, skipping anyone already on it.
- **Pace bars on fights with more than one boss:** each bar is named for its boss instead of boss1. When the game hides the name, it reads the encounter's name and the boss's number, like "The Twin Fangs 1".

## 1.3.4 (2026-11-03)

- **One copy of your ability timeline per boss and difficulty:** edits you make on the Timeline now show everywhere, since there's only one copy to change. Normal and Heroic share a copy, Mythic has its own. On your first `/reload`, any extra copies are folded into the newest one and the older ones are kept aside in your saved data, and chat says how many.
- **Saving over your copy keeps the old text:** Send to Timeline, Copy to Normal/Heroic and the Advanced tab's Save now update your existing copy and say so, and the text they replace is kept aside too.

## 1.3.2 (2026-11-02)

- **Instantly release after wipe:** a new tick on Mech Alerts > Special, saved for each boss and the same on every difficulty. On a ticked boss, a wipe in a raid releases your spirit half a second later. It never releases after a kill, while a resurrection is on its way, or while you can resurrect yourself (a soulstone, Reincarnation). Off for every boss until you tick it.
- **Ready check window:** drag it anywhere during a ready check. Tick Lock the window in place (Window tab) to move it only in Previews, as before.
- **Ready check window stays while hovered:** past its seconds it stays open while your mouse is over it and closes a second after you move away. Hovering also pauses a pull timer's fade, which starts again when you move away. Switch it off with Keep it open while my mouse is over it.

## 1.3.1 (2026-11-01)

- **Count down:** one number each second, exactly on its second, then the text at 0: "5 ... 4 ... 3 ... 2 ... 1 ... Soak". It now speaks even with Read them out off; that switch only quiets raid note lines that have no speech setting of their own.
- **The same alert settings everywhere:** the alert editor, Mech Alerts and raid notes share one set of settings. Mech Alerts gains Say instead, Count down from and Speak at: Before 0, and raid note lines carry them to the raid.
- **59 sound effects** in four groups: Short, Impacts, Instruments and Devices. Restart the game after updating so it finds the new files.
- **Shorter sound lists:** every sound list opens on None, Voices, Sound effects and More, and each group opens its own list with Play buttons.
- **Voices:** now named Male01 and Female01 (your picks are kept). The clips are trimmed, the numbers are quicker, and Female01 also says Void, West and Yellow.
- **Speech timing:** spoken calls start on the exact moment they're due.
- **Low health:** the sound setting now points you to the game's own low-health pulse (Combat Audio Alerts), since addons can't play a sound on it in this patch.

## 1.3.0 (2026-10-31)

- **Voice packs:** spoken alerts and countdowns now use a voice, Xavier (male, the default) or Lola (female), for raid calls such as Soak, Spread and Adds, and for numbers. Anything else is read by the game's text to speech. Pick one under Quality of Life > Sounds; every sound list has the clips too. Restart the game after updating so it finds the new sound files.
- **Alert timing:** sounds now play exactly at 0, and every countdown (text, icons, circles, bars, the Timeline area, note windows) reads 0 at that same moment. Time left now rounds up, so the last number before NOW is 0.1.
- **Sound and speech:** new **Say instead** (speak other words than the text), **Count down from** 3 to 10, and **Speak at: Before 0** with the seconds to speak early. An alert shows early enough for its whole count.
- **Import reminders (Timeline):** paste a Timeline Reminders export, one boss or many, into your own Timeline reminders. Lines are matched to you by name, class, spec, role, melee or ranged, and raid group. Each boss lists every line, yours ticked, and you can tick other players' lines to import them too. Spell icons, speech, countdowns and circle or text display carry over.
- **Healer CDs:** drag a healer's name to move their whole block, or a spell to reorder it. The order is kept per boss and goes to the raid with Push note.
- **Healer slots:** plan a healer by spec before you know who plays it, with spec words in notes such as RestoDruid2.
- **Push note also shares your roster:** raiders' Raid Groups and Late Tracker use the lead's active layout. The group leader's own layout is never replaced.
- **Notes:** an assignment with a raid marker in its label, such as "Soak Ghost at {cross}: Name", can be edited and dragged in the note editor. "melee" and "ranged" lines now include tanks and melee healers.
- **Timeline:** your own note flags are blue, with their own size setting (Personal note size), and your reminders show their colour and a bar for how long before 0 they show.
- **Pace:** pace bars are named for their boss.

## 1.2.2 (2026-10-30)

- **Raid marker icons in notes:** {cross}, {skull}, {star}, {rt1} to {rt8} and the other marker names now show as icons wherever a note is shown: the note windows, the Raid Notes page, the note editor's preview and note alerts. The edit boxes and anything sent to chat stay as plain text.
- **Mech Alerts fix:** switching between Special and Mechanics no longer draws both lists on top of each other or throws a Lua error.

## 1.2.1 (2026-10-30)

- **Previews by section:** every page with something on screen has its own preview button, plus one per display, so you can move just the alerts, just the note windows or just the pace window. The title bar's Previews still shows everything.
- **Debuff lists** (new special alert): shows who has a debuff in columns by raid group, with your own colours, sides and bar size. First up: Grasping Fangs on Ula'tek. Tick it under Mech Alerts > Special.
- **Mech Alerts:** special alerts use the same tabs as mechanics (When, Who, Looks, Sound and speech, Shield bar, Markers).
- **Note editor:** Push note saves and shares in one click; Remove assignment takes an assignment out, with its blank line. New assignments keep the note's format: short names, spaces between them, a blank line before.
- **Interrupts:** every kick number shows on the plates by default (yours still stands out).
- **Timeline:** Review shows "Deaths from the last (N) pulls"; click the number to change it. Time visible, Fit and Play are gone from Review (right-click the time axis to fit the fight; Rehearse plays). Settings has no Rows block, and the Advanced tab is gone.
- **Main window:** a thinner menu scroll bar and wider menu buttons.

## 1.2.0 (2026-10-29)

- **Assignments:** build soaks, sides and other assignments on the new Assign tab in Mech Alerts, or with Add assignment in the note editor. Drag players onto rows; each row gets timers on the casts it is on, in the boss's raid note. A pasted note's group list can become one too.
- **Interrupts** (new, optional): numbers above a boss's adds by kick order, a heads-up before your kick, and a kick list the raid leader shares. Drag players into each group's row; the list is written to the raid note as Kick order, and dragging there updates Interrupts too. Twin Fangs and The Coiled Altar to start, and leaders can make setups for any boss. Off by default: tick Enable Interrupts under General Settings.
- **Addon check** (General Settings): who in the group runs CRT, which version, and which modules they have on. Raiders on older versions show their version. Announce posts who is missing or behind, and a click on a row whispers them.
- **Mech Alerts:** Save as Raid note puts an alert in the boss's raid note for everyone; For takes several roles; the settings sit on tabs (When, Looks, Sound and speech, Shield bar); Show from is now Duration.
- **Shield bars:** a bar for a boss's shield on alerts and note lines (`shield:`), with the last pull's shield times.
- **Raid Notes:** Import/New saves any text as a note and picks the boss when the text doesn't name one.
- **Heroic timelines** for seven bosses, including the Heroic Coiled Altar.
- **Teams:** look-alike team names are caught, and Merge team joins two.
- **Classic theme:** menu headers get a steel border.

## 1.1.5 (2026-10-27)

- **Team raids:** pick tonight's team (Team, Pug or your own) instead of the Running CRT slider. The raid leader's Push to raid sets it for every CRT user in the raid.
- **New raid group popup:** the leader is asked Use Loot Master? and which team. Raiders are asked which team when the leader hasn't set one.
- **Season Stats:** a Team filter (All, Team, Pug and your teams). Raid Finder and party pulls count only in All.
- **Remove team:** deletes a team and its Season Stats, after two warnings.

## 1.1.4 (2026-10-25)

- **Placement** (new): move, nudge, centre and anchor every movable element from its gear.
- **Select Anchor:** click any frame on screen, like your unit frame, to anchor to it.
- **Share alerts:** export and import Mech Alerts and special alerts as a code.
- **Impact ticks:** fill-up bars with tick marks on any mechanic.
- **Special alerts:** your own Show from, icons, roles and pre-pull alerts.
- **Test buttons:** play around the first cast and read Stop while running.
- **Timeline:** deaths as spec icons, drag to zoom, and a larger pop-out.
- **Healer CDs:** hover a row and click to place a cooldown.
- **Raid Notes:** timer lines move with their assignment line.
- **Loot Master:** My Loot card and /crt loot; raiders always see the boss's loot.
- **Gear Checker:** Extra filters for upgrades, item level, enchants and empty slots.
- **Window opacity:** sets each window's background.
- **Themes:** warning colours contrast with each theme.
- **Default places:** tidier starting spots for the alert areas.
- **Midnight Season 2:** three-raid route and more upgrade track IDs.
- **Fixes:** Loot History duplicates, Extra filters closing, Raid Notes Send to row.

## 1.1.3 (2026-10-24)

- **Season Stats** (new, under Modules): pulls, wipes, kills, first and best kill per boss, your repair bill and the raid's repair costs, and a reflection for each boss.
- **Team raids:** a raid counts as your team when 75% of it runs CRT (adjustable). Season Stats keeps team and all raids apart; Tattlebot and the Late Tracker record only team raids by default.
- **Healer CDs** (Timeline pop-out): each healer's major cooldowns under the boss's abilities, in class colours. Healers can move their own cooldowns and send them to the raid lead; right-click a healer to show or hide rows. Set role on Raid Groups.
- **Timeline:** drag across the time bar (or Ctrl+drag) to zoom, Fit to zoom back out; click a recent pull to show its deaths, with a bold Kill or Wipe line.
- **Ability tooltips:** hover an ability on the Timeline, Mech Alerts or Season Stats to read its Encounter Journal notes.
- **Mech Alerts:** a Special tab for boss-specific alerts.
- **Raid Notes:** History keeps your last 5 versions with Compare and Restore. Note callout/assignments has its own settings (size, font, text to speech); Texts is now Critical alerts text.
- **Debuffs:** optional tooltips on hover.
- **Loot Master:** session buttons grey out for players who can't run loot.
- **Menu:** General, Bosses, Raid Admin, Modules.
- **What's new:** a short list like this appears once after an update; /crt whatsnew shows it again.
- **Season 2:** The Lost Explorers' ability timeline has its types, and the class cooldown list is updated for patch 12.0.

## 1.1.2 (2026-10-23)

- **Menu:** the side menu is in four groups with headers: General, Raid Admin, Bosses and Modules.
- **Requests** (new page under Modules): ask the raid who needs an item, like a Vantus rune or a flask. Raiders answer with a popup, and Trade 1 hands one to each player who needs one.
- **Help icons:** every (?) sits just right of what it explains, on every page.
- **Tooltips:** choose where CRT tooltips open: on their own side (the default), at a spot you click around the window, at the game's tooltip spot, or following the cursor. Loot History, Loot Master and the Timeline can each have their own setting.
- **Profiles:** Export settings only, for sharing your setup with raiders: no notes, layouts or history, and nothing personal like chat output. Import shows what will change first, keeps a backup, and has Undo.
- **Invites:** Invite missing on Raid Groups, and click a player who isn't here on the Late Tracker to invite them. Each player moves into their group when they join, after combat if needed.
- **Loot Master:**
  - Test boss kill holds test loot on the Tonight tab like a real kill; Start session gives it out.
  - End session asks first; real items still waiting go back to the Held boss loot list.
  - Add item from your bags: drag or shift-click any item you can still trade, one copy per drag.
  - Flasks, potions and other items you don't wear are open to every raider.
  - CRT Looting stays on through a /reload, and the Boss loot list is kept for the whole raid with each item's 2-hour trade time.
  - Items outside the raid leader's loot filter get a normal roll.
  - Trades put in exactly one copy and never leave an item on your cursor.
- **Debuffs:** an Ignore these debuffs list: add a spell ID, or right-click a debuff out of combat. The game only lets addons hide some debuffs on you, and the list says which.
- **Mech Alerts:** alerts are saved for Normal/Heroic or Mythic. Old "Any" alerts now show in both.
- **Raid Notes:**
  - The note editor can pick its players from the group, the invite list or a Raid Groups layout.
  - "Demon Hunter" and "Death Knight" are one class everywhere, and an assignment line naming your class counts as yours.
  - The Timers window no longer stutters on large notes during a pull.
  - The note windows no longer show outside a raid by default.
- **Markers:** marker macros on Raid Notes (make, update, drag to your bars), a freeform marker canvas, and marker displays for Sszorak and Nek'zali.
- **Timeline:** Export Abilities works for raids older than Warlords of Draenor.
- **Your own sounds** now play only from the CowfeeRaidTools_Media companion addon.
- **Fixes:** the Raid Groups name picker opens in front, and the ready check consumables bar draws on top.

## 1.1.2 beta 2 (2026-10-23)

- **Requests** (new page under Modules): ask the raid who needs an item, like a Vantus rune or a flask. Raiders answer with a popup, and Trade 1 hands one to each player who needs one.
- **Loot Master:**
  - End session asks before ending everything; real items still waiting go back to the Held boss loot list.
  - Add item from your bags: drag or shift-click any item you can still trade onto the Tonight tab, one copy per drag.
  - Flasks, potions and other items you don't wear are open to every raider.
  - Trades put in exactly one copy and never leave an item on your cursor.
- **Tooltips:**
  - Click where tooltips open, on a picker around the window, or let each open on its own side (the default).
  - A picked spot sits outside the edge of the window you're in, or of a popped-out page.
  - Loot History, Loot Master (with its item tabs) and the Timeline can each have their own setting.
- **Raid Notes:** the Timers window no longer stutters on large notes during a pull.
- **Menu:** spacing tightened so every page fits.

## 1.1.2 beta 1 (2026-10-22)

- **Menu:** the side menu is in four groups with headers: General, Raid Admin, Bosses and Modules.
- **Help icons:** every (?) sits just right of what it explains, on every page.
- **Tooltip position** (General Settings > Appearance): show CRT tooltips next to what you hover, or at the game's own tooltip spot.
- **Profiles:** Export settings only, for sharing your setup with raiders: no notes, layouts or history, and nothing personal like chat output. Import shows what will change first, keeps a backup, and has Undo.
- **Invites:** Invite missing on Raid Groups, and click a player who isn't here on the Late Tracker to invite them. Each player moves into their group when they join, after combat if needed.
- **Loot Master:**
  - Test boss kill holds test loot on the Tonight tab like a real kill; Start session gives it out.
  - CRT Looting stays on through a /reload.
  - The Boss loot list is kept for the whole raid, with each item's 2-hour trade time.
  - Items outside the raid leader's loot filter get a normal roll.
- **Mech Alerts:** alerts are saved for Normal/Heroic or Mythic. Old "Any" alerts now show in both.
- **Raid Notes:**
  - The note editor can pick its players from the group, the invite list or a Raid Groups layout.
  - "Demon Hunter" and "Death Knight" are one class everywhere.
  - An assignment line naming your class counts as yours.
  - The note windows no longer show outside a raid by default.
- **Markers:** marker macros on Raid Notes (make, update, drag to your bars), a freeform marker canvas, and marker displays for Sszorak and Nek'zali.
- **Timeline:** Export Abilities works for raids older than Warlords of Draenor.
- **Your own sounds** now play only from the CowfeeRaidTools_Media companion addon.
- **Fixes:** the Raid Groups name picker opens in front, and the ready check consumables bar draws on top.

## 1.1.1 (2026-10-21)

- **Gear Checker** (new page): every raider's gear, gems, enchants and upgrade tracks, with filters, issue tooltips and a right-click to send issues to chat. Pop it out into its own window.
- **Alert timeline** (new alert area): icons slide down a line to a NOW effect, with many look options. Standalone by default, or add your alerts to the game's boss timeline, or replace it.
- **Alerts:** every alert takes its ability's type colour (custom colours behind a checkbox), bars name the type, and bars get spacing and border settings.
- **One source for boss timers:** Mech Alerts, the Timeline, rehearsals and alerts all use the same casts. Mech Alerts lists the timeline's abilities in their type colours.
- **Rehearsal:** one continuous countdown from Next up to the cast bar, with up to three cast bars.
- **Raid Notes:** notes show rendered with class-coloured names and spell icons (click to edit the raw text), and a pop-out editor to drag names onto assignment lines and the invite list.
- **Loot Master:** the raider popup looks like the game's loot roll frame; the gear column shows your full equipped items.
- **Debuffs:** shown everywhere, a new icon look, a muted swipe, and grow left or right.
- **Ready Check:** your bar sits under the game's ready check window; Close for the raid leader only.
- **Themes:** one heading, good, warning and bad colour per theme, themed scroll bars and a menu divider.

## 1.1.0 (2026-10-20)

- CRT Looting passes for real: while it's on, raiders' boss rolls are passed as soon as the loot window shows, and chat says what happened.
- The raid leader's CRT rolls Need (or Greed or Transmog) and a Boss loot window lists each item and who won it; tick the items and click Start session.
- Loot Master: choose where item tooltips open (Item tooltip on the Settings tab).
- The Timeline pop-out uses the game's window art in Default: Blizzard, and the clicked window comes to the front.

## 1.0.0 (2026-10-20)

The first full release. Everything Cowfee Raid Tools does:

- **Raid Groups:** save raid layouts of 8 groups, edit them, import a layout or a pasted list of names, and move the live raid into one with a click.
- **Ready Check:** your own consumables bar on every ready check, a raid report of food, flasks, runes and raid buffs, and a leader window with every player's answer, consumables, buffs and durability.
- **Debuffs:** a movable panel for the boss debuffs on you in combat, with dispel-coloured borders and glow, a preview, and size and spacing settings.
- **Raid Notes:** boss notes with timers from the pull, shared by the raid leader; timer, assignment and personal note windows; your own reminders; alerts as icons, texts, bars and circles with text to speech; a show outside of raid setting.
- **Timeline:** every raid boss pull saved and drawn as a timeline with deaths; reference ability timelines with phases (Nek'zali, Nymrissa Wavecaller and Kith'ix on Mythic); a rehearsal mode that plays your alerts without pulling.
- **Pace:** where each boss's health should be through the fight, with AHEAD or BEHIND in the pull, and plans the leader can share.
- **Late Tracker:** raid days and a start time, a clock for anyone missing, and a history of every night.
- **Tattlebot:** who took damage from avoidable boss mechanics, per pull and per night, posted to chat or exported for Discord.
- **Loot History:** boss loot recorded, matched to RCLootCouncil's awards, listed and exported.
- **Loot Master:** raider popups with your response buttons, a looter window with sortable columns and Raider Score, automatic Transmog answers for items a raider can't use, Sync Master Loot for officers, a loot filter, and CRT Looting on or off for the raid.
- **Quality of Life:** a low-health banner.
- **Looks:** four themes from the title bar (Default: Blizzard, Blackout: Midnight, Blackout: Nitro and Beanworks: Cowfee), with modern sliders, checkboxes and help icons.
- **General Settings:** window scale and opacity, fonts and text size, window layers, sound channel, minimap button and profiles.
