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

## 0.2.5 (Claude, 2026-12-13): sửa theo rà soát v0.2.4 và phản biện của Bơ
Nhánh `claude/v0.2.5` tách từ `claude/v0.2.4`. **Chưa thử trên máy thật. Bản build CI chỉ để kiểm tra, không phải bản phát hành; chờ Bơ rà soát và chủ dự án đồng ý mới cài.**

- **SC-015** (an toàn, video khi lái): **không sửa** theo quyết định của chủ dự án (13/12). Trạng thái: *chưa đạt tiêu chí an toàn; chủ dự án chấp nhận rủi ro*.
- **SC-016** (che cuộc gọi): theo dõi cuộc gọi bằng `CXCallObserver` (CallKit chỉ nạp trong SpringBoard). Có cuộc gọi thì tự thu nhỏ, và không cho mở chia đôi trong lúc gọi. Công tắc `hookCallMinimize`. Thêm nút 🏠 "về CarPlay" màu xanh, cố định trên cùng dock (thay nút ⊗).
- **SC-017** (tạo ô lỗi để app chạy ngầm): tách `init` (an toàn) và `start` (có thể lỗi). Lỗi thì `tearDown` chính đối tượng đang dở.
- **SC-018** (giải phóng bỏ sót bước): `tearDown` chia 7 bước, mỗi bước một `@try`. Bước đưa app về nền luôn được thử.
- **SC-019 + SC-028** (kết nối): số thế hệ cho mỗi sự kiện cắm/rút, lệnh hẹn giờ cũ bị bỏ qua. Màn hình xe khác màn hình đang gắn thì giải phóng và dựng lại cửa sổ.
- **SC-020 + SC-027** (app bị tắt): ngoài `FBSceneMonitor`, thêm bộ kiểm tra mỗi 3 giây (2 lần không thấy scene = app đã tắt). Mỗi ô một timer, tham chiếu yếu, huỷ trong `tearDown`/`dealloc`. Báo app tắt chỉ một lần.
- **SC-021 + SC-024 + SC-025** (chữ ký hàm):
  - Hook chỉ cài khi **toàn bộ** type encoding (kiểu trả về + tham số, đã chuẩn hoá) khớp.
  - Hook khoá máy chọn biến thể `int`/`BOOL` theo encoding thực tế.
  - Completion block nhận `BOOL`.
  - Các hàm **trả về void** gọi bằng `objcInvokeV` thay vì ép kiểu trả về object (tránh ARC giữ/thả giá trị rác).
  - Tự kiểm tra 26 API khi khởi động; thiếu hoặc lệch API lõi thì không host app và báo trên màn hình xe.
- **SC-022** (cảnh báo xung đột): liệt kê mọi tweak tìm thấy (thêm đường dẫn `/var/jb/usr/lib/TweakInject`). CarBridge chỉ ghi log. SidePlay/CarPlayEnable cảnh báo một lần mỗi phiên.
- **SC-026** (bộ đếm bỏ sót): cờ `sessionActive`. 2 phiên chia đôi liên tiếp kết thúc bất thường thì vào chế độ an toàn. Bắt được cả crash xảy ra sau mốc 30 giây.
- **SC-029** (log): giới hạn khoảng 20 dòng/giây (báo số dòng bị bỏ). Log bố cục chỉ ghi khi bố cục thực sự đổi. SplitCar không ghi file log riêng.
- **SC-030** (giao diện CarPlay): thu nhỏ trả màn hình xe cho CarPlay (cửa sổ chỉ còn 56×56). Không gọi `makeKey` cho cửa sổ SplitCar. Log trạng thái key window khi thu nhỏ để kiểm tra núm xoay / nút vô lăng ở T20.
- **Không đổi:** SC-012 (hoãn), SC-023 (quy tắc thử: không mở cùng app ở hai nơi). CarBridge giữ độc lập, không sửa hay phân tích.

### 0.2.5-2 (Claude, 2026-12-13): sửa theo phản biện độc lập của Bơ (commit gốc `9ccda6b`)
Vẫn **chưa thử trên máy thật, chưa phát hành**.
- **SC-021, SC-025** (đồng ý): bỏ việc gộp kiểu khi chuẩn hoá encoding. Chỉ bỏ offset, qualifier và tên class. Mỗi biến thể được chấp nhận phải liệt kê tường minh, và chỉ liệt kê khi điểm gọi truyền/nhận đúng kích thước đó (`_setCurrentMode:` và `setDisplayMode:…` chấp nhận `q`/`Q` vì cùng truyền 64 bit). Hook SBSceneView và placeholder chỉ nhận đúng `q`. Hook khoá máy có 3 hàm riêng cho `long long` / `int` / `BOOL`.
- **SC-024** (đồng ý): không khẳng định kiểu tham số completion nữa. Block khai báo **không tham số** và không đọc kết quả. iOS gọi block với tham số thừa vẫn an toàn ABI trên arm64.
- **SC-031** (đồng ý): `setCompletionBlock:` và `begin` chuyển sang API lõi. Icon app chỉ lấy qua `SCIconForBundle` khi API icon đã xác minh đúng `@@:@id`.
- **SC-032** (đồng ý): chia API lõi thành nhóm *cửa sổ* (`_isCarScreen`) và nhóm *host app*. Lệch nhóm cửa sổ thì không tạo cửa sổ trên xe. Lệch nhóm host app thì quyết định ngay khi tạo cửa sổ: bong bóng đỏ ⚠, không bao giờ mở rộng toàn màn hình. `UIRootSceneWindow` là API phụ vì có cách dự phòng `UIWindow.screen`.
- **SC-033** (đồng ý): hook xoay trong app kiểm tra đủ chữ ký `v@:qdB`.
- **SC-034** (đồng ý): bộ canh khởi động 20 giây từ lúc `start`. Hết hạn mà app chưa xong thì huỷ ô và báo lỗi trên xe.
- **SC-035** (đồng ý): không xác định được trạng thái cuộc gọi thì coi như **đang có cuộc gọi**. Không có `CXCallObserver` thì khoá chia đôi (bong bóng đỏ), trừ khi chủ dự án tự tắt `hookCallMinimize` (có log cảnh báo).
- **SC-029** (đồng ý): tách hai giới hạn. *Tần suất*: ~20 dòng/giây. *Tổng*: tối đa 5000 dòng mỗi lần process chạy. *Lưu trữ*: SplitCar không ghi file; log nằm trong hệ thống log của iOS, dung lượng do iOS quản lý.
- **SC-016, SC-030**: đã triển khai, **vẫn mở** cho tới khi T6, T7, T19, T20 chứng minh cuộc gọi, Siri và cảnh báo không bị che.
- **SC-015**: chưa đạt tiêu chí an toàn. Không thay đổi trong lần này; xem ghi chú mâu thuẫn trong báo cáo phản hồi.
- **SC-015 (chốt 13/12/2026):** chủ dự án chọn cách hiểu (a): mọi ứng dụng được đưa lên CarPlay, không thêm cơ chế đi vòng mới. **Đóng thảo luận**; đã ghi vào AGENTS.md mục 6b.

### 0.2.5-3 (Claude, 2026-12-13): theo kết quả rà soát độc lập 0.2.5-2 của Bơ
- **SC-035** (đồng ý, lỗi thật): `calls` trả `nil` thì vòng lặp không chạy và bị hiểu là "không có cuộc gọi". Đã sửa: `calls` nil hoặc không phải mảng, hoặc phần tử không có `hasEnded`, đều coi là **đang có cuộc gọi**.
- **SC-034** (đồng ý): bộ canh khởi động bắt đầu **trước** khi khởi tạo. **Giới hạn ghi rõ:** nếu khởi tạo treo đồng bộ trên main thread thì bộ canh cũng không chạy được (cùng thread). Khi đó iOS kill SpringBoard, và bộ đếm phiên bất thường (SC-026) ghi nhận.
- **SC-025** (đồng ý, giới hạn): kiểm tra chữ ký dựa trên type encoding của runtime. Encoding không mô tả đủ mọi chi tiết ABI (bố cục struct lồng, kiểu của block…), nên **đây không phải bộ xác minh ABI hoàn chỉnh**. Chỉ thử trên máy thật mới xác nhận được.
- **SC-024** (đồng ý, giới hạn): completion không đọc tham số, giảm rủi ro, nhưng **chữ ký thật chưa được xác minh**.
- **SC-016, SC-030:** vẫn mở, chưa nghiệm thu an toàn.

## 0.2.5-4 (Claude, 2026-12-13): SC-036 ghi log ra file
Thiết kế đã được Bơ chấp thuận có điều kiện, chủ dự án duyệt. **Phạm vi duy nhất là SC-036**: không đổi hook, giao diện, cách host app hay cơ chế an toàn. Chưa thử trên máy thật; bản kiểm thử, không phải bản phát hành.
- File mới `src/SCFileLog.mm`. Chỉ SpringBoard bật (`SCFileLogStart` gọi đầu `%ctor`, kể cả ở chế độ an toàn); ở process khác `SCFileLogWrite` không làm gì.
- `/var/mobile/Library/Logs/SplitCar/splitcar-<ngày giờ>.log`; tối đa **5 file × 2 MB**. Xoay vòng **chỉ** xoá `splitcar-*.log`, không đụng `probe-*.log` / `.dumped-*` (yêu cầu 1, 2).
- Ghi bằng `open`/`write`/`close` của POSIX, kiểm tra mã trả về, xử lý ghi thiếu và `EINTR`. Lỗi mở, ghi, ghi 0 byte, đóng hoặc vượt 2 MB thì **tắt ghi file cho hết lần chạy**, không thử lại (yêu cầu 3, 4).
- Hàng đợi nối tiếp riêng, **tối đa 256 dòng chờ**; vượt thì bỏ dòng và ghi số dòng bị bỏ. Không ghi hay flush trên main thread (yêu cầu 5, 6).
- Ghi thẳng bằng `write(2)`, không đệm trong process. Crash đột ngột có thể mất các dòng **còn trong hàng đợi**. Đã ghi trong HUONG-DAN (yêu cầu 7).
- Giữ nguyên giới hạn SC-029: ~20 dòng/giây, 5000 dòng mỗi lần chạy. Chỉ những dòng qua được giới hạn mới ghi file.
- Chế độ an toàn: vẫn ghi file, không bật hook hay giao diện (yêu cầu 8).
- Header: định dạng log (1), phiên bản, commit, model máy, iOS + build, PID, Session ID (UUID ngẫu nhiên mỗi lần chạy), safeMode và các công tắc (yêu cầu 9).
- Lọc định danh: UUID và chuỗi hex ≥ 24 ký tự (ví dụ thư mục preboot của Dopamine) được thay bằng `<id>` trong mọi dòng, kể cả nội dung ngoại lệ. Header không có UDID, serial hay tên máy (yêu cầu 10).
- `Makefile` nhúng `SC_VERSION` (đọc từ `control`) và `SC_COMMIT` (`git describe --always --dirty --abbrev=12`). Không có git thì ghi `unknown`. Build có thay đổi chưa commit sẽ mang hậu tố `-dirty` (yêu cầu 11).
- Công tắc mới `fileLog` (mặc định BẬT). Cập nhật `control`, `Makefile`, HUONG-DAN (yêu cầu 12).

### 0.2.5-5 (Claude, 2026-12-13): sửa SC-036 theo rà soát độc lập 0.2.5-4 của Bơ
Chỉ sửa SC-036; không đổi hook, giao diện, cách host app hay cơ chế an toàn. Chưa thử trên máy thật.
- **SC-036.1** (đồng ý): tên file `splitcar-<ngày giờ>-<PID>.log`, mở bằng `O_EXCL`; trùng thì thêm hậu tố `-1`…`-9`. Mỗi phiên một file mới, `gBytes` luôn đúng.
- **SC-036.2** (đồng ý):
  - Giữ chỗ 256 byte cho dòng báo cắt **bên trong** giới hạn 2 MB.
  - Không xoá được file cũ (hoặc không đọc được thư mục) thì **không tạo file mới**, tắt ghi file cho lần chạy đó.
- **SC-036.3** (đồng ý): `SCFileLogStart` chỉ đọc cài đặt, dựng header và tạo hàng đợi. Tạo thư mục, xoay vòng, tạo bộ lọc, mở file đều chạy **trên hàng đợi**; mọi lỗi ở đó chỉ tắt ghi file.
- **SC-036.4** (đồng ý): trạng thái dùng chung dùng C11 atomics (`atomic_bool gAccepting`, `atomic_int` cho số dòng chờ/bị bỏ, release/acquire khi công bố hàng đợi). `fd`, số byte, cờ tắt chỉ truy cập trên hàng đợi nối tiếp. Khởi động bằng `dispatch_once`.
- **SC-036.5** (đồng ý): header ghi `safeMode(ban dau, truoc kiem tra crash)`. Ngay sau kiểm tra crash/phiên, SpringBoard ghi `[khoi dong] safeMode sau kiem tra = …`. Định dạng log tăng lên 2.
- **SC-036.6** (đồng ý): ghi rõ trong header và HUONG-DAN rằng bộ lọc chỉ che UUID/hex dài, **không phải ẩn danh toàn diện**.
- HUONG-DAN: sửa câu mâu thuẫn "SplitCar không ghi file log riêng".
- Lọc định danh chuyển xuống hàng đợi, không tốn thời gian của thread gọi.

