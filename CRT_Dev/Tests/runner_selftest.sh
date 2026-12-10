#!/usr/bin/env bash
# Proves the runner fails the suite on a harness that exits non-zero or fails to load, run serially or in parallel. Builds a
# throwaway suite in a temp folder (the real test.sh, runner_lib.sh and run_parallel.sh, a stub run_all.sh, good, slow and
# broken harnesses), runs test.sh on it and checks the verdict and the log. No failing harness is left in the real suite.
# Prints "ok ..." / "FAIL ..." lines.
here="$(cd "$(dirname "$0")" && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cp "$here/test.sh" "$here/runner_lib.sh" "$here/run_parallel.sh" "$here/lua-syntax-check.cjs" "$tmp/"
cat > "$tmp/run_all.sh" <<'STUB'
W="$1"
cd "$(dirname "$0")"
. ./runner_lib.sh
crt_parallel "$W"
[ -n "$SLOW" ] && g "slow" && { node slow.js 2>&1 | tail -5; echo "exit ${PIPESTATUS[0]}"; }
g "good" && { node good.js 2>&1 | tail -5; echo "exit ${PIPESTATUS[0]}"; }
[ -n "$BREAK" ] && g "crashes" && { node crash.js 2>&1 | tail -1; }
[ -n "$BREAK" ] && g "load error" && { node loaderr.js 2>&1 | tail -5; echo "exit ${PIPESTATUS[0]}"; }
STUB
echo "console.log('ok fine');" > "$tmp/good.js"
echo "console.log('ok before'); process.exit(3);" > "$tmp/crash.js"
echo "throw new Error('cannot load');" > "$tmp/loaderr.js"
echo "console.log('ok slow start'); setTimeout(() => console.log('ok slow end'), 1500);" > "$tmp/slow.js"
run() { env "$@" bash "$tmp/test.sh" "$tmp" 2>&1; }
n=0; bad=0
check() { n=$((n + 1)); if eval "$2"; then echo "ok $1"; else echo "FAIL $1"; bad=$((bad + 1)); fi; }
good=$(run BREAK=)
check "a suite of passing harnesses gives RESULT: PASS" '[[ "$good" == *"RESULT: PASS"* ]]'
broken=$(run BREAK=1)
check "a harness that exits non-zero gives RESULT: FAIL" '[[ "$broken" == *"RESULT: FAIL"* ]]'
check "the failure names the group that crashed with no exit echo" '[[ "$broken" == *"FAIL group \"crashes\" exited with code 3"* ]]'
check "the failure names the group that failed to load" '[[ "$broken" == *"FAIL group \"load error\" exited with code 1"* ]]'
check "the summary keeps the Tests: line" '[[ "$broken" == *"Tests: 3 groups"* ]]'
# Parallel: the slow first group ends last, yet the log keeps the run order, each group's lines together, and the same
# verdict, counts and lines as the serial run (CRT_JOBS=1).
par=$(run CRT_JOBS=4 SLOW=1 BREAK=1); parlog=$(cat "$tmp/last-run.txt")
ser=$(run CRT_JOBS=1 SLOW=1 BREAK=1); serlog=$(cat "$tmp/last-run.txt")
order=$(echo "$parlog" | grep '^== ' | paste -sd '|')
check "a parallel run gives RESULT: FAIL for a failing group" '[[ "$par" == *"RESULT: FAIL"* ]]'
check "a parallel run names the group that crashed" '[[ "$par" == *"FAIL group \"crashes\" exited with code 3"* ]]'
check "a parallel run counts every group" '[[ "$par" == *"Tests: 4 groups, 3 checks passed."* ]]'
check "a parallel run keeps the groups in run order" '[ "$order" = "== slow|== good|== crashes|== load error" ]'
check "a parallel run keeps a group's lines together" '[ "$(echo "$parlog" | grep -A3 "^== slow" | paste -sd "|")" = "== slow|ok slow start|ok slow end|exit 0" ]'
check "a parallel run logs the same lines as a serial run" '[ "$parlog" = "$serlog" ] && [ "${par%%RESULT*}" = "${ser%%RESULT*}" ]'
[ "$bad" = "0" ] || exit 1
