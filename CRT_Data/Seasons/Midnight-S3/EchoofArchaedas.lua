local ADDON, CRT = ...

-- Echo of Archaedas: Midnight Season 3 Timeline reference roster, transcribed from Alex's Encounter Journal export.
CRT.Bosses:Register({
    encounterID = 3546,
    name = "Echo of Archaedas",
    season = "midnight-s3",
    references = {
        [[
Boss: Echo of Archaedas
Difficulty: Heroic
Encounter: 3546
Length: 7:30
# Times from the planner (HC, 2026-12-18); bars and leads estimated from its timeline. A red line sits at about 6:59 (enrage?).
# From the Encounter Journal. Add each ability's times after its colon, as m:ss or seconds: 0:02, 1:17
# A Phase line with no time yet is the stage's start to fill in: Phase: P1.5 3:17 (Intermission: ...)
The Dark Eclipse [spell 1317303] [section 37441]:
# Stage One: The Titans' Will
Lockdown [spell 1321568] [section 37528] (type dodge, lead 5): 0:12, 1:15, 2:18
Lockdown Network [spell 1319895] [section 37527]:
Unauthorized Access [spell 1326106] [section 37446]:
Purging Protocol [spell 1333946] [section 37963]:
Deploy Constructs [spell 1321060] [section 37555]: 0:40, 1:43, 2:46
Projected Plating [spell 1321071] [section 37761]:
Titanic Resonance [spell 1319665] [section 37560]:
Corruption Overload [spell 1323334] [section 37556] (tags healer):
Reverberating Slams [spell 1331541] [section 37782] (type raid, tags dps): 0:51, 1:07, 1:55, 2:10, 2:58, 3:13, 3:29
Neutralizing Shield [spell 1334568] [section 37964] (tags tank):
Neutralization [spell 1334571] [section 37965] (tags dps):
# Stage One: The Titans' Will
Containment [spell 1326841] [section 37750]: 0:42, 1:45, 2:48
Defense Matrix [spell 1326870] [section 37749]:
Extermination Beam [spell 1326892] [section 37751] (tags healer):
Titanic Barrage [spell 1319739] [section 37882]:
Forging Strike [spell 1317329] [section 37444]: 0:27, 0:59, 1:30, 2:02, 2:33, 3:05, 3:20
Replication Circuit [spell 1329402] [section 37853]:
Fractured Will [spell 1329815] [section 37879]:
Directive: Whirlwind [spell 1322317] [section 37463] (type dodge, lead 3): 0:53, 1:40, 2:27, 3:14
Directive: Bulwark [spell 1318179] [section 37517]:
Void Convulsions [spell 1327328] [section 37779] (type raid): 0:19+8, 0:48+8, 1:22+8, 1:51+8, 2:25+8, 2:54+8
Resonance of the Worldsoul [spell 1325973] [section 37741] (type heavydot, tags dps): 0:02+209
Phase: P1.5 3:31 (Intermission: Meltdown)
Malevolent Upload [spell 1329135] [section 37967]: 3:33, 3:41, 3:49, 3:57, 4:05, 4:13
Overwrite [spell 1326117] [section 37561] (tags tank):
Mainframe Component [spell 1324619] [section 37559]:
Runaway Meltdown [spell 1325471] [section 37725] (type heavydot): 3:34
Core Discharge [spell 1321042] [section 37510] (type raid): 4:17
Dark Lightning [spell 1325258] [section 37726]: 3:36, 3:46, 3:56, 4:06, 4:16
Whispers of the Worldsoul [spell 1326588] [section 37747] (type heavydot, tags dps): 3:31+45
Phase: P2 4:16 (Stage Two: Totality)
Totality [spell 1324139] [section 37856] (type raid): 4:21
Eclipsed Verdict [spell 1318047] [section 37460] (lead 3): 4:39, 5:09, 5:39, 6:09, 6:39
Null Fracture [spell 1323491] [section 37763]:
Corrupted Mass [spell 1323561] [section 37728] (type raid heavydot): 4:46+14, 5:16+14, 5:46+14, 6:16+14, 6:46+14
Corruption [spell 1323705] [section 37729] (tags dps):
Darkened Cosmos [spell 1330345] [section 37881] (type spread): 4:49, 5:19, 5:49, 6:19, 6:49
Umbral Constellation [spell 1330971] [section 37968] (tags healer):
Directive: Eradicate [spell 1333721] [section 37927] (type dodge): 4:45, 5:15, 5:35, 6:01, 6:31, 6:50
Whispers of the Worldsoul [spell 1326588] [section 37748] (type heavydot, tags dps): 4:16
        ]],
        [[
Boss: Echo of Archaedas
Difficulty: Mythic
Encounter: 3546
# From the Encounter Journal. Add each ability's times after its colon, as m:ss or seconds: 0:02, 1:17
# A Phase line with no time yet is the stage's start to fill in: Phase: P1.5 3:17 (Intermission: ...)
The Dark Eclipse [spell 1317303] [section 37441]:
# Stage One: The Titans' Will
Lockdown [spell 1321568] [section 37528]:
Lockdown Network [spell 1319895] [section 37527]:
Unauthorized Access [spell 1326106] [section 37446]:
Purging Protocol [spell 1333946] [section 37963]:
Deploy Constructs [spell 1321060] [section 37555]:
Projected Plating [spell 1321071] [section 37761]:
Phase: P2 (Worldcore Warder)
Titanic Resonance [spell 1319665] [section 37560]:
Corruption Overload [spell 1323334] [section 37556] (tags healer):
Reverberating Slams [spell 1331541] [section 37782] (tags dps):
Neutralizing Shield [spell 1334568] [section 37964] (tags tank):
Neutralization [spell 1334571] [section 37965] (tags dps):
# Stage One: The Titans' Will
Containment [spell 1326841] [section 37750]:
Defense Matrix [spell 1326870] [section 37749]:
Extermination Beam [spell 1326892] [section 37751] (tags healer):
Titanic Barrage [spell 1319739] [section 37882]:
Forging Strike [spell 1317329] [section 37444]:
Replication Circuit [spell 1329402] [section 37853]:
Fractured Will [spell 1329815] [section 37879]:
Directive: Whirlwind [spell 1322317] [section 37463]:
Directive: Bulwark [spell 1318179] [section 37517]:
Void Convulsions [spell 1327328] [section 37779]:
Resonance of the Worldsoul [spell 1325973] [section 37741] (tags dps):
Phase: P2.5 (Intermission: Meltdown)
Malevolent Upload [spell 1329135] [section 37967]:
Overwrite [spell 1326117] [section 37561] (tags tank):
Mainframe Component [spell 1324619] [section 37559]:
Runaway Meltdown [spell 1325471] [section 37725]:
Core Discharge [spell 1321042] [section 37510]:
Dark Lightning [spell 1325258] [section 37726]:
Whispers of the Worldsoul [spell 1326588] [section 37747] (tags dps):
Phase: P3 (Stage Two: Totality)
Totality [spell 1324139] [section 37856]:
Eclipsed Verdict [spell 1318047] [section 37460]:
Null Fracture [spell 1323491] [section 37763]:
Corrupted Mass [spell 1323561] [section 37728]:
Corruption [spell 1323705] [section 37729] (tags dps):
Darkened Cosmos [spell 1330345] [section 37881]:
Umbral Constellation [spell 1330971] [section 37968] (tags healer):
Directive: Eradicate [spell 1333721] [section 37927]:
Whispers of the Worldsoul [spell 1326588] [section 37748] (tags dps):
        ]]
    },
})
