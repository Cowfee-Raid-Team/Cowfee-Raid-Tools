#!/usr/bin/env bash
# Runs run_all.sh's groups side by side: run_all.sh hands a full run (no ONLY) to this script. It asks run_all.sh for its
# group names (CRT_LIST: g writes each name to that file and runs nothing), runs ONLY="<name>" bash run_all.sh once per
# group as parallel jobs, each into its own file, then prints the files in run_all.sh's order. So the log has the same
# groups, lines and order as a serial run, one group's lines together, and test.sh reads it unchanged.
#   CRT_JOBS=<n>   jobs at once (default: the number of CPUs, at most 16); CRT_JOBS=1 is the old serial run in run_all.sh
W="$1"
cd "$(dirname "$0")"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

jobs="${CRT_JOBS:-}"
if ! [[ "$jobs" =~ ^[1-9][0-9]*$ ]]; then
  jobs=$(nproc 2>/dev/null || echo "${NUMBER_OF_PROCESSORS:-4}")
  [[ "$jobs" =~ ^[1-9][0-9]*$ ]] || jobs=4
  [ "$jobs" -gt 16 ] && jobs=16
fi

# The names in run order, each once: ONLY runs every group of that name, so a repeated name is one job, at its first place.
CRT_LIST="$tmp/list" bash ./run_all.sh "$W" > /dev/null 2>&1
names=()
while IFS= read -r n; do names+=("$n"); done < <(awk '!seen[$0]++' "$tmp/list" 2>/dev/null)
if [ "${#names[@]}" = "0" ]; then echo "FAIL run_all.sh listed no groups"; exit 1; fi

# The slowest groups start first (seconds from a timed run, 2026-12-09), so a long one never starts last. A name missing
# from run_all.sh is passed over; every other group follows in run order.
slowest=("notes editor" "alerts strip" "mechalerts" "lootmaster autopass" "text fits at 22 pt" "alerts marks" "readycheck memory"
  "alerts timelinearea" "assign" "note window perf" "alerts notes" "timeline healers" "loot wishlists saved" "loot wishlist"
  "voices" "season purge" "notes check" "timeline slots" "addon" "note highlights" "alerts editor" "gearchecker page")
order=()
declare -A first
for s in "${slowest[@]}"; do
  for i in "${!names[@]}"; do
    if [ "${names[$i]}" = "$s" ] && [ -z "${first[$i]}" ]; then order+=("$i"); first[$i]=1; fi
  done
done
for i in "${!names[@]}"; do [ -z "${first[$i]}" ] && order+=("$i"); done

running=0
for i in "${order[@]}"; do
  if [ "$running" -ge "$jobs" ]; then wait -n; running=$((running - 1)); fi
  ONLY="${names[$i]}" bash ./run_all.sh "$W" > "$tmp/$i.out" 2>&1 &
  running=$((running + 1))
done
wait

# A group whose job printed nothing (it never ran, or its shell died) still shows, and fails the run.
for i in "${!names[@]}"; do
  if grep -aq '^== ' "$tmp/$i.out" 2>/dev/null; then
    cat "$tmp/$i.out"
  else
    echo "== ${names[$i]}"
    echo "FAIL group \"${names[$i]}\" printed nothing in the parallel run"
  fi
done
