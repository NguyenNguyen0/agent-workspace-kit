"""Shared helpers for the wskit CLI and the Claude Code hooks.

Only the Python standard library is used (Python >= 3.11 for tomllib),
so hooks start fast and need no virtualenv.
"""
from __future__ import annotations

import os
import re
import shlex
import subprocess
import tomllib
from functools import lru_cache
from pathlib import Path

WS_DIR = ".workspace"                 # mọi thứ của agent: config, secrets, notes, plans, scratch
CONFIG_NAME = f"{WS_DIR}/wskit.toml"
LEGACY_CONFIG = ".wskit.toml"         # bố cục cũ, chuyển bằng `wskit migrate`
KIT_DIR = Path(__file__).resolve().parent.parent

DEFAULT_PUBLIC_KEYS = ["*_URL", "*_HOST", "*_PORT", "*_USER", "*_USERNAME", "*_EMAIL", "*_REGION"]
DEFAULT_IGNORE_DIRS = [
    ".git", "node_modules", ".venv", "venv", "__pycache__", "dist", "build",
    ".next", ".turbo", ".cache", "coverage", ".agents", ".claude", ".codegraph",
]


# ---------------------------------------------------------------- workspace
def find_root(start: str | os.PathLike | None) -> Path | None:
    """Walk up from `start` until a workspace root (new or legacy config) is found."""
    if not start:
        return None
    p = Path(start).expanduser().resolve()
    if p.is_file() or not p.exists():
        p = p.parent
    for d in [p, *p.parents]:
        if (d / CONFIG_NAME).is_file() or (d / LEGACY_CONFIG).is_file():
            return d
    return None


def config_path(root: Path) -> Path:
    new = root / CONFIG_NAME
    return new if new.is_file() or not (root / LEGACY_CONFIG).is_file() else root / LEGACY_CONFIG


def is_legacy(root: Path) -> bool:
    return config_path(root).name == LEGACY_CONFIG


@lru_cache(maxsize=8)
def load_config(root: Path) -> dict:
    with open(config_path(root), "rb") as f:
        cfg = tomllib.load(f)
    cfg.setdefault("workspace", {})
    cfg.setdefault("markdown", {})
    cfg.setdefault("secrets", {})
    return cfg


def resolve_path(p: str, root: Path) -> Path:
    path = Path(os.path.expanduser(p))
    return (path if path.is_absolute() else root / path).resolve()


def is_within(child: Path, parent: Path) -> bool:
    try:
        child.resolve().relative_to(parent.resolve())
        return True
    except ValueError:
        return False


def git_root_of(path: Path) -> Path | None:
    p = path.resolve()
    if not p.is_dir():
        p = p.parent
    for d in [p, *p.parents]:
        if (d / ".git").exists():
            return d
    return None


def workspace_repos(root: Path, cfg: dict) -> list[Path]:
    if (root / ".git").exists():
        return [root]
    names = cfg["workspace"].get("repos")
    if names:
        return [root / n for n in names if (root / n / ".git").exists()]
    return sorted(d for d in root.iterdir() if d.is_dir() and (d / ".git").exists())


# ---------------------------------------------------------------- globbing
@lru_cache(maxsize=256)
def _glob_regex(pattern: str) -> re.Pattern:
    """Translate a gitignore-like glob: ** = any dirs, * = within one segment."""
    i, out = 0, []
    while i < len(pattern):
        c = pattern[i]
        if pattern.startswith("**/", i):
            out.append(r"(?:.*/)?"); i += 3; continue
        if pattern.startswith("**", i):
            out.append(r".*"); i += 2; continue
        if c == "*":
            out.append(r"[^/]*")
        elif c == "?":
            out.append(r"[^/]")
        else:
            out.append(re.escape(c))
        i += 1
    return re.compile("^" + "".join(out) + "$")


def match_any(rel: str, patterns: list[str]) -> bool:
    rel = rel.replace(os.sep, "/")
    if rel.startswith("./"):
        rel = rel[2:]
    return any(_glob_regex(p).match(rel) for p in patterns)


# ---------------------------------------------------------------- markdown
def md_allowlist(cfg: dict) -> list[str]:
    extra = [f"{WS_DIR}/**"]
    if cfg["markdown"].get("scratch_dir"):  # bố cục cũ
        extra.append(cfg["markdown"]["scratch_dir"].strip("/") + "/**")
    return list(cfg["markdown"].get("allow", [])) + extra


def iter_markdown(root: Path, cfg: dict):
    ignore = set(cfg["markdown"].get("ignore_dirs", DEFAULT_IGNORE_DIRS))
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [d for d in dirnames if d not in ignore]
        for fn in filenames:
            if fn.lower().endswith(".md"):
                yield Path(dirpath) / fn


# ---------------------------------------------------------------- secrets
def secret_dirs(cfg: dict, root: Path) -> list[Path]:
    return [resolve_path(d, root) for d in cfg["secrets"].get("dirs", [f"{WS_DIR}/secrets"])]


def secret_files(cfg: dict, root: Path) -> list[Path]:
    files = []
    for d in secret_dirs(cfg, root):
        if not d.is_dir():
            continue
        for f in d.rglob("*"):
            name = f.name
            if f.is_file() and not name.endswith((".example", ".md")) and (
                name.endswith(".env") or ".env." in name or name.startswith(".env")
            ):
                files.append(f)
    return sorted(files)


def parse_env(path: Path) -> dict[str, str]:
    data: dict[str, str] = {}
    try:
        text = path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return data
    for line in text.splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        if line.startswith("export "):
            line = line[7:]
        k, v = line.split("=", 1)
        v = v.strip()
        if v[:1] in "\"'":
            try:
                v = "".join(shlex.split(v))  # giá trị do `wskit secret set` ghi (shlex.quote)
            except ValueError:
                v = v.strip("\"'")
        data[k.strip()] = v
    return data


def collect_secrets(cfg: dict, root: Path) -> dict[str, str]:
    """Map KEY -> value for every value that must never leave the secret store."""
    public = cfg["secrets"].get("public_keys", DEFAULT_PUBLIC_KEYS)
    min_len = int(cfg["secrets"].get("min_length", 8))
    found: dict[str, str] = {}
    sources = [parse_env(f) for f in secret_files(cfg, root)]
    for src in sources:
        for k, v in src.items():
            if isinstance(v, str) and len(v) >= min_len and not match_any(k, public):
                found[k] = v
    return found


def find_leaks(text: str, secrets: dict[str, str]) -> list[str]:
    return sorted(k for k, v in secrets.items() if v and v in text)


def run(cmd: list[str], cwd: Path | None = None) -> subprocess.CompletedProcess:
    return subprocess.run(cmd, cwd=cwd, capture_output=True, text=True)
