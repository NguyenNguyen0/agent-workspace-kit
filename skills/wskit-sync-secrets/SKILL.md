---
name: wskit-sync-secrets
description: Dùng và lưu secret trong workspace wskit (.workspace/) - tài khoản test, token, mật khẩu DB, kết nối SSH/EC2. Dùng khi task cần secret, khi người dùng đưa secret trong chat, khi vừa đọc được secret lúc debug, hoặc khi nghi lộ secret.
---

# Secret trong workspace wskit

## Dùng
- Biến trong `agent.env` có sẵn trong mọi lệnh Bash: gọi thẳng `$TEN_BIEN`. Danh sách tên biến nằm trong khối Workspace của CLAUDE.md; xem tên biến mọi file: `wskit secret list`.
- Secret production: `source .workspace/secrets/prod/<file>.env && <lệnh>` trong cùng một lệnh.
- SSH: `ssh <alias> '<lệnh>'`, alias trong `~/.ssh/config`.
- Đọc file trong kho được phép, hook sẽ hỏi người dùng một lần mỗi phiên cho mỗi file. Ưu tiên dùng biến để khỏi đọc.

## Lưu để lần sau không phải đọc lại
Làm ngay khi có được secret mới (người dùng dán vào chat, tìm thấy trên server lúc debug...):
1. Đặt tên `<SERVICE>_<ENV>_<KIND>`, vd `CODEMENTOR_PROD_DB_PASS`, `TEST_ADMIN_PASS`.
2. Lưu, giá trị qua stdin (không để trong tham số):
   `printf %s '<giá-trị>' | wskit secret set KEY` → `agent.env`, dùng được ngay ở lệnh Bash tiếp theo.
   Secret production: thêm `--file prod/<service>.env`.
3. Host SSH/EC2: thêm khối `Host <alias>` (HostName, User, IdentityFile) vào `~/.ssh/config`; key chuyển vào `~/.ssh/` và `chmod 600`.
4. Thông tin không bí mật (IP, đường dẫn log, tên service, cách deploy) ghi vào `.workspace/notes/infra.md`.
5. Báo người dùng tên biến/alias vừa lưu, không nhắc lại giá trị.

## Không
- Chép giá trị vào code, test, docs, log, commit message, câu trả lời. Code đọc `process.env.X` / `os.environ["X"]`; `.env.example` để trống.

## Nghi lộ secret
Tìm trong repo bằng `git grep` (hoặc gitleaks nếu có), không in giá trị. Báo tên biến và file. Thứ tự: rotate → thay bằng tên biến → commit. Dọn lịch sử git chỉ khi người dùng quyết định (phải force-push).
