// The stand-in game client the whole-addon harnesses load the addon in (run_addon.js, CRT_Dev/Tools/check-saved-data.js),
// and the .toc's files in load order.
//   CLIENT: Lua text to put at the top of a harness chunk. It makes thing, env (every addon file's globals: stubs, then
//   Lua's own, then a thing), stubs, frames ({ frame, file }, every frame made), sent (addon messages), timers
//   (C_Timer callbacks waiting), printed, errors and report(where, err), and loadingFile.
//   tocFiles(root, release): the .toc's files in order.
const fs = require('fs');
const path = require('path');

// The .toc's files in order, the season pack's Season.xml expanded, the dev block kept (a dev build) or, for a
// release build, left out as the packager does.
function tocFiles(root, release) {
  const out = [];
  let inDev = false;
  for (const raw of fs.readFileSync(path.join(root, 'CowfeeRaidTools.toc'), 'utf8').split(/\r?\n/)) {
    const line = raw.trim();
    if (line === '#@do-not-package@') inDev = true;
    if (line === '#@end-do-not-package@') inDev = false;
    if (release && inDev) continue;
    if (line === '' || line.startsWith('#')) continue;
    const rel = line.replace(/\\/g, '/');
    if (rel.endsWith('.xml')) {
      const dir = path.posix.dirname(rel);
      const xml = fs.readFileSync(path.join(root, rel), 'utf8').replace(/<!--[\s\S]*?-->/g, '');
      for (const m of xml.matchAll(/<Script\s+file="([^"]+)"/g)) out.push(dir + '/' + m[1].replace(/\\/g, '/'));
    } else {
      out.push(rel);
    }
  }
  return out;
}

