#!/usr/bin/env bash
set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPTS="$DOTFILES/installscripts"
source "$SCRIPTS/common.sh"

banner "DOTFILES INSTALLER" "Hyprland · Quickshell · Matugen · Kitty · Neovim"

heading "1/14" "Installing paru (if missing)"
bash "$SCRIPTS/paru.sh"

heading "2/14" "Installing official pacman packages"
bash "$SCRIPTS/packages.sh"

heading "3/14" "Installing AUR apps via paru"
bash "$SCRIPTS/paru-apps.sh"

heading "4/14" "Installing Flatpak apps via Flathub"
bash "$SCRIPTS/flatpak-apps.sh"

heading "5/14" "Linking dotfiles & setting script permissions"
bash "$SCRIPTS/dotfiles.sh"

heading "6/14" "Enabling system & user services"
bash "$SCRIPTS/services.sh"

heading "7/14" "Initializing theme & wallpaper cache"
bash "$SCRIPTS/theme.sh"

heading "8/14" "Installing BreezeX-Dark cursor & GTK settings"
bash "$SCRIPTS/cursor-gtk.sh"

heading "9/14" "Applying Flatpak theme overrides"
bash "$SCRIPTS/flatpak.sh"

heading "10/14" "Installing & configuring Spicetify"
bash "$SCRIPTS/spicetify.sh"

heading "11/14" "Installing Kura file manager"
bash "$SCRIPTS/kura.sh"

heading "12/14" "Installing ELAN7001 fingerprint driver"
FROM_INSTALLER=1 bash "$SCRIPTS/fingerprint.sh"

heading "13/14" "Installing & configuring Tailscale"
FROM_INSTALLER=1 bash "$SCRIPTS/tailscale.sh" "$(id -un)"

heading "14/14" "Installing Hyprland boot service"
sudo env FROM_INSTALLER=1 bash "$SCRIPTS/hyprland.sh" "$(id -un)"

banner "ALL DONE!" "Reboot, or run:  hyprctl reload && qs -n -d"
