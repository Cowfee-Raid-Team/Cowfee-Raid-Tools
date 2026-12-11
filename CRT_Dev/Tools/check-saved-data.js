// Checks that this build leaves a player's saved data as it was: their Timeline (bosses, pulls, healer slots, labels),
// Mech Alerts, raid notes, Pace, Season Stats, Tattlebot history, dev drafts and every other saved table.
//
//   node CRT_Dev/Tools/check-saved-data.js <SavedVariables CowfeeRaidTools.lua> [addon folder]
//   node CRT_Dev/Tools/check-saved-data.js <made-up data> --save-after-login <file>
//     also writes what the first login saved to <file>: how a test fixture is made from made-up data
//     (CRT_Dev/Tests/fixtures/saved_s2_sample.lua), so it holds every default a login fills in
//
// Run it on a COPY of the file (WTF/Account/<account>/SavedVariables/CowfeeRaidTools.lua), never the live one: it
// only reads the file, but a copy can't be caught mid-write by the game. Nothing of the data is written anywhere.
//
// It loads the whole addon, every file the .toc lists, in the stand-in game client of the tests
// (CRT_Dev/Tests/standin_client.js) with the file's saved variables, and plays four sessions, each a /reload:
//   1. a login as is: the defaults, the migrations, every module's start (ADDON_LOADED, PLAYER_LOGIN,
//      PLAYER_ENTERING_WORLD and the timers they start), the Timeline's and Season Stats' reads, and every page shown;
//   2. Season 3 activated the way Start here > Activate Season does it (Bosses:SetActiveSeason, then a reload);
//   3. the login on Season 3, then Season 2 activated again;
//   4. the login back on Season 2.
// Each session counts the pulls the Timeline shows for the active season; back on Season 2 that count may not drop.
// After each session the saved variables are written out as the game does and read back for the next one. The data
// after sessions 1, 2 and 4 is compared with the file, table by table, and every difference is listed. The only change
// allowed is the new CRTDB.season table, empty once the player is back on the shipped season (while Season 3 is active
// it holds that pick). Exits 1 on any other difference or on a Lua error, 0 when the data is unchanged.
// The character's profile is the account's active one (CRTDBChar, saved per character, isn't in this file).
const fs = require('fs');
const path = require('path');
let fengari;
try { fengari = require('fengari'); } catch (e) { fengari = require(path.join(__dirname, '../Tests/node_modules/fengari')); }
const { lua, lauxlib, lualib, to_luastring } = fengari;
const { CLIENT, tocFiles } = require('../Tests/standin_client.js');

