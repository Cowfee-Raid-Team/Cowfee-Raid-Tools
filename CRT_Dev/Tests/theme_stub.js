// The theme for harnesses that load a page or window with a stubbed CRT.UI: themeLua(where) returns Lua code that
// defines CRT_THEME(CRT, UI). It loads CRT_Core/Themes.lua into CRT (keeping any colours the harness set on CRT.PALETTE)
// and the real colour helpers from CRT_Core/UI/Panel.lua (the code between its [theme helpers] and [/theme helpers]
// markers) onto UI: UI.Color, UI.Hex, UI.ColorText, UI.GoodText, UI.WarnText, UI.BadText, UI.HeadingText and UI.ThemedText. UI.Tint
// and UI:OnTheme are small stand-ins with the same behaviour. UI.SwitchTheme(key) stands in for UI:SetTheme: it refills
// CRT.PALETTE and repaints tinted parts, themed texts and the hooks, so a harness can check a module follows a live switch.
// run_themes.js tests the real UI:SetTheme. The real CRT_Core/UI/Tooltip.lua is loaded onto UI too (UI.TooltipOwner), unless
// the harness already has it; CRT_TOOLTIP(CRT, UI) loads only that, for a harness with no other CRT.UI. CRT_THEME also loads
// CRT_Core/MarkerText.lua (CRT.MarkerText and CRT.MarkerCodes), which the .toc loads right after Themes.lua; CRT_MARKERS(CRT)
// loads only that. CRT_THEME also loads CRT_Core/Names.lua (CRT.ShortName, the name every window draws), which the .toc
// loads right after MarkerText.lua; CRT_NAMES(CRT) loads only that. CRT_THEME also loads CRT_Modules/Notes/Classes.lua
// (CRT.NoteClasses, the class lookup the Raid Notes page, the editor and the note windows share; it makes its one frame
// on its first lookup); CRT_NOTE_CLASSES(CRT) loads only that.
// CRT_THEME also puts the real greyed controls' reason helpers on UI (CRT_REASONS(UI): UI.Usable, UI.DisabledReason,
// UI.DisabledTooltip, UI.DisabledCover, UI.GreyWhy from CRT_Core/UI/Controls.lua) unless the harness has its own.
// CRT_THEME also puts the real UI.LinkButton on UI (Controls.lua's [link button] block) unless the harness has its own,
// and the real UI.StatCard (its [stat card] block).
// CRT_THEME also puts the real text-fit helpers and tab strip on UI (CRT_TEXT_FIT(UI): UI.FitButton, UI:FitTab, UI.Flow,
// UI.TabStrip from CRT_Core/UI/Panel.lua) unless the harness has its own.
// It also defines CRT_HELP_PLAIN(text), the real UI.TooltipPlain (Panel.lua, between its [tooltip plain] markers): a
// list-form help text (UI.AddTooltipText) as one string, for checks that search a (?)'s text. CRT_THEME puts it on UI
// as UI.TooltipPlain when the harness has none.
// Usage, in a harness: const themeLua = require('./theme_stub'); put themeLua(where) before the Lua source, then call
// CRT_THEME(CRT, CRT.UI) before loading the module files. where is the addon folder, a file in it, or a list of files
// (the harness's arguments): the folder holding CRT_Core/Themes.lua is found from them.
const fs = require('fs');
const path = require('path');

function findRoot(where) {
  for (const p of [].concat(where)) {
    let d = path.resolve(p);
    for (let i = 0; i < 8; i++) {
      if (fs.existsSync(path.join(d, 'CRT_Core', 'Themes.lua'))) return d;
      d = path.dirname(d);
    }
  }
  throw new Error('theme_stub: no CRT_Core/Themes.lua above ' + [].concat(where).join(', '));
}

// The helper block of CRT_Core/UI/Panel.lua, between its markers.
function helperBlock(root) {
  const panel = fs.readFileSync(path.join(root, 'CRT_Core/UI/Panel.lua'), 'utf8');
  const start = panel.indexOf('-- [theme helpers]');
  const end = panel.indexOf('-- [/theme helpers]');
  if (start < 0 || end < start) throw new Error('theme_stub: the [theme helpers] markers are missing from Panel.lua');
  return panel.slice(panel.indexOf('\n', start) + 1, end);
}

