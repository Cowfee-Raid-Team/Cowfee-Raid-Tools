// Midnight Season 3 (The Worldcore): the shipped pack checked against Alex's own sources, and the season registry.
// Usage: node run_worldcore.js <addon folder>
// The two fixtures are Alex's files copied unedited (their SHA-256 is checked below): his Encounter Journal export of
// every boss, difficulty, spell and section, and his note of Heroic timings. Every expected value is read from them;
// none is copied from the boss files. Normal and Heroic share one schedule (the Difficulty: Heroic block), so an entry
// the export lists for Normal counts as present when it is in that block (Alex, 2026-12-07).
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const root = process.argv[2];
if (!root) throw new Error('Usage: node run_worldcore.js <addon folder>');
const passes = [], failures = [];
const check = (ok, text) => (ok ? passes : failures).push(text);
const read = relative => fs.readFileSync(path.join(root, relative), 'utf8');
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);

// Alex's files, as he supplied them: Desktop/Boss Azhemoth.txt and Mythic Lab/projects/Mythicshot/Untitled.md
const FIXTURES = {
  export: { file: 'CRT_Dev/Tests/fixtures/worldcore_source.txt', sha: '42f04e27c0a650b22ecbb40be1a353349e514580b3a3e0b6929c697c9b99b99d' },
  timings: { file: 'CRT_Dev/Tests/fixtures/worldcore_heroic_timings.txt', sha: '1269d50748da0ea4ff12bca51bf8864f5e3026eca8fefdd357555681055b9e52' },
  // Alex's Heroic planner, transcribed from his Grid view screenshots (2026-12-18; Gemellus Prime added the same day). A boss it lists takes its
  // Heroic times and phases from it instead of the timings note.
  planner: { file: 'CRT_Dev/Tests/fixtures/worldcore_planner_heroic.txt', sha: 'e90cb5a1675a16159fb68d1de9897b0939a6e2e3671f4ca71463077f1899afdd' },
};
for (const [name, f] of Object.entries(FIXTURES)) {
  const sha = crypto.createHash('sha256').update(fs.readFileSync(path.join(root, f.file))).digest('hex');
  check(sha === f.sha, name === 'planner' ? 'the planner fixture is the 2026-12-18 transcription, unchanged' : `the ${name} fixture is Alex's file, unedited`);
}

// Reading the text format -----------------------------------------------------------------------------------------
// A time as the sources write it: "1:05", ":16" (no minutes), or plain seconds in the boss files.
const secs = (m, s) => Number(m || 0) * 60 + Number(s);
const timeTokens = text => [...text.matchAll(/(\d*):(\d\d)(?!\d)/g)].map(m => secs(m[1], m[2]));
// A phase line's label: its first word ("P2", "P2.5", "Intermission"), "" for a return line ("Phase: 1:51").
const phaseLabel = text => {
  const t = text.replace(/\([^)]*\)/g, ' ').trim();
  return /^\d*:\d\d/.test(t) ? '' : (t.match(/^([^\s:,]+)/) || [, ''])[1];
};
const words = text => (text || '').toLowerCase().split(/[\s,]+/).filter(Boolean);

// Blocks of text, by "Boss\0Difficulty": { boss, difficulty, encounter, rows, phases }. A row is
// { name, spell, section, opts (before the colon), after (after the colon) }; a phase is the text after "Phase:".
function readBlocks(text) {
  const blocks = new Map(); let block = null, boss = null;
  for (const raw of text.split(/\r?\n/)) {
    const line = raw.trim();
    let m = line.match(/^Boss:\s*(.*)$/);
    if (m) { boss = m[1]; block = null; continue; }
    m = line.match(/^Difficulty:\s*(.*)$/);
    if (m) {
      const key = `${boss}\u0000${m[1]}`;
      if (blocks.has(key)) throw Error(`two ${boss} ${m[1]} blocks`);
      block = { boss, difficulty: m[1], encounter: null, rows: [], phases: [] }; blocks.set(key, block); continue;
    }
    if (!block || line === '' || line.startsWith('#')) continue;
    m = line.match(/^Encounter:\s*(\d+)$/);
    if (m) { block.encounter = Number(m[1]); continue; }
    m = line.match(/^Phase:\s*(.*)$/);
    if (m) { block.phases.push(m[1].trim()); continue; }
    m = line.match(/^(.*?)\s*\[spell\s+(\d+)\]\s*\[section\s+(\d+)\]\s*(?:\(([^)]*)\))?\s*:(.*)$/);
    if (m) block.rows.push({ name: m[1].trim(), spell: Number(m[2]), section: Number(m[3]), opts: m[4] || '', after: m[5].trim() });
  }
  return blocks;
}
// The option words after "tags" in "(tags dps)" or "(type soak, tags tank)".
const tagsOf = opts => { const m = (opts || '').match(/(?:^|,)\s*tags\s+([^,]*)/i); return m ? words(m[1]) : []; };
// A boss file's cast times, "0:16+0:08, 1:30" or "0:47+10", as the points they mark: each start and each bar's end.
function castPoints(after) {
  const points = [];
  for (const tok of after.split(',').map(t => t.trim()).filter(Boolean)) {
    const [at, bar] = tok.split('+').map(t => t.trim());
    const one = t => (/^\d+:\d\d$/.test(t) ? secs(...t.split(':')) : Number(t));
    points.push(one(at)); if (bar !== undefined) points.push(one(at) + one(bar));
  }
  return points;
}
const setOf = list => [...new Set(list)].sort((a, b) => a - b);
const key = (boss, difficulty) => `${boss}\u0000${difficulty}`;
const group = difficulty => (difficulty === 'Mythic' ? 'Mythic' : 'Heroic'); // Normal and Heroic: the Heroic block
const tagKeys = (read('CRT_Modules/Timeline/Reference.lua').match(/Reference\.TAG_ORDER\s*=\s*\{([^}]*)\}/) || [, ''])[1]
  .match(/"(\w+)"/g).map(w => w.slice(1, -1));

