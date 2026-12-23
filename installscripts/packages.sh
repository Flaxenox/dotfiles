#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"

PKG_FILE="$DOTFILES/packages/pacman.txt"
if [[ ! -f "$PKG_FILE" ]]; then
  warn "Package list not found: $PKG_FILE"
  exit 0
fi

mapfile -t pacman_pkgs < <(grep -vE '^\s*(#|$)' "$PKG_FILE" | awk '{print $1}')
if ((${#pacman_pkgs[@]} == 0)); then
  info "No official packages listed in packages/pacman.txt"
  exit 0
fi

info "Installing ${#pacman_pkgs[@]} official packages via pacman..."
sudo pacman -S --needed --noconfirm "${pacman_pkgs[@]}"
ok "Official packages ready"
