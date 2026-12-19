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
   - **⊗**: đóng chia đôi, trở về CarPlay gốc (bong bóng vẫn còn). *Từ 0.2.5: thay bằng nút **🏠 về CarPlay** màu xanh ở trên cùng dock.*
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

## Công tắc hook và chế độ an toàn (từ 0.2.5)
File: `/var/jb/var/mobile/Library/Preferences/vn.splitcar.plist` (mở bằng Filza).
- **Đường dẫn này đúng với máy anh Đạt (Dopamine rootless)**, quan sát được ở NV-02 ngày 15/12/2026. SplitCar đọc cài đặt theo tên `vn.splitcar` qua iOS; vị trí file thật do môi trường jailbreak quyết định, nên máy khác có thể khác.
- **Không tự tạo thêm bản** plist ở chỗ khác. **Không xoá file plist nào chỉ dựa vào đường dẫn**: nếu thấy hai bản hoặc không chắc bản nào đang được dùng, chụp màn hình Filza gửi Claude để kiểm bằng log trước.
- Sửa xong thì vào Dopamine bấm **Reboot Userspace** (chỉ respring có thể chưa đủ vì iOS giữ bản cài đặt cũ trong bộ nhớ). **Kiểm hiệu lực bằng log** sau khi khởi động lại, ví dụ dòng `Nap vao SpringBoard` cho biết công tắc hook đang bật hay tắt.
- `hookKeepAlive`, `hookRotationGuard`, `hookPlaceholder`, `hookCallMinimize` (Boolean, mặc định YES). Đặt NO rồi respring để tắt từng nhóm.
- `hookCallMinimize`: khi có cuộc gọi, SplitCar tự thu nhỏ để lộ giao diện cuộc gọi của CarPlay, và không cho mở chia đôi trong lúc gọi. Không xác định được trạng thái cuộc gọi thì coi như **đang có cuộc gọi**. Nếu iOS không cho theo dõi cuộc gọi, chia đôi bị khoá (bong bóng đỏ). Đặt NO nghĩa là anh chủ động bỏ cơ chế này; log sẽ ghi cảnh báo.
- `diagDryRun` (từ 0.2.5-7, mặc định YES): khi chạm bong bóng đang khoá, ghi một lần khối chẩn đoán `SC-038 DO KHO`. Chỉ đọc, không mở khoá. Đặt NO để tắt.
- `safeMode`: tweak tự đặt YES khi:
  - SpringBoard chết 3 lần liền trong vòng 30 giây sau khởi động, **hoặc**
  - 2 phiên chia đôi liên tiếp kết thúc bất thường (crash hoặc respring khi đang chia đôi).
  Khi đó SplitCar **không cài hook nào trong SpringBoard và không hiện bong bóng**. App bị ép hướng xoay từ phiên trước được trả về hướng mặc định sau khoảng 3 giây. Sửa `safeMode` thành NO rồi respring để bật lại. Muốn gỡ sạch hoàn toàn thì gỡ gói bằng Sileo.
- Lưu ý: tweak không phân biệt được respring do anh bấm với crash. Respring tay 3 lần trong 30 giây, hoặc respring 2 lần khi đang chia đôi, cũng bị tính là lỗi.
- Bị respring: tắt lần lượt từng hook để tìm hook gây lỗi, rồi báo lại kèm file crash.

## Tự kiểm tra khi khởi động (từ 0.2.5)
- Mỗi lần SpringBoard khởi động, tweak kiểm tra chữ ký của khoảng 25 hàm riêng của iOS mà nó dùng. Log có dòng `TU KIEM: x/y API khop`.
- So khớp **chính xác** chữ ký (không gộp các kiểu số nguyên khác nhau).
- Lệch hàm tạo cửa sổ: **không hiện gì** trên màn hình xe, chỉ ghi log.
- Lệch hàm host app, hoặc không theo dõi được cuộc gọi: hiện **bong bóng đỏ có dấu ⚠**. Chạm vào không mở gì. Gửi log (các dòng `TU KIEM LOI`, `CHIA DOI BI KHOA`) cho Claude.
- App không khởi động xong sau 20 giây: ô đó tự huỷ và báo lỗi đỏ.
- Hook nào lệch chữ ký thì bị bỏ qua (`BO QUA hook …`), tweak vẫn chạy phần còn lại.