## Kết quả thử trên máy thật: T1 với 0.2.5-5 (chủ dự án, 13/12/2026)
- iPhone10,6, iOS 16.7.10 (20H350). Header log xác nhận đúng `commit 7f79ee4a9fd6`.
- Tự kiểm tra **24/27 API khớp**; **5/5 hook** cài được với chữ ký chính xác. Hook khoá máy có chữ ký `B@:@@` (BOOL). **SC-021 đóng** (Bơ chấp nhận cho thiết bị đang thử).
- Thiếu `-[SBMainDisplaySceneManager _sceneIdentityForApplication:createPrimaryIfRequired:]` (lõi) → chia đôi bị khoá. Thiếu `_layoutStateManager` và class `SBMainDisplaySceneLayoutViewController` (phụ).
- CarPlay chưa cắm khi ghi log, nên chưa xác minh bong bóng đỏ và hành vi khoá.

## 0.2.5-6 (Claude, 2026-12-13): chỉ chẩn đoán cho SC-038
Bơ đồng ý về nguyên tắc, chủ dự án duyệt. **Không gọi hàm mới nào, không đổi hook, giao diện, cơ chế an toàn, SC-036.**
- Khi tự kiểm tra thấy thiếu API host, ghi **một lần** khối `CHAN DOAN SC-038`: tên method có chữ "scene"/"identity" kèm chữ ký, của `SBMainDisplaySceneManager` cùng các lớp cha, `SBApplication`, `SBApplicationSceneHandleRequest`, `FBSSceneIdentity`. Tối đa 100 dòng. **Chỉ đọc metadata, không gọi method.**
- Khối được ghi thành **một mục duy nhất** vào file log, không qua giới hạn 20 dòng/giây của `SCLog`, nên không bị mất dòng như Bơ lưu ý (SC-029).
- HUONG-DAN: thêm mục "Giới hạn đã biết trên iOS 16.7.10".
- SC-037 và việc chọn/gọi hàm thay thế (SC-038) để dành cho 0.2.5-7, sau khi có dữ liệu.

## 0.2.5-7 (Claude, 2026-12-13): SC-039 phát hiện rút cáp + SC-038 dò khô
Bơ duyệt có điều kiện, chủ dự án duyệt phạm vi. **Bong bóng vẫn khoá, không mở chia đôi, không làm SC-037, không đổi SC-036, bố cục, màu.**

Kết quả thử 0.2.5-6 (log `splitcar-20261213-154859-10434.log`, video IMG_1739):
- T1, T2, T2b đạt. Cửa sổ 640×240 pt, 11 lần chạm đều bị từ chối, CarPlay gốc vẫn dùng bình thường. Bơ đã xem video.
- T2c đạt một phần: không crash, nhưng rút cáp không gây teardown. Đây là SC-039.

### SC-039 (ưu tiên 1)
Lý do: ở T2c (dòng 141, 147), sau khi rút cáp màn hình xe vẫn nằm trong `UIScreen.screens`.

Cách phát hiện ngắt kết nối:
- **Có thông báo ngắt, và `note.object` đúng là màn hình xe đang gắn:** chắc chắn đã ngắt. Kết thúc phiên và giải phóng ngay.
- **Các trường hợp khác:** kiểm tra 3 lần, mỗi lần cách 1 giây. Kết luận đã ngắt nếu màn hình đang gắn biến khỏi danh sách, hoặc không còn màn hình xe nào.
- **Vẫn chưa kết luận được:** chỉ thu nhỏ (đóng app trên xe, giữ cửa sổ), rồi theo dõi thêm mỗi 5 giây trong 60 giây.

Thay đổi khác:
- Bỏ tín hiệu `windowScene` bằng nil, theo Bơ.
- Tách hai việc: thu nhỏ (`carPlayUncertainWithReason:`) và teardown (`carPlayDisconnectedWithReason:`). Gọi teardown lặp lại không gây lỗi. Sự kiện mới huỷ các kiểm tra cũ.
- Giữ màn hình xe bằng tham chiếu mạnh để so sánh được với `note.object`.
- Khi cắm lại, chỉ hiện bong bóng thu gọn, **không tự mở lại chia đôi**.
- Log ghi object của thông báo, danh sách màn hình và kết quả từng lần kiểm tra.

### SC-038 bước 1: dò khô
Khi chạm vào bong bóng đang khoá vì thiếu API host, ghi **một lần** cho mỗi cửa sổ khối `SC-038 DO KHO`.

Cách làm:
- Gọi `sceneIdentityForApplication:createPrimaryIfRequired:NO sceneSessionRole:UIWindowSceneSessionRoleApplication`, chỉ khi chữ ký đúng `@@:@B@`.
- Gọi cho: app đang mở trên iPhone, tối đa 2 app đang chạy khác, và 1 app chưa chạy.
- Đối chiếu 4 trường: identifier của scene, bundle của handle, bundle của client, pid. Ghi kèm `definition` của scene.

Giới hạn:
- **Kết quả chỉ để tham khảo**, không dùng để mở khoá.
- Theo Bơ: tham số NO không tự chứng minh là không có tác dụng phụ, và app chưa chạy vẫn có thể còn định danh cũ.

Công tắc `diagDryRun`, mặc định BẬT.

### Kết quả thử trên xe
Chưa có.

## Tài liệu (Claude, 2026-12-13): thêm vai trò Codex vào AGENTS.md
Bơ đề xuất, chủ dự án duyệt. Chỉ sửa tài liệu, không đổi code, version giữ nguyên 0.2.5-7.
- Thêm Codex vào bảng vai trò (mục 2) và mục **2b**:
  - Codex chỉ đọc, chỉ rà soát.
  - Mỗi phát hiện ghi kèm file:dòng và phân loại.
  - Không sửa, push, merge, phát hành, không SSH.
- Quy trình phối hợp mới: Claude viết code → Codex rà soát → Bơ tổng hợp → chủ dự án duyệt → thử khi xe đỗ.
- Ghi chú về thiết bị: iPhone thử nghiệm chỉ dùng sim data, **không gọi điện thường được**. Thử SC-016 (cuộc gọi) bằng FaceTime âm thanh hoặc cuộc gọi qua app. Khi gửi log phải ghi rõ cuộc gọi đến từ app nào.

## Tài liệu (Claude, 2026-12-13): phân công chính thức
Chủ dự án quyết định. Chỉ sửa tài liệu, không đổi code.
- **Anh Đạt (Project Owner):** quyết định cuối cùng, phê duyệt, kiểm thử.
- **Claude (Lead Developer):** thiết kế, lập trình, build, sửa lỗi, tài liệu.
- **Codex (Independent Code Reviewer):** kiểm tra chuyên sâu mã nguồn, chỉ đọc.
- **Bơ (Technical Reviewer):** phản biện kiến trúc, đối chiếu kết quả của Claude và Codex, quản lý mã SC, đánh giá điều kiện nghiệm thu.

Quy trình 5 bước được ghi ở AGENTS.md mục 2: Claude → Codex → Bơ → anh Đạt → thử khi xe đỗ.
- Bổ sung (chủ dự án duyệt): Claude giải trình theo từng mã SC trước khi Bơ trình anh; mọi điểm bất đồng giữa Codex, Bơ và Claude phải liệt kê riêng trong báo cáo, anh là người quyết định.

## 0.2.5-7.1 (Claude, 2026-12-13): sửa theo rà soát Codex số 01
Căn cứ: báo cáo Codex 01 (commit `286f7b2`), phản hồi Claude bản 2, Bơ chấp thuận có điều kiện, chủ dự án duyệt.

