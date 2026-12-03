---
name: wskit-hygiene
description: Dọn file Markdown bừa bộn (plan, spec, báo cáo, ghi chú do agent sinh ra) trong workspace wskit. Dùng khi người dùng nói "dọn file md", "codebase nhiều file plan quá", "rà tài liệu thừa", hoặc khi kết thúc một feature/sprint.
---

# Dọn Markdown trong workspace

## 1. Thu thập
Chạy `wskit md --json` tại root workspace. Mỗi mục có: đường dẫn, số ngày từ lần sửa cuối, trạng thái git (tracked/untracked/outside-git), kích thước.

Xem thêm plan cũ trong `.workspace/plans/` (`ls -lt`), plan đã xong thì gộp rồi xoá như bảng dưới.

Chỉ đọc nội dung những file cần để phân loại; với file lớn, đọc 40 dòng đầu.

## 2. Phân loại từng file vào một trong bốn nhóm

| Nhóm | Dấu hiệu | Hành động đề xuất |
|---|---|---|
| Giữ - chuyển vị trí | Kiến trúc, quyết định kỹ thuật, runbook deploy còn dùng | Chuyển vào `docs/architecture/`, `docs/adr/NNNN-<slug>.md`, `docs/runbooks/` của repo liên quan |
| Gộp rồi xoá | Plan/spec của feature đã merge (kể cả trong `.workspace/plans/`) | Tóm tắt 3-5 dòng vào ADR hoặc PR/ticket; xoá file |
| Chuyển ra ghi chú cá nhân | Báo cáo tiến độ, ghi chú học tập, nhật ký debug | Chuyển vào `.workspace/notes/` |
| Xoá | Nháp trùng lặp, output tạm, plan bỏ dở > 30 ngày | Xoá |

Dấu hiệu plan đã xong: có checklist đã tick hết, hoặc tên feature xuất hiện trong `git log --oneline -n 200` của repo.

## 3. Đề xuất, chờ duyệt
Trình bày một bảng: file | nhóm | đích đến | lý do một dòng. Không di chuyển hay xoá gì trước khi người dùng duyệt. Người dùng có thể duyệt một phần.

## 4. Thực hiện
- Dùng `git mv` cho file đã tracked, `mv` cho file chưa tracked.
- Khi chuyển vào ADR, dùng mẫu ngắn: Bối cảnh / Quyết định / Hệ quả.
- Xoá file tracked: `git rm`; không tự commit, để người dùng xem diff.
- Nếu một vị trí mới cần thành chỗ lưu lâu dài, đề xuất thêm pattern vào `[markdown].allow` của `.workspace/wskit.toml`.

## 5. Báo cáo
Một đoạn ngắn: đã chuyển/gộp/xoá bao nhiêu file, còn lại gì chờ quyết định. Chạy lại `wskit md` để xác nhận.
