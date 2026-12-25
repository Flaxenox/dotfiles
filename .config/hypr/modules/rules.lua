-- See https://wiki.hypr.land/configuring/core/rules/
hl.window_rule({
    name           = "suppress-maximize-events",
    match          = { class = ".*" },
    suppress_event = "maximize",
})

hl.window_rule({
    name  = "fix-xwayland-drags",
    match = {
        class      = "^$",
        title      = "^$",
        xwayland   = true,
        float      = true,
        fullscreen = false,
        pin        = false,
    },
    no_focus = true,
})

hl.window_rule({
    name  = "move-hyprland-run",
    match = { class = "hyprland-run" },
    move  = "20 monitor_h-120",
    float = true,
})

hl.window_rule({
    name   = "kura-picker-dialog",
    match  = { class = "kura-picker" },
    float  = true,
    center = true,
    size   = "960 640",
})

-- Bring focused floating window to front
hl.on("window.active", function(win)
    if win ~= nil and win.floating then
        hl.dispatch(hl.dsp.window.bring_to_top())
    end
end)
