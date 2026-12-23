#!/usr/bin/env python3
"""Helper for Quickshell ClipboardView: list, copy, delete, clear."""
import json
import os
import subprocess
import sys
import tempfile

RUNTIME_DIR = os.environ.get("XDG_RUNTIME_DIR") or f"/tmp/qs-clipboard-{os.getuid()}"
STORE_DIR = os.path.join(RUNTIME_DIR, "qs-clipboard")
ITEMS_DIR = os.path.join(STORE_DIR, "items")
THUMBS_DIR = os.path.join(STORE_DIR, "thumbs")
INDEX_FILE = os.path.join(STORE_DIR, "index.json")


def load_index():
    try:
        with open(INDEX_FILE, "r", encoding="utf-8") as f:
            data = json.load(f)
            return data if isinstance(data, list) else []
    except Exception:
        return []


def save_index(items):
    os.makedirs(STORE_DIR, mode=0o700, exist_ok=True)
    fd, tmp_path = tempfile.mkstemp(prefix=".index-", suffix=".tmp", dir=STORE_DIR)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(items, f, ensure_ascii=False)
        os.chmod(tmp_path, 0o600)
        os.replace(tmp_path, INDEX_FILE)
    except Exception:
        try:
            os.unlink(tmp_path)
        except OSError:
            pass
        raise


def cleanup_entry(entry):
    for key in ("file", "thumb"):
        p = entry.get(key) or ""
        if p and p.startswith(STORE_DIR) and os.path.isfile(p):
            try:
                os.unlink(p)
            except OSError:
                pass


def main():
    if len(sys.argv) < 2:
        sys.exit(1)
    cmd = sys.argv[1]

    if cmd == "list":
        items = load_index()
        # Filter out entries whose backing file vanished (e.g. deleted temp file)
        live = [it for it in items if not it.get("file") or os.path.exists(it["file"])]
        print(json.dumps(live, ensure_ascii=False))
        return

    if cmd == "copy" and len(sys.argv) >= 3:
        target_id = sys.argv[2]
        items = load_index()
        entry = next((it for it in items if it.get("id") == target_id), None)
        if not entry:
            sys.exit(1)
        fp = entry.get("file") or ""
        mime = entry.get("mime") or "text/plain;charset=utf-8"
        if not fp or not os.path.isfile(fp):
            sys.exit(1)
        with open(fp, "rb") as f:
            # Start wl-copy detached so it keeps serving the Wayland paste after this script exits.
            subprocess.Popen(
                ["wl-copy", "--type", mime],
                stdin=f,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
        return

    if cmd == "delete" and len(sys.argv) >= 3:
        target_id = sys.argv[2]
        items = load_index()
        kept = []
        for it in items:
            if it.get("id") == target_id:
                cleanup_entry(it)
            else:
                kept.append(it)
        save_index(kept)
        return

    if cmd == "clear":
        items = load_index()
        for it in items:
            cleanup_entry(it)
        save_index([])
        for d in (ITEMS_DIR, THUMBS_DIR):
            if os.path.isdir(d):
                for name in os.listdir(d):
                    p = os.path.join(d, name)
                    if os.path.isfile(p):
                        try:
                            os.unlink(p)
                        except OSError:
                            pass
        return

    sys.exit(1)


if __name__ == "__main__":
    main()
