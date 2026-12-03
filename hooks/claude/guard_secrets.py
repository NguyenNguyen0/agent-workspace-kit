#!/usr/bin/env python3
"""Claude Code hook, soft mode. Never denies; asks the user instead.

PreToolUse  (Read|Write|Edit|MultiEdit|Bash):
- Read, or a Bash read command (cat, grep, cp...) on a file in the secret store:
  ask once per session per file. `source <store>/x.env && cmd` is never asked.
- Write/Edit putting a known secret value into a file outside the store: ask.
PostToolUse (Read|Bash): remember files the user allowed in this session.

Hard blocking lives in git: `wskit precommit` and `wskit prepush`.
"""
import json
import re
import shlex
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "lib"))
from wskit_core import collect_secrets, find_leaks, find_root, is_within, load_config, secret_dirs  # noqa: E402

READ_VERBS = {"cat", "bat", "less", "more", "head", "tail", "nl", "sed", "awk", "grep", "rg", "strings",
              "xxd", "od", "hexdump", "base64", "cp", "scp", "rsync", "curl", "tee", "vim", "nano", "code"}
APPROVED = Path.home() / ".cache/wskit/approved"


def ask(reason: str) -> None:
    print(json.dumps({"hookSpecificOutput": {
        "hookEventName": "PreToolUse",
        "permissionDecision": "ask",
        "permissionDecisionReason": "[wskit] " + reason,
    }}, ensure_ascii=False))
    sys.exit(0)


def approved(sid: str) -> set[str]:
    f = APPROVED / f"{sid}.txt"
    return set(f.read_text().splitlines()) if sid and f.is_file() else set()


def remember(sid: str, paths: list[str]) -> None:
    if not sid or not paths:
        return
    APPROVED.mkdir(parents=True, exist_ok=True)
    for old in APPROVED.glob("*.txt"):  # dọn phiên cũ hơn 7 ngày
        if time.time() - old.stat().st_mtime > 7 * 86400:
            old.unlink(missing_ok=True)
    with open(APPROVED / f"{sid}.txt", "a") as f:
        f.write("".join(p + "\n" for p in paths))


def in_store(p: Path, dirs: list[Path]) -> bool:
    return any(is_within(p, d) for d in dirs) and not p.name.endswith((".md", ".example"))


def bash_store_paths(cmd: str, cwd: Path, dirs: list[Path]) -> list[str]:
    """Store files that a read-like command touches. `source`/`.` are not read verbs."""
    found = []
    for seg in re.split(r"[|;&()\n`]+", cmd):
        try:
            toks = shlex.split(seg)
        except ValueError:
            toks = seg.split()
        if toks and toks[0] == "sudo":
            toks = toks[1:]
        if not toks or Path(toks[0]).name not in READ_VERBS:
            continue
        for t in toks[1:]:
            t = t.split("=", 1)[-1].lstrip("@")
            if not t or t.startswith("-"):
                continue
            p = Path(t).expanduser()
            p = (p if p.is_absolute() else cwd / p).resolve()
            if in_store(p, dirs):
                found.append(str(p))
    return found


def main() -> None:
    try:
        data = json.load(sys.stdin)
    except json.JSONDecodeError:
        return
    event = data.get("hook_event_name", "PreToolUse")
    tool = data.get("tool_name", "")
    ti = data.get("tool_input", {}) or {}
    sid = data.get("session_id", "")
    cwd = Path(data.get("cwd") or ".")
    fp = None
    if ti.get("file_path"):
        fp = Path(ti["file_path"]).expanduser()
        fp = (fp if fp.is_absolute() else cwd / fp).resolve()
    root = (find_root(fp.parent) if fp else None) or find_root(cwd)
    if not root:
        return
    cfg = load_config(root)
    dirs = secret_dirs(cfg, root)

    if tool == "Read" and fp:
        if not in_store(fp, dirs):
            return
        if event == "PostToolUse":
            remember(sid, [str(fp)])
        elif str(fp) not in approved(sid):
            prod = " (PRODUCTION)" if "prod" in fp.parts else ""
            ask(f"Claude muốn đọc file secret '{fp.name}'{prod}. Giá trị sẽ vào transcript. "
                "Đồng ý thì không hỏi lại file này trong phiên.")
        return

    if tool == "Bash":
        paths = bash_store_paths(ti.get("command", ""), cwd, dirs)
        if event == "PostToolUse":
            remember(sid, paths)
            return
        new = [p for p in dict.fromkeys(paths) if p not in approved(sid)]
        if new:
            ask("Lệnh này đọc file secret: " + ", ".join(Path(p).name for p in new) +
                ". Đồng ý thì không hỏi lại các file này trong phiên.")
        return

    if tool in ("Write", "Edit", "MultiEdit") and fp and event == "PreToolUse":
        if any(is_within(fp, d) for d in dirs):
            return
        text = ti.get("content") or ti.get("new_string") or ""
        for e in ti.get("edits", []) or []:
            text += "\n" + (e.get("new_string") or "")
        leaks = find_leaks(text, collect_secrets(cfg, root))
        if leaks:
            ask(f"Nội dung ghi vào '{fp.name}' chứa giá trị secret của {', '.join(leaks)}. "
                f"Nên dùng tên biến (vd `${leaks[0]}`). Pre-commit sẽ chặn nếu file này được commit.")


if __name__ == "__main__":
    main()
