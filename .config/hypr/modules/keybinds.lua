-- See https://wiki.hypr.land/configuring/core/binds/
local mainMod     = "SUPER"
local terminal    = "kitty"

-- Apps & Window Actions
hl.bind(mainMod .. " + RETURN", hl.dsp.exec_cmd(terminal))
hl.bind(mainMod .. " + W", hl.dsp.window.close())
hl.bind(mainMod .. " + M",
  hl.dsp.exec_cmd("command -v hyprshutdown >/dev/null 2>&1 && hyprshutdown || hyprctl dispatch 'hl.dsp.exit()'"))
hl.bind(mainMod .. " + V", hl.dsp.window.float({ action = "toggle" }))
hl.bind(mainMod .. " + F", hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" }))
hl.bind(mainMod .. " + P", hl.dsp.window.pseudo())
hl.bind(mainMod .. " + J", hl.dsp.layout("togglesplit"))
hl.bind(mainMod .. " + SHIFT + B", hl.dsp.exec_cmd("$HOME/.config/quickshell/scripts/open-browser.sh"))
hl.bind(mainMod .. " + ALT + SHIFT + B", hl.dsp.exec_cmd("$HOME/.config/quickshell/scripts/open-browser.sh --private"))
hl.bind(mainMod .. " + CTRL + SHIFT + A", hl.dsp.exec_cmd("kitty -e agy"))
hl.bind(mainMod .. " + CTRL + A", hl.dsp.exec_cmd("quickshell ipc call agy toggle"))
hl.bind(mainMod .. " + SHIFT + V", hl.dsp.exec_cmd("codium"))
hl.bind(mainMod .. " + CTRL + W", hl.dsp.exec_cmd("quickshell ipc call wallpaper toggle"))
hl.bind(mainMod .. " + CTRL + T", hl.dsp.exec_cmd("quickshell ipc call theme toggle"))
hl.bind(mainMod .. " + CTRL + C", hl.dsp.exec_cmd("quickshell ipc call control toggle"))
hl.bind(mainMod .. " + CTRL + P", hl.dsp.exec_cmd("quickshell ipc call powerprofile toggle"))
hl.bind(mainMod .. " + CTRL + R", hl.dsp.exec_cmd("quickshell ipc call resources toggle"))
hl.bind(mainMod .. " + CTRL + I", hl.dsp.exec_cmd("quickshell ipc call tailscale toggle"))
hl.bind(mainMod .. " + CTRL + V", hl.dsp.exec_cmd("quickshell ipc call clipboard toggle"))
hl.bind(mainMod .. " + CTRL + E", hl.dsp.exec_cmd("quickshell ipc call emoji toggle"))
hl.bind(mainMod .. " + CTRL + RETURN", hl.dsp.exec_cmd("quickshell ipc call terminal toggle"))
hl.bind(mainMod .. " + CTRL + K", hl.dsp.exec_cmd("quickshell ipc call keybinds toggle"))
hl.bind(mainMod .. " + CTRL + S", hl.dsp.exec_cmd("quickshell ipc call settings toggle"))
hl.bind(mainMod .. " + CTRL + N", hl.dsp.exec_cmd("quickshell ipc call notifications toggle"))
hl.bind(mainMod .. " + Escape", hl.dsp.exec_cmd("quickshell ipc call power toggle"))
hl.bind(mainMod .. " + SPACE", hl.dsp.exec_cmd("quickshell ipc call launcher toggle"))
hl.bind(mainMod .. " + CTRL + L", hl.dsp.exec_cmd("quickshell ipc call todo toggle"))
hl.bind(mainMod .. " + ALT + L", hl.dsp.exec_cmd("quickshell ipc call lockscreen lock"))
hl.bind("switch:on:Lid Switch", hl.dsp.exec_cmd("quickshell ipc call lockscreen lock"), { locked = true })
hl.bind(mainMod .. " + SHIFT + F", hl.dsp.exec_cmd("kura --new-window"))

-- Screenshots (grim + slurp, saved to ~/Pictures/Screenshots)
hl.bind("Print", hl.dsp.exec_cmd("quickshell ipc call screenshot region"))
hl.bind("SHIFT + Print", hl.dsp.exec_cmd("quickshell ipc call screenshot full"))

-- Window switcher (Alt + Tab = current workspace, Super + Tab = all windows)
hl.bind("ALT + Tab", hl.dsp.exec_cmd("quickshell ipc call switcher next"))
hl.bind("ALT + SHIFT + Tab", hl.dsp.exec_cmd("quickshell ipc call switcher prev"))
hl.bind("ALT + Alt_L", hl.dsp.exec_cmd("quickshell ipc call switcher commit"), { release = true, non_consuming = true })
hl.bind("ALT + Alt_R", hl.dsp.exec_cmd("quickshell ipc call switcher commit"), { release = true, non_consuming = true })
hl.bind("ALT + SHIFT + Alt_L", hl.dsp.exec_cmd("quickshell ipc call switcher commit"), { release = true, non_consuming = true })
hl.bind("ALT + SHIFT + Alt_R", hl.dsp.exec_cmd("quickshell ipc call switcher commit"), { release = true, non_consuming = true })

hl.bind(mainMod .. " + Tab", hl.dsp.exec_cmd("quickshell ipc call switcher nextAll"))
hl.bind(mainMod .. " + SHIFT + Tab", hl.dsp.exec_cmd("quickshell ipc call switcher prevAll"))
hl.bind(mainMod .. " + Super_L", hl.dsp.exec_cmd("quickshell ipc call switcher commit"), { release = true, non_consuming = true })
hl.bind(mainMod .. " + Super_R", hl.dsp.exec_cmd("quickshell ipc call switcher commit"), { release = true, non_consuming = true })
hl.bind(mainMod .. " + SHIFT + Super_L", hl.dsp.exec_cmd("quickshell ipc call switcher commit"), { release = true, non_consuming = true })
hl.bind(mainMod .. " + SHIFT + Super_R", hl.dsp.exec_cmd("quickshell ipc call switcher commit"), { release = true, non_consuming = true })

-- Move focus with mainMod + arrow keys
hl.bind(mainMod .. " + left", hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + up", hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + down", hl.dsp.focus({ direction = "down" }))

-- Switch / Move workspaces with mainMod + [0-9]
for i = 1, 10 do
  local key = i % 10 -- 10 maps to key 0
  hl.bind(mainMod .. " + " .. key, hl.dsp.focus({ workspace = i }))
  hl.bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }))