## Xung đột với tweak khác
CarBridge, CarPlayEnable, SidePlay cũng đưa app lên CarPlay và can thiệp cùng chỗ với SplitCar. Khi thử SplitCar, nên **tắt các tweak đó** (gỡ tạm, hoặc dùng Choicy để tắt chúng trong SpringBoard). Từ 0.2.5: CarBridge là cấu hình dự kiến nên chỉ ghi log. SidePlay/CarPlayEnable thì hiện cảnh báo đỏ một lần mỗi phiên. Không mở cùng một app ở CarBridge (hoặc CarPlay gốc) và SplitCar cùng lúc.

## Giới hạn đã biết trên iOS 16.7.10 (kết quả T1, 13/12/2026)
- Thiếu hàm tạo scene `_sceneIdentityForApplication:createPrimaryIfRequired:` (Apple bỏ từ iOS 16.3), nên **chia đôi đang bị khoá (bong bóng đỏ)**, chờ bản 0.2.5-7.
- Thiếu `SBMainDisplaySceneLayoutViewController`: chữ "Đang chạy trên màn hình xe" trên iPhone (placeholder) không hoạt động.
- Thiếu `_layoutStateManager`: không gắn được `FBSceneMonitor`; việc phát hiện app bị tắt dựa vào bộ kiểm tra mỗi 3 giây.
- Từ 0.2.5-6: khi thiếu hàm lõi, file log có thêm một khối `CHAN DOAN SC-038` liệt kê các hàm liên quan (chỉ đọc tên, không gọi). Gửi khối này cho Claude.

## Kịch bản thử 0.2.5-7.4 (chỉ khi xe đỗ; KHÔNG thử 0.2.5-7 tới 0.2.5-7.3)

**Điều kiện dừng ngay** (theo Bơ). Gặp một trong các trường hợp sau thì rút cáp, respring, gửi log:
- lớp phủ che giao diện CarPlay gốc, chạm vào CarPlay không ăn;
- trạng thái khoá không đúng dự kiến, ví dụ bong bóng mở được chia đôi;
- crash hoặc respring;
- không khôi phục được hệ thống.

**Cách khôi phục:**
- Rút cáp CarPlay.
- Nếu vẫn không ổn: dùng Choicy tắt SplitCar trong SpringBoard, hoặc gỡ gói bằng Sileo.
- Nếu SpringBoard respring liên tục: khởi động lại máy để thoát jailbreak.
Trước khi thử: dùng Choicy tắt SidePlay2 trong SpringBoard, CarPlay và CarPlayTemplateUIHost.

| Mã | Thao tác | Cần gửi |
|---|---|---|
| T1 | Mở sẵn một app nhạc trên iPhone, rồi cắm cáp. Kiểm tra: bong bóng nhỏ, chạm được mọi chỗ khác của CarPlay. Log có dòng `#n san sang (bong bong 56x56, da kiem tra SAU KHI HIEN)`. Lưu ý: từ 0.2.5-7.4, sau một thông báo ngắt mơ hồ bong bóng có thể **không hiện** cho tới lần cắm cáp sau. Đây là thiết kế (fail-closed), không phải lỗi. | log |
| T3a | Chạm bong bóng một lần. Bong bóng vẫn khoá, đó là đúng. | log (khối `SC-038 DO KHO`) |
| T4 | Rút cáp, chờ 5 giây, cắm lại. **Lặp lại 5 lần**, quay video cả màn hình xe lẫn tay rút cáp. Thêm 1 lần: rút cáp rồi chờ đủ 70 giây mới cắm lại. | video và log |
| T5 | Nhờ người gọi FaceTime âm thanh (máy chỉ dùng sim data) khi CarPlay đang kết nối. Ghi rõ app gọi. | log |

