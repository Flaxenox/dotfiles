#!/usr/bin/env bash
set -euo pipefail

private=0
if [[ "${1:-}" == "--private" || "${1:-}" == "--incognito" ]]; then
    private=1
fi

desktop="$(xdg-settings get default-web-browser 2>/dev/null || true)"
if [[ -z "$desktop" ]]; then
    desktop="$(xdg-mime query default x-scheme-handler/https 2>/dev/null || true)"
fi
if [[ -z "$desktop" ]]; then
    desktop="$(xdg-mime query default x-scheme-handler/http 2>/dev/null || true)"
fi
if [[ -z "$desktop" ]]; then
    echo "No default web browser configured." >&2
    exit 1
fi

desktop_file=""
data_home="${XDG_DATA_HOME:-$HOME/.local/share}"
data_dirs="${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
IFS=':' read -r -a search_dirs <<< "$data_home:$data_dirs"
for dir in "${search_dirs[@]}"; do
    [[ -n "$dir" ]] || continue
    candidate="$dir/applications/$desktop"
    if [[ -f "$candidate" ]]; then
        desktop_file="$candidate"
        break
    fi
done

if [[ -z "$desktop_file" ]]; then
    echo "Desktop entry not found: $desktop" >&2
    exit 1
fi

if (( ! private )); then
    if command -v gio >/dev/null 2>&1; then
        exec gio launch "$desktop_file"
    elif command -v gtk-launch >/dev/null 2>&1; then
        exec gtk-launch "$desktop"
    fi
fi

# Extract Exec line (private Desktop Action when requested, else main [Desktop Entry])
cmd="$(python3 - "$desktop_file" "$private" <<'PY'
import re, shlex, sys

path = sys.argv[1]
want_private = sys.argv[2] == "1"

sections = {}
current = None
with open(path, "r", encoding="utf-8", errors="replace") as f:
    for raw in f:
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        if line.startswith("[") and line.endswith("]"):
            current = line[1:-1]
            sections.setdefault(current, {})
            continue
        if current and "=" in line:
            k, v = line.split("=", 1)
            sections[current].setdefault(k.strip(), v.strip())

def strip_field_codes(exec_str):
    parts = [p for p in shlex.split(exec_str) if not re.fullmatch(r"%[fFuUdDnNickvm]", p)]
    return parts

main_exec = sections.get("Desktop Entry", {}).get("Exec", "")
chosen = []

if want_private:
    for name, kv in sections.items():
        if not name.startswith("Desktop Action "):
            continue
        label = (name + " " + kv.get("Name", "")).lower()
        if ("incognito" in label or "private" in label) and "Exec" in kv:
            chosen = strip_field_codes(kv["Exec"])
            break
    if not chosen and main_exec:
        chosen = strip_field_codes(main_exec)
        exe = (chosen[0] if chosen else "").lower()
        if any(b in exe for b in ("firefox", "librewolf", "floorp", "waterfox", "zen")):
            chosen.append("--private-window")
        elif any(b in exe for b in ("brave", "chrom", "helium", "vivaldi", "opera", "edge", "arc")):
            chosen.append("--incognito")
elif main_exec:
    chosen = strip_field_codes(main_exec)

if not chosen:
    sys.exit(1)

print(" ".join(shlex.quote(a) for a in chosen))
PY
)"

exec bash -c "exec $cmd"
