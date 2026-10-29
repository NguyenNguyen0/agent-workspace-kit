#!/usr/bin/env python3
"""PreToolUse hook (matcher: Write): stop agents from scattering new .md files.

Active only inside a workspace that has .wskit.toml. Editing or overwriting an
existing .md file is always allowed; only *creating* a new one outside the
allowlist in [markdown].allow (+ scratch_dir) is denied.
"""
import json
import sys
from datetime import date
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "lib"))
from wskit_core import find_root, is_within, load_config, match_any, md_allowlist  # noqa: E402


def deny(reason: str) -> None:
    print(json.dumps({"hookSpecificOutput": {
        "hookEventName": "PreToolUse",
        "permissionDecision": "deny",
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
    scratch = cfg["markdown"].get("scratch_dir", ".scratch").strip("/")
    suggestion = f"{scratch}/{date.today():%Y-%m-%d}-{path.stem}.md"
    deny(
        f"[wskit] Không tạo file Markdown mới ở '{rel}'. "
        f"Plan/spec/ghi chú tạm: trình bày trong chat hoặc ghi vào '{suggestion}'. "
        f"Tài liệu lâu dài chỉ đặt ở các đường dẫn trong [markdown].allow của {root / '.wskit.toml'}. "
        "Nếu người dùng yêu cầu rõ vị trí này, hãy nhờ họ thêm pattern vào allowlist."
    )


if __name__ == "__main__":
    main()
