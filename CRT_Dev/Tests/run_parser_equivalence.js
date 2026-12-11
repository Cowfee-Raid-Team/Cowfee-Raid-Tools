// The ability-line parser (Timeline/Reference.lua readAbility) against a frozen copy of v1.5.1's, the one Season 2's
// ability timelines were written for: every shipped Midnight-S2 boss reference must read the same, row for row and
// error for error, and so must every line of them on its own. With CRT_SAVED_DATA set to a SavedVariables file
// (CowfeeRaidTools.lua), every ability timeline text saved in it is checked the same way; nothing of it is printed.
// Usage: node run_parser_equivalence.js <addon folder>
//        CRT_SAVED_DATA=<path to a copy of CowfeeRaidTools.lua> node run_parser_equivalence.js <addon folder>
const fs = require('fs');
const path = require('path');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const root = process.argv[2];
if (!root) throw new Error('Usage: node run_parser_equivalence.js <addon folder>');
const read = rel => fs.readFileSync(path.join(root, rel), 'utf8');

// v1.5.1's readAbility, as it shipped (main at 348c219d): the name ends at the first ":", "[" or "(". Frozen here;
// never edit it to make a check pass.
const OLD_READ_ABILITY = String.raw`
-- One ability line, "Name [spell N] [section N] (options): times". Returns the row, or nil and a reason.
local function readAbility(line)
    local name, rest = line:match("^([^:%[%(]+)(.*)$")
    name = name and trim(name)
    if not name or name == "" then
        return nil, "missing the ability name"
    end
    local row = { name = name, casts = {} }
    rest = trim(rest)
    while true do
        local first = rest:sub(1, 1)
        if first == "[" then
            local id, after = rest:match("^%[%s*[Ss][Pp][Ee][Ll][Ll]%s+(%d+)%s*%]%s*(.*)$")
            local section, afterSection = rest:match("^%[%s*[Ss][Ee][Cc][Tt][Ii][Oo][Nn]%s+(%d+)%s*%]%s*(.*)$")
            if id then
                row.spellID = tonumber(id)
            elseif section then
                -- its Encounter Journal section, for the ability tooltip's Journal text (Timeline/AbilityTip.lua)
                row.sectionID = tonumber(section)
                after = afterSection
            else
                return nil, "expected [spell N] or [section N]"
            end
            rest = after
        elseif first == "(" then
            local opts, after = rest:match("^%((.-)%)%s*(.*)$")
            if not opts then
                return nil, "missing a closing bracket"
            end
            local err = readOptions(row, opts)
            if err then
                return nil, err
            end
            rest = after
        elseif first == ":" then
            local err = readTimes(row, rest:sub(2))
            if err then
                return nil, err
            end
            -- the first type colors the row, unless a color was given
            if row.types and row.types[1] then
                local c = Reference.TYPES[row.types[1]].color
                row.typeColor = { c[1], c[2], c[3] }
                row.color = row.color or row.typeColor
            end
            return row
        else
            return nil, "expected ':' and the times after the name"
        end
    end
end
`;

// The two parsers: today's Reference.lua, and the same file with its name splitting (from the readAbility comment
// block to the Order line reader) put back to v1.5.1's. Each also hands its readAbility out, for the line checks.
const current = read('CRT_Modules/Timeline/Reference.lua').replace(/\r\n/g, '\n');
const HOOK = '\nReference._readAbility = readAbility\n';
const startMark = current.indexOf('\n-- Where an ability line\'s name ends');
const endMark = current.indexOf('\n-- An Order line:');
if (startMark < 0 || endMark < 0 || endMark < startMark) throw new Error('Reference.lua: the readAbility block is not where this test looks for it');
const newSource = current.slice(0, endMark) + HOOK + current.slice(endMark);
const oldSource = current.slice(0, startMark) + '\n' + OLD_READ_ABILITY + HOOK + current.slice(endMark);

// The Season 2 pack's files, as its Season.xml lists them
const packDir = 'CRT_Data/Seasons/Midnight-S2';
const xml = read(`${packDir}/Season.xml`).replace(/<!--[\s\S]*?-->/g, '');
const packFiles = [...xml.matchAll(/<Script\s+file="([^"]+)"/g)].map(m => m[1]);

