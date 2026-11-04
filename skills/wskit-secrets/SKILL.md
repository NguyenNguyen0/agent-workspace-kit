---
name: wskit-secrets
description: Cách làm việc với tài khoản test, biến môi trường, SSH và secret trong workspace có .wskit.toml - đăng nhập test, gọi API, debug server, thêm secret mới, xử lý khi nghi lộ secret. Dùng khi task cần mật khẩu, token, kết nối EC2/server, hoặc người dùng hỏi về quản lý secret.
---

# Làm việc với secret

## Dùng secret
- Biến trong `agent.env` đã có sẵn trong mọi lệnh Bash (qua `.claude/settings.local.json`). Gọi trực tiếp:
  `curl -s -X POST "$APP_API_BASE_URL/auth/login" -d "{\"username\":\"$TEST_STUDENT_USER\",\"password\":\"$TEST_STUDENT_PASS\"}"`
- Xem có những biến nào: đọc khối "Workspace" trong CLAUDE.md (chỉ có tên biến).
- Secret prod: `source <kho>/prod/<file>.env && <lệnh>` trong cùng một lệnh, chỉ khi người dùng cho phép ở task hiện tại.
- Test tự động cần tài khoản: đọc từ `process.env.X` / `os.environ["X"]`, không hard-code; thêm key rỗng vào `.env.example`.
- SSH: `ssh <alias> '<lệnh>'`. Alias nằm trong `~/.ssh/config`.

## Không được
- `env`, `printenv`, `echo $SECRET`. Hook `guard_secrets` sẽ chặn; đừng tìm cách lách (base64, python -c, ghi ra file tạm).
- Đọc file trong kho secret được phép khi task cần, nhưng không chép giá trị ra chỗ khác.
- Đưa giá trị secret vào output cuối, commit message, log, ảnh chụp màn hình, file test fixture.

## Thêm secret hoặc tài khoản test mới
1. Bạn đề xuất tên biến theo convention `TEST_<ROLE>_USER` / `TEST_<ROLE>_PASS` / `<SERVICE>_API_KEY`.
2. Người dùng tự ghi giá trị vào `agent.env` (hoặc `prod/`). Bạn không tự sinh và ghi mật khẩu trừ khi được yêu cầu, và nếu sinh thì ghi thẳng vào file kho, không in ra.
3. Chạy `wskit sync`. Biến có hiệu lực ở phiên Claude Code tiếp theo.

## Nghi lộ secret
1. Chạy `wskit scan` (quét file tracked trong mọi repo; có gitleaks thì quét cả lịch sử).
2. Báo người dùng tên biến và file, không in giá trị.
3. Thứ tự xử lý: rotate secret → sửa file dùng tên biến → commit. Dọn lịch sử (`git filter-repo`) chỉ khi người dùng quyết định, vì phải force-push.