Khi đọc log T4, tìm các dòng `[ket noi]` (thông báo, kiểm tra, chẩn đoán sau hành động) và `[window] #n ...`. Mỗi cửa sổ có số `#n`. Đếm số dòng `tao`, `BAT DAU teardown`, `teardown: HOAN TAT` / `CHUA HOAN TAT` (kèm trạng thái từng bước) và `dealloc` qua các lần rút cắm. Cắm lại thì chỉ có bong bóng hiện lên, chia đôi không tự mở. Có crash thì gửi kèm `SpringBoard-*.ips`.

## Lấy log bằng Filza (từ 0.2.5-4)
- Thư mục: `/var/mobile/Library/Logs/SplitCar/`. File `splitcar-<ngày giờ>-<PID>.log`, mỗi lần SpringBoard khởi động một file mới (tên không trùng).
- Giữ tối đa 5 file × 2 MB (kể cả dòng báo cắt), tự xoá file `splitcar-*.log` cũ nhất. **Không đụng** tới `probe-*.log` hay `.dumped-*`. Nếu không xoá được file cũ, SplitCar **không tạo thêm file** trong lần chạy đó.
- Dòng đầu file ghi phiên bản, commit, model máy, iOS, PID, Session ID và trạng thái các công tắc. `safeMode` ở header là trạng thái **ban đầu**; dòng `[khoi dong] safeMode sau kiem tra` ngay sau đó là trạng thái thật sau khi kiểm tra crash.
- Không ghi UDID, serial hay tên máy. UUID và chuỗi hex dài được thay bằng `<id>`. **Giới hạn:** bộ lọc này không phải cơ chế ẩn danh toàn diện. Log vẫn có bundle ID app, thời gian thao tác, model máy và phiên bản iOS. Nên đọc lại trước khi gửi cho người khác.
- Vẫn ghi khi ở chế độ an toàn, để biết lý do.
- Ghi lỗi (hết dung lượng, mất quyền) thì tắt ghi file cho tới lần khởi động sau; log hệ thống vẫn chạy bình thường.
- Nếu SpringBoard crash đột ngột, **vài dòng cuối có thể bị mất** vì ghi bất đồng bộ.
- Tắt: đặt `fileLog = NO` trong `vn.splitcar.plist` rồi respring.
- Trước khi gửi log, anh nên lướt qua một lượt.

## Đọc log
Tìm các dòng `[SplitCar]`: `TU KIEM …` (API), `Hook …` / `BO QUA hook …` (hook nào chạy được), `[ket noi] …` (cắm/rút), `[window] …`, `[slot] …` (tạo, cập nhật, giải phóng, kiểm tra app còn sống), `[cuoc goi] …`. Log giới hạn tần suất khoảng 20 dòng mỗi giây và tối đa 5000 dòng mỗi lần chạy. Từ 0.2.5-4, log được ghi **cả** vào hệ thống log của iOS (dung lượng do iOS quản lý) **và** vào file riêng của SplitCar (xem mục "Lấy log bằng Filza").

## Gói thăm dò SplitCar Probe (cho cách B)
- Gói riêng `vn.splitcar.probe`, chỉ chạy trong process CarPlay. Từ probe2: **thụ động hoàn toàn** (không hook), chỉ đọc thông tin class/hàm và ghi log.
- Log: `/var/mobile/Library/Logs/SplitCar/probe-*.log` (dự phòng `/var/tmp/SplitCar/`). Tối đa 3 file × 8 MB.
- Lần cắm xe đầu tiên sau khi cài sẽ dump đầy đủ; những lần sau chỉ ghi gọn. Muốn dump lại: xoá file `.dumped-*` trong cùng thư mục.

