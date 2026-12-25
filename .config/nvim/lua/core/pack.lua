-- Built-in Neovim 0.12+/0.13 plugin manager (vim.pack — zero lazy.nvim)
local M = {}

local function safe_req(mod)
  local ok, res = pcall(require, mod)
  return ok and res or nil
end

local function setup_icons()
  local icons = safe_req("mini.icons")
  if icons then
    icons.setup()
    if _G.MiniIcons then
      MiniIcons.mock_nvim_web_devicons()
    end
  end
end

local function setup_snacks()
  local snacks = safe_req("snacks")
  if not snacks then
    return
  end
  snacks.setup({
    bigfile = { enabled = true },
    explorer = { enabled = true },
    indent = {
      enabled = true,
      indent = { enabled = true, char = "│", hl = "SnacksIndent" },
      animate = {
        enabled = true,
        style = "out",
        easing = "outCubic",
        duration = { step = 18, total = 280 },
      },
      scope = { enabled = true, char = "▎", only_current = true, hl = "SnacksIndentScope" },
      chunk = {
        enabled = true,
        only_current = true,
        hl = "SnacksIndentChunk",
        char = {
          corner_top = "╭",
          corner_bottom = "╰",
          horizontal = "─",
          vertical = "│",
          arrow = "─",
        },
      },
    },
    input = { enabled = true },
    notifier = { enabled = true, timeout = 2500 },
    picker = { enabled = true, layout = { preset = "default" } },
    quickfile = { enabled = true },
    statuscolumn = { enabled = false },
    dashboard = {
      enabled = true,
      preset = {
        header = [[
╭──────────────────────╮
│   󰣇   n v i m        │
╰──────────────────────╯]],
        keys = {
          { icon = " ", key = "f", desc = "Find File", action = ":lua Snacks.picker.files()" },
          { icon = " ", key = "g", desc = "Find Text", action = ":lua Snacks.picker.grep()" },
          { icon = " ", key = "r", desc = "Recent Files", action = ":lua Snacks.picker.recent()" },
          { icon = "󰉋 ", key = "e", desc = "Explorer", action = ":lua Snacks.explorer()" },
          { icon = " ", key = "c", desc = "Config", action = ":lua Snacks.picker.files({ cwd = vim.fn.stdpath('config') })" },
          { icon = " ", key = "q", desc = "Quit", action = ":qa" },
        },
      },
      sections = {
        { section = "header" },
        { section = "keys", gap = 1, padding = 1 },
        { section = "startup" },
      },
    },
  })

  local map = vim.keymap.set
  map("n", "<leader>e", function() Snacks.explorer() end, { desc = "File explorer" })
  map("n", "<leader><space>", function() Snacks.picker.files() end, { desc = "Find files" })
  map("n", "<leader>ff", function() Snacks.picker.files() end, { desc = "Find files" })
  map("n", "<leader>fg", function() Snacks.picker.grep() end, { desc = "Live grep" })
  map("n", "<leader>fb", function() Snacks.picker.buffers() end, { desc = "Buffers" })
  map("n", "<leader>fr", function() Snacks.picker.recent() end, { desc = "Recent files" })
  map("n", "<leader>fh", function() Snacks.picker.help() end, { desc = "Help tags" })
  map("n", "<leader>fk", function() Snacks.picker.keymaps() end, { desc = "Keymaps" })
  map("n", "<leader>fc", function() Snacks.picker.files({ cwd = vim.fn.stdpath("config") }) end, { desc = "Config files" })
  map("n", "<leader>un", function() Snacks.notifier.hide() end, { desc = "Dismiss notifications" })
end

