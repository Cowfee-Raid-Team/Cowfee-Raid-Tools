// Source-verified test for the Midnight Season 3 Worldcore route and timed references.
// Usage: node run_worldcore.js <addon folder>
const fs = require('fs');
const path = require('path');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const root = process.argv[2];
if (!root) throw new Error('Usage: node run_worldcore.js <addon folder>');
const passes = [], failures = [];
const check = (ok, text) => (ok ? passes : failures).push(text);
const read = relative => fs.readFileSync(path.join(root, relative), 'utf8');
const bosses = [
  { id: 3540, name: 'Azhemoth', file: 'Azhemoth.lua' },
  { id: 3541, name: "Keth'rezar, Oblivion's Grasp", file: 'KethrezarOblivionsGrasp.lua' },
  { id: 3542, name: 'Forgewatcher Eccutus', file: 'ForgewatcherEccutus.lua' },
  { id: 3543, name: 'Vixilath', file: 'Vixilath.lua' },
  { id: 3545, name: 'Gemellus Prime', file: 'GemellusPrime.lua' },
  { id: 3544, name: 'The Oracle', file: 'TheOracle.lua' },
  { id: 3546, name: 'Echo of Archaedas', file: 'EchoofArchaedas.lua' },
  { id: 3547, name: "Xal'atath", file: 'Xalatath.lua' },
];
const difficulties = ['Mythic', 'Heroic', 'Normal'];
const sharedTimedBosses = new Set([3540, 3541, 3542, 3543, 3545]);
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
function parseRoster(text) {
  const blocks = new Map(); let boss = null, difficulty = null;
  const rowPattern = /^(.*?)\s+\[spell\s+(\d+)\]\s+\[section\s+(\d+)\](?:\s+\(([^)]*)\))?:\s*(.*)$/;
  for (const raw of text.split(/\r?\n/)) {
    let m = raw.match(/^\s*Boss:\s*(.*?)\s*$/);
    if (m) { boss = m[1]; difficulty = null; continue; }
    m = raw.match(/^\s*Difficulty:\s*(Mythic|Heroic|Normal)\s*$/);
    if (m) { difficulty = m[1]; const k = `${boss}\u0000${difficulty}`; if (blocks.has(k)) throw Error(`duplicate ${boss}/${difficulty}`); blocks.set(k, { boss, difficulty, rows: [], phases: [], stages: [] }); continue; }
    const block = blocks.get(`${boss}\u0000${difficulty}`); if (!block) continue;
    m = raw.match(/^\s*(?:#\s*)?Phase:\s*(.*?)\s*$/);
    if (m) { block.phases.push(m[1]); continue; }
    m = raw.match(/^\s*#\s*(Stage\b.*?)\s*$/);
    if (m) { block.stages.push(m[1]); continue; }
    if (raw.trimStart().startsWith('#')) continue;
    m = raw.match(rowPattern);
    if (m) block.rows.push([m[1].trim(), Number(m[2]), Number(m[3]), (m[4] || '').trim(), m[5].trim()]);
  }
  return blocks;
}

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
check(/current\s*=\s*true/.test(seasonText), 'Season 3 is current');
check(/current\s*=\s*false/.test(s2SeasonText), 'Season 2 is retained as historical');
check(/key\s*=\s*"midnight-s3-worldcore"\s*,\s*name\s*=\s*"The Worldcore"/.test(seasonText), 'raid key and title are The Worldcore');
check(toc.includes('CRT_Data/Seasons/Midnight-S2/Season.xml') && toc.includes('CRT_Data/Seasons/Midnight-S3/Season.xml'), 'both S2 and S3 packs are loaded by the TOC');
const route = [...seasonText.matchAll(/^\s*(\d+)\s*,\s*--\s*(.+?)\s*$/gm)].map(m => [Number(m[1]), m[2]]);
check(same(route, bosses.map(b => [b.id, b.name])), 'route order and boss labels match source');
const xmlFiles = [...seasonXml.matchAll(/<Script\s+file="([^"]+)"\s*\/>/g)].map(m => m[1]);
check(same(xmlFiles, ['Season.lua', ...topicNames, ...bosses.map(b => b.file)]), 'Season.xml loads every topic and all bosses in route order');
for (const topic of topicNames) {
  check(topicText[topic].includes('SeasonData("midnight-s3"'), `${topic}: registered under the S3 key`);
}
const sourceRoster = parseRoster(read('CRT_Dev/Tests/fixtures/worldcore_source.txt'));
const expected = new Map(sourceRoster);
for (const boss of bosses) {
  if (sharedTimedBosses.has(boss.id)) expected.delete(`${boss.name}\u0000Normal`);
}
check(sourceRoster.size === bosses.length * difficulties.length - 3, 'source fixture contains 21 boss/difficulty roster blocks');
check([...sourceRoster.values()].reduce((n, b) => n + b.rows.length, 0) === 627, 'source fixture contains 627 ability rows');
check(expected.size === bosses.length * difficulties.length - sharedTimedBosses.size, 'five timed bosses use one shared Normal/Heroic schedule each');

const generated = new Map(), parserInputs = [];
for (const boss of bosses) {
  const file = read(`${seasonPath}/${boss.file}`);
  check(new RegExp(`encounterID\\s*=\\s*${boss.id}\\b`).test(file), `${boss.name}: encounter ID`);
  check(file.includes(`name = "${boss.name}"`) && /season\s*=\s*"midnight-s3"/.test(file), `${boss.name}: exact name and season`);
  const refs = [...file.matchAll(/\[\[([\s\S]*?)\]\]/g)].map(m => m[1]);
  if (sharedTimedBosses.has(boss.id)) {
    const nhRefs = refs.filter(text => /^Difficulty:\s*(?:Normal|Heroic)\s*$/m.test(text));
    check(nhRefs.length === 1 && /^Difficulty:\s*Heroic\s*$/m.test(nhRefs[0] || ''),
      `${boss.name}: the shared Normal/Heroic schedule uses the timed Heroic reference`);
  }
  const expectedRefs = sharedTimedBosses.has(boss.id) ? 2 : 3;
  check(refs.length === expectedRefs, `${boss.name}: exactly ${expectedRefs} reference roster${expectedRefs === 1 ? '' : 's'}`);
  const seen = new Set();
  for (const text of refs) {
    const headerBoss = text.match(/^\s*Boss:\s*(.*?)\s*$/m)?.[1];
    const difficulty = text.match(/^\s*Difficulty:\s*(Mythic|Heroic|Normal)\s*$/m)?.[1];
    const key = `${headerBoss}\u0000${difficulty}`;
    const encounterHeaders = [...text.matchAll(/^Encounter:\s*(\d+)\s*$/gm)].map(m => Number(m[1]));
    check(same(encounterHeaders, [boss.id]), `${boss.name} ${difficulty}: exactly one correct Encounter header`);
    check(headerBoss === boss.name, `${boss.name}: reference header`);
    check(difficulties.includes(difficulty) && !seen.has(difficulty), `${boss.name}: unique ${difficulty || 'unknown'} block`); seen.add(difficulty);
    const block = parseRoster(text).get(key), source = expected.get(key);
    if (!block || !source) { check(false, `${boss.name} ${difficulty}: source block exists and reference reads`); continue; }
    generated.set(key, block);
    const livePhases = [...text.matchAll(/^\s*Phase:\s*(.*?)\s*$/gm)].map(m => m[1]);
    const expectedLivePhases = boss.id === 3540 && difficulty === 'Heroic' ? [
      'P1 (Crystalline Assault)', 'P2 1:45 (Unbound Azerite)', 'P2 3:48 (Unbound Azerite)',
      'P2 4:50 (Unbound Azerite)', 'P3 (Stage Two: Skybound Radiance)',
    ] : boss.id === 3541 && difficulty === 'Heroic' ? [
      'P1 (Grasp of Oblivion)', 'P2 4:00 (Stage Two: End of Oblivion; 30% boss hp; Lust phase)',
    ] : boss.id === 3542 && difficulty === 'Heroic' ? [
      'P1', 'Intermission 1:58', 'Intermission 4:30',
    ] : [];
    check(same(livePhases, expectedLivePhases), `${boss.name} ${difficulty}: expected live phase entries`);
    check(same(block.phases, source.phases), `${boss.name} ${difficulty}: phase labels match source`);
    check(same(block.stages, source.stages), `${boss.name} ${difficulty}: stage headings match source`);
    check(same(block.rows, source.rows), `${boss.name} ${difficulty}: ${source.rows.length} names, IDs, tags and times match source`);
    parserInputs.push({ text, rows: block.rows.length, label: `${boss.name} ${difficulty}`,
      mode: boss.id === 3540 && difficulty === 'Heroic' ? 'azhemoth'
        : boss.id === 3541 && difficulty === 'Heroic' ? 'kethrezar'
        : boss.id === 3542 && difficulty === 'Heroic' ? 'forgewatcher'
        : boss.id === 3545 && difficulty === 'Heroic' ? 'gemellus'
        : boss.id === 3543 && difficulty === 'Heroic' ? 'vixilath' : 'untimed' });
  }
  check(seen.size === expectedRefs, `${boss.name}: expected distinct difficulty references are present`);
}
check(generated.size === expected.size, 'implementation contains exactly the source fixture blocks');

// Exercise the real season registry/accessors with the shipped S2/S3 topic files.
const packL = lauxlib.luaL_newstate(); lualib.luaL_openlibs(packL);
const packHarness = String.raw`
local registrySrc, s2Src, s2IdsSrc, s3Src, gearSrc, tracksSrc, idsSrc = ...
local CRT = {}
CreateFrame = function() return setmetatable({}, { __index = function() return function() end end }) end
assert(load(registrySrc, "CRT_Data/Bosses/Registry.lua"))("CowfeeRaidTools", CRT)
assert(load(s2Src, "Midnight-S2/Season.lua"))("CowfeeRaidTools", CRT)
assert(load(s2IdsSrc, "Midnight-S2/GameIDs.lua"))("CowfeeRaidTools", CRT)
assert(load(s3Src, "Midnight-S3/Season.lua"))("CowfeeRaidTools", CRT)
if gearSrc ~= "" then assert(load(gearSrc, "Midnight-S3/GearChecks.lua"))("CowfeeRaidTools", CRT) end
if tracksSrc ~= "" then assert(load(tracksSrc, "Midnight-S3/Tracks.lua"))("CowfeeRaidTools", CRT) end
if idsSrc ~= "" then assert(load(idsSrc, "Midnight-S3/GameIDs.lua"))("CowfeeRaidTools", CRT) end
local B, passed, failed = CRT.Bosses, 0, 0
local function check(ok, label) if ok then passed = passed + 1 else failed = failed + 1 print("FAIL " .. label) end end
local function equal(a, b)
  if type(a) ~= type(b) then return false end
  if type(a) ~= "table" then return a == b end
  for k, v in pairs(a) do if not equal(v, b[k]) then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end
local current = B:Current()
local seasons = B:Seasons()
local currentCount, hasS2, hasS3 = 0, false, false
for _, season in ipairs(seasons) do
  if season.current then currentCount = currentCount + 1 end
  hasS2 = hasS2 or season.key == "midnight-s2"
  hasS3 = hasS3 or season.key == "midnight-s3"
end
check(current and current.key == "midnight-s3", "registry selects Midnight Season 3")
check(currentCount == 1, "exactly one season is current")
check(hasS2 and hasS3, "both S2 and S3 are exposed for season selection")
check(B:GearChecks() ~= nil, "S3 GearChecks topic is available")
check(B:Tracks() ~= nil, "S3 Tracks topic is available")
check(type(B:GearChecks().checks) == "table" and next(B:GearChecks().checks) == nil,
  "S3 does not inherit S2-specific item checks")
check(type(B:Tracks().bonus) == "table" and next(B:Tracks().bonus) == nil,
  "S3 starts with an empty, unguessed track bonus map")
check(equal(B.topics["midnight-s2"].gameIDs, B.topics["midnight-s3"].gameIDs),
  "S3 GameIDs is a verbatim S2 carry-forward baseline")
local cooldowns = B:Cooldowns()
check(type(cooldowns) == "table" and #cooldowns > 0, "S3 current-season cooldown list is non-empty")
local found = {}
for _, entry in ipairs(cooldowns or {}) do
  if entry.kind == "healer" and entry.major and type(entry.spec) == "number" then found[entry.spec] = true end
end
for _, spec in ipairs({ 105, 1468, 270, 65, 256, 257, 264 }) do
  check(found[spec] == true, "S3 has at least one major healer cooldown for spec " .. spec)
end

-- The active season (Start here > Activate Season). Picking the shipped current season saves nothing, so a
-- later pack marked current takes over by itself; an older pick remembers which shipped season it was made under.
CRT.db = { season = {}, dev = {} }
check(type(B.SetActiveSeason) == "function", "the registry exposes an explicit active-season setter")
check(B:SetActiveSeason("midnight-s3") == true and CRT.db.season.active == nil and B:Current().key == "midnight-s3",
  "picking the shipped current season saves no override")
check(B:SetActiveSeason("midnight-s2") == true and CRT.db.season.active == "midnight-s2" and B:Current().key == "midnight-s2",
  "picking an older season saves it and changes Current")
check(B:SetActiveSeason("not-a-season") == false and CRT.db.season.active == "midnight-s2", "an unknown season is rejected without changing the active season")
check(B:SetActiveSeason("midnight-s3") == true and CRT.db.season.active == nil and B:Current().key == "midnight-s3",
  "picking the shipped current season again clears the override")
-- a later release ships a new current pack while the S2 pick is saved: the new pack wins and the pick is dropped
B:SetActiveSeason("midnight-s2")
B.seasons["midnight-s3"].current = false
B:Season({ key = "test-next", name = "Test Next Season", order = 99, current = true, raids = {} })
check(B:Current().key == "test-next", "a newly shipped current season beats a pick made under the old one")
check(CRT.db.season.active == nil, "and the stale pick is forgotten")
B.seasons["test-next"] = nil
B.seasons["midnight-s3"].current = true
-- a saved pick from before the shipped key was stored (PTR tests of this job) never outlives the shipped season
CRT.db.season = { active = "midnight-s2" }
check(B:Current().key == "midnight-s3", "a pick with no shipped key falls back to the shipped current season")
B:SetActiveSeason("midnight-s2")
B:Register({ encounterID = 9901, name = "S2 Test Boss", season = "midnight-s2", references = { "Boss: S2 Test Boss\\nDifficulty: Heroic\\nS2 ability: 0:10" }, phases = { [1] = "s2" }, abilities = { [101] = { name = "S2 ability" } } })
B:Register({ encounterID = 9902, name = "S3 Test Boss", season = "midnight-s3", references = { "Boss: S3 Test Boss\\nDifficulty: Heroic\\nS3 ability: 0:10" }, phases = { [1] = "s3" }, abilities = { [102] = { name = "S3 ability" } } })
CRT.TimelineDB = { references = {}, referenceSeasons = {} }
CRT.AlertPhaseDB = {}
CRT.TattleDB = { bosses = {} }
CRT.MarkerDisplayDB = { displays = {}, help = {} }
CRT.PaceDB = { bosses = {} }
B:Build()
check(B:Loaded(9901) and not B:Loaded(9902), "only the activated season is loaded")
check(#CRT.TimelineDB.references == 1 and CRT.TimelineDB.references[1]:find("S2 Test Boss", 1, true)
  and CRT.TimelineDB.referenceSeasons[1] == "midnight-s2", "the Timeline gets the active season's ability timelines, tagged with their season")
check(CRT.AlertPhaseDB[9901] ~= nil and CRT.AlertPhaseDB[9902] == nil, "phase triggers stay limited to the active season")
check(B:Abilities(9901) ~= nil and B:Abilities(9902) == nil, "ability labels come from the active season")
CRT.db.season.active = "missing-season"
check(B:Current() and B:Current().key == "midnight-s3", "an unknown saved season falls back to the shipped current season")
print(passed .. " season runtime checks passed, " .. failed .. " failed")
if failed > 0 then error("season runtime checks failed") end
`;
if (lauxlib.luaL_loadstring(packL, to_luastring(packHarness)) !== lua.LUA_OK) throw Error(`Season Lua harness load: ${lua.lua_tojsstring(packL, -1)}`);
const packSources = [
  read('CRT_Data/Bosses/Registry.lua'),
  read('CRT_Data/Seasons/Midnight-S2/Season.lua'),
  read('CRT_Data/Seasons/Midnight-S2/GameIDs.lua'),
  seasonText,
  topicText['GearChecks.lua'],
  topicText['Tracks.lua'],
  topicText['GameIDs.lua'],
];
for (const source of packSources) lua.lua_pushstring(packL, to_luastring(source));
if (lua.lua_pcall(packL, packSources.length, 0, 0) !== lua.LUA_OK) {
  console.error('SEASON LUA ERROR:', lua.lua_tojsstring(packL, -1)); process.exitCode = 1;
}

const L = lauxlib.luaL_newstate(); lualib.luaL_openlibs(L);
const harness = String.raw`
local n, refSource = ...
local args = { select(3, ...) }
local CRT = { Locale = function(_, english) return english end }
assert(load(refSource, "CRT_Modules/Timeline/Reference.lua"))("CowfeeRaidTools", CRT)
local Reference, passed, failed = CRT.TimelineReference, 0, 0
local function check(ok, label) if ok then passed = passed + 1 else failed = failed + 1 print("FAIL " .. label) end end
for i = 1, n do
  local rows, text, label, mode = args[(i - 1) * 4 + 1], args[(i - 1) * 4 + 2], args[(i - 1) * 4 + 3], args[(i - 1) * 4 + 4]
  local ref, errs = Reference.Parse(text)
  check(ref ~= nil, label .. ": parses (" .. tostring(errs and errs[1]) .. ")")
  if ref then
    check(#ref.rows == rows, label .. ": parser reads every row")
    if mode == "azhemoth" then
      check(#ref.phases == 3 and #ref.pending == 2, label .. ": three P2 starts and pending P1/P3")
      local phaseTimes = { 105, 228, 290 }
      local phasesMatch = #ref.phases == #phaseTimes
      for j, phase in ipairs(ref.phases) do
        if phase.t ~= phaseTimes[j] or phase.label ~= "P2" or phase.title ~= "Unbound Azerite" then phasesMatch = false end
      end
      check(phasesMatch, label .. ": P2 markers have the supplied start times")
      check(ref.pending[1].label == "P1" and ref.pending[1].title == "Crystalline Assault"
        and ref.pending[2].label == "P3" and ref.pending[2].title == "Stage Two: Skybound Radiance",
        label .. ": P1/P3 labels remain pending")
      local casts = 0
      for _, row in ipairs(ref.rows) do casts = casts + #(row.casts or {}) end
      check(casts == 33, label .. ": parses all 33 supplied casts")
    elseif mode == "kethrezar" then
      check(#ref.phases == 1 and #ref.pending == 1, label .. ": one timed P2 start and pending P1")
      local phase = ref.phases[1]
      check(phase.t == 240 and phase.label == "P2"
        and phase.title == "Stage Two: End of Oblivion; 30% boss hp; Lust phase",
        label .. ": P2 has the supplied 4:00 start and title")
      check(ref.pending[1].label == "P1" and ref.pending[1].title == "Grasp of Oblivion",
        label .. ": P1 remains pending with its title")
      local casts = 0
      local domain, crush, echoes, assault
      for _, row in ipairs(ref.rows) do
        casts = casts + #(row.casts or {})
        if row.spellID == 1306631 then domain = row end
        if row.spellID == 1306935 then crush = row end
        if row.spellID == 1308191 then echoes = row end
        if row.spellID == 1309589 then assault = row end
      end
      check(casts == 21, label .. ": parses all 21 supplied cast and impact events")
      check(domain and domain.types and domain.types[1] == "soak" and domain.typeColor ~= nil,
        label .. ": Abyssal Domain uses the approved built-in soak type")
      check(crush and crush.tags and crush.tags[1] == "tank",
        label .. ": Abyssal Crush retains its supplied tank tag")
      check(assault and assault.types and assault.types[1] == "soak"
        and assault.tags and assault.tags[1] == "dps",
        label .. ": Abyssal Assault uses soak type and retains its dps tag")
      local expectedEchoes = { { 73, 2 }, { 101 }, { 183, 2 }, { 200 } }
      local echoesMatch = echoes and #echoes.casts == #expectedEchoes
      for j, event in ipairs(expectedEchoes) do
        local got = echoes and echoes.casts[j]
        if not got or got.t ~= event[1] or got.dur ~= event[2] then echoesMatch = false end
      end
      check(echoesMatch, label .. ": Phantasmal Echoes distinguishes cast durations from impact points")
    elseif mode == "forgewatcher" then
      check(#ref.phases == 2 and #ref.pending == 1, label .. ": two intermission starts and pending P1")
      local phaseTimes = { 118, 270 }
      local phasesMatch = #ref.phases == #phaseTimes
      for j, phase in ipairs(ref.phases) do
        if phase.t ~= phaseTimes[j] or phase.label ~= "Intermission" or phase.title ~= nil then phasesMatch = false end
      end
      check(phasesMatch, label .. ": repeated Intermission markers have the supplied start times")
      check(ref.pending[1].label == "P1" and ref.pending[1].title == nil,
        label .. ": P1 remains pending")
      local casts = 0
      for _, row in ipairs(ref.rows) do casts = casts + #(row.casts or {}) end
      check(casts == 24, label .. ": parses all 24 supplied casts")
    elseif mode == "vixilath" then
      check(#ref.phases == 0 and ref.pending == nil, label .. ": no runtime phases in the supplied reference")
      local omega, collision, unstable, slam
      for _, row in ipairs(ref.rows) do
        if row.spellID == 1308392 then omega = row end
        if row.spellID == 1308158 then collision = row end
        if row.spellID == 1307616 then unstable = row end
        if row.spellID == 1307463 then slam = row end
      end
      local function castsMatch(row, expected)
        if not row or #row.casts ~= #expected then return false end
        for i, want in ipairs(expected) do
          local got = row.casts[i]
          if not got or got.t ~= want[1] or got.dur ~= want[2] then return false end
        end
        return true
      end
      check(castsMatch(omega, { { 47, 10 }, { 216, 10 }, { 385, 10 } }),
        label .. ": Omega Beam shows the three supplied 10-second timer bars")
      check(castsMatch(collision, { { 22, 9 }, { 84, 8 }, { 123, 11 }, { 169, 8 }, { 228, 9 },
        { 269, 9 }, { 312, 9 }, { 354, 9 }, { 414, 11 }, { 457, 7 } }),
        label .. ": each cast-to-impact pair is one bar ending at its supplied impact")
      check(castsMatch(unstable, { { 5, 2 }, { 63 }, { 100 }, { 136 }, { 231 }, { 270 }, { 309 }, { 348 }, { 402 }, { 440 } }),
        label .. ": Unstable Energy retains the supplied times and two-second opening bar")
      check(castsMatch(slam, { { 10 }, { 30 }, { 67 }, { 106 }, { 128 }, { 147 }, { 166 }, { 185 }, { 205 },
        { 242 }, { 262 }, { 281 }, { 301 }, { 320 }, { 339 }, { 397 }, { 417 }, { 436 } }),
        label .. ": Voidclaw Slam reads all 18 supplied times")
    elseif mode == "gemellus" then
      check(#ref.phases == 0 and ref.pending == nil, label .. ": no unsupplied phase starts")
      local expectedBySection = {
        [37334] = { { 90, 10 } },
        [37507] = { { 123, 19 }, { 306 } },
        [37339] = { { 17 }, { 66 }, { 140 }, { 345 } },
        [37341] = { { 69, 3 } },
        [37342] = { { 136 }, { 158 }, { 341 } },
        [37343] = { { 6, 6 }, { 39, 6 }, { 74, 6 }, { 129, 7 }, { 334, 6 } },
        [35966] = { { 23, 3 }, { 148, 3 }, { 351, 3 } },
        [36848] = { { 22 }, { 46 }, { 64 }, { 83 }, { 145 }, { 348 } },
      }
      local casts, exact = 0, true
      for _, row in ipairs(ref.rows) do
        local want = expectedBySection[row.sectionID]
        if want then
          casts = casts + #row.casts
          if #row.casts ~= #want then exact = false
          else
            for i, expectedCast in ipairs(want) do
              local got = row.casts[i]
              if not got or got.t ~= expectedCast[1] or got.dur ~= expectedCast[2] then exact = false end
            end
          end
        elseif #row.casts ~= 0 then
          exact = false
        end
      end
      check(casts == 25, label .. ": parses all 25 supplied events")
      check(exact, label .. ": cast times and duration bars match the supplied sections")
    else
      check(#ref.phases == 0 and ref.pending == nil, label .. ": no runtime phases in untimed source")
      local untimed = true
      for _, row in ipairs(ref.rows) do if #(row.casts or {}) ~= 0 then untimed = false end end
      check(untimed, label .. ": rows remain untimed")
    end
  end
end
print(passed .. " parser checks passed, " .. failed .. " failed")
if failed > 0 then error("worldcore parser checks failed") end
`;
if (lauxlib.luaL_loadstring(L, to_luastring(harness)) !== lua.LUA_OK) throw Error(`Lua harness load: ${lua.lua_tojsstring(L, -1)}`);
if (!lua.lua_checkstack(L, 2 + 4 * parserInputs.length)) throw Error('Lua stack limit too small');
lua.lua_pushinteger(L, parserInputs.length);
lua.lua_pushstring(L, to_luastring(read('CRT_Modules/Timeline/Reference.lua')));
for (const item of parserInputs) { lua.lua_pushinteger(L, item.rows); lua.lua_pushstring(L, to_luastring(item.text)); lua.lua_pushstring(L, to_luastring(item.label)); lua.lua_pushstring(L, to_luastring(item.mode)); }
if (lua.lua_pcall(L, 2 + 4 * parserInputs.length, 0, 0) !== lua.LUA_OK) { console.error('LUA ERROR:', lua.lua_tojsstring(L, -1)); process.exitCode = 1; }
for (const text of passes) console.log(`PASS ${text}`);
for (const text of failures) console.log(`FAIL ${text}`);
console.log(`${passes.length} checks passed, ${failures.length} failed`);
if (failures.length) process.exitCode = 1;

