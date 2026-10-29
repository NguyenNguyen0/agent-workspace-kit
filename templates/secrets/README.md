# Kho secret của workspace {{name}}

Thư mục này nằm ngoài mọi git repo và có quyền 700. Không commit, không sync plaintext lên cloud.

| File | Dùng cho | Claude truy cập thế nào |
|---|---|---|
| `agent.env` | Tài khoản test, URL API, token dev cho agent | `wskit sync` nạp vào `.claude/settings.local.json` → có sẵn trong mọi lệnh Bash |
| `prod/*.env` | Secret production | Không tự nạp. Chỉ `source prod/x.env && <lệnh>` khi bạn cho phép |

Sau khi sửa `agent.env`, chạy `wskit sync` để cập nhật env và danh sách biến trong CLAUDE.md.
Lộ secret: rotate (đổi mật khẩu/tạo key mới) trước, dọn lịch sử git sau.
