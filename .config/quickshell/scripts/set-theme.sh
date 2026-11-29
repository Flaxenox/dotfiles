#!/usr/bin/env bash
set -euo pipefail

WALL_PATH="${1:-}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

[[ -z "$WALL_PATH" || ! -f "$WALL_PATH" ]] && exit 0

exec "$SCRIPT_DIR/set-wall.sh" "$WALL_PATH"