const CLIENT = `
local unpack = unpack or table.unpack
local errors = {}
local function report(where, err) errors[#errors + 1] = where .. ": " .. tostring(err) end

-- The stand-in client ---------------------------------------------------------------------------------------
-- Anything not stubbed below is a "thing": callable, indexable by name, and 0 in arithmetic, so a file that
-- reads a game table it never really uses here still loads. Numbered keys are nil, so ipairs over one ends.
local thing
local thingMeta = {
  __index = function(_, k) if type(k) == "string" then return thing end return nil end,
  __newindex = function() end,
  __call = function() return thing end,
  __add = function() return 0 end, __sub = function() return 0 end, __mul = function() return 0 end,
  __div = function() return 0 end, __mod = function() return 0 end, __unm = function() return 0 end,
  __pow = function() return 0 end, __idiv = function() return 0 end,
  __concat = function(a, b) return (a == thing and "" or tostring(a)) .. (b == thing and "" or tostring(b)) end,
  __lt = function() return false end, __le = function() return false end, __len = function() return 0 end,
  __tostring = function() return "" end,
}
thing = setmetatable({}, thingMeta)

local env
local loadingFile = "?"
local frames = {} -- every frame made, in order: { frame, file }
local sent = {}   -- C_ChatInfo.SendAddonMessage calls: { prefix, text, channel, target }
local timers = {} -- C_Timer callbacks waiting: run by runTimers()
local printed = {}

local NUMERIC = { Width = true, Height = true, Scale = true, EffectiveScale = true, Alpha = true, FrameLevel = true,
  Left = true, Right = true, Top = true, Bottom = true, StringWidth = true, StringHeight = true, NumLines = true,
  Value = true, ID = true, VerticalScroll = true, HorizontalScroll = true, VerticalScrollRange = true,
  HorizontalScrollRange = true, Cursor = true, NumPoints = true, LineHeight = true, TextHeight = true, Spacing = true }
local function mock(kind, name, parent)
  local f = { kind = kind or "Frame", name = name, parent = parent, events = {}, scripts = {}, shown = true, regions = {}, children = {} }
  local m = {}
  function m:RegisterEvent(e) self.events[e] = true return true end
  function m:RegisterUnitEvent(e) self.events[e] = true return true end
  function m:UnregisterEvent(e) self.events[e] = nil end
  function m:UnregisterAllEvents() self.events = {} end
  function m:IsEventRegistered(e) return self.events[e] == true end
  function m:SetScript(k, fn) self.scripts[k] = fn end
  function m:GetScript(k) return self.scripts[k] end
  function m:HookScript(k, fn) local old = self.scripts[k] self.scripts[k] = function(...) if old then old(...) end return fn(...) end end
  function m:HasScript() return true end
  function m:Show() self.shown = true end
  function m:Hide() self.shown = false end
  function m:SetShown(v) self.shown = v and true or false end
  function m:IsShown() return self.shown end
  function m:IsVisible() return self.shown end
  function m:GetName() return self.name end
  function m:GetParent() return self.parent end
  function m:GetObjectType() return self.kind end
  function m:IsObjectType(k) return self.kind == k end
  function m:GetPoint() return nil end
  function m:GetSize() return 0, 0 end
  function m:GetCenter() return 0, 0 end
  function m:GetRect() return 0, 0, 0, 0 end
  function m:GetFont() return "Fonts\\\\FRIZQT__.TTF", 12, "" end
  function m:GetTextColor() return 1, 1, 1, 1 end
  function m:GetText() return rawget(self, "text") end
  function m:SetText(t) rawset(self, "text", t) end
  function m:GetChecked() return rawget(self, "checked") == true end
  function m:SetChecked(v) rawset(self, "checked", v and true or false) end
  function m:SetEnabled(v) rawset(self, "enabled", v and true or false) end
  function m:Enable() rawset(self, "enabled", true) end
  function m:Disable() rawset(self, "enabled", false) end
  function m:IsEnabled() return rawget(self, "enabled") ~= false end
  function m:GetRegions() return unpack(self.regions) end
  function m:GetChildren() return unpack(self.children) end
  function m:GetNumRegions() return #self.regions end
  function m:GetNumChildren() return #self.children end
  function m:IsMouseOver() return false end
  function m:IsProtected() return false end
  function m:IsForbidden() return false end
  function m:CreateTexture() local t = mock("Texture", nil, self) table.insert(self.regions, t) return t end
  function m:CreateFontString() local t = mock("FontString", nil, self) table.insert(self.regions, t) return t end
  function m:CreateLine() local t = mock("Line", nil, self) table.insert(self.regions, t) return t end
  function m:CreateMaskTexture() return mock("MaskTexture", nil, self) end
  function m:CreateAnimationGroup() return mock("AnimationGroup", nil, self) end
  function m:CreateAnimation() return mock("Animation", nil, self) end
  function m:GetFontObject() return mock("Font") end
  return setmetatable(f, { __index = function(t, k)
    if m[k] then return m[k] end
    if type(k) ~= "string" then return nil end
    local what = k:match("^Get(.+)$")
    if what and NUMERIC[what] then return function() return 0 end end
    if k:match("^Is") or k:match("^Has") or k:match("^Can") then return function() return false end end
    if k:match("^%u") then return function() return nil end end
    return nil
  end })
end

local function newFrame(kind, name, parent, template)
  local f = mock(kind, name, parent, template)
  if parent and type(parent) == "table" and rawget(parent, "children") then table.insert(parent.children, f) end
  frames[#frames + 1] = { frame = f, file = loadingFile }
  if name then env[name] = f end
  -- the templates' parts the addon reaches for
  if template and template:find("ScrollFrameTemplate") then rawset(f, "ScrollBar", mock("Slider", nil, f)) end
  if template and template:find("UIPanelButtonTemplate") then for _, k in ipairs({ "Left", "Middle", "Right" }) do rawset(f, k, mock("Texture", nil, f)) end end
  if template and template:find("BasicFrameTemplate") then rawset(f, "CloseButton", mock("Button", nil, f)) rawset(f, "TitleText", mock("FontString", nil, f)) rawset(f, "Inset", mock("Frame", nil, f)) end
  return f
end

local function fontObject()
  local o = { size = 12 }
  function o:CopyFontObject() end
  function o:GetFont() return "Fonts\\\\FRIZQT__.TTF", self.size, "" end
  function o:SetFont(_, s) self.size = s or self.size end
  function o:GetTextColor() return 1, 1, 1 end
  function o:SetTextColor() end
  function o:SetShadowColor() end
  function o:SetShadowOffset() end
  function o:GetShadowColor() return 0, 0, 0, 1 end
  function o:GetShadowOffset() return 0, 0 end
  function o:SetJustifyH() end
  function o:SetJustifyV() end
  function o:SetSpacing() end
  return o
end

local stubs = {}
stubs.CreateFrame = newFrame
stubs.CreateFont = function(name) local o = fontObject() env[name] = o return o end
stubs.CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a, GetRGB = function(c) return c.r, c.g, c.b end, GetRGBA = function(c) return c.r, c.g, c.b, c.a end } end
stubs.UIParent = mock("Frame", "UIParent")
stubs.WorldFrame = mock("Frame", "WorldFrame")
stubs.Minimap = mock("Frame", "Minimap")
stubs.GameTooltip = mock("GameTooltip", "GameTooltip")
stubs.ItemRefTooltip = mock("GameTooltip", "ItemRefTooltip")
stubs.UISpecialFrames = {}
stubs.SlashCmdList = {}
stubs.StaticPopupDialogs = {}
stubs.RAID_CLASS_COLORS = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1, colorStr = "ffffffff" } end })
stubs.issecretvalue = function() return false end
stubs.InCombatLockdown = function() return false end
stubs.IsEncounterInProgress = function() return false end
stubs.IsInGroup = function() return false end
stubs.IsInRaid = function() return false end
stubs.IsInInstance = function() return false, "none" end
stubs.GetInstanceInfo = function() return "Somewhere", "none", 0, "", 0, 0, false, 0 end
stubs.UnitIsGroupLeader = function() return false end
stubs.UnitIsGroupAssistant = function() return false end
stubs.UnitName = function(u) if u == "player" then return "Me", nil end return nil end
stubs.UnitFullName = function(u) if u == "player" then return "Me", "Realm" end return nil end
stubs.GetRealmName = function() return "Realm" end
stubs.GetNormalizedRealmName = function() return "Realm" end
stubs.UnitClass = function() return "Warrior", "WARRIOR", 1 end
stubs.UnitGUID = function() return "Player-1-0001" end
stubs.UnitExists = function(u) return u == "player" end
stubs.UnitLevel = function() return 80 end
stubs.UnitGroupRolesAssigned = function() return "NONE" end
stubs.GetNumGroupMembers = function() return 0 end
stubs.GetNumSubgroupMembers = function() return 0 end
stubs.GetSpecialization = function() return nil end
stubs.GetTime = function() return 1000 end
stubs.GetServerTime = function() return 1800000000 end
stubs.GetLocale = function() return "enUS" end
stubs.GetBuildInfo = function() return "12.0.5", "1", "Oct 1 2026", 120005 end
stubs.GetCVar = function() return nil end
stubs.GetCVarBool = function() return false end
stubs.time = function(t) return os.time(t) end
stubs.date = os.date
stubs.debugprofilestop = function() return 0 end
stubs.strtrim = function(s) return ((s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end
stubs.strsplit = function(sep, s, n) local out = {} for part in (s .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do out[#out + 1] = part end return unpack(out) end
stubs.strjoin = function(sep, ...) return table.concat({ ... }, sep) end
stubs.strlower, stubs.strupper, stubs.strlen, stubs.strsub, stubs.strfind = string.lower, string.upper, string.len, string.sub, string.find
stubs.strmatch, stubs.strrep, stubs.strbyte, stubs.strchar, stubs.gsub, stubs.format = string.match, string.rep, string.byte, string.char, string.gsub, string.format
stubs.tinsert, stubs.tremove, stubs.tconcat, stubs.sort = table.insert, table.remove, table.concat, table.sort
stubs.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
stubs.tContains = function(t, v) for _, x in ipairs(t) do if x == v then return true end end return false end
stubs.CopyTable = function(t) local o = {} for k, v in pairs(t) do o[k] = v end return o end
stubs.floor, stubs.ceil, stubs.abs, stubs.max, stubs.min, stubs.sqrt = math.floor, math.ceil, math.abs, math.max, math.min, math.sqrt
stubs.mod = math.fmod
stubs.Ambiguate = function(name) return (name or ""):gsub("%-.*$", "") end
stubs.hooksecurefunc = function(t, name, fn)
  if type(t) == "string" then name, fn, t = t, name, env end
  local old = rawget(t, name)
  if type(old) == "function" then rawset(t, name, function(...) local r = { old(...) } fn(...) return unpack(r) end) end
end
stubs.geterrorhandler = function() return function(err) report("error handler", err) end end
stubs.seterrorhandler = function() end
stubs.securecallfunction = function(fn, ...) return fn(...) end
stubs.print = function(...) local t = {} for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end printed[#printed + 1] = table.concat(t, " ") end
stubs.C_Timer = {
  After = function(_, fn) timers[#timers + 1] = fn end,
  NewTimer = function(_, fn) local t = { Cancel = function() end, IsCancelled = function() return false end } timers[#timers + 1] = fn return t end,
  NewTicker = function() return { Cancel = function() end, IsCancelled = function() return false end } end,
}
local prefixes = {}
stubs.C_ChatInfo = {
  RegisterAddonMessagePrefix = function(p) prefixes[p] = true return true end,
  IsAddonMessagePrefixRegistered = function(p) return prefixes[p] == true end,
  SendAddonMessage = function(prefix, text, channel, target) sent[#sent + 1] = { prefix = prefix, text = text, channel = channel, target = target } return 0 end,
  InChatMessagingLockdown = function() return false end,
}
stubs.C_AddOns = {
  GetAddOnMetadata = function(_, field) if field == "Version" then return "1.1.3" end return nil end,
  IsAddOnLoaded = function() return false end,
  GetAddOnEnableState = function() return 0 end,
}
stubs.C_EncodingUtil = nil
stubs.LibStub = nil
stubs.Enum = setmetatable({}, { __index = function() return setmetatable({}, { __index = function() return 0 end }) end })
stubs.CRTDBChar = nil

env = setmetatable({}, { __index = function(_, k)
  local v = stubs[k]
  if v ~= nil then return v end
  v = _G[k]
  if v ~= nil then return v end
  -- the game's fonts and frames by name, constants, C_ namespaces: a thing
  return thing
end })
env._G = env
-- the stubs that must read as missing (nil), so the addon takes its no-game path
for _, k in ipairs({ "C_EncodingUtil", "LibStub", "CRTDB", "CRTDBChar", "CRTLootDB", "CRTRecapDB", "BigWigsLoader", "DBM", "NSAPI", "VMRT", "RCLootCouncil", "WeakAuras", "C_EncounterTimeline", "C_DamageMeter" }) do
  rawset(stubs, k, nil)
end
local missing = { C_EncodingUtil = true, LibStub = true, CRTDB = true, CRTDBChar = true, CRTLootDB = true, CRTRecapDB = true, BigWigsLoader = true, DBM = true, NSAPI = true, VMRT = true, RCLootCouncil = true, WeakAuras = true, C_EncounterTimeline = true, C_DamageMeter = true }
getmetatable(env).__index = function(_, k)
  if missing[k] then return nil end
  local v = stubs[k]
  if v ~= nil then return v end
  v = _G[k]
  if v ~= nil then return v end
  return thing
end

`;

module.exports = { CLIENT, tocFiles };