// The greyed controls' reason helpers from CRT_Core/UI/Controls.lua, between its [disabled reason] markers: UI.Usable,
// UI.DisabledReason, UI.DisabledTooltip, UI.DisabledCover and UI.GreyWhy (UX rule 5).
function reasonBlock(root) {
  const controls = fs.readFileSync(path.join(root, 'CRT_Core/UI/Controls.lua'), 'utf8');
  const start = controls.indexOf('-- [disabled reason]');
  const end = controls.indexOf('-- [/disabled reason]');
  if (start < 0 || end < start) throw new Error('theme_stub: the [disabled reason] markers are missing from Controls.lua');
  return controls.slice(controls.indexOf('\n', start) + 1, end);
}

// The stat card from CRT_Core/UI/Controls.lua, between its [stat card] markers: UI.StatCard (the catalog's Stat card).
function statCardBlock(root) {
  const controls = fs.readFileSync(path.join(root, 'CRT_Core/UI/Controls.lua'), 'utf8');
  const start = controls.indexOf('-- [stat card]');
  const end = controls.indexOf('-- [/stat card]');
  if (start < 0 || end < start) throw new Error('theme_stub: the [stat card] markers are missing from Controls.lua');
  return controls.slice(controls.indexOf('\n', start) + 1, end);
}

// The link button from CRT_Core/UI/Controls.lua, between its [link button] markers: UI.LinkButton (the catalog's Link
// line), which needs the theme helpers and the reason helpers above it.
function linkBlock(root) {
  const controls = fs.readFileSync(path.join(root, 'CRT_Core/UI/Controls.lua'), 'utf8');
  const start = controls.indexOf('-- [link button]');
  const end = controls.indexOf('-- [/link button]');
  if (start < 0 || end < start) throw new Error('theme_stub: the [link button] markers are missing from Controls.lua');
  return controls.slice(controls.indexOf('\n', start) + 1, end);
}

// A block of CRT_Core/UI/Panel.lua between its -- [name] and -- [/name] markers.
function panelBlock(root, name) {
  const panel = fs.readFileSync(path.join(root, 'CRT_Core/UI/Panel.lua'), 'utf8');
  const start = panel.indexOf('-- [' + name + ']');
  const end = panel.indexOf('-- [/' + name + ']');
  if (start < 0 || end < start) throw new Error('theme_stub: the [' + name + '] markers are missing from Panel.lua');
  return panel.slice(panel.indexOf('\n', start) + 1, end);
}

// UI.TooltipPlain from CRT_Core/UI/Panel.lua, between its [tooltip plain] markers.
function plainBlock(root) {
  const panel = fs.readFileSync(path.join(root, 'CRT_Core/UI/Panel.lua'), 'utf8');
  const start = panel.indexOf('-- [tooltip plain]');
  const end = panel.indexOf('-- [/tooltip plain]');
  if (start < 0 || end < start) throw new Error('theme_stub: the [tooltip plain] markers are missing from Panel.lua');
  return panel.slice(panel.indexOf('\n', start) + 1, end);
}

