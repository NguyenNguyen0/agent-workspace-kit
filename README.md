# agent-workspace-kit

Bộ quy trình dùng lại được cho mọi project làm việc cùng AI agent (Claude Code, Codex), giải quyết hai vấn đề:

1. Agent rải file `.md` (plan, spec, báo cáo) khắp codebase.
2. Agent cần tài khoản test, token, SSH để debug, nhưng các giá trị đó không được lọt vào git.

Hỗ trợ ba kiểu workspace:

| Kiểu | Nhận diện | Kho secret | Chỉ dẫn workspace nằm ở |
|---|---|---|---|
| Repo đơn | root là git repo | `~/.config/dev-secrets/<tên>/` | `CLAUDE.local.md` (bị exclude) |
| Monorepo (Turborepo, Nx...) | giống repo đơn | giống repo đơn | giống repo đơn |
| Multi-repo | root không phải git, các thư mục con là repo | `<root>/.secrets/` | `<root>/CLAUDE.md`, `<root>/AGENTS.md` |

Nguyên tắc chung: secret và ghi chú cá nhân luôn nằm **ngoài working tree của git**, agent chỉ thấy **tên biến**, và nhiều lớp chặn độc lập để một lớp quên thì lớp khác bắt được.

## Cấu trúc repo

```
agent-workspace-kit/
├── install.sh                  # cài cho máy (gọi `wskit install-global`)
├── bin/wskit                   # CLI: init, sync, md, scan, precommit, doctor
├── lib/wskit_core.py           # thư viện chung cho CLI và hook (chỉ stdlib)
├── rules/agent-workspace.md    # rule chung, import vào ~/.claude/CLAUDE.md
├── hooks/
│   ├── claude/guard_md.py      # PreToolUse: chặn tạo .md ngoài allowlist
│   ├── claude/guard_secrets.py # PreToolUse: chặn ghi/in giá trị secret
│   └── git/pre-commit          # gọi `wskit precommit` (gitleaks + quét giá trị)
├── skills/
│   ├── wskit-init/             # agent thiết lập workspace mới
│   ├── wskit-hygiene/          # agent phân loại và dọn file .md
│   └── wskit-secrets/          # agent dùng secret đúng cách
├── templates/
│   ├── wskit.toml              # config workspace
│   ├── workspace-block.md      # khối chèn vào CLAUDE.md / CLAUDE.local.md
│   ├── gitignore.global        # khối chèn vào global gitignore
│   └── secrets/{README.md, agent.env}
└── tests/e2e.sh                # 57 test, chạy trong HOME giả
```

## Các lớp bảo vệ

| Lớp | Thành phần | Bắt được gì | Áp dụng cho |
|---|---|---|---|
| 1. Chỉ dẫn | `rules/` + khối Workspace | Agent biết không tạo .md, chỉ dùng tên biến | Claude Code, Codex |
| 2. Hook agent | `guard_md.py`, `guard_secrets.py` | Chặn ngay khi agent định ghi file/ghi giá trị secret/in biến | Claude Code |
| 3. Ignore | global gitignore + `.git/info/exclude` | File secret, `CLAUDE.local.md`, `.scratch/` không bị `git add` | Mọi công cụ |
| 4. Pre-commit | `wskit precommit` (+ gitleaks) | Giá trị secret đã bị chép vào file thường | Mọi công cụ, mọi người |
| 5. Rà soát | `wskit scan`, `wskit doctor`, `wskit md` | Rò rỉ cũ, cấu hình thiếu, .md tồn đọng | Chạy tay hoặc định kỳ |

Lớp 2 và 4 dùng cùng một danh sách giá trị secret, đọc từ kho secret và `env` của `.claude/settings.local.json`. Key khớp `public_keys` (`*_URL`, `*_USER`, `*_EMAIL`...) được coi là công khai.

## Cài đặt (một lần mỗi máy)

```fish
git clone git@github.com:NguyenNguyen0/agent-workspace-kit.git ~/dev/agent-workspace-kit
cd ~/dev/agent-workspace-kit
./install.sh
fish_add_path ~/.local/bin        # nếu install.sh báo chưa có trong PATH
paru -S gitleaks                  # khuyến nghị
```

`install.sh` làm các việc sau, chạy lại bao nhiêu lần cũng được:

- Symlink `~/.local/bin/wskit`.
- Thêm `@<kit>/rules/agent-workspace.md` vào `~/.claude/CLAUDE.md` (trong khối `wskit:begin/end`). Sửa rule trong repo là có hiệu lực ngay.
- Chép rule vào `~/.codex/AGENTS.md` nếu có `~/.codex` (Codex không hỗ trợ import, nên sửa rule xong chạy lại `./install.sh`).
- Symlink 3 skill vào `~/.claude/skills/`.
- Đăng ký 2 hook vào `~/.claude/settings.json` (backup bản cũ thành `settings.json.bak-wskit`).
- Đặt `core.excludesFile` (nếu chưa có) và thêm khối ignore.

