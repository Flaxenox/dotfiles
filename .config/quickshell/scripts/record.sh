#!/usr/bin/env bash
set -euo pipefail

RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp}"
PID_FILE="$RUNTIME_DIR/qs-gsr.pid"
PATH_FILE="$RUNTIME_DIR/qs-gsr.path"
OUT_DIR="$HOME/Videos/Recordings"

is_running() {
    [[ -f "$PID_FILE" ]] && kill -0 "$(cat "$PID_FILE" 2>/dev/null)" 2>/dev/null
}

case "${1:-}" in
    start)
        desktop="${2:-1}"
        mic="${3:-0}"

        if is_running; then
            exit 0
        fi

        mkdir -p "$OUT_DIR"
        stamp="$(date +%Y-%m-%d_%H-%M-%S)"
        out_file="$OUT_DIR/recording_${stamp}.mp4"
        printf '%s\n' "$out_file" > "$PATH_FILE"

        args=(-w screen -s 1920x1080 -f 60 -o "$out_file")
        if [[ "$desktop" == "1" && "$mic" == "1" ]]; then
            args+=(-a "default_output|default_input")
        elif [[ "$desktop" == "1" ]]; then
            args+=(-a "default_output")
        elif [[ "$mic" == "1" ]]; then
            args+=(-a "default_input")
        fi

        printf '%s\n' "$$" > "$PID_FILE"
        trap 'rm -f "$PID_FILE"' EXIT
        exec gpu-screen-recorder "${args[@]}" >/dev/null 2>&1
        ;;
    stop)
        if is_running; then
            pid="$(cat "$PID_FILE")"
            kill -INT "$pid" 2>/dev/null || true
            for _ in $(seq 1 40); do
                kill -0 "$pid" 2>/dev/null || break
                sleep 0.05
            done
        else
            pkill -SIGINT -x gpu-screen-recorder 2>/dev/null || true
        fi
        rm -f "$PID_FILE"
        if command -v notify-send &>/dev/null && [[ -f "$PATH_FILE" ]]; then
            saved_path="$(cat "$PATH_FILE")"
            notify-send -a "Screen Record" -t 4000 -i video-x-generic "Recording saved" "$(basename "$saved_path")" || true
        fi
        ;;
    *)
        echo "Usage: $0 {start <desktop:0|1> <mic:0|1>|stop}" >&2
        exit 1
        ;;
esac
