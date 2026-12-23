#!/usr/bin/env bash
set -euo pipefail

RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp}"
PID_FILE="$RUNTIME_DIR/qs-gsr.pid"
PATH_FILE="$RUNTIME_DIR/qs-gsr.path"
LOG_FILE="$RUNTIME_DIR/qs-gsr.log"
WIN_TARGET_FILE="$RUNTIME_DIR/qs-gsr-window-target"
OUT_DIR="$HOME/Videos/Recordings"

notify_err() {
    local msg="${1:-Unknown error}"
    if command -v notify-send &>/dev/null; then
        notify-send -a "Screen Record" -t 5000 "Recording failed" "$msg" || true
    fi
}

is_running() {
    [[ -f "$PID_FILE" ]] && kill -0 "$(cat "$PID_FILE" 2>/dev/null)" 2>/dev/null
}

detect_monitor() {
    if command -v hyprctl &>/dev/null && command -v python3 &>/dev/null; then
        local mon
        mon="$(hyprctl monitors -j 2>/dev/null | python3 -c '
import json, sys
try:
    mons = json.load(sys.stdin)
    focused = [m["name"] for m in mons if m.get("focused")]
    print(focused[0] if focused else (mons[0]["name"] if mons else ""))
except Exception:
    print("")
' 2>/dev/null || true)"
        if [[ -n "$mon" ]]; then
            printf '%s\n' "$mon"
            return
        fi
    fi
    if command -v gpu-screen-recorder &>/dev/null; then
        local first
        first="$(gpu-screen-recorder --list-monitors 2>/dev/null | head -n1 | cut -d'|' -f1 || true)"
        if [[ -n "$first" ]]; then
            printf '%s\n' "$first"
            return
        fi
    fi
    printf 'screen\n'
}

