---
name: wskit-init
description: Thiết lập agent-workspace-kit cho project (repo đơn, monorepo, hoặc multi-repo có root không phải git), hoặc chuyển workspace bố cục cũ (.wskit.toml) sang .workspace/. Dùng khi người dùng nói "setup wskit", "khởi tạo workspace cho agent", "migrate wskit".
---

# Khởi tạo workspace với wskit

1. Có `.wskit.toml` ở root → bố cục cũ: `wskit migrate --dry-run`, cho người dùng xem, rồi `wskit migrate`. Bỏ qua các bước dưới.
2. `wskit init --dry-run` tại thư mục người dùng chỉ định:
   - root là git repo → `single` (cả monorepo); root chứa nhiều repo con → `multi`;
   - không có repo nào → hỏi người dùng có `git init` không, không tự chạy.
3. Hỏi một lần: có thư mục Markdown nào là nội dung sản phẩm cần thêm vào `[markdown].allow` (vd `content/**`)?
4. `wskit init`, rồi thêm pattern vừa hỏi vào `.workspace/wskit.toml`.
5. Secret rời ở root (`.env.*`, `*.pem`): đề xuất từng mục, người dùng duyệt rồi mới chuyển: `.env*` → `.workspace/secrets/prod/`, `*.pem` → `~/.ssh/` (`chmod 600`) kèm khối `Host` cho `~/.ssh/config`.
6. Nhờ người dùng điền `.workspace/secrets/agent.env` hoặc dùng skill `wskit-sync-secrets`. Chạy `wskit doctor`, báo các mục ✗. Repo đơn có Dockerfile: đề xuất thêm `.workspace` vào `.dockerignore` (file của team, hỏi trước khi sửa). Repo dùng husky/lefthook: nhắc thêm `wskit precommit` và `wskit prepush` vào hook của công cụ đó.
