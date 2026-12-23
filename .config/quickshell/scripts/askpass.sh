#!/usr/bin/env bash
set -euo pipefail

PROMPT="${1:-Password:}"

RUNTIME="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
[[ -d "$RUNTIME" ]] || RUNTIME="/tmp"
export XDG_RUNTIME_DIR="$RUNTIME"

# If the user cancelled or already typed their password in the sudofp pill, abort immediately.
if [[ -f "$RUNTIME/qs-askpass-abort" ]]; then
    exit 1
fi

TMP_DIR="$(mktemp -d "$RUNTIME/qs-askpass.XXXXXX")"
chmod 700 "$TMP_DIR"
FIFO="$TMP_DIR/fifo"
mkfifo -m 600 "$FIFO"

TS_FILE="$RUNTIME/qs-askpass-retry"
RETRY="0"
NOW="$(date +%s)"
if [[ "$PROMPT" == *try\ again* || "$PROMPT" == *incorrect* || "$PROMPT" == *denied* ]]; then
    RETRY="1"
elif [[ "$PROMPT" == *sudo* && -f "$TS_FILE" ]]; then
    PREV="$(cat "$TS_FILE" 2>/dev/null || echo 0)"
    if (( NOW - PREV <= 5 )); then
        RETRY="1"
    fi
fi
[[ "$PROMPT" == *sudo* ]] && printf '%s\n' "$NOW" > "$TS_FILE"

REPLIED=0
cleanup() {
    if (( ! REPLIED )); then
        rm -f "$TS_FILE"
        quickshell ipc --any-display call askpass cancel "$FIFO" >/dev/null 2>&1 || true
    fi
    rm -rf "$TMP_DIR"
}
trap cleanup EXIT INT TERM

if ! quickshell ipc --any-display call askpass prompt "$PROMPT" "$FIFO" "$RETRY" >/dev/null 2>&1; then
    rm -f "$TS_FILE"
    if [[ -r /dev/tty && -w /dev/tty ]]; then
        read -rs -p "$PROMPT " PW </dev/tty
        printf '\n' >/dev/tty
        printf '%s\n' "$PW"
        REPLIED=1
        exit 0
    fi
    exit 1
fi

IFS= read -r LINE < "$FIFO" || exit 1
if [[ "$LINE" == OK:* ]]; then
    REPLIED=1
    printf '%s\n' "${LINE#OK:}"
    exit 0
fi

rm -f "$TS_FILE"
exit 1
