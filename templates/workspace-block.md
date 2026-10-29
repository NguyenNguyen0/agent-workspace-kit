## Workspace {{name}} ({{mode_label}})

{{repo_section}}
### File Markdown
- Không tạo file `.md` mới nếu người dùng không yêu cầu. Plan, spec, phân tích: trình bày trong chat hoặc plan mode.
- Cần lưu tạm thì ghi vào `{{scratch}}/YYYY-MM-DD-<chu-de>.md` (bị ignore). Xong task thì đề xuất xoá hoặc chuyển nội dung đáng giữ vào ADR/runbook.
- Tài liệu lâu dài chỉ đặt ở các vị trí trong `[markdown].allow` của `.wskit.toml`.

### Secret
- Kho secret: `{{secrets_dir}}` (ngoài git). Không đọc, không in, không chép giá trị ra file khác.
- Biến có sẵn trong mọi lệnh Bash: {{agent_keys}}
- Secret khác, chỉ `source` trong lệnh khi thật sự cần: {{other_files}}
- Trong code, test, docs, script chỉ tham chiếu tên biến. `.env.example` để trống giá trị.
- Cần tài khoản hoặc secret mới: nhờ người dùng ghi vào kho rồi chạy `wskit sync`.
- SSH: dùng alias trong `~/.ssh/config`, không dùng đường dẫn file key.
