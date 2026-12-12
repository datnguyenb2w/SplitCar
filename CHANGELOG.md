# CHANGELOG

Quy ước: mỗi lần sửa ghi rõ **ai sửa** (Claude / ChatGPT / anh), **sửa gì**, **vì sao**, và **kết quả thử trên xe** nếu có. Mỗi lần chỉ một bên sửa.

## 0.1.0 (Claude, 2026-12-10)
- Bản đầu tiên: bong bóng trên màn hình CarPlay, chia đôi 2 app tuỳ chọn, dock (đổi app, đổi chỗ, tỉ lệ 50/50, 60/40, 40/60, kéo giãn / vừa khung, thu nhỏ).
- Phần host app lên CarPlay phát triển từ carplay-cast (Ethan Arbuckle, Apache 2.0).
- Hook: SpringBoard (phát hiện CarPlay), FBScene + SBSuspendedUnderLockManager (giữ app chạy khi khoá máy hoặc mở app khác), SBSceneView (chống crash xoay), SBDeviceApplicationSceneView (placeholder trên iPhone), BKSDisplayServicesSetScreenBlanked; Apps.xm ép hướng xoay trong app.
- Chưa thử trên máy thật.

## 0.2.0 (ChatGPT, 2026-12-11)
- ARCHS chỉ còn arm64 (đủ cho iPhone X).
- Comment lệnh vẽ placeholder trong SCAppSlot và lệnh gọi BKSDisplayServicesSetScreenBlanked(0) trong SCSplitWindow.
- Comment các %init của hook FBScene, SBSuspendedUnderLockManager, SBSceneView, SBDeviceApplicationSceneView, và MSHookFunction cho BKSDisplayServicesSetScreenBlanked. Ghi chú trong code: "Disabled for stability".
- Apps.xm vẫn được build, plist vẫn nạp vào UIKit.

## 0.2.1 (ChatGPT, 2026-12-11)
- Như 0.2.0, thêm: không build Apps.xm nữa (Makefile chỉ lấy SpringBoard.xm), bỏ com.apple.UIKit khỏi SplitCar.plist (tweak chỉ nạp vào SpringBoard).
- Không thay đổi gì ở SCAppPicker, SCSplitWindow.h, SCAppSlot.h, common.h.
- Lý do "stability" chưa được ghi lại; chưa có log/crash đi kèm.

## 0.2.2 (Claude, 2026-12-12)
- Bật lại các hook ChatGPT đã tắt, nhưng mỗi hook có công tắc riêng trong `/var/mobile/Library/Preferences/vn.splitcar.plist` (sửa bằng Filza, rồi respring):
  - `hookKeepAlive` (FBScene + SBSuspendedUnderLockManager): mặc định BẬT
  - `hookRotationGuard` (SBSceneView): mặc định BẬT
  - `hookPlaceholder` (SBDeviceApplicationSceneView + vẽ chữ trên iPhone): mặc định BẬT
  - `hookScreenBlank` (BKSDisplayServicesSetScreenBlanked): mặc định TẮT. Bản 0.1.0 có thể làm màn hình iPhone sáng lại sau khi tắt, cần xem lại trước khi bật.
- Bỏ hẳn lệnh `BKSDisplayServicesSetScreenBlanked(0)` khi tạo cửa sổ (đồng ý với ChatGPT: không nên tự làm sáng màn hình).
- Chế độ an toàn tự động: nếu SpringBoard khởi động 3 lần liên tiếp mà không chạy ổn được 60 giây, tweak tự đặt `safeMode = YES` và chỉ giữ hook phát hiện CarPlay. Muốn bật lại: sửa `safeMode` thành NO rồi respring. Lưu ý: tự respring 3 lần liền trong vòng 1 phút cũng sẽ kích hoạt chế độ này.
- Build lại Apps.xm và nạp vào UIKit (hook này chỉ hoạt động khi SpringBoard gửi lệnh xoay; bình thường chỉ gọi lại hàm gốc).
- Log khi khởi động ghi rõ hook nào đang bật: tìm `[SplitCar] Nap vao SpringBoard`.
