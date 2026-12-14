# SplitCar

Tweak cá nhân chia đôi màn hình CarPlay, chọn 2 ứng dụng tuỳ ý. iPhone X · iOS 16.7.10 · Dopamine (rootless).

- Hướng dẫn dùng / cài / báo lỗi: [HUONG-DAN.md](HUONG-DAN.md)
- Lịch sử thay đổi: [CHANGELOG.md](CHANGELOG.md)
- File .deb: tab **Actions** → lần chạy mới nhất → **Artifacts**.

## Quy trình phối hợp (chi tiết: [AGENTS.md](AGENTS.md))
- **Claude**: viết và sửa code (đẩy lên nhánh `claude/...`), ghi CHANGELOG.
- **ChatGPT**: chỉ kiểm tra / review. Muốn sửa code phải hỏi ý anh trước.
- **Anh**: duyệt, merge, cài thử trên xe và báo kết quả (log `[SplitCar]`, file crash, ảnh chữ đỏ).
