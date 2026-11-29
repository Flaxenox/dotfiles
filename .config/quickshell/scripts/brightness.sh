#!/usr/bin/env bash
set -euo pipefail

ARG="${1:-}"
DEV_DIR=""
for d in /sys/class/backlight/*; do
    if [[ -r "$d/brightness" && -r "$d/max_brightness" ]]; then
        DEV_DIR="$d"
        break
    fi
done

if [[ -z "$DEV_DIR" ]]; then
    exit 1
fi

DEV_NAME="$(basename "$DEV_DIR")"
CUR="$(cat "$DEV_DIR/brightness")"
MAX="$(cat "$DEV_DIR/max_brightness")"

PCT="$(awk -v c="$CUR" -v m="$MAX" 'BEGIN {
    if (m <= 0) { print 5; exit }
    p = ((c / m) ^ 0.25) * 100.0
    printf "%d", int((p + 2.5) / 5) * 5
}')"

case "$ARG" in
    +*%)
        STEP="${ARG#+}"
        STEP="${STEP%\%}"
        NEXT=$(( PCT + STEP ))
        ;;
    -*%)
        STEP="${ARG#-}"
        STEP="${STEP%\%}"
        NEXT=$(( PCT - STEP ))
        ;;
    *%)
        NEXT="${ARG%\%}"
        ;;
    "")
        if (( PCT < 5 )); then PCT=5; fi
        quickshell ipc call osd brightness "$PCT" >/dev/null 2>&1 || true
        exit 0
        ;;
    *)
        NEXT="$ARG"
        ;;
esac

NEXT=$(( ((NEXT + 2) / 5) * 5 ))
if (( NEXT < 5 )); then NEXT=5; fi
if (( NEXT > 100 )); then NEXT=100; fi

quickshell ipc call osd brightness "$NEXT" >/dev/null 2>&1 &

if command -v brightnessctl >/dev/null 2>&1; then
    brightnessctl -d "$DEV_NAME" -e4 -n2 set "${NEXT}%" >/dev/null
else
    RAW="$(awk -v p="$NEXT" -v m="$MAX" 'BEGIN {
        r = int(((p / 100.0) ^ 4) * m + 0.5)
        if (r < 2) r = 2
        if (r > m) r = m
        printf "%d", r
    }')"
    busctl call org.freedesktop.login1 /org/freedesktop/login1/session/auto \
        org.freedesktop.login1.Session SetBrightness ssu backlight "$DEV_NAME" "$RAW" >/dev/null
fi
