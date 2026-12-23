-- See https://wiki.hypr.land/configuring/core/config-options/
local colors = require("modules.colors")
hl.config({
  general = {
    gaps_in          = 5,
    gaps_out         = 10,
    border_size      = 2,

    col              = {
      active_border   = { colors = { colors.primary, colors.secondary }, angle = 45 },
      inactive_border = colors.inactive,
    },

    resize_on_border = false,
    allow_tearing    = false,
    layout           = "dwindle",
  },

  decoration = {
    rounding         = 10,
    rounding_power   = 2,
    active_opacity   = 1.0,
    inactive_opacity = 0.9,

    shadow           = {
      enabled      = true,
      range        = 4,
      render_power = 3,
      color        = 0xee1a1a1a,
    },

    blur             = {
      enabled           = true,
      size              = 6,
      passes            = 4,
      noise             = 0.015,
      contrast          = 1.02,
      brightness        = 1.0,
      vibrancy          = 0.45,
      vibrancy_darkness = 0.1,
      ignore_opacity    = true,
    },

    motion_blur      = {
      enabled = true,
      samples = 20,
    },
  },

  animations = {
    enabled = true,
  },

  dwindle = {
    preserve_split = true,
  },

  master = {
    new_status = "master",
  },

  scrolling = {
    fullscreen_on_one_column = true,
  },

  misc = {
    force_default_wallpaper = -1,    -- Set to 0 or 1 to disable the anime mascot wallpapers
    disable_hyprland_logo   = false, -- If true disables the random hyprland logo / anime girl background.
  },

  layers = {
    allow_new_top_layers_over_existing_fullscreen = true,
  },
})

-- Curves & Springs
hl.curve("easeOutQuint", { type = "bezier", points = { { 0.23, 1 }, { 0.32, 1 } } })
hl.curve("easeInOutCubic", { type = "bezier", points = { { 0.65, 0.05 }, { 0.36, 1 } } })
hl.curve("linear", { type = "bezier", points = { { 0, 0 }, { 1, 1 } } })
hl.curve("almostLinear", { type = "bezier", points = { { 0.5, 0.5 }, { 0.75, 1 } } })
hl.curve("quick", { type = "bezier", points = { { 0.15, 0 }, { 0.1, 1 } } })
hl.curve("wsSlide", { type = "bezier", points = { { 0.16, 1 }, { 0.3, 1 } } })
hl.curve("winIn", { type = "bezier", points = { { 0.12, 1 }, { 0.25, 1 } } })
hl.curve("winOut", { type = "bezier", points = { { 0.2, 1 }, { 0.3, 1 } } })
hl.curve("winSpring", { type = "spring", mass = 1, stiffness = 380, damping = 32 })

-- Animations
hl.animation({ leaf = "global", enabled = true, speed = 10, bezier = "default" })
hl.animation({ leaf = "border", enabled = true, speed = 5.39, bezier = "easeOutQuint" })
hl.animation({ leaf = "windows", enabled = true, speed = 3.4, spring = "winSpring" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 3.2, spring = "winSpring", style = "popin 68%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 2.6, bezier = "winOut", style = "popin 72%" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 3.5, bezier = "winIn" })
hl.animation({ leaf = "fadeIn", enabled = true, speed = 2.2, bezier = "winIn" })
hl.animation({ leaf = "fadeOut", enabled = true, speed = 2.1, bezier = "winOut" })
hl.animation({ leaf = "fade", enabled = true, speed = 2.8, bezier = "winOut" })
hl.animation({ leaf = "layers", enabled = true, speed = 3.81, bezier = "easeOutQuint" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 4, bezier = "easeOutQuint", style = "fade" })
hl.animation({ leaf = "layersOut", enabled = true, speed = 1.5, bezier = "linear", style = "fade" })
hl.animation({ leaf = "fadeLayersIn", enabled = true, speed = 1.79, bezier = "almostLinear" })
hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 1.39, bezier = "almostLinear" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 4.2, bezier = "wsSlide", style = "slide" })
hl.animation({ leaf = "workspacesIn", enabled = true, speed = 4.2, bezier = "wsSlide", style = "slide" })
hl.animation({ leaf = "workspacesOut", enabled = true, speed = 4.2, bezier = "wsSlide", style = "slide" })
hl.animation({ leaf = "zoomFactor", enabled = true, speed = 7, bezier = "quick" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 4.5, bezier = "wsSlide", style = "slidevert" })
hl.animation({ leaf = "specialWorkspaceIn", enabled = true, speed = 4.5, bezier = "wsSlide", style = "slidevert" })
hl.animation({ leaf = "specialWorkspaceOut", enabled = true, speed = 4.0, bezier = "wsSlide", style = "slidevert" })
