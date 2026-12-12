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

## 0.2.3 (Claude, 2026-12-12): Stability & Recovery, sửa theo review của ChatGPT
- **SC-001** (đồng ý): hook FBScene không còn `return` sớm. Khi iOS định đưa app đang chạy trên xe xuống nền, tweak sửa settings thành "tiền cảnh" rồi vẫn gọi hàm gốc kèm completion.
- **SC-002** (đồng ý): chế độ an toàn giờ tắt SplitCar hoàn toàn (không hook, không tạo cửa sổ trên xe).
- **SC-003** (đồng ý một phần): trước mỗi hook kiểm tra class, method và số tham số; thiếu thì bỏ qua và ghi log. Ghi type encoding vào log để đối chiếu. Đúng chữ ký đến từng kiểu dữ liệu thì chỉ kiểm chứng được trên máy thật.
- **SC-004** (đồng ý): Apps.xm không hook gì lúc app khởi động, chỉ cài hook xoay khi SpringBoard báo app đó được đưa lên xe.
- **SC-005** (đồng ý, nặng hơn đánh giá ban đầu): hook SBSceneView chỉ đổi hướng cho scene đang chạy trên xe. Bản cũ ảnh hưởng mọi app trên iPhone khi máy nằm ngửa.
- **SC-006** (đồng ý một phần): cửa sổ đếm crash rút còn 30 giây. Không phân biệt triệt để được respring tay và crash; đã ghi rõ trong HUONG-DAN.
- **SC-007** (đồng ý): GitHub Actions cố định Xcode 15.4, commit Theos, commit SDK.
- Bỏ hẳn hook BKSDisplayServicesSetScreenBlanked: bản 0.1.0 thực chất làm màn hình iPhone sáng lại sau 1 giây (trái quy tắc 7 trong AGENTS.md).
- Thêm log chi tiết `[window]` / `[slot]`: tạo, khởi động, layout, cập nhật scene, giải phóng.
- Cảnh báo trên màn hình xe nếu phát hiện CarBridge / CarPlayEnable / SidePlay đang cài.
- Không thêm tính năng giao diện mới. Chưa thử trên máy thật.

## 0.3.0~probe1 (Claude, 2026-12-12): gói thăm dò cho cách B
- Gói riêng `vn.splitcar.probe` (thư mục `probe/`), nạp vào process CarPlay và CarPlayTemplateUIHost. **Chỉ ghi log, không thay đổi giao diện.**
- Ghi danh sách thư viện đã nạp (kể cả CarBridge, nếu có), toàn bộ class/method/type encoding của DashBoard.framework và file chạy chính, và các method có từ khoá split/layout/sceneFrame/present/launch/background...
- Quan sát (gọi hàm gốc ngay, không đổi kết quả, chỉ hook khi encoding khớp): `-[DBDashboard handleEvent:]`, `sceneFrameForAppInfo:proxyAppInfo:`, `_launchAppWithInfo:forURL:`.
- File log: `/var/mobile/Library/Logs/SplitCar/probe-*.log` (nếu không ghi được: `/var/tmp/SplitCar/`).
- Hướng đi dựa trên mô tả công khai của dự án CarDuo (README); không dùng code của CarDuo, SidePlay2 hay CarBridge.
- Chưa thử trên máy thật.

### Sửa CI (Claude, 2026-12-12)
- GitHub Actions: đổi runner `macos-14` sang `macos-15` (GitHub đã ngừng hỗ trợ macos-14 từ 2/11/2026, job bị huỷ ngay), Xcode 16.4. Giữ nguyên commit Theos và SDK. Do ChatGPT phát hiện.

## 0.3.0~probe2 (Claude, 2026-12-12): Probe thụ động + CI, theo review của Bơ (ChatGPT)
- **SC-009** (đồng ý): bỏ hẳn 3 hook quan sát. Probe giờ chỉ đọc metadata Objective-C runtime, không hook, không gọi hàm nào của DashBoard. Binary không còn liên kết CydiaSubstrate. Mọi thao tác ghi log nằm trong `@try`: lỗi ghi (hết dung lượng, mất quyền) chỉ tắt log. Không ghi URL.
- **SC-010** (đồng ý một phần): không còn hook nên không còn phải kiểm tra ABI.
- **SC-013** (đồng ý): dump đầy đủ chỉ 1 lần cho mỗi phiên bản iOS (file mốc `.dumped-<probe>-<build>-<process>`); những lần cắm xe sau chỉ ghi vài dòng. Giữ tối đa 3 file log, mỗi file tối đa 8 MB. Muốn dump lại: xoá file `.dumped-*`.
- **SC-014** (đồng ý): GitHub Actions tách 2 job độc lập (goi chính lỗi không chặn Probe), mỗi gói một artifact riêng tên `<goi>-<version>-<commit>`, kèm file `.sha256`; log build in `dpkg-deb -I` / `-c`.
- Chưa thử trên máy thật.

## 0.2.4 (Claude, 2026-12-12): sửa tối thiểu cách A theo review của Bơ (ChatGPT)
- **SC-008** (đồng ý): hook FBScene chỉ *chuẩn bị* settings trong `@try`. Hàm gốc được gọi **đúng một lần**, ở ngoài `@try`, trong hai nhánh if/else loại trừ nhau. Chuẩn bị lỗi thì dùng settings gốc của iOS.
- **SC-011** (đồng ý một phần): mỗi lần SpringBoard khởi động, kể cả ở chế độ an toàn, gửi thông báo `vn.splitcar.reset` sau 3 giây. App đã bị ép hướng từ phiên trước sẽ bỏ ép và trở về hướng của thiết bị. Hook đã cài trong app vẫn còn đến khi app tắt, nhưng chỉ gọi hàm gốc. HUONG-DAN không còn ghi "tắt hoàn toàn".
- **SC-012** (đồng ý một phần, ưu tiên thấp): **để sau**. Phạm vi xoay chỉ trong process của chính app đang trên xe; sẽ xem lại nếu còn giữ cách A.
- Gốc nhánh: `claude/v0.3.0-probe2` (repo có cả gói chính và Probe).
- Chưa thử trên máy thật.
