-- Transparent glass Neovim theme synced live with ~/.cache/quickshell_colors.json
local M = {}

local fallback = {
  background = "#1a1111",
  surface    = "#271d1d",
  surfaceAlt = "#322827",
  text       = "#f0dedd",
  textMuted  = "#b7a2a1",
  primary    = "#ffb3b2",
  onprimary  = "#561d1f",
  secondary  = "#e6bdbb",
  border     = "#524343",
}

local function hex_to_rgb(hex)
  hex = hex:gsub("#", "")
  return tonumber(hex:sub(1, 2), 16) or 0,
    tonumber(hex:sub(3, 4), 16) or 0,
    tonumber(hex:sub(5, 6), 16) or 0
end

local function blend(a, b, t)
  local ar, ag, ab = hex_to_rgb(a)
  local br, bg, bb = hex_to_rgb(b)
  local function mix(x, y)
    return math.floor(math.max(0, math.min(255, x * (1 - t) + y * t)) + 0.5)
  end
  return string.format("#%02x%02x%02x", mix(ar, br), mix(ag, bg), mix(ab, bb))
end

local function load_palette()
  local path = vim.fn.expand("~/.cache/quickshell_colors.json")
  local f = io.open(path, "r")
  if not f then
    return vim.deepcopy(fallback)
  end
  local raw = f:read("*a")
  f:close()
  local ok, parsed = pcall(vim.json.decode, raw)
  if not ok or type(parsed) ~= "table" then
    return vim.deepcopy(fallback)
  end
  return vim.tbl_extend("force", vim.deepcopy(fallback), parsed)
end

function M.palette()
  return load_palette()
end