local function setup_noice()
  local noice = safe_req("noice")
  if not noice then
    return
  end
  noice.setup({
    cmdline = {
      enabled = true,
      view = "cmdline_popup",
      format = {
        cmdline = { pattern = "^:", icon = " 󰘳 ", lang = "vim" },
        search_down = { kind = "search", pattern = "^/", icon = "  ", lang = "regex" },
        search_up = { kind = "search", pattern = "^%?", icon = "  ", lang = "regex" },
        filter = { pattern = "^:%s*!", icon = " $ ", lang = "bash" },
        lua = { pattern = { "^:%s*lua%s+", "^:%s*lua%s*=%s*", "^:%s*=%s*" }, icon = "  ", lang = "lua" },
      },
    },
    messages = { enabled = true, view = "mini", view_error = "mini", view_warn = "mini" },
    popupmenu = { enabled = true, backend = "nui" },
    lsp = {
      override = {
        ["vim.lsp.util.convert_input_to_markdown_lines"] = true,
        ["vim.lsp.util.stylize_markdown"] = true,
      },
      hover = { enabled = true },
      signature = { enabled = false },
    },
    presets = {
      bottom_search = false,
      command_palette = true,
      long_message_to_split = true,
      lsp_doc_border = true,
    },
    views = {
      cmdline_popup = {
        position = { row = 2, col = "50%" },
        size = { width = 54, height = "auto" },
        border = { style = "rounded", padding = { 0, 1 } },
      },
      mini = {
        align = "center",
        position = { row = -2, col = "50%" },
        border = { style = "rounded" },
        timeout = 2200,
        win_options = { winblend = 0 },
      },
    },
  })
end

local function setup_lualine()
  local lualine = safe_req("lualine")
  if not lualine then
    return
  end

  local function build_theme()
    local c = require("core.theme").palette()
    local clear = { fg = c.textMuted, bg = "NONE" }
    return {
      normal = {
        a = { fg = c.onprimary, bg = c.primary, gui = "bold" },
        b = { fg = c.text, bg = c.surfaceAlt },
        c = clear,
        x = clear,
        y = { fg = c.secondary, bg = c.surfaceAlt },
        z = { fg = c.onprimary, bg = c.primary, gui = "bold" },
      },
      insert = {
        a = { fg = c.background, bg = "#a6e3a1", gui = "bold" },
        z = { fg = c.background, bg = "#a6e3a1", gui = "bold" },
      },
      visual = {
        a = { fg = c.background, bg = "#cba6f7", gui = "bold" },
        z = { fg = c.background, bg = "#cba6f7", gui = "bold" },
      },
      replace = {
        a = { fg = c.background, bg = "#f38ba8", gui = "bold" },
        z = { fg = c.background, bg = "#f38ba8", gui = "bold" },
      },
      command = {
        a = { fg = c.background, bg = "#f9e2af", gui = "bold" },
        z = { fg = c.background, bg = "#f9e2af", gui = "bold" },
      },
      inactive = { a = clear, b = clear, c = clear },
    }
  end

  local function apply()
    lualine.setup({
      options = {
        theme = build_theme(),
        globalstatus = true,
        section_separators = { left = "", right = "" },
        component_separators = { left = "", right = "" },
      },
      sections = {
        lualine_a = {
          {
            "mode",
            fmt = function(s) return "● " .. s end,
            separator = { left = "", right = "" },
            padding = { left = 1, right = 1 },
          },
        },
        lualine_b = {
          {
            "branch",
            icon = "󰘬",
            separator = { left = " ", right = "" },
            padding = { left = 1, right = 1 },
          },
          { "diff", padding = { left = 1, right = 1 } },
          { "diagnostics", padding = { left = 0, right = 1 } },
        },
        lualine_c = {
          {
            "filename",
            path = 1,
            symbols = { modified = " ●", readonly = " 󰌾", unnamed = "[new]" },
            padding = { left = 2, right = 1 },
          },
        },
        lualine_x = {
          { "filetype", icon_only = false, padding = { left = 1, right = 2 } },
        },
        lualine_y = {
          {
            "progress",
            separator = { left = "", right = " " },
            padding = { left = 1, right = 1 },
          },
        },
        lualine_z = {
          {
            "location",
            separator = { left = "", right = "" },
            padding = { left = 1, right = 1 },
          },
        },
      },
    })
  end

  apply()
  vim.api.nvim_create_autocmd("ColorScheme", {
    group = vim.api.nvim_create_augroup("IslandLualineTheme", { clear = true }),
    callback = apply,
  })
  vim.api.nvim_create_user_command("IslandThemeSync", function()
    require("core.theme").apply()
    apply()
    vim.cmd("redrawtabline")
  end, {})