const exported = readBlocks(read(FIXTURES.export.file));
const timings = readBlocks(read(FIXTURES.timings.file));
const planner = readBlocks(read(FIXTURES.planner.file));
// A boss's Heroic times: the planner where it has the boss, else the timings note.
const heroicSource = boss => planner.get(key(boss, 'Heroic')) || timings.get(key(boss, 'Heroic'));
// The bosses in the export's order, with its encounter IDs (the progression order: Alex, 2026-12-04)
const bosses = [];
for (const b of exported.values()) {
  if (!bosses.find(x => x.name === b.boss)) bosses.push({ name: b.boss, id: b.encounter });
}
check(bosses.length === 8 && bosses.every(b => Number.isInteger(b.id)), 'the export names eight bosses, each with an encounter ID');

// The season pack -------------------------------------------------------------------------------------------------
const seasonPath = 'CRT_Data/Seasons/Midnight-S3';
const seasonText = read(`${seasonPath}/Season.lua`), seasonXml = read(`${seasonPath}/Season.xml`);
const s2SeasonText = read('CRT_Data/Seasons/Midnight-S2/Season.lua');
const topicNames = ['GearChecks.lua', 'Tracks.lua', 'GameIDs.lua'];
const topicText = Object.fromEntries(topicNames.map(name => [name,
  fs.existsSync(path.join(root, seasonPath, name)) ? read(`${seasonPath}/${name}`) : '']));
const toc = read('CowfeeRaidTools.toc').replace(/\\/g, '/');
check(/key\s*=\s*"midnight-s3"/.test(seasonText), 'season key is midnight-s3');
check(/name\s*=\s*"Midnight Season 3"/.test(seasonText), 'season name is Midnight Season 3');
check(/expansion\s*=\s*"Midnight"/.test(seasonText), 'season expansion is Midnight');
// Season 2 stays the default until Season 3 is live; Season 3 is picked on Start here (Alex, 2026-12-11)
check(/current\s*=\s*false/.test(seasonText), 'Season 3 ships, not current');
check(/current\s*=\s*true/.test(s2SeasonText), 'Season 2 stays the current season');
check(/key\s*=\s*"midnight-s3-worldcore"\s*,\s*name\s*=\s*"The Worldcore"/.test(seasonText), 'raid key and title are The Worldcore');
check(toc.includes('CRT_Data/Seasons/Midnight-S2/Season.xml') && toc.includes('CRT_Data/Seasons/Midnight-S3/Season.xml'), 'both S2 and S3 packs are loaded by the TOC');
const route = [...seasonText.matchAll(/^\s*(\d+)\s*,\s*--\s*(.+?)\s*$/gm)].map(m => [Number(m[1]), m[2]]);
check(same(route, bosses.map(b => [b.id, b.name])), 'the route has the export\'s bosses, names and order');
for (const topic of topicNames) {
  check(topicText[topic].includes('SeasonData("midnight-s3"'), `${topic}: registered under the S3 key`);
}

