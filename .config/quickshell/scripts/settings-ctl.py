#!/usr/bin/env python3
"""Backend helper for Quickshell SettingsView.

Commands:
  state-get                                 -> full JSON snapshot of system/Hyprland/audio/display/gsettings/info
  defaults-get                              -> JSON of default app categories, current defaults & candidates
  defaults-set <cat> <desktop>              -> set XDG default app for all MIMEs in category
  look-get                                  -> JSON of Hyprland look options (legacy alias)
  look-set <key> <value>                    -> apply live via hyprctl keyword & persist to look.lua
  input-set <key> <value>                   -> apply live via hyprctl keyword & persist to input.lua
  monitor-set <name> <scale> <transform>    -> apply live via hyprctl keyword monitor & persist to monitors.lua
  cursor-set <size>                         -> apply live via hyprctl setcursor & persist to env.lua
  gsettings-set <key> <value>               -> set org.gnome.desktop.interface key (& persist cursor-theme)
  audio-set <sink|source> <vol|mute> <val>  -> adjust PipeWire volume or mute via wpctl
  brightness-set <pct>                      -> set backlight percentage via brightnessctl
  radio-set <wifi|bluetooth> <on|off>       -> toggle Wi-Fi (nmcli) or Bluetooth (bluetoothctl)
"""
import json
import os
import re
import shutil
import subprocess
import sys

HYPR_DIR = os.path.expanduser("~/.config/hypr/modules")
LOOK_LUA = os.path.join(HYPR_DIR, "look.lua")
INPUT_LUA = os.path.join(HYPR_DIR, "input.lua")
MONITORS_LUA = os.path.join(HYPR_DIR, "monitors.lua")
ENV_LUA = os.path.join(HYPR_DIR, "env.lua")
AUTOLOCK_JSON = os.path.expanduser("~/.config/quickshell/autolock.json")

AUTOLOCK_DEFAULTS = {
    "lock_enabled": True,
    "lock_timeout": 180,
    "dpms_enabled": True,
    "dpms_timeout": 210,
    "suspend_enabled": True,
    "suspend_timeout": 900,
    "respect_inhibitors": True,
}

AUTOLOCK_BOOL_KEYS = {"lock_enabled", "dpms_enabled", "suspend_enabled", "respect_inhibitors"}
AUTOLOCK_INT_BOUNDS = {
    "lock_timeout": (15, 3600),
    "dpms_timeout": (15, 3600),
    "suspend_timeout": (60, 7200),
}

CATEGORIES = [
    {
        "key": "browser",
        "label": "Browser",
        "icon": "\ue80b",  # public
        "mimes": ["x-scheme-handler/http", "x-scheme-handler/https", "text/html", "application/xhtml+xml"],
        "match_mimes": ["x-scheme-handler/http", "x-scheme-handler/https", "text/html"],
        "match_cats": ["WebBrowser"],
        "xdg_browser": True,
    },
    {
        "key": "files",
        "label": "Files",
        "icon": "\ue2c7",  # folder
        "mimes": ["inode/directory"],
        "match_mimes": ["inode/directory"],
        "match_cats": ["FileManager"],
    },
    {
        "key": "image",
        "label": "Images",
        "icon": "\ue3f4",  # image
        "mimes": ["image/png", "image/jpeg", "image/webp", "image/gif", "image/svg+xml"],
        "match_mimes": ["image/png", "image/jpeg", "image/webp", "image/*"],
        "match_cats": ["Viewer", "Photography"],
    },
    {
        "key": "video",
        "label": "Video",
        "icon": "\ue02c",  # movie
        "mimes": ["video/mp4", "video/x-matroska", "video/webm", "video/quicktime"],
        "match_mimes": ["video/mp4", "video/x-matroska", "video/webm", "video/*"],
        "match_cats": ["Video", "AudioVideo", "Player"],
    },
    {
        "key": "audio",
        "label": "Audio & Music",
        "icon": "\ue405",  # music_note
        "mimes": ["audio/mpeg", "audio/flac", "audio/ogg", "audio/wav", "audio/mp4"],
        "match_mimes": ["audio/mpeg", "audio/flac", "audio/ogg", "audio/*"],
        "match_cats": ["Audio", "Player", "Music"],
    },
    {
        "key": "editor",
        "label": "Editor",
        "icon": "\ue86f",  # code
        "mimes": ["text/plain", "text/markdown", "application/json"],
        "match_mimes": ["text/plain", "text/markdown"],
        "match_cats": ["TextEditor", "IDE", "Development"],
    },
    {
        "key": "pdf",
        "label": "PDF & Docs",
        "icon": "\ue873",  # description
        "mimes": ["application/pdf"],
        "match_mimes": ["application/pdf"],
        "match_cats": ["Viewer", "Office"],
    },
    {
        "key": "archive",
        "label": "Archives",
        "icon": "\ue149",  # archive
        "mimes": ["application/zip", "application/x-tar", "application/gzip", "application/x-7z-compressed"],
        "match_mimes": ["application/zip", "application/x-tar", "application/x-compressed-tar", "application/x-7z-compressed"],
        "match_cats": ["Archiving", "Compression"],
    },
]

