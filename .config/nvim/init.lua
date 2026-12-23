-- Custom Neovim config
vim.g.mapleader = " "
vim.g.maplocalleader = " "

require("core.options")
require("core.keymaps")
require("core.autocmds")
require("core.theme").setup()
require("core.tabline").setup()
require("core.lazy")
