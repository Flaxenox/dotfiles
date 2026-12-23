#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"

mkdir -p "$HOME/.cache"
if [[ ! -f "$HOME/.cache/quickshell_wall" ]]; then
  first_wall="$(find "$DOTFILES/wallpapers" -maxdepth 1 -type f \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \) | sort | head -n1 || true)"
  if [[ -n "$first_wall" ]]; then
    printf '%s\n' "$first_wall" > "$HOME/.cache/quickshell_wall"
    ok "Seeded default wallpaper: $first_wall"
  fi
fi

if command -v matugen &>/dev/null && [[ ! -f "$HOME/.cache/quickshell_colors.json" && -f "$HOME/.cache/quickshell_wall" ]]; then
  active_wall="$(head -n1 "$HOME/.cache/quickshell_wall" || true)"
  if [[ -n "$active_wall" && -f "$active_wall" ]]; then
    info "Generating initial Matugen colors..."
    matugen image "$active_wall" --source-color-index 0 && ok "Initial colors generated" || warn "matugen exited with warnings"
  fi
fi

if command -v python3 &>/dev/null && [[ -x "$DOTFILES/.config/quickshell/scripts/sync-themes.py" ]]; then
  info "Syncing Matugen theme files..."
  python3 "$DOTFILES/.config/quickshell/scripts/sync-themes.py" && ok "Themes synced" || warn "sync-themes.py exited with warnings"
fi