# key -> (hyprctl option, kind, lua block path, lua key, min, max)
LOOK_MAP = {
    "gaps_in":                ("general:gaps_in",                 "int",   "general",     "gaps_in",                 0,   32),
    "gaps_out":               ("general:gaps_out",                "int",   "general",     "gaps_out",                0,   48),
    "border_size":            ("general:border_size",             "int",   "general",     "border_size",             0,   8),
    "layout":                 ("general:layout",                  "str",   "general",     "layout",                  None, None),
    "resize_on_border":       ("general:resize_on_border",        "bool",  "general",     "resize_on_border",        None, None),
    "allow_tearing":          ("general:allow_tearing",           "bool",  "general",     "allow_tearing",           None, None),
    "rounding":               ("decoration:rounding",             "int",   "decoration",  "rounding",                0,   32),
    "rounding_power":         ("decoration:rounding_power",       "float", "decoration",  "rounding_power",          1.0, 4.0),
    "active_opacity":         ("decoration:active_opacity",       "float", "decoration",  "active_opacity",          0.4, 1.0),
    "inactive_opacity":       ("decoration:inactive_opacity",     "float", "decoration",  "inactive_opacity",        0.4, 1.0),
    "dim_inactive":           ("decoration:dim_inactive",         "bool",  "decoration",  "dim_inactive",            None, None),
    "dim_strength":           ("decoration:dim_strength",         "float", "decoration",  "dim_strength",            0.0, 0.9),
    "shadow":                 ("decoration:shadow:enabled",       "bool",  "shadow",      "enabled",                 None, None),
    "shadow_range":           ("decoration:shadow:range",         "int",   "shadow",      "range",                   0,   30),
    "shadow_render_power":    ("decoration:shadow:render_power",  "int",   "shadow",      "render_power",            1,   4),
    "blur":                   ("decoration:blur:enabled",         "bool",  "blur",        "enabled",                 None, None),
    "blur_size":              ("decoration:blur:size",            "int",   "blur",        "size",                    1,   16),
    "blur_passes":            ("decoration:blur:passes",          "int",   "blur",        "passes",                  1,   4),
    "blur_vibrancy":          ("decoration:blur:vibrancy",        "float", "blur",        "vibrancy",                0.0, 1.0),
    "blur_xray":              ("decoration:blur:xray",            "bool",  "blur",        "xray",                    None, None),
    "motion_blur":            ("decoration:motion_blur:enabled",  "bool",  "motion_blur", "enabled",                 None, None),
    "motion_blur_samples":    ("decoration:motion_blur:samples",  "int",   "motion_blur", "samples",                 4,   40),
    "animations":             ("animations:enabled",              "bool",  "animations",  "enabled",                 None, None),
    "preserve_split":         ("dwindle:preserve_split",          "bool",  "dwindle",     "preserve_split",          None, None),
    "master_new_status":      ("master:new_status",               "str",   "master",      "new_status",              None, None),
    "disable_hyprland_logo":  ("misc:disable_hyprland_logo",      "bool",  "misc",        "disable_hyprland_logo",   None, None),
    "mouse_move_enables_dpms":("misc:mouse_move_enables_dpms",    "bool",  "misc",        "mouse_move_enables_dpms", None, None),
    "key_press_enables_dpms": ("misc:key_press_enables_dpms",     "bool",  "misc",        "key_press_enables_dpms",  None, None),
    "focus_on_activate":      ("misc:focus_on_activate",          "bool",  "misc",        "focus_on_activate",       None, None),
    "cursor_inactive_timeout":("cursor:inactive_timeout",         "float", "cursor",      "inactive_timeout",        0.0, 60.0),
    "cursor_no_warps":        ("cursor:no_warps",                 "bool",  "cursor",      "no_warps",                None, None),
    "cursor_zoom_factor":     ("cursor:zoom_factor",              "float", "cursor",      "zoom_factor",             1.0, 3.0),
}

INPUT_MAP = {
    "kb_layout":                  ("input:kb_layout",                        "str",   "input",    "kb_layout",                  None, None),
    "follow_mouse":               ("input:follow_mouse",                     "int",   "input",    "follow_mouse",               0,    3),
    "sensitivity":                ("input:sensitivity",                      "float", "input",    "sensitivity",                -1.0, 1.0),
    "accel_profile":              ("input:accel_profile",                    "str",   "input",    "accel_profile",              None, None),
    "natural_scroll":             ("input:natural_scroll",                   "bool",  "input",    "natural_scroll",             None, None),
    "repeat_rate":                ("input:repeat_rate",                      "int",   "input",    "repeat_rate",                10,   80),
    "repeat_delay":               ("input:repeat_delay",                     "int",   "input",    "repeat_delay",               150,  1000),
    "touchpad_natural_scroll":    ("input:touchpad:natural_scroll",          "bool",  "touchpad", "natural_scroll",             None, None),
    "touchpad_tap_to_click":      ("input:touchpad:tap-to-click",            "bool",  "touchpad", "tap-to-click",               None, None),
    "touchpad_dwt":               ("input:touchpad:disable_while_typing",    "bool",  "touchpad", "disable_while_typing",       None, None),
    "touchpad_clickfinger":       ("input:touchpad:clickfinger_behavior",    "bool",  "touchpad", "clickfinger_behavior",       None, None),
    "touchpad_middle_emulation":  ("input:touchpad:middle_button_emulation", "bool",  "touchpad", "middle_button_emulation",    None, None),
    "touchpad_scroll_factor":     ("input:touchpad:scroll_factor",           "float", "touchpad", "scroll_factor",              0.2,  3.0),
}

