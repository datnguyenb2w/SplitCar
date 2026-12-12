# SplitCar – chia đôi màn hình CarPlay (bản thử nghiệm 0.1.0)

Tweak cá nhân, viết mới từ đầu. Phần đưa app lên màn hình CarPlay dựa trên dự án mã nguồn mở
**carplay-cast / CarPlayEnable** của Ethan Arbuckle (giấy phép Apache 2.0, xem file LICENSE).

Máy mục tiêu: iPhone X, iOS 16.7.10, Dopamine (rootless).

## Cách dùng trên xe
1. Cắm CarPlay. Sau khoảng 3–5 giây sẽ có **bong bóng xanh** ở góc màn hình xe (kéo để đổi chỗ).
2. Chạm bong bóng → vào chế độ chia đôi. Lần đầu sẽ hiện danh sách app để chọn bên trái, rồi chạm ô
   "＋ Chọn ứng dụng" để chọn bên phải.
3. Thanh dock bên trái (từ trên xuống):
   - **Icon app trái / Icon app phải**: chạm để đổi app cho bên đó
   - **⇄**: đổi chỗ hai bên
   - **▯▯**: đổi tỉ lệ 50/50 → 60/40 → 40/60
   - **Chế độ hiển thị**: *kéo giãn* (ổn định hơn, hình có thể méo) ↔ *vừa khung* (app tự dàn lại trang, có thể không ăn trên một số app)
   - **⊗**: đóng chia đôi, trở về CarPlay gốc (bong bóng vẫn còn)
4. App đã chọn được nhớ cho lần sau.

## Cài đặt
- File `.deb` đi kèm đã build sẵn cho arm64 (iPhone X). Chép vào máy, mở bằng **Sileo** hoặc Filza để cài, rồi respring.
- **Trước khi cài**: biết cách cứu máy nếu bị lặp respring: khởi động lại máy (thoát jailbreak) hoặc tắt
  *Tweak Injection* trong cài đặt app Dopamine, rồi gỡ SplitCar bằng Sileo.

## Tự build lại (chỉ có máy Windows)
Cách dễ nhất, không phải cài gì:
1. Tạo tài khoản GitHub, tạo repo riêng tư, tải toàn bộ thư mục này lên.
2. Vào tab **Actions** → workflow *Build SplitCar* sẽ tự chạy (hoặc bấm *Run workflow*).
3. Chạy xong, tải file `SplitCar-deb` ở mục Artifacts.

Cách 2: cài WSL (Ubuntu) rồi cài Theos theo https://theos.dev/docs/installation-linux, sau đó `make package FINALPACKAGE=1`.

## Khi bị lỗi – gửi lại những thứ này
- Ảnh chụp dòng chữ đỏ "SplitCar lỗi: …" trên màn hình xe (nếu có).
- Log: cài app **Console** hoặc dùng `oslog` qua terminal (NewTerm), lọc chữ `[SplitCar]`.
- Nếu respring: file crash trong Cài đặt → Quyền riêng tư → Phân tích & cải tiến → Dữ liệu phân tích (tìm `SpringBoard-...`).

## Giới hạn đã biết
- Chưa được chạy thử trên máy thật. iOS 16 đổi tên nhiều class CarPlay, nên có thể phải sửa vài vòng.
- Chạy 2 app + CarPlay cùng lúc tốn RAM; iPhone X (3 GB) có thể tự tắt một app nặng.
- App có DRM (Netflix…) sẽ hiện màn đen.
- Một app không thể vừa chạy trên xe vừa trên iPhone; iPhone sẽ hiện "Đang chạy trên màn hình xe".

## Công tắc hook và chế độ an toàn (từ 0.2.3)
File: `/var/mobile/Library/Preferences/vn.splitcar.plist` (mở bằng Filza; file chỉ xuất hiện sau lần dùng đầu tiên, có thể tự tạo).
- `hookKeepAlive`, `hookRotationGuard`, `hookPlaceholder` (Boolean, mặc định YES). Đặt NO rồi respring để tắt từng nhóm.
- `safeMode`: tweak tự đặt YES nếu SpringBoard chết 3 lần liền trong vòng 30 giây sau khởi động. Khi đó SplitCar **không cài hook nào trong SpringBoard và không hiện bong bóng**. App đã bị ép hướng xoay từ phiên trước sẽ được trả về hướng mặc định khoảng 3 giây sau khi SpringBoard khởi động. Muốn gỡ sạch hoàn toàn thì gỡ gói bằng Sileo. Sửa thành NO rồi respring để bật lại.
- Respring tay 3 lần liền trong 30 giây cũng bị tính là lỗi. Mỗi lần respring nên cách nhau hơn 30 giây.
- Bị respring: tắt lần lượt từng hook để tìm hook gây lỗi, rồi báo lại kèm file crash.

## Xung đột với tweak khác
CarBridge, CarPlayEnable, SidePlay cũng đưa app lên CarPlay và can thiệp cùng chỗ với SplitCar. Khi thử SplitCar, nên **tắt các tweak đó** (gỡ tạm, hoặc dùng Choicy để tắt chúng trong SpringBoard). Nếu phát hiện chúng, SplitCar sẽ hiện cảnh báo đỏ trên màn hình xe.

## Đọc log
Tìm các dòng `[SplitCar]`: `Hook ...` / `BO QUA hook ...` (hook nào chạy được trên iOS của anh), `[window] ...`, `[slot] ...` (tạo, cập nhật, giải phóng từng app).

## Gói thăm dò SplitCar Probe (cho cách B)
- Gói riêng `vn.splitcar.probe`, chỉ chạy trong process CarPlay. Từ probe2: **thụ động hoàn toàn** (không hook), chỉ đọc thông tin class/hàm và ghi log.
- Log: `/var/mobile/Library/Logs/SplitCar/probe-*.log` (dự phòng `/var/tmp/SplitCar/`). Tối đa 3 file × 8 MB.
- Lần cắm xe đầu tiên sau khi cài sẽ dump đầy đủ; những lần sau chỉ ghi gọn. Muốn dump lại: xoá file `.dumped-*` trong cùng thư mục.
