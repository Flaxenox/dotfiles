#!/usr/bin/env python3
"""Emit installed XDG desktop applications as a JSON array."""

import configparser
import glob
import json
import os


def desktop_dirs() -> list[str]:
    """Return XDG application directories ordered from highest to lowest precedence."""
    dirs: list[str] = []
    xdg_data_home = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
    dirs.append(os.path.join(xdg_data_home, "applications"))

    xdg_data_dirs = os.environ.get("XDG_DATA_DIRS", "")
    for base in xdg_data_dirs.split(":"):
        base = base.strip()
        if base:
            dirs.append(os.path.join(base, "applications"))

    # Ensure standard system & Flatpak export paths are always included.
    for fallback in (
        os.path.expanduser("~/.local/share/flatpak/exports/share/applications"),
        "/var/lib/flatpak/exports/share/applications",
        "/usr/local/share/applications",
        "/usr/share/applications",
    ):
        dirs.append(fallback)

    seen: set[str] = set()
    unique: list[str] = []
    for d in dirs:
        norm = os.path.normpath(d)
        if norm not in seen:
            seen.add(norm)
            unique.append(norm)
    return unique


def main() -> None:
    seen_ids: set[str] = set()
    apps: list[dict[str, str]] = []

    for d in desktop_dirs():
        if not os.path.isdir(d):
            continue
        for path in sorted(glob.glob(os.path.join(d, "*.desktop"))):
            app_id = os.path.splitext(os.path.basename(path))[0]
            if app_id in seen_ids:
                continue
            cp = configparser.ConfigParser(interpolation=None, strict=False)
            try:
                cp.read(path, encoding="utf-8")
            except Exception:
                continue
            if not cp.has_section("Desktop Entry"):
                continue
            de = cp["Desktop Entry"]
            # Higher-precedence entries shadow lower ones even if hidden.
            seen_ids.add(app_id)
            if de.get("Type", "Application").strip() != "Application":
                continue
            if de.get("Hidden", "").strip().lower() == "true":
                continue
            if de.get("NoDisplay", "").strip().lower() == "true":
                continue
            name = de.get("Name", "").strip()
            exec_cmd = de.get("Exec", "").strip()
            if not name or not exec_cmd:
                continue
            apps.append({
                "id": app_id,
                "name": name,
                "genericName": de.get("GenericName", "").strip(),
                "icon": de.get("Icon", "").strip(),
                "desktopPath": path,
            })

    apps.sort(key=lambda a: a["name"].lower())
    print(json.dumps(apps))


if __name__ == "__main__":
    main()
