#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"

if [[ -d "$DOTFILES/BreezeX-Light" ]]; then
  info "Copying BreezeX-Light to /usr/share/icons/BreezeX-Light..."
  sudo mkdir -p /usr/share/icons
  sudo rm -rf /usr/share/icons/BreezeX-Light
  sudo cp -r --no-preserve=ownership "$DOTFILES/BreezeX-Light" /usr/share/icons/BreezeX-Light
  ok "Cursor theme installed"
else
  warn "BreezeX-Light folder not found at $DOTFILES/BreezeX-Light"
fi

if command -v gsettings &>/dev/null; then
  info "Applying gsettings..."
  gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark' || true
  gsettings set org.gnome.desktop.interface icon-theme 'breeze-dark' || true
  gsettings set org.gnome.desktop.interface cursor-theme 'BreezeX-Light' || true
  gsettings set org.gnome.desktop.interface cursor-size 16 || true
  gsettings set org.gnome.desktop.interface font-name 'Comic Mono 10' || true
  gsettings set org.gnome.desktop.interface monospace-font-name 'Comic Mono 10' || true
  gsettings set org.gnome.desktop.wm.preferences button-layout ':' || true
  ok "GTK / gsettings applied"
else
  warn "gsettings not available; skipping GTK settings"
fi