const harness = String.raw`
local newSource, oldSource, packNames, packSources, savedSource = ...
local function makeParser(src, name)
  local CRT = { Locale = function(_, english) return english end }
  assert(load(src, name))("CowfeeRaidTools", CRT)
  return CRT.TimelineReference
end
local NEW, OLD = makeParser(newSource, "Reference.lua (now)"), makeParser(oldSource, "Reference.lua (v1.5.1 readAbility)")
assert(NEW._readAbility and OLD._readAbility, "both parsers hand out readAbility")

local function same(a, b)
  if type(a) ~= type(b) then return false end
  if type(a) ~= "table" then return a == b end
  for k, v in pairs(a) do if not same(v, b[k]) then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end
local function pack(...) return { n = select("#", ...), ... } end
local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end

-- one text: the whole parse, then each ability line on its own (as Parse and CopyTo hand them to readAbility: not
-- the header lines, Boss, Difficulty, Length, Encounter, Phase and Order); returns how many differ (0 = the same)
local HEADERS = { boss = true, difficulty = true, length = true, encounter = true, phase = true, order = true }
local function compare(text)
  local bad = 0
  if not same(pack(NEW.Parse(text)), pack(OLD.Parse(text))) then bad = bad + 1 end
  local lines = 0
  for raw in (text .. "\n"):gmatch("([^\n]*)\n") do
    local line = trim((raw:gsub("\r", "")))
    local key = line:match("^(%a+)%s*:")
    if line ~= "" and line:sub(1, 1) ~= "#" and not HEADERS[key and key:lower() or ""] then
      lines = lines + 1
      if not same(pack(NEW._readAbility(line)), pack(OLD._readAbility(line))) then bad = bad + 1 end
    end
  end
  return bad, lines
end

local passed, failed = 0, 0
local function check(ok, label) if ok then passed = passed + 1 print("ok " .. label) else failed = failed + 1 print("FAIL " .. label) end end

-- The shipped Midnight-S2 references, from the real boss files
local refs = {}
local CRT = { Bosses = {} }
function CRT.Bosses:Season() end
function CRT.Bosses:SeasonData() end
function CRT.Bosses:Register(def)
  for i, text in ipairs(def.references or {}) do refs[#refs + 1] = { boss = def.name, i = i, text = text } end
end
for i, name in ipairs(packNames) do assert(load(packSources[i], name))("CowfeeRaidTools", CRT) end
check(#refs >= 10, "the Season 2 pack has its ability timelines (" .. #refs .. ")")
local shippedLines, shippedRows = 0, 0
for _, r in ipairs(refs) do
  local bad, lines = compare(r.text)
  shippedLines = shippedLines + lines
  local ref = NEW.Parse(r.text)
  check(ref ~= nil, r.boss .. " #" .. r.i .. ": reads with no error")
  shippedRows = shippedRows + (ref and #ref.rows or 0)
  check(bad == 0, r.boss .. " #" .. r.i .. ": reads the same as v1.5.1, every row and line (" .. bad .. " differ)")
end
print(string.format("Shipped Midnight-S2: %d ability timelines, %d rows, %d lines, read the same as v1.5.1", #refs, shippedRows, shippedLines))

-- A saved-data file: every text in it that reads as an ability timeline would (it has a Boss line), wherever it is
-- saved: your own ability timelines, dev drafts, copies kept aside. Only counts are printed.
if savedSource then
  local env = {}
  local fn, err = load(savedSource, "=saved data", "t", env)
  check(fn ~= nil, "the saved-data file reads: " .. tostring(err))
  if fn then
    local ok, e = pcall(fn)
    check(ok, "the saved-data file runs: " .. tostring(e))
    local seen, texts, lines, differ = {}, 0, 0, 0
    local function walk(v, depth)
      if type(v) == "string" then
        if not seen[v] and (v:find("^%s*[Bb][Oo][Ss][Ss]%s*:") or v:find("\n%s*[Bb][Oo][Ss][Ss]%s*:")) then
          seen[v] = true
          texts = texts + 1
          local bad, n = compare(v)
          lines = lines + n
          if bad > 0 then differ = differ + 1 end
        end
      elseif type(v) == "table" and depth < 40 then
        for k, x in pairs(v) do walk(k, depth + 1) walk(x, depth + 1) end
      end
    end
    walk(env, 0)
    check(differ == 0, "every saved ability timeline reads the same as v1.5.1 (" .. differ .. " of " .. texts .. " differ)")
    print(string.format("Saved data: %d ability timeline texts, %d ability lines, %d read differently from v1.5.1", texts, lines, differ))
  end
end
print(passed .. " parser equivalence checks passed, " .. failed .. " failed")
if failed > 0 then error("parser equivalence checks failed") end
`;

const L = lauxlib.luaL_newstate(); lualib.luaL_openlibs(L);
if (lauxlib.luaL_loadstring(L, to_luastring(harness)) !== lua.LUA_OK) throw Error(`harness load: ${lua.lua_tojsstring(L, -1)}`);
lua.lua_pushstring(L, to_luastring(newSource));
lua.lua_pushstring(L, to_luastring(oldSource));
for (const list of [packFiles.map(f => `${packDir}/${f}`), packFiles.map(f => read(`${packDir}/${f}`))]) {
  lua.lua_createtable(L, list.length, 0);
  list.forEach((s, i) => { lua.lua_pushstring(L, to_luastring(s)); lua.lua_rawseti(L, -2, i + 1); });
}
const saved = process.env.CRT_SAVED_DATA;
if (saved) lua.lua_pushstring(L, to_luastring(fs.readFileSync(saved, 'utf8'))); else lua.lua_pushnil(L);
if (lua.lua_pcall(L, 5, 0, 0) !== lua.LUA_OK) { console.error('LUA ERROR:', lua.lua_tojsstring(L, -1)); process.exit(1); }