const args = process.argv.slice(2);
const saveAt = args.indexOf('--save-after-login');
const saveAfterLogin = saveAt >= 0 ? args.splice(saveAt, 2)[1] : null;
const savedPath = args[0];
const root = args[1] || path.resolve(__dirname, '../..');
if (!savedPath || !fs.existsSync(savedPath)) {
  console.error('usage: node CRT_Dev/Tools/check-saved-data.js <copy of SavedVariables CowfeeRaidTools.lua> [addon folder]');
  process.exit(2);
}
const toc = fs.readFileSync(path.join(root, 'CowfeeRaidTools.toc'), 'utf8');
const VERSION = (toc.match(/^## Version:\s*(.+?)\s*$/m) || [, 'dev'])[1];
const SAVED = (toc.match(/^## SavedVariables:\s*(.+?)\s*$/m) || [, 'CRTDB'])[1].split(/\s*,\s*/);
const FROM = 'midnight-s2', PICK = 'midnight-s3';
// the dev build, as the game client a developer plays loads it; CRT_Dev/Dev/Build.lua is made by the build script
const files = tocFiles(root, false).filter(f => fs.existsSync(path.join(root, f)) || f !== 'CRT_Dev/Dev/Build.lua');
const sources = files.map(f => fs.readFileSync(path.join(root, f), 'utf8'));
// the game's clock: now, as a login now would see it, or CRT_NOW (seconds since 1970). Set CRT_NOW to when the file was
// saved to see only what the build does: a login hours later also does what any build does with time, such as
// Tattlebot ending a night left open for more than six hours (tattle.current moves into tattle.history).
const NOW = Number(process.env.CRT_NOW) || Math.floor(Date.now() / 1000);

// Writing and reading saved variables ---------------------------------------------------------------------------
// As the game writes them on logout: name = { [key] = value, ... }, keys sorted so two runs write the same text.
const SERIALIZE = String.raw`
local function serialize(names, scope)
  local out = {}
  local function key(k)
    if type(k) == "string" then return string.format("[%q]", k) end
    return "[" .. tostring(k) .. "]"
  end
  local function num(v)
    if v ~= v then return "0/0" end
    if v == math.huge then return "math.huge" end
    if v == -math.huge then return "-math.huge" end
    if math.type and math.type(v) == "integer" then return tostring(v) end
    return string.format("%.17g", v)
  end
  local order = { number = 1, string = 2, boolean = 3 }
  local function sorted(t)
    local keys = {}
    for k in pairs(t) do if order[type(k)] then keys[#keys + 1] = k end end
    table.sort(keys, function(a, b)
      if type(a) ~= type(b) then return order[type(a)] < order[type(b)] end
      if type(a) == "boolean" then return (a and 1 or 0) < (b and 1 or 0) end
      return a < b
    end)
    return keys
  end
  local open = {}
  local function value(v)
    local t = type(v)
    if t == "string" then out[#out + 1] = string.format("%q", v)
    elseif t == "number" then out[#out + 1] = num(v)
    elseif t == "boolean" then out[#out + 1] = tostring(v)
    elseif t == "table" then
      assert(not open[v], "a saved table holds itself")
      open[v] = true
      out[#out + 1] = "{\n"
      for _, k in ipairs(sorted(v)) do
        local x = v[k]
        if type(x) == "string" or type(x) == "number" or type(x) == "boolean" or type(x) == "table" then
          out[#out + 1] = key(k) .. " = "
          value(x)
          out[#out + 1] = ",\n"
        end
      end
      out[#out + 1] = "}"
      open[v] = nil
    else out[#out + 1] = "nil" end
  end
  for _, name in ipairs(names) do
    if scope[name] ~= nil then
      out[#out + 1] = name .. " = "
      value(scope[name])
      out[#out + 1] = "\n"
    end
  end
  return table.concat(out)
end
local function readSaved(text)
  local scope = {}
  local fn, err = load(text, "=saved variables", "t", scope)
  assert(fn, err)
  fn()
  return scope
end
`;

// One session: the addon loaded over the saved text, the login played, then action (nil, or a season key to activate
// as Start here does). Returns { saved, active, errors, summary }.
const SESSION = String.raw`
local files, sources, savedText, savedNames, action, version, now = ...
${CLIENT}
${SERIALIZE}
stubs.C_AddOns.GetAddOnMetadata = function(_, field) if field == "Version" then return version end return nil end
stubs.GetServerTime = function() return now end
stubs.time = function(t) if t then return os.time(t) end return now end
local reloads = 0
stubs.ReloadUI = function() reloads = reloads + 1 end
-- a little more of the game than the tests' stand-in has: a player's full data reaches further into the pages
stubs.GetNumClasses = function() return 0 end
stubs.GetNumMacros = function() return 0, 0 end
stubs.GetDifficultyInfo = function(id) return "Difficulty " .. tostring(id) end
do
  local plain = stubs.CreateFrame
  stubs.CreateFrame = function(...)
    local f = plain(...)
    for _, part in ipairs({ "HighlightTexture", "NormalTexture", "PushedTexture", "DisabledTexture", "CheckedTexture" }) do
      local tex
      rawset(f, "Get" .. part, function(self) tex = tex or self:CreateTexture() return tex end)
    end
    -- a button's label apart from its own text field (the stand-in keeps a label in .text, where a button keeps its font string)
    rawset(f, "SetText", function(self, t) rawset(self, "_standinLabel", t) end)
    rawset(f, "GetText", function(self) return rawget(self, "_standinLabel") end)
    return f
  end
end

local CRT = {}
for i, file in ipairs(files) do
  loadingFile = file
  local fn, err = load(sources[i], "@" .. file, "t", env)
  if not fn then
    report(file, err)
  else
    local ok, e = pcall(fn, "CowfeeRaidTools", CRT)
    if not ok then report(file .. " (load)", e) end
  end
end
loadingFile = "(events)"

-- the saved variables, set before ADDON_LOADED as the game does; this character on the account's active profile
local scope = readSaved(savedText)
for _, name in ipairs(savedNames) do rawset(env, name, scope[name]) end
local db = rawget(env, "CRTDB")
rawset(env, "CRTDBChar", { profile = type(db) == "table" and db.activeProfile or nil })
-- the player is a character of the account (the first in its class cache), so the addon's own note of who you are
-- finds itself already there; its name is never printed
do
  local cache, first = type(db) == "table" and type(db.classCache) == "table" and db.classCache, nil
  for k, v in pairs(cache or {}) do
    if type(k) == "string" and k:find("-", 1, true) and type(v) == "string" and (not first or k < first) then first = k end
  end
  if first then
    local name, realm, class = first:match("^([^%-]+)%-(.+)$")
    class = cache[first]
    stubs.UnitName = function(u) if u == "player" then return name, nil end return nil end
    stubs.UnitFullName = function(u) if u == "player" then return name, realm end return nil end
    stubs.GetRealmName = function() return realm end
    stubs.GetNormalizedRealmName = function() return realm end
    stubs.UnitClass = function() return class, class, 1 end
  end
end

local function fire(event, ...)
  for _, rec in ipairs(frames) do
    local f = rec.frame
    local fn = f.scripts.OnEvent
    if f.events[event] and fn then
      local ok, e = pcall(fn, f, event, ...)
      if not ok then report(rec.file .. " " .. event, e) end
    end
  end
end
local function runTimers()
  for _ = 1, 5 do
    local list = timers
    timers = {}
    for _, fn in ipairs(list) do
      local ok, e = pcall(fn)
      if not ok then report("timer", e) end
    end
    if #timers == 0 then break end
  end
end
fire("ADDON_LOADED", "CowfeeRaidTools")
fire("PLAYER_LOGIN")
fire("PLAYER_ENTERING_WORLD", true, false)
runTimers()

local B, T, S = CRT.Bosses, CRT.Timeline, CRT.SeasonStats
local active = B and B:Current()
local summary = {}
-- the Timeline's and Season Stats' reads, every saved boss and every season
local bosses, pulls, seasonPulls = 0, 0, 0
local ok, e = pcall(function()
  for id in pairs(CRT.db.timeline.bosses or {}) do
    bosses = bosses + 1
    pulls = pulls + #T:Pulls(id)
    -- the pulls the Timeline shows for the active season (each pull's own season, else its boss's)
    if active then seasonPulls = seasonPulls + #T:Pulls(id, nil, active.key) end
    for _, group in ipairs({ "nh", "mythic" }) do
      T:Pulls(id, group, active and active.key)
      T:PullCount(id, group)
    end
  end
  for _, season in ipairs(B:Seasons()) do
    for _, group in ipairs({ "nh", "mythic" }) do S:Cards(season.key, group) end
  end
end)
if not ok then report("Timeline and Season Stats reads", e) end
summary[#summary + 1] = string.format("Timeline: %d bosses, %d pulls, %d in the active season", bosses, pulls, seasonPulls)

-- every page shown, as a player opening each would (the skins reach into the game's templates: built bare); shown,
-- a frame runs its OnShow, as in the game (the pages build there)
local UI = CRT.UI
for _, k in ipairs({ "SkinTree", "SkinDropdown", "SkinButton", "SkinEditBox", "SkinCheckButton", "SkinScrollBar", "SkinCloseButton" }) do
  UI[k] = function() end
end
local function firesOnShow(f)
  rawset(f, "Show", function(self) local was = self.shown self.shown = true if not was and self.scripts.OnShow then self.scripts.OnShow(self) end end)
  rawset(f, "SetShown", function(self, on) if on then self:Show() else self:Hide() end end)
end
for _, rec in ipairs(frames) do firesOnShow(rec.frame) end
local plainFrame = stubs.CreateFrame
stubs.CreateFrame = function(...) local f = plainFrame(...) firesOnShow(f) return f end
local shown = 0
local lastPage = CRT.db.lastPage
local okStart, errStart = pcall(UI.Show, UI, "start")
if not okStart then report("the main window", errStart) end
for _, key in ipairs(UI.order or {}) do
  local okShow, err = xpcall(UI.Show, function(e) return tostring(e) .. " <- " .. (debug.traceback("", 2):gsub("\n%s*", " | "):sub(1, 600)) end, UI, key)
  if okShow then shown = shown + 1 else report("page " .. key, err) end
end
-- and the main window left on the page it was saved on
if lastPage then pcall(UI.Show, UI, lastPage) end
runTimers()
summary[#summary + 1] = string.format("%d pages shown", shown)

-- Start here > Activate Season: the pick is saved (Bosses:SetActiveSeason, what its button calls), then the reload
if action then
  local picked, why = B:SetActiveSeason(action)
  if not picked then report("Activate Season " .. action, why) end
  stubs.ReloadUI()
end
-- the logout: the game writes the saved variables
local out = serialize(savedNames, setmetatable({}, { __index = function(_, k) return rawget(env, k) end }))
SESSION_OUT = { saved = out, active = active and active.key or "", activeName = active and active.name or "", errors = table.concat(errors, "\n"), summary = table.concat(summary, "; "), reloads = reloads, seasonPulls = seasonPulls }
`;

// Comparing: every difference between two saved texts, as paths ("CRTDB.timeline.bosses[3470].pulls[2].length").
const COMPARE = String.raw`
local before, after, savedNames, ignoreSeason = ...
${SERIALIZE}
local A, B = readSaved(before), readSaved(after)
local diffs = {}
local function show(v)
  if type(v) == "table" then return "a table" end
  if type(v) == "string" then return #v > 40 and ("text of " .. #v .. " characters") or string.format("%q", v) end
  return tostring(v)
end
local function walk(a, b, where, depth)
  if type(a) == "number" and type(b) == "number" and (a == b or (a ~= a and b ~= b)) then return end
  if type(a) ~= "table" or type(b) ~= "table" then
    if a ~= b then diffs[#diffs + 1] = where .. ": " .. show(a) .. " -> " .. show(b) end
    return
  end
  if depth > 60 then
    -- never passed over: a table this deep is named, and fails the check
    diffs[#diffs + 1] = where .. ": nested deeper than 60 levels, not compared"
    return
  end
  local keys = {}
  for k in pairs(a) do keys[k] = true end
  for k in pairs(b) do keys[k] = true end
  for k in pairs(keys) do
    local sub = where .. (type(k) == "string" and k:match("^[%a_][%w_]*$") and ("." .. k) or ("[" .. (type(k) == "string" and string.format("%q", k) or tostring(k)) .. "]"))
    walk(a[k], b[k], sub, depth + 1)
  end
end
local season
for _, name in ipairs(savedNames) do
  local a, b = A[name], B[name]
  if name == "CRTDB" and type(a) == "table" and type(b) == "table" then
    -- the new season table: allowed when it is new and empty (or, with ignoreSeason, while another season is picked)
    season = b.season
    local was = a.season
    a.season, b.season = nil, nil
    if was ~= nil and not ignoreSeason then walk(was, season, "CRTDB.season", 1)
    elseif was == nil and season ~= nil and not (type(season) == "table" and (ignoreSeason or next(season) == nil)) then
      walk(nil, season, "CRTDB.season", 1)
    end
  end
  walk(a, b, name, 0)
end
table.sort(diffs)
local seasonText = "absent"
if type(season) == "table" then
  local parts = {}
  for k, v in pairs(season) do parts[#parts + 1] = k .. " = " .. tostring(v) end
  table.sort(parts)
  seasonText = #parts == 0 and "{} (new, empty)" or ("{ " .. table.concat(parts, ", ") .. " }")
end
COMPARE_OUT = { diffs = table.concat(diffs, "\n"), count = #diffs, season = seasonText }
`;

function runLua(chunk, args, outName) {
  const L = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(L);
  if (lauxlib.luaL_loadstring(L, to_luastring(chunk)) !== lua.LUA_OK) throw new Error(lua.lua_tojsstring(L, -1));
  for (const a of args) {
    if (a === null || a === undefined) lua.lua_pushnil(L);
    else if (typeof a === 'boolean') lua.lua_pushboolean(L, a);
    else if (typeof a === 'number') lua.lua_pushnumber(L, a);
    else if (Array.isArray(a)) {
      lua.lua_createtable(L, a.length, 0);
      a.forEach((s, i) => { lua.lua_pushstring(L, to_luastring(s)); lua.lua_rawseti(L, -2, i + 1); });
    } else lua.lua_pushstring(L, to_luastring(a));
  }
  if (lua.lua_pcall(L, args.length, 0, 0) !== lua.LUA_OK) throw new Error(lua.lua_tojsstring(L, -1));
  lua.lua_getglobal(L, to_luastring(outName));
  const out = {};
  lua.lua_pushnil(L);
  while (lua.lua_next(L, -2) !== 0) {
    const k = lua.lua_tojsstring(L, -2);
    out[k] = lua.lua_type(L, -1) === lua.LUA_TNUMBER ? lua.lua_tonumber(L, -1) : lua.lua_tojsstring(L, -1);
    lua.lua_pop(L, 1);
  }
  return out;
}

function session(savedText, action) {
  return runLua(SESSION, [files, sources, savedText, SAVED, action || null, VERSION, NOW], 'SESSION_OUT');
}
function compare(before, after, ignoreSeason) {
  return runLua(COMPARE, [before, after, SAVED, !!ignoreSeason], 'COMPARE_OUT');
}

// The four sessions ------------------------------------------------------------------------------------------------
const original = fs.readFileSync(savedPath, 'utf8');
let failed = false;
const log = line => console.log(line);
function report(label, s, cmp, wantActive) {
  log(`${label}: active ${s.activeName || '(none)'}; ${s.summary}`);
  if (s.errors) { failed = true; log('  Lua errors:\n    ' + s.errors.split('\n').join('\n    ')); }
  if (wantActive && s.active !== wantActive) { failed = true; log(`  expected ${wantActive} to be active, got ${s.active || '(none)'}`); }
  if (cmp) {
    log(`  saved data compared with the file: ${cmp.count} difference(s); CRTDB.season ${cmp.season}`);
    if (cmp.count > 0) { failed = true; log('    ' + cmp.diffs.split('\n').join('\n    ')); }
  }
}
log(`Checking ${path.basename(savedPath)} (${(original.length / 1048576).toFixed(1)} MB) with CRT ${VERSION} at ${root}`);
const s1 = session(original, null);
if (saveAfterLogin) fs.writeFileSync(saveAfterLogin, s1.saved);
report('1. Login as is', s1, compare(original, s1.saved), FROM);
const s2 = session(s1.saved, PICK);
report(`2. Login, then Activate Season ${PICK} and reload (the pick is saved)`, s2, compare(original, s2.saved, true), FROM);
const s3 = session(s2.saved, FROM);
report(`3. Login on ${PICK}, then Activate Season ${FROM} and reload`, s3, compare(original, s3.saved), PICK);
const s4 = session(s3.saved, null);
report(`4. Login back on ${FROM}`, s4, compare(original, s4.saved), FROM);
// back on the season it started on, the Timeline shows every pull it showed at the first login
if (s4.seasonPulls < s1.seasonPulls) {
  failed = true;
  log(`  the Timeline shows ${s4.seasonPulls} pulls of ${FROM}, ${s1.seasonPulls} at the first login`);
}
log(failed ? 'RESULT: CHANGED (see above)' : 'RESULT: UNCHANGED (only the new empty season table was added)');
process.exit(failed ? 1 : 0);
