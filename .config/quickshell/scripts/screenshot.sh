#!/usr/bin/env bash
set -euo pipefail

OUT_DIR="$HOME/Pictures/Screenshots"
mode="${1:-region}"

notify_err() {
    local msg="${1:-Unknown error}"
    if command -v notify-send &>/dev/null; then
        notify-send -a "Screenshot" -t 4000 "Screenshot failed" "$msg" || true
    fi
}

mkdir -p "$OUT_DIR"
stamp="$(date +%Y-%m-%d_%H-%M-%S_%3N)"
out_file="$OUT_DIR/screenshot_${stamp}.png"
err_file="$(mktemp)"
trap 'rm -f "$err_file"' EXIT

case "$mode" in
    region)
        if ! command -v slurp &>/dev/null || ! command -v grim &>/dev/null; then
            notify_err "grim and slurp are required"
            exit 1
        fi
        geom="$(slurp -b 00000066 -c 98ccf9ff -w 2 -d </dev/null 2>"$err_file")" || {
            # Exiting via Esc produces no stderr message.
            if [[ -s "$err_file" ]]; then
                notify_err "$(tail -n 1 "$err_file")"
                exit 1
            fi
            exit 0
        }
        [[ -z "$geom" ]] && exit 0
        if ! grim -g "$geom" "$out_file" 2>"$err_file"; then
            notify_err "$(tail -n 1 "$err_file")"
            exit 1
        fi
        ;;
    full)
        if ! command -v grim &>/dev/null; then
            notify_err "grim is required"
            exit 1
        fi
        if ! grim "$out_file" 2>"$err_file"; then
            notify_err "$(tail -n 1 "$err_file")"
            exit 1
        fi
        ;;
    *)
        echo "Usage: $0 {region|full}" >&2
        exit 1
        ;;
esac

if [[ ! -s "$out_file" ]]; then
    rm -f "$out_file"
    notify_err "No image was captured"
    exit 1
fi

copied=0
if command -v wl-copy &>/dev/null; then
    if wl-copy --type image/png < "$out_file" 2>/dev/null; then
        copied=1
    fi
fi

if command -v notify-send &>/dev/null; then
    body="$(basename "$out_file")"
    [[ "$copied" == "1" ]] && body="$body · copied to clipboard"
    notify-send -a "Screenshot" -t 3500 -i "$out_file" \
        -h "string:qs-media-viewer:imv" \
        -h "string:qs-media-path:$out_file" \
        "Screenshot saved" "$body" || true
fi