end

-- Scratchpad (special workspace)
hl.bind(mainMod .. " + S", hl.dsp.workspace.toggle_special("magic"))
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.window.move({ workspace = "special:magic" }))

-- Scroll through workspaces & Mouse move/resize
hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mainMod .. " + mouse_up", hl.dsp.focus({ workspace = "e-1" }))
local motionBlurDrag = false
local function stopDragMotionBlur()
  if motionBlurDrag then
    motionBlurDrag = false
    hl.config({ ["decoration.motion_blur.enabled"] = false })
  end
end

hl.bind(mainMod .. " + mouse:272", function()
  local win = hl.get_active_window()
  if win ~= nil then
    motionBlurDrag = true
    hl.config({ ["decoration.motion_blur.enabled"] = true })
  end
  hl.dispatch(hl.dsp.window.drag())
end, { mouse = true })
hl.bind(mainMod .. " + mouse:272", stopDragMotionBlur, { release = true, non_consuming = true })
hl.bind("mouse:272", stopDragMotionBlur, { release = true, non_consuming = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- Volume & Brightness
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"),
  { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),
  { locked = true, repeating = true })
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),
  { locked = true, repeating = true })
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),
  { locked = true, repeating = true })
hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("quickshell ipc call osd brightnessStep 5"),
  { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("quickshell ipc call osd brightnessStep -5"),
  { locked = true, repeating = true })

-- Media (handled natively via Quickshell Mpris + Dynamic Island pill)
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("quickshell ipc call media next"), { locked = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("quickshell ipc call media playPause"), { locked = true })
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("quickshell ipc call media playPause"), { locked = true })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("quickshell ipc call media previous"), { locked = true })
hl.bind("XF86AudioStop", hl.dsp.exec_cmd("quickshell ipc call media stop"), { locked = true })
