#!/usr/bin/env python3
"""Helper for Quickshell AgyView: lists saved agy chats and reads transcripts."""
import json
import os
import re
import subprocess
import sys

BRAIN_DIR = os.path.expanduser("~/.gemini/antigravity-cli/brain")
USER_REQ_RE = re.compile(r"<USER_REQUEST>\s*(.*?)\s*</USER_REQUEST>", re.S)
TAIL_BYTES = 512 * 1024


def unquote(val):
    s = str(val or "").strip()
    if len(s) >= 2 and s[0] == '"' and s[-1] == '"':
        try:
            return str(json.loads(s)).strip()
        except ValueError:
            return s[1:-1].strip()
    return s


def summarize_tool(tc):
    if not isinstance(tc, dict):
        return ""
    nm = str(tc.get("name") or tc.get("tool") or "").strip()
    args = tc.get("arguments") or tc.get("args") or {}
    if isinstance(args, dict):
        summary = unquote(args.get("toolSummary"))
        if summary:
            return summary
        path = unquote(args.get("Path"))
        if path:
            return f"{nm} {os.path.basename(path)}"
        cmd = unquote(args.get("CommandLine"))
        if cmd:
            first = cmd.splitlines()[0][:48]
            return f"{nm}: {first}"
    return nm


def list_chats():
    try:
        res = subprocess.run(
            ["agy", "conversations", "list"],
            text=True,
            capture_output=True,
            timeout=5,
        )
        raw = res.stdout or ""
    except Exception:
        return []

    out = []
    for line in raw.splitlines():
        s = line.strip()
        if not s or s.startswith("Saved conversations") or s.startswith("ID "):
            continue
        m = re.match(
            r"^([0-9a-f-]{36})\s+(\S+\s+\S+)\s+(\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2})\s+(\S+)\s+(.*)$",
            s,
        )
        if m:
            out.append({
                "id": m.group(1),
                "size": m.group(2),
                "modified": m.group(3),
                "status": m.group(4),
                "title": m.group(5).strip() or m.group(1)[:8],
            })
    return out


def read_tail_lines(path: str):
    size = os.path.getsize(path)
    with open(path, "rb") as f:
        if size > TAIL_BYTES:
            f.seek(size - TAIL_BYTES)
            data = f.read()
            nl = data.find(b"\n")
            if nl != -1:
                data = data[nl + 1:]
        else:
            data = f.read()
    return data.decode("utf-8", errors="replace").splitlines()


def read_transcript(conv_id: str, limit: int = 120):
    if not re.fullmatch(r"[0-9a-f-]{36}", conv_id):
        return []
    path = os.path.join(BRAIN_DIR, conv_id, ".system_generated", "logs", "transcript.jsonl")
    if not os.path.isfile(path):
        return []

    msgs = []
    try:
        lines = read_tail_lines(path)
        for line in lines:
            line = line.strip()
            if not line:
                continue
            try:
                obj = json.loads(line)
            except ValueError:
                continue
            typ = obj.get("type")
            src = obj.get("source")
            content = obj.get("content")
            if typ == "USER_INPUT" and src == "USER_EXPLICIT" and isinstance(content, str):
                m = USER_REQ_RE.search(content)
                txt = (m.group(1) if m else content).strip()
                if txt:
                    msgs.append({"role": "user", "text": txt})
            elif typ == "PLANNER_RESPONSE" and src == "MODEL":
                thinking = obj.get("thinking")
                if isinstance(thinking, str) and thinking.strip():
                    one_line = " ".join(thinking.split())
                    if len(one_line) > 220:
                        one_line = one_line[:217] + "…"
                    msgs.append({"role": "thinking", "text": one_line})
                tcs = obj.get("tool_calls")
                if isinstance(tcs, list):
                    names = [s for s in (summarize_tool(tc) for tc in tcs) if s]
                    if names:
                        msgs.append({"role": "tool", "text": " · ".join(names[:4])})
                if isinstance(content, str) and content.strip():
                    msgs.append({"role": "assistant", "text": content.strip()})
            elif typ == "GENERIC" and src == "MODEL":
                ec = obj.get("exit_code")
                if isinstance(ec, int) and ec != 0:
                    msgs.append({"role": "error", "text": f"command exited {ec}"})
    except OSError:
        return []

    return msgs[-limit:]


def main():
    if len(sys.argv) < 2:
        sys.exit(1)
    cmd = sys.argv[1]
    if cmd == "list":
        print(json.dumps(list_chats(), ensure_ascii=False))
    elif cmd == "transcript" and len(sys.argv) >= 3:
        print(json.dumps(read_transcript(sys.argv[2]), ensure_ascii=False))
    else:
        sys.exit(1)


if __name__ == "__main__":
    main()
