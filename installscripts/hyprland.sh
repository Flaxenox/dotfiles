#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  exec sudo "$0" "$@"
fi

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"

TARGET_USER="${1:-${SUDO_USER:-}}"
if [[ -z "$TARGET_USER" || "$TARGET_USER" == "root" ]]; then
  err "Usage: sudo $0 <username>"
  exit 1
fi

if ! id "$TARGET_USER" &>/dev/null; then
  err "User '$TARGET_USER' does not exist."
  exit 1
fi

USER_UID="$(id -u "$TARGET_USER")"
USER_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"

if [[ ! -d "$USER_HOME" ]]; then
  err "Home directory '$USER_HOME' for '$TARGET_USER' does not exist."
  exit 1
fi

if [[ "${FROM_INSTALLER:-0}" != "1" ]]; then
  heading "HYPR" "Installing Hyprland silent boot service"
fi

info "Installing /usr/local/bin/start-hyprland-boot..."
cat >/usr/local/bin/start-hyprland-boot <<EOF
#!/bin/sh
export USER="$TARGET_USER"
export LOGNAME="$TARGET_USER"
export HOME="$USER_HOME"
export PATH="\$HOME/.local/bin:\$PATH"
export XDG_RUNTIME_DIR="/run/user/$USER_UID"
export XDG_SESSION_TYPE="wayland"
export XDG_CURRENT_DESKTOP="Hyprland"
export XDG_SESSION_DESKTOP="Hyprland"

# Load Flatpak XDG_DATA_DIRS so ~/.local/share/flatpak/exports/share is on path.
if [ -r /etc/profile.d/flatpak.sh ]; then
    . /etc/profile.d/flatpak.sh
fi

# Clear VT1 and hide the cursor so nothing prints before Hyprland takes over.
printf '\033[2J\033[H\033[?25l' >/dev/tty1 2>/dev/null || true

# Trigger Quickshell boot lock screen when starting from boot.
printf '1\n' > "\$XDG_RUNTIME_DIR/qs_boot_lock" 2>/dev/null || true

# Drop inherited ambient/inheritable caps (e.g. cap_wake_alarm leaked by
# PAMName=login) so bubblewrap/Flatpak run cleanly while keeping CapBnd intact
# for sudo/pkexec. Use start-hyprland to avoid Hyprland 0.57+ launch warnings.
if command -v setpriv >/dev/null 2>&1; then
    if [ -x /usr/bin/start-hyprland ]; then
        exec setpriv --ambient-caps=-all --inh-caps=-all /usr/bin/start-hyprland -- --locked-cmd "quickshell -n" >/dev/null 2>&1
    fi
    exec setpriv --ambient-caps=-all --inh-caps=-all /usr/bin/Hyprland --locked-cmd "quickshell -n" >/dev/null 2>&1
fi
if [ -x /usr/bin/start-hyprland ]; then
    exec /usr/bin/start-hyprland -- --locked-cmd "quickshell -n" >/dev/null 2>&1
fi
exec /usr/bin/Hyprland --locked-cmd "quickshell -n" >/dev/null 2>&1
EOF
chmod 755 /usr/local/bin/start-hyprland-boot
ok "Boot launcher installed"

info "Creating /etc/systemd/system/hyprland.service..."
cat >/etc/systemd/system/hyprland.service <<EOF
[Unit]
Description=Hyprland Wayland Session (Silent Boot)
After=systemd-user-sessions.service systemd-logind.service dbus.service
Wants=systemd-logind.service dbus.service
Conflicts=getty@tty1.service

[Service]
Type=simple
User=$TARGET_USER
WorkingDirectory=$USER_HOME
PAMName=login
TTYPath=/dev/tty1
TTYReset=yes
TTYVHangup=yes
TTYVTDisallocate=yes
StandardInput=tty
StandardOutput=null
StandardError=null
LogLevelMax=0
AmbientCapabilities=
Environment=XDG_SESSION_TYPE=wayland
Environment=XDG_CURRENT_DESKTOP=Hyprland
Environment=XDG_SESSION_DESKTOP=Hyprland
ExecStart=/usr/local/bin/start-hyprland-boot
Restart=always
RestartSec=0

[Install]
WantedBy=graphical.target
EOF
chmod 644 /etc/systemd/system/hyprland.service
ok "Systemd unit created"

info "Disabling conflicting VT1 & display-manager services..."
rm -f /etc/systemd/system/getty@tty1.service.d/autologin.conf
rmdir --ignore-fail-on-non-empty /etc/systemd/system/getty@tty1.service.d 2>/dev/null || true
systemctl disable getty@tty1.service 2>/dev/null || true
for dm in sddm gdm lightdm ly; do
  systemctl disable "${dm}.service" 2>/dev/null || true
done
ok "Conflicting services disabled"

info "Enabling hyprland.service on boot..."
systemctl set-default graphical.target
systemctl daemon-reload
systemctl enable hyprland.service
ok "hyprland.service enabled for '$TARGET_USER'"
