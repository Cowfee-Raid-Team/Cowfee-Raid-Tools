local ADDON, CRT = ...

-- What's new (WhatsNew.lua): one entry per release, newest first, written at release time beside CHANGELOG.md's
-- entry. lines: at most 5 one-line items, each under 60 characters, written for players; more: how many smaller
-- changes the changelog has beyond them ("and N smaller fixes"). Never name another addon except an integration.
-- CRT_Dev/Tests/run_whatsnew.js checks every entry.
CRT.WhatsNewData = {
    {
        version = "1.12.0",
        lines = {
            "New theme: Slate: Teal",
            "Plans start on a raid night, not just a week",
            "Colour by plan: green or red by pull count",
            "Requests is optional; Welcome tools for leads",
            "Your season counts weeks from the season start",
        },
        more = 4,
    },
    {
        version = "1.11.0",
        lines = {
            "Marker bar: target and world markers to click",
            "Marker bar look: labels, size, spacing, fade",
            "Previews: Tab through elements, arrows nudge",
        },
        more = 0,
    },
    {
        version = "1.10.0",
        lines = {
            "Progression: plan your raid's season boss by boss",
            "Recap cards to share your team's season",
            "Off nights, extra nights and first kills by hand",
            "Your season by team, plus All characters",
            "Team filters across Loot, Late, Tattlebot, Timeline",
        },
        more = 3,
    },
    {
        version = "1.9.0",
        lines = {
            "Export your Season Stats as text",
            "Delete a finished season yourself, with Undo",
            "Season 3 Heroic timelines for seven bosses",
        },
        more = 0,
    },
    {
        version = "1.8.0",
        lines = {
            "Your season: item level week by week",
            "Effort vs luck, with boss and dungeon counts",
        },
        more = 1,
    },
    {
        version = "1.7.0",
        lines = {
            "Ready check reminders from the raid note",
            "Leader view: who saw their reminders",
            "Ready check lines read cleanly in the editor",
            "Undo now shows above the window",
        },
        more = 0,
    },
    {
        version = "1.6.1",
        lines = {
            "No more Lua error from the debuff panel",
        },
        more = 0,
    },
    {
        version = "1.6.0",
        lines = {
            "Season 3 is ready: pick it on Start here",
            "Share your reminders: export or send them",
            "Left, Center or Right text alignment",
            "A CRT button in the Escape menu",
            "CRT Looting no longer asks twice in a raid",
        },
        more = 2,
    },
    {
        version = "1.6.0-beta3",
        lines = {
            "Share your reminders: export or send them",
            "Left, Center or Right text alignment",
            "Note window times follow the alignment",
            "Alert editor Export opens on top",
        },
        more = 0,
    },
    {
        version = "1.6.0-beta2",
        lines = {
            "CRT Looting no longer asks twice in a raid",
        },
        more = 0,
    },
    {
        version = "1.6.0-beta1",
        lines = {
            "Season 3 is ready: pick it on Start here",
            "Every season stays loaded side by side",
            "A CRT button in the Escape menu",
            "Ability names can contain a colon",
        },
        more = 0,
    },
    {
        version = "1.5.1",
        lines = {
            "A header with the addon's name and version",
            "Shared names no longer take the wrong class colour",
        },
        more = 0,
    },
    {
        version = "1.5.0",
        lines = {
            "Start here and a Welcome for new players",
            "What's on: switch any display, sound or voice",
            "Undo for removes, and in the note editor",
            "Greyed-out settings say why",
            "Buttons and text fit at every text size",
        },
        more = 3,
    },
    {
        version = "1.4.9",
        lines = {
            "Player names show without realms",
            "Late Tracker keeps its own realm setting",
        },
        more = 0,
    },
    {
        version = "1.4.8",
        lines = {
            "Timeline: crisp death rings and skulls",
            "Ready checks no longer build up memory",
        },
        more = 0,
    },
    {
        version = "1.4.7",
        lines = {
            "Note editor: delete leftover and selected lines",
            "Note check flags stale lines, with Remove",
            "Make all turns every list into a block",
            "Healer CDs: Duplicate, Reassign or Clear a healer",
            "Ignored Timeline mechanics play no alerts",
        },
        more = 3,
    },
    {
        version = "1.4.6",
        lines = {
            "Interrupts: a Macros tab for target markers",
            "Click a macro to make it, click again to remove",
            "Quality of Life: automatic combat logging",
            "Advanced Combat Logging turns on with it",
        },
        more = 0,
    },
    {
        version = "1.4.5",
        lines = {
            "Voice dropdown on Alert Settings",
            "15 new spoken boss callouts",
            "Test speech says Cowfee Raid Tools",
        },
        more = 0,
    },
    {
        version = "1.4.4",
        lines = {
            "Coiled Altar: phase 2 starts when Malacrass joins",
            "Eternal Nightfall shield bar runs 17 seconds",
        },
        more = 0,
    },
    {
        version = "1.4.3",
        lines = {
            "Notes no longer write server names",
            "Raid Groups and invites keep Name-Server",
        },
        more = 0,
    },
    {
        version = "1.4.2",
        lines = {
            "Interrupts: marker kick numbers show again",
            "Raid marker icons in assignment row labels",
            "Update block: refresh an assignment from a paste",
            "Wishlists: pick any Raid Groups layout",
            "Late Tracker export with Discord headings",
        },
        more = 0,
    },
    {
        version = "1.4.1",
        lines = {
            "Battle res icon in any combat, anywhere",
            "Battle res icon: Only in a group option",
            "Battle res icon dims when there are no charges",
        },
        more = 0,
    },
    {
        version = "1.4.0",
        lines = {
            "Loot wishlists from the Adventure Guide",
            "Wishlists tab: guild-synced, three views",
            "Raid Groups: four new ways to sort",
            "Battle res icon with charges and timer",
            "Assignment highlights: Added, Removed, Moved",
        },
        more = 4,
    },
    {
        version = "1.3.5",
        lines = {
            "Ready check window: background opacity slider",
            "Ready check window: show or hide the border",
            "Ready check title centred, Player heading",
            "Interrupts: Players from, Search and group chips",
            "Pace bars named for each boss, not boss1",
        },
        more = 0,
    },
    {
        version = "1.2.0",
        lines = {
            "Assign tab: soaks and sides with timers",
            "Interrupts: kick numbers over a boss's adds",
            "Drag kickers in the note's Kick order",
            "Addon check: who runs CRT and which version",
            "Mech Alerts: save an alert into the raid note",
        },
        more = 5,
    },
    {
        version = "1.1.5",
        lines = {
            "Pick tonight's team: Team, Pug or your own",
            "Raid leaders push the team to the whole raid",
            "New raid group popup: Loot Master and team",
            "Season Stats: filter pulls by team",
            "Remove a team and its stats, after two warnings",
        },
        more = 0,
    },
    {
        version = "1.1.4",
        lines = {
            "Placement: move, centre and anchor every element",
            "Select Anchor: click your unit frame to anchor to it",
            "Share Mech Alerts and special alerts as a code",
            "Impact ticks and fill-up bars on any mechanic",
            "My Loot card and /crt loot open your roll window",
        },
        more = 11,
    },
    {
        version = "1.1.3",
        lines = {
            "Season Stats: kills, wipes and repair costs per boss",
            "Healer CDs view in the Timeline pop-out",
            "Drag the Timeline's time bar to zoom in",
            "Hover any ability for its Journal notes",
            "Raid note History: compare and restore",
        },
        more = 8,
    },
    {
        version = "1.1.2",
        lines = {
            "Requests: ask the raid who needs a rune or a flask",
            "Export settings only: share your setup with raiders",
            "Invite missing players from Raid Groups or Late Tracker",
            "Loot Master: add items from your bags, safer trades",
            "Markers: marker macros and a freeform marker canvas",
        },
        more = 18,
    },
}