// The boss files, found by encounter ID
const bossFiles = fs.readdirSync(path.join(root, seasonPath)).filter(f => f.endsWith('.lua') && !['Season.lua', ...topicNames].includes(f));
const fileOf = {};
for (const f of bossFiles) {
  const m = read(`${seasonPath}/${f}`).match(/encounterID\s*=\s*(\d+)/);
  if (m) fileOf[Number(m[1])] = f;
}
check(bossFiles.length === bosses.length && bosses.every(b => fileOf[b.id]), 'one boss file per boss of the export');
const xmlFiles = [...seasonXml.matchAll(/<Script\s+file="([^"]+)"\s*\/>/g)].map(m => m[1]);
check(same(xmlFiles, ['Season.lua', ...topicNames, ...bosses.map(b => fileOf[b.id])]), 'Season.xml loads Season.lua, the topics, then the bosses in route order');

// Each boss's shipped blocks, by group ("Mythic", "Heroic"), and their text for the parser below
const shipped = new Map(), parserInputs = [];
for (const boss of bosses) {
  const file = fileOf[boss.id] && read(`${seasonPath}/${fileOf[boss.id]}`);
  if (!file) continue;
  check(file.includes(`name = "${boss.name.replace(/"/g, '\\"')}"`) && /season\s*=\s*"midnight-s3"/.test(file), `${boss.name}: exact name and season`);
  const texts = [...file.matchAll(/\[\[([\s\S]*?)\]\]/g)].map(m => m[1]);
  const difficulties = [];
  for (const text of texts) {
    const blocks = [...readBlocks(text).values()];
    if (blocks.length !== 1) { check(false, `${boss.name}: each ability timeline is one block`); continue; }
    const b = blocks[0];
    difficulties.push(b.difficulty);
    check(b.boss === boss.name && b.encounter === boss.id, `${boss.name} ${b.difficulty}: Boss and Encounter lines match the export`);
    shipped.set(key(boss.name, b.difficulty), b);
    parserInputs.push({ text, label: `${boss.name} ${b.difficulty}`, rows: b.rows.length,
      timed: b.phases.filter(p => timeTokens(p).length > 0).length, pending: b.phases.filter(p => timeTokens(p).length === 0).length });
  }
  check(same(difficulties.slice().sort(), ['Heroic', 'Mythic']),
    `${boss.name}: one Mythic block and one shared Normal/Heroic block (Difficulty: Heroic), never a Normal one: ${difficulties.join(', ')}`);
}

// Every entry of the export is shipped ------------------------------------------------------------------------------
let entries = 0;
for (const src of exported.values()) {
  const ship = shipped.get(key(src.boss, group(src.difficulty)));
  const missing = [], lostTags = [];
  for (const row of src.rows) {
    entries++;
    const got = ship && ship.rows.find(r => r.spell === row.spell && r.section === row.section);
    if (!got || got.name !== row.name) { missing.push(`${row.name} [spell ${row.spell}] [section ${row.section}]`); continue; }
    const have = tagsOf(got.opts);
    for (const t of tagsOf(row.opts)) if (!have.includes(t)) lostTags.push(`${row.name} ${t}`);
  }
  check(ship && missing.length === 0, `${src.boss} ${src.difficulty}: all ${src.rows.length} entries are in the ${group(src.difficulty)} block` + (missing.length ? `; missing ${missing.join('; ')}` : ''));
  check(lostTags.length === 0, `${src.boss} ${src.difficulty}: the Journal's tags are kept` + (lostTags.length ? `; lost ${lostTags.join('; ')}` : ''));
}
check(exported.size === 24 && entries > 600, `the export has 24 blocks and ${entries} entries, all checked`);

// Nothing shipped is made up: each row and phase is in the export, or in the timings note for the Heroic block
for (const boss of bosses) {
  for (const g of ['Mythic', 'Heroic']) {
    const ship = shipped.get(key(boss.name, g));
    if (!ship) continue;
    const sources = (g === 'Mythic' ? ['Mythic'] : ['Heroic', 'Normal']).map(d => exported.get(key(boss.name, d))).filter(Boolean);
    const note = g === 'Heroic' ? heroicSource(boss.name) : null;
    const fromPlanner = g === 'Heroic' && planner.has(key(boss.name, 'Heroic'));
    if (note) sources.push(note);
    const known = new Set(sources.flatMap(s => s.rows.map(r => `${r.spell}/${r.section}`)));
    const extra = ship.rows.filter(r => !known.has(`${r.spell}/${r.section}`)).map(r => r.name);
    check(extra.length === 0, `${boss.name} ${g}: every row comes from Alex's sources` + (extra.length ? `; not in them: ${extra.join(', ')}` : ''));
    // phases: untimed Phase lines as written; a block with timings uses the note's phases
    const srcLabels = new Set((fromPlanner ? [note] : sources).flatMap(s => s.phases.map(phaseLabel))); // the planner's phases replace the Journal's
    const shipLabels = ship.phases.map(phaseLabel).filter(Boolean);
    const lostPhases = [...srcLabels].filter(l => l && !shipLabels.includes(l));
    const madePhases = shipLabels.filter(l => !srcLabels.has(l));
    check(lostPhases.length === 0 && madePhases.length === 0, `${boss.name} ${g}: the sources' phases, and no others` +
      (lostPhases.length ? `; missing ${lostPhases.join(', ')}` : '') + (madePhases.length ? `; not in the sources ${madePhases.join(', ')}` : ''));
    if (!note) {
      const asWritten = exported.get(key(boss.name, g === 'Mythic' ? 'Mythic' : 'Heroic')).phases;
      check(same(ship.phases, asWritten), `${boss.name} ${g}: the export's Phase lines as written`);
    }
  }
}

