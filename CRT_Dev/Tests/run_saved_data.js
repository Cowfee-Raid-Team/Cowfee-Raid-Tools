// CRT_Dev/Tools/check-saved-data.js on made-up Season 2 data (fixtures/saved_s2_sample.lua): a login, Season 3
// activated and back, and the data is as it was but for the new empty season table. Then the tool must catch a change:
// the same data from before a migration this build runs (the Timeline's grid moved to Auto once) is reported.
// Usage: node run_saved_data.js <addon folder>
const fs = require('fs');
const os = require('os');
const path = require('path');
const { spawnSync } = require('child_process');
const root = process.argv[2];
if (!root) throw new Error('Usage: node run_saved_data.js <addon folder>');
const tool = path.join(root, 'CRT_Dev/Tools/check-saved-data.js');
const fixture = path.join(root, 'CRT_Dev/Tests/fixtures/saved_s2_sample.lua');
let failed = 0;
const check = (ok, text) => { console.log((ok ? 'ok ' : 'FAIL ') + text); if (!ok) failed++; };
const run = file => spawnSync(process.execPath, [tool, file, root], { encoding: 'utf8', env: process.env, timeout: 300000 });

// the made-up data, unchanged through the four sessions
const r = run(fixture);
const out = r.stdout || '';
if (r.status !== 0) console.log(out + (r.stderr || ''));
check(r.status === 0 && /RESULT: UNCHANGED/.test(out), 'the made-up Season 2 data is unchanged by a login, Season 3 and back');
check(/1\. Login as is: active Midnight Season 2; Timeline: 2 bosses, 3 pulls/.test(out), 'the first login is on Season 2, with the Season 2 pulls');
check(/3\. Login on midnight-s3[^\n]*: active Midnight Season 3;/.test(out), 'Season 3 is active after Activate Season and the reload');
check(/4\. Login back on midnight-s2: active Midnight Season 2;/.test(out), 'Season 2 is active again after activating it');
check((out.match(/0 difference\(s\)/g) || []).length === 4, 'no difference after any session');
check(/2\.[^\n]*\n\s+saved data compared with the file: 0 difference\(s\); CRTDB\.season \{ active = midnight-s3, pickedUnder = midnight-s2 \}/.test(out),
  'while Season 3 is picked the season table holds the pick');
check((out.match(/CRTDB\.season \{\} \(new, empty\)/g) || []).length === 3, 'otherwise the season table is new and empty');
check(!/Lua errors/.test(out), 'no Lua error in any session');

// a change is caught: the data from before the grid's one-time move to Auto
const tmp = path.join(os.tmpdir(), `crt-saved-data-${process.pid}.lua`);
const before = fs.readFileSync(fixture, 'utf8').replace('["grid"] = "auto",', '["grid"] = 30,').replace('["gridAutoOnce"] = true,\n', '').replace('["gridAutoOnce"] = true,\r\n', '');
check(before.includes('["grid"] = 30,') && !before.includes('gridAutoOnce'), 'the changed copy is made');
fs.writeFileSync(tmp, before);
try {
  const c = run(tmp);
  const cout = c.stdout || '';
  check(c.status === 1 && /RESULT: CHANGED/.test(cout), 'a change made by the load path fails the check');
  check(/CRTDB\.timeline\.grid: 30 -> "auto"/.test(cout) && /CRTDB\.timeline\.gridAutoOnce: nil -> true/.test(cout), 'and each changed field is listed');
} finally {
  fs.unlinkSync(tmp);
}
console.log(failed ? `${failed} failed` : 'saved data round trip: all passed');
process.exit(failed ? 1 : 0);
