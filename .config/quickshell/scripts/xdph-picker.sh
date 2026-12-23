#!/usr/bin/env bash
set -euo pipefail

RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp}"
TARGET_FILE="$RUNTIME_DIR/qs-gsr-window-target"
LOG_FILE="$RUNTIME_DIR/qs-xdph-picker.log"

if [[ -f "$TARGET_FILE" ]]; then
    # Only honor recent requests from record.sh (avoid hijacking later share prompts).
    now="$(date +%s)"
    mtime="$(stat -c %Y "$TARGET_FILE" 2>/dev/null || echo 0)"
    age=$((now - mtime))
    if (( age <= 20 )); then
        target_json="$(cat "$TARGET_FILE")"
        rm -f "$TARGET_FILE"
        matched="$(python3 -c '
import json, os, sys

target = json.loads(sys.argv[1])
t_addr = str(target.get("address", "")).strip().lower()
t_addr_bare = t_addr.removeprefix("0x").lstrip("0")
t_cls = str(target.get("class", "")).strip().lower()
t_title = str(target.get("title", "")).strip().lower()

raw = os.environ.get("XDPH_WINDOW_SHARING_LIST", "")
entries = []
for chunk in raw.split("[HA>]"):
    if "[HC>]" not in chunk or "[HT>]" not in chunk:
        continue
    win_id, rest = chunk.split("[HC>]", 1)
    win_cls, rest2 = rest.split("[HT>]", 1)
    if "[HE>]" in rest2:
        win_title, win_addr = rest2.split("[HE>]", 1)
    else:
        win_title, win_addr = rest2, ""
    win_id = win_id.strip()
    if not win_id:
        continue
    entries.append((win_id, win_cls.strip(), win_title.strip(), win_addr.strip()))

with open(sys.argv[2], "w") as lf:
    lf.write(f"target={target!r}\nentries={entries!r}\n")

t_addr_dec = ""
try:
    if t_addr:
        t_addr_dec = str(int(t_addr, 16))
except ValueError:
    pass

# 1. Exact Hyprland address match (from [HE>] field) — unique even for duplicate titles
for wid, wcls, wtitle, waddr in entries:
    if t_addr_dec and waddr == t_addr_dec:
        print(wid)
        sys.exit(0)
    if t_addr and waddr.lower() == t_addr:
        print(wid)
        sys.exit(0)

# 2. Match exact class + title
for wid, wcls, wtitle, _ in entries:
    if wcls.lower() == t_cls and wtitle.lower() == t_title:
        print(wid)
        sys.exit(0)

# 3. Match class + title substring
for wid, wcls, wtitle, _ in entries:
    if t_cls and wcls.lower() == t_cls and t_title and (t_title in wtitle.lower() or wtitle.lower() in t_title):
        print(wid)
        sys.exit(0)

# 4. Match exact title
for wid, wcls, wtitle, _ in entries:
    if t_title and wtitle.lower() == t_title:
        print(wid)
        sys.exit(0)

# 5. Match class only if unique
cls_hits = [wid for wid, wcls, _, _ in entries if t_cls and wcls.lower() == t_cls]
if len(cls_hits) == 1:
    print(cls_hits[0])
    sys.exit(0)

sys.exit(1)
' "$target_json" "$LOG_FILE" 2>>"$LOG_FILE" || true)"

        if [[ -n "$matched" ]]; then
            printf '[SELECTION]/window:%s\n' "$matched"
            exit 0
        fi
    else
        rm -f "$TARGET_FILE"
    fi
fi

exec /usr/bin/hyprland-share-picker "$@"
