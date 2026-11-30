hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = "1",
})

hl.config({
    misc = {
        disable_hyprland_logo          = true,
        disable_splash_rendering       = true,
        disable_watchdog_warning       = true,
        disable_xdg_env_checks         = true,
        disable_hyprland_guiutils_check = true,
        disable_autoreload             = true,
        background_color               = 0xff12140e,
    },

    animations = {
        enabled = false,
    },

    input = {
        kb_layout    = "us",
        follow_mouse = 1,
        sensitivity  = 0,
        touchpad = {
            natural_scroll = true,
        },
    },
})

hl.env("XCURSOR_THEME", "BreezeX-Light")
hl.env("XCURSOR_SIZE", "16")
hl.env("HYPRCURSOR_THEME", "BreezeX-Light")
hl.env("HYPRCURSOR_SIZE", "16")
hl.env("QT_QPA_PLATFORM", "wayland")
hl.env("QML_XHR_ALLOW_FILE_READ", "1")

hl.on("hyprland.start", function()
    hl.exec_cmd("quickshell -p /etc/greetd/quickshell >/dev/null 2>&1; hyprctl dispatch exit >/dev/null 2>&1")
end)
