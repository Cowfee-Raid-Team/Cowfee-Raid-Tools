local ADDON, CRT = ...

-- The Oracle: Midnight Season 3 Timeline reference roster, transcribed from Alex's Encounter Journal export.
CRT.Bosses:Register({
    encounterID = 3544,
    name = "The Oracle",
    season = "midnight-s3",
    references = {
        [[
Boss: The Oracle
Difficulty: Heroic
Encounter: 3544
Length: 10:00
# Times from the planner (HC, 2026-12-18). A red line sits at about 8:30 (enrage?). Not in the Journal: Phantasmal Invocation 0:27, 1:27, 4:55, 6:05, 7:15, 8:25; Shade Invocation 0:48, 1:48, 5:14, 6:24, 7:34; Cosmic Release 4:07; Mind Crush 4:41, 5:51, 7:01, 8:11. Phantasmal Burst 6:09 is the planner's 6:08.5.
# From the Encounter Journal. Add each ability's times after its colon, as m:ss or seconds: 0:02, 1:17
# A Phase line with no time yet is the stage's start to fill in: Phase: P1.5 3:17 (Intermission: ...)
# Stage One: Rift Expanse
Riftshred [spell 1318075] [section 37941] (type raid): 0:08, 0:38, 1:08, 1:38
Black Hole [spell 1318111] [section 37942] (tags healer):
Devour Soul [spell 1317648] [section 37945]:
Phantasmal Burst [spell 1318040] [section 37946]: 0:31, 1:31
Fixate [spell 1326654] [section 37948]:
Consume [spell 1326666] [section 37949] (tags healer):
Cosmic Threads [spell 1316609] [section 37387] (type dodge): 0:19, 1:19
Whispers of Fate [spell 1318264] [section 37936] (type heavydot, tags dps): 0:03
Dark Discharge [spell 1322173] [section 37389] (type raid): 0:15, 0:45, 1:15, 1:45
Dark Remnants [spell 1322183] [section 37584]:
Calamity Foretold [spell 1322333] [section 37390]: 2:06
Annihilation Pulse [spell 1330744] [section 37873]:
Phase: P2 2:06 (Turalyon Simulacrum)
Rally the Light [spell 1322753] [section 37604]: 2:12, 2:32, 2:52
Atonement Strike [spell 1319530] [section 37393]: 2:28, 2:48
Echoes of Atonement [spell 1319534] [section 37663]:
Light's Scars [spell 1319533] [section 37664]:
Light's Hammer [spell 1317592] [section 37394] (type dodge): 2:20, 2:40, 3:00
Future Materialized [spell 1322765] [section 37395] (tags healer):
# Future Sight: Turalyon
Blinding Light [spell 1317550] [section 37397] (type dodge): 2:16, 2:23, 2:36, 2:44, 2:56, 3:03
Commander's Inspiration [spell 1317567] [section 37398] (tags dps): 2:17, 2:37, 2:57
Ardent Leap [spell 1317555] [section 37400]:
Phase: P3 3:14 (Arator Simulacrum)
Hymn of the Forgotten [spell 1321215] [section 37403]: 3:14
Waves of Agony [spell 1320608] [section 37404]:
Future Materialized [spell 1322765] [section 37405] (tags healer):
# Future Sight: Arator
Spirit Convergence [spell 1321085] [section 37408]:
Phase: P4 4:22 (Stage Two: Desolation Strikes)
Desolation Beam [spell 1319578] [section 37414] (type raid, tags healer): 4:22, 5:32, 6:42, 7:52
Mindshatter Assault [spell 1319370] [section 37411] (type raid): 4:48, 5:58, 7:08, 8:18
Shattered Mind [spell 1319387] [section 37412] (tags healer):
Void Mist [spell 1319410] [section 37413]:
Riftshred [spell 1318075] [section 37928] (type raid): 4:34, 5:09, 5:44, 6:19, 6:54, 7:29, 8:04
Black Hole [spell 1318111] [section 37929] (tags healer):
Devour Soul [spell 1317648] [section 37931]:
Phantasmal Burst [spell 1318040] [section 37932]: 4:58, 6:09, 7:18, 8:28
Fixate [spell 1326654] [section 37934]:
Consume [spell 1326666] [section 37935] (tags healer):
Whispers of Fate [spell 1318264] [section 37388] (type heavydot, tags dps): 4:08
        ]],
        [[
Boss: The Oracle
Difficulty: Mythic
Encounter: 3544
# From the Encounter Journal. Add each ability's times after its colon, as m:ss or seconds: 0:02, 1:17
# A Phase line with no time yet is the stage's start to fill in: Phase: P1.5 3:17 (Intermission: ...)
# Stage One: Rift Expanse
Riftshred [spell 1318075] [section 37941]:
Black Hole [spell 1318111] [section 37942] (tags healer):
Devour Soul [spell 1317648] [section 37945]:
Phantasmal Burst [spell 1318040] [section 37946]:
Fixate [spell 1326654] [section 37948]:
Consume [spell 1326666] [section 37949] (tags healer):
Rift-Charged [spell 1334881] [section 37950] (tags healer):
Cosmic Threads [spell 1316609] [section 37387]:
Whispers of Fate [spell 1318264] [section 37936] (tags dps):
Dark Discharge [spell 1322173] [section 37389]:
Dark Remnants [spell 1322183] [section 37584]:
Calamity Foretold [spell 1322333] [section 37390]:
Annihilation Pulse [spell 1330744] [section 37873]:
Phase: P2 (Turalyon Simulacrum)
Rally the Light [spell 1322753] [section 37604]:
Atonement Strike [spell 1319530] [section 37393]:
Echoes of Atonement [spell 1319534] [section 37663]:
Light's Scars [spell 1319533] [section 37664]:
Light's Hammer [spell 1317592] [section 37394]:
Future Materialized [spell 1322765] [section 37395] (tags healer):
Phase: P3 (Future Sight: Turalyon)
Blinding Light [spell 1317550] [section 37397]:
Commander's Inspiration [spell 1317567] [section 37398] (tags dps):
Ardent Leap [spell 1317555] [section 37400]:
Lightforce Barrage [spell 1332539] [section 37897]:
Zealous Blows [spell 1322725] [section 37606]:
Phase: P4 (Arator Simulacrum)
Hymn of the Forgotten [spell 1321215] [section 37403]:
Waves of Agony [spell 1320608] [section 37404]:
Fire of Resentment [spell 1334198] [section 37938]:
Unchecked Resentment [spell 1334231] [section 37939] (tags healer):
Future Materialized [spell 1322765] [section 37405] (tags healer):
Phase: P5 (Future Sight: Arator)
Spirit Convergence [spell 1321085] [section 37408]:
Touch of Emptiness [spell 1321080] [section 37407]:
Phase: P6 (Stage Two: Desolation Strikes)
Desolation Beam [spell 1319578] [section 37414] (tags healer):
Mindshatter Assault [spell 1319370] [section 37411]:
Shattered Mind [spell 1319387] [section 37412] (tags healer):
Void Mist [spell 1319410] [section 37413]:
Riftshred [spell 1318075] [section 37928]:
Black Hole [spell 1318111] [section 37929] (tags healer):
Devour Soul [spell 1317648] [section 37931]:
Phantasmal Burst [spell 1318040] [section 37932]:
Fixate [spell 1326654] [section 37934]:
Consume [spell 1326666] [section 37935] (tags healer):
Rift-Charged [spell 1334881] [section 37937] (tags healer):
Whispers of Fate [spell 1318264] [section 37388] (tags dps):
        ]]
    },
})