end

local function setup_which_key()
  local wk = safe_req("which-key")
  if not wk then
    return
  end
  wk.setup({
    preset = "helix",
    delay = 250,
    win = { border = "rounded", padding = { 1, 2 } },
    spec = {
      { "<leader>f", group = "Find" },
      { "<leader>s", group = "Splits" },
      { "<leader>b", group = "Buffers" },
      { "<leader>g", group = "Git" },
      { "<leader>t", group = "Toggle" },
      { "<leader>c", group = "Code" },
      { "<leader>u", group = "UI" },
    },
  })
end

local function setup_editor()
  local pairs_mod = safe_req("mini.pairs")
  if pairs_mod then
    pairs_mod.setup({})
  end

  local flash = safe_req("flash")
  if flash then
    flash.setup({})
    vim.keymap.set({ "n", "x", "o" }, "s", function() flash.jump() end, { desc = "Flash jump" })
    vim.keymap.set({ "n", "x", "o" }, "S", function() flash.treesitter() end, { desc = "Flash treesitter" })
  end

  local gitsigns = safe_req("gitsigns")
  if gitsigns then
    gitsigns.setup({
      signs = {
        add = { text = "▎" },
        change = { text = "▎" },
        delete = { text = "" },
        topdelete = { text = "" },
        changedelete = { text = "▎" },
      },
      on_attach = function(buf)
        local function map(mode, lhs, rhs, desc)
          vim.keymap.set(mode, lhs, rhs, { buffer = buf, desc = desc })
        end
        map("n", "]h", function() gitsigns.nav_hunk("next") end, "Next hunk")
        map("n", "[h", function() gitsigns.nav_hunk("prev") end, "Prev hunk")
        map("n", "<leader>gs", gitsigns.stage_hunk, "Stage hunk")
        map("n", "<leader>gr", gitsigns.reset_hunk, "Reset hunk")
        map("n", "<leader>gp", gitsigns.preview_hunk, "Preview hunk")
        map("n", "<leader>gb", gitsigns.blame_line, "Blame line")
      end,
    })
  end

  local ts = safe_req("nvim-treesitter.configs")
  if ts then
    ts.setup({
      ensure_installed = {
        "lua", "luadoc", "vim", "vimdoc",
        "python", "bash", "json", "toml", "yaml",
        "markdown", "markdown_inline",
        "html", "css", "javascript", "typescript",
        "rust", "c", "cpp", "qmljs",
      },
      highlight = { enable = true },
      indent = { enable = true },
    })
  end

  local todo = safe_req("todo-comments")
  if todo then
    todo.setup({})
    vim.keymap.set("n", "]t", function() todo.jump_next() end, { desc = "Next TODO" })
    vim.keymap.set("n", "[t", function() todo.jump_prev() end, { desc = "Prev TODO" })
  end
end

