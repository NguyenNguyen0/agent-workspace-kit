# agent-workspace-kit

Quy trình dùng lại cho mọi project làm việc với Claude Code:

1. Agent có chỗ riêng cho plan, ghi chú, nháp, secret (`.workspace/`), không rải `.md` khắp codebase.
2. Agent dùng được secret để debug (SSH/EC2, DB, API) mà secret không lọt lên git.

Nguyên tắc: **lúc agent làm việc chỉ hỏi hoặc nhắc, chặn cứng đặt ở git** (pre-commit, pre-push).

## Bố cục workspace

```
<workspace>/
├── .workspace/              # bị git ignore
│   ├── wskit.toml           # cấu hình
│   ├── secrets/             # 700: agent.env (tự nạp), prod/*.env (source khi cần)
│   ├── notes/               # ghi chú lâu dài: infra, debug, quyết định
│   ├── plans/               # plan/spec của agent
│   ├── assets/              # tài liệu đầu vào, dữ liệu mẫu, backup
│   └── scratch/             # nháp
├── CLAUDE.md                # multi-repo: khối Workspace (root không phải git)
├── CLAUDE.local.md          # repo đơn/monorepo: khối Workspace (bị exclude)
└── <repo>/ ...
```

`wskit init` tự nhận kiểu: root là git repo → `single` (cả monorepo); root chứa nhiều repo con → `multi`.

## Các lớp

| Lớp | Thành phần | Hành vi |
|---|---|---|
| Chỉ dẫn | `rules/agent-workspace.md` (3 dòng, global) + khối Workspace (chỉ tên biến) | Agent biết để file ở đâu, dùng tên biến |
| Hook Claude Code | `guard_secrets.py` | Đọc file trong kho → **hỏi** một lần mỗi phiên cho mỗi file. Ghi giá trị secret vào file trong repo → hỏi. `source kho/x.env && lệnh` không hỏi |
| | `guard_md.py` | Tạo `.md` mới ngoài allowlist và `.workspace/` → hỏi |
| | `session_env.py` | Đầu phiên nạp `agent.env` vào mọi lệnh Bash qua `CLAUDE_ENV_FILE`. Biến thêm giữa phiên dùng được ngay |
| Git | `wskit precommit`, `wskit prepush` (+ gitleaks) | **Chặn** commit/push chứa giá trị secret hoặc file nhạy cảm |
| Rà soát | `wskit scan`, `wskit doctor`, `wskit md` | Rò rỉ cũ, cấu hình sai, `.md` tồn đọng |

Hook lỗi hoặc file hook mất (repo bị chuyển chỗ) thì bỏ qua, không chặn tool. `wskit doctor` báo đường dẫn hook hỏng.

## Cài đặt (một lần mỗi máy)

```fish
git clone git@github.com:NguyenNguyen0/agent-workspace-kit.git ~/dev/agent-workspace-kit
~/dev/agent-workspace-kit/install.sh      # chạy lại bao nhiêu lần cũng được
fish_add_path ~/.local/bin                # nếu được nhắc
paru -S gitleaks                          # khuyến nghị
```

Cài: lệnh `~/.local/bin/wskit`, import rule vào `~/.claude/CLAUDE.md`, 3 skill vào `~/.claude/skills/`, 4 hook vào `~/.claude/settings.json` (backup `settings.json.bak-wskit`), khối ignore trong global gitignore. Hook chỉ hoạt động trong workspace có `.workspace/wskit.toml`. Chuyển repo kit sang chỗ khác thì chạy lại `install.sh` từ chỗ mới.

## Dùng

```fish
cd ~/projects/codementor
wskit init                                         # workspace mới
wskit migrate --dry-run; and wskit migrate         # workspace bố cục cũ (.wskit.toml, .secrets, .scratch)
printf %s 'giá-trị' | wskit secret set TEST_ADMIN_PASS
printf %s 'giá-trị' | wskit secret set DB_PASS --file prod/backend.env
wskit secret list                                  # tên biến theo file, không in giá trị
wskit doctor
```

| Lệnh | Khi nào |
|---|---|
| `wskit secret set/list` | Thêm/sửa secret (agent dùng qua skill `wskit-sync-secrets`) |
| `wskit sync` | Sửa tay file trong kho, cập nhật danh sách tên biến trong khối Workspace |
| `wskit md [--older-than 14] [--json]` | Xem `.md` tồn đọng (skill `wskit-hygiene` dọn) |
| `wskit scan [--history]` | Trước khi public repo, hoặc nghi lộ secret |
| `wskit doctor` | Máy mới, hook không chạy, sau khi chuyển repo kit |

Repo dùng husky/lefthook (`core.hooksPath`): thêm `wskit precommit` và `wskit prepush "$@"` vào hook của công cụ đó.

## Skill

- `wskit-sync-secrets`: dùng secret, lưu secret mới (`wskit secret set`, `~/.ssh/config`, `.workspace/notes/infra.md`) để lần sau khỏi đọc lại, xử lý khi lộ.
- `wskit-init`: init hoặc migrate workspace.
- `wskit-hygiene`: phân loại và dọn `.md` thừa, plan cũ.

## Giới hạn

- Hook là lưới an toàn, không phải sandbox. Lớp git mới là chốt chặn.
- Secret Claude đã đọc nằm trong transcript (`~/.claude/projects/`) và đã gửi lên API. Vì vậy mặc định là hỏi.
- Trong repo đơn, kho secret nằm trong working tree (bị exclude). Thêm `.workspace` vào `.dockerignore` (`wskit doctor` nhắc khi repo có Dockerfile) và loại trừ nó khi `rsync` cả thư mục lúc deploy.
- `agent.env` được `source` bằng shell: giá trị có ký tự đặc biệt phải bọc `'...'` (`wskit secret set` tự làm).
- Kho secret không theo repo khi clone. Backup bằng mã hoá (`age`, KeePassXC), không sync plaintext.

## Gỡ cài đặt

```fish
./install.sh --uninstall
```

Gỡ lệnh, skill, hook, khối rule, khối gitignore. Không xoá `.workspace/` của các workspace.

## Test

```fish
bash tests/e2e.sh            # HOME tạm, không đụng cấu hình thật; VERBOSE=1 để xem lỗi
```