module.exports = function themeLua(where) {
  const root = findRoot(where);
  const src = fs.readFileSync(path.join(root, 'CRT_Core/Themes.lua'), 'utf8');
  const helpers = helperBlock(root);
  const plain = plainBlock(root);
  const tooltip = fs.readFileSync(path.join(root, 'CRT_Core/UI/Tooltip.lua'), 'utf8');
  const markers = fs.readFileSync(path.join(root, 'CRT_Core/MarkerText.lua'), 'utf8');
  const names = fs.readFileSync(path.join(root, 'CRT_Core/Names.lua'), 'utf8');
  const classes = fs.readFileSync(path.join(root, 'CRT_Modules/Notes/Classes.lua'), 'utf8');
  const reasons = reasonBlock(root);
  const link = linkBlock(root);
  const statCard = statCardBlock(root);
  const textFit = panelBlock(root, 'text fit');
  const tabStrip = panelBlock(root, 'tab strip');
  for (const s of [src, helpers, plain, tooltip, markers, names, classes, reasons, link, statCard, textFit, tabStrip]) if (s.includes(']====]')) throw new Error('theme_stub: a source holds the long-string closer');
  return `
-- CRT_HELP_PLAIN(text): the real UI.TooltipPlain, a list-form help text as one string
CRT_HELP_PLAIN = assert(load("local UI = {} " .. [====[${plain}]====] .. " return UI.TooltipPlain", "Panel.lua UI.TooltipPlain"))()
-- CRT_TOOLTIP(CRT, UI): the real CRT_Core/UI/Tooltip.lua onto UI (by default CRT.UI); it reads CRT.db when a tooltip opens
function CRT_TOOLTIP(CRT, UI)
  UI = UI or CRT.UI
  -- CRT_Core/UI/Panel.lua's window lookup, which Tooltip.lua uses: without Panel.lua nothing is in a CRT window
  if not UI.WindowOf then UI.WindowOf = function() return nil end end
  assert(load([====[${tooltip}]====], "CRT_Core/UI/Tooltip.lua"))("CowfeeRaidTools", setmetatable({ UI = UI }, { __index = CRT }))
end
-- CRT_MARKERS(CRT): the real CRT_Core/MarkerText.lua into CRT
function CRT_MARKERS(CRT)
  assert(load([====[${markers}]====], "CRT_Core/MarkerText.lua"))("CowfeeRaidTools", CRT)
end
-- CRT_NAMES(CRT): the real CRT_Core/Names.lua into CRT (CRT.ShortName)
function CRT_NAMES(CRT)
  assert(load([====[${names}]====], "CRT_Core/Names.lua"))("CowfeeRaidTools", CRT)
end
-- CRT_NOTE_CLASSES(CRT): the real CRT_Modules/Notes/Classes.lua into CRT (CRT.NoteClasses)
function CRT_NOTE_CLASSES(CRT)
  assert(load([====[${classes}]====], "CRT_Modules/Notes/Classes.lua"))("CowfeeRaidTools", CRT)
end
-- CRT_REASONS(UI): the real greyed controls' reason helpers (Controls.lua's [disabled reason] block) onto UI, unless it
-- has its own
function CRT_REASONS(UI)
  if not UI.DisabledCover then
    assert(load("local UI = ... " .. [====[${reasons}]====], "Controls.lua disabled reason"))(UI)
  end
end
-- CRT_TEXT_FIT(UI): the real text-fit helpers (Panel.lua's [text fit] block: UI.FitButton, UI:FitTab, UI.Flow) and
-- tab strip (its [tab strip] block: UI.TabStrip) onto UI, unless it has its own. A stubbed UI:RegisterTab that does
-- nothing leaves a strip's tabs unsized; the real one is tested in run_textfit.js.
function CRT_TEXT_FIT(UI)
  -- the game's hooksecurefunc, when the harness has none: runs fn after the method (UI.FitButton refits on SetText)
  hooksecurefunc = hooksecurefunc or function(t, name, fn) if type(t) == "string" then t, name, fn = _G, t, name end local old = t[name] if type(old) ~= "function" then return end rawset(t, name, function(...) local r = { old(...) } fn(...) return (unpack or table.unpack)(r) end) end
  UI.PanelButtonWidth = UI.PanelButtonWidth or function(w) return math.max(40, math.ceil(w or 0) + 28) end
  UI.RegisterTab = UI.RegisterTab or function() end
  UI.OnFonts = UI.OnFonts or function() end
  if not UI.FitButton then
    assert(load("local UI = ... " .. [====[${textFit}]====], "Panel.lua text fit"))(UI)
  end
  if not UI.TabStrip then
    assert(load("local UI = ... " .. [====[${tabStrip}]====], "Panel.lua tab strip"))(UI)
  end
end
function CRT_THEME(CRT, UI)
  UI = UI or {} -- a harness with no CRT.UI yet takes the palette only
  CRT_REASONS(UI)
  CRT_TEXT_FIT(UI)
  local own = CRT.PALETTE
  assert(load([====[${src}]====], "Themes.lua"))("CowfeeRaidTools", CRT)
  CRT_MARKERS(CRT)
  CRT_NAMES(CRT)
  if not CRT.NoteClasses then CRT_NOTE_CLASSES(CRT) end
  for k, v in pairs(own or {}) do
    local m = CRT.PALETTE[k]
    if m then m[1], m[2], m[3] = v[1], v[2], v[3] else CRT.PALETTE[k] = v end
  end
  local tinted, hooks = {}, {}
  local themedTexts = {}
  -- Panel.lua's helpers, run with its upvalues: UI, CRT and themedTexts
  assert(load("local UI, CRT, themedTexts = ... " .. [====[${helpers}]====], "Panel.lua theme helpers"))(UI, CRT, themedTexts)
  local function paint(region, method, t)
    local c = type(t.key) == "table" and t.key or CRT.PALETTE[t.key]
    if c and region[method] then region[method](region, c[1], c[2], c[3], t.alpha or 1) end
  end
  function UI.Tint(region, method, key, alpha)
    tinted[region] = tinted[region] or {}
    local t = { key = key, alpha = alpha }
    tinted[region][method] = t
    paint(region, method, t)
  end
  function UI.OnTheme(_, fn) hooks[#hooks + 1] = fn end
  function UI.SwitchTheme(key)
    CRT:UseTheme(key)
    CRT.db = CRT.db or {}
    CRT.db.ui = CRT.db.ui or {}
    CRT.db.ui.theme, CRT.db.ui.modern = key, CRT:ThemeInfo(key).modern
    for region, list in pairs(tinted) do for method, t in pairs(list) do paint(region, method, t) end end
    for fs, build in pairs(themedTexts) do fs:SetText(build()) end
    for _, fn in ipairs(hooks) do fn() end
  end
  UI.TooltipPlain = UI.TooltipPlain or CRT_HELP_PLAIN
  -- the real CRT_Core/UI/Tooltip.lua (UI.TooltipOwner) onto UI, reading CRT.db when a tooltip opens
  if not UI.TooltipOwner then
    CRT_TOOLTIP(CRT, UI)
  end
  -- the real UI.LinkButton (Controls.lua's [link button] block), unless the harness has its own
  if not UI.LinkButton then
    assert(load("local UI = ... " .. [====[${link}]====], "Controls.lua link button"))(UI)
  end
  -- the real UI.StatCard (Controls.lua's [stat card] block), unless the harness has its own
  if not UI.StatCard then
    assert(load("local UI = ... " .. [====[${statCard}]====], "Controls.lua stat card"))(UI)
  end
  -- UI.HelpRight over the harness's own UI.Help stand-in: the icon keeps its target (helpTarget) and
  -- sits HELP_GAP right of it. The real placement (a font string's text edge, a check box's label) is
  -- tested in run_help.js.
  UI.HELP_GAP = UI.HELP_GAP or 4
  UI.HELP_SIZE = UI.HELP_SIZE or 20
  if not UI.HelpRight then
    function UI.HelpRight(target, title, text, opts)
      local parent = opts and opts.parent
      if not parent and type(target) == "table" and target.GetParent then
        parent = target:GetParent()
      end
      local b = UI.Help(type(parent) == "table" and parent or target, title, text)
      if type(b) == "table" then
        rawset(b, "helpTarget", target)
        if b.SetPoint then b:SetPoint("LEFT", target, "RIGHT", UI.HELP_GAP, 0) end
      end
      return b
    end
  end
end
`;
};

