#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"

if command -v flatpak &>/dev/null; then
  flatpak override --user --filesystem=xdg-config/gtk-3.0:ro
  flatpak override --user --filesystem=xdg-config/gtk-4.0:ro
  flatpak override --user --filesystem="$DOTFILES/.config/gtk-3.0:ro"
  flatpak override --user --filesystem="$DOTFILES/.config/gtk-4.0:ro"
  flatpak override --user --env=QT_QPA_PLATFORMTHEME=gtk3
  ok "Flatpak overrides configured"
else
  warn "flatpak not installed; skipping overrides"
fi
