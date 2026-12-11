local ADDON, CRT = ...

-- Midnight Season 3: The Worldcore.
CRT.Bosses:Season({
    key = "midnight-s3",
    name = "Midnight Season 3",
    expansion = "Midnight",
    order = 2,
    current = false,
    raids = { { key = "midnight-s3-worldcore", name = "The Worldcore", bosses = {
        3540, -- Azhemoth
        3541, -- Keth'rezar, Oblivion's Grasp
        3542, -- Forgewatcher Eccutus
        3543, -- Vixilath
        3545, -- Gemellus Prime
        3544, -- The Oracle
        3546, -- Echo of Archaedas
        3547, -- Xal'atath
    } } },
})
