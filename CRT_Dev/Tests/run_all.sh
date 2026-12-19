#!/usr/bin/env bash
# Cowfee Raid Tools test suite: Lua harnesses run with fengari under Node (no Lua runtime needed).
#   bash CRT_Dev/Tests/run_all.sh [addon folder]   defaults to the checkout this script is in
#   ONLY="<group>" bash CRT_Dev/Tests/run_all.sh    one group only (the name after g on its line)
#   CRT_JOBS=1 bash CRT_Dev/Tests/run_all.sh        every group one after another in this script (a full run is parallel)
# First run: cd CRT_Dev/Tests && npm install. Prints each group; ends with a summary line and exits 1 on any failure.
W="${1:-$(cd "$(dirname "$0")/../.." && (pwd -W 2>/dev/null || pwd))}"
cd "$(dirname "$0")"
# Every group starts with g <name> (runner_lib.sh): it prints the "== name" line, or skips the group when ONLY names
# another one (test.sh "<name>" sets ONLY, to run one group while working).
. ./runner_lib.sh # g, and the node wrapper: a harness that exits non-zero prints a FAIL line naming its group
crt_parallel "$W" # a full run goes to run_parallel.sh, which runs this script once per group, side by side
for t in "store CRT_Modules/Timeline/Data.lua" "record CRT_Modules/Timeline/Data.lua" "journal CRT_Modules/Timeline/Journal.lua" "reference CRT_Modules/Timeline/Database.lua CRT_Modules/Timeline/Reference.lua" "probe CRT_Dev/Dev/TimelineProbe.lua" "lanes CRT_Modules/Timeline/Data.lua CRT_Modules/Timeline/Database.lua CRT_Modules/Timeline/Reference.lua CRT_Modules/Timeline/Lanes.lua" "view CRT_Modules/Timeline/Data.lua CRT_Modules/Timeline/Database.lua CRT_Modules/Timeline/Reference.lua CRT_Modules/Timeline/Lanes.lua CRT_Modules/Timeline/View.lua" "page CRT_Modules/Timeline/Data.lua CRT_Modules/Timeline/Database.lua CRT_Modules/Timeline/Reference.lua CRT_Modules/Timeline/Lanes.lua CRT_Modules/Timeline/ReferencePage.lua CRT_Modules/Timeline/SettingsTab.lua CRT_Modules/Timeline/Page.lua CRT_Modules/Timeline/Journal.lua"; do
  set -- $t; n=$1; shift; case $n in reference|view|page) set -- "$@" CRT_Data/Bosses/Registry.lua CRT_Dev/Tests/SamplePack/Season.lua CRT_Dev/Tests/SamplePack/NekzaliTheSoulcoiler.lua;; esac; [ "$n" = page ] && set -- "$@" CRT_Modules/Timeline/ReviewTab.lua CRT_Modules/Timeline/Rehearsal.lua CRT_Modules/Timeline/RehearsalWindow.lua CRT_Core/Slash.lua; args=""; for f in "$@"; do args="$args \"$W/$f\""; done
  g "$n" && { eval node run_timeline_$n.js $args 2>&1 | tail -${TAIL:-40}; echo "exit ${PIPESTATUS[0]}"; }
