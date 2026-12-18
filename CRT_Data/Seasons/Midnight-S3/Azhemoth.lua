local ADDON, CRT = ...

-- Azhemoth: Midnight Season 3 Timeline reference roster, transcribed from Alex's Encounter Journal export.
CRT.Bosses:Register({
    encounterID = 3540,
    name = "Azhemoth",
    season = "midnight-s3",
    references = {
        [[
Boss: Azhemoth
Difficulty: Mythic
Encounter: 3540
# From the Encounter Journal. Add each ability's times after its colon, as m:ss or seconds: 0:02, 1:17
# A Phase line with no time yet is the stage's start to fill in: Phase: P1.5 3:17 (Intermission: ...)
# Stage One: Crystalline Assault
Crystalline Sling [spell 1308551] [section 35874]:
Crystalline Impact [spell 1310225] [section 37102]:
Crystalline Tremor [spell 1308609] [section 37103]:
Crystalline Collision [spell 1310229] [section 37104] (tags healer):
Splintering Shield [spell 1328249] [section 37843]:
Explode [spell 1328247] [section 37844]:
Rupturing Spikes [spell 1310958] [section 37105]:
Fractured Earth [spell 1310268] [section 37106]:
Earthfracture Stomp [spell 1310265] [section 37107] (tags dps):
Crystalline Rebound [spell 1308615] [section 37109]:
Bonecrumble Slam [spell 1313406] [section 37111] (tags tank):
Phase: P2 (Unbound Azerite)
Crystalized Crust [spell 1309281] [section 37114]:
Resonant Bond [spell 1309209] [section 37115]:
Amplified Resonance [spell 1309212] [section 37116]:
Unbound Echoes [spell 1329348] [section 37877]:
Pulsing Core [spell 1315882] [section 37430]:
Radiant Blast [spell 1309207] [section 37117]:
Phase: P3 (Stage Two: Skybound Radiance)
Fixate [spell 1313460] [section 37119]:
Jagged Fists [spell 1327918] [section 37793]:
Radiant Deluge [spell 1327518] [section 37120]:
Shattering Descent [spell 1311557] [section 37121]:
Crumbled Azerite [spell 1315453] [section 37122]:
Aerial Aegis [spell 1311489] [section 37792]:
        ]],
        [[
Boss: Azhemoth
Difficulty: Heroic
Encounter: 3540
Length: 10:15
# Times from the planner (HC, 2026-12-18). Brilliant Ascent (not in the Journal) at 1:49, 4:44, 7:46. Radiant Deluge 5:21 is the planner's 5:20.5.
# From the Encounter Journal. Add each ability's times after its colon, as m:ss or seconds: 0:02, 1:17
# A Phase line with no time yet is the stage's start to fill in: Phase: P1.5 3:17 (Intermission: ...)
Phase: P1 (Crystalline Assault)
Crystalline Sling [spell 1308551] [section 35874] (type dodge, lead 8): 0:24, 0:56, 1:28, 3:19, 3:51, 4:23, 6:21, 6:53, 7:25, 9:35, 10:07
Crystalline Impact [spell 1310225] [section 37102]:
Crystalline Tremor [spell 1308609] [section 37103] (type raid): 0:26, 0:58, 1:30, 3:22, 3:54, 4:26, 6:23, 6:55, 7:27, 9:38, 10:10
Crystalline Collision [spell 1310229] [section 37104] (tags healer):
Rupturing Spikes [spell 1310958] [section 37105]: 0:28, 1:00, 1:32, 3:23, 3:55, 4:27, 6:25, 6:57, 7:29, 9:40, 10:12
Fractured Earth [spell 1310268] [section 37106]:
Earthfracture Stomp [spell 1310265] [section 37107] (type raid heavydot, tags dps): 0:12, 0:44, 1:16, 3:07, 3:39, 4:11, 6:09, 6:41, 7:13, 9:23, 9:56
Crystalline Rebound [spell 1308615] [section 37109] (type raid): 1:38, 4:33, 7:35
Bonecrumble Slam [spell 1313406] [section 37111] (tags tank): 0:04, 0:36, 1:08, 3:00, 3:32, 4:04, 6:01, 6:33, 7:05, 9:16, 9:48
Phase: P1.5 1:49 (Skybound Radiance)
Phase: P2 2:40 (Crystalline Assault)
Phase: P2.5 4:44 (Skybound Radiance)
Phase: P3 5:42 (Crystalline Assault)
Phase: P3.5 7:46 (Skybound Radiance)
Phase: P4 8:56 (Crystalline Assault)
Crystalized Crust [spell 1309281] [section 37114]:
Resonant Bond [spell 1309209] [section 37115]:
Amplified Resonance [spell 1309212] [section 37116]:
Unbound Echoes [spell 1329348] [section 37877]:
Pulsing Core [spell 1315882] [section 37430] (type heavydot): 1:52+48, 4:47+55, 7:49+67
Radiant Blast [spell 1309207] [section 37117]:
# Stage Two: Skybound Radiance
Fixate [spell 1313460] [section 37119]: 1:49, 4:44, 7:46
Jagged Fists [spell 1327918] [section 37793]:
Radiant Deluge [spell 1327518] [section 37120] (type dodge): 2:04, 2:24, 5:00, 5:21, 8:02, 8:22, 8:42
Shattering Descent [spell 1311557] [section 37121]: 2:40, 5:42, 8:56
Crumbled Azerite [spell 1315453] [section 37122]: 2:42+25, 5:44+25, 8:59+25
Aerial Aegis [spell 1311489] [section 37792]:
        ]],
    },
})
