#!/usr/bin/env bash
set -euo pipefail

IMG="${1:-}"
STATE_FILE="$HOME/.cache/quickshell_wall"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

[[ -z "$IMG" || ! -f "$IMG" ]] && exit 0

mkdir -p "$HOME/.cache"
printf '%s\n' "$IMG" > "$STATE_FILE"
printf '%s\n' "$IMG" > "$HOME/.cache/quickshell_theme"

POS=$(python3 "$SCRIPT_DIR/focal.py" "$IMG" 2>/dev/null || echo "0.5,0.97")

awww img "$IMG" \
  --transition-type grow \
  --transition-pos "$POS" \
  --transition-duration 2.0 \
  --transition-fps 60 \
  --transition-bezier .16,1,.3,1 &

matugen image "$IMG" --source-color-index 0

if [[ -d /etc/greetd/theme && -w /etc/greetd/theme ]]; then
  install -m 644 "$IMG" /etc/greetd/theme/wallpaper 2>/dev/null || true
  install -m 644 "$HOME/.config/quickshell/Colors.qml" /etc/greetd/theme/Colors.qml 2>/dev/null || true
fi
