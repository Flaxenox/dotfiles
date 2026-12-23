local opt = vim.opt

-- Line numbers (fixed absolute)
opt.number = true
opt.relativenumber = false
opt.numberwidth = 3
opt.signcolumn = "yes"
opt.cursorline = true

-- Indentation
opt.tabstop = 2
opt.shiftwidth = 2
opt.softtabstop = 2
opt.expandtab = true
opt.smartindent = true
opt.shiftround = true

-- Search
opt.ignorecase = true
opt.smartcase = true
opt.hlsearch = true
opt.incsearch = true

-- Appearance & glass feel
opt.termguicolors = true
opt.wrap = false
opt.scrolloff = 8
opt.sidescrolloff = 8
opt.pumheight = 12
opt.pumblend = 0
opt.winblend = 0
opt.laststatus = 3
opt.showtabline = 2
opt.showmode = false
opt.cmdheight = 0
opt.winborder = "rounded"
opt.fillchars = {
  eob = " ",
  fold = " ",
  vert = "│",
  horiz = "─",
  diff = "╱",
}

-- Splits
opt.splitright = true
opt.splitbelow = true

-- Files, undo & clipboard
opt.clipboard = "unnamedplus"
opt.undofile = true
opt.undolevels = 10000
opt.swapfile = false
opt.backup = false
opt.autoread = true
opt.confirm = true

-- Editing & responsiveness
opt.mouse = "a"
opt.updatetime = 200
opt.timeoutlen = 300
opt.completeopt = { "menu", "menuone", "noselect" }
opt.shortmess:append("WcI")
opt.iskeyword:append("-")