## 0.2.5-8 • NV-01 • Kiểm chứng khung bong bóng

Chỉ dùng đúng gói CI đã được anh Đạt duyệt tại cổng 2. Đối chiếu SHA nguồn, SHA-256 của file, Package và Version. Xe đỗ, SidePlay2 tắt như hướng dẫn trên. Giữ khóa chia đôi. Không sửa preferences để tạo lỗi trên xe.

1. T1 trước. Kiểm tra bong bóng, trạng thái khóa và thao tác CarPlay gốc. Chỉ làm T4 sau khi Bơ đánh giá T1 đạt.
2. Respring trước T4. Quay video thao tác và màn hình. Kiểm tra kéo lần lượt tới giữa màn hình, sát mép phải và sát góc trên trái. Ghi vị trí trước mỗi lần rút. Kiểm tra vị trí được khôi phục sau từng lần cắm.
3. Rút cáp, chờ 5 giây, cắm lại. Làm đủ 5 chu kỳ. Thêm một chu kỳ có bong bóng đang hiện trước khi rút, chờ đủ 70 giây rồi cắm lại. Giữ log trọn bài thử.
4. Theo từng số cửa sổ, ghép dòng [frame] drag, collapse, publish với [window]. Đối chiếu nguồn, scale s, input trước chuẩn hóa, local sau chuẩn hóa, target và actual. Hai khung phải khớp chính xác và rộng, cao 56 point. Ghi ngay s ở T1. Kiểm tra x, y của target là điểm nguyên trong hệ màn hình. Với gốc vùng lẻ thì local có thể lẻ. Scale phân số có thể cần bước lớn hơn 1 point hoặc không có vị trí hợp lệ. Nếu thiếu dòng log, ghi rõ thiếu bằng chứng. Không suy diễn UIKit đã làm tròn từ dữ liệu mô phỏng.
5. Mọi chu kỳ hợp lệ phải hiện lại bong bóng, không mở chia đôi, không che hay cản CarPlay, không crash hoặc respring bất thường. Nếu bong bóng mất, ghi không đạt chức năng kể cả khi fail-closed hoạt động đúng. Không tính những lần bị cờ chặn là đạt.

Dừng ngay nếu thấy LOP PHU KHONG AN TOAN, mất tương tác, che CarPlay, khóa sai, crash/respring hoặc không khôi phục được. Rút cáp và áp dụng phần cách khôi phục ở trên. Gửi video, log và SpringBoard-*.ips nếu có. Không đặt lại cờ để tiếp tục cùng bài thử. NV-02 được đánh giá riêng.

## 0.2.5-9 • NV-02 • Chẩn đoán vòng đời màn hình (chỉ ghi log)

Bản này **không đổi hành vi**. Nó chỉ thêm log chẩn đoán, và log chỉ ghi khi bật công tắc. Chỉ thử theo đúng bản đã được duyệt ở cổng 2, khi xe đỗ.

**Công tắc** `diagScreenLife` trong `vn.splitcar.plist` (đường dẫn: xem mục "Công tắc hook và chế độ an toàn"):
- **Mặc định TẮT** (không có khoá). Khi tắt, SplitCar chạy y như 0.2.5-8, log không có dòng `[diag]`.
- **Bật:** dùng Filza thêm khoá `diagScreenLife`, kiểu **Boolean**, giá trị **YES**. Sau đó **Reboot Userspace** (Dopamine). Chỉ kiểu Boolean mới bật được. Số (1, 2, 1.0), chuỗi "YES" hay mảng đều bị coi là TẮT.
- **Tắt lại:** xoá khoá hoặc đặt NO, rồi Reboot Userspace. Kiểm lại: log mới **không** có dòng `BAT chan doan`.

**T1 (công tắc TẮT):** làm như T1 của 0.2.5-8. Log **không được có** dòng `[diag]`.

