// CRT_Dev/Tools/check-saved-data.js on made-up Season 2 data (fixtures/saved_s2_sample.lua): a login, Season 3
// activated and back, and the data is as it was but for the new empty season table; once as a dev build that loads
// every season (the fixture's dev.seasons.load = "all"), once as a player's (current season only). Then the tool must
// catch a change: the same data from before a migration this build runs (the Timeline's grid moved to Auto once) is
// reported, and so is a table nested too deep to compare. The game's clock is fixed (CRT_NOW), so a run never depends
// on the day it runs.
// Usage: node run_saved_data.js <addon folder>
const fs = require('fs');
const os = require('os');
const path = require('path');
const { spawnSync } = require('child_process');
const root = process.argv[2];
if (!root) throw new Error('Usage: node run_saved_data.js <addon folder>');
const tool = path.join(root, 'CRT_Dev/Tools/check-saved-data.js');
const fixture = path.join(root, 'CRT_Dev/Tests/fixtures/saved_s2_sample.lua');
const FIXED_NOW = '1765400000'; // 2025-12-10, after the fixture's pulls
let failed = 0;
const check = (ok, text) => { console.log((ok ? 'ok ' : 'FAIL ') + text); if (!ok) failed++; };
const run = file => spawnSync(process.execPath, [tool, file, root], { encoding: 'utf8', env: { ...process.env, CRT_NOW: FIXED_NOW }, timeout: 300000 });
const text = fs.readFileSync(fixture, 'utf8');
const tmp = path.join(os.tmpdir(), `crt-saved-data-${process.pid}.lua`);
function runCopy(body) {
  fs.writeFileSync(tmp, body);
  try { return run(tmp); } finally { fs.unlinkSync(tmp); }
}

// the made-up data, unchanged through the four sessions
function roundTrip(r, label) {
  const out = r.stdout || '';
  if (r.status !== 0) console.log(out + (r.stderr || ''));
  check(r.status === 0 && /RESULT: UNCHANGED/.test(out), `${label}: the made-up Season 2 data is unchanged by a login, Season 3 and back`);
  check(/1\. Login as is: active Midnight Season 2; Timeline: 2 bosses, 3 pulls, 3 in the active season/.test(out), `${label}: the first login is on Season 2, with its 3 pulls`);
  check(/3\. Login on midnight-s3[^\n]*: active Midnight Season 3;/.test(out), `${label}: Season 3 is active after Activate Season and the reload`);
  check(/4\. Login back on midnight-s2: active Midnight Season 2; Timeline: 2 bosses, 3 pulls, 3 in the active season/.test(out), `${label}: Season 2 is active again, with all 3 of its pulls`);
  check((out.match(/0 difference\(s\)/g) || []).length === 4, `${label}: no difference after any session`);
  check(/2\.[^\n]*\n\s+saved data compared with the file: 0 difference\(s\); CRTDB\.season \{ active = midnight-s3, pickedUnder = midnight-s2 \}/.test(out),
    `${label}: while Season 3 is picked the season table holds the pick`);
  check((out.match(/CRTDB\.season \{\} \(new, empty\)/g) || []).length === 3, `${label}: otherwise the season table is new and empty`);
  check(!/Lua errors/.test(out), `${label}: no Lua error in any session`);
}
check(/\["seasons"\] = \{\r?\n\["load"\] = "all",/.test(text), 'the fixture loads every season, as a dev build');
roundTrip(run(fixture), 'dev build, every season loaded');
const player = text.replace(/\["load"\] = "all",\r?\n/, '');
check(!player.includes('["load"]'), 'the player copy loads the current season only');
roundTrip(runCopy(player), 'player, current season only');

// a change is caught: the data from before the grid's one-time move to Auto
const before = text.replace('["grid"] = "auto",', '["grid"] = 30,').replace(/\["gridAutoOnce"\] = true,\r?\n/, '');
check(before.includes('["grid"] = 30,') && !before.includes('gridAutoOnce'), 'the changed copy is made');
const c = runCopy(before);
const cout = c.stdout || '';
check(c.status === 1 && /RESULT: CHANGED/.test(cout), 'a change made by the load path fails the check');
check(/CRTDB\.timeline\.grid: 30 -> "auto"/.test(cout) && /CRTDB\.timeline\.gridAutoOnce: nil -> true/.test(cout), 'and each changed field is listed');

// a table nested deeper than the comparison goes is reported, never passed over
let deep = '{ x = 1 }';
for (let i = 0; i < 70; i++) deep = `{ ${deep} }`;
const nested = text.replace(/\["dev"\] = \{\r?\n/, `["dev"] = {\n["deepTest"] = ${deep},\n`);
check(nested.includes('deepTest'), 'the deep copy is made');
const d = runCopy(nested);
const dout = d.stdout || '';
check(d.status === 1 && /CRTDB\.dev\.deepTest[^\n]*: nested deeper than 60 levels, not compared/.test(dout), 'a table too deep to compare fails the check and is named');
console.log(failed ? `${failed} failed` : 'saved data round trip: all passed');
process.exit(failed ? 1 : 0);