normalize_geom() {
    local raw="$1"
    python3 -c '
import re, sys
m = re.match(r"^(\d+)x(\d+)\+(-?\d+)\+(-?\d+)$", sys.argv[1].strip())
if not m:
    sys.exit(1)
w, h, x, y = (int(v) for v in m.groups())
w = max(2, (w // 2) * 2)
h = max(2, (h // 2) * 2)
print(f"{w}x{h}+{x}+{y}")
' "$raw"
}

resolve_window_geom() {
    local addr="$1"
    local info
    info="$(hyprctl clients -j 2>/dev/null | python3 -c '
import json, sys
target = sys.argv[1].strip().lower()
try:
    clients = json.load(sys.stdin)
except Exception:
    sys.exit(1)
for c in clients:
    if str(c.get("address", "")).lower() == target:
        ws = c.get("workspace") or {}
        ws_id = ws.get("id", 0)
        waddr = c.get("address", "")
        print(f"{ws_id}\t{waddr}")
        sys.exit(0)
sys.exit(1)
' "$addr" 2>/dev/null || true)"
    if [[ -z "$info" ]]; then
        notify_err "Selected window is no longer open"
        return 1
    fi
    local ws_id win_addr
    IFS=$'\t' read -r ws_id win_addr <<< "$info"

    local cur_ws
    cur_ws="$(hyprctl activeworkspace -j 2>/dev/null | python3 -c '
import json, sys
try:
    print(json.load(sys.stdin).get("id", 0))
except Exception:
    print(0)
' 2>/dev/null || echo 0)"
    if [[ "$ws_id" -gt 0 && "$ws_id" != "$cur_ws" ]]; then
        hyprctl dispatch workspace "$ws_id" >/dev/null 2>&1 || true
        hyprctl dispatch focuswindow "address:$win_addr" >/dev/null 2>&1 || true
        sleep 0.45
    else
        hyprctl dispatch focuswindow "address:$win_addr" >/dev/null 2>&1 || true
        sleep 0.12
    fi

    python3 -c '
import json, subprocess, sys
target = sys.argv[1].strip().lower()
clients = json.loads(subprocess.check_output(["hyprctl", "clients", "-j"], text=True))
mons = json.loads(subprocess.check_output(["hyprctl", "monitors", "-j"], text=True))
win = next((c for c in clients if str(c.get("address", "")).lower() == target), None)
if not win:
    sys.exit(1)
wx, wy = int(win["at"][0]), int(win["at"][1])
ww, wh = int(win["size"][0]), int(win["size"][1])
mon = next((m for m in mons if m.get("id") == win.get("monitor")), None)
if not mon:
    mon = next((m for m in mons if m.get("focused")), mons[0] if mons else None)
if mon:
    scale = float(mon.get("scale") or 1.0)
    mx, my = int(mon["x"]), int(mon["y"])
    mw, mh = int(round(mon["width"] / scale)), int(round(mon["height"] / scale))
    x1 = max(mx, wx)
    y1 = max(my, wy)
    x2 = min(mx + mw, wx + ww)
    y2 = min(my + mh, wy + wh)
    wx, wy, ww, wh = x1, y1, x2 - x1, y2 - y1
ww = max(2, (ww // 2) * 2)
wh = max(2, (wh // 2) * 2)
print(f"{ww}x{wh}+{wx}+{wy}")
' "$win_addr"
}

case "${1:-}" in
    start)
        desktop="${2:-1}"
        mic="${3:-0}"
        rec_mode="${4:-full}"
        win_addr="${5:-}"

        if ! command -v gpu-screen-recorder &>/dev/null; then
            notify_err "gpu-screen-recorder is not installed"
            exit 1
        fi

        if is_running; then
            exit 0
        fi
        rm -f "$PID_FILE"

        capture_target=""
        case "$rec_mode" in
            full)
                capture_target="$(detect_monitor)"
                ;;
            region)
                if ! command -v slurp &>/dev/null; then
                    notify_err "slurp is required for area recording"
                    exit 1
                fi
                err_file="$(mktemp)"
                raw_geom="$(slurp -b 00000066 -c 98ccf9ff -w 2 -d -f '%wx%h+%x+%y' </dev/null 2>"$err_file")" || {
                    if [[ -s "$err_file" ]]; then
                        notify_err "$(tail -n 1 "$err_file")"
                        rm -f "$err_file"
                        exit 1
                    fi
                    rm -f "$err_file"
                    exit 0
                }
                rm -f "$err_file"
                [[ -z "$raw_geom" ]] && exit 0
                capture_target="$(normalize_geom "$raw_geom")" || {
                    notify_err "Invalid area selection"
                    exit 1
                }
                ;;
            window)
                if [[ -z "$win_addr" ]]; then
                    notify_err "No window selected"
                    exit 1
                fi
                # Prefer true isolated per-window capture via xdg-desktop-portal-hyprland
                # (records ONLY that window even if moved, covered, or on another workspace).
                if busctl --user introspect org.freedesktop.portal.Desktop /org/freedesktop/portal/desktop org.freedesktop.portal.ScreenCast >/dev/null 2>&1; then
                    win_json="$(hyprctl clients -j 2>/dev/null | python3 -c '
import json, sys
target = sys.argv[1].strip().lower()
for c in json.load(sys.stdin):
    if str(c.get("address", "")).lower() == target:
        print(json.dumps({
            "address": c.get("address", ""),
            "class": c.get("class") or c.get("initialClass") or "",
            "title": c.get("title") or ""
        }))
        sys.exit(0)
sys.exit(1)
' "$win_addr" 2>/dev/null || true)"
                    if [[ -z "$win_json" ]]; then
                        notify_err "Selected window is no longer open"
                        exit 1
                    fi
                    printf '%s\n' "$win_json" > "$WIN_TARGET_FILE"
                    capture_target="portal"
                else
                    capture_target="$(resolve_window_geom "$win_addr")" || {
                        notify_err "Could not resolve selected window geometry"
                        exit 1
                    }
                fi
                ;;
            *)
                notify_err "Unknown recording mode: $rec_mode"
                exit 1
                ;;
        esac

        mkdir -p "$OUT_DIR"
        stamp="$(date +%Y-%m-%d_%H-%M-%S)"
        out_file="$OUT_DIR/recording_${stamp}.mp4"
        printf '%s\n' "$out_file" > "$PATH_FILE"
        : > "$LOG_FILE"

        args=(
            -w "$capture_target"
            -f 60
            -k hevc
            -pixfmt yuv444
            -cr full
            -fm cfr
            -bm qp
            -q ultra
            -tune quality
            -o "$out_file"
        )
        if [[ "$desktop" == "1" && "$mic" == "1" ]]; then
            args+=(-a "default_output|default_input")
        elif [[ "$desktop" == "1" ]]; then
            args+=(-a "default_output")
        elif [[ "$mic" == "1" ]]; then
            args+=(-a "default_input")
        fi

        printf '%s\n' "$$" > "$PID_FILE"
        exec gpu-screen-recorder "${args[@]}" >"$LOG_FILE" 2>&1
        ;;
    stop)
        pid=""
        if is_running; then
            pid="$(cat "$PID_FILE")"
            kill -INT "$pid" 2>/dev/null || true
            for _ in $(seq 1 40); do
                kill -0 "$pid" 2>/dev/null || break
                sleep 0.05
            done
            if kill -0 "$pid" 2>/dev/null; then
                kill -TERM "$pid" 2>/dev/null || true
            fi
        else
            pkill -SIGINT -x gpu-screen-recorder 2>/dev/null || true
            sleep 0.2
        fi
        rm -f "$PID_FILE"

        saved_path=""
        [[ -f "$PATH_FILE" ]] && saved_path="$(cat "$PATH_FILE" 2>/dev/null || true)"
        if [[ -n "$saved_path" && -s "$saved_path" ]]; then
            rm -f "$RUNTIME_DIR"/qs-gsr-thumb-*.png
            thumb_file="$RUNTIME_DIR/qs-gsr-thumb-$(date +%s%N).png"
            if command -v ffmpeg &>/dev/null; then
                ffmpeg -y -ss 0.1 -i "$saved_path" -frames:v 1 -vf "scale=160:-1" "$thumb_file" >/dev/null 2>&1 \
                    || ffmpeg -y -i "$saved_path" -frames:v 1 -vf "scale=160:-1" "$thumb_file" >/dev/null 2>&1 \
                    || rm -f "$thumb_file"
            fi
            if command -v notify-send &>/dev/null; then
                if [[ -s "$thumb_file" ]]; then
                    notify-send -a "Screen Record" -t 4000 \
                        -i "$thumb_file" \
                        -h "string:image-path:file://$thumb_file" \
                        -h "string:qs-media-viewer:mpv" \
                        -h "string:qs-media-path:$saved_path" \
                        "Recording saved" "$(basename "$saved_path")" || true
                else
                    notify-send -a "Screen Record" -t 4000 \
                        -h "string:qs-media-viewer:mpv" \
                        -h "string:qs-media-path:$saved_path" \
                        "Recording saved" "$(basename "$saved_path")" || true
                fi
            fi
        else
            err_line="$(tail -n 1 "$LOG_FILE" 2>/dev/null || true)"
            notify_err "${err_line:-No output file was created}"
            exit 1
        fi
        ;;
    status)
        if is_running; then
            echo "running"
        else
            echo "stopped"
        fi
        ;;
    *)
        echo "Usage: $0 {start <desktop:0|1> <mic:0|1> [full|region|window] [window_addr]|stop|status}" >&2
        exit 1
        ;;
esac
