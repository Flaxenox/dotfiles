#!/usr/bin/env python3
import colorsys
import json
import os
import re
import subprocess
import sys

WALL_DIR = os.path.expanduser("~/dotfiles/wallpapers")
CACHE_PATH = os.path.expanduser("~/.cache/quickshell_themes.json")
EXTS = {".png", ".jpg", ".jpeg", ".webp"}


def hue_name(hex_color: str) -> str:
    h_str = hex_color.lstrip("#")
    if len(h_str) != 6:
        return "Tonal Dark"
    r, g, b = (int(h_str[i : i + 2], 16) / 255.0 for i in (0, 2, 4))
    h, _l, s = colorsys.rgb_to_hls(r, g, b)
    if s < 0.12:
        return "Monochrome Dark"
    deg = h * 360.0
    if deg < 20 or deg >= 340:
        return "Crimson Dark"
    if deg < 48:
        return "Amber Dark"
    if deg < 75:
        return "Gold Dark"
    if deg < 140:
        return "Sage Dark"
    if deg < 175:
        return "Emerald Dark"
    if deg < 205:
        return "Teal Dark"
    if deg < 245:
        return "Ocean Dark"
    if deg < 285:
        return "Indigo Dark"
    if deg < 320:
        return "Violet Dark"
    return "Rose Dark"


def clean_label(filename: str) -> str:
    stem = os.path.splitext(filename)[0]
    return re.sub(r"_\d+x\d+$", "", stem)


def extract_palette(path: str) -> dict | None:
    try:
        res = subprocess.run(
            ["matugen", "--dry-run", "--source-color-index", "0", "image", path, "--json", "hex"],
            capture_output=True,
            text=True,
            check=True,
        )
        c = json.loads(res.stdout).get("colors", {})
        primary = c["primary"]["dark"]["color"]
        return {
            "bg": c["background"]["dark"]["color"],
            "surface": c["surface_container"]["dark"]["color"],
            "surfaceAlt": c["surface_container_high"]["dark"]["color"],
            "primary": primary,
            "secondary": c["secondary"]["dark"]["color"],
            "tertiary": c["tertiary"]["dark"]["color"],
            "name": hue_name(primary),
        }
    except Exception:
        return None


def main() -> int:
    os.makedirs(os.path.dirname(CACHE_PATH), exist_ok=True)
    cache: dict[str, dict] = {}
    if os.path.isfile(CACHE_PATH):
        try:
            with open(CACHE_PATH, "r", encoding="utf-8") as f:
                loaded = json.load(f)
                if isinstance(loaded, dict):
                    cache = loaded
        except Exception:
            cache = {}

    if not os.path.isdir(WALL_DIR):
        print("[]")
        return 0

    files = sorted(
        f for f in os.listdir(WALL_DIR)
        if os.path.splitext(f)[1].lower() in EXTS and os.path.isfile(os.path.join(WALL_DIR, f))
    )

    updated_cache: dict[str, dict] = {}
    items: list[dict] = []

    for fname in files:
        fpath = os.path.join(WALL_DIR, fname)
        st = os.stat(fpath)
        sig = f"{st.st_mtime_ns}:{st.st_size}"
        entry = cache.get(fpath)
        if not entry or entry.get("sig") != sig:
            pal = extract_palette(fpath)
            if not pal:
                continue
            entry = {
                "sig": sig,
                "path": fpath,
                "wallName": clean_label(fname),
                **pal,
            }
        updated_cache[fpath] = entry
        items.append(
            {
                "path": entry["path"],
                "wallName": entry["wallName"],
                "name": entry["name"],
                "bg": entry["bg"],
                "surface": entry["surface"],
                "surfaceAlt": entry["surfaceAlt"],
                "primary": entry["primary"],
                "secondary": entry["secondary"],
                "tertiary": entry["tertiary"],
            }
        )

    try:
        with open(CACHE_PATH, "w", encoding="utf-8") as f:
            json.dump(updated_cache, f, indent=2)
    except Exception:
        pass

    print(json.dumps(items))
    return 0


if __name__ == "__main__":
    sys.exit(main())