done
g "profiles" && { node run_profiles.js "$W/CRT_Core/Profiles.lua" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "profiles share" && { node run_profiles_share.js "$W" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "share" && { node run_share.js "$W" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "settings" && { node run_settings.js "$W" 2>&1 | tail -15; echo "exit ${PIPESTATUS[0]}"; }
g "names" && { node run_names.js "$W" 2>&1 | tail -20; echo "exit ${PIPESTATUS[0]}"; }
g "locale" && { node run_locale.js "$W" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
WA="$W"
# The grep lints below leave out the test fixtures: files under CRT_Dev/Tests, not any folder named Tests
NOT_TESTS='[/\\]CRT_Dev[/\\]Tests[/\\]'
g "alerts rules" && { node run_alerts_rules.js "$WA/CRT_Modules/Alerts/Rules.lua" 2>&1 | tail -12; echo "exit ${PIPESTATUS[0]}"; }
g "alerts engine" && { node run_alerts_engine.js "$WA/CRT_Modules/Alerts/Rules.lua" "$WA/CRT_Modules/Alerts/Engine.lua" 2>&1 | tail -12; echo "exit ${PIPESTATUS[0]}"; }
g "alerts notes" && { node run_alerts_notes.js old_Engine.lua old_Alert.lua "$WA/CRT_Modules/Alerts/Rules.lua" "$WA/CRT_Modules/Alerts/Engine.lua" "$WA/CRT_Modules/Notes/Parse.lua" "$WA/CRT_Modules/Notes/Data.lua" "$WA/CRT_Modules/Notes/Engine.lua" "$WA/CRT_Modules/Notes/Window.lua" "$WA/CRT_Modules/Notes/Alert.lua" "$WA/CRT_Modules/Alerts/Speech.lua" "$WA/CRT_Core/Sound/Engine.lua" "$WA/CRT_Modules/Alerts/Areas.lua" 2>&1 | tail -10; echo "exit ${PIPESTATUS[0]}"; }
g "alerts speech" && { node run_alerts_speech.js "$WA/CRT_Modules/Alerts/Rules.lua" "$WA/CRT_Modules/Alerts/Engine.lua" "$WA/CRT_Core/Sound/Engine.lua" "$WA/CRT_Modules/Alerts/Speech.lua" 2>&1 | tail -10; echo "exit ${PIPESTATUS[0]}"; }
g "soundtiming" && { node run_soundtiming.js "$WA/CRT_Modules/Alerts/Rules.lua" "$WA/CRT_Modules/Alerts/Engine.lua" "$WA/CRT_Core/Sound/Engine.lua" "$WA/CRT_Modules/Alerts/Speech.lua" "$WA/CRT_Dev/Dev/SoundTiming.lua" 2>&1 | tail -10; echo "exit ${PIPESTATUS[0]}"; }
g "voices" && { node run_voices.js "$W" 2>&1 | tail -100; echo "exit ${PIPESTATUS[0]}"; }
g "low health" && { node run_lowhealth.js "$W" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "instant release" && { node run_instantrelease.js "$W" 2>&1 | tail -60; echo "exit ${PIPESTATUS[0]}"; }
g "instant release dev" && { node run_instantrelease_dev.js "$W" 2>&1 | tail -60; echo "exit ${PIPESTATUS[0]}"; }
g "sound effects" && { node run_sound_effects.js "$W" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "alerts reminders" && { node run_alerts_reminders.js "$WA/CRT_Modules/Timeline/Data.lua" "$WA/CRT_Modules/Timeline/Database.lua" "$WA/CRT_Modules/Timeline/Reference.lua" "$WA/CRT_Modules/Timeline/Lanes.lua" "$WA/CRT_Modules/Alerts/Rules.lua" "$WA/CRT_Modules/Alerts/Engine.lua" "$WA/CRT_Modules/Alerts/Reminders.lua" "$WA/CRT_Data/Bosses/Registry.lua" "$WA/CRT_Dev/Tests/SamplePack/Season.lua" "$WA/CRT_Dev/Tests/SamplePack/NekzaliTheSoulcoiler.lua" 2>&1  | tail -12; echo "exit ${PIPESTATUS[0]}"; }
g "alerts share" && { node run_alerts_share.js "$WA" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "alerts share windows" && { node run_alerts_sharewin.js "$WA" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "alerts special" && { node run_alerts_special.js "$WA/CRT_Modules/Timeline/Data.lua" "$WA/CRT_Modules/Timeline/Database.lua" "$WA/CRT_Modules/Timeline/Reference.lua" "$WA/CRT_Modules/Timeline/Lanes.lua" "$WA/CRT_Modules/Alerts/Rules.lua" "$WA/CRT_Modules/Alerts/Engine.lua" "$WA/CRT_Modules/Alerts/Speech.lua" "$WA/CRT_Modules/Notes/Parse.lua" "$WA/CRT_Modules/Notes/Data.lua" "$WA/CRT_Modules/Notes/Engine.lua" "$WA/CRT_Modules/Alerts/Reminders.lua" "$WA/CRT_Modules/Alerts/Special.lua" "$WA/CRT_Modules/Alerts/Countdown.lua" "$WA/CRT_Dev/Dev/SpecialSample.lua" "$WA/CRT_Data/Bosses/Registry.lua" 2>&1 | tail -20; echo "exit ${PIPESTATUS[0]}"; }
g "alerts ignored" && { node run_alerts_ignored.js "$WA/CRT_Modules/Timeline/Data.lua" "$WA/CRT_Modules/Timeline/Database.lua" "$WA/CRT_Modules/Timeline/Reference.lua" "$WA/CRT_Modules/Timeline/Lanes.lua" "$WA/CRT_Modules/Alerts/Rules.lua" "$WA/CRT_Modules/Alerts/Engine.lua" "$WA/CRT_Modules/Alerts/Speech.lua" "$WA/CRT_Modules/Notes/Parse.lua" "$WA/CRT_Modules/Notes/Data.lua" "$WA/CRT_Modules/Notes/Engine.lua" "$WA/CRT_Modules/Alerts/Reminders.lua" "$WA/CRT_Modules/Alerts/Special.lua" "$WA/CRT_Modules/Alerts/Countdown.lua" "$WA/CRT_Data/Bosses/Registry.lua" 2>&1 | tail -16; echo "exit ${PIPESTATUS[0]}"; }
g "alerts special test" && { node run_alerts_specialtest.js "$WA/CRT_Modules/Timeline/Data.lua" "$WA/CRT_Modules/Timeline/Database.lua" "$WA/CRT_Modules/Timeline/Reference.lua" "$WA/CRT_Modules/Timeline/Lanes.lua" "$WA/CRT_Modules/Alerts/Rules.lua" "$WA/CRT_Modules/Alerts/Engine.lua" "$WA/CRT_Modules/Alerts/Speech.lua" "$WA/CRT_Modules/Notes/Parse.lua" "$WA/CRT_Modules/Notes/Data.lua" "$WA/CRT_Modules/Notes/Engine.lua" "$WA/CRT_Modules/Notes/Alert.lua" "$WA/CRT_Modules/Alerts/Reminders.lua" "$WA/CRT_Modules/Alerts/Draft.lua" "$WA/CRT_Modules/Alerts/SpellLookup.lua" "$WA/CRT_Modules/Alerts/ShieldSection.lua" "$WA/CRT_Modules/Alerts/SubTabs.lua" "$WA/CRT_Modules/Alerts/Fields.lua" "$WA/CRT_Modules/Alerts/Editor.lua" "$WA/CRT_Modules/Alerts/Special.lua" "$WA/CRT_Modules/Alerts/Colors.lua" "$WA/CRT_Modules/Alerts/Areas.lua" "$WA/CRT_Modules/Alerts/Bars.lua" 2>&1 | tail -12; echo "exit ${PIPESTATUS[0]}"; }
g "alerts debuff list" && { node run_alerts_debufflist.js "$WA" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "worldcore roster" && { node run_worldcore.js "$W" 2>&1 | tail -60; echo "exit ${PIPESTATUS[0]}"; }
g "parser equivalence" && { node run_parser_equivalence.js "$W" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "saved data round trip" && { node run_saved_data.js "$W" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "season special alerts" && { node run_season_special.js "$W" 2>&1 | tail -60; echo "exit ${PIPESTATUS[0]}"; }
g "alerts colors" && { node run_alerts_colors.js "$WA/CRT_Modules/Timeline/Data.lua" "$WA/CRT_Modules/Timeline/Database.lua" "$WA/CRT_Modules/Timeline/Reference.lua" "$WA/CRT_Modules/Timeline/Lanes.lua" "$WA/CRT_Modules/Alerts/Rules.lua" "$WA/CRT_Modules/Alerts/Engine.lua" "$WA/CRT_Modules/Alerts/Speech.lua" "$WA/CRT_Modules/Notes/Parse.lua" "$WA/CRT_Modules/Notes/Data.lua" "$WA/CRT_Modules/Notes/Engine.lua" "$WA/CRT_Modules/Alerts/Reminders.lua" "$WA/CRT_Modules/Alerts/Colors.lua" "$WA/CRT_Modules/Alerts/Saved.lua" "$WA/CRT_Data/Bosses/Registry.lua" "$WA/CRT_Dev/Tests/SamplePack/Season.lua" "$WA/CRT_Dev/Tests/SamplePack/NekzaliTheSoulcoiler.lua" "$WA/CRT_Core/Core.lua" 2>&1 | tail -14; echo "exit ${PIPESTATUS[0]}"; }
g "alerts phases" && { node run_alerts_phases.js "$WA/CRT_Modules/Alerts/Rules.lua" "$WA/CRT_Modules/Alerts/Engine.lua" "$WA/CRT_Modules/Alerts/PhaseDatabase.lua" "$WA/CRT_Modules/Alerts/Phases.lua" 2>&1 | tail -12; echo "exit ${PIPESTATUS[0]}"; }
g "alerts bars" && { node run_alerts_bars.js "$WA/CRT_Modules/Alerts/Rules.lua" "$WA/CRT_Modules/Alerts/Engine.lua" "$WA/CRT_Modules/Alerts/Areas.lua" "$WA/CRT_Modules/Alerts/Bars.lua" "$WA/CRT_Modules/Timeline/Reference.lua" "$WA/CRT_Modules/Alerts/Colors.lua" 2>&1 | tail -14; echo "exit ${PIPESTATUS[0]}"; }
g "alerts absorb" && { node run_alerts_absorb.js "$WA" 2>&1 | tail -60; echo "exit ${PIPESTATUS[0]}"; }
# Last pull's record (Alerts/ShieldPulls.lua) keeps times only: its code (comments left out) never reads a shield's amount
# (UnitGetTotalAbsorbs or any other absorb getter) and never takes more of the event's payload than its unit (no ...); the
# Shield bar section that shows it (Alerts/ShieldSection.lua) never reads an amount either. The
# first two inputs are planted mistakes it must find.
g "last pull keeps times only" && { scan() { sed 's/--.*//' | grep -v '^local ADDON, CRT = \.\.\.' | grep -nE 'UnitGet[A-Za-z]*Absorb|\.\.\.'; }; p1=$(echo 'local t = UnitGetTotalAbsorbs(unit)' | scan); p2=$(echo 'f:SetScript("OnEvent", function(_, event, ...)' | scan); bad=$(cat "$WA/CRT_Modules/Alerts/ShieldPulls.lua" "$WA/CRT_Modules/Alerts/ShieldSection.lua" | scan); n=$(grep -c 'function(_, event, unit)' "$WA/CRT_Modules/Alerts/ShieldPulls.lua"); if [ -z "$p1" ] || [ -z "$p2" ]; then echo "FAIL the lint misses a planted read"; elif [ "$n" = "0" ]; then echo "FAIL ShieldPulls.lua's event handler is missing or renamed"; elif [ -n "$bad" ]; then echo "FAIL ShieldPulls.lua or ShieldSection.lua reads more than the event's unit, or an amount:"; echo "$bad"; else echo "all passed"; fi; }
g "alerts shield" && { node run_alerts_shield.js "$WA" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
# A shield's readings may be secret: Alerts/Absorb.lua and Bars.lua's [shield bar] part only pass them on (total, st.value,
# st.max). The harness's secret proxies can't see == against a number or a truth test, so this reads the code: no such name
# on a line (comments left out) with a comparison, arithmetic, length, concatenation or a test (if, while, and, or, not), but
# type(total). The first two inputs are planted mistakes it must find.
g "shield readings are never compared" && { scan() { sed 's/--.*//' | grep -nE '(\btotal\b|\bst\.value\b|\bst\.max\b)' | grep -v 'type(total)' | grep -E '==|~=|<|>|[-+*/%^#]|\.\.|\b(if|while|and|or|not)\b'; }; p1=$(echo 'if total then' | scan); p2=$(echo 'local x = st.max / 2' | scan); bad=$( { cat "$WA/CRT_Modules/Alerts/Absorb.lua"; awk '/\[shield bar\]/{on=1} /\[\/shield bar\]/{on=0} on' "$WA/CRT_Modules/Alerts/Bars.lua"; } | scan); n=$(awk '/\[shield bar\]/{on=1} /\[\/shield bar\]/{on=0} on' "$WA/CRT_Modules/Alerts/Bars.lua" | grep -c 'st\.max'); if [ -z "$p1" ] || [ -z "$p2" ]; then echo "FAIL the lint misses a planted compare"; elif [ "$n" = "0" ]; then echo "FAIL Bars.lua's [shield bar] part is missing or moved"; elif [ -n "$bad" ]; then echo "FAIL a shield reading compared, tested or used in arithmetic:"; echo "$bad"; else echo "all passed"; fi; }
# A debuff list keeps a secret as raw (Alerts/DebuffList.lua, Alerts/DebuffListView.lua) and only passes it on, to
# SetVertexColorFromBoolean. A secret proxy can not catch a truth test, so this reads the code: no raw on a line (comments
# left out) with a comparison, arithmetic, length, concatenation or a test (if, while, and, or, not). The first two
# inputs are planted mistakes it must find.
g "debuff list secrets are never tested" && { scan() { sed "s/--.*//" | grep -nE "\braw\b" | grep -E "==|~=|<|>|[-+*/%^#]|\.\.|\b(if|while|and|or|not)\b"; }; p1=$(echo "if row.raw then" | scan); p2=$(echo "local on = st.raw == true" | scan); n=$(cat "$WA/CRT_Modules/Alerts/DebuffList.lua" "$WA/CRT_Modules/Alerts/DebuffListView.lua" | sed "s/--.*//" | grep -c "\braw\b"); bad=$(cat "$WA/CRT_Modules/Alerts/DebuffList.lua" "$WA/CRT_Modules/Alerts/DebuffListView.lua" | scan); if [ -z "$p1" ] || [ -z "$p2" ]; then echo "FAIL the lint misses a planted test"; elif [ "$n" = "0" ]; then echo "FAIL the debuff list files keep no raw: the lint reads nothing"; elif [ -n "$bad" ]; then echo "FAIL a debuff list secret (raw) tested, compared or used in arithmetic:"; echo "$bad"; else echo "all passed"; fi; }
g "alerts areas" && { node run_alerts_areas.js "$WA/CRT_Modules/Alerts/Rules.lua" "$WA/CRT_Modules/Alerts/Engine.lua" "$WA/CRT_Modules/Alerts/Areas.lua" "$WA/CRT_Modules/Alerts/Texts.lua" 2>&1 | tail -14; echo "exit ${PIPESTATUS[0]}"; }
g "alerts icons" && { node run_alerts_icons.js "$WA/CRT_Modules/Alerts/Rules.lua" "$WA/CRT_Modules/Alerts/Engine.lua" "$WA/CRT_Modules/Alerts/Areas.lua" "$WA/CRT_Modules/Alerts/Icons.lua" 2>&1 | tail -10; echo "exit ${PIPESTATUS[0]}"; }
g "alerts circles" && { node run_alerts_circles.js "$WA/CRT_Modules/Alerts/Rules.lua" "$WA/CRT_Modules/Alerts/Engine.lua" "$WA/CRT_Modules/Alerts/Areas.lua" "$WA/CRT_Modules/Alerts/Circles.lua" "$WA/CRT_Core/UI/Controls.lua" "$WA/CRT_Modules/Timeline/Reference.lua" "$WA/CRT_Modules/Alerts/Colors.lua" 2>&1 | tail -10; echo "exit ${PIPESTATUS[0]}"; }
g "alerts timelinearea" && { node run_alerts_timelinearea.js "$WA/CRT_Modules/Alerts/Rules.lua" "$WA/CRT_Modules/Alerts/Engine.lua" "$WA/CRT_Modules/Alerts/Areas.lua" "$WA/CRT_Modules/Alerts/TimelineArea.lua" "$WA/CRT_Core/UI/Controls.lua" "$WA/CRT_Modules/Timeline/Reference.lua" "$WA/CRT_Modules/Alerts/Colors.lua" 2>&1 | tail -24; echo "exit ${PIPESTATUS[0]}"; }
g "alerts gametimeline" && { node run_alerts_gametimeline.js "$WA/CRT_Modules/Alerts/Rules.lua" "$WA/CRT_Modules/Alerts/Engine.lua" "$WA/CRT_Modules/Alerts/Areas.lua" "$WA/CRT_Modules/Alerts/GameTimeline.lua" "$WA/CRT_Modules/Alerts/TimelineArea.lua" "$WA/CRT_Modules/Timeline/Reference.lua" "$WA/CRT_Modules/Alerts/Colors.lua" "$WA/CRT_Dev/Dev/GameTimelineProbe.lua" 2>&1 | tail -24; echo "exit ${PIPESTATUS[0]}"; }
g "alerts editor" && { node run_alerts_editor.js "$WA/CRT_Core/UI/Panel.lua" "$WA/CRT_Modules/Timeline/Data.lua" "$WA/CRT_Modules/Timeline/Database.lua" "$WA/CRT_Modules/Timeline/Reference.lua" "$WA/CRT_Modules/Timeline/Lanes.lua" "$WA/CRT_Modules/Alerts/Rules.lua" "$WA/CRT_Modules/Alerts/Engine.lua" "$WA/CRT_Core/Sound/Engine.lua" "$WA/CRT_Modules/Alerts/Speech.lua" "$WA/CRT_Modules/Notes/Parse.lua" "$WA/CRT_Modules/Notes/Data.lua" "$WA/CRT_Modules/Notes/Engine.lua" "$WA/CRT_Modules/Alerts/Reminders.lua" "$WA/CRT_Modules/Alerts/Draft.lua" "$WA/CRT_Modules/Alerts/SpellLookup.lua" "$WA/CRT_Modules/Alerts/ShieldSection.lua" "$WA/CRT_Modules/Alerts/SubTabs.lua" "$WA/CRT_Modules/Alerts/Fields.lua" "$WA/CRT_Modules/Alerts/Editor.lua" "$WA/CRT_Core/UI/Controls.lua" "$WA/CRT_Modules/Alerts/ShieldPulls.lua" "$WA/CRT_Modules/Timeline/ImportReminders.lua" 2>&1 | tail -22; echo "exit ${PIPESTATUS[0]}"; }
g "alerts saved" && { node run_alerts_saved.js "$WA/CRT_Core/UI/Panel.lua" "$WA/CRT_Modules/Timeline/Data.lua" "$WA/CRT_Modules/Timeline/Database.lua" "$WA/CRT_Modules/Timeline/Reference.lua" "$WA/CRT_Modules/Timeline/Lanes.lua" "$WA/CRT_Modules/Alerts/Rules.lua" "$WA/CRT_Modules/Alerts/Engine.lua" "$WA/CRT_Core/Sound/Engine.lua" "$WA/CRT_Modules/Alerts/Speech.lua" "$WA/CRT_Modules/Notes/Parse.lua" "$WA/CRT_Modules/Notes/Data.lua" "$WA/CRT_Modules/Notes/Engine.lua" "$WA/CRT_Modules/Alerts/Reminders.lua" "$WA/CRT_Modules/Alerts/Draft.lua" "$WA/CRT_Modules/Alerts/SpellLookup.lua" "$WA/CRT_Modules/Alerts/ShieldSection.lua" "$WA/CRT_Modules/Alerts/SubTabs.lua" "$WA/CRT_Modules/Alerts/Fields.lua" "$WA/CRT_Modules/Alerts/Editor.lua" "$WA/CRT_Modules/Alerts/Saved.lua" "$WA/CRT_Modules/Timeline/View.lua" "$WA/CRT_Modules/Alerts/ShieldPulls.lua" 2>&1 | tail -12; echo "exit ${PIPESTATUS[0]}"; }
g "alerts tabs" && { node run_alerts_tabs.js "$WA/CRT_Modules/Timeline/Data.lua" "$WA/CRT_Modules/Timeline/Database.lua" "$WA/CRT_Modules/Timeline/Reference.lua" "$WA/CRT_Modules/Timeline/Lanes.lua" "$WA/CRT_Modules/Alerts/Rules.lua" "$WA/CRT_Modules/Alerts/Engine.lua" "$WA/CRT_Modules/Alerts/Reminders.lua" "$WA/CRT_Modules/Alerts/PhaseDatabase.lua" "$WA/CRT_Modules/Alerts/Phases.lua" "$WA/CRT_Core/Sound/Engine.lua" "$WA/CRT_Modules/Alerts/Draft.lua" "$WA/CRT_Modules/Alerts/SpellLookup.lua" "$WA/CRT_Modules/Alerts/ShieldSection.lua" "$WA/CRT_Modules/Alerts/SubTabs.lua" "$WA/CRT_Modules/Alerts/Fields.lua" "$WA/CRT_Core/UI/ScrollBar.lua" "$WA/CRT_Modules/Notes/MechLook.lua" "$WA/CRT_Modules/Notes/MechNote.lua" "$WA/CRT_Modules/Notes/Reminders.lua" "$WA/CRT_Modules/Notes/Phases.lua" "$WA/CRT_Modules/Notes/Parse.lua" "$WA/CRT_Modules/Notes/Render.lua" "$WA/CRT_Modules/Notes/Page.lua" 2>&1 | tail -20; echo "exit ${PIPESTATUS[0]}"; }
g "mechalerts" && { node run_mechalerts.js "$WA/CRT_Modules/Notes/Parse.lua" "$WA/CRT_Modules/Timeline/Data.lua" "$WA/CRT_Modules/Timeline/Database.lua" "$WA/CRT_Modules/Timeline/Reference.lua" "$WA/CRT_Modules/Timeline/Lanes.lua" "$WA/CRT_Modules/Timeline/AbilityTip.lua" "$WA/CRT_Modules/Alerts/Rules.lua" "$WA/CRT_Modules/Alerts/Engine.lua" "$WA/CRT_Core/Sound/Engine.lua" "$WA/CRT_Core/Sound/Auras.lua" "$WA/CRT_Modules/Alerts/Speech.lua" "$WA/CRT_Modules/Alerts/Reminders.lua" "$WA/CRT_Modules/Alerts/Draft.lua" "$WA/CRT_Modules/Alerts/SpellLookup.lua" "$WA/CRT_Modules/Alerts/ShieldSection.lua" "$WA/CRT_Modules/Alerts/SubTabs.lua" "$WA/CRT_Modules/Alerts/Fields.lua" "$WA/CRT_Modules/Alerts/Editor.lua" "$WA/CRT_Modules/Alerts/Colors.lua" "$WA/CRT_Core/UI/ScrollBar.lua" "$WA/CRT_Modules/Alerts/Special.lua" "$WA/CRT_Modules/Alerts/DebuffList.lua" "$WA/CRT_Modules/Alerts/DebuffListView.lua" "$WA/CRT_Modules/Alerts/ShieldPulls.lua" "$WA/CRT_Modules/Notes/MechLook.lua" "$WA/CRT_Modules/Notes/MechNote.lua" "$WA/CRT_Modules/Notes/Reminders.lua" "$WA/CRT_Modules/Alerts/InstantRelease.lua" "$WA/CRT_Modules/Notes/SpecialAlerts.lua" "$WA/CRT_Modules/Notes/SpecialDebuffLooks.lua" "$WA/CRT_Core/UI/Controls.lua" "$WA/CRT_Core/UI/Toggle.lua" 2>&1 | tail -20; echo "exit ${PIPESTATUS[0]}"; }
g "alerts timeline" && { node run_alerts_timeline.js "$WA/CRT_Modules/Timeline/Data.lua" "$WA/CRT_Modules/Timeline/Database.lua" "$WA/CRT_Modules/Timeline/Reference.lua" "$WA/CRT_Modules/Timeline/Lanes.lua" "$WA/CRT_Modules/Timeline/View.lua" "$WA/CRT_Modules/Alerts/Rules.lua" "$WA/CRT_Modules/Alerts/Engine.lua" "$WA/CRT_Modules/Alerts/Reminders.lua" "$WA/CRT_Core/Slash.lua" 2>&1 | tail -14; echo "exit ${PIPESTATUS[0]}"; }
g "alerts fields" && { node run_alerts_fields.js "$WA/CRT_Modules/Timeline/Data.lua" "$WA/CRT_Modules/Timeline/Database.lua" "$WA/CRT_Modules/Timeline/Reference.lua" "$WA/CRT_Modules/Timeline/Lanes.lua" "$WA/CRT_Modules/Alerts/Rules.lua" "$WA/CRT_Modules/Alerts/Engine.lua" "$WA/CRT_Modules/Alerts/Reminders.lua" "$WA/CRT_Core/Sound/Engine.lua" "$WA/CRT_Modules/Alerts/Speech.lua" 2>&1 | tail -14; echo "exit ${PIPESTATUS[0]}"; }
g "alerts notefields" && { node run_alerts_notefields.js "$WA/CRT_Modules/Alerts/Rules.lua" "$WA/CRT_Modules/Alerts/Engine.lua" "$WA/CRT_Modules/Alerts/Speech.lua" "$WA/CRT_Modules/Notes/Parse.lua" "$WA/CRT_Modules/Notes/Data.lua" "$WA/CRT_Modules/Notes/Engine.lua" "$WA/CRT_Modules/Alerts/Reminders.lua" "$WA/CRT_Core/Sound/Engine.lua" 2>&1 | tail -12; echo "exit ${PIPESTATUS[0]}"; }
g "alerts notewrite" && { node run_alerts_notewrite.js "$WA/CRT_Modules/Notes/Parse.lua" "$WA/CRT_Modules/Notes/Data.lua" 2>&1 | tail -10; echo "exit ${PIPESTATUS[0]}"; }
g "alert settings" && { node run_alert_settings.js "$WA" 2>&1 | tail -10; echo "exit ${PIPESTATUS[0]}"; }
g "mechnote" && { node run_mechnote.js "$WA" 2>&1 | tail -20; echo "exit ${PIPESTATUS[0]}"; }
g "assign" && { node run_assign.js "$WA" 2>&1 | tail -20; echo "exit ${PIPESTATUS[0]}"; }
g "ready lines" && { node run_ready_lines.js "$WA" 2>&1 | tail -20; echo "exit ${PIPESTATUS[0]}"; }
g "notes check" && { node run_notes_check.js "$WA" 2>&1 | tail -12; echo "exit ${PIPESTATUS[0]}"; }
g "alerts marks" && { node run_alerts_marks.js "$WA/CRT_Modules/Timeline/Data.lua" "$WA/CRT_Modules/Timeline/Database.lua" "$WA/CRT_Modules/Timeline/Reference.lua" "$WA/CRT_Modules/Timeline/Lanes.lua" "$WA/CRT_Modules/Alerts/Rules.lua" "$WA/CRT_Modules/Alerts/Engine.lua" "$WA/CRT_Modules/Notes/Parse.lua" "$WA/CRT_Modules/Notes/Data.lua" "$WA/CRT_Modules/Alerts/Reminders.lua" "$WA/CRT_Modules/Timeline/View.lua" "$WA/CRT_Data/Bosses/Registry.lua" "$WA/CRT_Dev/Tests/SamplePack/Season.lua" "$WA/CRT_Dev/Tests/SamplePack/NekzaliTheSoulcoiler.lua" 2>&1 | tail -10; echo "exit ${PIPESTATUS[0]}"; }
g "alerts layout" && { node run_alerts_layout.js "$WA/CRT_Modules/Alerts/Areas.lua" "$WA/CRT_Modules/Alerts/Icons.lua" "$WA/CRT_Modules/Alerts/Texts.lua" "$WA/CRT_Modules/Alerts/Bars.lua" "$WA/CRT_Modules/Alerts/Circles.lua" "$WA/CRT_Modules/Notes/Alert.lua" "$WA/CRT_Modules/Alerts/TimelineArea.lua" 2>&1 | tail -6; echo "exit ${PIPESTATUS[0]}"; }
g "alerts alertstab" && { node run_alerts_alertstab.js "$WA/CRT_Modules/Alerts/Rules.lua" "$WA/CRT_Modules/Alerts/Engine.lua" "$WA/CRT_Modules/Notes/Alert.lua" "$WA/CRT_Modules/Notes/Settings.lua" "$WA/CRT_Modules/Notes/AlertsTab.lua" "$WA/CRT_Modules/Notes/Parse.lua" "$WA/CRT_Modules/Notes/Render.lua" "$WA/CRT_Modules/Notes/Page.lua" "$WA/CRT_Modules/Alerts/Areas.lua" "$WA/CRT_Modules/Alerts/Bars.lua" "$WA/CRT_Modules/Alerts/Texts.lua" "$WA/CRT_Modules/Alerts/Icons.lua" "$WA/CRT_Modules/Alerts/Circles.lua" "$WA/CRT_Modules/Alerts/TimelineArea.lua" "$WA/CRT_Core/UI/Controls.lua" "$WA/CRT_Core/Core.lua" 2>&1 | tail -16; echo "exit ${PIPESTATUS[0]}"; }
g "notesettings" && { node run_notesettings.js "$WA/CRT_Modules/Notes/Settings.lua" "$WA/CRT_Modules/Notes/Page.lua" "$WA/CRT_Modules/Notes/Parse.lua" "$WA/CRT_Modules/Notes/Render.lua" 2>&1 | tail -4; echo "exit ${PIPESTATUS[0]}"; }
g "notestabs" && { node run_notestabs.js "$WA/CRT_Modules/Notes/Settings.lua" "$WA/CRT_Modules/Notes/Page.lua" "$WA/CRT_Modules/Notes/Parse.lua" "$WA/CRT_Modules/Notes/Render.lua" 2>&1 | tail -4; echo "exit ${PIPESTATUS[0]}"; }
g "alerts strip" && { node run_alerts_strip.js "$WA/CRT_Modules/Timeline/Data.lua" "$WA/CRT_Modules/Timeline/Database.lua" "$WA/CRT_Modules/Timeline/Reference.lua" "$WA/CRT_Modules/Timeline/Lanes.lua" "$WA/CRT_Modules/Alerts/Rules.lua" "$WA/CRT_Modules/Alerts/Engine.lua" "$WA/CRT_Modules/Notes/Parse.lua" "$WA/CRT_Modules/Notes/Data.lua" "$WA/CRT_Modules/Alerts/Reminders.lua" "$WA/CRT_Modules/Alerts/Saved.lua" "$WA/CRT_Modules/Timeline/View.lua" "$WA/CRT_Data/Bosses/Registry.lua" "$WA/CRT_Dev/Tests/SamplePack/Season.lua" "$WA/CRT_Dev/Tests/SamplePack/NekzaliTheSoulcoiler.lua" "$WA/CRT_Core/UI/Panel.lua" "$WA/CRT_Modules/Alerts/Cooldowns.lua" "$WA/CRT_Core/UI/Controls.lua" "$WA/CRT_Modules/Alerts/CooldownData.lua" "$WA/CRT_Modules/Groups/Data.lua" "$WA/CRT_Modules/Alerts/Draft.lua" "$WA/CRT_Modules/Alerts/Roster.lua" "$WA/CRT_Core/Sound/Engine.lua" "$WA/CRT_Dev/Tests/SamplePack/GameIDs.lua" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "alerts cooldowns" && { node run_alerts_cooldowns.js "$WA/CRT_Data/Bosses/Registry.lua" "$WA/CRT_Dev/Tests/SamplePack/Season.lua" "$WA/CRT_Dev/Tests/SamplePack/GameIDs.lua" "$WA/CRT_Modules/Alerts/CooldownData.lua" "$WA/CRT_Modules/Alerts/Cooldowns.lua" 2>&1 | tail -8; echo "exit ${PIPESTATUS[0]}"; }
g "controls" && { node run_controls.js "$WA" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "checkbox" && { node run_checkbox.js "$WA" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "confirm and undo" && { node run_confirm.js "$WA" 2>&1 | tail -60; echo "exit ${PIPESTATUS[0]}"; }
g "toplevel" && { node run_toplevel.js "$WA" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "previews" && { node run_previews.js "$WA" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "help" && { node run_help.js "$WA" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "tooltip spots" && { node run_tooltip_spots.js "$WA" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "help icons sit right" &&{ node run_help.js "$WA" lint 2>&1 | tail -140; echo "exit ${PIPESTATUS[0]}"; }
g "help one paragraph per option" && { node run_help_options.js "$WA" 2>&1 | tail -80; echo "exit ${PIPESTATUS[0]}"; }
g "themes" && { node run_themes.js "$WA" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "menu" && { node run_menu.js "$WA" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "findable" && { node run_findable.js "$W" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "game menu" && { node run_gamemenu.js "$W" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
# The game menu button (CRT_Core/UI/GameMenu.lua) is CRT's own frame: no CRT code (comments left out) calls the game menu's
# AddButton or touches its buttonPool, whose buttons the game reuses for Log Out and Exit Game. The first two inputs are
# planted mistakes it must find.
g "game menu keeps off Blizzard's buttons" && { scan() { awk '{ c = $0; sub(/--.*/, "", c); if (c ~ /AddButton|buttonPool/) print FILENAME ":" FNR ": " $0 }' "$@"; }; p1=$(echo 'GameMenuFrame:AddButton("x", fn)' | scan); p2=$(echo 'local b = GameMenuFrame.buttonPool:Acquire()' | scan); bad=$(find "$W" -name '*.lua' -not -path '*/.claude/*' -not -path '*/node_modules/*' | grep -vE "$NOT_TESTS" | tr '\n' '\0' | xargs -0 awk '{ c = $0; sub(/--.*/, "", c); if (c ~ /AddButton|buttonPool/) print FILENAME ":" FNR ": " $0 }'); if [ -z "$p1" ] || [ -z "$p2" ]; then echo "FAIL the lint misses a planted call"; elif [ ! -f "$W/CRT_Core/UI/GameMenu.lua" ]; then echo "FAIL CRT_Core/UI/GameMenu.lua is missing: the lint reads nothing"; elif [ -n "$bad" ]; then echo "FAIL CRT code calls the game menu's AddButton or uses its buttonPool:"; echo "$bad"; else echo "all passed"; fi; }
g "start" && { node run_start.js "$WA" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "addon" && { node run_addon.js "$WA" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "break timer" && { node run_breaktimer.js "$WA" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "battle res" && { node run_qol_brez.js "$WA" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "combat log" && { node run_combatlog.js "$WA" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "pace display" && { node run_pace_display.js "$W" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "placement" && { node run_placement.js "$WA" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "readycheck window" && { node run_readycheck_window.js "$WA" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "readycheck memory" && { node run_readycheck_memory.js "$WA" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "readycheck leader view" && { node run_readycheck_jobsleader.js "$WA" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "readycheck jobs" && { node run_readycheck_jobs.js "$WA" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "default positions" && { node run_default_positions.js "$WA" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "palette" && { node run_palette.js "$WA" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "scrollbar" && { node run_scrollbar.js "$WA" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
# The colours from before themes live only in CRT_Core/Themes.lua (the Default: Blizzard palette): code reads CRT.PALETTE. A saved
# colour's default or a data colour that matches one by chance says "not a theme colour" on its line.
g "old Modern colours only in Themes.lua" && { bad=$(grep -rniE '1c1410|2a1f19|4d3c30|70503a|c78f5c|deba8f|f2e6d6|0\.11, *0\.078, *0\.063|0\.165, *0\.122, *0\.098|0\.30?, *0\.235, *0\.188|0\.44, *0\.31, *0\.22|0\.78, *0\.56, *0\.36|0\.87, *0\.73, *0\.56|0\.95, *0\.90?, *0\.84' --include=*.lua --exclude-dir=.claude --exclude-dir=node_modules "$W" | grep -vE "$NOT_TESTS" | grep -v "Themes\.lua:" | grep -v "not a theme colour"); if [ -n "$bad" ]; then echo "FAIL an old Modern colour outside CRT_Core/Themes.lua (read CRT.PALETTE):"; echo "$bad"; else echo "all passed"; fi; }
# The same colours written apart (on and 0.78 or 0.3, on and 0.56 or 0.24, ...): a line holding every part of one.
g "old Modern colours, split" && { bad=""; for t in "0.11 0.078 0.063" "0.165 0.122 0.098" "0.30? 0.235 0.188" "0.30? 0.24 0.19" "0.44 0.31 0.22" "0.78 0.56" "0.87 0.73 0.56" "0.95 0.90? 0.84"; do set -- $t; hits=$(grep -rnE "(^|[^0-9.])$1([^0-9]|$)" --include=*.lua --exclude-dir=.claude --exclude-dir=node_modules "$W" | grep -vE "$NOT_TESTS" | grep -v "Themes.lua:" | grep -v "not a theme colour"); shift; for n in "$@"; do hits=$(echo "$hits" | grep -E "(^|[^0-9.])$n([^0-9]|$)"); done; [ -n "$hits" ] && bad=$(printf '%s\n%s' "$bad" "$hits"); done; if [ -n "$bad" ]; then echo "FAIL an old Modern colour written apart, outside CRT_Core/Themes.lua (read CRT.PALETTE):"; echo "$bad"; else echo "all passed"; fi; }
# Status reds, oranges and greens and heading gold in the modules come from the theme (UI.GoodText, UI.WarnText, UI.BadText,
# UI.HeadingText, UI.Color, UI.Tint "heading"/"good"/"warn"/"bad"; CRT_Dev/StyleGuide.md). Allowed: tooltip lines (the game's
# frame keeps the game's gold) and a line saying "not a theme colour" (the style guide's list of fixed colours).
g "status and heading colours from the theme" && { bad=$(grep -rniE 'ff6060|ff4040|1eff00|ffd100|80ff80|60ff60|40ff40|55dd55|ff8080|ff3030|(cff|")(ff8040|ff8a40|ff8060|ff6040)|(^|[^0-9.])(1, *0\.82, *0|0\.4, *1, *0\.4|1, *0\.3, *0\.3|0\.9, *0\.2, *0\.2|0\.9, *0\.15, *0\.15|0\.3, *0\.85, *0\.3|1, *0\.55, *0\.1|1, *0\.5, *0\.25)([^.0-9]|$)' --include=*.lua "$W/CRT_Modules" | grep -v "GameTooltip" | grep -v "not a theme colour"); if [ -n "$bad" ]; then echo "FAIL a hard-coded status or heading colour in CRT_Modules (use UI.GoodText, UI.WarnText, UI.BadText, UI.HeadingText or UI.Color):"; echo "$bad"; else echo "all passed"; fi; }
g "notes share" && { node run_notes_share.js "$WA/CRT_Modules/Notes/Parse.lua" "$WA/CRT_Modules/Notes/Data.lua" "$WA/CRT_Modules/Notes/Comm.lua" "$WA/CRT_Modules/Notes/Settings.lua" "$WA/CRT_Modules/Notes/Page.lua" "$WA/CRT_Modules/Notes/Render.lua" 2>&1 | tail -8; echo "exit ${PIPESTATUS[0]}"; }
g "notes render" && { node run_notes_render.js "$WA/CRT_Modules/Notes/Parse.lua" "$WA/CRT_Modules/Notes/Data.lua" "$WA/CRT_Modules/Notes/Render.lua" "$WA/CRT_Modules/Notes/Settings.lua" "$WA/CRT_Modules/Notes/Page.lua" 2>&1 | tail -10; echo "exit ${PIPESTATUS[0]}"; }
g "notes editor" && { node run_notes_editor.js "$WA/CRT_Modules/Notes/Parse.lua" "$WA/CRT_Modules/Notes/Data.lua" "$WA/CRT_Modules/Notes/Engine.lua" "$WA/CRT_Modules/Notes/EditModel.lua" "$WA/CRT_Modules/Notes/Render.lua" "$WA/CRT_Modules/Notes/EditorWindow.lua" "$WA/CRT_Modules/Notes/Settings.lua" "$WA/CRT_Modules/Notes/Page.lua" "$WA/CRT_Modules/Notes/Links.lua" "$WA/CRT_Modules/Notes/EditorLinks.lua" "$WA/CRT_Modules/Notes/Palette.lua" "$WA/CRT_Modules/Notes/MechNote.lua" "$WA/CRT_Modules/Notes/Assign.lua" "$WA/CRT_Modules/Notes/AssignBlock.lua" "$WA/CRT_Modules/Notes/AssignTab.lua" "$WA/CRT_Modules/Notes/EditorAssign.lua" "$WA/CRT_Modules/Interrupts/NoteBlock.lua" "$WA/CRT_Modules/Notes/Check.lua" "$WA/CRT_Modules/Notes/EditorCheck.lua" "$WA/CRT_Modules/Notes/EditorLines.lua" "$WA/CRT_Modules/Notes/EditorUndo.lua" 2>&1 | tail -34; echo "exit ${PIPESTATUS[0]}"; }
g "note markers" && { node run_note_markers.js "$W" 2>&1 | tail -80; echo "exit ${PIPESTATUS[0]}"; }
g "notes history" && { node run_notes_history.js "$WA/CRT_Modules/Notes/Parse.lua" "$WA/CRT_Modules/Notes/Data.lua" "$WA/CRT_Modules/Notes/Diff.lua" "$WA/CRT_Modules/Notes/Engine.lua" "$WA/CRT_Modules/Notes/EditModel.lua" "$WA/CRT_Modules/Notes/Render.lua" "$WA/CRT_Modules/Notes/HistoryWindow.lua" "$WA/CRT_Modules/Notes/EditorWindow.lua" "$WA/CRT_Modules/Notes/Settings.lua" "$WA/CRT_Modules/Notes/Page.lua" "$WA/CRT_Modules/Notes/Palette.lua" 2>&1 | tail -14; echo "exit ${PIPESTATUS[0]}"; }
g "notes links" && { node run_notes_links.js "$WA/CRT_Modules/Notes/Parse.lua" "$WA/CRT_Modules/Notes/Data.lua" "$WA/CRT_Modules/Notes/EditModel.lua" "$WA/CRT_Modules/Notes/Links.lua" "$WA/CRT_Core/MarkerText.lua" 2>&1 | tail -22; echo "exit ${PIPESTATUS[0]}"; }
g "note targets" && { node run_note_targets.js "$WA/CRT_Core/MarkerText.lua" "$WA/CRT_Modules/Notes/Parse.lua" "$WA/CRT_Core/Integrations/NoteTargets.lua" "$WA/CRT_Core/Integrations/NSRT.lua" "$WA/CRT_Core/Integrations/MRT.lua" 2>&1 | tail -10; echo "exit ${PIPESTATUS[0]}"; }
g "alerts personalwin" &&{ node run_alerts_personalwin.js "$WA/CRT_Data/Bosses/Registry.lua" "$WA/CRT_Dev/Tests/SamplePack/Season.lua" "$WA/CRT_Dev/Tests/SamplePack/NekzaliTheSoulcoiler.lua" "$WA/CRT_Modules/Alerts/Rules.lua" "$WA/CRT_Modules/Alerts/Engine.lua" "$WA/CRT_Modules/Notes/Parse.lua" "$WA/CRT_Modules/Notes/Data.lua" "$WA/CRT_Modules/Notes/Engine.lua" "$WA/CRT_Modules/Notes/Window.lua" "$WA/CRT_Modules/Interrupts/NoteBlock.lua" "$WA/CRT_Modules/Timeline/Data.lua" "$WA/CRT_Modules/Timeline/Database.lua" "$WA/CRT_Modules/Timeline/Reference.lua" "$WA/CRT_Modules/Alerts/Reminders.lua" 2>&1 | tail -10; echo "exit ${PIPESTATUS[0]}"; }
g "note window perf" && { node run_note_window_perf.js "$WA/CRT_Modules/Alerts/Rules.lua" "$WA/CRT_Modules/Alerts/Engine.lua" "$WA/CRT_Modules/Notes/Parse.lua" "$WA/CRT_Modules/Notes/Data.lua" "$WA/CRT_Modules/Notes/Engine.lua" "$WA/CRT_Modules/Groups/Data.lua" "$WA/CRT_Modules/Notes/Window.lua" 2>&1 | tail -10; echo "exit ${PIPESTATUS[0]}"; }
g "notes idle memory" && { node run_notes_idle_memory.js "$WA/CRT_Modules/Alerts/Rules.lua" "$WA/CRT_Modules/Alerts/Engine.lua" "$WA/CRT_Modules/Notes/Parse.lua" "$WA/CRT_Modules/Notes/Data.lua" "$WA/CRT_Modules/Notes/Engine.lua" "$WA/CRT_Modules/Groups/Data.lua" "$WA/CRT_Modules/Notes/Window.lua" 2>&1 | tail -16; echo "exit ${PIPESTATUS[0]}"; }
g "note highlights" && { node run_note_highlights.js "$W" 2>&1 | tail -160; echo "exit ${PIPESTATUS[0]}"; }
g "alerts rehearsal" && { node run_alerts_rehearsal.js "$WA/CRT_Data/Bosses/Registry.lua" "$WA/CRT_Dev/Tests/SamplePack/Season.lua" "$WA/CRT_Dev/Tests/SamplePack/NekzaliTheSoulcoiler.lua" "$WA/CRT_Modules/Groups/Data.lua" "$WA/CRT_Modules/Alerts/Rules.lua" "$WA/CRT_Modules/Alerts/Engine.lua" "$WA/CRT_Core/Sound/Engine.lua" "$WA/CRT_Modules/Alerts/Speech.lua" "$WA/CRT_Modules/Notes/Parse.lua" "$WA/CRT_Modules/Notes/Data.lua" "$WA/CRT_Modules/Notes/Engine.lua" "$WA/CRT_Modules/Notes/Window.lua" "$WA/CRT_Modules/Timeline/Data.lua" "$WA/CRT_Modules/Timeline/Database.lua" "$WA/CRT_Modules/Timeline/Reference.lua" "$WA/CRT_Modules/Alerts/Roster.lua" "$WA/CRT_Modules/Alerts/Reminders.lua" "$WA/CRT_Modules/Alerts/Areas.lua" "$WA/CRT_Modules/Alerts/Bars.lua" "$WA/CRT_Modules/Alerts/Icons.lua" 2>&1 | tail -20; echo "exit ${PIPESTATUS[0]}"; }
g "reference types" && { node run_reftypes.js "$W" 2>&1 | tail -2; }
g "ability labels" && { node run_ability_labels.js "$W" 2>&1 | tail -60; echo "exit ${PIPESTATUS[0]}"; }
g "ability types" && { node run_ability_types.js "$W" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "drag starts from the mouse" && { bad=$(grep -rn "StartMoving" --include=*.lua --exclude-dir=.claude --exclude-dir=node_modules "$W" | grep -vE "$NOT_TESTS" | grep -v "WindowLog.lua" | grep -v "StartMoving(true)"); if [ -n "$bad" ]; then echo "FAIL StartMoving without true:"; echo "$bad"; else echo "all passed"; fi; }
# Every tooltip is placed by UI.TooltipOwner (CRT_Core/UI/Tooltip.lua), so General Settings' Tooltip position reaches it, or
# its area's own (Loot History, Loot Master, Timeline: run_help.js checks they pass it). The exceptions (the Loot Master item
# tabs on the game's spot, the Encounter Journal button) pass a flag to the helper and are listed in its comment; the item
# tabs on a side of the window use its UI.TooltipOutside; none call SetOwner or GameTooltip_SetDefaultAnchor themselves.
g "tooltips through UI.TooltipOwner" && { bad=$(grep -rnE '[:.]SetOwner\b|GameTooltip_SetDefaultAnchor\b' --include=*.lua --exclude-dir=.claude --exclude-dir=node_modules "$W" | sed 's#\\#/#g' | grep -vE "$NOT_TESTS" | grep -v "/CRT_Core/UI/Tooltip\.lua:"); if [ -n "$bad" ]; then echo "FAIL a tooltip placed outside UI.TooltipOwner (CRT_Core/UI/Tooltip.lua):"; echo "$bad"; else echo "all passed"; fi; }
g "two looks, no third" && { bad=$(grep -rnE 'IsFlat|ui\.style|"minimal"|Minimal black' --include=*.lua --exclude-dir=.claude --exclude-dir=node_modules "$W" | grep -vE "$NOT_TESTS"); if [ -n "$bad" ]; then echo "FAIL code still reads the removed third look:"; echo "$bad"; else echo "all passed"; fi; }
g "fit text" && { node run_fittext.js "$W" 2>&1 | tail -1; }
g "text fits at 22 pt" && { node run_textfit.js "$W" 2>&1 | tail -60; echo "exit ${PIPESTATUS[0]}"; }
g "text buttons size from their labels" && { node run_textfit_lint.js "$W" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "gear" && { node run_gear.js "$W" 2>&1 | tail -12; echo "exit ${PIPESTATUS[0]}"; }
g "gearchecker data" && { node run_gearchecker_data.js "$W" 2>&1 | tail -12; echo "exit ${PIPESTATUS[0]}"; }
g "gearchecker comm" && { node run_gearchecker_comm.js "$W" 2>&1 | tail -12; echo "exit ${PIPESTATUS[0]}"; }
g "gear probe" && { node run_gearprobe.js "$W" 2>&1 | tail -12; echo "exit ${PIPESTATUS[0]}"; }
g "gearchecker page" && { node run_gearchecker_page.js "$W" 2>&1 | tail -12; echo "exit ${PIPESTATUS[0]}"; }
g "loot rclc" && { node run_loot_rclc.js "$W" 2>&1 | tail -6; echo "exit ${PIPESTATUS[0]}"; }
g "loot teams" && { node run_loot_teams.js "$W" 2>&1 | tail -20; echo "exit ${PIPESTATUS[0]}"; }
g "lootmaster data" && { node run_lootmaster_data.js "$W" 2>&1 | tail -6; echo "exit ${PIPESTATUS[0]}"; }
g "lootmaster comm" && { node run_lootmaster_comm.js "$W" 2>&1 | tail -6; echo "exit ${PIPESTATUS[0]}"; }
g "lootmaster gear" && { node run_lootmaster_gear.js "$W" 2>&1 | tail -12; echo "exit ${PIPESTATUS[0]}"; }
g "lootmaster sync" && { node run_lootmaster_sync.js "$W" 2>&1 | tail -6; echo "exit ${PIPESTATUS[0]}"; }
g "lootmaster autopass" && { node run_lootmaster_autopass.js "$W" 2>&1 | tail -6; echo "exit ${PIPESTATUS[0]}"; }
g "lootmaster looting" && { node run_lootmaster_looting.js "$W" 2>&1 | tail -6; echo "exit ${PIPESTATUS[0]}"; }
g "lootmaster rolls" && { node run_lootmaster_rolls.js "$W" 2>&1 | tail -12; echo "exit ${PIPESTATUS[0]}"; }
g "lootmaster boss loot window" && { node run_lootmaster_bosswin.js "$W" 2>&1 | tail -12; echo "exit ${PIPESTATUS[0]}"; }
g "lootmaster test boss kill" && { node run_lootmaster_testkill.js "$W" 2>&1 | tail -12; echo "exit ${PIPESTATUS[0]}"; }
g "lootmaster tonight" && { node run_lootmaster_tonight.js "$W" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "lootmaster add and end" && { node run_lootmaster_addend.js "$W" 2>&1 | tail -12; echo "exit ${PIPESTATUS[0]}"; }
g "lootmaster persist" && { node run_lootmaster_persist.js "$W" 2>&1 | tail -12; echo "exit ${PIPESTATUS[0]}"; }
g "RollOnLoot only in the auto-pass gate" && { bad=$(grep -rlnE "RollOnLoot|ConfirmLootRoll" --include=*.lua --exclude-dir=.claude --exclude-dir=node_modules "$W" | sed 's#\\#/#g' | grep -vE "$NOT_TESTS" | grep -v "/LootMaster/AutoPass\.lua$" | grep -v "/Dev/LootProbe\.lua$"); if [ -n "$bad" ]; then echo "FAIL RollOnLoot or ConfirmLootRoll outside CRT_Modules/LootMaster/AutoPass.lua (CRT_Dev/Dev/LootProbe.lua is exempt):"; echo "$bad"; else echo "all passed"; fi; }
g "lootmaster layout" && { node run_lootmaster_layout.js "$W" 2>&1 | tail -12; echo "exit ${PIPESTATUS[0]}"; }
g "lootmaster score" && { node run_lootmaster_score.js "$W" 2>&1 | tail -6; echo "exit ${PIPESTATUS[0]}"; }
g "lootmaster score teams" && { node run_lootmaster_score_teams.js "$W" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "lootmaster ui" && { node run_lootmaster_ui.js "$W" 2>&1 | tail -6; echo "exit ${PIPESTATUS[0]}"; }
g "lootmaster windows" && { node run_lootmaster_windows.js "$W" 2>&1 | tail -8; echo "exit ${PIPESTATUS[0]}"; }
g "lootmaster popup" && { node run_lootmaster_popup.js "$W" 2>&1 | tail -12; echo "exit ${PIPESTATUS[0]}"; }
g "requests" && { node run_requests.js "$W" 2>&1 | tail -20; echo "exit ${PIPESTATUS[0]}"; }
g "whats new" && { node run_whatsnew.js "$W" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "team" && { node run_team.js "$W" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "team select" && { node run_team_select.js "$W" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "team merge" && { node run_team_merge.js "$W" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "core comm" && { node run_core_comm.js "$W" 2>&1 | tail -20; echo "exit ${PIPESTATUS[0]}"; }
g "interrupts lattice" && { node run_interrupts_lattice.js "$W" 2>&1 | tail -20; echo "exit ${PIPESTATUS[0]}"; }
g "interrupts setup" && { node run_interrupts_setup.js "$W" 2>&1 | tail -20; echo "exit ${PIPESTATUS[0]}"; }
g "interrupts data" &&{ node run_interrupts_data.js "$W" 2>&1 | tail -20; echo "exit ${PIPESTATUS[0]}"; }
g "interrupts anchor" && { node run_interrupts_anchor.js "$W" 2>&1 | tail -20; echo "exit ${PIPESTATUS[0]}"; }
g "interrupts plates" && { node run_interrupts_plates.js "$W" 2>&1 | tail -20; echo "exit ${PIPESTATUS[0]}"; }
g "interrupts reminder" && { node run_interrupts_reminder.js "$W" 2>&1 | tail -20; echo "exit ${PIPESTATUS[0]}"; }
g "interrupts note" && { node run_interrupts_note.js "$W" 2>&1 | tail -20; echo "exit ${PIPESTATUS[0]}"; }
g "kick view" && { node run_kick_view.js "$W" 2>&1 | tail -20; echo "exit ${PIPESTATUS[0]}"; }
g "interrupts comm"&&{ node run_interrupts_comm.js "$W" 2>&1 | tail -20; echo "exit ${PIPESTATUS[0]}"; }
g "interrupts page" && { node run_interrupts_page.js "$W" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "addon check" && { node run_addoncheck.js "$W" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "addon check old versions" && { node run_addoncheck_hello.js "$W" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "tattlebot team" && { node run_tattle.js "$W" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "team filters" && { node run_team_filters.js "$W" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "season stats" && { node run_seasonstats.js "$W" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "season recap" && { node run_season_recap.js "$W" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "season recap teams" && { node run_season_recap_teams.js "$W" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "season recap all characters" && { node run_season_recap_allchars.js "$W" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "season export" && { node run_season_export.js "$W" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "season progression" && { node run_season_progress.js "$W" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "season off nights" && { node run_season_offnights.js "$W" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "season no raid" && { node run_season_noraid.js "$W" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "season shared nights" && { node run_season_splits.js "$W" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "season start night" && { node run_season_startnight.js "$W" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "season progression recap" && { node run_season_progress_recap.js "$W" 2>&1 | tail -60; echo "exit ${PIPESTATUS[0]}"; }
g "season against plan" && { node run_season_perboss.js "$W" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "season colour by plan" && { node run_season_colourplan.js "$W" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "season repairs" && { node run_seasonrepairs.js "$W" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "lootmaster filter" && { node run_lootmaster_filter.js "$W" 2>&1 | tail -6; echo "exit ${PIPESTATUS[0]}"; }
g "loot wishlist" && { node run_loot_wishlist.js "$W" 2>&1 | tail -250; echo "exit ${PIPESTATUS[0]}"; }
g "loot wishlists saved" && { node run_loot_wishlists_saved.js "$W" 2>&1 | tail -250; echo "exit ${PIPESTATUS[0]}"; }
g "debuffs" && { node run_debuffs.js "$W" 2>&1 | tail -12; echo "exit ${PIPESTATUS[0]}"; }
g "consumables dock" && { node run_consumables_dock.js "$W" 2>&1 | tail -12; echo "exit ${PIPESTATUS[0]}"; }
g "consumables page" && { node run_consumables_page.js "$W" 2>&1 | tail -12; echo "exit ${PIPESTATUS[0]}"; }
g "game ids" && { node run_gameids.js "$W" 2>&1 | tail -60; echo "exit ${PIPESTATUS[0]}"; }
# Class cooldowns the game took out stay out of every pack's GameIDs.lua (warcraft.wiki.gg, 2026-10-24): Holy Word: Salvation
# 265202 and Rapture 47536 (removed in 11.1.0), Emerald Communion 370960 (a PvP talent since 12.0.0), Evangelism's old ID 246287.
g "removed cooldowns stay out" && { bad=$(grep -rnE 'spellID *= *(265202|47536|370960|246287)([^0-9]|$)' --include=*.lua "$W/CRT_Data/Seasons"); if [ -n "$bad" ]; then echo "FAIL a removed class cooldown is back in a season pack:"; echo "$bad"; else echo "all passed"; fi; }
g "late data" && { node run_late.js "$W/CRT_Modules/Late/Data.lua" 2>&1 | tail -6; echo "exit ${PIPESTATUS[0]}"; }
g "late page" && { node run_latepage.js "$W/CRT_Modules/Late/Data.lua" "$W/CRT_Modules/Late/Page.lua" "$W/CRT_Core/Core.lua" 2>&1 | tail -44; echo "exit ${PIPESTATUS[0]}"; }
g "groups extras" && { node run_groups_extras.js "$W" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "groups sort" && { node run_groups_sort.js "$W" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "roster share" && { node run_roster_share.js "$W" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "spec cache" && { node run_spec_cache.js "$W" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "spec words" && { node run_spec_words.js "$W" 2>&1 | tail -150; echo "exit ${PIPESTATUS[0]}"; }
g "invites" && { node run_invites.js "$W" 2>&1 | tail -80; echo "exit ${PIPESTATUS[0]}"; }
g "clearprobe" && { node run_clearprobe.js "$W" 2>&1 | tail -60; echo "exit ${PIPESTATUS[0]}"; }
g "auraprobe" && { node run_auraprobe.js "$W" 2>&1 | tail -60; echo "exit ${PIPESTATUS[0]}"; }
g "absorbprobe" && { node run_absorbprobe.js "$W" 2>&1 | tail -60; echo "exit ${PIPESTATUS[0]}"; }
g "bossdebug" && { node run_bossdebug.js "$W" 2>&1 | tail -140; echo "exit ${PIPESTATUS[0]}"; }
g "dev page" && { node run_devpage.js "$W" 2>&1 | tail -80; echo "exit ${PIPESTATUS[0]}"; }
g "markerprobe" && { node run_markerprobe.js "$W" 2>&1 | tail -60; echo "exit ${PIPESTATUS[0]}"; }
g "markers" &&{ node run_markers.js "$W" 2>&1 | tail -160; echo "exit ${PIPESTATUS[0]}"; }
g "marker bar" && { node run_marker_bar.js "$W" 2>&1 | tail -60; echo "exit ${PIPESTATUS[0]}"; }
g "macros" && { node run_macros.js "$W" 2>&1 | tail -24; echo "exit ${PIPESTATUS[0]}"; }
g "marker macros tab" && { node run_markermacros.js "$W" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "layout check" && { node run_layoutcheck.js "$W" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "Lua 5.1 upvalue limit (60 per function; the harnesses run a newer Lua that allows 255)" && { node lua-upvalue-check.cjs "$W" | grep -v "^OK"; up=${PIPESTATUS[0]}; if [ "$up" = "0" ]; then echo "all passed"; else echo "FAIL a function has more than 60 upvalues"; fi; }
g "boss route" && { node run_bossroute.js "$W" 2>&1 | tail -1; }
g "season ids" && { node run_seasonids.js "$W" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "season purge" && { node run_seasonpurge.js "$W" 2>&1 | tail -250; echo "exit ${PIPESTATUS[0]}"; }
g "journal export" && { node run_journal_export.js "$W" 2>&1 | tail -2; echo "exit ${PIPESTATUS[0]}"; }
g "ability tip" && { node run_ability_tip.js "$W" 2>&1 | tail -80; echo "exit ${PIPESTATUS[0]}"; }
g "journal walk" && { node run_journal_walk.js "$W" 2>&1 | tail -2; echo "exit ${PIPESTATUS[0]}"; }
g "timeline healers" && { node run_timeline_healers.js "$W" 2>&1 | tail -300; echo "exit ${PIPESTATUS[0]}"; }
g "timeline slots" && { node run_timeline_slots.js "$W" 2>&1 | tail -300; echo "exit ${PIPESTATUS[0]}"; }
g "healer order" && { node run_healer_order.js "$W" 2>&1 | tail -200; echo "exit ${PIPESTATUS[0]}"; }
g "tour" && { node run_tour.js "$W" 2>&1 | tail -80; echo "exit ${PIPESTATUS[0]}"; }
g "winlog" && { node run_winlog.js "$W" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "memprobe" && { node run_memprobe.js "$W" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "layout editor memory" && { node run_layouteditor_memory.js "$W" 2>&1 | tail -20; echo "exit ${PIPESTATUS[0]}"; }
g "timeline undo" && { node run_timeline_undo.js "$W" 2>&1 | tail -3; echo "exit ${PIPESTATUS[0]}"; }
g "timeline import" && { node run_timeline_import.js "$W" 2>&1 | tail -30; echo "exit ${PIPESTATUS[0]}"; }
g "timeline share" && { node run_timeline_share.js "$W" 2>&1 | tail -40; echo "exit ${PIPESTATUS[0]}"; }
g "notes order" && { node run_notesorder.js "$W" 2>&1 | tail -1; }
g "timeline rehearsal" && { node run_timeline_rehearsal.js "$W/CRT_Modules/Timeline/Rehearsal.lua" 2>&1 | tail -15; echo "exit ${PIPESTATUS[0]}"; }
g "timeline rehearsal window" && { node run_timeline_rehearsalwin.js "$W/CRT_Modules/Timeline/Rehearsal.lua" "$W/CRT_Modules/Timeline/RehearsalWindow.lua" 2>&1 | tail -15; echo "exit ${PIPESTATUS[0]}"; }
g "runner catches a failing harness" && { bash runner_selftest.sh 2>&1 | tail -20; echo "exit ${PIPESTATUS[0]}"; }