// Only CRT_TEXT_FIT(UI), for a harness with its own CRT.UI and no CRT_THEME: textFitLua(where) returns the Lua code
// that defines it (the real UI.FitButton, UI:FitTab, UI.Flow, UI:OnFonts and UI.TabStrip from CRT_Core/UI/Panel.lua).
module.exports.textFitLua = function textFitLua(where) {
  const root = findRoot(where);
  const textFit = panelBlock(root, 'text fit');
  const tabStrip = panelBlock(root, 'tab strip');
  return `
function CRT_TEXT_FIT(UI)
  -- the game's hooksecurefunc, when the harness has none: runs fn after the method (UI.FitButton refits on SetText)
  hooksecurefunc = hooksecurefunc or function(t, name, fn) if type(t) == "string" then t, name, fn = _G, t, name end local old = t[name] if type(old) ~= "function" then return end rawset(t, name, function(...) local r = { old(...) } fn(...) return (unpack or table.unpack)(r) end) end
  UI.PanelButtonWidth = UI.PanelButtonWidth or function(w) return math.max(40, math.ceil(w or 0) + 28) end
  UI.RegisterTab = UI.RegisterTab or function() end
  if not UI.FitButton then
    assert(load("local UI = ... " .. [====[${textFit}]====], "Panel.lua text fit"))(UI)
  end
  if not UI.TabStrip then
    assert(load("local UI = ... " .. [====[${tabStrip}]====], "Panel.lua tab strip"))(UI)
  end
end
`;
};
