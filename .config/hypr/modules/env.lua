-- See https://wiki.hypr.land/configuring/core/environment-variables/
hl.env("XCURSOR_SIZE", "16")
hl.env("XCURSOR_THEME", "BreezeX-Light")
hl.env("HYPRCURSOR_SIZE", "16")
hl.env("HYPRCURSOR_THEME", "BreezeX-Light")
local home = os.getenv("HOME") or "/home/flaxenox"
local askpass = home .. "/dotfiles/.config/quickshell/scripts/askpass.sh"
hl.env("QT_QPA_PLATFORMTHEME", "gtk3")
hl.env("SUDO_ASKPASS", askpass)
hl.env("SSH_ASKPASS", askpass)
hl.env("SSH_ASKPASS_REQUIRE", "prefer")
hl.env("GIT_ASKPASS", askpass)
