-- See https://wiki.hypr.land/configuring/core/autostart/
-- Uncomment entries as you set each tool up:
--
hl.on("hyprland.start", function()
  hl.exec_cmd("awww-daemon")
  hl.exec_cmd("quickshell -n")
end)
