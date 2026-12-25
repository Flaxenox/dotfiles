#!/usr/bin/env python3
"""Kitty-matched PTY bridge for Quickshell TerminalView (ANSI -> HTML)."""
import errno
import fcntl
import html
import json
import os
import pty
import re
import select
import shlex
import signal
import struct
import subprocess
import sys
import tempfile
import termios
import threading

THEME_PATH = os.path.expanduser("~/.config/kitty/current-theme.conf")
DEFAULT_COLORS = {
    "background": "#1a1111",
    "foreground": "#f0dedd",
    "cursor": "#ffb3b2",
    "selection_background": "#733334",
    "selection_foreground": "#ffdad9",
    "color0": "#3d3232", "color1": "#ffb4ab", "color2": "#7aff91", "color3": "#ffe285",
    "color4": "#85c2ff", "color5": "#f68fff", "color6": "#7afffb", "color7": "#d7c1c0",
    "color8": "#a08c8b", "color9": "#ffb6ad", "color10": "#adffbb", "color11": "#ffedb3",
    "color12": "#add6ff", "color13": "#f9b3ff", "color14": "#adfffc", "color15": "#f0dedd",
}

def load_theme():
    colors = dict(DEFAULT_COLORS)
    try:
        with open(THEME_PATH, "r", encoding="utf-8") as f:
            for line in f:
                s = line.strip()
                if not s or s.startswith("#"):
                    continue
                parts = s.split()
                if len(parts) >= 2 and parts[1].startswith("#"):
                    colors[parts[0]] = parts[1]
    except OSError:
        pass
    return colors

def xterm_256(n: int, ansi16):
    if 0 <= n < 16:
        return ansi16[n]
    if 16 <= n < 232:
        n -= 16
        r = n // 36
        g = (n % 36) // 6
        b = n % 6
        vals = [0, 95, 135, 175, 215, 255]
        return f"#{vals[r]:02x}{vals[g]:02x}{vals[b]:02x}"
    if 232 <= n < 256:
        v = 8 + (n - 232) * 10
        return f"#{v:02x}{v:02x}{v:02x}"
    return None

CSI_RE = re.compile(r"\x1b\[([0-?]*)[ -/]*([@-~])")
OSC_RE = re.compile(r"\x1b\][^\x07\x1b]*(?:\x07|\x1b\\)")
OTHER_ESC_RE = re.compile(r"\x1b[()#][0-9A-Za-z]|\x1b[=>]")