function M.apply()
  local c = load_palette()
  vim.g.colors_name = "matugen-glass"

  local hi = function(group, opts)
    vim.api.nvim_set_hl(0, group, opts)
  end

  local dim_fg = blend(c.textMuted, c.background, 0.35)
  -- Distinct cool slate-blue for comments so they never blend with warm code text
  local comment_fg = "#6e829e"
  local linenr_fg = "#5c6776"
  local accent_warm = "#ffd580"
  local accent_peach = "#f5b99b"
  local accent_green = "#8be9a8"
  local accent_blue = "#7cc4ff"
  local accent_red = "#f38ba8"
  local accent_mauve = "#c9a0ff"
  local accent_teal = "#7ee8e2"
  local accent_punct = "#a9b1c2"

  -- Keep backgrounds transparent so Kitty frosted glass shines straight through
  hi("Normal",          { fg = c.text, bg = "NONE" })
  hi("NormalNC",        { fg = c.text, bg = "NONE" })
  hi("NormalFloat",     { fg = c.text, bg = "NONE" })
  hi("FloatBorder",     { fg = c.border, bg = "NONE" })
  hi("FloatTitle",      { fg = c.primary, bg = "NONE", bold = true })
  hi("SignColumn",      { bg = "NONE" })
  hi("FoldColumn",      { fg = linenr_fg, bg = "NONE" })
  hi("EndOfBuffer",     { fg = c.surfaceAlt, bg = "NONE" })
  hi("VertSplit",       { fg = c.border, bg = "NONE" })
  hi("WinSeparator",    { fg = c.border, bg = "NONE" })
  hi("StatusLine",      { fg = c.text, bg = "NONE" })
  hi("StatusLineNC",    { fg = linenr_fg, bg = "NONE" })
  hi("TabLine",         { fg = c.textMuted, bg = "NONE" })
  hi("TabLineFill",     { bg = "NONE" })
  hi("TabLineSel",      { fg = c.primary, bg = c.surfaceAlt, bold = true })

  -- Dynamic Island pills (tabline, clock, cmdline, popups)
  hi("IslandFill",           { bg = "NONE" })
  hi("IslandPillActive",     { fg = c.onprimary, bg = c.primary, bold = true })
  hi("IslandPillActiveCap",  { fg = c.primary, bg = "NONE" })
  hi("IslandPillIdle",       { fg = c.textMuted, bg = c.surface })
  hi("IslandPillIdleCap",    { fg = c.surface, bg = "NONE" })
  hi("IslandPillClock",      { fg = c.secondary, bg = c.surfaceAlt, bold = true })
  hi("IslandPillClockCap",   { fg = c.surfaceAlt, bg = "NONE" })
  hi("NoiceCmdlinePopup",       { fg = c.text, bg = c.surface })
  hi("NoiceCmdlinePopupBorder", { fg = c.primary, bg = "NONE" })
  hi("NoiceCmdlinePopupTitle",  { fg = c.primary, bg = "NONE", bold = true })
  hi("NoiceCmdlineIcon",        { fg = c.primary, bg = c.surface })
  hi("NoiceCmdlineIconSearch",  { fg = accent_warm, bg = c.surface })
  hi("NoiceCmdlinePopupBorderSearch", { fg = accent_warm, bg = "NONE" })
  hi("NoiceConfirm",            { fg = c.text, bg = c.surface })
  hi("NoiceConfirmBorder",      { fg = c.primary, bg = "NONE" })

  -- Cursor, selection & line numbers
  hi("CursorLine",      { bg = blend(c.surface, c.background, 0.35) })
  hi("CursorColumn",    { bg = blend(c.surface, c.background, 0.35) })
  hi("LineNr",          { fg = linenr_fg, bg = "NONE" })
  hi("CursorLineNr",    { fg = c.primary, bg = "NONE", bold = true })
  hi("Visual",          { bg = blend(c.primary, c.background, 0.72) })
  hi("VisualNOS",       { bg = blend(c.primary, c.background, 0.72) })
  hi("Search",          { fg = c.onprimary, bg = c.primary, bold = true })
  hi("IncSearch",       { fg = c.onprimary, bg = accent_warm, bold = true })
  hi("CurSearch",       { fg = c.onprimary, bg = accent_warm, bold = true })
  hi("MatchParen",      { fg = c.primary, bg = c.surfaceAlt, bold = true })

  -- Menus & popups
  hi("Pmenu",           { fg = c.text, bg = c.surface })
  hi("PmenuSel",        { fg = c.onprimary, bg = c.primary, bold = true })
  hi("PmenuSbar",       { bg = c.surfaceAlt })
  hi("PmenuThumb",      { bg = c.border })
  hi("WildMenu",        { fg = c.onprimary, bg = c.primary })

  -- Messages & UI
  hi("Comment",         { fg = comment_fg, italic = true })
  hi("NonText",         { fg = c.border })
  hi("SpecialKey",      { fg = c.border })
  hi("Title",           { fg = c.primary, bold = true })
  hi("Directory",       { fg = accent_blue, bold = true })
  hi("ErrorMsg",        { fg = accent_red, bold = true })
  hi("WarningMsg",      { fg = accent_warm, bold = true })
  hi("MoreMsg",         { fg = accent_green })
  hi("Question",        { fg = c.secondary })
  hi("Folded",          { fg = comment_fg, bg = c.surface })

  -- Classic syntax
  hi("Constant",        { fg = accent_warm })
  hi("String",          { fg = accent_green })
  hi("Character",       { fg = accent_green })
  hi("Number",          { fg = accent_warm })
  hi("Boolean",         { fg = accent_warm, bold = true })
  hi("Float",           { fg = accent_warm })
  hi("Identifier",      { fg = c.text })
  hi("Function",        { fg = c.primary, bold = true })
  hi("Statement",       { fg = accent_mauve })
  hi("Conditional",     { fg = accent_mauve })
  hi("Repeat",          { fg = accent_mauve })
  hi("Keyword",         { fg = accent_mauve, italic = true })
  hi("Operator",        { fg = accent_punct })
  hi("PreProc",         { fg = accent_teal })
  hi("Type",            { fg = accent_blue })
  hi("Special",         { fg = accent_peach })
  hi("Delimiter",       { fg = accent_punct })
  hi("Todo",            { fg = c.background, bg = accent_warm, bold = true })
  hi("Error",           { fg = accent_red, bold = true })

  -- Treesitter links
  hi("@variable",            { fg = c.text })
  hi("@variable.builtin",    { fg = accent_red, italic = true })
  hi("@variable.parameter",  { fg = accent_peach, italic = true })
  hi("@property",            { fg = accent_teal })
  hi("@field",               { fg = accent_teal })
  hi("@function",            { fg = c.primary, bold = true })
  hi("@function.call",       { fg = c.primary })
  hi("@function.builtin",    { fg = accent_blue })
  hi("@keyword",             { fg = accent_mauve, italic = true })
  hi("@keyword.return",      { fg = accent_mauve, bold = true })
  hi("@string",              { fg = accent_green })
  hi("@string.escape",       { fg = accent_peach, bold = true })
  hi("@number",              { fg = accent_warm })
  hi("@boolean",             { fg = accent_warm, bold = true })
  hi("@type",                { fg = accent_blue })
  hi("@type.builtin",        { fg = accent_blue, italic = true })
  hi("@comment",             { fg = comment_fg, italic = true })
  hi("@comment.documentation", { fg = "#7f9bb8", italic = true })
  hi("@comment.todo",        { fg = c.background, bg = accent_warm, bold = true })
  hi("@comment.note",        { fg = c.background, bg = accent_teal, bold = true })
  hi("@comment.warning",     { fg = c.background, bg = accent_peach, bold = true })
  hi("@comment.error",       { fg = c.background, bg = accent_red, bold = true })
  hi("@punctuation",         { fg = accent_punct })
  hi("@operator",            { fg = accent_punct })
  hi("@tag",                 { fg = c.primary })
  hi("@tag.attribute",       { fg = accent_warm })

  -- Diagnostics
  hi("DiagnosticError",          { fg = accent_red })
  hi("DiagnosticWarn",           { fg = accent_warm })
  hi("DiagnosticInfo",           { fg = accent_blue })
  hi("DiagnosticHint",           { fg = accent_teal })
  hi("DiagnosticUnderlineError", { undercurl = true, sp = accent_red })
  hi("DiagnosticUnderlineWarn",  { undercurl = true, sp = accent_warm })
  hi("DiagnosticUnderlineInfo",  { undercurl = true, sp = accent_blue })
  hi("DiagnosticUnderlineHint",  { undercurl = true, sp = accent_teal })

  -- Git signs & diff
  hi("GitSignsAdd",     { fg = accent_green, bg = "NONE" })
  hi("GitSignsChange",  { fg = accent_warm, bg = "NONE" })
  hi("GitSignsDelete",  { fg = accent_red, bg = "NONE" })
  hi("DiffAdd",         { bg = blend(accent_green, c.background, 0.80) })
  hi("DiffChange",      { bg = blend(accent_blue, c.background, 0.82) })
  hi("DiffDelete",      { fg = accent_red, bg = blend(accent_red, c.background, 0.82) })
  hi("DiffText",        { bg = blend(accent_blue, c.background, 0.65) })

  -- Snacks / picker floats
  hi("SnacksPickerBorder", { fg = c.border, bg = "NONE" })
  hi("SnacksPickerTitle",  { fg = c.primary, bg = "NONE", bold = true })
  hi("SnacksIndent",       { fg = blend(c.border, c.background, 0.55) })
  hi("SnacksIndentScope",  { fg = c.primary, bold = true })
  hi("SnacksIndentChunk",  { fg = c.primary, bold = true })
  hi("WhichKeyBorder",     { fg = c.border, bg = "NONE" })
  hi("WhichKeyFloat",      { bg = "NONE" })
  hi("WhichKeyGroup",      { fg = c.primary })
  hi("WhichKeyDesc",       { fg = c.text })
  hi("WhichKeySeparator",  { fg = dim_fg })
  hi("NoiceMini",          { fg = c.text, bg = c.surface })
  hi("NoiceMiniBorder",    { fg = c.border, bg = "NONE" })
  hi("SnacksDashboardHeader", { fg = c.primary, bold = true })
  hi("SnacksDashboardKey",    { fg = c.primary, bold = true })
  hi("SnacksDashboardIcon",   { fg = c.secondary })
  hi("SnacksDashboardDesc",   { fg = c.text })
  hi("SnacksDashboardFooter", { fg = dim_fg, italic = true })
end

function M.setup()
  M.apply()
  vim.api.nvim_create_user_command("ThemeReload", function()
    M.apply()
    vim.notify("Reloaded Matugen theme", vim.log.levels.INFO)
  end, {})
end

return M