**T4b (công tắc BẬT, respring trước, quay video có thấy tay rút cáp):**
1. **(a) Có cửa sổ:** cắm cáp, chờ bong bóng hiện. Rút cáp, **chờ 10 giây**, rồi cắm lại. Làm **3 lần**. Thêm 1 lần chờ **70 giây**.
2. **(b) Không có cửa sổ:** trước tiên **rút cáp và chờ bong bóng cũ biến mất hẳn** (log có `teardown: HOAN TAT` của cửa sổ cuối). Sau đó cắm cáp rồi **rút ngay trong khoảng 2 giây**, trước khi bong bóng kịp hiện. Làm **2 lần**.
   - Một lần chỉ được tính là (b) khi log cho thấy **cả hai** điều sau:
     - dòng `[diag] S1 ket noi` và `[diag] S1 ngat` của lần đó đều có `cua_so_dang_chan_doan=#0`;
     - giữa hai dòng đó không có dòng `[window] #n tao`.
   - Thiếu một trong hai thì ghi lần đó là **"chưa xác minh"**, không tính là (b).
3. Gửi log `splitcar-*.log` kèm video. Trong video, đọc to hoặc ghi lại giờ mỗi lần rút cáp để đối chiếu với log.

**Đọc log:**
- `[diag] S1`: thông báo kết nối hoặc ngắt của màn hình, ghi **trước** khi SplitCar xử lý. Số `t=` là thời gian tính từ lúc máy khởi động, dùng để xếp thứ tự các dòng.
- `[diag] S2`: trạng thái scene trên màn hình xe.
- `[diag] S3`: cửa sổ SplitCar bị ẩn hoặc hiện.
- `[diag] S4`: mẫu 1 giây một lần, chỉ ghi khi có thay đổi.
- `[diag] S5`: thông tin lúc tạo cửa sổ.

Câu cần trả lời: **khi rút cáp, dòng nào đổi đầu tiên.**

**Giới hạn của log chẩn đoán:**
- Tối đa 200 dòng `[diag]` mỗi lần chạy, tối đa 5 dòng mỗi giây.
- Trong file, `[diag]` có hàng đợi riêng và giới hạn riêng **64 KB**, không lấy chỗ của log an toàn. Vì vậy khi bật chẩn đoán, file log có thể dài hơn 2 MB, tối đa thêm 64 KB.
- Dòng `[diag]` luôn có trong log hệ thống. Riêng trong file có thể **thiếu**: khi đó dòng `[diag]` kế tiếp sẽ ghi rõ "chi co trong log he thong".

**Cách hiểu kết quả:**
- **Không thấy dòng S2 không có nghĩa là iOS không gửi tín hiệu.** SplitCar chỉ ghi các scene liên kết được với màn hình hoặc cửa sổ của mình. Vì vậy ở lần (b), khi không có cửa sổ, S2 của màn hình mới có thể không được ghi.
- Dòng S4 có ghi "khong ghi duoc" nghĩa là đã có thay đổi bị mất trong khoảng đó. Khi ấy chỉ được kết luận là thiếu dữ liệu, **không** được gán thời điểm cho mẫu đó.

Dừng ngay theo các điều kiện dừng đã nêu ở trên (lớp phủ không an toàn, che CarPlay, crash).

## 0.2.5-10 • NV-03A • Đo khô danh tính scene (chỉ ghi log, vẫn khoá)

Bản này **không mở khoá chia đôi** và không đổi cách host app. Bong bóng vẫn đỏ. Thay đổi duy nhất: khối `SC-038 DO KHO lan k` khi chạm bong bóng đang khoá chọn được app để đối chiếu (iOS 16.7.10 không có `isRunning`), và có dòng `KET LUAN KHOI`. Mỗi cửa sổ chỉ đo **một lần** (lần chạm đầu tiên). Chỉ thử sau khi bản này được duyệt ở cổng 2, khi xe đỗ.