class AnsiRenderer:
    def __init__(self):
        self.theme = load_theme()
        self.ansi16 = [self.theme[f"color{i}"] for i in range(16)]
        self.fg = None
        self.bg = None
        self.bold = False
        self.italic = False
        self.dim = False
        self.underline = False

    def _reset_sgr(self):
        self.fg = None
        self.bg = None
        self.bold = False
        self.italic = False
        self.dim = False
        self.underline = False

    def _apply_sgr(self, params):
        if not params:
            self._reset_sgr()
            return
        i = 0
        while i < len(params):
            p = params[i]
            if p == 0:
                self._reset_sgr()
            elif p == 1:
                self.bold = True
            elif p == 2:
                self.dim = True
            elif p == 3:
                self.italic = True
            elif p == 4:
                self.underline = True
            elif p == 22:
                self.bold = False
                self.dim = False
            elif p == 23:
                self.italic = False
            elif p == 24:
                self.underline = False
            elif 30 <= p <= 37:
                self.fg = self.ansi16[p - 30]
            elif p == 39:
                self.fg = None
            elif 40 <= p <= 47:
                self.bg = self.ansi16[p - 40]
            elif p == 49:
                self.bg = None
            elif 90 <= p <= 97:
                self.fg = self.ansi16[p - 90 + 8]
            elif 100 <= p <= 107:
                self.bg = self.ansi16[p - 100 + 8]
            elif p in (38, 48) and i + 1 < len(params):
                mode = params[i + 1]
                target_fg = (p == 38)
                if mode == 5 and i + 2 < len(params):
                    col = xterm_256(params[i + 2], self.ansi16)
                    if target_fg:
                        self.fg = col
                    else:
                        self.bg = col
                    i += 2
                elif mode == 2 and i + 4 < len(params):
                    r, g, b = params[i + 2], params[i + 3], params[i + 4]
                    col = f"#{max(0,min(255,r)):02x}{max(0,min(255,g)):02x}{max(0,min(255,b)):02x}"
                    if target_fg:
                        self.fg = col
                    else:
                        self.bg = col
                    i += 4
            i += 1

    def _span(self, text: str) -> str:
        if not text:
            return ""
        esc = html.escape(text).replace(" ", "&nbsp;").replace("\n", "<br>")
        styles = []
        if self.fg:
            styles.append(f"color:{self.fg}")
        if self.bg:
            styles.append(f"background-color:{self.bg}")
        if self.bold:
            styles.append("font-weight:bold")
        if self.italic:
            styles.append("font-style:italic")
        if self.underline:
            styles.append("text-decoration:underline")
        if styles:
            return f"<span style=\"{';'.join(styles)}\">{esc}</span>"
        return esc

    def feed(self, raw: str):
        raw = OSC_RE.sub("", raw)
        raw = OTHER_ESC_RE.sub("", raw)
        raw = raw.replace("\r\n", "\n").replace("\r", "")
        out = []
        clear = False
        pos = 0
        for m in CSI_RE.finditer(raw):
            if m.start() > pos:
                out.append(self._span(raw[pos:m.start()]))
            param_str, cmd = m.group(1), m.group(2)
            pos = m.end()
            if param_str.startswith("?"):
                continue
            nums = [int(x) for x in param_str.split(";") if x.isdigit()]
            if cmd == "m":
                self._apply_sgr(nums)
            elif cmd == "C":
                n = nums[0] if nums else 1
                out.append(self._span(" " * min(n, 200)))
            elif cmd == "J" and (not nums or nums[0] in (2, 3)):
                clear = True
                out.clear()
        if pos < len(raw):
            out.append(self._span(raw[pos:]))
        return clear, "".join(out)

def emit(obj):
    sys.stdout.write(json.dumps(obj, ensure_ascii=False) + "\n")
    sys.stdout.flush()

def make_rcfile():
    fd, path = tempfile.mkstemp(prefix="qs-term-rc-", suffix=".sh")
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(
            'if [ -r "$HOME/.bashrc" ]; then source "$HOME/.bashrc"; fi\n'
            'PROMPT_COMMAND="_qs_cmd_notify;_qs_load_matugen;_qs_prompt_done"\n'
            'PS1=""\n'
            'PS2=""\n'
            'stty -echo 2>/dev/null || true\n'
        )
    return path

def spawn_shell(rcfile: str):
    master, slave = pty.openpty()
    fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 28, 118, 0, 0))
    attrs = termios.tcgetattr(slave)
    attrs[3] &= ~termios.ECHO
    termios.tcsetattr(slave, termios.TCSANOW, attrs)
    pid = os.fork()
    if pid == 0:
        os.setsid()
        fcntl.ioctl(slave, termios.TIOCSCTTY, 0)
        os.dup2(slave, 0)
        os.dup2(slave, 1)
        os.dup2(slave, 2)
        os.close(master)
        os.close(slave)
        env = os.environ.copy()
        env["TERM"] = "xterm-256color"
        env["COLORTERM"] = "truecolor"
        env["QS_BUILTIN_TERM"] = "1"
        env.pop("STARSHIP_SHELL", None)
        home = env.get("HOME") or "/"
        try:
            os.chdir(home)
        except OSError:
            pass
        os.execvpe("/bin/bash", ["/bin/bash", "--rcfile", rcfile, "-i"], env)
    os.close(slave)
    return pid, master

def get_shell_cwd(pid: int) -> str:
    try:
        return os.readlink(f"/proc/{pid}/cwd")
    except OSError:
        return os.environ.get("HOME") or "/"

