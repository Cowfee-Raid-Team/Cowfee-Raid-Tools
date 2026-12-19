local ADDON, CRT = ...

-- Midnight Season 2: one file per boss in this folder, each a CRT.Bosses:Register call (see
-- Bosses/Registry.lua for the fields). A new season gets a folder of its own, its own Season.lua with
-- current = true, and this one's current set to false.

CRT.Bosses:Season({
    key = "midnight-s2",
    name = "Midnight Season 2",
    expansion = "Midnight",
    order = 1,
    current = true,
    -- The season's first reset day in each region (Bosses:SeasonStart): launch on the US Tuesday reset, EU the next
    -- day. Alex, 2026-12-18.
    starts = { us = "2026-08-18", eu = "2026-08-19" },
    -- The raid progression route: the raids in order, each with its bosses in order. Every boss list
    -- in the addon follows it (CRT.Bosses:Route). Set it with Boss order on the Development page, then
    -- paste its Export here. The progression order and the three raids are Alex's, from 2026-10-17 and
    -- 2026-10-24 (his /crt dev bosses Export).
    raids = {
        {
            key = "midnight-s2",
            name = "The Venomous Abyss",
            bosses = {
                3470, -- Nek'zali the Soulcoiler
                3497, -- The Lost Explorers
                3445, -- Entombed Sentinels
                3455, -- Vashnik the Malignant
                3420, -- Sszorak
                3421, -- The Twin Fangs
                3429, -- The Coiled Altar
                3492, -- Ula'tek
            },
        },
        {
            key = "midnight-s2-raid2",
            -- left out of Season Stats > Progression: its boss doesn't count toward the season's Cutting Edge
            -- (Alex, 2026-12-18); the Timeline, the Raid tab, alerts and notes keep it
            progression = false,
            name = "The Tidebound Grotto",
            bosses = {
                3379, -- Nymrissa Wavecaller
            },
        },
        {
            key = "midnight-s2-raid3",
            -- left out of Season Stats > Progression: its boss doesn't count toward the season's Cutting Edge
            -- (Alex, 2026-12-18); the Timeline, the Raid tab, alerts and notes keep it
            progression = false,
            name = "The Unbinding of Kithi'ix",
            bosses = {
                3513, -- Kith'ix
            },
        },
    },
    -- The season's other data has a file per topic in this folder (Bosses:SeasonData): GearChecks.lua, Tracks.lua.
})