**Công tắc** `diagDryRun` (mặc định YES). Đặt NO thì không đo, khoá vẫn giữ.

**Bước thử (sau cổng 2).** Mỗi cửa sổ (số `#` trong log) chỉ đo **một lần**, ở **lần chạm bong bóng đầu tiên**. Vì vậy **không chạm bong bóng trước khi đã mở app cần đo**.
1. **Lần đo 1 (app A), gộp với T1:**
   - Cắm cáp, chờ bong bóng hiện. **Chưa chạm.**
   - Kiểm T1 bằng mắt: CarPlay gốc dùng bình thường, bong bóng đỏ, không che giao diện. Có dấu hiệu không an toàn thì dừng.
   - Trên iPhone: **mở khoá máy và mở app A** (ví dụ Bản đồ), để app A **đang hiện trên màn hình iPhone**.
   - Chạm bong bóng trên xe **một lần**. Kiểm: không mở chia đôi, CarPlay gốc vẫn dùng được (đây cũng là phần kiểm khoá của T1).
   - Nếu lỡ chạm trước khi mở app A: lần đo đó không dùng được. Rút cáp, cắm lại, chờ bong bóng mới (số `#` mới), rồi làm lại bước 1.
2. **Lần đo 2 (app B, cửa sổ mới):** rút cáp, cắm lại, chờ bong bóng hiện (log có `[window] #n san sang` với số `#` mới). **Chưa chạm.** Mở app B **khác app A** trên iPhone, để B đang hiện. Chạm bong bóng **một lần**.
3. Gửi file log. Ghi lại tên app A và app B đã mở.

**Đọc kết quả:** mỗi lần đo có một khối `SC-038 DO KHO lan k` kết thúc bằng `KET LUAN KHOI`:
- `DU` chỉ đúng trong khối đó. **Kết luận A chỉ đạt khi có 2 khối DU với 2 app phía trước khác nhau, trên 2 cửa sổ khác nhau**, và app phía trước trong log đúng là app anh đã mở.
- `MO HO`: thiếu bằng chứng (ví dụ không xác định được app phía trước, thiếu mẫu "chưa chạy", có mẫu KHONG RO, nhiều scene, không ghép được scene, khối dở dang hoặc hết ngân sách đọc). Thiếu khối, lặp cùng app hoặc không xác nhận được app cũng là MO HO.
- `SAI`: có trường LECH trên mẫu ổn định.
- `BAT THUONG`: quan sát thấy thay đổi ngoài dự kiến (ví dụ app "chưa chạy" có tiến trình sau lời gọi). Chỉ ghi nhận **có thay đổi**, không suy ra phép đo gây ra. SplitCar tự dừng các lần gọi còn lại trong khối. **Dừng thử và báo lại.**
- Kết quả DU **không** có nghĩa là có thể mở khoá hay gọi tạo scene; giai đoạn B cần hồ sơ riêng.

Dừng ngay nếu thấy LOP PHU KHONG AN TOAN, che CarPlay, khoá sai, crash/respring.

**Giới hạn chi phí của mỗi lần đo (0.2.5-10):**
- Tối đa 3000 lần đọc getter cho cả lần đo. Vượt thì dừng, ghi "HET NGAN SACH", khối là MO HO.
- Duyệt tối đa 400 app.
- Mỗi mẫu dương đếm tối đa 200 scene.
- Gọi ứng viên tối đa 4 lần, theo thứ tự: app phía trước, các app khác, mẫu "chưa chạy" **cuối cùng**.
- Danh sách lý do "KHONG RO" tối đa 8 mục, gộp ngay khi thu.
- Dòng `KET LUAN KHOI` ghi số lần gọi và số lần đọc.


## 0.2.5-11 • NV-03A.1 • Chẩn đoán bổ sung danh tính scene (chỉ ghi log, vẫn khoá)

