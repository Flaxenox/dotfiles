-- See https://wiki.hypr.land/configuring/core/devices/
hl.config({
    input = {
        kb_layout    = "us",
        kb_variant   = "",
        kb_model     = "",
        kb_options   = "",
        kb_rules     = "",
        follow_mouse = 1,
        sensitivity  = 0,

        touchpad = {
            natural_scroll       = true,
            clickfinger_behavior = true,
            scroll_factor        = 0.65,
        },
    },
})

hl.gesture({
    fingers   = 3,
    direction = "horizontal",
    action    = "workspace",
})

local function is_scratchpad_open()
    local special = hl.get_active_special_workspace()
    return special ~= nil and (special.name == "special:magic" or special.name == "magic")
end

hl.gesture({
    fingers   = 3,
    direction = "up",
    action    = function()
        if not is_scratchpad_open() then
            hl.dispatch(hl.dsp.workspace.toggle_special("magic"))
        end
    end,
})

hl.gesture({
    fingers   = 3,
    direction = "down",
    action    = function()
        if is_scratchpad_open() then
            hl.dispatch(hl.dsp.workspace.toggle_special("magic"))
        end
    end,
})

hl.device({
    name        = "epic-mouse-v1",
    sensitivity = -0.5,
})
