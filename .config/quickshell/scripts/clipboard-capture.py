#!/usr/bin/env python3
"""Capture current Wayland clipboard entry into RAM-backed $XDG_RUNTIME_DIR tmpfs.
Everything is cleared automatically on reboot/logout.
"""
import hashlib
import json
import mimetypes
import os
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.parse

MAX_ITEMS = 120
MAX_BYTES = 150 * 1024 * 1024  # 150 MiB safety cap per copied binary in tmpfs

RUNTIME_DIR = os.environ.get("XDG_RUNTIME_DIR") or f"/tmp/qs-clipboard-{os.getuid()}"
STORE_DIR = os.path.join(RUNTIME_DIR, "qs-clipboard")
ITEMS_DIR = os.path.join(STORE_DIR, "items")
THUMBS_DIR = os.path.join(STORE_DIR, "thumbs")
INDEX_FILE = os.path.join(STORE_DIR, "index.json")

IMAGE_MIMES = [
    "image/gif",
    "image/webp",
    "image/png",
    "image/jpeg",
    "image/jpg",
    "image/bmp",
    "image/tiff",
    "image/svg+xml",
]
VIDEO_MIMES = [
    "video/mp4",
    "video/webm",
    "video/x-matroska",
    "video/quicktime",
    "video/x-msvideo",
    "video/ogg",
]
TEXT_MIMES = [
    "text/plain;charset=utf-8",
    "text/plain",
    "UTF8_STRING",
    "STRING",
    "TEXT",
]
IMAGE_EXTS = {".png", ".jpg", ".jpeg", ".webp", ".bmp", ".tiff", ".tif", ".svg", ".avif"}
GIF_EXTS = {".gif"}
VIDEO_EXTS = {".mp4", ".webm", ".mkv", ".mov", ".avi", ".m4v", ".ogv"}


def ensure_dirs():
    os.makedirs(ITEMS_DIR, mode=0o700, exist_ok=True)
    os.makedirs(THUMBS_DIR, mode=0o700, exist_ok=True)
    try:
        os.chmod(STORE_DIR, 0o700)
    except OSError:
        pass


def load_index():
    try:
        with open(INDEX_FILE, "r", encoding="utf-8") as f:
            data = json.load(f)
            return data if isinstance(data, list) else []
    except Exception:
        return []


def save_index(items):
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


def list_types():
    try:
        out = subprocess.check_output(
            ["wl-paste", "--list-types"], stderr=subprocess.DEVNULL, timeout=2
        )
        return [line.strip() for line in out.decode("utf-8", errors="ignore").splitlines() if line.strip()]
    except Exception:
        return []


def read_type(mime):
    try:
        res = subprocess.run(
            ["wl-paste", "--no-newline", "--type", mime],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            timeout=5,
        )
        if res.returncode != 0:
            return None
        return res.stdout
    except Exception:
        return None


def ext_for_mime(mime):
    m = mime.split(";", 1)[0].strip().lower()
    mapping = {
        "image/png": ".png",
        "image/jpeg": ".jpg",
        "image/jpg": ".jpg",
        "image/gif": ".gif",
        "image/webp": ".webp",
        "image/bmp": ".bmp",
        "image/tiff": ".tiff",
        "image/svg+xml": ".svg",
        "video/mp4": ".mp4",
        "video/webm": ".webm",
        "video/x-matroska": ".mkv",
        "video/quicktime": ".mov",
        "video/x-msvideo": ".avi",
        "video/ogg": ".ogv",
    }
    return mapping.get(m) or (mimetypes.guess_extension(m) or ".bin")


def make_video_thumb(video_path, item_id):
    if not shutil.which("ffmpeg") or not video_path or not os.path.exists(video_path):
        return ""
    thumb_path = os.path.join(THUMBS_DIR, f"{item_id}.png")
    for seek in ("0.1", "0"):
        try:
            subprocess.run(
                [
                    "ffmpeg", "-y", "-ss", seek, "-i", video_path,
                    "-frames:v", "1", "-vf", "scale=240:-2", thumb_path,
                ],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=8,
            )
            if os.path.isfile(thumb_path) and os.path.getsize(thumb_path) > 0:
                return thumb_path
        except Exception:
            pass
    try:
        if os.path.exists(thumb_path):
            os.unlink(thumb_path)
    except OSError:
        pass
    return ""


def parse_file_uris(raw_bytes):
    paths = []
    for line in raw_bytes.decode("utf-8", errors="ignore").splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        if line.startswith("file://"):
            p = urllib.parse.unquote(urllib.parse.urlparse(line).path)
            if p:
                paths.append(p)
        elif line.startswith("/"):
            paths.append(line)
    return paths