Bản này **không mở khoá chia đôi**, không đổi đường host, không thêm hook. Bong bóng vẫn đỏ. Khối log đổi tên thành `SC-038 DO KHO (NV-03A.1) lan k`. **Chỉ thử sau cổng 2 riêng, khi xe đỗ, tối đa 2 lượt.**

**Khác với 0.2.5-10:**
- Trước mọi lời gọi, SplitCar chụp **ảnh scene** (dòng `anh truoc`) và ghi trạng thái: TRON VEN, hoặc lý do đầu tiên khiến ảnh không trọn vẹn (vị trí phần tử, loại lỗi, lớp).
- App phía trước lấy từ **2 nguồn chỉ đọc**: getter cũ, và scene đang hiển thị, không bị che, có client là ứng dụng, nằm trên màn hình chính (`displayIdentity.isMainDisplay`) và đúng vai trò (`UIApplicationSceneSettings`). Phần tử đang hiển thị mà không phân loại được thì nguồn 2 là KHONG RO. Dòng `app phia truoc` ghi kết luận:
  - `HAI NGUON KHOP`: hợp lệ.
  - `MOT NGUON + DOI CHUNG NGUOI THU`: getter cũ trả nil thật, nguồn 2 cho đúng 1 app. **Chỉ hợp lệ nếu app trong log trùng app anh đã ghi trước.**
  - `MAU THUAN` / `KHONG RO` / `KHONG CO`: không có app phía trước, khối là MƠ HỒ.
- Mẫu "app khác" chỉ được chọn khi ảnh trước có scene cùng app và cùng tiến trình. Không lọc theo tên app.
- Ảnh trước không trọn vẹn, không có app phía trước, hoặc không có mẫu "chưa chạy" thì **không gọi ứng viên** (`KHONG goi ung vien: chua co doi chung hop le`), và khối là MƠ HỒ.
- Sau **mỗi** lời gọi, SplitCar chụp lại **ảnh sau** (đọc mới):
  - mẫu dương: ghép đúng một scene;
  - mẫu phía trước: kiểm app **vẫn hiện, không bị che, cùng tiến trình**;
  - mọi mẫu: ảnh sau có client sống của app "chưa chạy" thì BAT THUONG.
- Mẫu phía trước mất điều kiện hoặc không đạt thì **dừng các lần gọi còn lại**.

**Bước thử (sau cổng 2):**
1. **Trước khi ra xe, ghi lại** tên app A và app B, rồi gửi cho Claude. Hai app phải khác nhau và có giao diện thường, ví dụ Zing MP3 và YouTube.
2. **Lần đo 1 (app A), gộp với T1:**
   - Cắm cáp, chờ bong bóng hiện. **Chưa chạm.**
   - Kiểm CarPlay gốc dùng bình thường.
   - Mở khoá iPhone, mở app A, để app A **đang hiện trên màn hình iPhone**. Không mở Trung tâm điều khiển hay thông báo che lên, và **giữ nguyên app A cho tới khi chạm xong**.
   - Chạm bong bóng **một lần**.
3. **Gửi log lượt 1 cho Claude và chờ** trước khi làm lượt 2. Claude xem:
   - có BAT THUONG, LOP PHU KHONG AN TOAN, hoặc thời gian > 100 ms không;
   - app phía trước trong log có **trùng app A anh đã ghi** không. Phải trùng ở **cả hai** chế độ: `HAI NGUON KHOP` và `MOT NGUON + DOI CHUNG NGUOI THU`. Kết quả máy đã cố định trong log trước, rồi mới đối chiếu;
   - có trở ngại chung chắc chắn lặp lại ở lượt 2 không, ví dụ ảnh trước luôn thiếu vì cùng một loại scene, hoặc getter hiển thị không tồn tại. Nếu có thì **dừng sớm**, không làm lượt 2.