// Alex's Heroic timings: each timed row and phase of the note, on the shared Normal/Heroic block --------------------
const heroicNotes = [...timings.values()].filter(n => !planner.has(key(n.boss, n.difficulty))).concat([...planner.values()]);
for (const note of heroicNotes) {
  const isPlanner = planner.get(key(note.boss, note.difficulty)) === note;
  if (note.difficulty !== 'Heroic') continue;
  const ship = shipped.get(key(note.boss, 'Heroic'));
  if (!ship) { check(false, `${note.boss}: a Heroic block for the timings`); continue; }
  const wrong = [], lostTags = [];
  for (const row of note.rows) {
    const got = ship.rows.find(r => r.spell === row.spell && r.section === row.section);
    const want = setOf(isPlanner ? castPoints(row.after) : timeTokens(row.after)); // the planner is written as the boss files are
    const have = got ? setOf(castPoints(got.after)) : [];
    if (!same(have, want)) wrong.push(`${row.name}: ${have.join(' ')} for ${want.join(' ')}`);
    // the role words the note gives in brackets, "(tank)" or "(tags soak, dps)", are the row's tags
    const roles = [...('(' + row.opts + ') ' + row.after).matchAll(/\(([^)]*)\)/g)].flatMap(m => words(m[1].replace(/^tags?\s+/i, '')))
      .filter(w => tagKeys.includes(w));
    for (const t of roles) if (!got || !tagsOf(got.opts).includes(t)) lostTags.push(`${row.name} ${t}`);
  }
  check(wrong.length === 0, `${note.boss} Heroic: every cast time of the note` + (wrong.length ? `; ${wrong.join('; ')}` : ''));
  check(lostTags.length === 0, `${note.boss} Heroic: the note's role tags` + (lostTags.length ? `; missing ${lostTags.join('; ')}` : ''));
  const timedRows = ship.rows.filter(r => castPoints(r.after).length > 0 && !note.rows.find(n => n.spell === r.spell && n.section === r.section));
  check(timedRows.length === 0, `${note.boss} Heroic: no times the note doesn't give` + (timedRows.length ? `; ${timedRows.map(r => r.name).join(', ')}` : ''));
  const wantPhases = setOf(note.phases.flatMap(timeTokens));
  const havePhases = setOf(ship.phases.flatMap(timeTokens));
  check(same(havePhases, wantPhases), `${note.boss} Heroic: the note's phase starts and ends: ${havePhases.join(' ')} for ${wantPhases.join(' ')}`);
}
check([...timings.values()].filter(b => b.difficulty === 'Heroic' && b.rows.some(r => timeTokens(r.after).length)).length === 5,
  'the timings note times five bosses on Heroic');

