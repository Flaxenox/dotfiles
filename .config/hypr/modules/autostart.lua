-- See https://wiki.hypr.land/configuring/core/autostart/
-- Uncomment entries as you set each tool up:
--
hl.on("hyprland.start", function()
  hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP=Hyprland HYPRLAND_INSTANCE_SIGNATURE && systemctl --user restart xdg-desktop-portal-hyprland xdg-desktop-portal")
  hl.exec_cmd("awww-daemon")
  hl.exec_cmd("quickshell -n")
end)
