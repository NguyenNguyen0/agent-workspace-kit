# Kho secret của workspace {{name}}

Quyền 700, nằm trong `.workspace/` (bị git ignore). Không sync plaintext lên cloud.

- `agent.env`: biến Claude dùng tự động (hook SessionStart nạp vào mọi lệnh Bash).
- `prod/*.env`: secret production, không tự nạp; `source prod/x.env && <lệnh>` khi cần.

Thêm/sửa: `printf %s 'giá-trị' | wskit secret set KEY [--file prod/x.env]`. Liệt kê: `wskit secret list`.
Lộ secret: rotate trước, dọn lịch sử git sau.