GSETTINGS_ALLOWED = {
    "color-scheme",
    "gtk-theme",
    "icon-theme",
    "cursor-theme",
    "font-name",
}


def run_out(cmd, timeout=2):
    try:
        return subprocess.check_output(cmd, text=True, stderr=subprocess.DEVNULL, timeout=timeout).strip()
    except Exception:
        return ""


def hypr_get(option, kind):
    raw = run_out(["hyprctl", "getoption", option, "-j"])
    if not raw:
        return False if kind == "bool" else ("" if kind == "str" else (0.0 if kind == "float" else 0))
    try:
        d = json.loads(raw)
        if kind == "bool":
            return bool(d["bool"]) if "bool" in d else bool(d.get("int", 0))
        if kind == "float":
            return round(float(d.get("float", 0.0)), 2)
        if kind == "str":
            val = str(d.get("str", ""))
            return "" if val == "[[EMPTY]]" else val
        if "css" in d and d["css"]:
            return int(str(d["css"]).split()[0])
        if "custom" in d and d["custom"]:
            return int(str(d["custom"]).split()[0])
        return int(d.get("int", 0))
    except Exception:
        return False if kind == "bool" else ("" if kind == "str" else (0.0 if kind == "float" else 0))


def lua_format_value(kind, raw_val, lo, hi):
    if kind == "bool":
        b = str(raw_val).lower() in ("1", "true", "yes", "on")
        s = "true" if b else "false"
        return s, s, b
    if kind == "float":
        f = float(raw_val)
        if lo is not None:
            f = max(lo, f)
        if hi is not None:
            f = min(hi, f)
        f = round(f, 2)
        hypr_v = f"{f:.2f}"
        lua_v = f"{f:.2f}" if f != int(f) else f"{int(f)}.0"
        return hypr_v, lua_v, f
    if kind == "int":
        i = int(round(float(raw_val)))
        if lo is not None:
            i = max(int(lo), i)
        if hi is not None:
            i = min(int(hi), i)
        return str(i), str(i), i
    # str
    s = str(raw_val).strip()
    if s == "default":
        s = ""
    return (s if s else "[[EMPTY]]"), f'"{s}"', s


def find_lua_block(text, block_name):
    """Find (open_brace_idx, close_brace_idx) for `<block_name> = { ... }`."""
    m = re.search(rf"(?<![\w.]){re.escape(block_name)}\s*=\s*\{{", text)
    if not m:
        return None
    open_idx = m.end() - 1
    depth = 0
    in_str = None
    i = open_idx
    n = len(text)
    while i < n:
        ch = text[i]
        if in_str:
            if ch == "\\":
                i += 2
                continue
            if ch == in_str:
                in_str = None
        else:
            if ch in ('"', "'"):
                in_str = ch
            elif ch == "-" and i + 1 < n and text[i + 1] == "-":
                nl = text.find("\n", i)
                if nl == -1:
                    break
                i = nl + 1
                continue
            elif ch == "{":
                depth += 1
            elif ch == "}":
                depth -= 1
                if depth == 0:
                    return (open_idx, i)
        i += 1
    return None


