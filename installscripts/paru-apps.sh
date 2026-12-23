#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"

if ! command -v paru &>/dev/null; then
  err "paru is not installed (run installscripts/paru.sh first)"
  exit 1
fi

PKG_FILE="$DOTFILES/packages/paru.txt"
if [[ ! -f "$PKG_FILE" ]]; then
  warn "Package list not found: $PKG_FILE"
  exit 0
fi

mapfile -t paru_pkgs < <(grep -vE '^\s*(#|$)' "$PKG_FILE" | awk '{print $1}')
if ((${#paru_pkgs[@]} == 0)); then
  info "No AUR apps listed in packages/paru.txt"
  exit 0
fi

info "Installing ${#paru_pkgs[@]} AUR apps via paru..."
paru -S --needed --noconfirm "${paru_pkgs[@]}"
ok "AUR apps ready"
