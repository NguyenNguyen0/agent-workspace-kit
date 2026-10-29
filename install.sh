#!/usr/bin/env bash
# Cài agent-workspace-kit cho máy hiện tại. Chạy lại an toàn (idempotent).
#   ./install.sh            cài
#   ./install.sh --uninstall
set -euo pipefail
KIT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

python3 - <<'PY' || { echo "Cần Python >= 3.11 (tomllib)"; exit 1; }
import sys; assert sys.version_info >= (3, 11)
PY

chmod +x "$KIT/bin/wskit" "$KIT/hooks/claude/"*.py "$KIT/hooks/git/pre-commit"
"$KIT/bin/wskit" install-global "$@"

case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) echo
     echo "~/.local/bin chưa có trong PATH. Với fish:  fish_add_path ~/.local/bin" ;;
esac
command -v gitleaks >/dev/null || echo "Khuyến nghị cài gitleaks:  paru -S gitleaks"
