#!/usr/bin/env python3
"""PreToolUse hook (matcher: Write), soft mode: ask before scattering new .md files.

Active only inside a wskit workspace. Editing an existing .md file is always allowed;
creating a new one outside [markdown].allow and .workspace/ asks the user.
"""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "lib"))
from wskit_core import WS_DIR, find_root, is_within, load_config, match_any, md_allowlist  # noqa: E402


def ask(reason: str) -> None:
    print(json.dumps({"hookSpecificOutput": {
        "hookEventName": "PreToolUse",
        "permissionDecision": "ask",
        "permissionDecisionReason": reason,
    }}, ensure_ascii=False))
    sys.exit(0)


def main() -> None:
    try:
        data = json.load(sys.stdin)
    except json.JSONDecodeError:
        return
    if data.get("tool_name") != "Write":
        return
    raw = data.get("tool_input", {}).get("file_path", "")
    if not raw.lower().endswith(".md"):
        return
    cwd = Path(data.get("cwd") or ".")
    path = Path(raw) if Path(raw).is_absolute() else cwd / raw
    if path.exists():
        return
    root = find_root(path.parent) or find_root(cwd)
    if not root or not is_within(path, root):
        return
    cfg = load_config(root)
    if not cfg["markdown"].get("enforce", True):
        return
    rel = path.resolve().relative_to(root).as_posix()
    if match_any(rel, md_allowlist(cfg)):
        return
    ask(f"[wskit] Tạo file Markdown mới '{rel}' ngoài allowlist. "
        f"Plan/spec nên vào {WS_DIR}/plans/, ghi chú vào {WS_DIR}/notes/.")


if __name__ == "__main__":
    main()
