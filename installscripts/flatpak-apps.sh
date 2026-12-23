#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"

if ! command -v flatpak &>/dev/null; then
  warn "flatpak is not installed; skipping Flatpak apps"
  exit 0
fi

info "Ensuring Flathub remote is configured..."
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo || warn "Could not add Flathub remote"

PKG_FILE="$DOTFILES/packages/flatpak.txt"
if [[ ! -f "$PKG_FILE" ]]; then
  warn "Package list not found: $PKG_FILE"
  exit 0
fi

mapfile -t flatpak_pkgs < <(grep -vE '^\s*(#|$)' "$PKG_FILE" | awk '{print $1}')
if ((${#flatpak_pkgs[@]} == 0)); then
  info "No Flatpak apps listed in packages/flatpak.txt"
  exit 0
fi

info "Installing ${#flatpak_pkgs[@]} Flatpak apps from Flathub..."
flatpak install --noninteractive -y flathub "${flatpak_pkgs[@]}"
ok "Flatpak apps ready"