def complete_line(line: str, pid: int):
    cwd = get_shell_cwd(pid)
    ends_space = line.endswith(" ")
    if ends_space:
        prefix = line
        token = ""
        is_cmd = False
    else:
        parts = line.rsplit(" ", 1)
        if len(parts) == 1:
            prefix = ""
            token = parts[0]
            is_cmd = ("/" not in token)
        else:
            prefix = parts[0] + " "
            token = parts[1]
            is_cmd = False
    qt = shlex.quote(token)
    if is_cmd:
        cmd = f"compgen -c -- {qt}; compgen -f -- {qt}"
    else:
        cmd = f"compgen -f -- {qt}"
    try:
        res = subprocess.run(
            ["/bin/bash", "-c", cmd],
            cwd=cwd,
            text=True,
            capture_output=True,
            timeout=1.5,
        )
        items = sorted(set(l for l in res.stdout.splitlines() if l))
    except Exception:
        return line, []
    if not items:
        return line, []
    if len(items) == 1:
        match = items[0]
        full = os.path.join(cwd, os.path.expanduser(match))
        suffix = "/" if os.path.isdir(full) else " "
        return prefix + match + suffix, []
    common = os.path.commonprefix(items)
    if len(common) > len(token):
        return prefix + common, items
    return line, items

def main():
    renderer = AnsiRenderer()
    rcfile = make_rcfile()
    emit({"type": "theme", "colors": renderer.theme})
    pid, master = spawn_shell(rcfile)
    lock = threading.Lock()
    stop = threading.Event()

    def reader():
        nonlocal pid, master
        while not stop.is_set():
            try:
                r, _, _ = select.select([master], [], [], 0.1)
            except (OSError, ValueError):
                continue
            if not r:
                continue
            try:
                data = os.read(master, 8192)
            except OSError as e:
                if e.errno == errno.EIO:
                    emit({"type": "out", "html": "<br>[shell exited]<br>", "clear": False})
                    with lock:
                        try:
                            os.waitpid(pid, os.WNOHANG)
                        except ChildProcessError:
                            pass
                        try:
                            os.close(master)
                        except OSError:
                            pass
                        pid, master = spawn_shell(rcfile)
                    continue
                break
            if not data:
                continue
            clear, chunk_html = renderer.feed(data.decode("utf-8", errors="replace"))
            if clear or chunk_html:
                emit({"type": "out", "html": chunk_html, "clear": clear})

    t = threading.Thread(target=reader, daemon=True)
    t.start()

    try:
        for line in sys.stdin:
            line = line.strip()
            if not line:
                continue
            try:
                msg = json.loads(line)
            except ValueError:
                continue
            op = msg.get("op")
            with lock:
                if op == "write":
                    s = str(msg.get("data", ""))
                    try:
                        os.write(master, s.encode("utf-8"))
                    except OSError:
                        pass
                elif op == "complete":
                    line_in = str(msg.get("line", ""))
                    completed, matches = complete_line(line_in, pid)
                    emit({"type": "complete", "line": completed, "matches": matches[:40]})
                elif op == "interrupt":
                    try:
                        os.write(master, b"\x03")
                    except OSError:
                        pass
                elif op == "reset":
                    renderer = AnsiRenderer()
                    emit({"type": "theme", "colors": renderer.theme})
                    try:
                        os.kill(pid, signal.SIGHUP)
                    except OSError:
                        pass
                    try:
                        os.waitpid(pid, 0)
                    except ChildProcessError:
                        pass
                    try:
                        os.close(master)
                    except OSError:
                        pass
                    pid, master = spawn_shell(rcfile)
    finally:
        stop.set()
        try:
            os.kill(pid, signal.SIGTERM)
        except OSError:
            pass
        try:
            os.close(master)
        except OSError:
            pass
        try:
            os.unlink(rcfile)
        except OSError:
            pass

if __name__ == "__main__":
    main()
