#!/usr/bin/env python3
"""SessionStart hook: make agent.env available to every Bash command of the session.

Writes `set -a; . <store>/agent.env; set +a` into $CLAUDE_ENV_FILE. Claude Code runs
that file before each Bash command, so keys added later (`wskit secret set`) work
right away and no copy of the values is kept outside the secret store.
"""
import json
import os
import shlex
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "lib"))
from wskit_core import find_root, load_config, secret_dirs  # noqa: E402


def main() -> None:
    env_file = os.environ.get("CLAUDE_ENV_FILE")
    try:
        data = json.load(sys.stdin)
    except json.JSONDecodeError:
        data = {}
    root = find_root(data.get("cwd") or os.getcwd())
    if not env_file or not root:
        return
    cfg = load_config(root)
    agent = secret_dirs(cfg, root)[0] / cfg["secrets"].get("agent_env", "agent.env")
    q = shlex.quote(str(agent))
    with open(env_file, "a") as f:
        f.write(f"[ -f {q} ] && {{ set -a; . {q}; set +a; }}\n")


if __name__ == "__main__":
    main()
