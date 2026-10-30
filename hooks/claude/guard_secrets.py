#!/usr/bin/env python3
"""PreToolUse hook (matcher: Write|Edit|MultiEdit|Read|Bash): keep secrets in the secret store.

- Write/Edit/MultiEdit: deny when the new text contains a known secret value and
  the target file is not itself a secret file.
- Read: deny reading files inside the secret dirs (agents use env vars instead).
- Bash: deny commands that dump secret files or print secret variables.

Secret values come from the workspace's secret dirs (*.env files) and the env
block of .claude/settings.local.json. Best effort, not a sandbox.
"""
import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "lib"))
from wskit_core import (  # noqa: E402
    collect_secrets, find_leaks, find_root, is_within, load_config,
    secret_dirs, settings_local_path,
)

READ_VERBS = r"(cat|bat|less|more|head|tail|nl|sed|awk|grep|rg|strings|xxd|od|hexdump|base64|cp|scp|rsync|curl|tee)"


def deny(reason: str) -> None:
    print(json.dumps({"hookSpecificOutput": {
        "hookEventName": "PreToolUse",
        "permissionDecision": "deny",
        "permissionDecisionReason": "[wskit] " + reason,
    }}, ensure_ascii=False))
    sys.exit(0)


def is_secret_store(path: Path, root: Path, cfg: dict) -> bool:
    if path.resolve() == settings_local_path(root).resolve():
        return True
    return any(is_within(path, d) for d in secret_dirs(cfg, root))


def main() -> None:
    try:
        data = json.load(sys.stdin)
    except json.JSONDecodeError:
        return
    tool = data.get("tool_name", "")
    ti = data.get("tool_input", {}) or {}
    cwd = Path(data.get("cwd") or ".")
    root = find_root(cwd)
    if tool in ("Write", "Edit", "MultiEdit", "Read") and ti.get("file_path"):
        p = Path(ti["file_path"])
        p = p if p.is_absolute() else cwd / p
        root = find_root(p.parent) or root
    if not root:
        return
    cfg = load_config(root)

    if tool == "Read":
        p = Path(ti.get("file_path", ""))
        p = p if p.is_absolute() else cwd / p
        # Workspace tự cho phép agent đọc vài file cụ thể: [secrets].agent_readable (đường dẫn từ root)
        readable = {(root / f).resolve() for f in cfg["secrets"].get("agent_readable", [])}
        if p.resolve() in readable:
            return
        if is_secret_store(p, root, cfg) and not p.name.endswith((".example", ".md")):
            deny(f"Không đọc trực tiếp file secret '{p.name}'. Dùng biến môi trường "
                 "(đã nạp qua .claude/settings.local.json) hoặc `source` file trong lệnh Bash.")
        return

    if tool in ("Write", "Edit", "MultiEdit"):
        p = Path(ti.get("file_path", ""))
        p = p if p.is_absolute() else cwd / p
        if is_secret_store(p, root, cfg):
            return
        text = ti.get("content") or ti.get("new_string") or ""
        for e in ti.get("edits", []) or []:
            text += "\n" + (e.get("new_string") or "")
        leaks = find_leaks(text, collect_secrets(cfg, root))
        if leaks:
            deny(f"Nội dung ghi vào '{p.name}' chứa giá trị secret của {', '.join(leaks)}. "
                 "Chỉ tham chiếu bằng tên biến (vd `$" + leaks[0] + "` hoặc process.env." + leaks[0] + ").")
        return

    if tool == "Bash":
        cmd = ti.get("command", "")
        dirs = [str(d) for d in secret_dirs(cfg, root)]
        names = {Path(d).name for d in dirs}
        def mentions_store(s: str) -> bool:
            return any(d in s for d in dirs) or any(
                re.search(rf"(^|[\s/'\"=@]){re.escape(n)}/", s) for n in names)
        # Chỉ chặn khi CÙNG một đoạn lệnh vừa là động từ đọc vừa chạm kho.
        # `source .secrets/x.env && wrangler ... | tail` hợp lệ: tail không đọc kho.
        segments = re.split(r"[|;&()\n`]+", cmd)
        if any(re.match(rf"\s*(sudo\s+)?{READ_VERBS}\b", s) and mentions_store(s) for s in segments):
            deny("Lệnh này in hoặc sao chép nội dung kho secret. Dùng `source <file> && <lệnh>` "
                 "để nạp biến mà không in giá trị.")
        if re.search(r"(^|[|;&]\s*)(env|printenv|export\s+-p|set)\s*($|[|;&>])", cmd):
            deny("Không in toàn bộ biến môi trường. Kiểm tra một biến bằng `test -n \"$TEN_BIEN\" && echo set`.")
        keys = collect_secrets(cfg, root).keys()
        for k in keys:
            if re.search(rf"\b(echo|printf|print)\b[^|;&]*\$\{{?{re.escape(k)}\b", cmd):
                deny(f"Không in giá trị ${k}. Dùng biến trực tiếp trong lệnh cần nó.")


if __name__ == "__main__":
    main()