def cleanup_removed(entry):
    for key in ("file", "thumb"):
        p = entry.get(key) or ""
        if p and p.startswith(STORE_DIR) and os.path.isfile(p):
            try:
                os.unlink(p)
            except OSError:
                pass


def main():
    ensure_dirs()
    types = list_types()
    if not types:
        return

    lower_map = {t.lower(): t for t in types}
    # Respect password-manager hint so copied passwords are never stored.
    if "x-kde-passwordmanagerhint" in lower_map:
        return

    kind = ""
    chosen_mime = ""
    data = None

    # 1. Explicit GIF / Image / Video clipboard MIME types
    for m in IMAGE_MIMES:
        if m in lower_map:
            chosen_mime = lower_map[m]
            kind = "gif" if m == "image/gif" else "image"
            break
    if not chosen_mime:
        for m in VIDEO_MIMES:
            if m in lower_map:
                chosen_mime = lower_map[m]
                kind = "video"
                break
        if not chosen_mime:
            for t in types:
                if t.lower().startswith("video/"):
                    chosen_mime = t
                    kind = "video"
                    break

    # 2. Copied files (from file managers like Dolphin/Nautilus)
    file_paths = []
    if not chosen_mime and "text/uri-list" in lower_map:
        chosen_mime = lower_map["text/uri-list"]
        kind = "files"

    # 3. Plain text fallback
    if not chosen_mime:
        for m in TEXT_MIMES:
            if m.lower() in lower_map:
                chosen_mime = lower_map[m.lower()]
                kind = "text"
                break

    if not chosen_mime:
        return

    data = read_type(chosen_mime)
    if not data or len(data) > MAX_BYTES:
        return

    if kind == "text":
        text_val = data.decode("utf-8", errors="replace")
        if not text_val.strip():
            return
    else:
        text_val = ""

    if kind == "files":
        file_paths = parse_file_uris(data)
        if not file_paths:
            return
        text_val = "\n".join(file_paths)

    digest = hashlib.sha256(f"{kind}:{chosen_mime}:".encode("utf-8") + data).hexdigest()
    items = load_index()

    # Deduplicate: move matching item to top and refresh timestamp.
    for i, existing in enumerate(items):
        if existing.get("hash") == digest:
            existing["ts"] = int(time.time() * 1000)
            items.pop(i)
            items.insert(0, existing)
            save_index(items)
            print("UPDATED", flush=True)
            return

    item_id = f"{int(time.time() * 1000)}_{digest[:8]}"
    payload_path = ""
    thumb_path = ""
    preview = ""

    if kind in ("image", "gif", "video"):
        ext = ext_for_mime(chosen_mime)
        payload_path = os.path.join(ITEMS_DIR, f"{item_id}{ext}")
        with open(payload_path, "wb") as f:
            f.write(data)
        os.chmod(payload_path, 0o600)
        if kind == "video":
            thumb_path = make_video_thumb(payload_path, item_id)
            preview = f"Video · {chosen_mime.split('/', 1)[-1].upper()}"
        elif kind == "gif":
            thumb_path = payload_path
            preview = "GIF"
        else:
            thumb_path = payload_path
            preview = f"Image · {chosen_mime.split('/', 1)[-1].split(';')[0].upper()}"
    elif kind == "files":
        payload_path = os.path.join(ITEMS_DIR, f"{item_id}.uri")
        with open(payload_path, "wb") as f:
            f.write(data)
        os.chmod(payload_path, 0o600)
        if len(file_paths) == 1:
            fp = file_paths[0]
            base = os.path.basename(fp)
            ext = os.path.splitext(fp)[1].lower()
            preview = base
            if os.path.isfile(fp):
                if ext in GIF_EXTS:
                    kind = "gif"
                    thumb_path = fp
                elif ext in IMAGE_EXTS:
                    kind = "image"
                    thumb_path = fp
                elif ext in VIDEO_EXTS:
                    kind = "video"
                    thumb_path = make_video_thumb(fp, item_id)
        else:
            preview = f"{len(file_paths)} files · {os.path.basename(file_paths[0])}"
    else:
        payload_path = os.path.join(ITEMS_DIR, f"{item_id}.txt")
        with open(payload_path, "wb") as f:
            f.write(data)
        os.chmod(payload_path, 0o600)
        preview = " ".join(text_val.split())[:140]

    entry = {
        "id": item_id,
        "kind": kind,
        "mime": chosen_mime,
        "file": payload_path,
        "thumb": thumb_path,
        "preview": preview,
        "text": text_val[:4000] if text_val else "",
        "hash": digest,
        "size": len(data),
        "ts": int(time.time() * 1000),
    }

    items.insert(0, entry)
    while len(items) > MAX_ITEMS:
        old = items.pop()
        cleanup_removed(old)

    save_index(items)
    print("UPDATED", flush=True)


if __name__ == "__main__":
    main()
