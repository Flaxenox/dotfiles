#!/bin/sh
export PATH="$HOME/.local/bin:$PATH"
printf '1\n' > "${XDG_RUNTIME_DIR:-/tmp}/qs_boot_lock"
exec /usr/bin/start-hyprland -- --locked-cmd "quickshell -n" >/dev/null 2>&1
