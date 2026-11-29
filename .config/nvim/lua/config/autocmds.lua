-- Autocmds are automatically loaded on the VeryLazy event
-- Default autocmds that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/autocmds.lua
--
-- Add any additional autocmds here
-- with `vim.api.nvim_create_autocmd`
--
-- Or remove existing autocmds by their group name (which is prefixed with `lazyvim_` for the defaults)
-- e.g. vim.api.nvim_del_augroup_by_name("lazyvim_wrap_spell")

local function make_transparent()
  local groups = {
    "Normal",
    "NormalNC",
    "NormalFloat",
    "FloatBorder",
    "FloatTitle",
    "SignColumn",
    "FoldColumn",
    "LineNr",
    "CursorLineNr",
    "EndOfBuffer",
    "StatusLine",
    "StatusLineNC",
    "TabLine",
    "TabLineFill",
    "WinBar",
    "WinBarNC",
    "Pmenu",
    "NeoTreeNormal",
    "NeoTreeNormalNC",
    "NeoTreeEndOfBuffer",
    "SnacksNormal",
    "SnacksNormalNC",
    "SnacksPicker",
    "SnacksPickerBorder",
    "WhichKeyNormal",
    "LazyNormal",
    "MasonNormal",
    "TelescopeNormal",
    "TelescopeBorder",
  }
  for _, group in ipairs(groups) do
    vim.cmd("highlight " .. group .. " guibg=NONE ctermbg=NONE")
  end
end

-- Run once on startup (since autocmds.lua loads after the initial colorscheme)
make_transparent()

-- Re-run whenever you switch themes
vim.api.nvim_create_autocmd({ "ColorScheme", "VimEnter" }, {
  callback = make_transparent,
})