4. **Lần đo 2 (app B, cửa sổ mới):** chỉ khi Claude báo làm tiếp.
   - Rút cáp, cắm lại, chờ bong bóng mới. **Chưa chạm.**
   - Mở app B, để app B đang hiện.
   - Chạm bong bóng một lần.
5. Gửi file log.

**Dừng:**
- **Dừng ngay** nếu thấy BAT THUONG (kể cả khi kèm SAI), LOP PHU KHONG AN TOAN, CarPlay bị che, khoá sai, crash hoặc respring.
- Lượt 1 có `SC-038 do kho: x ms` với x > 100 thì không làm lượt 2 cho tới khi Claude xem log.
- **Chỉ trình nghiệm thu** khi có **hai khối ĐỦ**, của **hai app khác nhau**, trên **hai cửa sổ khác nhau**, và app trong log trùng app đã ghi trước ở cả hai khối.
- Hết 2 lượt mà vẫn MƠ HỒ thì ghi lại và dừng A.1. **Không tăng số lượt**, không tự thử thêm.

**Giới hạn của bản này:**
- Chung trần 3.000 lượt đọc cho cả ảnh trước và các ảnh sau; vượt thì MƠ HỒ.
- Tối đa 200 phần tử mỗi ảnh, 4 lần gọi ứng viên, 8 lý do, 100 dòng metadata (có tối đa 10 dòng về hiển thị).
- Nguồn 2 của app phía trước và ý nghĩa của các getter hiển thị **chưa được chứng minh trên thiết bị**.

## 0.2.5-12 • NV-03A.2 • Quan sát scene không gắn tiến trình (chỉ ghi log, vẫn khoá)
Bản này **chỉ quan sát**: khoá chia đôi giữ nguyên, bong bóng vẫn đỏ. Nó tìm hiểu các scene không gắn tiến trình, loại đã làm NV-03A.1 ra MƠ HỒ. Kết quả chỉ dùng để quyết định làm A.3 hay dừng SC-038. Danh sách scene còn scene không gắn tiến trình thì tweak **không gọi** ứng viên.

**Thử 1 lượt, khi xe đỗ** (chỉ sau khi cổng 2 được duyệt):
1. **Trước khi ra xe:** nhắn Claude tên app sẽ mở. App này phải có giao diện thường, không mở trên màn hình xe. Vuốt tắt app đó trong trình chuyển app.
2. Kiểm `diagDryRun` không bị đặt NO (không có khoá này cũng được, mặc định là bật).
3. Cắm cáp, chờ bong bóng hiện, kiểm CarPlay gốc vẫn dùng bình thường (T1).
4. Mở app đã báo trên iPhone, để app đang hiện, **chạm bong bóng 1 lần**.
5. Rút cáp, gửi Claude file log mới nhất trong `/var/mobile/Library/Logs/SplitCar/`. **Không làm lượt 2.** Lượt 2 chỉ khi Claude đã đọc log, thấy lượt 1 hỏng do môi trường, và anh Đạt duyệt riêng.

**Dừng ngay** nếu thấy một trong các dấu hiệu sau: khoá chia đôi hoạt động sai; "LOP PHU KHONG AN TOAN"; CarPlay bị che, đơ hoặc mất tương tác; respring hoặc crash; không khôi phục được.

**Khi Claude đọc log:**
- Có **BẤT THƯỜNG**, kể cả kèm SAI: dừng, không làm thêm lượt.
- Thời gian đo **trên 100 ms** (dòng `SC-038 do kho: ... ms`): tạm dừng, kiểm log trước khi làm gì tiếp.
- Chỉ **1 lượt** sau cổng 2.

Trong log, khối `SC-038 DO KHO (NV-03A.2)` có các dòng `A.2 ...`:
- số phần tử đã xét, theo trạng thái;
- 3 bước quy app;
- kiểm chéo trên scene có tiến trình;
- nhóm của scene không gắn tiến trình (không ghi tên app);
- dòng `A.2 KET LUAN QUAN SAT`.

Claude đọc và trình kết quả.
