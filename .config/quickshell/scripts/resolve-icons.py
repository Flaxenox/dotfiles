#!/usr/bin/env python3
"""Resolve installed desktop entry icons and common fallback icons to verified file:// URLs."""

import configparser
import glob
import json
import os


def build_stem_index() -> dict[str, tuple[tuple[int, int, int, int], str]]:
    """Index icon files across local, Flatpak, Breeze, Hicolor, Adwaita, and pixmaps dirs."""
    roots = [
        os.path.expanduser("~/.local/share/icons"),
        os.path.expanduser("~/.icons"),
        os.path.expanduser("~/.local/share/pixmaps"),
        os.path.expanduser("~/.local/share/flatpak/exports/share/icons"),
        "/var/lib/flatpak/exports/share/icons",
        "/usr/share/icons/breeze-dark",
        "/usr/share/icons/breeze",
        "/usr/share/icons/hicolor",
        "/usr/share/icons/Adwaita",
        "/usr/share/icons/AdwaitaLegacy",
        "/usr/share/pixmaps",
    ]
    by_stem: dict[str, tuple[tuple[int, int, int, int], str]] = {}
    exts = (".svg", ".png", ".xpm", ".webp")
    for r_idx, root in enumerate(roots):
        if not os.path.isdir(root):
            continue
        for dirpath, _, filenames in os.walk(root):
            if "/cursors" in dirpath:
                continue
            sym = 1 if "/symbolic" in dirpath else 0
            size = 64
            for part in dirpath.split("/"):
                if "x" in part and part.split("x")[0].isdigit():
                    size = int(part.split("x")[0])
                    break
                if part.isdigit():
                    size = int(part)
                    break
                if part == "scalable":
                    size = 512
                    break
            for fn in filenames:
                low = fn.lower()
                if not low.endswith(exts):
                    continue
                stem = os.path.splitext(low)[0]
                score = (r_idx, sym, 0 if low.endswith(".svg") else 1, -size)
                prev = by_stem.get(stem)
                if prev is None or score < prev[0]:
                    by_stem[stem] = (score, os.path.join(dirpath, fn))
    return by_stem


def resolve_name(by_stem: dict[str, tuple[tuple[int, int, int, int], str]], raw: str) -> str:
    """Resolve an icon name, reverse-DNS id, or absolute path to an existing file path."""
    c = (raw or "").strip()
    if not c:
        return ""
    if c.startswith("/"):
        if os.path.isfile(c):
            return c
        c = os.path.splitext(os.path.basename(c))[0]
    for key in (c.lower(), c.split(".")[-1].lower()):
        hit = by_stem.get(key)
        if hit:
            return hit[1]
    return ""


def main() -> None:
    by_stem = build_stem_index()
    desktop_dirs = [
        "/usr/share/applications",
        "/usr/local/share/applications",
        os.path.expanduser("~/.local/share/applications"),
        "/var/lib/flatpak/exports/share/applications",
        os.path.expanduser("~/.local/share/flatpak/exports/share/applications"),
    ]
    resolved: dict[str, str] = {}
    for d in desktop_dirs:
        if not os.path.isdir(d):
            continue
        for path in glob.glob(os.path.join(d, "*.desktop")):
            cp = configparser.ConfigParser(interpolation=None)
            try:
                cp.read(path, encoding="utf-8")
            except Exception:
                continue
            if not cp.has_section("Desktop Entry"):
                continue
            de = cp["Desktop Entry"]
            if de.get("NoDisplay", "").lower() == "true":
                continue
            app_id = os.path.splitext(os.path.basename(path))[0]
            icon_val = de.get("Icon", "").strip()
            name_val = de.get("Name", "").strip()
            found = ""
            for cand in (icon_val, app_id, name_val.lower()):
                found = resolve_name(by_stem, cand)
                if found:
                    break
            if found:
                url = "file://" + found
                for k in (icon_val, app_id, name_val.lower()):
                    k = k.strip()
                    if k and k not in resolved:
                        resolved[k] = url
                        resolved[k.lower()] = url

    for extra in ("application-x-executable", "multimedia-player", "preferences-system-notifications"):
        found = resolve_name(by_stem, extra)
        if found:
            resolved[extra] = "file://" + found

    print(json.dumps(resolved))


if __name__ == "__main__":
    main()
