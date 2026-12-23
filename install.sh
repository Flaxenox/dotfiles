#!/usr/bin/env bash
set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPTS="$DOTFILES/installscripts"
source "$SCRIPTS/common.sh"

banner "DOTFILES INSTALLER" "Hyprland · Quickshell · Matugen · Kitty · Neovim"

heading "1/12" "Installing paru (if missing)"
bash "$SCRIPTS/paru.sh"

heading "2/12" "Installing official pacman packages"
bash "$SCRIPTS/packages.sh"

heading "3/12" "Installing AUR apps via paru"
bash "$SCRIPTS/paru-apps.sh"

heading "4/12" "Installing Flatpak apps via Flathub"
bash "$SCRIPTS/flatpak-apps.sh"

heading "5/12" "Linking dotfiles & setting script permissions"
bash "$SCRIPTS/dotfiles.sh"

heading "6/12" "Enabling system & user services"
bash "$SCRIPTS/services.sh"

heading "7/12" "Initializing theme & wallpaper cache"
bash "$SCRIPTS/theme.sh"

heading "8/12" "Installing BreezeX-Dark cursor & GTK settings"
bash "$SCRIPTS/cursor-gtk.sh"

heading "9/12" "Applying Flatpak theme overrides"
bash "$SCRIPTS/flatpak.sh"

heading "10/12" "Installing & configuring Spicetify"
bash "$SCRIPTS/spicetify.sh"

heading "11/12" "Installing & configuring Tailscale"
FROM_INSTALLER=1 bash "$SCRIPTS/tailscale.sh" "$(id -un)"

heading "12/12" "Installing Hyprland boot service"
sudo env FROM_INSTALLER=1 bash "$SCRIPTS/hyprland.sh" "$(id -un)"

banner "ALL DONE!" "Reboot, or run:  hyprctl reload && qs -n -d"
