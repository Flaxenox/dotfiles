#!/bin/sh
ulimit -c 0
GREETER_STATE="${XDG_RUNTIME_DIR:-/tmp}/greeter-home"
mkdir -p "$GREETER_STATE/.cache" "$GREETER_STATE/.config" "$GREETER_STATE/.local/state" "$GREETER_STATE/.local/share"
export HOME="$GREETER_STATE"
export XDG_CACHE_HOME="$GREETER_STATE/.cache"
export XDG_CONFIG_HOME="$GREETER_STATE/.config"
export XDG_STATE_HOME="$GREETER_STATE/.local/state"
export XDG_DATA_HOME="$GREETER_STATE/.local/share"

exec /usr/bin/Hyprland -c /etc/greetd/hyprland.lua >/dev/null 2>&1