// Exercise the real season registry and its accessors with both shipped packs, every file their Season.xml lists.
// boot() is one session: a fresh registry over the saved data, as after a /reload.
const packL = lauxlib.luaL_newstate(); lualib.luaL_openlibs(packL);
const packHarness = String.raw`
local registrySrc, packNames, packSources = ...
local passed, failed = 0, 0
local function check(ok, label) if ok then passed = passed + 1 else failed = failed + 1 print("FAIL " .. label) end end
local function equal(a, b)
  if type(a) ~= type(b) then return false end
  if type(a) ~= "table" then return a == b end
  for k, v in pairs(a) do if not equal(v, b[k]) then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end
local function copy(t) if type(t) ~= "table" then return t end local o = {} for k, v in pairs(t) do o[k] = copy(v) end return o end
CreateFrame = function() return setmetatable({}, { __index = function() return function() end end }) end
-- release: a later release that ships Season 3 as current (and Season 2 not)
local function boot(db, release)
  local CRT = {}
  assert(load(registrySrc, "CRT_Data/Bosses/Registry.lua"))("CowfeeRaidTools", CRT)
  for i, name in ipairs(packNames) do
    local src = packSources[i]
    if release == "s3 live" and name == "Midnight-S2/Season.lua" then src = src:gsub("\n    current = true", "\n    current = false", 1) end
    if release == "s3 live" and name == "Midnight-S3/Season.lua" then src = src:gsub("\n    current = false", "\n    current = true", 1) end
    assert(load(src, name))("CowfeeRaidTools", CRT)
  end
  CRT.db = db
  return CRT, CRT.Bosses
end
local function key(B) local def = B:Current() return def and def.key end
-- the active season's route (what the Timeline lists), and the route of every loaded season
local function routeHas(B, id) for _, def in ipairs(B:RouteList(key(B))) do if def.encounterID == id then return true end end return false end
local function loadedHas(B, id) for _, def in ipairs(B:RouteList()) do if def.encounterID == id then return true end end return false end
local S2_BOSS, S3_BOSS = 3470, 3540 -- each season's first boss in its route

-- Which season is active ----------------------------------------------------------------------------------------
local CRT, B = boot(nil)
local currentCount, hasS2, hasS3 = 0, false, false
for _, season in ipairs(B:Seasons()) do
  if season.current then currentCount = currentCount + 1 end
  hasS2 = hasS2 or season.key == "midnight-s2"
  hasS3 = hasS3 or season.key == "midnight-s3"
end
check(currentCount == 1 and B.seasons["midnight-s2"].current, "exactly one season is current: Season 2")
check(hasS2 and hasS3, "both S2 and S3 are exposed for season selection")
check(key(B) == "midnight-s2", "a fresh install (no saved data) is on Season 2")
CRT.db = {}
check(key(B) == "midnight-s2", "a profile from before the season pick (no season table) is on Season 2")
CRT.db = { season = {} }
check(key(B) == "midnight-s2" and next(CRT.db.season) == nil, "the empty season default is on Season 2 and stays empty")
check(routeHas(B, S2_BOSS) and not routeHas(B, S3_BOSS), "Season 2's route by default")
check(loadedHas(B, S2_BOSS) and loadedHas(B, S3_BOSS), "and both seasons load, in a player's build too")

-- Season 3's own topics: nothing of Season 2's leaks in
local s3 = B.topics["midnight-s3"]
check(type(s3.gearChecks.checks) == "table" and next(s3.gearChecks.checks) == nil, "S3 does not inherit S2-specific item checks")
check(type(s3.tracks.bonus) == "table" and next(s3.tracks.bonus) == nil, "S3 starts with an empty, unguessed track bonus map")
check(equal(B.topics["midnight-s2"].gameIDs, s3.gameIDs), "S3 GameIDs is a verbatim S2 carry-forward baseline")

-- Every season-bound accessor reads the active season, never the current flag alone
local ACCESSORS = { GearChecks = "gearChecks", Tracks = "tracks" }
local PARTS = { Consumables = "consumables", Cooldowns = "cooldowns", RaidBuffs = "raidBuffs", Kicks = "kicks" }
local function readsSeason(B, season, label)
  local own = B.topics[season]
  for fn, topic in pairs(ACCESSORS) do
    check(B[fn](B) ~= nil and B[fn](B) == own[topic], label .. ": " .. fn .. " is " .. season .. "'s")
  end
  for fn, part in pairs(PARTS) do
    check(B[fn](B) ~= nil and B[fn](B) == own.gameIDs[part], label .. ": " .. fn .. " is " .. season .. "'s")
  end
end
readsSeason(B, "midnight-s2", "by default")

-- Picking Season 3 on Start here: saved with the shipped current season it was picked under
check(type(B.SetActiveSeason) == "function", "the registry exposes an explicit active-season setter")
check(B:SetActiveSeason("midnight-s3") == true and CRT.db.season.active == "midnight-s3"
  and CRT.db.season.pickedUnder == "midnight-s2" and key(B) == "midnight-s3", "picking Season 3 saves it, under Season 2")
readsSeason(B, "midnight-s3", "Season 3 picked")
local found = {}
for _, entry in ipairs(B:Cooldowns() or {}) do
  if entry.kind == "healer" and entry.major and type(entry.spec) == "number" then found[entry.spec] = true end
end
for _, spec in ipairs({ 105, 1468, 270, 65, 256, 257, 264 }) do
  check(found[spec] == true, "S3 has at least one major healer cooldown for spec " .. spec)
end
check(B:SetActiveSeason("not-a-season") == false and CRT.db.season.active == "midnight-s3", "an unknown season is rejected without changing the active season")

-- the pick sticks across a /reload
local CRT2, B2 = boot(copy(CRT.db))
check(key(B2) == "midnight-s3" and CRT2.db.season.active == "midnight-s3", "the Season 3 pick sticks across a reload")
check(routeHas(B2, S3_BOSS) and not routeHas(B2, S2_BOSS), "and the route is Season 3's")
-- picking Season 2 again saves nothing: the shipped current season needs no pick
check(B2:SetActiveSeason("midnight-s2") == true and CRT2.db.season.active == nil and CRT2.db.season.pickedUnder == nil
  and key(B2) == "midnight-s2", "picking Season 2 again clears the pick")
local CRT3, B3 = boot(copy(CRT2.db))
check(key(B3) == "midnight-s2" and next(CRT3.db.season) == nil, "back on Season 2 after a reload, with an empty season table")

-- A later release ships Season 3 as current: a pick of Season 3 is still Season 3
local CRT4, B4 = boot(copy(CRT.db), "s3 live")
check(key(B4) == "midnight-s3", "a Season 3 pick is still Season 3 once Season 3 ships as current")
local CRT5, B5 = boot(copy(CRT4.db), "s3 live")
check(key(B5) == "midnight-s3", "and after another reload")
-- and a profile that never picked moves on to Season 3 with that release
local _, B6 = boot({ season = {} }, "s3 live")
check(key(B6) == "midnight-s3", "a profile that never picked follows the release to Season 3")
-- a Season 2 pick made after that release is kept, under Season 3
check(B5:SetActiveSeason("midnight-s2") == true and CRT5.db.season.pickedUnder == "midnight-s3" and key(B5) == "midnight-s2",
  "picking Season 2 once Season 3 is current saves it under Season 3")
local _, B7 = boot(copy(CRT5.db), "s3 live")
check(key(B7) == "midnight-s2", "and it sticks across a reload")

-- A newly shipped season beats any pick made under the old current one
local CRT8, B8 = boot(copy(CRT.db))
B8:Season({ key = "test-next", name = "Test Next Season", order = 99, current = true, raids = {} })
B8.seasons["midnight-s2"].current = false
check(key(B8) == "test-next", "a newly shipped current season beats a pick made under the old one")
check(CRT8.db.season.active == nil, "and the stale pick is forgotten")
-- a saved pick from before the shipped key was stored (PTR tests of the Season 3 job) falls back to the shipped season
local _, B9 = boot({ season = { active = "midnight-s3" } })
check(key(B9) == "midnight-s2", "a pick with no shipped key falls back to the shipped current season")
local _, B10 = boot({ season = { active = "missing-season", pickedUnder = "midnight-s2" } })
check(key(B10) == "midnight-s2", "an unknown saved season falls back to the shipped current season")

-- Every shipped season loads, whichever is active: its boss files' phases, Tattlebot mechanics, pace plans, markers and
-- ability timelines (Alex, 2026-12-11: "they should be both available"). Made-up bosses carry each field in each season.
local function built(db, setup)
  local C, Bs = boot(db)
  Bs:Register({ encounterID = 9901, name = "S2 Test Boss", season = "midnight-s2", references = { "Boss: S2 Test Boss\nS2 ability: 0:10" },
    phases = { [1] = "s2" }, mechanics = { { spellID = 101 } }, pace = { mode = "phase", rows = {} }, markers = { "s2" } })
  Bs:Register({ encounterID = 9902, name = "S3 Test Boss", season = "midnight-s3", references = { "Boss: S3 Test Boss\nS3 ability: 0:10" },
    phases = { [1] = "s3" }, mechanics = { { spellID = 102 } }, pace = { mode = "phase", rows = {} }, markers = { "s3" } })
  if setup then setup(C, Bs) end
  C.TimelineDB = { references = {}, referenceSeasons = {} }
  C.AlertPhaseDB = {}
  C.TattleDB = { bosses = {} }
  C.MarkerDisplayDB = { displays = {}, help = {} }
  C.PaceDB = { bosses = {} }
  Bs:Build()
  return C, Bs
end
local function tattleHas(C, id) for _, t in ipairs(C.TattleDB.bosses) do if t.encounterID == id then return true end end return false end
local function refsOf(C) local out = {} for i = 1, #C.TimelineDB.references do out[C.TimelineDB.referenceSeasons[i] or "?"] = true end return out end
for _, pick in ipairs({ "midnight-s2", "midnight-s3" }) do
  local C, Bs = built({ season = {} }, function(_, Bs) Bs:SetActiveSeason(pick) end)
  local label = pick == "midnight-s3" and "Season 3 picked" or "Season 2 (the default)"
  check(key(Bs) == pick, label .. ": active")
  for _, id in ipairs({ 9901, 9902, S2_BOSS, S3_BOSS }) do check(Bs:Loaded(id), label .. ": boss " .. id .. " is loaded") end
  for _, id in ipairs({ 9901, 9902 }) do
    check(C.AlertPhaseDB[id] ~= nil, label .. ": boss " .. id .. "'s phases are loaded")
    check(tattleHas(C, id), label .. ": boss " .. id .. "'s Tattlebot mechanics are loaded")
    check(C.PaceDB.bosses[id] ~= nil, label .. ": boss " .. id .. "'s pace plan is loaded")
    check(C.MarkerDisplayDB.displays[id] ~= nil, label .. ": boss " .. id .. "'s markers are loaded")
  end
  local refs = refsOf(C)
  check(refs["midnight-s2"] and refs["midnight-s3"], label .. ": both seasons' ability timelines load, each tagged with its season")
  check(routeHas(Bs, pick == "midnight-s3" and S3_BOSS or S2_BOSS) and not routeHas(Bs, pick == "midnight-s3" and S2_BOSS or S3_BOSS),
    label .. ": the active season's route is its own")
end
-- a dev build may still load only the active season (the dev window's setting); a player build ignores that setting
do
  local C, Bs = built({ season = {}, dev = { seasons = { load = "current" } } }, function(C, Bs) C.Dev = {} Bs:SetActiveSeason("midnight-s3") end)
  check(Bs:LoadMode() == "current" and Bs:Loaded(9902) and not Bs:Loaded(9901) and C.AlertPhaseDB[9901] == nil, "a dev build set to the current season only loads just the active one")
  local P, Ps = built({ season = {}, dev = { seasons = { load = "current" } } }, function(_, Ps) Ps:SetActiveSeason("midnight-s3") end)
  check(Ps:LoadMode() == "all" and Ps:Loaded(9901) and P.AlertPhaseDB[9901] ~= nil, "a player build loads every season whatever the setting says")
end
check(not B.seasons["midnight-s2"].archived and not B.seasons["midnight-s3"].archived, "neither Season 2 nor Season 3 is archived")

-- An archived season (archived = true in its Season.lua) is kept, not loaded: never offered, never picked, and its saved
-- data is left as it is
do
  local saved = { [9950] = { name = "Old Boss", pulls = { { id = 1, length = 60 } } } }
  local db = { season = { active = "test-old", pickedUnder = "midnight-s2" }, timeline = { bosses = saved } }
  local before = copy(db.timeline)
  local C, Bs = built(db, function(_, Bs)
    Bs:Season({ key = "test-old", name = "Old Season", order = 0, archived = true, raids = { { key = "old", name = "Old Raid", bosses = { 9950 } } } })
    Bs:Register({ encounterID = 9950, name = "Old Boss", season = "test-old", references = { "Boss: Old Boss\nOld ability: 0:10" },
      phases = { [1] = "old" }, mechanics = { { spellID = 103 } }, pace = { mode = "phase", rows = {} }, markers = { "old" } })
  end)
  check(not Bs:Loaded(9950) and C.AlertPhaseDB[9950] == nil and not tattleHas(C, 9950) and C.PaceDB.bosses[9950] == nil
    and C.MarkerDisplayDB.displays[9950] == nil and not refsOf(C)["test-old"], "an archived season's boss is not loaded")
  check(not loadedHas(Bs, 9950), "and is in no boss list")
  local offered = false
  for _, s in ipairs(Bs:Seasons()) do if s.key == "test-old" then offered = true end end
  check(not offered, "an archived season is not offered")
  check(key(Bs) == "midnight-s2", "a saved pick of an archived season falls back to the default")
  check(Bs:SetActiveSeason("test-old") == false, "an archived season can't be picked")
  check(equal(db.timeline, before) and db.timeline.bosses == saved, "its saved data is unchanged")
  check(db.season.active == "test-old", "and the pick itself is left saved")
end
-- the season marked current archived (a release that archives it before the next one is marked): the newest season
-- that isn't archived is the default, never none while a season loads
do
  local C, Bs = boot({ season = {} })
  Bs.seasons["midnight-s2"].archived = true
  check(key(Bs) == "midnight-s3", "with the current season archived, the newest season left is the default")
  check(Bs:Shipped() and Bs:Shipped().key == "midnight-s3", "and is the shipped default")
  Bs:Season({ key = "test-older", name = "Older", order = 0 })
  check(key(Bs) == "midnight-s3", "the newest by order, not any other")
  Bs.seasons["midnight-s3"].archived = true
  check(key(Bs) == "test-older", "with both archived, the one left")
  Bs.seasons["test-older"].archived = true
  check(key(Bs) == nil, "none only when every season is archived")
end
print(passed .. " season runtime checks passed, " .. failed .. " failed")
if failed > 0 then error("season runtime checks failed") end
`;
if (lauxlib.luaL_loadstring(packL, to_luastring(packHarness)) !== lua.LUA_OK) throw Error(`Season Lua harness load: ${lua.lua_tojsstring(packL, -1)}`);
// Both packs' files, in their Season.xml order (the .toc loads S2's, then S3's)
const packFiles = [];
for (const pack of ['Midnight-S2', 'Midnight-S3']) {
  const xml = read(`CRT_Data/Seasons/${pack}/Season.xml`).replace(/<!--[\s\S]*?-->/g, '');
  for (const m of xml.matchAll(/<Script\s+file="([^"]+)"/g)) packFiles.push(`${pack}/${m[1]}`);
}
lua.lua_pushstring(packL, to_luastring(read('CRT_Data/Bosses/Registry.lua')));
for (const list of [packFiles, packFiles.map(f => read(`CRT_Data/Seasons/${f}`))]) {
  lua.lua_createtable(packL, list.length, 0);
  list.forEach((s, i) => { lua.lua_pushstring(packL, to_luastring(s)); lua.lua_rawseti(packL, -2, i + 1); });
}
if (lua.lua_pcall(packL, 3, 0, 0) !== lua.LUA_OK) {
  console.error('SEASON LUA ERROR:', lua.lua_tojsstring(packL, -1)); process.exitCode = 1;
}