local function setup_lsp()
  local mason = safe_req("mason")
  if mason then
    mason.setup({ ui = { border = "rounded" } })
  end

  local blink = safe_req("blink.cmp")
  if blink then
    blink.setup({
      keymap = {
        preset = "none",
        ["<Tab>"] = { "select_and_accept", "fallback" },
        ["<Up>"] = { "select_prev", "fallback" },
        ["<Down>"] = { "select_next", "fallback" },
        ["<C-p>"] = { "select_prev", "fallback" },
        ["<C-n>"] = { "select_next", "fallback" },
        ["<C-space>"] = { "show", "show_documentation", "hide_documentation" },
        ["<C-e>"] = { "hide", "fallback" },
      },
      appearance = { nerd_font_variant = "mono" },
      completion = {
        menu = { border = "rounded" },
        documentation = { auto_show = true, window = { border = "rounded" } },
      },
      sources = {
        default = { "lsp", "path", "snippets", "buffer" },
      },
      signature = { enabled = true, window = { border = "rounded" } },
    })
  end

  local caps = blink and blink.get_lsp_capabilities() or nil

  vim.diagnostic.config({
    virtual_text = { prefix = "●" },
    severity_sort = true,
    float = { border = "rounded" },
  })

  vim.api.nvim_create_autocmd("LspAttach", {
    group = vim.api.nvim_create_augroup("UserLspKeymaps", { clear = true }),
    callback = function(ev)
      local function map(lhs, rhs, desc)
        vim.keymap.set("n", lhs, rhs, { buffer = ev.buf, desc = desc })
      end
      map("gd", vim.lsp.buf.definition, "Go to definition")
      map("gD", vim.lsp.buf.declaration, "Go to declaration")
      map("gr", vim.lsp.buf.references, "References")
      map("gi", vim.lsp.buf.implementation, "Implementation")
      map("K", vim.lsp.buf.hover, "Hover docs")
      map("<leader>ca", vim.lsp.buf.code_action, "Code action")
      map("<leader>cr", vim.lsp.buf.rename, "Rename symbol")
      map("<leader>cd", vim.diagnostic.open_float, "Line diagnostics")
      map("[d", function() vim.diagnostic.jump({ count = -1, float = true }) end, "Prev diagnostic")
      map("]d", function() vim.diagnostic.jump({ count = 1, float = true }) end, "Next diagnostic")
    end,
  })

  local servers = {
    lua_ls = {
      settings = {
        Lua = {
          diagnostics = { globals = { "vim", "Snacks", "MiniIcons", "hl" } },
          workspace = { checkThirdParty = false },
        },
      },
    },
    pyright = {},
    rust_analyzer = {},
    clangd = {},
  }

  for name, cfg in pairs(servers) do
    if caps then
      cfg.capabilities = caps
    end
    vim.lsp.config(name, cfg)
    local bin = (name == "lua_ls" and "lua-language-server")
      or (name == "rust_analyzer" and "rust-analyzer")
      or name
    if vim.fn.executable(bin) == 1 then
      vim.lsp.enable(name)
    end
  end

  local conform = safe_req("conform")
  if conform then
    conform.setup({
      formatters_by_ft = {
        lua = { "stylua" },
        python = { "ruff_format", "black" },
        rust = { "rustfmt" },
      },
      format_on_save = false,
    })
    vim.keymap.set({ "n", "v" }, "<leader>cf", function()
      conform.format({ async = true, lsp_format = "fallback" })
    end, { desc = "Format buffer" })
  end
end

function M.setup()
  vim.pack.add({
    "https://github.com/nvim-lua/plenary.nvim",
    "https://github.com/MunifTanjim/nui.nvim",
    "https://github.com/echasnovski/mini.icons",
    "https://github.com/echasnovski/mini.pairs",
    "https://github.com/folke/snacks.nvim",
    "https://github.com/folke/noice.nvim",
    "https://github.com/nvim-lualine/lualine.nvim",
    "https://github.com/folke/which-key.nvim",
    "https://github.com/folke/flash.nvim",
    "https://github.com/lewis6991/gitsigns.nvim",
    "https://github.com/nvim-treesitter/nvim-treesitter",
    "https://github.com/folke/todo-comments.nvim",
    "https://github.com/williamboman/mason.nvim",
    "https://github.com/rafamadriz/friendly-snippets",
    { src = "https://github.com/saghen/blink.cmp", version = vim.version.range("1.*") },
    "https://github.com/neovim/nvim-lspconfig",
    "https://github.com/stevearc/conform.nvim",
  }, { confirm = false, load = true })

  setup_icons()
  setup_snacks()
  setup_noice()
  setup_lualine()
  setup_which_key()
  setup_editor()
  setup_lsp()
end

return M