def patch_lua_key(path, block_name, lua_key, lua_val, parent_block=None):
    """Update or insert `lua_key = lua_val,` inside `block_name = { ... }` in a Lua config."""
    if not os.path.isfile(path):
        return False
    try:
        with open(path, "r", encoding="utf-8") as f:
            txt = f.read()
    except OSError:
        return False

    span = find_lua_block(txt, block_name)
    if span is not None:
        o, c = span
        inner = txt[o + 1:c]
        # Match key only at the direct level of this block (handle hyphenated keys like tap-to-click)
        key_pat = re.compile(rf"(?m)^([ \t]*)(?:\[\"{re.escape(lua_key)}\"\]|{re.escape(lua_key)})([ \t]*=[ \t]*)([^\n,}}]+)")
        lua_lhs = f'["{lua_key}"]' if "-" in lua_key else lua_key

        if "-" in lua_key:
            m = re.search(rf'(?m)^([ \t]*)\["{re.escape(lua_key)}"\]([ \t]*=[ \t]*)([^\n,}}]+)', inner)
        else:
            m = key_pat.search(inner)

        if m:
            new_inner = inner[:m.start()] + f"{m.group(1)}{lua_lhs}{m.group(2)}{lua_val}" + inner[m.end():]
        else:
            # Infer indentation from closing brace line
            line_start = txt.rfind("\n", 0, c) + 1
            close_indent = txt[line_start:c]
            inner_indent = close_indent + "  "
            # Preserve existing trailing comma/newline cleanly
            insert_line = f"{inner_indent}{lua_lhs} = {lua_val},\n"
            trimmed_end = inner.rstrip(" \t")
            if trimmed_end.endswith("\n"):
                new_inner = inner + insert_line + close_indent
            else:
                new_inner = inner + "\n" + insert_line + close_indent
            # Replace up to close brace without duplicating close_indent
            new_txt = txt[:o + 1] + new_inner + txt[c:]
            # Avoid double indent on closing brace if original had close_indent before c
            if close_indent and txt[line_start:c] == close_indent:
                new_txt = txt[:o + 1] + inner.rstrip(" \t")
                if not new_txt.endswith("\n"):
                    new_txt += "\n"
                new_txt += f"{insert_line}{close_indent}" + txt[c:]
            return _write_text(path, new_txt)

        new_txt = txt[:o + 1] + new_inner + txt[c:]
        return _write_text(path, new_txt)

    # Block missing: insert inside parent_block if given (e.g. touchpad inside input, cursor inside hl.config)
    lua_lhs = f'["{lua_key}"]' if "-" in lua_key else lua_key
    if parent_block:
        pspan = find_lua_block(txt, parent_block)
        if pspan is not None:
            po, pc = pspan
            p_line_start = txt.rfind("\n", 0, pc) + 1
            p_close_indent = txt[p_line_start:pc]
            sub_indent = p_close_indent + "  "
            sub_block = f"{sub_indent}{block_name} = {{\n{sub_indent}  {lua_lhs} = {lua_val},\n{sub_indent}}},\n"
            before = txt[:pc].rstrip(" \t")
            if not before.endswith("\n"):
                before += "\n"
            new_txt = before + sub_block + p_close_indent + txt[pc:]
            return _write_text(path, new_txt)

    # Otherwise insert new block inside top-level hl.config({ ... })
    cm = re.search(r"hl\.config\s*\(\s*\{", txt)
    if cm:
        open_idx = cm.end() - 1
        depth = 0
        i = open_idx
        while i < len(txt):
            if txt[i] == "{":
                depth += 1
            elif txt[i] == "}":
                depth -= 1
                if depth == 0:
                    close_idx = i
                    sub_block = f"\n  {block_name} = {{\n    {lua_lhs} = {lua_val},\n  }},\n"
                    new_txt = txt[:close_idx].rstrip(" \t") + sub_block + txt[close_idx:]
                    return _write_text(path, new_txt)
            i += 1
    return False


def _write_text(path, content):
    try:
        with open(path, "w", encoding="utf-8") as f:
            f.write(content)
        return True
    except OSError:
        return False


def look_dict():
    return {k: hypr_get(opt, kind) for k, (opt, kind, _, _, _, _) in LOOK_MAP.items()}


def input_dict():
    return {k: hypr_get(opt, kind) for k, (opt, kind, _, _, _, _) in INPUT_MAP.items()}


def monitors_list():
    raw = run_out(["hyprctl", "monitors", "-j"])
    if not raw:
        return []
    try:
        out = []
        for m in json.loads(raw):
            out.append({
                "name": m.get("name", ""),
                "description": m.get("description", ""),
                "width": int(m.get("width", 0)),
                "height": int(m.get("height", 0)),
                "refreshRate": round(float(m.get("refreshRate", 0.0)), 2),
                "scale": round(float(m.get("scale", 1.0)), 2),
                "transform": int(m.get("transform", 0)),
                "dpmsStatus": bool(m.get("dpmsStatus", True)),
                "focused": bool(m.get("focused", False)),
            })
        return out
    except Exception:
        return []


def audio_dict():
    def parse_wpctl(target):
        raw = run_out(["wpctl", "get-volume", target])
        vol = 0
        muted = False
        m = re.search(r"([0-9.]+)", raw)
        if m:
            vol = int(round(float(m.group(1)) * 100))
        if "MUTED" in raw.upper():
            muted = True
        return vol, muted

    sv, sm = parse_wpctl("@DEFAULT_AUDIO_SINK@")
    mv, mm = parse_wpctl("@DEFAULT_AUDIO_SOURCE@")
    return {
        "sinkVolume": sv,
        "sinkMuted": sm,
        "sourceVolume": mv,
        "sourceMuted": mm,
    }


def brightness_dict():
    raw = run_out(["brightnessctl", "-m"])
    if not raw:
        return {"available": False, "percent": 100, "device": ""}
    parts = raw.split(",")
    pct = 100
    if len(parts) >= 4:
        m = re.search(r"(\d+)", parts[3])
        if m:
            pct = int(m.group(1))
    return {"available": True, "percent": pct, "device": parts[0]}


