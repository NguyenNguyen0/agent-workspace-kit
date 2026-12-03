# agent-workspace-kit

- Không tạo file `.md` mới trong repo khi người dùng chưa yêu cầu. Workspace có `.workspace/`: plan/spec ghi vào `.workspace/plans/`, ghi chú lâu dài vào `.workspace/notes/`, nháp vào `.workspace/scratch/`.
- Không chép giá trị secret vào file trong repo, commit message hay câu trả lời; chỉ dùng tên biến. Cần thêm hoặc lưu secret: skill `wskit-sync-secrets`.
- Không `git add -A`/`.` khi chưa xem `git status`; không `--no-verify` trừ khi người dùng yêu cầu.
