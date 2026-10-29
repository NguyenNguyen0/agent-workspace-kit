---
name: wskit-init
description: Thiết lập quy trình agent-workspace-kit cho một project mới hoặc project đang có (repo đơn, monorepo hoặc multi-repo có root không phải git). Dùng khi người dùng nói "setup wskit", "khởi tạo workspace cho agent", "áp quy trình secret/markdown cho project này".
---

# Khởi tạo workspace với wskit

## 1. Nhận diện loại workspace
Chạy `wskit init --dry-run` tại thư mục người dùng chỉ định và đọc kết quả:
- Root là git repo → `single` (áp dụng cho cả monorepo).
- Root không phải git, có thư mục con chứa `.git` → `multi`.
- Không có repo nào → hỏi người dùng có muốn `git init` không. Không tự chạy.

Nếu root `multi` có file rời đáng lo (`*.pem`, `.env*`, nhiều file `.md`), liệt kê cho người dùng trước khi init.

## 2. Hỏi trước khi chạy (một lần, gộp chung)
- Repo là của riêng người dùng hay dùng chung với team? (ảnh hưởng việc ignore bằng `.git/info/exclude` hay `.gitignore`; mặc định wskit dùng `.git/info/exclude`)
- Có nội dung sản phẩm viết bằng Markdown cần thêm vào allowlist không (bài học, blog, `content/`)?

## 3. Chạy
```
wskit init            # tự nhận mode
wskit init --mode multi --repos a,b,c   # khi cần chỉ định
```
Sau đó mở `.wskit.toml`, thêm pattern allowlist người dùng đã nêu.

## 4. Di chuyển secret có sẵn (cần người dùng duyệt từng mục)
- `.env.*.prod` → `<kho secret>/prod/` bằng `mv`, không đọc nội dung.
- `*.pem` → `~/.ssh/`, `chmod 600`, rồi đề xuất khối `Host` cho `~/.ssh/config` (người dùng tự điền HostName).
- Không mở các file này bằng Read; dùng `mv`/`chmod`.

## 5. Hoàn tất
- Nhờ người dùng điền `agent.env` (bạn không tự điền mật khẩu), rồi chạy `wskit sync`.
- Chạy `wskit doctor` và báo lại các mục ✗.
- Nếu repo dùng husky/lefthook, nhắc thêm dòng `wskit precommit` vào hook của công cụ đó.