def radios_dict():
    wifi_raw = run_out(["nmcli", "radio", "wifi"])
    wifi_on = wifi_raw.lower() == "enabled"
    ssid = ""
    if wifi_on:
        wraw = run_out(["nmcli", "-t", "-f", "ACTIVE,SSID", "dev", "wifi"])
        for line in wraw.splitlines():
            if line.startswith("yes:"):
                ssid = line[4:].strip()
                break
    bt_raw = run_out(["bluetoothctl", "show"])
    bt_on = "powered: yes" in bt_raw.lower()
    return {"wifi": wifi_on, "wifiSsid": ssid, "bluetooth": bt_on}


def scan_themes(dirs, marker=None):
    found = set()
    for base in dirs:
        if not os.path.isdir(base):
            continue
        try:
            names = os.listdir(base)
        except OSError:
            continue
        for name in names:
            full = os.path.join(base, name)
            if not os.path.isdir(full) or name in ("default", "hicolor", "Default", "Emacs"):
                continue
            if marker and not os.path.exists(os.path.join(full, marker)):
                continue
            found.add(name)
    return sorted(found, key=str.lower)


def gsettings_dict():
    def gget(k):
        return run_out(["gsettings", "get", "org.gnome.desktop.interface", k]).strip().strip("'")

    icon_dirs = ["/usr/share/icons", os.path.expanduser("~/.icons"), os.path.expanduser("~/.local/share/icons")]
    gtk_dirs = ["/usr/share/themes", os.path.expanduser("~/.themes"), os.path.expanduser("~/.local/share/themes")]
    cur_icon = gget("icon-theme") or "Adwaita"
    cur_gtk = gget("gtk-theme") or "Adwaita"
    cur_cursor = gget("cursor-theme") or "BreezeX-Light"
    cursor_themes = sorted(set(scan_themes(icon_dirs, "cursors") + [cur_cursor]), key=str.lower)
    icon_themes = sorted(set(scan_themes(icon_dirs, "index.theme") + [cur_icon]), key=str.lower)
    gtk_themes = sorted(set(scan_themes(gtk_dirs) + [cur_gtk]), key=str.lower)
    return {
        "colorScheme": gget("color-scheme") or "prefer-dark",
        "gtkTheme": cur_gtk,
        "iconTheme": cur_icon,
        "cursorTheme": cur_cursor,
        "fontName": gget("font-name") or "",
        "cursorThemes": cursor_themes,
        "iconThemes": icon_themes,
        "gtkThemes": gtk_themes,
    }


def read_cursor_size():
    if os.path.isfile(ENV_LUA):
        try:
            with open(ENV_LUA, "r", encoding="utf-8") as f:
                txt = f.read()
            m = re.search(r'hl\.env\(\s*"XCURSOR_SIZE"\s*,\s*"(\d+)"\s*\)', txt)
            if m:
                return int(m.group(1))
        except OSError:
            pass
    return 16


def system_info_dict():
    import socket
    hostname = socket.gethostname() or "linux"
    os_name = "Arch Linux"
    if os.path.isfile("/etc/os-release"):
        try:
            with open("/etc/os-release", "r", encoding="utf-8") as f:
                for line in f:
                    if line.startswith("PRETTY_NAME="):
                        os_name = line.split("=", 1)[1].strip().strip('"')
                        break
        except OSError:
            pass
    kernel = run_out(["uname", "-r"]) or ""
    hv_raw = run_out(["hyprctl", "version"])
    hypr_ver = ""
    if hv_raw:
        m = re.search(r"Hyprland\s+([^\s]+)", hv_raw)
        if m:
            hypr_ver = m.group(1)

    uptime = ""
    try:
        with open("/proc/uptime", "r", encoding="utf-8") as f:
            secs = int(float(f.read().split()[0]))
        d, rem = divmod(secs, 86400)
        h, rem = divmod(rem, 3600)
        mins = rem // 60
        parts = []
        if d:
            parts.append(f"{d}d")
        if h:
            parts.append(f"{h}h")
        parts.append(f"{mins}m")
        uptime = " ".join(parts)
    except OSError:
        pass

    cpu = ""
    try:
        with open("/proc/cpuinfo", "r", encoding="utf-8") as f:
            for line in f:
                if line.startswith("model name"):
                    cpu = line.split(":", 1)[1].strip()
                    break
    except OSError:
        pass

    gpu = ""
    lspci = run_out(["lspci"])
    if lspci:
        for line in lspci.splitlines():
            if any(k in line for k in ("VGA compatible controller", "3D controller", "Display controller")):
                if "controller:" in line:
                    gpu = line.split("controller:", 1)[1].strip()
                else:
                    gpu = line.split(":", 2)[-1].strip()
                gpu = re.sub(r"\s*\(rev [^)]+\)\s*$", "", gpu)
                break

    mem_total = mem_avail = 0
    try:
        with open("/proc/meminfo", "r", encoding="utf-8") as f:
            for line in f:
                if line.startswith("MemTotal:"):
                    mem_total = int(line.split()[1])
                elif line.startswith("MemAvailable:"):
                    mem_avail = int(line.split()[1])
    except OSError:
        pass
    mem_used = max(0, mem_total - mem_avail)
    mem_pct = int(round((mem_used / mem_total) * 100)) if mem_total else 0

    try:
        du = shutil.disk_usage("/")
        disk_total_gb = round(du.total / (1024 ** 3), 1)
        disk_used_gb = round(du.used / (1024 ** 3), 1)
        disk_pct = int(round((du.used / du.total) * 100)) if du.total else 0
    except OSError:
        disk_total_gb = disk_used_gb = disk_pct = 0

    bat_pct = -1
    bat_status = ""
    ps_dir = "/sys/class/power_supply"
    if os.path.isdir(ps_dir):
        for entry in sorted(os.listdir(ps_dir)):
            if entry.startswith("BAT"):
                bp = os.path.join(ps_dir, entry, "capacity")
                bs = os.path.join(ps_dir, entry, "status")
                try:
                    with open(bp, "r", encoding="utf-8") as f:
                        bat_pct = int(f.read().strip())
                    with open(bs, "r", encoding="utf-8") as f:
                        bat_status = f.read().strip()
                except Exception:
                    pass
                break

    return {
        "hostname": hostname,
        "os": os_name,
        "kernel": kernel,
        "hyprVersion": hypr_ver,
        "uptime": uptime,
        "cpu": cpu,
        "gpu": gpu,
        "memUsedGb": round(mem_used / (1024 ** 2), 1),
        "memTotalGb": round(mem_total / (1024 ** 2), 1),
        "memPct": mem_pct,
        "diskUsedGb": disk_used_gb,
        "diskTotalGb": disk_total_gb,
        "diskPct": disk_pct,
        "batteryPct": bat_pct,
        "batteryStatus": bat_status,
    }


