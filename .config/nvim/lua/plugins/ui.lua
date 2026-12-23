return {
  {
    "echasnovski/mini.icons",
    version = false,
    config = function()
      require("mini.icons").setup()
      MiniIcons.mock_nvim_web_devicons()
    end,
  },

  {
    "folke/snacks.nvim",
    priority = 1000,
    lazy = false,
    opts = {
      bigfile = { enabled = true },
      explorer = { enabled = true },
      indent = {
        enabled = true,
        indent = {
          enabled = true,
          char = "│",
          hl = "SnacksIndent",
        },
        animate = {
          enabled = true,
          style = "out",
          easing = "outCubic",
          duration = {
            step = 18,
            total = 280,
          },
        },
        scope = {
          enabled = true,
          char = "▎",
          only_current = true,
          hl = "SnacksIndentScope",
        },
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
      picker = {
        enabled = true,
        layout = { preset = "default" },
      },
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
    },
    keys = {
      { "<leader>e", function() Snacks.explorer() end, desc = "File explorer" },
      { "<leader><space>", function() Snacks.picker.files() end, desc = "Find files" },
      { "<leader>ff", function() Snacks.picker.files() end, desc = "Find files" },
      { "<leader>fg", function() Snacks.picker.grep() end, desc = "Live grep" },
      { "<leader>fb", function() Snacks.picker.buffers() end, desc = "Buffers" },
      { "<leader>fr", function() Snacks.picker.recent() end, desc = "Recent files" },
      { "<leader>fh", function() Snacks.picker.help() end, desc = "Help tags" },
      { "<leader>fk", function() Snacks.picker.keymaps() end, desc = "Keymaps" },
      { "<leader>fc", function() Snacks.picker.files({ cwd = vim.fn.stdpath("config") }) end, desc = "Config files" },
      { "<leader>un", function() Snacks.notifier.hide() end, desc = "Dismiss notifications" },
    },
  },

  -- Dynamic Island floating pill command line, search pill & rounded popups
  {
    "folke/noice.nvim",
    event = "VeryLazy",
    dependencies = { "MunifTanjim/nui.nvim" },
    opts = {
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
      messages = {
        enabled = true,
        view = "mini",
        view_error = "mini",
        view_warn = "mini",
      },
      popupmenu = {
        enabled = true,
        backend = "nui",
      },
      lsp = {
        override = {
          ["vim.lsp.util.convert_input_to_markdown_lines"] = true,
          ["vim.lsp.util.stylize_markdown"] = true,
        },
        hover = { enabled = true },
        signature = { enabled = false }, -- blink.cmp handles rounded signature help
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
          border = {
            style = "rounded",
            padding = { 0, 1 },
          },
        },
        mini = {
          align = "center",
          position = { row = -2, col = "50%" },
          border = { style = "rounded" },
          timeout = 2200,
          win_options = { winblend = 0 },
        },
      },
    },
  },

  -- Floating pill islands statusline (transparent gaps between rounded pills)
  {
    "nvim-lualine/lualine.nvim",
    dependencies = { "echasnovski/mini.icons" },
    config = function()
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
          inactive = {
            a = clear,
            b = clear,
            c = clear,
          },
        }
      end

      local function setup_lualine()
        require("lualine").setup({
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
              {
                "diff",
                padding = { left = 1, right = 1 },
              },
              {
                "diagnostics",
                padding = { left = 0, right = 1 },
              },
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

      setup_lualine()
      vim.api.nvim_create_autocmd("ColorScheme", {
        group = vim.api.nvim_create_augroup("IslandLualineTheme", { clear = true }),
        callback = setup_lualine,
      })
      vim.api.nvim_create_user_command("IslandThemeSync", function()
        require("core.theme").apply()
        setup_lualine()
        vim.cmd("redrawtabline")
      end, {})
    end,
  },

  {
    "folke/which-key.nvim",
    event = "VeryLazy",
    opts = {
      preset = "helix",
      delay = 250,
      win = {
        border = "rounded",
        padding = { 1, 2 },
      },
      spec = {
        { "<leader>f", group = "Find" },
        { "<leader>s", group = "Splits" },
        { "<leader>b", group = "Buffers" },
        { "<leader>g", group = "Git" },
        { "<leader>t", group = "Toggle" },
        { "<leader>c", group = "Code" },
        { "<leader>u", group = "UI" },
      },
    },
  },
}
