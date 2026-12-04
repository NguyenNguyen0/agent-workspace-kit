# agent-workspace-kit

Repo chứa toàn bộ cấu hình Claude Code của tôi và công cụ đi kèm, cài một lần bằng `./install.sh`:

1. **Quy trình workspace:** agent có chỗ riêng cho plan, ghi chú, nháp, secret (`.workspace/`), không rải `.md` khắp codebase.
2. **Secret:** agent dùng được secret để debug (SSH/EC2, DB, API) mà secret không lọt lên git.
3. **DX của CLI (`claude/`):** status line, phím tắt, mod TUI (xem mục [Cấu hình Claude Code](#cấu-hình-claude-code)).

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

## Cấu hình Claude Code

Thư mục `claude/`, `install.sh` nối vào `~/.claude` (chạy lại bao nhiêu lần cũng được, gỡ bằng `--uninstall`):

| File | Nối vào | Làm gì |
|---|---|---|
| `claude/statusline.sh` | `~/.claude/statusline.sh` (symlink; bản cũ giữ ở `.bak-wskit`) | Dòng 1: `Sonnet 5.5/Medium` (model/effort) · thư mục · nhánh git `+staged ~sửa ?mới` · tài khoản. Dòng 2: `Ctx ██░░░░░░░░ 34% · ◷ 52m · 5h ██░░░░░░░░ 34% ↻ 2h50m · 7d ██░░░░░░░░ 46% ↻ 4d17h` (`◷` = phút còn lại trước khi prompt cache nguội; `↻` = thời gian đến lần reset hạn mức, chỉ có với gói Pro/Max). Dòng 3: cost · `session 1h27m` (thời gian cả phiên) · badge. Màu xanh/vàng/đỏ theo mức dùng. Tự làm mới mỗi 30 giây. Cần `jq`, `git` |
| `claude/keybindings.json` | gộp vào `~/.claude/keybindings.json` | `alt+z` = hoàn tác trong ô nhập, `ctrl+y` bỏ phím mặc định (chọn model mới hơn) để mod dùng làm lại |
| `claude/mods/tui-plus/` | cài qua marketplace `agent-workspace-kit` (đọc thẳng từ repo) | `ctrl+y` / `alt+y` làm lại; dải trên ô nhập (todo, file đã sửa, agent nền); `/panel` mở panel Session; `/redo`; toast khi lượt chạy ≥ 60 giây; ô context cạnh ô nhập |

Sửa mod xong: `/reload-plugins` trong Claude Code, không cần cài lại. Kiểm tra: `claude plugin validate claude/mods/tui-plus`, `claude plugin test claude/mods/tui-plus`.

Giới hạn:
- `◷`: CLI bản này không gửi `prompt_cache` cho status line, nên script suy ra từ transcript: thời điểm phản hồi cuối + TTL (1h nếu lần ghi cache gần nhất dùng tầng 1h, ngược lại 5m). Sai số bằng thời gian một phản hồi. Khi CLI gửi `prompt_cache` thì dùng giá trị đó.
- Chỉ dùng ký tự Unicode chuẩn (`⎇ █ ░ ✓ ◐ ○`), không cần Nerd Font, không emoji. Nếu font không có `⎇`, sửa trong `statusline.sh`.
- Panel Session dựng sidebar bên cạnh transcript chỉ ở chế độ toàn màn hình; ở chế độ thường nó mở ngay trong luồng chat. Ô context cạnh ô nhập cũng chỉ có ở toàn màn hình.
- Số dòng +/− của panel là số dòng trong `old_string`/`new_string` của các lần Edit/Write trong phiên, không phải `git diff`.
- `ctrl+z` không dùng được cho hoàn tác: Claude Code tạm dừng tiến trình trước khi mod hay keybinding nhận phím. Vì vậy hoàn tác là `alt+z`. `ctrl+_` cũng không dùng được trên nhiều terminal.
- Mod là phần mở rộng giao diện dùng tiếng Anh (lệnh, nhãn, toast), đúng quy ước của Claude Code.
- Redo mất khi gõ thêm, và con trỏ về vị trí lúc trước khi hoàn tác.
- Chưa làm toast "chờ duyệt quyền": mod API chưa có sự kiện cho việc này.

## Nhiều account Claude

Mỗi account một thư mục cấu hình (`CLAUDE_CONFIG_DIR`), chạy bằng lệnh `claude-<tên>`:

```fish
wskit profile add nguyen --dir ~/.claude   # account đang dùng: kho cấu hình chung, giữ mặc định của Claude
wskit profile add win                      # tạo ~/.claude-win, rồi chạy `claude-win` và /login
wskit profile list                         # lệnh, tên account đã đăng nhập, thư mục
wskit profile sync                         # nối lại symlink bị mất (doctor sẽ báo)
wskit profile rm win                       # gỡ lệnh và symlink, giữ nguyên đăng nhập và lịch sử
```

| Dùng chung (symlink về `~/.claude`) | Để riêng từng account |
|---|---|
| `settings.json` (hook, status line, quyền, model, plugin đang bật), `CLAUDE.md`, `keybindings.json`, `statusline.sh`, `skills/`, `plugins/cache`, `plugins/marketplaces`, `plugins/known_marketplaces.json` | `.credentials.json`, `.claude.json`, `projects/`, `sessions/`, `history.jsonl`, `plans/`, `file-history/`, `session-env/`, `shell-snapshots/`, `paste-cache/`, `stats-cache.json`, `telemetry/`, `state/`, `backups/`, `cache/`, `chrome/`, `ide/`, `plugins/data`, `plugins/installed_plugins.json`, cờ `.caveman-active` `.ponytail-active` |

- `install.sh` chạy lại thì nối lại lệnh và symlink cho mọi profile. File riêng đã có sẵn ở chỗ symlink được đổi tên `.bak-wskit`.
- Cài plugin: mã nguồn nằm trong `plugins/cache` dùng chung, nhưng danh sách đã cài (`installed_plugins.json`) do Claude ghi riêng từng account. Cài một plugin mới thì chạy `claude plugin install` ở từng account (không tải lại mã nguồn).
- Claude ghi lại một file chia sẻ (vd lưu `settings.json` từ `/config`) thì symlink trong profile bị thay bằng file riêng. `wskit doctor` báo, `wskit profile sync` nối lại và giữ bản riêng thành `.bak-wskit`.
- Plugin cần đăng nhập (vercel, supabase, cloudflare): mã nguồn dùng chung, token nằm trong `.credentials.json` nên mỗi account tự `/mcp` đăng nhập. Danh sách plugin đang bật là chung, vì `settings.json` dùng chung.
- Tên account trên status line lấy theo `CLAUDE_CONFIG_DIR`, nên luôn là account đang chạy. Cache và hạn mức 5h/7d cũng theo từng account.
- `claude-nguyen` cố ý không đặt `CLAUDE_CONFIG_DIR`: account mặc định lưu `.claude.json` ở `~/.claude.json`, đặt biến sẽ làm Claude tìm sai chỗ và coi như chưa đăng nhập.
- Không chuyển account giữa phiên: thư mục cấu hình cố định theo tiến trình. Hai phiên hai account chạy song song được.

Làm tiếp một phiên bằng account khác:

```fish
wskit session list nguyen 5          # 5 phiên gần nhất của account: id, giờ, thư mục, tiêu đề
wskit session pull <id> --to win     # chép phiên sang win; bỏ --to thì chép vào account đang chạy
```

`pull` chép (không symlink) transcript, thư mục phụ của phiên và checkpoint, rồi in lệnh `--resume <id> --fork-session` để mở tiếp. Bản ở đích đã khác thì không ghi đè, trừ khi thêm `--force` (bản cũ giữ ở `.bak-wskit`). Mở tiếp nghĩa là lịch sử phiên được gửi dưới account đích và tính vào hạn mức của account đó.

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