Hook cài ở cấp user nhưng **chỉ hoạt động trong thư mục có `.wskit.toml`**, nên project chưa init không bị ảnh hưởng.

## Áp vào một project

```fish
cd ~/projects/codementor        # hoặc một repo đơn / monorepo
wskit init --dry-run            # xem trước
wskit init
$EDITOR <kho secret>/agent.env  # điền tài khoản test, token dev
wskit sync
wskit doctor
```

`wskit init` tự nhận mode, tạo `.wskit.toml`, kho secret (quyền 700, file 600), `.scratch/`, thêm file cá nhân vào `.git/info/exclude` của từng repo (không sửa `.gitignore` chung của team) và cài git pre-commit.

Repo dùng husky hoặc lefthook (`core.hooksPath`): `wskit` không ghi đè, chỉ nhắc bạn thêm dòng `wskit precommit` vào hook của công cụ đó.

Repo cá nhân muốn commit `.wskit.toml`: `wskit init --commit-config`.

### Kho secret

```
<kho>/
├── README.md
├── agent.env        # Claude được dùng tự động → `wskit sync` nạp vào .claude/settings.local.json
└── prod/*.env       # không tự nạp; agent chỉ `source` trong lệnh khi bạn cho phép
```

Sau `wskit sync`, mọi lệnh Bash của Claude Code có sẵn `$TEST_ADMIN_PASS`..., còn CLAUDE.md chỉ liệt kê **tên** biến. Biến mới có hiệu lực ở phiên Claude Code tiếp theo.

### Chuyển workspace CodeMentor hiện có

```fish
cd ~/projects/codementor
wskit init
mv .env.*.prod .secrets/prod/
mv *.pem ~/.ssh/; chmod 600 ~/.ssh/*.pem      # rồi khai báo Host codementor-ec2 trong ~/.ssh/config
wskit sync
wskit scan --history                          # quét cả lịch sử bằng gitleaks
wskit md                                      # liệt kê plan-*, deploy-*, eval-*... để dọn
```

Sau đó nhờ Claude: "dùng skill wskit-hygiene dọn các file md này". Skill sẽ phân loại giữ/gộp/chuyển/xoá và chờ bạn duyệt. Nếu muốn chuyển báo cáo sang Obsidian, đặt `[notes].vault` trong `.wskit.toml`.

Bài học trong `codementor-backend/content/` là nội dung sản phẩm, nên thêm `"codementor-backend/content/**"` vào `[markdown].allow`.

## Dùng hằng ngày

| Lệnh | Khi nào |
|---|---|
| `wskit md [--older-than 14] [--json]` | Cuối feature/sprint, xem .md tồn đọng |
| `wskit scan [--history]` | Trước khi public repo, hoặc nghi lộ secret |
| `wskit sync` | Sau khi sửa `agent.env` |
| `wskit doctor` | Sau khi clone máy mới, hoặc thấy hook không chạy |

## Tuỳ chỉnh

- **Allowlist Markdown, thư mục nháp, ngưỡng secret:** `.wskit.toml` của từng workspace.
- **Rule chung:** `rules/agent-workspace.md`.
- **Nội dung khối Workspace:** `templates/workspace-block.md`, rồi `wskit sync` ở từng workspace.
- **Tắt chặn .md tạm thời:** `[markdown] enforce = false`.

## Giới hạn

- Hook là lưới an toàn cho Claude Code, không phải sandbox. Agent có thể vô tình lách (vd đọc secret qua script Python). Lớp pre-commit và scan tồn tại vì lý do này.
- Codex không có hook tương đương, chỉ dựa vào rule + pre-commit.
- `wskit scan` chỉ bắt giá trị đã biết trong kho. Secret chưa đưa vào kho thì cần gitleaks.
- File bị ignore không theo repo khi clone sang máy khác. Backup kho secret bằng cách mã hoá (vd `age`, KeePassXC), không sync plaintext.
- Secret đã lộ lên GitHub: rotate trước, dọn lịch sử sau.

## Gỡ cài đặt

```fish
./install.sh --uninstall
```

Gỡ symlink, hook, khối rule, khối gitignore. Không xoá `.wskit.toml`, kho secret hay `.scratch/` của các workspace.

## Test

```fish
bash tests/e2e.sh     # chạy trong HOME tạm, không đụng cấu hình thật
```
