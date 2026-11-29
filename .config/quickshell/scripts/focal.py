#!/usr/bin/env python3
"""Return a normalized (x,y) focal point for awww --transition-pos (y=0 bottom)."""
import json
import os
import subprocess
import sys

CACHE_FILE = os.path.expanduser("~/.cache/quickshell_focal.json")


def detect_focal(path: str) -> str:
    w, h = 32, 18
    raw = subprocess.check_output(
        [
            "ffmpeg", "-v", "quiet", "-i", path,
            "-vf", f"scale={w}:{h}",
            "-f", "rawvideo", "-pix_fmt", "rgb24", "-",
        ],
        stderr=subprocess.DEVNULL,
    )
    scores = [[0.0] * w for _ in range(h)]

    def px(x: int, y: int):
        i = (y * w + x) * 3
        return raw[i] / 255.0, raw[i + 1] / 255.0, raw[i + 2] / 255.0

    for y in range(1, h - 1):
        for x in range(1, w - 1):
            r, g, b = px(x, y)
            lum = 0.299 * r + 0.587 * g + 0.114 * b
            sat = max(r, g, b) - min(r, g, b)
            rl, gl, bl = px(x - 1, y)
            rr, gr, br = px(x + 1, y)
            ru, gu, bu = px(x, y - 1)
            rd, gd, bd = px(x, y + 1)
            edge = (
                abs(r - rl) + abs(g - gl) + abs(b - bl)
                + abs(r - rr) + abs(g - gr) + abs(b - br)
                + abs(r - ru) + abs(g - gu) + abs(b - bu)
                + abs(r - rd) + abs(g - gd) + abs(b - bd)
            )
            scores[y][x] = edge * 0.6 + sat * 1.5 + lum * 0.4

    best_x, best_y, best_s = 0.5, 0.97, -1.0
    for y in range(2, h - 2):
        for x in range(2, w - 2):
            s = sum(scores[y + dy][x + dx] for dy in (-1, 0, 1) for dx in (-1, 0, 1))
            if s > best_s:
                best_s = s
                best_x = (x + 0.5) / w
                best_y = 1.0 - (y + 0.5) / h
    return f"{best_x:.2f},{best_y:.2f}"


def main() -> None:
    if len(sys.argv) < 2 or not os.path.isfile(sys.argv[1]):
        print("0.5,0.97")
        return

    path = os.path.abspath(sys.argv[1])
    mtime = os.path.getmtime(path)

    cache = {}
    if os.path.isfile(CACHE_FILE):
        try:
            with open(CACHE_FILE, "r", encoding="utf-8") as f:
                cache = json.load(f)
        except Exception:
            cache = {}

    entry = cache.get(path)
    if isinstance(entry, dict) and entry.get("mtime") == mtime and "pos" in entry:
        print(entry["pos"])
        return

    try:
        pos = detect_focal(path)
    except Exception:
        pos = "0.5,0.97"

    cache[path] = {"mtime": mtime, "pos": pos}
    os.makedirs(os.path.dirname(CACHE_FILE), exist_ok=True)
    with open(CACHE_FILE, "w", encoding="utf-8") as f:
        json.dump(cache, f)
    print(pos)


if __name__ == "__main__":
    main()
