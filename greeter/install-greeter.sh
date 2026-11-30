#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    exec sudo "$0" "$@"
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET_USER="${SUDO_USER:-flaxenox}"
USER_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"

echo "==> 1. Ensuring greetd is installed..."
if ! pacman -Qi greetd &>/dev/null; then
    pacman -S --needed --noconfirm greetd
fi
systemd-sysusers || true

echo "==> 2. Installing /etc/greetd configuration..."
install -d -m 755 /etc/greetd /etc/greetd/quickshell /etc/greetd/theme
cat > /etc/greetd/config.toml <<EOF
[terminal]
vt = 1

[initial_session]
command = "/etc/greetd/start-session.sh"
user = "$TARGET_USER"

[default_session]
command = "/etc/greetd/run-greeter.sh"
user = "greeter"
EOF
chmod 644 /etc/greetd/config.toml
install -m 644 "$SCRIPT_DIR/hyprland.lua" /etc/greetd/hyprland.lua
install -m 755 "$SCRIPT_DIR/run-greeter.sh" /etc/greetd/run-greeter.sh
install -m 755 "$SCRIPT_DIR/start-session.sh" /etc/greetd/start-session.sh

for f in qmldir shell.qml GreeterScreen.qml Clock.qml CardShadow.qml; do
    install -m 644 "$SCRIPT_DIR/quickshell/$f" "/etc/greetd/quickshell/$f"
done

cat > /etc/greetd/quickshell/GreeterConfig.qml <<EOF
pragma Singleton
import QtQuick

QtObject {
  readonly property string user: "$TARGET_USER"
  readonly property string wallpaperPath: "/etc/greetd/theme/wallpaper"
  readonly property string sessionCommand: "/etc/greetd/start-session.sh"
}
EOF
chmod 644 /etc/greetd/quickshell/GreeterConfig.qml

echo "==> 3. Syncing active theme and wallpaper..."
if [[ -f "$USER_HOME/.config/quickshell/Colors.qml" ]]; then
    install -m 644 "$USER_HOME/.config/quickshell/Colors.qml" /etc/greetd/theme/Colors.qml
else
    install -m 644 "$SCRIPT_DIR/quickshell/Colors.qml" /etc/greetd/theme/Colors.qml
fi
ln -sfn /etc/greetd/theme/Colors.qml /etc/greetd/quickshell/Colors.qml

if [[ -f "$USER_HOME/.cache/quickshell_wall" ]]; then
    WALL_PATH="$(tr -d '\r\n' < "$USER_HOME/.cache/quickshell_wall")"
    if [[ -n "$WALL_PATH" && -f "$WALL_PATH" ]]; then
        install -m 644 "$WALL_PATH" /etc/greetd/theme/wallpaper
    fi
fi

chown -R "$TARGET_USER:greeter" /etc/greetd/theme
chmod 755 /etc/greetd/theme

echo "==> 4. Removing TTY1 autologin & enabling greetd.service..."
rm -f /etc/systemd/system/getty@tty1.service.d/autologin.conf
rmdir --ignore-fail-on-non-empty /etc/systemd/system/getty@tty1.service.d 2>/dev/null || true

if [[ -L /etc/systemd/system/display-manager.service && ! -e /etc/systemd/system/display-manager.service ]]; then
    rm -f /etc/systemd/system/display-manager.service
fi
for dm in sddm gdm lightdm ly; do
    systemctl disable "$dm.service" 2>/dev/null || true
done

systemctl enable greetd.service
systemctl daemon-reload

echo "==> Done! Reboot to boot cleanly into Quickshell login."