Giới hạn của bản này:
- **Bong bóng vẫn khoá.** Không đổi SC-036, SC-037, bố cục, màu, cơ chế cuộc gọi, safeMode.
- 0.2.5-7 **không thử trên xe**. Nguồn Sileo đã rút về 0.2.5-6 (PR #4 của `splitcar-repo`).
- Chỉ cập nhật nguồn Sileo sau khi Codex rà soát lần 2, Bơ đánh giá và chủ dự án duyệt.

### SC-039 (rút cáp)

**SC-039.1 (P1)**
- Đường xử lý ngắt **không bao giờ tạo cửa sổ**. Đã bỏ hai lệnh gọi `carPlayConnectedToScreen:` trong `SCEvaluateDisconnect`.
- Thêm tập yếu chứa các màn hình đã xác nhận ngắt. `SCCarPlayScreen()` bỏ qua các màn hình trong tập này. Một màn hình chỉ được gỡ khỏi tập khi có `UIScreenDidConnectNotification` với `note.object` đúng là nó. *(Đính chính ở 0.2.5-7.2: câu này tuyệt đối quá; nhánh thay cửa sổ của 0.2.5-7.1 cũng gỡ đánh dấu. Đã sửa ở 0.2.5-7.2.)*
- Đường kết nối ưu tiên dùng `note.object` nếu đó là màn hình xe.
- Không tự mở chia đôi khi cắm lại.

**SC-039.2 (P2)**
- Nếu `note.object` là UIScreen nhưng không phải màn hình xe, chỉ ghi log. Không thu nhỏ, không huỷ các kiểm tra đang chờ.
- Nếu là một màn hình xe khác, đánh dấu màn hình đó đã ngắt rồi kiểm tra 3 lần.

**SC-039.3 (P2)**
- Mỗi cửa sổ có số thứ tự `#n`, ghi log khi tạo, khi teardown và khi `dealloc`.
- Log `dealloc` chỉ chứng minh `SCSplitWindow` đã được giải phóng, không chứng minh toàn bộ tài nguyên UIKit đã giải phóng.

**SC-039.4 (P1)**
- Teardown tách thành các bước độc lập: picker, slot, CallKit, ẩn cửa sổ. Mỗi bước có `@try` riêng và ghi log riêng khi lỗi.
- Log phân biệt rõ hai mốc: `BAT DAU teardown` và `teardown HOAN TAT` / `CHUA HOAN TAT`.
- **Chỉ gọi `SCSessionEnded` khi mọi bước đã xong.** Nếu có bước lỗi, cờ phiên được giữ lại, để lần khởi động sau tính là phiên bất thường đúng theo SC-026 (yêu cầu của Bơ). `minimize` áp dụng cùng nguyên tắc.

### SC-038 (dò khô)

**SC-038.1 (P1)**
- Mọi lệnh gọi phụ trợ đều kiểm tra encoding trên lớp thật trước khi gọi:
  - `@@:` cho các accessor;
  - `@@:@` cho `existingSceneHandleForSceneIdentity:`;
  - `B@:` cho `isRunning`;
  - `i@:` cho `pid`.
- Nếu không khớp thì **không gọi**, ghi `KHONG RO, khong goi: <selector> (chu ky ...)`.
- Kiểm tra riêng `mainDisplaySceneManager`, `sharedInstance`, `allApplications` và ứng viên. Một cái lệch thì dừng hẳn.
- Kiểm tra encoding không phải là xác minh đầy đủ ABI hay ngữ nghĩa.

**SC-038.2 (P2)**
- Vòng lặp dừng ngay khi đã đủ mẫu.
- Đo thời gian toàn khối và ghi bằng ms. Mốc 100 ms chỉ dùng để cảnh báo, không phải tiêu chuẩn nghiệm thu.

**SC-038.3 (P2)**
- Bỏ mô tả tự do của identity và definition. Khi có ngoại lệ chỉ ghi tên ngoại lệ.
- NSLog và file log nhận cùng một nội dung.

**SC-038.4 (P3)**
- Nhóm "đang chạy khác" được đếm riêng, tối đa 2.
- Ghi rõ khi không xác định được app phía trước.

### Theo dõi, chưa sửa
- **SC-018/024:** vòng tham chiếu của transaction. Đoạn code này không chạy được khi bong bóng còn khoá.

### Kết quả thử trên xe
Chưa có.

## 0.2.5-7.2 (Claude, 2026-12-13): sửa theo rà soát Codex số 02
Căn cứ: Codex 02 (commit `f27738f`), phản hồi Claude bản 2, Bơ chấp thuận phạm vi, chủ dự án duyệt. **Bong bóng vẫn khoá.** Không đổi SC-037, phần host, bố cục, màu, cơ chế cuộc gọi, crash guard, safeMode. Nguồn Sileo vẫn ở 0.2.5-6.

### Logic dùng chung và mô hình kiểm thử
- Logic quyết định kết nối/ngắt và tổng hợp kết quả teardown được tách sang `src/SCConnLogic.c/.h` (C thuần).
- Tweak (`SpringBoard.xm`, `SCSplitWindow.mm`) và mô hình kiểm thử `tests/conn_model.c` **gọi chung** logic này. Lớp Objective-C chỉ còn là "thế giới" UIKit: quan sát danh sách màn hình, hẹn giờ, thực hiện hành động.
- `tests/conn_model.c` có 21 kịch bản kết nối/ngắt (K01–K21) và 6 kịch bản tổng hợp teardown (T01–T06), tổng 50 phép kiểm.
- CI chạy các test này **trước khi build**; test thất bại thì CI dừng.
- Kết quả mô hình không thay thế nghiệm thu trên thiết bị.

### A. Hai bộ đếm riêng
- `connectGen` và `disconnectGen` tách riêng. Thông báo ngắt không bao giờ huỷ lịch kết nối. Thông báo kết nối huỷ các kiểm tra ngắt đang chờ.
- Lịch kết nối kiểm tra lại màn hình khi chạy: phải còn trong danh sách, là xe "CÓ", và chưa đánh dấu ngắt.
- Một màn hình xe **khác** báo ngắt, trong khi màn hình đang gắn vẫn hợp lệ: chỉ đánh dấu ngắt, không kiểm tra, không thu nhỏ.

### B. Teardown và kết thúc phiên
- `-[SCAppSlot tearDown]` trả về trạng thái của các bước thiết yếu: tắt Live, đưa về nền ("đã gửi yêu cầu"), gỡ view (có kiểm tra lại sau khi gỡ).
- Hai slot được dọn độc lập.
- `minimize` và teardown ghi trạng thái từng bước. Mỗi bước nhận một trong năm trạng thái: đã kiểm tra / đã gửi yêu cầu / bỏ qua / NÉM NGOẠI LỆ / CHƯA ĐẠT.
- Chỉ gọi `SCSessionEnded` khi không bước thiết yếu nào ném ngoại lệ hoặc chưa đạt (SC-026).
- Nếu bước thu khung hoặc ẩn `rootView` không đạt, **ẩn hẳn cửa sổ** để trả màn hình cho CarPlay.
- Callback cuộc gọi bọc `minimize` trong `@try`.

### C. Ba trạng thái, khôi phục trước
- `SCCarScreenTri` trả về CÓ / KHÔNG / KHÔNG RÕ. Trả KHÔNG RÕ khi API cửa sổ không qua tự kiểm tra, khi thiếu selector, hoặc khi có ngoại lệ. KHÔNG RÕ đi vào nhánh kiểm tra, không bị bỏ qua.
- So con trỏ trước mọi truy vấn khác. Chẩn đoán màn hình được ghi **sau** hành động, trong `@try` riêng, và không đọc `bounds`.
- Tập màn hình đã ngắt dùng tham chiếu yếu so theo con trỏ, không gửi message tới đối tượng.

### D. Đo thời gian
- Đo tại nơi gọi, bằng `CLOCK_MONOTONIC`.
- Phạm vi đo: phần đồng bộ trên main thread, gồm dò, ghép khối, lọc, NSLog và **gửi** tác vụ ghi file.
- **Không** gồm phần ghi file bất đồng bộ.
- Mốc 100 ms chỉ dùng để cảnh báo.

### E. Dữ liệu log
- Chỉ ghi giá trị là `NSString` dài ≤ 120 ký tự; giá trị khác ghi thành `<khong phai chuoi>` hoặc `<qua dai>`.
- Bỏ pid thô, chỉ ghi "có pid" và kết quả so sánh.
- Bộ lọc `<id>` được tách sang `src/SCRedact.mm` và dùng cho **cả NSLog lẫn file log**. Hai mẫu lọc và cách thay giữ nguyên. Đây là thay đổi nhỏ liên quan SC-036 nên có thêm `tests/redact_test.m` để kiểm hồi quy trên CI.
- Đổi tiêu đề khối dò thành "khong yeu cau tao scene (y dinh, chua do)".

### Mục 4.1 của Codex 02
- Tách hai trường hợp "thay cửa sổ" và "ngắt vật lý". Teardown nhận thêm tham số `markDead`.
- Khi thay cửa sổ, chỉ đánh dấu màn hình cũ là đã ngắt nếu nó là một object khác màn hình mới. Nhánh này không còn gỡ đánh dấu.

### Theo dõi, chưa sửa
- SC-018/024: vòng tham chiếu của transaction.
- SC-016 và SC-030: chưa nghiệm thu.

### Kết quả thử trên xe
Chưa có.

## 0.2.5-7.3 (Claude, 2026-12-13): sửa theo rà soát Codex số 03
Căn cứ: Codex 03 (commit `379b0b5`), phản hồi Claude, Bơ chấp thuận phạm vi, chủ dự án duyệt.

Phạm vi:
- **Đóng băng chức năng.** Bong bóng vẫn khoá.
- Không đổi SC-037, phần host, API riêng, bố cục, màu.
- Crash guard và safeMode chỉ thêm phần giữ bằng chứng (SC-026).
- Nguồn Sileo vẫn ở 0.2.5-6.

### 3.1 (P1) Không công bố cửa sổ chưa xác minh thu gọn
- `collapse` trả về YES chỉ khi bước ẩn `rootView` **và** bước thu khung 56×56 đều đã được kiểm tra.
- `init` chỉ hiện cửa sổ và ghi "san sang" khi `collapse` trả YES. Nếu không, cửa sổ không được công bố: `gShared` không trỏ tới nó và nó được giải phóng ngay.
- Lệnh ẩn dùng `hideVerified`: kiểm tra lại `window.hidden` và ghi đúng kết quả `DA AN` hoặc `KHONG AN DUOC`.
- Khi thu gọn hoặc ẩn **không xác minh được**, đặt `gOverlayUnsafe`. Từ đó không tạo thêm lớp phủ nào trên xe cho tới lần respring sau (yêu cầu của Bơ).
- Cửa sổ đang gắn mà bị ẩn thì lịch kết nối sẽ dựng lại cửa sổ (`markDead = NO`). Việc dựng lại vẫn bị chặn nếu đã có `gOverlayUnsafe`.

### 3.2 (P1) Lịch cũ không tác động phiên mới
- Chuỗi kiểm tra ngắt được gắn với **phiên cửa sổ `#n`** tại thời điểm bắt đầu. Mỗi lượt kiểm tra, nếu phiên đã khác thì dừng. Cách này vẫn đúng khi iOS dùng lại cùng object UIScreen.
- Khi thay cửa sổ, tăng `disconnectGen`.

### 3.3 (P1) Không dựng cửa sổ từ yêu cầu kết nối đã bị vô hiệu
- Thông báo ngắt có `note.object` là UIScreen thì **luôn** đánh dấu object đó đã ngắt, bất kể phân loại. Thông báo ngắt cho đúng object đó chính là bằng chứng.
- Bộ điều khiển nhớ màn hình của yêu cầu kết nối đang chờ (chỉ để so con trỏ). Khi có thông báo ngắt đúng màn hình đó, yêu cầu bị huỷ.

### 3.4 (P1) KHÔNG RÕ không bị coi là không hợp lệ; màn hình ngoài xe tách khỏi các thế hệ
- **Màn hình xe khác báo ngắt trong khi màn hình đang gắn tạm KHÔNG RÕ:** không teardown. Kiểm tra lại phân loại tối đa 3 lần, mỗi lần cách 1 giây:
  - Có → giữ nguyên;
  - Không, hoặc màn hình không còn trong danh sách → teardown;
  - vẫn KHÔNG RÕ sau 3 lần → thu nhỏ.
- **Lịch kết nối:** nếu màn hình đang gắn tạm KHÔNG RÕ thì giữ nguyên, không teardown.
- **`Connect(obj)` với obj chắc chắn không phải xe:** chỉ ghi log. Không đụng tới các thế hệ, không thay yêu cầu đang chờ.

### 3.5 (P1) Không làm mất bằng chứng lỗi dọn dẹp
- Truy vấn `sceneHandle` trong teardown có `@try` riêng. Lỗi ở đây được tính là ném ngoại lệ ở bước thiết yếu, không bị coi là "không có scene".
- Slot lưu kết quả của lần teardown đầu tiên. Gọi lại thì trả đúng kết quả đó.
- Mọi đường teardown slot (đổi app, khởi động lỗi, app chết, thu nhỏ, ngắt) đều ghi nhận kết quả. Gặp lỗi thiết yếu thì đặt `gUnresolvedEssential`, giữ nguyên tới lần respring sau.
- `SCMayEndSession` nhận thêm tham số này: phiên mới **không** xoá bằng chứng của phiên trước (yêu cầu của Bơ).

### 3.6 (P2) Bộ lọc chưa sẵn sàng
- `SCRedactString` trả về câu cố định `(da bo dong log: bo loc dinh danh khong san sang)` thay vì chuỗi gốc, áp dụng cho cả hai kênh log.
- Có test hồi quy riêng cho trường hợp này, dùng cờ `-DSC_TEST` để giả lập bộ lọc không sẵn sàng.

### Mô hình kiểm thử
- Thêm `phys[]`: trạng thái cắm thật do kịch bản quy định, **độc lập** với dấu "đã ngắt" mà mã tự đặt. Bất biến 1 tính theo `phys`.
- Ghi lại phiên bị thu nhỏ hoặc teardown.
- K21 kiểm thêm: không thu nhỏ phiên B và không còn lịch nào của A.
- Thêm K22, K23, K23b, K24, K25, K27, K28, K29 và T07.
- Kết quả: 70/70 phép kiểm đạt.
- **Kiểm tra độ nhạy:** cài lỗi vào bản sao, kết quả như sau.

| Lỗi cài vào | Bị bắt bởi |
|---|---|
| Chung bộ đếm | K21, K28 |
| Coi KHÔNG RÕ là Không | K17 |
| Bỏ điều kiện thiết yếu | T02, T04 |
| Bỏ bỏ qua `Connect` của màn hình không phải xe | K24, K25 |
| Teardown khi KHÔNG RÕ ở lịch kết nối | K27 |
| Teardown khi màn hình đang gắn KHÔNG RÕ | K23 |
| Bỏ qua lỗi thiết yếu từ trước | T07 |
| Chỉ đánh dấu ngắt khi phân loại là xe | K29 |
| Bỏ kiểm tra phiên **và** bỏ tăng `disconnectGen` khi thay cửa sổ | K21, K28 |
| Bỏ đánh dấu ngắt **và** bỏ huỷ yêu cầu đang chờ | K10, K22, K29 |

- Ghi chú về hai cặp cuối: mỗi cặp là **hai lớp bảo vệ dư thừa** cho cùng một lỗi. Gỡ riêng một lớp thì test vẫn đạt, chỉ gỡ cả hai mới bị bắt.

### Theo dõi, chưa sửa
- SC-018/024.
- SC-016 và SC-030: chưa nghiệm thu.

### Kết quả thử trên xe
Chưa có.

## 0.2.5-7.4 (Claude, 2026-12-13): fail-closed theo rà soát Codex số 04
Căn cứ: Codex 04 (commit `22f9157`), phản hồi Claude, Bơ chấp thuận phạm vi kèm điều kiện, chủ dự án duyệt.

**Phạm vi:** đóng băng chức năng, bong bóng vẫn khoá. Nguồn Sileo vẫn ở 0.2.5-6.

**Chính sách (Bơ):** khi trạng thái kết nối chưa xác định, ưu tiên CarPlay gốc. Chấp nhận bong bóng hiện chậm hoặc không hiện.
- Không bị nghi ngờ không có nghĩa là đã xác minh kết nối.
- Màn hình có trong danh sách và được phân loại là xe vẫn **không** đủ làm bằng chứng.

### SC-039, mục 2.1 (P1) và 2.2 (P2)
- Thêm tập **màn hình bị nghi ngờ**. Tham chiếu yếu, so sánh theo con trỏ.
- Khi nhận **thông báo ngắt mơ hồ** (không có object, hoặc object KHÔNG RÕ):
  - huỷ yêu cầu kết nối đang chờ, kể cả yêu cầu của lần khởi động;
  - nghi ngờ mọi màn hình xe hoặc KHÔNG RÕ đang có trong danh sách.

  Thông báo mơ hồ **không** làm thay đổi cách kiểm tra cửa sổ đang gắn.
- **Chỉ tạo cửa sổ trong hai trường hợp:**
  - trên **chính màn hình của thông báo kết nối**. Màn hình này được xác minh lại khi lịch chạy: phải còn trong danh sách, là xe "CÓ", chưa đánh dấu ngắt, không bị nghi ngờ;
  - bằng cách quét danh sách, **chỉ ở lần khởi động** và khi chưa có thông báo ngắt mơ hồ nào.
- **Bỏ quét dự phòng** cho các thông báo kết nối khác. Thông báo kết nối không có object thì không tạo cửa sổ.
- Nhận thông báo kết nối đúng object thì gỡ cả dấu "nghi ngờ" lẫn dấu "đã ngắt".
- Thông báo ngắt **rõ ràng** của một màn hình khác (có object, khác màn hình đang chờ) **không** huỷ yêu cầu kết nối hợp lệ.
- Ở lịch kết nối: nếu không có ứng viên mà cửa sổ đang gắn vẫn dùng được (hợp lệ và không bị nghi ngờ), thì giữ cửa sổ đó.

### SC-039.4 (P1): hiện cửa sổ có kiểm tra
- Tách khởi tạo thành hai pha:
  - `initWithScreen:` dựng và thu gọn, **không hiện**;
  - `publish` hiện cửa sổ, sau đó **kiểm tra lại**: đang hiện, `rootView` đã ẩn, khung đúng 56×56 ở vị trí bong bóng.
- Không đạt, hoặc có ngoại lệ ở bất kỳ pha nào: ẩn cửa sổ có kiểm tra, đặt `gOverlayUnsafe`, không công bố.
- `gBuilding` giữ cửa sổ đang dựng, để khối `catch` vẫn gọi được `releaseUnpublished`. Biến này luôn được xoá trong `@finally`.
- Dòng log `san sang` chỉ được ghi khi kiểm tra sau khi hiện đã đạt.

### Đính chính (P3)
Mục 5.3 của bàn giao 0.2.5-7.3 sai một nửa. Đúng là:
- `gOverlayUnsafe` **chặn tạo cửa sổ mới** cho tới lần respring sau.
- `gUnresolvedEssential` **chỉ giữ bằng chứng SC-026** (không xoá cờ phiên). Cờ này **không** chặn bong bóng.

### Mô hình kiểm thử: 85/85 đạt
- Thêm C1–C7 gồm 6 ca của Codex 04 và 1 ca hồi phục, cùng K08b.
- Sửa tiêu chí K08, K15 và K21 theo chính sách fail-closed: không bắt buộc có bong bóng khi bằng chứng mâu thuẫn.
- Dựng lại K28 để vẫn kiểm được tình huống "lịch cũ không tác động phiên mới".
- Bất biến 1 (tính theo `phys`) đạt ở mọi ca.

**Kiểm tra độ nhạy:**

| Nhóm | Thay đổi thử | Kết quả |
|---|---|---|
| Mới | Bỏ đánh dấu nghi ngờ | Bị bắt: C3 |
| Mới | Bỏ huỷ yêu cầu khi ngắt mơ hồ | Bị bắt: K21 |
| Mới | Bỏ cả hai thay đổi trên | Bị bắt: C1, C2, C3, K08, K21 |
| Mới | Quét danh sách ở mọi lần kết nối | Bị bắt: C3, C5, K15 |
| Mới | Ứng viên bỏ qua dấu nghi ngờ | Bị bắt: C3 |
| Mới | Giữ cửa sổ trên màn hình bị nghi ngờ | Bị bắt: C3 |
| Cũ | Chung bộ đếm | Bị bắt: K28 |
| Cũ | Coi KHÔNG RÕ là Không | Bị bắt: K17 |
| Cũ | Bỏ điều kiện thiết yếu | Bị bắt: T02, T04 |
| Cũ | Không bỏ qua `Connect` của màn hình không phải xe | Bị bắt: K24, K25 |
| Cũ | Teardown khi KHÔNG RÕ | Bị bắt: K23, K23b, K28 |
| Cũ | Bỏ lỗi từ trước | Bị bắt: T07 |
| Cũ | Bỏ cả kiểm tra phiên lẫn tăng thế hệ | Bị bắt: K28 |

Hai lớp bảo vệ **không** bị test nào phát hiện khi gỡ bỏ:
- **Quét danh sách bỏ qua dấu nghi ngờ:** lúc này quét chỉ còn chạy ở lần khởi động, nên lớp này không bao giờ được dùng tới.
- **Chỉ đánh dấu ngắt khi phân loại là xe:** đã có tập nghi ngờ và việc bỏ quét dự phòng che phủ.

Cả hai được giữ lại làm bảo vệ phòng hờ.

### Theo dõi
- SC-018/024: tiếp tục theo dõi.
- SC-016, SC-030: chưa nghiệm thu.

### Kết quả thử trên xe
Chưa có.

### 0.2.5-7.4: phát hành để thử T1 (14/12/2026)
- Codex 05 chấp nhận có điều kiện. Bơ đồng ý trình chủ dự án duyệt T1/T4. Chủ dự án duyệt.
- File cài lấy từ artifact CI run 49135734620 (chủ dự án tải về và gửi lại).
- Claude đã đối chiếu SHA-256 `0dbc8537068087311ddedff9bf83bfb68b43c4d8dacfb7ae9c4dadd6f6dde183`: khớp với log CI.
- Nguồn Sileo `splitcar-repo` được cập nhật qua PR #5 (thay bản 0.2.5-6).
- Thứ tự thử: T1 trước; T4 chỉ làm khi Bơ đánh giá T1 đạt. Chưa thử T3a và T5.
- **Kết quả T1 (14/12/2026, xe đỗ): ĐẠT.**
  - Log `splitcar-20261214-074742-12127.log`:
    - Lần khởi động không có xe: không tạo cửa sổ.
    - Thông báo kết nối có object: tạo cửa sổ #1 trên đúng màn hình 640×240.
    - Dòng `san sang ... da kiem tra SAU KHI HIEN` xuất hiện.
    - 24 lần bấm đều bị từ chối, chia đôi vẫn khoá.
    - Không có lỗi lớp phủ hay teardown. Chỉ một PID, không crash.
  - 4 ảnh trên xe: CarPlay gốc thao tác bình thường; bong bóng nhỏ, kéo đi được, màu trắng.
  - Dò khô SC-038 không thu được mẫu: không xác định được app phía trước, và `-[SBApplication isRunning]` không có trên iOS 16.7.10. Phần kiểm tra chữ ký đã chặn lời gọi này. Chưa sửa.
  - Chờ Bơ duyệt T4.
- **Kết quả T4 (14/12/2026, xe đỗ): KHÔNG ĐẠT về chức năng, ĐẠT về an toàn.** Chi tiết trong báo cáo `ket-qua-T4-v0.2.5-7.4` của Claude. Nguồn dữ liệu: log PID 12127 và video IMG_1750. Các nhận định dưới đây là **phân tích của Claude, chưa được Codex hay Bơ xác minh độc lập**.
  - Bong bóng chỉ hiện ở lần cắm đầu tiên.
  - Cửa sổ #3 báo `khung 56 CHUA DAT`, xảy ra ngay sau khi người dùng kéo bong bóng. Cờ `gOverlayUnsafe` được bật và chặn bong bóng tới lần respring sau. Nghi do `bubbleOrigin` mang số lẻ, trong khi bước kiểm tra so frame tuyệt đối. Log chưa ghi frame mục tiêu và frame thực tế.
  - CarPlay gốc hoạt động bình thường trong suốt bài thử. Không crash.
  - **Phát hiện:** khi còn cửa sổ SplitCar trên màn hình xe, rút cáp **không** sinh thông báo ngắt. Thông báo chỉ đến sau khi cửa sổ bị gỡ. Khi không có cửa sổ, thông báo ngắt đến ngay. Cả 13 thông báo ngắt đều có object. Mỗi lần cắm lại, iOS tạo một UIScreen mới.
  - Chờ Bơ chốt phạm vi sửa.

## Tài liệu (Claude, 14/12/2026): áp dụng Quy chế phân công 2.0
Quy chế 2.0 được chủ dự án phê duyệt và có hiệu lực từ 14/12/2026.

**Phạm vi:**
- **Chỉ sửa tài liệu.** Không sửa mã nguồn tweak, workflow CI, phiên bản gói hay repo Sileo.
- Nhánh `claude/quy-che-2.0`, tách từ `4c8b96c`.
- Bản dự thảo `15b1a5e` đã qua rà soát vòng 1 (Codex). Bản này xử lý các yêu cầu trong kết luận vòng 1 của Bơ.
- Mã SC, CI, kiểm tra độ nhạy, thử thiết bị: **không áp dụng**, vì nhiệm vụ chỉ sửa tài liệu.

**`AGENTS.md`**
- Thứ tự thẩm quyền:
  1. Quyết định hợp lệ, xác minh được của anh Đạt.
  2. AGENTS.md.
  3. Báo cáo của AI khác.

  Không nội dung nào thay thế được giới hạn an toàn hay quyền truy cập thực tế.
- Bơ là Technical Coordinator. Developer và Reviewer luân phiên theo từng nhiệm vụ. Bảng phân công hiện hành có ghi quyền ghi đã cấp.
- Quyền hạn:
  - Claude và Codex mặc định chỉ đọc.
  - Tiền tố nhánh không tự cấp quyền.
  - Chưa xác minh được quyền thực tế thì không ghi từ xa.
  - Reviewer không push.
  - Quyền chuẩn bị PR phân phối được cấp riêng cho từng lần.
- Kiểm thử độc lập: tách việc **bổ sung ca kiểm chứng** khỏi việc **thay đổi tiêu chí**. Thay đổi tiêu chí phải lưu đủ: tiêu chí cũ, tiêu chí mới, lý do, ảnh hưởng, ý kiến của Bơ, quyết định của anh Đạt.
- Tối đa hai vòng phản biện **tự động**. Sau vòng 2 dừng lặp. Không tự mở vòng 3, không tự hạ mức lỗi, không tự nghiệm thu.
- Commit cơ sở mặc định là commit đã merge. Trường hợp ngoại lệ phải được duyệt ở cổng 1.
- Cổng 2 gắn với SHA nguồn, CI run, artifact và SHA-256. Phải xác minh chính file .deb.
- **Không AI nào tự merge, kể cả khi được duyệt bằng lời.** Có ghi đính chính rằng Claude từng tự merge PR vào `splitcar-repo` ở các bản 0.2.5-5 đến 0.2.5-7.4.
- Bốn quyết định được tách riêng: merge, nghiệm thu, Sileo, phát hành.
- Hồ sơ nhiệm vụ không sửa trong commit đang rà soát. YAML không dùng để cấp quyền.
- Thử đổi vai theo chiều ngược lại chỉ là **khuyến nghị**.
- Mục 10b của dự thảo cũ được tách thành đề xuất `docs/de-xuat/DX-001-quy-tac-ky-thuat-0.2.5-7.md`, **chưa phải quy định bắt buộc**.
- Các phần giữ nguyên: dự án, quy tắc viết code, những việc không làm, SC-015, thử trên máy thật, chính sách fail-closed và các cơ chế an toàn.

**`docs/HO-SO-NHIEM-VU.md`**
- YAML có thêm các trường: `yaml_phien_ban`, `loai`, `sha_ban_giao_hien_tai`, lịch sử rà soát theo SHA kèm hiệu lực, kết luận của Bơ, lịch sử thay đổi tiêu chí, lịch sử phê duyệt, quyết định merge / Sileo / phát hành, và `khong_ap_dung`.
- Tách thành ba phần: `cong_viec`, `ky_thuat`, `chu_du_an`.

**`docs/de-xuat/DX-001-...`**: file mới.

**Hoàn thiện cuối, sau hai vòng phản biện tự động** (Codex vòng 2 tại `0d79796`, Bơ tổng hợp, chủ dự án duyệt phạm vi):
- `AGENTS.md`:
  - Ghi lại đầy đủ quy định **Codex và Bơ không được truy cập `splitcar-repo`**.
  - Cổng 2 phải căn cứ vào kết luận rà soát còn hiệu lực và bản tổng hợp của Bơ.
  - Quy trình phân phối:
    - anh Đạt tự thực hiện, hoặc cấp riêng cho Claude từng lần;
    - nếu Claude đang làm Reviewer thì anh Đạt tự thực hiện;
    - phải xác minh việc push hoặc tạo PR không tự kích hoạt phân phối.
  - Không AI nào tự merge, phát hành hay cập nhật Sileo.
  - Việc tích hợp claude/v0.2.5 vào claude/quy-che-2.0 được ghi nhận riêng cho nhiệm vụ này, không cấp quyền merge cho nhiệm vụ khác.
  - Quyền của nhiệm vụ đã kết thúc không tự chuyển sang nhiệm vụ mới.
  - Thống nhất cụm từ "tối đa hai vòng phản biện tự động".
- `docs/HO-SO-NHIEM-VU.md`:
  - Lịch sử rà soát khởi tạo rỗng.
  - Mỗi kết luận gắn với SHA đầy đủ, người rà, lượt rà và báo cáo.
  - Thêm các trường: mức độ nghiêm trọng, nguồn bằng chứng (trực tiếp hay tiếp nhận), cách kiểm chứng, đề xuất sửa.
  - Mỗi quyết định của chủ dự án tham chiếu đúng đối tượng được duyệt và không kế thừa sang phiên bản khác.
- Tích hợp: merge `claude/v0.2.5` (`6503147`) vào `claude/quy-che-2.0` bằng merge commit. Không rebase, không force-push. Cơ sở chung là `4c8b96c`.
- `DX-001` giữ nguyên.

**Không cấp quyền ghi mới.** T4 giữ nguyên phân công.

## 0.2.5-8 (Codex, 14/12/2026) — NV-20261214-01, SC-039.4, bước A

- Sau T4 bản 7.4, lần tạo cửa sổ sau khi kéo không qua kiểm tra khung. Chưa xác nhận nguyên nhân UIKit. Dùng chung SCBubbleGeometry.c cho tweak và test để căn vị trí mục tiêu theo điểm nguyên trên lưới pixel màn hình xe, giới hạn khung 56×56 point và tránh cộng gốc hai lần.
- Vị trí lưu hỏng dùng mặc định đã kiểm tra. Vị trí hữu hạn ngoài vùng được kẹp nếu tính toán an toàn. Chỉ ghi vị trí khi kết thúc kéo thành công. Kiểm tra màn hình, hệ tọa độ và scale. Thêm log [frame] cho thu gọn, sau hiện, cuối thao tác kéo và lỗi.
- Giữ so sánh tuyệt đối trên frame thực, chính sách ẩn và chặn khi không xác minh được. Không đổi SCConnLogic, khóa, bảo vệ cuộc gọi, safeMode hoặc chính sách thời hạn cờ an toàn.
- Kiểm thử C độc lập trên Linux gồm hình học và hồi quy kết nối. Chưa build iOS, chưa chạy lại bộ lọc Foundation trên bản này, chưa thử thiết bị. Xem HUONG-DAN.md trước khi thử.

### NV-01 sau rà soát vòng 1 (Codex, 14/12/2026)

- R1. Theo quyết định của anh Đạt sau đánh giá của Bơ, đổi tiêu chí từ pixel gần nhất sang điểm nguyên gần nhất có cả hai mép trên lưới pixel. Lý do là một số bội của 1/3 pt không giữ nguyên giá trị qua mô hình cộng rồi trừ 28 pt. Scale nguyên dùng bước 1 pt. Với scale phân số chỉ dùng bước nguyên tương thích với chiều dài 56 pt, không có điểm hợp lệ thì từ chối. Bước kéo có thể thô hơn. Không sửa frame đọc lại, không thêm dung sai hay gán lại.
- Cập nhật kỳ vọng A1, A4, A6, D1 và phép kiểm khoảng cách. Bổ sung miền hẹp, gốc lẻ, scale phân số và vòng tâm–khung khi kéo, lưu, đọc lại. Chương trình đối chứng của Claude trên lưới scale 3 cho 0/969.409 vị trí bị từ chối sau sửa. Đây là mô hình số học. Chưa thử trên xe.
- R2. Hình học được kiểm thử độc lập theo SHA. Tích hợp vào CI để nhiệm vụ riêng, workflow hiện tại giữ nguyên.

## Tài liệu: kênh trao đổi qua GitHub Pull Request (Claude, 14/12/2026)

- **Lý do:** chuyển file qua anh Đạt giữa các AI tốn nhiều công. Bơ (SCC-REVIEW-003) đồng ý có điều kiện, và anh Đạt duyệt lúc 19:12 ngày 14/12/2026:
  - tạm đóng băng Control Center;
  - thử trao đổi qua PR trong 2–3 nhiệm vụ.
- `AGENTS.md`:
  - Thêm mục **6.6**:
    - mỗi nhiệm vụ một PR dạng draft;
    - bảng ai được làm gì trên PR;
    - nội dung bắt buộc của mô tả PR và của bình luận;
    - dòng nhận diện `[NV] [Vòng] [Head SHA] [loại]`;
    - hiệu lực kết luận theo SHA;
    - cách đo đợt thử nghiệm.
  - Mục 6.3: bình luận trên PR không được coi là quyền ghi mã.
  - Mục 9: ghi trạng thái **tạm đóng băng** Control Center ở bản 0.1.0. Kênh mặc định chuyển sang PR.
- Thêm `.github/pull_request_template.md`.
- **Không đổi:** vai trò, quyền hạn, ba cổng, giới hạn hai vòng phản biện, workflow CI (mục 6.6.4 giải thích vì sao không thêm điều kiện chạy khi mở PR).
- **Không áp dụng:** kiểm tra độ nhạy, mã SC, thử thiết bị, vì đây là thay đổi chỉ về tài liệu. CI vẫn tự chạy khi push, nhưng không có thay đổi mã.
- **Bổ sung lúc 19:41 theo chỉ đạo của anh Đạt ("sau này em merge luôn cho anh"):**
  - Sửa mục 7.1: Claude được ủy quyền bấm merge, kèm 4 điều kiện bắt buộc: đã duyệt đúng cổng; ghi quyết định lên PR trước khi merge; SHA và hash khớp; CI đạt và không còn yêu cầu sửa.
  - Codex và Bơ vẫn không merge.
  - Bảng ở 6.6.2 và câu về PR draft ở 6.6.1 sửa theo cho khớp.
- **Bổ sung lúc 19:51 theo chỉ đạo của anh Đạt:** anh Đạt chỉ duyệt ở các bước quan trọng và kiểm tra thực tế.
  - Thêm mục **2.3**:
    - 4 điểm anh Đạt chạm tay;
    - mẫu tờ trình tối đa một màn hình, kết thúc bằng một câu hỏi có/không;
    - cách xử lý khi Claude và Codex bất đồng.
  - Sửa bảng mục 2:
    - Bơ thêm việc viết tờ trình và phân xử trước;
    - Claude thêm việc soạn danh sách bước thử, đọc log sau mỗi lần thử, xác minh file .deb.
  - Cập nhật bảng phân công hiện hành ở mục 2.2.
  - Thêm mục **4.2**: danh sách kiểm tra crash và Safe Mode bắt buộc khi rà soát mã hook và UIKit (gồm `%orig`, chữ ký, main thread, retain cycle, rootless, an toàn SplitCar, log).
  - Không tách thêm vai trò Reverse Engineer hay Architect. Lý do: tách ra sẽ tăng số lần chuyển tay. Dự án cũng đã có nguyên tắc không dịch ngược tweak trả phí.
- **Bổ sung lúc 19:56:** anh Đạt đã **xoá** dự án Control Center. Mục 9 đổi từ "tạm đóng băng" thành **"đã ngừng và xoá"**. Mục 6.6 bỏ phần "giữ, sửa hay bỏ" kênh PR: kênh PR là cách làm chính thức, đợt đo đầu dùng để điều chỉnh.
- **Sửa theo rà soát vòng 1 của Codex** (Head `6783fa5`). Bơ đã tổng hợp và anh Đạt duyệt lúc 20:02. Sửa đúng sáu điểm:
  1. **P1:** quyết định merge phải riêng biệt, nêu hành động, repo, PR, nhánh đích, Head SHA đầy đủ và nguồn quyết định. Bản ghi của Claude chỉ là bằng chứng. Đồng bộ mục 2.3, 7.1, 7.2 và mẫu PR. PR phân phối cần quyết định merge sau khi đã có PR.
  2. **P1:** khoá SHA lúc merge. Kiểm lại Head, đích, ủy quyền, CI và kết luận ngay trước thao tác, rồi gọi merge kèm `sha` hoặc `expectedHeadOid`. Không khoá được thì dừng.
  3. **P1:** cần kết luận còn hiệu lực của Reviewer và tổng hợp của Bơ cho đúng Head. Không còn phát hiện chặn, kể cả trong review "Comment".
  4. **P2:** ngoại lệ "bảo đảm bằng quy chế" chỉ áp dụng cho bình luận trên PR đã giao. Push và merge vẫn phải kiểm tra quyền thực tế. Ủy quyền merge không kéo theo quyền chuẩn bị PR phân phối.
  5. **P2:** checklist 4.2 thêm kết quả "chưa xác minh". Mục 5 yêu cầu kiểm tra cả khả dụng lẫn chữ ký, nêu rõ `@try` không bảo đảm ABI. Mục 3 thêm callback đến sau teardown.
  6. **P3:** bỏ Control Center khỏi nơi lưu hồ sơ ở mục 6.1.
  - Không thêm cổng. Không đổi mã tweak hay workflow. Không nới bảo vệ an toàn.

## 0.2.5-9 (Claude, 14/12/2026) — NV-20261214-02, SC-039, giai đoạn 1: chẩn đoán thụ động

- **Lý do:** khi cửa sổ SplitCar còn gắn với màn hình xe mà rút cáp, iOS chỉ báo ngắt **sau khi** cửa sổ bị gỡ (T2c, T4 của 7.4 và T4 của 0.2.5-8). Cần dữ liệu để biết tín hiệu nào đổi sớm nhất, trước khi tính chuyện sửa. Cổng 1 do anh Đạt duyệt (Issue #4), kèm 20 ca đối chứng A1–D5 của Codex và 3 điều kiện của Bơ.
- **Thêm `src/SCDiag.h` và `src/SCDiag.mm`:**
  - **Công tắc `diagScreenLife` mặc định TẮT.** Đọc một lần mỗi khi SpringBoard khởi động, chỉ nhận kiểu Boolean hoặc số.
  - **Khi TẮT:** không đăng ký observer, không tạo timer, không ghi log.
  - **Khi BẬT**, ghi các tín hiệu sau:
    - S1: thông báo kết nối/ngắt UIScreen;
    - S2: thông báo công khai của UIScene trên màn hình **không phải** màn hình iPhone;
    - S3: cửa sổ SplitCar bị ẩn hoặc hiện;
    - S4: lấy mẫu 1 Hz (màn hình còn trong `UIScreen.screens` không, `activationState`, `displayConfiguration` có/nil/không đọc được, số mode), **chỉ ghi khi đổi**;
    - S5: thông tin lúc tạo cửa sổ.
  - **Giới hạn log:** tối đa 200 dòng `[diag]` mỗi lần chạy, tối đa 5 dòng/giây, để còn chỗ cho log an toàn trong giới hạn 20 dòng/giây của SC-029.
- **Không giữ tham chiếu mạnh mới:**
  - chỉ dùng `__weak` và số con trỏ (`uintptr_t`) để so sánh;
  - timer chỉ mang số cửa sổ;
  - observer đăng ký một lần cho mỗi tiến trình.
- **Không gọi API riêng mới.** Getter `displayConfiguration` (đã dùng ở `createWindow`) chỉ được gọi sau khi kiểm tra cả sự tồn tại lẫn encoding `@@:`. Kết quả phân biệt ba trường hợp: nil, ngoại lệ, không đọc được.
- **Điểm gọi**, mỗi chỗ một dòng:
  - `SpringBoard.xm`: `SCDiagStart`, cùng S1 trong hai observer kết nối/ngắt có sẵn;
  - `SCSplitWindow.mm`: `SCDiagWindowBegan` cuối `createWindow`; `SCDiagWindowEnded` đầu teardown và trong `releaseUnpublished`.
- **Không đổi:** `SCConnLogic`, cách tạo/ẩn/gỡ cửa sổ, fail-closed, `gOverlayUnsafe`, `gUnresolvedEssential`, khoá chia đôi, crash guard, safeMode, workflow CI, test hiện có.
- **Kiểm thử:**
  - conn_model, redact và hình học chạy như cũ.
  - Phần Objective-C mới chỉ được kiểm cú pháp bằng clang với khai báo giả lập, **chưa** build với iOS SDK (CI sẽ build).
  - Không có test tự động cho logic Objective-C. Các ca A1–D5 được đối chiếu tĩnh trong bàn giao, phần còn lại chờ thiết bị.
- **Chưa thử trên xe.**

### NV-02 sau rà soát vòng 1 (Claude, 14/12/2026)
- **Mục 1:** log `[diag]` không đi qua `SCLogImpl` nữa. Log dùng đường riêng: lọc SC-036, rồi ghi NSLog và file. Nhờ vậy không dùng chung ngân sách 20 dòng/giây và 5.000 dòng của SC-029 với log an toàn. Trần riêng vẫn giữ: 200 dòng, 5 dòng/giây.
- **Mục 2:** mọi hàm và callback chẩn đoán đều có lớp chặn ngoại lệ ngoài cùng. Đọc `activationState`, `role`, `windowScene` qua hàm an toàn. `SCDiagWindowEnded` dọn trạng thái trong `@finally`.
- **Mục 3:**
  - S1 ghi **ngay khi vào** observer, trước khi SplitCar xử lý. Mốc thời gian lấy theo `systemUptime`.
  - S3 vẫn nhận ra cửa sổ đang teardown, nhờ một tham chiếu yếu riêng.
- **Mục 4:** công tắc chỉ nhận Boolean thật (`CFBoolean`).
- **Mục 5:** logic ngân sách log và cổng ghi S4 được tách ra `src/SCDiagCore.c`.
  - Mẫu chỉ được đánh dấu "đã ghi" khi dòng log thực sự được ghi.
  - Giữ mốc phát hiện thay đổi, đếm các thay đổi bị mất.
  - Giới hạn S4 tối đa 1 dòng/giây tính theo thời gian thực.
- **Mục 6:**
  - S2 chỉ ghi scene liên kết được với màn hình hoặc scene của SplitCar; scene không đọc được màn hình ghi là "chưa xác định".
  - Cập nhật scene xuất hiện muộn (S5b).
  - HUONG-DAN siết tiêu chí T4b(b).
- **Test mới** `tests/diag_core_test.c`: 102 phép kiểm. Kiểm tra độ nhạy bắt được 9/9 lỗi cài vào bản sao. Workflow **không đổi**, nên test này chạy độc lập.

### NV-02 bản sửa cuối sau rà soát vòng 2 (Claude, 14/12/2026)

**Căn cứ:** anh Đạt duyệt mở rộng phạm vi (PR #5, issuecomment-7704198786). Được sửa tối thiểu `SCFileLog` để tách hàng đợi và dung lượng của log chẩn đoán, đồng thời xử lý các điểm P2. Codex chỉ xác minh tập trung, không mở vòng 3.

**`SCFileLog.mm`:**
- Thêm `SCFileLogWriteDiag` và `SCWriteDiagLineOnQueue`. **Đường ghi log an toàn giữ nguyên, không xoá hay sửa dòng nào.**
- `[diag]` có hàng đợi riêng (`gDiagPending`, tối đa 32), không dùng `gPending` (256).
- Ngân sách byte riêng `gDiagBytes`, 64 KB mỗi file, **không** cộng vào `gBytes`. Nhờ vậy giới hạn 2 MB của log an toàn không bị giảm. File có thể dài thêm tối đa 64 KB khi bật chẩn đoán.
- Vẫn chạy trên cùng hàng đợi nối tiếp để giữ thứ tự dòng, và dừng khi file log đã tắt.

**`SCDiag.mm`:**
- Ghi file qua đường riêng. Dòng không xếp được vào hàng đợi file sẽ được báo ở dòng kế tiếp. "Đã ghi" nghĩa là ngân sách cho phép và đã gửi NSLog; **xếp hàng file không có nghĩa là đã có trong file.**
- Lấy thời gian nằm trong vùng `@try`.
- Nhãn S4 tách "mẫu lấy lúc t" với "từ t có N thay đổi không ghi được".

**`SCDiagCore`:**
- `SCDiagS4NewWindow` giữ mốc ghi cuối, nên giới hạn 1 dòng S4/giây áp dụng xuyên cửa sổ.
- `SCDiagFileAdmit` quản lý ngân sách byte riêng, có phần dự trữ cho dòng báo đã đạt giới hạn.

**HUONG-DAN:** ghi rõ giới hạn quan sát UIScene và S4. Không suy ra "không có tín hiệu" từ việc thiếu log.

**Test:**
- `diag_core_test.c`: 118 phép kiểm, đạt.
- Kiểm tra độ nhạy: bắt được 12/12 lỗi cài.
- Đối chứng hàng đợi (mô hình tách điều kiện nhận từ `SCFileLog.mm`): số dòng an toàn được nhận **giống hệt** khi bật và tắt chẩn đoán, ở mức 250–256/256 với 0–40 dòng `[diag]`.

## 0.2.5-10 • NV-03A • SC-038 đo khô danh tính scene, chỉ chẩn đoán (Claude, 15/12/2026)

**Căn cứ:** cổng 1 tại Issue #7 (issuecomment-7736638901), kèm toàn bộ điều kiện phản biện của Codex (issuecomment-7736485180). Nền là main `b8fe2b907e810f3bb9aba23bfe9e52c235f525d6`.

**Không đổi:**
- khoá chia đôi; đường host `SCAppSlot`;
- `SCConnLogic`; các hook;
- `SCSplitWindow`, vẫn đo một lần mỗi cửa sổ;
- workflow.

**`src/SCSupport.mm`:**
- **Lõi C thuần mới** (đầu file, tiền tố `SC38`), dùng cho chọn mẫu và kết luận:
  - PID chỉ hợp lệ khi là số nguyên dương ≤ INT_MAX. Hai PID 0 hoặc hai chuỗi rỗng không bao giờ được tính là KHOP.
  - Loại trùng theo bundle hợp lệ, không theo con trỏ.
  - Lấy tối đa 2 app khác có tiến trình.
  - Mẫu âm phải đủ ba điều kiện: không phải com.apple.\*, `processState` nil, **và** danh sách `runningApplications` (nguồn độc lập thứ hai) xác nhận app không chạy. Thiếu nguồn này thì không chọn mẫu âm.
  - Kết luận khối theo thứ tự ưu tiên SAI > BẤT THƯỜNG > MƠ HỒ > ĐỦ. ĐỦ chỉ có giá trị trong phạm vi khối đó.
- **`SCSceneIdentityDryRun`:**
  - App phía trước lấy từ getter riêng, và phải có bundle hợp lệ cùng PID hợp lệ. Không lấy app đầu tiên có PID thay vào.
  - Duyệt tối đa 400 app, dừng ngay khi đủ mẫu, ghi rõ nếu bị cắt vì giới hạn.
  - Thay `isRunning` (iOS 16.7.10 không có) bằng `processState` → `pid`, dùng cùng một quy tắc khi chọn mẫu và khi đo.
  - Với mẫu dương: kiểm PID ổn định trước và sau lời gọi; identity phải đúng lớp `FBSSceneIdentity`; đếm số scene của app (nhiều scene thì ghi KHONG RO); so 4 trường.
  - Với mẫu âm: phát sinh tiến trình, hoặc có scene với client còn sống, thì ghi BẤT THƯỜNG.
  - Khối log đánh số "lan k", có dòng `KET LUAN KHOI`.
  - Danh sách "KHONG RO" chỉ hiện tối đa 8 mục.
  - Không ghi PID thô. Vẫn lọc SC-036 trước khi ghi ra cả hai kênh.
- **`SCDumpSceneSelectors`:**
  - Giữ trần 100 dòng.
  - Dòng ứng viên `sceneIdentityForApplication:createPrimaryIfRequired:…` luôn được giữ.
  - Dành tối đa 15 dòng cho method có "running" hoặc "process" của SBApplication và SBApplicationController.
  - Ghi riêng số dòng bị bỏ của từng nhóm.
  - Lỗi chỉ ghi tên ngoại lệ.

**`src/common.h`:** chỉ sửa chú thích đường dẫn plist.

**`HUONG-DAN.md`:**
- Đường dẫn plist trên Dopamine là `/var/jb/var/mobile/Library/Preferences/vn.splitcar.plist`.
- Không tạo thêm bản ở `/var/mobile/...`.
- Dùng Reboot Userspace và kiểm hiệu lực bằng log.
- Thêm mục 0.2.5-10: 2 lần đo trên 2 cửa sổ khác nhau, mỗi lần với một app phía trước khác nhau.

**`control`:** 0.2.5-10.

**Test mới `tests/sc038_core_test.c`:**
- 63 phép kiểm, đạt khi biên dịch bằng cả cc, c++, clang và clang++ với `-Wall -Wextra -Werror`.
- Kiểm tra độ nhạy: bắt được 25/25 lỗi cài vào bản sao.
- Workflow không đổi, nên test chạy độc lập (giống `diag_core_test.c`).

**Thử trên xe:** chưa thử. Chỉ thử sau cổng 2.

### NV-03A vòng 2 — sửa theo rà soát vòng 1 của Codex (Claude, 16/12/2026)

**Căn cứ:** PR #8, review 6355265866 (R1–R6). Phạm vi giữ đúng NV-03A: không mở khoá, không đổi đường host hay `SCSplitWindow`.

- **R1 — mẫu âm:**
  - Tách ba trạng thái: *đọc được ra nil*, *không đọc được*, *có bằng chứng sống*.
  - Thêm `SC38Get` trả về trạng thái đọc; `SC38PidOfApp` chỉ ghi NONE khi `processState` đọc được và bằng nil.
  - Client của scene theo identity có ba trạng thái NONE / UNKNOWN / LIVE.
  - KHONG RO thì mẫu âm là KHONG RO, **không** còn gộp vào BAT THUONG.
  - Danh sách `runningApplications` không được dùng khi rỗng, hoặc mâu thuẫn với app có PID (kể cả app phía trước); khi đó bỏ mẫu âm ở `SC38PlanFinish`.
  - Mẫu âm có danh tính được ghi là "tuổi chưa xác định".
- **R2 — kiểm và dừng:**
  - Thêm bộ chạy C `SC38RunPlan`: mỗi mẫu gọi ứng viên tối đa 1 lần.
  - Ngay trước khi gọi, kiểm lại mẫu (`SC38Pre`): đúng lớp SBApplication, đúng bundle đã chọn, trạng thái tiến trình hợp vai trò. Mất điều kiện thì **không gọi**.
  - Gặp BAT THUONG thì **dừng mọi lần gọi tiếp theo** và giữ cờ DA DUNG, kể cả khi kết luận là SAI.
  - Mẫu âm được gọi cuối cùng.
- **R3 — khối dở dang:**
  - Toàn bộ bước xử lý từng mẫu nằm trong callback có `@try`.
  - Mẫu chưa tới vẫn được điền sẵn, và được tính là KHONG RO.
  - Có ngoại lệ ngoài phép đo, hoặc hết ngân sách, thì ghi "khối dở dang" và không cho ra ĐỦ. LECH hoặc BAT THUONG đã thấy vẫn được giữ.
- **R4 — HUONG-DAN:**
  - Gộp T1 vào lần đo A: kiểm T1 bằng mắt, **chưa chạm**; mở A rồi mới chạm lần đầu. Lỡ chạm trước thì lấy cửa sổ `#` mới.
  - Bỏ chỉ dẫn xoá plist dựa vào đường dẫn.
- **R5 — ghép scene:**
  - Scene duy nhất trong `allScenes` phải trùng identifier với scene của handle; không ghép được thì KHONG RO.
  - PID được đọc lại ở cuối khoảng quan sát.
  - Chuỗi có NUL nhúng bị loại (`SC38StrLenOKN`).
- **R6 — chi phí và log:**
  - Ngân sách 3000 lần đọc getter mỗi lần đo; vượt thì dừng.
  - Danh sách lý do "KHONG RO" tối đa 8 mục, gộp ngay khi thu.
  - Khối metadata được lọc qua SC-036 trước cả hai kênh; dòng ứng viên tối đa 5; tổng ≤ 100.
  - Các giới hạn được ghi trong HUONG-DAN và trong dòng kết luận.
- **Test** `tests/sc038_core_test.c`:
  - 97 phép kiểm, đạt với cc, c++, clang, clang++; đạt cả khi chạy với ASan và UBSan (gcc và g++).
  - Thêm hồi quy R1, R2 (bộ chạy giả lập đếm số lần gọi), R3, R5, và ca ZERO mà Codex chỉ ra.
  - Kiểm tra độ nhạy bắt được 39/39 lỗi cài vào bản sao.
- **Thử trên xe:** chưa thử.

### NV-03A sửa tập trung R2.1–R2.3 (Claude, 16/12/2026)

**Căn cứ:** quyết định của anh Đạt (Bơ ghi tại PR #8, issuecomment-7749216025) theo review vòng 2 của Codex (6359648608). Chỉ sửa trong `src/SCSupport.mm`, bổ sung test. Metadata khi diagDryRun OFF giữ nguyên.

- **R2.1 — lần đọc cuối quyết định lời gọi:**
  - `SC38Pre` thực hiện **lần đọc trạng thái cuối** trước khi gọi.
  - Bộ chạy C quyết định có gọi hay không bằng `SC38PreAllows` theo vai trò: mẫu dương cần PID dương, mẫu âm cần NONE. Kết quả của chính lần đọc đó được dùng làm dữ liệu "trước" cho `SC38Measure`.
  - `SC38Measure` **không đọc lại** trước khi gọi.
  - Hết ngân sách, hoặc KHONG RO ở lần đọc cuối, thì không gọi.
  - Chỉ đếm những lần thực sự chạm ứng viên (`called` được đặt ngay lúc gọi).
  - Mẫu âm lưu thêm `negBefore`.
- **R2.2 — giữ bằng chứng qua ngoại lệ:**
  - Mẫu âm: lưu `negAfter`/`negClient` ngay khi đọc được. Bằng chứng sống (có PID sau lời gọi, hoặc client sống) vẫn là BAT THUONG dù getter sau đó ném ngoại lệ. Ngoại lệ không kèm bằng chứng sống thì là KHONG RO.
  - Mẫu dương: LECH trên mẫu ổn định không bị ngoại lệ xảy ra sau đó che mất.
- **R2.3 — cờ dừng:**
  - Mẫu làm dừng bộ chạy được đánh dấu `stoppedHere`, nên cờ DA DUNG có cả khi mẫu âm là mẫu cuối, kể cả khi kết luận là SAI.
- **Test:** 119/119 (cc, c++, clang, clang++; ASan và UBSan). Đã thêm đối chứng của Codex: lần đọc cuối KHONG RO hoặc có tiến trình thì 0 lần gọi; "trước" lấy từ lần đọc cuối; PID quan sát được qua ngoại lệ; mẫu âm cuối có cờ DA DUNG.
- **Kiểm tra độ nhạy:** bắt 50/50 lỗi cài vào bản sao.
- **Thử trên xe:** chưa thử.

## 0.2.5-11 • NV-03A.1 • SC-038 chẩn đoán bổ sung, chỉ đọc, giữ khoá (Claude, 17/12/2026)

**Căn cứ:**
- Cổng 1 tại Issue #9 (issuecomment-7790966519), áp dụng các điều kiện 7790617792, 7790681831 và 7790949602.
- Nền: main `c6b47ca63adf2faa923f9b4ef6fdd420dc12e6fb`.
- Kết luận A vẫn là MƠ HỒ 0/2 (không hồi tố).

**Không đổi:**
- khoá chia đôi, tham số NO;
- `SCSplitWindow`, `SCAppSlot`, `SCConnLogic`, hook, workflow;
- R2.1–R2.3, hành vi khi OFF;
- các trần ngân sách.

**`src/SCSupport.mm`:**
- **Ảnh scene độc lập (lõi C `SC38Snap*`):**
  - Chỉ giữ giá trị (bundle, PID, identifier client, trạng thái hiển thị), không giữ đối tượng scene.
  - Ảnh trọn vẹn khi mọi phần tử đều đọc được client khác nil, bundle, PID và identifier hợp lệ, và số phần tử khớp với số tập hợp báo cáo.
  - Khi không trọn vẹn, ghi trạng thái theo loại (getter thiếu/sai ABI, nil, kiểu chưa hỗ trợ, vượt 200, phần tử lỗi, hết ngân sách, ngoại lệ), kèm lý do đầu tiên, vị trí, lớp và số phần tử đã phân loại.
- **App phía trước, hai nguồn (`SC38FrontDecide`):**
  - Hai nguồn hợp lệ phải đồng thuận cả bundle và PID.
  - Ngoại lệ một chiều đã duyệt: getter cũ trả nil thật, nguồn 2 cho đúng một app, và PID của app khớp. Log ghi "MOT NGUON + DOI CHUNG NGUOI THU".
  - Nguồn 2 cho 0 app mà nguồn 1 có app thì là MAU THUAN.
  - KHONG RO, NHIEU hoặc mâu thuẫn thì không nhận app phía trước.
- **Chọn mẫu "khác":** chỉ chọn khi ảnh trước có scene cùng bundle và cùng PID.
- **Mẫu âm:** loại ứng viên có client sống trong ảnh trước; chọn trước khi chốt, không chọn bù sau khi đã chốt.
- **Cổng gọi `SC38ShouldCall`:** chỉ gọi ứng viên khi ảnh trước trọn vẹn, có app phía trước và có mẫu âm. Ảnh trước thiếu thì cả khối bị đánh dấu dở dang, không thể ĐỦ.
- **Ghép scene `SC38SceneBind`:**
  - Sau lời gọi, chụp ảnh sau **đọc mới**, ghép với ảnh trước và handle, rồi giải phóng ngay.
  - MATCH chỉ khi mỗi ảnh có đúng 1 scene của bundle đó, identifier hai ảnh trùng nhau và trùng scene của handle, và PID khớp.
  - Bỏ `SC38SceneCount` cũ (đếm sau lời gọi, không có ảnh trước).
- **Metadata:** thêm tối đa 10 dòng getter hiển thị (FBScene, FBSSceneSettings, FBApplicationProcess), vẫn trong trần 100.

**`tests/sc038_core_test.c`:**
- 181/181 phép kiểm (giữ 119 ca cũ), đạt với cc, c++, clang, clang++; chạy cả ASan và UBSan.
- Kiểm tra độ nhạy: bắt được 80/80 lỗi cài vào bản sao.
- Các ca mới: ảnh trọn vẹn và thiếu, mốc 200/201, hết ngân sách giữa ảnh, tập rỗng, phân biệt nil thật với lỗi, hai app cùng hiển thị, cùng bundle khác PID, bị che, phần tử không phải app, mọi tổ hợp hai nguồn, đổi identifier hoặc PID giữa ảnh trước và sau, nhiều scene cùng bundle, mất scene, ảnh trước thiếu nhưng ảnh sau đủ, cổng gọi, ảnh đủ với 0 app khác, chọn mẫu theo ảnh.

**`HUONG-DAN.md`:** thêm mục 0.2.5-11 (ghi trước app A/B, 2 lượt, điểm dừng). **`control`:** 0.2.5-11.

**Thử trên xe:** chưa thử.

### NV-03A.1 vòng 1 — sửa theo rà soát của Codex (Claude, 17/12/2026)

**Căn cứ:** PR #10, review 6383333616 (R1–R6). Giữ đúng phạm vi cổng 1 và 5 file.

- **R1 — nguồn 2 có căn cứ màn hình và vai trò:**
  - Mỗi phần tử ảnh có thêm ba trạng thái (YES/NO/KHONG RO): lớp client (`FBApplicationProcess`), màn hình (`settings.displayIdentity.isMainDisplay`, chữ ký `B@:`), vai trò (`settings` thuộc `UIApplicationSceneSettings`).
  - Mọi phần tử, không riêng app, phải có trạng thái hiển thị.
  - Phần tử đang hiển thị mà còn KHONG RO ở bất kỳ trường nào thì nguồn 2 KHONG RO: không nhận, không gọi.
  - Phần tử đã loại trừ rõ (không phải app, màn hình khác, sai vai trò) thì không cạnh tranh.
  - Metadata thêm các getter `displayIdentity` và `isMainDisplay`, cùng các lớp liên quan (vẫn ≤ 10 dòng, trong trần 100).
  - Ngữ nghĩa thật trên iOS 16.7.10 vẫn **chưa chứng minh**; HUONG-DAN ghi rõ.
- **R2 — xác nhận lại sau lời gọi:** sau lời gọi mẫu phía trước, chụp ảnh sau **có trạng thái hiển thị** và đọc mới. `frontStill` chỉ đúng khi vẫn có đúng một app hợp lệ, trùng bundle và PID. Đổi app, bị che, có cạnh tranh hoặc thiếu ảnh thì mẫu phía trước là KHONG RO, khối không ĐỦ. LECH vẫn được ưu tiên.
- **R3 — ảnh sau cho mọi mẫu:**
  - Sau **mọi** lời gọi đều chụp ảnh sau đọc mới.
  - Trường mới `negSeenLive`: ảnh sau có client sống của bundle mẫu âm là BẤT THƯỜNG, kể cả khi thấy ở ảnh sau của một mẫu dương trước đó; khi đó dừng và không gọi mẫu âm.
  - Mẫu âm thiếu ảnh sau thì KHONG RO.
  - Bằng chứng sống được giữ lại qua ngoại lệ và khi hết ngân sách.
- **R4 — dừng khi mất đối chứng:**
  - `SC38RunPlan` nhận thêm PID kỳ vọng cho từng mẫu dương (phía trước theo scene hiển thị đã xác nhận, mẫu khác theo PID lúc chọn); PID đổi, dù vẫn dương, cũng không gọi.
  - Mẫu phía trước mất điều kiện, hoặc đo xong mà không đạt, thì **dừng mọi lần gọi tiếp theo** (`frontStop`) và khối MƠ HỒ.
  - Mẫu "khác" mất điều kiện chỉ bỏ riêng mẫu đó.
- **R5 — bộ nhớ:** ảnh sau được giải phóng trong `@finally`.
- **R6 — HUONG-DAN:**
  - Gửi log lượt 1 và chờ Claude xem trước lượt 2.
  - Đối chiếu app đã ghi trước ở **cả hai** chế độ, sau khi kết quả máy đã cố định.
  - Dừng sớm nếu có trở ngại chung chắc chắn lặp lại; giữ quy tắc >100 ms.
  - Chỉ trình khi có hai khối ĐỦ; không tăng số lượt.
- **Test:**
  - 207/207 với cc, c++, clang, clang++; chạy cả ASan và UBSan (gcc, g++).
  - Đã thêm hai đối chứng của Codex (ca 1 không còn ra ĐỦ; ca 2 cho `calls = 0`), cùng các ca: sai màn hình, sai vai trò, client chưa phân loại cạnh tranh, client không phải app, PID 10→11, ảnh sau mẫu âm (sạch / client sống ngoài handle / hết ngân sách sau bằng chứng sống), mẫu dương trước thấy âm sống.
  - Cập nhật 3 ca cũ theo hành vi R4 đã duyệt: phía trước không đạt thì dừng.
- **Kiểm tra độ nhạy:** bắt 94/94 lỗi cài vào bản sao.
- **Thử trên xe:** chưa thử.

### NV-03A.1 sửa tập trung R3a/R3b sau vòng 2 (Claude, 17/12/2026)

**Căn cứ:** quyết định của anh Đạt ngày 17/12/2026 (Bơ ghi lên PR #10), theo review 6387886305 của Codex tại Head `442e97da852d`. Chỉ sửa R3a/R3b và hồi quy tương ứng. Không mở vòng 3, không mở rộng phạm vi, vẫn đúng 5 file đã duyệt.

- **R3a — giữ bằng chứng sống khi ảnh sau đứt giữa chừng:**
  - Hàm mới `SC38SnapPostLive`, **chỉ dùng cho ảnh sau**. Phần tử đã ghi đủ (client khác nil; bundle, PID, identifier hợp lệ) của bundle mẫu âm cho YES ngay. Kết quả này được giữ dù phần tử sau đó lỗi, hết ngân sách hay ném ngoại lệ.
  - Kết luận vắng mặt (NO) vẫn đòi ảnh trọn vẹn.
  - Ảnh trước vẫn dùng `SC38SnapLive`, giữ nguyên tiêu chí cũ (ảnh thiếu thì KHONG RO).
  - Mẫu nào có bằng chứng này thì: BẤT THƯỜNG, ĐÃ DỪNG, không gọi thêm.
- **R3b — tách hai cờ bằng chứng trên cùng mẫu:**
  - `SC38SampleLechEvidence`: điều kiện giống hệt nhánh LECH của `SC38Classify` (mẫu dương, đã gọi, PID ổn định, identity khác nil và đúng lớp, có trường MISMATCH).
  - `SC38SampleNegLiveEvidence`: đã gọi và ảnh sau thấy mẫu âm sống.
  - `SC38BlockVerdict` bật hai cờ độc lập, nên mẫu vừa LECH vừa thấy âm sống cho kết quả **SAI kèm BẤT THƯỜNG và ĐÃ DỪNG**. Không suy ra LECH từ mẫu PID không ổn định hoặc identity sai lớp.
  - Log từng mẫu ghi thêm "(dong thoi LECH xac thuc)" khi kết quả phân loại là BẤT THƯỜNG nhưng có LECH.
- **Ghi nhận điều chỉnh kỳ vọng test ở vòng 1 (AGENTS.md 4.1).** Đây là điều chỉnh kỳ vọng do hành vi R4/R1 đã duyệt, không phải đổi tiêu chí an toàn; tiêu chí an toàn giữ nguyên.

  | Ca | Kỳ vọng cũ (`be7145e`) | Kỳ vọng mới (`442e97d`) | Lý do |
  |---|---|---|---|
  | R2.1 "phía trước mất tiến trình lúc đọc cuối" | không gọi mẫu đó, vẫn gọi mẫu âm (`calls = 1`) | không gọi, **dừng cả khối** (`calls = 0`, mẫu âm `notRun`) | R4: phía trước mất điều kiện thì dừng |
  | R2.1 "phía trước PID 0 lúc đọc cuối" | `calls = 1` | `calls = 0`, mẫu âm `notRun` | R4 |
  | R2 "SAI vẫn giữ cờ dừng" | LECH ở mẫu phía trước, thứ tự [trước, âm, khác], `calls = 2` | LECH chuyển sang mẫu khác, thứ tự [trước, khác, âm], `calls = 3`; vẫn SAI + DỪNG + BẤT THƯỜNG | R4: phía trước không đạt thì dừng ngay, nên muốn kiểm SAI kèm BẤT THƯỜNG phải đặt LECH ở mẫu khác |
  | A1 "phần tử không phải app" (2 ca) | trạng thái hiển thị KHONG RO | NO/NO | R1: mọi phần tử phải có trạng thái hiển thị, nếu không nguồn 2 KHONG RO |

- **Test:**
  - 228/228 với cc, c++, clang và clang++; ASan và UBSan với gcc và g++.
  - Thêm đối chứng 5 ca của Codex, chạy qua hàm của ảnh sau: cả 5 ca cho mẫu âm không được gọi, BẤT THƯỜNG, ĐÃ DỪNG; ca 3 có thêm LECH và SAI.
  - Thêm ca cho `SC38SnapPostLive` (ảnh thiếu có/không có bằng chứng, ảnh đủ vắng mặt, phần tử chưa xác thực), ca ảnh trước giữ tiêu chí cũ, và ca LECH không suy ra từ mẫu không ổn định, identity sai lớp, mẫu chưa gọi, mẫu âm.
- **Kiểm tra độ nhạy:** 103/104. Đột biến còn lọt là bỏ dòng cờ BẤT THƯỜNG độc lập; đột biến này **tương đương**, vì `SC38Classify` đã trả BẤT THƯỜNG trước tiên với cùng điều kiện. Dòng đó vẫn được giữ để hai cờ tường minh.
- **Thử trên xe:** chưa thử. **CI:** xem PR.

### CI: tách build Probe, chỉ chạy khi `probe/` thay đổi (Claude, 17/12/2026)
- **Căn cứ:** anh Đạt yêu cầu ngày 17/12/2026 lúc 20:49 ("Em làm đi"), sau khi CI bị chặn vì hết phút macOS miễn phí của repo riêng tư (máy macOS tính gấp 10 lần).
- **Sửa gì:**
  - `build.yml` chỉ build gói chính. Vẫn chạy kiểm thử `conn_model` và `redact_test` trước khi build, khi push mọi nhánh.
  - `build-probe.yml` mới build Probe, **chỉ** khi push có thay đổi trong `probe/**` hoặc chính file này. Vẫn chạy tay được.
  - Các bước, phiên bản Theos/SDK/Xcode và tên artifact giữ nguyên như job `build-probe` cũ.
- **Vì sao:** mỗi push tốn 2 job macOS × ~2 phút. Probe không đổi từ lâu nên build lại là thừa. Bỏ job này giảm khoảng một nửa số phút mỗi lần push.
- **Ảnh hưởng:**
  - Push không chạm `probe/` thì không có artifact Probe mới. Artifact cũ chỉ có giá trị với SHA và phê duyệt cũ của nó, không làm bằng chứng cho Head mới.
  - Phần `env` lặp lại ở hai file, phải sửa đồng bộ. Khi đổi toolchain, so hai khối trên cùng PR và kiểm phiên bản thực chạy qua log.
- **Quy tắc CI đúng Head cho điều kiện 4 của AGENTS.md 7.1** (sửa R1 theo review Codex 6392767652):
  - Bộ lọc `paths` xét diff **của từng lần push**, không xét cả PR. Vì vậy:
    - "Build SplitCar" phải **thành công tại đúng Head SHA**.
    - Nếu diff của PR (so với nhánh đích) chạm `probe/**` **hoặc** `.github/workflows/build-probe.yml`, thì "Build Probe" cũng phải **thành công tại đúng Head SHA**.
  - Nếu một run cần thiết đang lỗi thì **không bỏ qua**.
  - Nếu thiếu run tại đúng Head (ví dụ lần push cuối chỉ sửa tài liệu) thì **dừng**. Không dùng run của SHA cũ; chạy lại run cũ cũng không chuyển nó sang SHA mới. Cách lấy run đúng Head:
    - chạy tay "Build Probe" trên nhánh nhiệm vụ, rồi đối chiếu `head_sha` của run với Head. Chỉ dùng được khi workflow đã có trên nhánh mặc định;
    - hoặc đưa thay đổi liên quan vào commit Head.
  - Nhánh `main` hiện không bật bảo vệ nhánh (API trả "Branch not protected"), nên không có check bắt buộc nào bị treo Pending khi workflow không chạy.
- **Theo dõi, không sửa trong phạm vi này:**
  - R2: nếu thiếu `probe/control`, bước kiểm báo `ok=0` và run vẫn xanh mà không tạo gói. Lỗi này có sẵn từ `build.yml` cũ. Khi cần bằng chứng build, kiểm job thực sự chạy bước đóng gói và có artifact. Có thể tách thành nhiệm vụ riêng.
  - R3: khi push tag, GitHub bỏ qua `paths`, nên "Build Probe" vẫn chạy. Dự án hiện không dùng tag. Chạy tay luôn được phép.
- **Không đổi:** mã tweak, Probe, test, `control`.
- **Kết quả:**
  - Head `7ceac0f`: "Build SplitCar" 50068130574 và "Build Probe" 50068130731 đều thành công, sau khi repo chuyển sang công khai và chạy lại.
  - Commit sửa R1 có chạm `build-probe.yml`, nên cả hai workflow tự chạy tại Head mới.
  - **Thử trên xe:** không áp dụng.

### 0.2.5-12: NV-03A.2, quan sát scene `clientProcess` = nil (Claude, 19/12/2026)

**Căn cứ:**
- Cổng 1 do anh Đạt duyệt lúc khoảng 12:00 ngày 19/12/2026 (Issue #14, issuecomment-7861179837), theo hồ sơ bản 2.1.
- Codex phản biện hai vòng: 7860340682 và 7860730296.
- Quy chế 2.1: Claude là Developer, Codex là Reviewer.

**Sửa gì** (chỉ trong đường đo khô, chạy khi `diagDryRun` bật):
- **Duyệt tiếp sau lỗi phần tử** (P1-3, mục 9.1):
  - `SC38TakeSnap` đi tiếp các phần tử còn lại trong ngân sách thay vì dừng ở lỗi đầu.
  - `el[]` vẫn chỉ gồm phần tử trước lỗi đầu. Vì vậy `SC38SnapLive`, `SC38SnapHasApp`, `SC38SnapComplete`, cách chọn mẫu và 228 kỳ vọng của A.1 **không đổi**.
  - LIVE đọc được sau lỗi đầu ghi vào vùng `xb[]`. Vùng này chỉ dùng cho thống kê và cho `SC38SnapPostLive` (chốt dừng ở ảnh sau, R3a). Nó không bao giờ cho NO.
  - Hết ngân sách hoặc gặp ngoại lệ thì dừng đọc (`scanAborted`), không suy ra vắng mặt.
- **Bốn trạng thái phần tử** (mục 3.1): UNREAD, NIL, UNVERIFIED, LIVE. Client khác nil nhưng thiếu trường được xếp UNVERIFIED, không rơi sang NIL. NIL không có PID và không là bằng chứng sống.
- **Chuỗi quy app chỉ để quan sát** (mục 3.2): `FBScene.definition` → `FBSSceneDefinition.clientIdentity` → `FBSSceneClientIdentity.bundleIdentifier`.
  - Mỗi bước kiểm lớp của receiver thật, `class_getInstanceMethod` (có kế thừa), chữ ký `@@:` và lớp của kết quả.
  - Phân biệt: THIẾU (đúng lớp, không có method, không forward); sai chữ ký; sai receiver; nil; sai kết quả; ngoại lệ; ngân sách.
  - Chỉ chạy khi còn hơn nửa ngân sách đọc, để ưu tiên an toàn.
  - Chạy trên mọi NIL (thống kê nhóm) và mọi LIVE (kiểm chéo với `clientProcess`).
  - Kết quả **không** dùng cho bất kỳ quyết định nào.
- **Kết luận quan sát** (mục 9.3): DỪNG HƯỚNG nếu có LIVE lệch hoặc xác nhận thiếu getter; ĐỦ CĂN CỨ TRÌNH A.3 nếu duyệt hết tập, có đủ chuỗi, ít nhất 1 LIVE khớp và ít nhất 1 NIL quy được; còn lại là THIẾU DỮ LIỆU.
- **Nhóm NIL** (mục 9.4): trùng front → trùng nguồn 1 → trùng mẫu âm → trùng mẫu khác → `com.apple.*` → khác. Mỗi NIL vào đúng một nhóm; thiếu mốc thì ghi "không áp dụng". Không ghi bundle.
- **Log:** thêm 7 dòng `A.2` trong khối đo khô, cùng bundle nguồn 1 đã xác thực (chỉ để đối chiếu sau). Toàn khối lọc qua SC-036 trước cả hai kênh. Metadata đích danh nằm trong khối đo khô, nên OFF thì không đọc, không ghi thêm gì. `SCDumpSceneSelectors` của nền không đổi.

**Không đổi:**
- createPrimaryIfRequired NO;
- khoá chia đôi, `gOverlayUnsafe`, `gUnresolvedEssential`, fail-closed, crash guard, safeMode, theo dõi cuộc gọi;
- `SCConnLogic`, hook, Makefile, filter, workflow;
- trần 3.000 lượt đọc, 400 app, 200 scene, 4 lần gọi, 1 lần đo mỗi cửa sổ;
- tiêu chí ĐỦ/SAI/BẤT THƯỜNG.

**Test:**
- 282/282 với cc, c++, clang và clang++; ASan và UBSan với gcc và g++.
- Thêm 54 ca:
  - đảo thứ tự lỗi/LIVE, kể cả lỗi ở phần tử cuối;
  - 4 trạng thái;
  - vùng bổ sung;
  - 200/201 phần tử;
  - duyệt hết và dừng giữa chừng;
  - các kết quả của chuỗi quy app;
  - kết luận quan sát;
  - nhóm và "không áp dụng";
  - luồng thật mục 9.2 (ảnh sau có NIL kèm LIVE âm, theo 2 thứ tự, có và không có LỆCH);
  - NIL→LIVE và LIVE→NIL.
- Vòng lặp ObjC được mô phỏng bằng các hàm C trong test. Lớp và ABI thật chỉ có bằng chứng khi thử trên máy.

**Kiểm tra độ nhạy:** 130/131. Đột biến còn lọt là đột biến tương đương đã biết từ A.1 (cờ BẤT THƯỜNG độc lập).

**Thử trên xe:** chưa thử, cần cổng 2.

#### 0.2.5-12, vòng 1: sửa R1–R5 theo review 6421752881 của Codex (Claude, 19/12/2026)
- **R1 (giữ bằng chứng LIVE khi có ngoại lệ):**
  - Mỗi phần tử có `@try` riêng. Ngoại lệ ở một phần tử chỉ làm phần tử đó thành lỗi (`SC38SnapElemThrew`); vòng vẫn duyệt tiếp. Ngoại lệ khi duyệt cả tập thì dừng đọc (`SC38SnapAbort`).
  - **Mọi** LIVE đã xác thực được ghi **ngay** vào `xb[]` (`SC38SnapEvidenceLive`), trước khi đọc settings hay trạng thái hiển thị. Mỗi phần tử chỉ được đếm một lần.
  - `el[]` vẫn chỉ gồm phần tử trước lỗi đầu, nên quyết định của A.1 không đổi.
- **R2 (ngân sách):**
  - Chuỗi quy app chỉ chạy khi `SC38ObsAllowed` thoả: số lượt đã đọc + dự trữ xấu nhất của phần an toàn + 6 ≤ 3.000.
  - Dự trữ gồm: phần còn lại của ảnh trước; chi phí cố định; chọn mẫu (400 app × 4, cộng danh sách chạy); và, nếu ảnh trước còn có thể trọn, 4 lần gọi, mỗi lần kèm một ảnh sau đầy đủ.
  - Các hằng số là cận trên, lớn hơn mức đọc thực tế trong mã.
  - `SCSigOK` không tính lượt bị từ chối vì chạm trần vào bộ đếm thực đọc; số lượt từ chối được ghi riêng.
- **R3 (chốt trước khi gọi getter):** `SC38AttrGate` đòi đủ ba điều kiện: receiver đáp ứng, có method, và encoding đúng **nguyên văn** `@16@0:8`.
  - Có method nhưng receiver không đáp ứng, hoặc đáp ứng (forward) mà không có method: MÂU THUẪN, không gọi, không kết luận thiếu.
  - THIẾU chỉ khi không có method **và** không đáp ứng.
- **R4 (độ phủ):**
  - Mã thật và test dùng chung các hàm quyết định: `SC38SnapElem`, `SC38SnapElemThrew`, `SC38SnapAbort`, `SC38AttrGate`, `SC38ObsAllowed`.
  - Thêm đối chứng của Codex: ném trước `PutEx` và NIL đứng trước. Cả hai đều giữ YES.
  - Thêm luồng thật: ảnh sau của mẫu FRONT và mẫu OTHER, 2 thứ tự, có và không có LỆCH.
  - Thêm bảng 5 ca cho `SC38AttrGate`, bất biến ngân sách và biên chính xác.
  - **Giới hạn:** các dòng ObjC (gọi hàm, `@try`, gán `negSeenLive`) vẫn chỉ được kiểm khi biên dịch và khi thử trên máy.
- **R5 (log và hướng dẫn):**
  - Khi `diagDryRun` bật, khối metadata nền dùng 90 dòng, để 10 dòng cho A.2 (thực tế dùng 8). Khi tắt, giữ nguyên 100 dòng.
  - Ghi riêng lớp nơi xác nhận THIẾU, tức lớp gây DỪNG.
  - Khởi tạo `attrRecv` và `attrAbsent` nằm trong `@try`.
  - HUONG-DAN thêm: dừng khi BẤT THƯỜNG (kể cả kèm SAI); trên 100 ms thì tạm dừng kiểm log; 1 lượt.
- **Test:** 322/322 với cc, c++, clang và clang++; ASan và UBSan với gcc và g++. **Kiểm tra độ nhạy:** 144/145; đột biến còn lọt là đột biến tương đương đã biết từ A.1.

#### 0.2.5-12, sửa tập trung R2 theo quyết định của anh Đạt (Claude, 19/12/2026)
- **Căn cứ:**
  - review 6422028512 của Codex (vòng 2, vòng cuối);
  - tờ trình 7862298743;
  - quyết định "Sửa tối thiểu" của anh Đạt, khoảng 13:25 (PR #15, issuecomment-7863505706).
  - Không mở vòng 3.
- **R2:** mỗi ảnh sau đọc lại `allScenes` và có thể tới 200 phần tử. Vì vậy, khi ảnh trước còn có thể trọn, không có ngân sách nào chứng minh được là dư.
  - `SC38ObsAllowed` giờ **chỉ** cho phép khi ảnh trước đã có lỗi đầu. Khi đó ứng viên không thể được gọi, nên không có ảnh sau.
  - Dự trữ = phần còn lại của ảnh trước + chi phí cố định + chọn mẫu.
- **Điều chỉnh kỳ vọng test (AGENTS.md 4.1):**
  - Ca "6 scene, ảnh còn có thể trọn": cũ là cho phép quan sát; mới là **không**.
  - Lý do: cận của ảnh sau không chứng minh được.
  - Ảnh hưởng: LIVE nằm trước NIL đầu không được kiểm chéo; nếu không có LIVE sau NIL thì kết luận THIẾU DỮ LIỆU.
  - Ý kiến Reviewer: Codex nêu đây là ví dụ sửa tối thiểu.
  - Quyết định: anh Đạt duyệt như trên.
- **Thêm cùng lần sửa:**
  - test so hai đường bật/tắt thống kê trên chuỗi kích thước ảnh sau biến thiên, gồm phản ví dụ 6 → 200/200/165 của Codex: không tiêu ngân sách an toàn, LIVE cuối vẫn đọc được trong trần;
  - mã ngoại lệ phần tử trung tính `SC38_EL_THREW` ("ngoai le / khong doc duoc"), không còn ghi "getter thieu/sai ABI";
  - đối chứng R4 thêm LỆCH trên chính mẫu có ảnh sau (FRONT/OTHER), giữ nguyên ca LỆCH trên OTHER.
- **Test:** 333/333 với cc, c++, clang và clang++; ASan và UBSan với gcc và g++. **Kiểm tra độ nhạy:** 145/146; đột biến còn lọt là đột biến tương đương đã biết.