// Every shipped block reads in the game's parser (Timeline/Reference.lua): no errors, every row, and its Phase lines
// as phases (with a time) or pending phases (none yet)
const L = lauxlib.luaL_newstate(); lualib.luaL_openlibs(L);
const harness = String.raw`
local n, refSource = ...
local args = { select(3, ...) }
local CRT = { Locale = function(_, english) return english end }
assert(load(refSource, "CRT_Modules/Timeline/Reference.lua"))("CowfeeRaidTools", CRT)
local Reference, passed, failed = CRT.TimelineReference, 0, 0
local function check(ok, label) if ok then passed = passed + 1 else failed = failed + 1 print("FAIL " .. label) end end
for i = 1, n do
  local text, label, rows, timed, pending = (table.unpack or unpack)(args, (i - 1) * 5 + 1, i * 5)
  local ref, errs = Reference.Parse(text)
  check(ref ~= nil, label .. ": parses (" .. tostring(errs and errs[1]) .. ")")
  if ref then
    check(#ref.rows == rows, label .. ": reads all " .. rows .. " rows (" .. #ref.rows .. ")")
    check(#ref.phases == timed and #(ref.pending or {}) == pending,
      label .. ": " .. timed .. " timed and " .. pending .. " pending phases (" .. #ref.phases .. ", " .. #(ref.pending or {}) .. ")")
  end
end
print(passed .. " parser checks passed, " .. failed .. " failed")
if failed > 0 then error("worldcore parser checks failed") end
`;
if (lauxlib.luaL_loadstring(L, to_luastring(harness)) !== lua.LUA_OK) throw Error(`Lua harness load: ${lua.lua_tojsstring(L, -1)}`);
if (!lua.lua_checkstack(L, 2 + 5 * parserInputs.length)) throw Error('Lua stack limit too small');
lua.lua_pushinteger(L, parserInputs.length);
lua.lua_pushstring(L, to_luastring(read('CRT_Modules/Timeline/Reference.lua')));
for (const item of parserInputs) {
  lua.lua_pushstring(L, to_luastring(item.text)); lua.lua_pushstring(L, to_luastring(item.label));
  lua.lua_pushinteger(L, item.rows); lua.lua_pushinteger(L, item.timed); lua.lua_pushinteger(L, item.pending);
}
if (lua.lua_pcall(L, 2 + 5 * parserInputs.length, 0, 0) !== lua.LUA_OK) { console.error('LUA ERROR:', lua.lua_tojsstring(L, -1)); process.exitCode = 1; }
for (const text of passes) console.log(`PASS ${text}`);
for (const text of failures) console.log(`FAIL ${text}`);
console.log(`${passes.length} checks passed, ${failures.length} failed`);
if (failures.length) process.exitCode = 1;
