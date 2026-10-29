# Quy tắc chung cho mọi workspace (agent-workspace-kit)

## File Markdown
- Không tạo file `.md` mới trừ khi người dùng yêu cầu rõ. Plan, spec, phân tích, tóm tắt: trình bày trong chat hoặc plan mode.
- Không tạo các file kiểu `PLAN.md`, `SUMMARY.md`, `NOTES.md`, `IMPLEMENTATION.md`, `REPORT.md` ở root repo.
- Nếu workspace có `.wskit.toml`: nháp chỉ ghi vào `scratch_dir` của nó; tài liệu lâu dài chỉ đặt ở đường dẫn trong `[markdown].allow`.
- Plan đã thực hiện xong không còn là tài liệu: chuyển phần đáng giữ vào commit message, PR, ticket hoặc một ADR ngắn, rồi đề xuất xoá file plan.
- Skill/plugin có đường dẫn lưu mặc định (vd `docs/superpowers/plans`) thì dùng `scratch_dir` thay thế.

## Secret
- Không đọc, in (`cat`, `echo`, `env`, `printenv`) hay chép giá trị secret vào bất kỳ file nào trong repo: code, test, docs, script, log, commit message.
- Chỉ tham chiếu bằng tên biến môi trường. Khi tạo `.env` cho service, chỉ cập nhật `.env.example` với giá trị rỗng.
- Kiểm tra biến có tồn tại bằng `test -n "$TEN_BIEN" && echo set`, không in giá trị.
- SSH dùng alias trong `~/.ssh/config`.
- Nếu phát hiện secret đã nằm trong file được track: dừng lại, báo người dùng, đề xuất rotate secret trước khi dọn lịch sử git.

## Git
- Không `git add -A` / `git add .` khi chưa xem `git status`; không dùng `git add -f` cho file bị ignore.
- Không tắt hay bỏ qua pre-commit hook (`--no-verify`) trừ khi người dùng yêu cầu.
