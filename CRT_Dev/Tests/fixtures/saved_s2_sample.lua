-- Made-up saved data for CRT_Dev/Tools/check-saved-data.js (the "saved data round trip" test group): Season 2
-- pulls, healer slots, an own ability timeline, a reminder and a raid note, as a login of this build saves them, but
-- from before the season table. Made with: node CRT_Dev/Tools/check-saved-data.js <made-up data> --save-after-login <file>,
-- then the season table taken out. No real player data.
CRTDB = {
["activeProfile"] = "Default",
["addonCheck"] = {
["announceTo"] = "raid",
},
["alerts"] = {
["anyBackup"] = {
[3470] = {
[1] = {
["boss"] = 3470,
["enabled"] = true,
["outputs"] = {
["alert"] = true,
["bar"] = true,
},
["spellID"] = 1001,
["text"] = "Soak",
["timesBackup"] = "P1 0:30, 1:30",
["timesMigrated"] = true,
},
},
},
["areas"] = {
["circles"] = {
["cap"] = 3,
["font"] = "Friz Quadrata",
["fontSize"] = 16,
["grow"] = "right",
["ringColor"] = {
[1] = 1,
[2] = 1,
[3] = 1,
[4] = 0.9,
},
["shown"] = true,
["size"] = 64,
["thickness"] = "medium",
},
["icons"] = {
["cap"] = 5,
["fade"] = true,
["font"] = "Friz Quadrata",
["fontSize"] = 20,
["grow"] = "down",
["outline"] = "OUTLINE",
["showText"] = true,
["shown"] = true,
["size"] = 44,
},
["texts"] = {
["align"] = "CENTER",
["cap"] = 3,
["font"] = "Friz Quadrata",
["fontSize"] = 36,
["grow"] = "down",
["outline"] = "THICKOUTLINE",
["shown"] = true,
},
["timeline"] = {
["badges"] = true,
["cap"] = 5,
["direction"] = "down",
["font"] = "Friz Quadrata",
["fontSize"] = 14,
["gameAlsoHere"] = false,
["gameMode"] = "standalone",
["length"] = 300,
["nowEffect"] = "flash",
["nowText"] = "NOW!",
["nowTime"] = 1,
["seconds"] = 10,
["showCountdown"] = true,
["showNames"] = true,
["shown"] = true,
["side"] = "right",
["size"] = 32,
["stack"] = true,
["tenths"] = 0,
["thickness"] = 2,
["ticks"] = "5",
},
},
["bars"] = {
["ahead"] = 20,
["align"] = "LEFT",
["barColor"] = {
[1] = 0.44,
[2] = 0.31,
[3] = 0.22,
[4] = 1,
},
["bgColor"] = {
[1] = 0,
[2] = 0,
[3] = 0,
[4] = 0.6,
},
["border"] = "none",
["cap"] = 5,
["font"] = "Friz Quadrata",
["fontSize"] = 13,
["height"] = 20,
["noteLines"] = true,
["positionV"] = 2,
["showType"] = true,
["shown"] = true,
["spacing"] = 4,
["textColor"] = {
[1] = 0.95,
[2] = 0.9,
[3] = 0.84,
[4] = 1,
},
["width"] = 240,
},
["cooldownFilter"] = "mine",
["customColors"] = false,
["debuffLists"] = {
},
["debuffPull"] = {
},
["debuffTiers"] = {
},
["instantReleaseBosses"] = {
},
["nextId"] = 2,
["nextSavedId"] = 4,
["noteLines"] = {
["circle"] = false,
["icon"] = false,
["text"] = false,
["timeline"] = false,
},
["overrides"] = {
},
["phases"] = {
},
["reminders"] = {
[3470] = {
[1] = {
["boss"] = 3470,
["enabled"] = true,
["group"] = "mythic",
["outputs"] = {
["alert"] = true,
["bar"] = true,
},
["spellID"] = 1001,
["text"] = "Soak",
["timesBackup"] = "P1 0:30, 1:30",
["timesMigrated"] = true,
},
},
},
["saved"] = {
[1] = {
["iconID"] = 538745,
["name"] = "Healthstone",
["outputs"] = {
["alert"] = true,
["bar"] = true,
["circle"] = false,
["icon"] = false,
["speech"] = true,
["text"] = false,
["timeline"] = false,
},
["pin"] = 1,
["saveAs"] = "mine",
["speech"] = "text",
["tags"] = {
},
["text"] = "Healthstone",
["warn"] = 5,
},
[2] = {
["iconID"] = 7548909,
["name"] = "Health potion",
["outputs"] = {
["alert"] = true,
["bar"] = true,
["circle"] = false,
["icon"] = false,
["speech"] = true,
["text"] = false,
["timeline"] = false,
},
["pin"] = 2,
["saveAs"] = "mine",
["speech"] = "text",
["tags"] = {
},
["text"] = "Health potion",
["warn"] = 5,
},
[3] = {
["iconID"] = 607512,
["name"] = "Gate",
["outputs"] = {
["alert"] = true,
["bar"] = true,
["circle"] = false,
["icon"] = false,
["speech"] = true,
["text"] = false,
["timeline"] = false,
},
["saveAs"] = "mine",
["speech"] = "text",
["tags"] = {
},
["text"] = "Gate",
["warn"] = 5,
},
},
["shieldPulls"] = {
},
["special"] = {
},
["specialView"] = "mechanics",
["specialViewPicked"] = false,
["speechNotice"] = false,
["starters"] = {
["gate"] = true,
["healthpotion"] = true,
["healthstone"] = true,
},
},
["classCache"] = {
["testpriest-testrealm"] = "PRIEST",
},
["consumables"] = {
["categoryOrder"] = {
},
["enabled"] = true,
["extra"] = {
},
["itemOrder"] = {
},
["learned"] = {
},
["lowMinutes"] = 10,
["notStarter"] = false,
},
["debuffs"] = {
["borderScale"] = 2,
["dispelBorder"] = false,
["dispelGlow"] = false,
["dispelIcon"] = false,
["dispelIconScale"] = 0.35,
["enabled"] = true,
["grow"] = "right",
["ignored"] = {
},
["maxCount"] = 4,
["maxDuration"] = 300,
["privateSlots"] = false,
["size"] = 44,
["spacing"] = 4,
["swipe"] = true,
["swipeEdge"] = false,
["timerPosition"] = "center",
["timerX"] = 0,
["timerY"] = 0,
["tooltipMode"] = "general",
["tooltipSpot"] = "auto",
["tooltips"] = false,
},
["defaultProfile"] = "Default",
["dev"] = {
["lowhpProbe"] = {
["on"] = false,
},
["overrides"] = {
["timeline.c1"] = {
["dh"] = 0,
["dw"] = 0,
["dx"] = 1,
["dy"] = 0,
["font"] = 0,
},
},
["seasons"] = {
["load"] = "all",
},
},
["gameMenu"] = {
["hide"] = false,
},
["gearChecker"] = {
["belowTrack"] = "hero",
["extra"] = {
["empty"] = false,
["ilvl"] = false,
["minIlvl"] = 0,
["quality"] = false,
["upgrade"] = false,
},
["filter"] = "all",
["popout"] = {
},
},
["groups"] = {
["keepChanges"] = true,
["nextId"] = 1,
["postChanges"] = false,
["presets"] = {
},
["roles"] = {
},
["sortMethod"] = "roles",
["source"] = "raid",
["working"] = {
[1] = "",
[2] = "",
[3] = "",
[4] = "",
[5] = "",
[6] = "",
[7] = "",
[8] = "",
[9] = "",
[10] = "",
[11] = "",
[12] = "",
[13] = "",
[14] = "",
[15] = "",
[16] = "",
[17] = "",
[18] = "",
[19] = "",
[20] = "",
[21] = "",
[22] = "",
[23] = "",
[24] = "",
[25] = "",
[26] = "",
[27] = "",
[28] = "",
[29] = "",
[30] = "",
[31] = "",
[32] = "",
[33] = "",
[34] = "",
[35] = "",
[36] = "",
[37] = "",
[38] = "",
[39] = "",
[40] = "",
},
},
["highlights"] = {
["enabled"] = true,
["glow"] = true,
["group"] = true,
["migrated"] = 1,
["name"] = true,
["windows"] = {
["assignments"] = true,
["personal"] = false,
["timers"] = false,
},
},
["importBackup"] = {
},
["interrupts"] = {
["accept"] = true,
["enabled"] = false,
["kicks"] = {
},
["own"] = {
},
["plates"] = {
["all"] = true,
["box"] = {
[1] = 1,
[2] = 0,
[3] = 0,
[4] = 1,
},
["font"] = 24,
["mineBox"] = {
[1] = 0,
[2] = 1,
[3] = 0,
[4] = 1,
},
["mineText"] = {
[1] = 1,
[2] = 0,
[3] = 0,
[4] = 1,
},
["offset"] = 20,
["on"] = true,
["size"] = 50,
["text"] = {
[1] = 1,
[2] = 1,
[3] = 1,
[4] = 1,
},
},
["playersFrom"] = "group",
["reminder"] = {
["align"] = "CENTER",
["on"] = true,
["size"] = 48,
["sound"] = "none",
},
["setups"] = {
},
["shared"] = {
},
["test"] = false,
["use"] = {
},
["whoWindow"] = {
},
},
["lastPage"] = "start",
["late"] = {
["days"] = {
},
["grace"] = 0,
["history"] = {
},
["hour"] = 20,
["lastAuto"] = "",
["minute"] = 0,
["nextId"] = 1,
["onlyTeam"] = true,
},
["longTerm"] = {
["progression"] = {
["own"] = {
},
["shared"] = {
},
["use"] = {
},
},
},
["loot"] = {
["dungeons"] = false,
["keepMonths"] = 12,
["minQuality"] = 4,
["rcEnrich"] = true,
["tooltipMode"] = "general",
["tooltipSpot"] = "auto",
},
["lootmaster"] = {
["answers"] = {
},
["authority"] = {
["leader"] = true,
["names"] = {
},
},
["awardChannel"] = "RAID",
["awardMessage"] = "%i awarded to %p for %r with a %v roll.",
["bossLoot"] = {
},
["enableInParty"] = false,
["filter"] = {
["boss"] = true,
["ilvl"] = 0,
["kinds"] = {
["boe"] = false,
["bop"] = true,
["cosmetic"] = false,
["mount"] = false,
["other"] = false,
["tier"] = true,
["toy"] = false,
["wue"] = false,
},
["quality"] = 4,
["trash"] = false,
},
["itemTooltip"] = "area",
["lootingPrompt"] = {
},
["noRoll"] = "-",
["popup"] = {
},
["responseSeconds"] = 60,
["score"] = {
["late"] = 5,
["noShow"] = 15,
["per10"] = 1,
["recover"] = 5,
["show"] = true,
["weeks"] = 8,
},
["showAllItems"] = false,
["sort"] = {
},
["tieOrder"] = "wish",
["tooltipMode"] = "general",
["tooltipSpot"] = "auto",
["window"] = {
},
["wishlistWindow"] = {
},
["wishlists"] = {
},
["wishlistsAsked"] = 0,
["wishlistsTab"] = {
},
},
["macros"] = {
["owned"] = {
},
},
["markers"] = {
["disabled"] = {
},
},
["minimap"] = {
["angle"] = 225,
["hide"] = false,
},
["notes"] = {
["active"] = 1,
["alert"] = {
["align"] = "CENTER",
["enabled"] = true,
["font"] = "default",
["fontSize"] = 20,
["iconPosition"] = "left",
["outline"] = "",
["seconds"] = 10,
["tts"] = true,
["ttsRate"] = 0,
["ttsSeconds"] = 3,
["ttsVolume"] = 100,
},
["assignments"] = {
["align"] = "LEFT",
["alpha"] = 100,
["bgAlpha"] = 50,
["font"] = "Friz Quadrata",
["fontSize"] = 14,
["height"] = 240,
["keepEmpty"] = true,
["locked"] = true,
["shown"] = true,
["width"] = 360,
},
["autoAcceptCooldowns"] = false,
["editor"] = {
},
["history"] = {
},
["links"] = {
},
["list"] = {
[1] = {
["difficulty"] = "Mythic",
["encounterID"] = 3470,
["name"] = "Test note",
["raw"] = "{time:0:30} Testpriest Barrier\
{time:1:30} Testpaladin Aura",
["updated"] = 1764000000,
},
},
["nextId"] = 2,
["personal"] = {
["align"] = "LEFT",
["alpha"] = 100,
["bgAlpha"] = 50,
["font"] = "Friz Quadrata",
["fontSize"] = 14,
["height"] = 180,
["keepEmpty"] = true,
["locked"] = true,
["shown"] = true,
["width"] = 300,
},
["personalShifts"] = {
},
["personalText"] = "",
["pushRoster"] = true,
["shareTarget"] = "crt",
["showOutsideRaid"] = false,
["trustedOnly"] = true,
["window"] = {
["align"] = "LEFT",
["alpha"] = 100,
["bgAlpha"] = 50,
["font"] = "Friz Quadrata",
["fontSize"] = 14,
["height"] = 300,
["hidePassed"] = true,
["keepEmpty"] = true,
["locked"] = true,
["onlyMe"] = false,
["shown"] = true,
["width"] = 420,
},
},
["pace"] = {
["disabled"] = {
},
["own"] = {
},
["shared"] = {
},
["shown"] = true,
["use"] = {
},
},
["profiles"] = {
},
["qol"] = {
["battleRes"] = {
["enabled"] = false,
["groupOnly"] = false,
["show"] = "boss",
["size"] = 100,
["timer"] = true,
},
["breakTimer"] = {
["bridge"] = false,
["formats"] = {
},
},
["combatLog"] = {
["announce"] = true,
["dungeon"] = {
["keys"] = true,
["mythic"] = false,
["normal"] = false,
},
["enabled"] = false,
["raid"] = {
["heroic"] = true,
["lfr"] = true,
["mythic"] = true,
["normal"] = true,
},
["stopOnLeave"] = true,
},
["lowHealth"] = {
["customSounds"] = {
},
["enabled"] = false,
["sound"] = false,
["soundChannel"] = "game",
["soundChoice"] = "pulse",
["soundOnce"] = true,
["soundVolume"] = 100,
["threshold"] = 35,
},
["markerBar"] = {
["background"] = 75,
["border"] = true,
["clear"] = true,
["dimUnplaced"] = true,
["enabled"] = false,
["fade"] = false,
["iconFrames"] = false,
["iconSize"] = 24,
["labels"] = true,
["layout"] = "rows",
["locked"] = false,
["rowNames"] = "full",
["rows"] = "both",
["show"] = "lead",
["size"] = 100,
["spacing"] = 2,
["title"] = true,
},
["tab"] = "lowhealth",
},
["readycheck"] = {
["auto"] = true,
["buffLock"] = true,
["earlyPull"] = true,
["earlyPullOutput"] = "self",
["fadeOnPull"] = true,
["flaskWarn"] = 5,
["food"] = "any",
["include"] = {
["buffs"] = true,
["flask"] = true,
["food"] = true,
["rune"] = true,
["vantus"] = false,
},
["jobs"] = {
["call"] = true,
["leader"] = false,
["seconds"] = 8,
["size"] = 1,
},
["lowFlask"] = true,
["notLFR"] = true,
["onPull"] = false,
["output"] = "self",
["raidsOnly"] = true,
["tab"] = "window",
["window"] = {
["border"] = true,
["classBars"] = true,
["columns"] = {
["attack"] = true,
["durability"] = true,
["flask"] = true,
["food"] = true,
["intellect"] = true,
["mastery"] = true,
["movement"] = true,
["rune"] = true,
["stamina"] = true,
["vantus"] = false,
["versatility"] = true,
["weapon"] = true,
},
["enabled"] = true,
["groupBuffsOnly"] = true,
["holdOnHover"] = true,
["leadOnly"] = true,
["locked"] = false,
["nameAlign"] = "LEFT",
["opacity"] = 90,
["order"] = {
},
["scale"] = 100,
["seconds"] = 30,
["sort"] = "group",
},
},
["requests"] = {
["enabled"] = false,
},
["roleCache"] = {
},
["seasonStats"] = {
["againstMigrated"] = 1,
["againstPlan"] = "plan",
["bosses"] = {
[3470] = {
["all"] = {
["mythic"] = {
["bestKill"] = 300,
["causes"] = {
[1002] = 1,
},
["deaths"] = {
[1] = 1,
[2] = 0,
},
["first"] = 1764000000,
["firstKillAt"] = 1764000600,
["firstKillPull"] = 2,
["killTime"] = 300,
["kills"] = 1,
["last"] = 1764000600,
["nights"] = {
["2025-11-24"] = {
["longest"] = 300,
["pulls"] = 2,
},
},
["pullTime"] = 545,
["pulls"] = 2,
["raidPulls"] = 0,
["raidRepairs"] = 0,
["raidReporters"] = 0,
["repairPulls"] = 0,
["repairs"] = 0,
["untimed"] = 0,
["wipes"] = 1,
},
},
["mythic"] = {
["bestKill"] = 300,
["causes"] = {
[1002] = 1,
},
["deaths"] = {
[1] = 1,
[2] = 0,
},
["first"] = 1764000000,
["firstKillAt"] = 1764000600,
["firstKillPull"] = 2,
["killTime"] = 300,
["kills"] = 1,
["last"] = 1764000600,
["nights"] = {
["2025-11-24"] = {
["longest"] = 300,
["pulls"] = 2,
},
},
["pullTime"] = 545,
["pulls"] = 2,
["raidPulls"] = 0,
["raidRepairs"] = 0,
["raidReporters"] = 0,
["repairPulls"] = 0,
["repairs"] = 0,
["untimed"] = 0,
["wipes"] = 1,
},
["name"] = "Nek'zali the Soulcoiler",
},
[3497] = {
["all"] = {
["nh"] = {
["causes"] = {
},
["deaths"] = {
[1] = 0,
},
["first"] = 1764001200,
["killTime"] = 0,
["kills"] = 0,
["last"] = 1764001200,
["nights"] = {
["2025-11-24"] = {
["longest"] = 180,
["pulls"] = 1,
},
},
["pullTime"] = 180,
["pulls"] = 1,
["raidPulls"] = 0,
["raidRepairs"] = 0,
["raidReporters"] = 0,
["repairPulls"] = 0,
["repairs"] = 0,
["untimed"] = 0,
["wipes"] = 1,
},
},
["name"] = "The Lost Explorers",
["nh"] = {
["causes"] = {
},
["deaths"] = {
[1] = 0,
},
["first"] = 1764001200,
["killTime"] = 0,
["kills"] = 0,
["last"] = 1764001200,
["nights"] = {
["2025-11-24"] = {
["longest"] = 180,
["pulls"] = 1,
},
},
["pullTime"] = 180,
["pulls"] = 1,
["raidPulls"] = 0,
["raidRepairs"] = 0,
["raidReporters"] = 0,
["repairPulls"] = 0,
["repairs"] = 0,
["untimed"] = 0,
["wipes"] = 1,
},
},
},
["colourByPlan"] = false,
["filled"] = true,
["progressWindow"] = {
},
["recapLeaveOff"] = true,
["recapShowPlan"] = true,
["scoped"] = true,
["show"] = "team",
["yourSeasonTeam"] = "all",
},
["sound"] = {
["custom"] = {
},
["voice"] = "xavier",
},
["specCache"] = {
},
["tattle"] = {
["autoPost"] = false,
["avoidable"] = false,
["custom"] = {
},
["enabled"] = true,
["history"] = {
},
["maxPlayers"] = 10,
["nextId"] = 1,
["onlyTeam"] = true,
["output"] = "self",
["raidsOnly"] = true,
["season"] = "",
},
["team"] = {
["keepApart"] = {
},
["list"] = {
},
["popup"] = {
},
["threshold"] = 0.75,
},
["timeline"] = {
["bosses"] = {
[3470] = {
["counts"] = {
["mythic"] = 2,
},
["name"] = "Nek'zali the Soulcoiler",
["pulls"] = {
[1] = {
["casts"] = {
[1] = {
["name"] = "Soulcoil Rite",
["spellID"] = 1001,
["t"] = 12,
},
[2] = {
["name"] = "Soulcoil Rite",
["spellID"] = 1001,
["t"] = 74,
},
},
["deaths"] = {
[1] = {
["name"] = "Testmage",
["spellID"] = 1002,
["t"] = 200,
},
},
["difficultyID"] = 16,
["encounterID"] = 3470,
["id"] = 1,
["kill"] = false,
["length"] = 245,
["name"] = "Nek'zali the Soulcoiler",
["number"] = 1,
["seasonKey"] = "midnight-s2",
["startedAt"] = 1764000000,
},
[2] = {
["casts"] = {
},
["deaths"] = {
},
["difficultyID"] = 16,
["encounterID"] = 3470,
["id"] = 2,
["kill"] = true,
["length"] = 300,
["name"] = "Nek'zali the Soulcoiler",
["number"] = 2,
["startedAt"] = 1764000600,
},
},
},
[3497] = {
["counts"] = {
["nh"] = 1,
},
["name"] = "The Lost Explorers",
["pulls"] = {
[1] = {
["casts"] = {
},
["deaths"] = {
},
["difficultyID"] = 15,
["encounterID"] = 3497,
["id"] = 3,
["kill"] = false,
["length"] = 180,
["name"] = "The Lost Explorers",
["number"] = 1,
["startedAt"] = 1764001200,
},
},
},
},
["deathRows"] = "combined",
["droppedReferences"] = {
},
["firstDeaths"] = 0,
["grid"] = "auto",
["gridAutoOnce"] = true,
["healerOrder"] = {
},
["healerRows"] = {
},
["healerSlots"] = {
[3470] = {
[1] = {
["n"] = 1,
["spec"] = 105,
},
[2] = {
["n"] = 1,
["player"] = "Testpaladin-Testrealm",
["spec"] = 65,
},
},
},
["healerSpellOrder"] = {
},
["hideEmpty"] = false,
["iconSize"] = 22,
["importReplace"] = true,
["importWindow"] = {
},
["keep"] = 10,
["lastView"] = {
["boss"] = 3470,
["group"] = "mythic",
["pull"] = "own:1",
},
["minPull"] = 15,
["nextId"] = 4,
["nextRef"] = 2,
["overlay"] = 3,
["overlayOn"] = false,
["personalNoteSize"] = 0,
["popView"] = "abilities",
["popout"] = {
},
["record"] = true,
["references"] = {
[1] = {
["id"] = 1,
["saved"] = 1764000000,
["text"] = "Boss: Nek'zali the Soulcoiler\
Difficulty: Mythic\
Encounter: 3470\
Phase: P2 3:00\
My soak [spell 1001] (tags tank): 0:30, 1:30+5\
Spread: 2:10\
Adds:\
",
},
},
["reviewRefs"] = {
},
["roles"] = {
["DAMAGER"] = true,
["HEALER"] = true,
["TANK"] = true,
},
["rows"] = {
},
["span"] = 300,
["tooltipMode"] = "general",
["tooltipSpot"] = "auto",
},
["ui"] = {
["bgAlpha"] = 90,
["font"] = "default",
["fontSize"] = 14,
["hideRealms"] = false,
["layers"] = {
},
["modern"] = false,
["outline"] = "",
["settingsTab"] = "appearance",
["soundChannel"] = "Master",
["textSize"] = 100,
["theme"] = "blizzard",
["tooltipMode"] = "spot",
["tooltipSpot"] = "auto",
},
["welcome"] = {
["pending"] = false,
["window"] = {
},
},
["whatsNew"] = {
["show"] = true,
["window"] = {
},
},
["window"] = {
["point"] = "CENTER",
["scale"] = 100,
["x"] = 0,
["y"] = 0,
},
}
CRTLootDB = {
["bosses"] = {
},
["instances"] = {
},
["months"] = {
},
["players"] = {
},
["version"] = 1,
}
CRTRecapDB = {
["chars"] = {
},
["version"] = 2,
}
