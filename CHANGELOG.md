# CHANGELOG

Quy ước: mỗi lần sửa ghi rõ **ai sửa** (Claude / ChatGPT / anh), **sửa gì**, **vì sao**, và **kết quả thử trên xe** nếu có. Mỗi lần chỉ một bên sửa.

## 0.1.0 (Claude, 2026-12-10)
- Bản đầu tiên: bong bóng trên màn hình CarPlay, chia đôi 2 app tuỳ chọn, dock (đổi app, đổi chỗ, tỉ lệ 50/50, 60/40, 40/60, kéo giãn / vừa khung, thu nhỏ).
- Phần host app lên CarPlay phát triển từ carplay-cast (Ethan Arbuckle, Apache 2.0).
- Hook: SpringBoard (phát hiện CarPlay), FBScene + SBSuspendedUnderLockManager (giữ app chạy khi khoá máy hoặc mở app khác), SBSceneView (chống crash xoay), SBDeviceApplicationSceneView (placeholder trên iPhone), BKSDisplayServicesSetScreenBlanked; Apps.xm ép hướng xoay trong app.
- Chưa thử trên máy thật.

## 0.2.1 (ChatGPT, 2026-12-11): chờ đưa mã nguồn lên
- Theo file .deb: bỏ các hook FBScene, SBSuspendedUnderLockManager, SBSceneView, SBDeviceApplicationSceneView, BKSDisplayServicesSetScreenBlanked và Apps.xm; plist chỉ nạp vào SpringBoard.
