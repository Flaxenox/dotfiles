#!/usr/bin/env bash
set -euo pipefail

OUT_DIR="$HOME/Pictures/Screenshots"
mode="${1:-region}"

mkdir -p "$OUT_DIR"
stamp="$(date +%Y-%m-%d_%H-%M-%S_%3N)"
out_file="$OUT_DIR/screenshot_${stamp}.png"

case "$mode" in
    region)
        if ! command -v slurp &>/dev/null || ! command -v grim &>/dev/null; then
            command -v notify-send &>/dev/null && \
                notify-send -a "Screenshot" -t 4000 -i dialog-error "Screenshot failed" "grim and slurp are required" || true
            exit 1
        fi
        geom="$(slurp)" || exit 0
        [[ -z "$geom" ]] && exit 0
        grim -g "$geom" "$out_file"
        ;;
    full)
        if ! command -v grim &>/dev/null; then
            command -v notify-send &>/dev/null && \
                notify-send -a "Screenshot" -t 4000 -i dialog-error "Screenshot failed" "grim is required" || true
            exit 1
        fi
        grim "$out_file"
        ;;
    *)
        echo "Usage: $0 {region|full}" >&2
        exit 1
        ;;
esac

if command -v notify-send &>/dev/null; then
    notify-send -a "Screenshot" -t 3500 -i "$out_file" "Screenshot saved" "$(basename "$out_file")" || true
fi