def autolock_dict():
    cfg = dict(AUTOLOCK_DEFAULTS)
    if os.path.isfile(AUTOLOCK_JSON):
        try:
            with open(AUTOLOCK_JSON, "r", encoding="utf-8") as f:
                raw = json.load(f)
            if isinstance(raw, dict):
                for k in AUTOLOCK_BOOL_KEYS:
                    if isinstance(raw.get(k), bool):
                        cfg[k] = raw[k]
                for k, (lo, hi) in AUTOLOCK_INT_BOUNDS.items():
                    v = raw.get(k)
                    if isinstance(v, (int, float)) and not isinstance(v, bool):
                        cfg[k] = max(lo, min(hi, int(round(v))))
        except (OSError, ValueError):
            pass
    return cfg


def autolock_set(key, val_raw):
    cfg = autolock_dict()
    if key in AUTOLOCK_BOOL_KEYS:
        val = str(val_raw).lower() in ("1", "true", "yes", "on")
        cfg[key] = val
    elif key in AUTOLOCK_INT_BOUNDS:
        lo, hi = AUTOLOCK_INT_BOUNDS[key]
        val = max(lo, min(hi, int(round(float(val_raw)))))
        cfg[key] = val
    else:
        sys.exit(1)
    try:
        os.makedirs(os.path.dirname(AUTOLOCK_JSON), exist_ok=True)
    except OSError:
        pass
    _write_text(AUTOLOCK_JSON, json.dumps(cfg, indent=2) + "\n")
    subprocess.run(
        ["quickshell", "ipc", "call", "lockscreen", "reloadAutoLock"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=False,
    )
    print(json.dumps({"ok": True, "key": key, "value": val, "autolock": cfg}))


def state_get():
    data = {
        "look": look_dict(),
        "input": input_dict(),
        "autolock": autolock_dict(),
        "monitors": monitors_list(),
        "audio": audio_dict(),
        "brightness": brightness_dict(),
        "radios": radios_dict(),
        "gsettings": gsettings_dict(),
        "cursorSize": read_cursor_size(),
        "info": system_info_dict(),
    }
    print(json.dumps(data, ensure_ascii=False))


def app_dirs():
    data_home = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
    raw = os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share"
    dirs = [
        os.path.join(data_home, "applications"),
        os.path.expanduser("~/.local/share/flatpak/exports/share/applications"),
        "/var/lib/flatpak/exports/share/applications",
    ]
    for p in raw.split(":"):
        if p:
            d = os.path.join(p, "applications")
            if d not in dirs:
                dirs.append(d)
    return [d for d in dirs if os.path.isdir(d)]


def load_desktop_entries():
    entries = {}
    for d in app_dirs():
        try:
            names = sorted(os.listdir(d))
        except OSError:
            continue
        for fname in names:
            if not fname.endswith(".desktop") or fname in entries:
                continue
            full = os.path.join(d, fname)
            if not os.path.isfile(full):
                continue
            sec = None
            kv = {}
            try:
                with open(full, "r", encoding="utf-8", errors="replace") as f:
                    for raw in f:
                        line = raw.strip()
                        if not line or line.startswith("#"):
                            continue
                        if line.startswith("[") and line.endswith("]"):
                            sec = line[1:-1]
                            continue
                        if sec == "Desktop Entry" and "=" in line:
                            k, v = line.split("=", 1)
                            kv.setdefault(k.strip(), v.strip())
            except OSError:
                continue
            if kv.get("Type") != "Application":
                continue
            if kv.get("Hidden", "").lower() == "true":
                continue
            name = kv.get("Name", "")
            if not name:
                continue
            mimes = [m.strip().lower() for m in kv.get("MimeType", "").split(";") if m.strip()]
            if kv.get("NoDisplay", "").lower() == "true" and not mimes:
                continue
            cats = [c.strip() for c in kv.get("Categories", "").split(";") if c.strip()]
            entries[fname] = {
                "desktop": fname,
                "name": name,
                "mimes": mimes,
                "cats": cats,
            }
    return entries


def query_default(cat):
    if cat.get("xdg_browser"):
        out = run_out(["xdg-settings", "get", "default-web-browser"])
        if out:
            return out
    for m in cat["mimes"]:
        out = run_out(["xdg-mime", "query", "default", m])
        if out:
            return out
    return ""


def defaults_get():
    entries = load_desktop_entries()
    out = []
    for cat in CATEGORIES:
        cur = query_default(cat)
        cur_name = entries[cur]["name"] if cur in entries else (cur.removesuffix(".desktop") if cur else "Not set")
        cands = []
        seen = set()
        for fname, info in entries.items():
            matched = any(m in info["mimes"] for m in cat["match_mimes"])
            if not matched and cat["key"] == "editor":
                matched = "TextEditor" in info["cats"]
            elif not matched and cat["key"] == "files":
                matched = "FileManager" in info["cats"]
            elif not matched and cat["key"] == "browser":
                matched = "WebBrowser" in info["cats"]
            elif not matched and cat["key"] == "archive":
                matched = any(c in ("Archiving", "Compression") for c in info["cats"])
            if not matched and fname != cur:
                continue
            if cat["key"] == "browser" and fname != cur and "WebBrowser" not in info["cats"] and "x-scheme-handler/https" not in info["mimes"]:
                continue
            if fname in seen:
                continue
            seen.add(fname)
            cands.append({"desktop": fname, "name": info["name"]})
        if cur and cur not in seen:
            cands.append({"desktop": cur, "name": cur_name})
        cands.sort(key=lambda x: (0 if x["desktop"] == cur else 1, x["name"].lower()))
        out.append({
            "key": cat["key"],
            "label": cat["label"],
            "icon": cat["icon"],
            "current": cur,
            "currentName": cur_name,
            "candidates": cands[:24],
        })
    print(json.dumps(out, ensure_ascii=False))


def defaults_set(cat_key, desktop):
    cat = next((c for c in CATEGORIES if c["key"] == cat_key), None)
    if not cat or not desktop:
        sys.exit(1)
    if cat.get("xdg_browser"):
        subprocess.run(["xdg-settings", "set", "default-web-browser", desktop], check=False)
    for m in cat["mimes"]:
        subprocess.run(["xdg-mime", "default", desktop, m], check=False)
    print(json.dumps({"ok": True, "key": cat_key, "desktop": desktop}))


def look_set(key, val_raw):
    if key not in LOOK_MAP:
        sys.exit(1)
    opt, kind, block, lua_key, lo, hi = LOOK_MAP[key]
    hypr_val, lua_val, typed = lua_format_value(kind, val_raw, lo, hi)
    subprocess.run(["hyprctl", "keyword", opt, hypr_val], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
    parent = "decoration" if block in ("shadow", "blur", "motion_blur") else None
    patch_lua_key(LOOK_LUA, block, lua_key, lua_val, parent_block=parent)
    print(json.dumps({"ok": True, "key": key, "value": typed}))


def input_set(key, val_raw):
    if key not in INPUT_MAP:
        sys.exit(1)
    opt, kind, block, lua_key, lo, hi = INPUT_MAP[key]
    hypr_val, lua_val, typed = lua_format_value(kind, val_raw, lo, hi)
    subprocess.run(["hyprctl", "keyword", opt, hypr_val], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
    parent = "input" if block == "touchpad" else None
    patch_lua_key(INPUT_LUA, block, lua_key, lua_val, parent_block=parent)
    print(json.dumps({"ok": True, "key": key, "value": typed}))


def monitor_set(name, scale_raw, transform_raw):
    scale = round(max(0.5, min(3.0, float(scale_raw))), 2)
    scale_s = f"{scale:g}"
    transform = max(0, min(7, int(float(transform_raw))))
    spec = f"{name},preferred,auto,{scale_s},transform,{transform}"
    subprocess.run(["hyprctl", "keyword", "monitor", spec], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
    if os.path.isfile(MONITORS_LUA):
        try:
            with open(MONITORS_LUA, "r", encoding="utf-8") as f:
                txt = f.read()
            new_txt = re.sub(r'(scale\s*=\s*")[^"]*(")', rf'\g<1>{scale_s}\2', txt, count=1)
            if re.search(r"transform\s*=", new_txt):
                new_txt = re.sub(r"(transform\s*=\s*)\d+", rf"\g<1>{transform}", new_txt, count=1)
            else:
                new_txt = re.sub(r'(scale\s*=\s*"[^"]*",?)', rf'\1\n    transform = {transform},', new_txt, count=1)
            _write_text(MONITORS_LUA, new_txt)
        except OSError:
            pass
    print(json.dumps({"ok": True, "name": name, "scale": scale, "transform": transform}))


def cursor_set(size_raw):
    size = max(12, min(64, int(round(float(size_raw)))))
    theme = run_out(["gsettings", "get", "org.gnome.desktop.interface", "cursor-theme"]).strip().strip("'") or "BreezeX-Light"
    subprocess.run(["hyprctl", "setcursor", theme, str(size)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
    if os.path.isfile(ENV_LUA):
        try:
            with open(ENV_LUA, "r", encoding="utf-8") as f:
                txt = f.read()
            txt = re.sub(r'(hl\.env\(\s*"XCURSOR_SIZE"\s*,\s*")\d+("\s*\))', rf'\g<1>{size}\2', txt)
            txt = re.sub(r'(hl\.env\(\s*"HYPRCURSOR_SIZE"\s*,\s*")\d+("\s*\))', rf'\g<1>{size}\2', txt)
            _write_text(ENV_LUA, txt)
        except OSError:
            pass
    print(json.dumps({"ok": True, "size": size}))


def gsettings_set(key, value):
    if key not in GSETTINGS_ALLOWED:
        sys.exit(1)
    subprocess.run(["gsettings", "set", "org.gnome.desktop.interface", key, value], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
    if key == "cursor-theme":
        size = read_cursor_size()
        subprocess.run(["hyprctl", "setcursor", value, str(size)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
        if os.path.isfile(ENV_LUA):
            try:
                with open(ENV_LUA, "r", encoding="utf-8") as f:
                    txt = f.read()
                txt = re.sub(r'(hl\.env\(\s*"XCURSOR_THEME"\s*,\s*")[^"]*("\s*\))', rf'\g<1>{value}\2', txt)
                txt = re.sub(r'(hl\.env\(\s*"HYPRCURSOR_THEME"\s*,\s*")[^"]*("\s*\))', rf'\g<1>{value}\2', txt)
                _write_text(ENV_LUA, txt)
            except OSError:
                pass
    print(json.dumps({"ok": True, "key": key, "value": value}))


def audio_set(kind, action, val):
    target = "@DEFAULT_AUDIO_SINK@" if kind == "sink" else "@DEFAULT_AUDIO_SOURCE@"
    if action == "mute":
        state = "1" if str(val).lower() in ("1", "true", "yes", "on") else "0"
        subprocess.run(["wpctl", "set-mute", target, state], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
    elif action == "vol":
        pct = max(0, min(150, int(round(float(val)))))
        subprocess.run(["wpctl", "set-volume", target, f"{pct}%"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
    print(json.dumps({"ok": True}))


def brightness_set(pct_raw):
    pct = max(1, min(100, int(round(float(pct_raw)))))
    subprocess.run(["brightnessctl", "set", f"{pct}%"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
    print(json.dumps({"ok": True, "percent": pct}))


def radio_set(kind, val):
    on = str(val).lower() in ("1", "true", "yes", "on")
    if kind == "wifi":
        subprocess.run(["nmcli", "radio", "wifi", "on" if on else "off"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
    elif kind == "bluetooth":
        subprocess.run(["bluetoothctl", "power", "on" if on else "off"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
    print(json.dumps({"ok": True, "kind": kind, "on": on}))


def main():
    if len(sys.argv) < 2:
        sys.exit(1)
    cmd = sys.argv[1]
    if cmd == "state-get":
        state_get()
    elif cmd == "defaults-get":
        defaults_get()
    elif cmd == "defaults-set" and len(sys.argv) >= 4:
        defaults_set(sys.argv[2], sys.argv[3])
    elif cmd == "look-get":
        print(json.dumps(look_dict()))
    elif cmd == "look-set" and len(sys.argv) >= 4:
        look_set(sys.argv[2], sys.argv[3])
    elif cmd == "input-set" and len(sys.argv) >= 4:
        input_set(sys.argv[2], sys.argv[3])
    elif cmd == "autolock-set" and len(sys.argv) >= 4:
        autolock_set(sys.argv[2], sys.argv[3])
    elif cmd == "monitor-set" and len(sys.argv) >= 5:
        monitor_set(sys.argv[2], sys.argv[3], sys.argv[4])
    elif cmd == "cursor-set" and len(sys.argv) >= 3:
        cursor_set(sys.argv[2])
    elif cmd == "gsettings-set" and len(sys.argv) >= 4:
        gsettings_set(sys.argv[2], sys.argv[3])
    elif cmd == "audio-set" and len(sys.argv) >= 5:
        audio_set(sys.argv[2], sys.argv[3], sys.argv[4])
    elif cmd == "brightness-set" and len(sys.argv) >= 3:
        brightness_set(sys.argv[2])
    elif cmd == "radio-set" and len(sys.argv) >= 4:
        radio_set(sys.argv[2], sys.argv[3])
    else:
        sys.exit(1)


if __name__ == "__main__":
    main()
