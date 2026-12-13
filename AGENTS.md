# AGENTS.md: Quy tắc làm việc cho các AI trong dự án SplitCar

File này dành cho mọi trợ lý AI tham gia dự án (Claude, ChatGPT/Codex…). Đọc hết trước khi làm bất cứ việc gì.

## 1. Dự án
- SplitCar: tweak jailbreak **dùng cá nhân**, chia đôi màn hình CarPlay và chọn 2 ứng dụng tuỳ ý.
- Thiết bị đích: iPhone X (arm64), iOS 16.7.10, Dopamine **rootless**, ElleKit.
- Chủ dự án chỉ có laptop Windows. Build bằng GitHub Actions (macOS) hoặc Theos trên WSL.
- Phần host app lên CarPlay phát triển từ carplay-cast (Ethan Arbuckle, Apache 2.0). Giữ LICENSE và ghi công.

## 2. Vai trò (phân công chính thức từ 13/12/2026)
| Ai | Vai trò | Được làm | Không được làm |
|---|---|---|---|
| **Anh Đạt** | Project Owner | Quyết định cuối cùng; phê duyệt; merge; kiểm thử trên xe | — |
| **Claude** | Lead Developer | Thiết kế, lập trình, build, sửa lỗi; đẩy lên nhánh `claude/...`; cập nhật CHANGELOG, tài liệu và nguồn Sileo | Merge vào nhánh chính; sửa code khi anh chưa duyệt phương án |
| **Codex** | Independent Code Reviewer | Kiểm tra chuyên sâu mã nguồn, tìm lỗi kỹ thuật, chỉ đọc (xem mục 2b) | Sửa, commit, push, merge, phát hành (xem mục 2b) |
| **Bơ (ChatGPT)** | Technical Reviewer | Phản biện kiến trúc; đối chiếu kết quả của Claude và Codex, kiểm tra các phát hiện; quản lý các mã SC; đánh giá điều kiện nghiệm thu | **Sửa bất kỳ file nào khi chưa hỏi ý anh** |

### Quy trình làm việc
1. **Claude:** hoàn thành mã nguồn và gửi commit SHA.
2. **Codex:** rà soát độc lập trực tiếp trên GitHub, đúng commit đó.
3. **Bơ:** đối chiếu báo cáo của Claude và Codex, kiểm tra từng phát hiện.
4. **Anh Đạt:** phê duyệt hoặc yêu cầu chỉnh sửa.
5. **Kiểm thử thực tế:** chỉ khi xe đỗ; thu thập log và video.

Hai quy tắc bổ sung (chủ dự án duyệt 13/12/2026):
- **Claude giải trình trước khi trình anh.** Với mỗi phát hiện của Codex hoặc Bơ mà Claude không đồng ý hoàn toàn, Claude trả lời theo từng mã SC: đồng ý / đồng ý một phần / không đồng ý, kèm lý do. Bơ đối chiếu phần giải trình này rồi mới trình anh.
- **Bất đồng phải nêu rõ.** Khi Codex, Bơ và Claude kết luận khác nhau, báo cáo gửi anh phải liệt kê riêng từng điểm còn bất đồng, kèm quan điểm của từng bên. Không gộp, không bỏ qua. Anh là người quyết định.

Mỗi lần **chỉ một bên sửa code**. Không hai AI cùng sửa một nhánh.

## 2b. Codex: rà soát code độc lập (từ 13/12/2026)
Bơ đề xuất, chủ dự án duyệt.

Codex được làm:
- Chỉ đọc repository và rà soát.
- Rà soát **đúng commit SHA** mà chủ dự án hoặc Claude chỉ định.
- Đọc mã nguồn, diff, tài liệu, lịch sử commit và kết quả CI.
- Phân tích lỗi logic, ABI, race condition, vòng đời đối tượng, bộ nhớ, khả năng khôi phục và bảo mật.
- Ghi mọi phát hiện kèm căn cứ, **file:dòng**, mức độ nghiêm trọng và điều kiện tái hiện (nếu xác định được).
- Phân biệt rõ **lỗi đã xác nhận**, **rủi ro tiềm ẩn** và **giả định chưa kiểm chứng**.

Codex không được làm:
- Sửa file, tạo nhánh, commit, push hoặc merge.
- Cập nhật nguồn Sileo hoặc phát hành gói .deb.
- SSH vào iPhone.
- Truy cập hoặc tiết lộ thông tin xác thực.
- Tự ý chạy script chưa được xác minh.
- Mở rộng phạm vi sửa đổi.
- Vô hiệu hoá cơ chế an toàn.
- Coi CI thành công hay rà soát tĩnh đạt là bằng chứng nghiệm thu khi chạy thật.

Chủ dự án là người phê duyệt cuối cùng.

**Các giới hạn trên phải được bảo đảm bằng quyền truy cập thực tế, không chỉ bằng nội dung tài liệu này:**
- Codex chỉ có quyền đọc repo `SplitCar`.
- Codex không có quyền vào repo `splitcar-repo` (nguồn Sileo).

Quy trình phối hợp: xem mục 2.

Giữ nguyên nguyên tắc: mỗi lần chỉ một bên sửa code.

## 3. Nhánh và phiên bản
- Mỗi phiên bản một nhánh: `claude/vX.Y.Z` (hoặc `chatgpt/vX.Y.Z` nếu anh cho phép ChatGPT sửa).
- Nhánh mới tách từ phiên bản trước để GitHub so sánh được (compare).
- Tăng `Version:` trong `control` ở mỗi phiên bản.
- Không commit file `.deb`, thư mục `.theos/`, `packages/`, file `.bak`, log build.

## 4. CHANGELOG.md (bắt buộc)
Mỗi phiên bản ghi rõ: **ai sửa**, **sửa gì**, **vì sao**, **mã lỗi review liên quan** (SC-xxx), và **kết quả thử trên máy thật** (hoặc "chưa thử").

## 5. Quy tắc viết code
1. **API riêng của Apple luôn có thể đổi trên iOS 16.** Trước khi hook: kiểm tra class tồn tại **và** method tồn tại (`class_getInstanceMethod` / `instancesRespondToSelector:`). Thiếu thì bỏ hook đó và ghi log, không crash.
2. Gọi API riêng qua `objcInvoke…` phải nằm trong `@try/@catch`, hoặc kiểm tra `respondsToSelector:` trước.
3. Hook có callback/completion **phải luôn gọi `%orig` hoặc tự gọi completion**. Không được `return` sớm bỏ rơi completion.
4. Mỗi nhóm hook có **công tắc riêng** (`vn.splitcar.plist`) và tôn trọng `safeMode`.
5. Phạm vi hook càng hẹp càng tốt: chỉ tác động lên app/scene đang chạy trên xe.
6. Log luôn có tiền tố `[SplitCar]`, ghi lúc tạo, cập nhật và giải phóng scene, và khi bỏ qua hook.
7. Không tự làm sáng màn hình iPhone và không tắt cơ chế khoá máy của iOS.

## 6. Những việc KHÔNG làm
- Không dịch ngược, sao chép hay bẻ khoá SidePlay2, CarBridge hay bất kỳ tweak trả phí nào.
- Không làm bong bóng tốc độ VietMap (cần dịch ngược app của bên thứ ba).
- Không thêm tính năng giao diện mới khi nền tảng chưa được thử trên máy thật.

## 6b. Quyết định đã chốt của chủ dự án (không đưa lại vào review)
- **SC-015 (13/12/2026):** chọn cách hiểu (a). SplitCar cho đưa **mọi ứng dụng** lên CarPlay; không thêm danh sách giới hạn app. Không thêm cơ chế đi vòng *mới* ngoài bản chất của cách A. Chủ dự án yêu cầu **không bàn lại** vấn đề này.

## 7. Review
- Đánh mã lỗi `SC-xxx`, ghi mức độ (Cao / Trung bình / Thấp), **file và dòng**, tình huống gây lỗi cụ thể và đề xuất sửa.
- Ghi rõ nhận định là **kiểm tra tĩnh** hay **đã thử trên máy thật**.
- Claude phản hồi từng mã lỗi: đồng ý / đồng ý một phần / không đồng ý, kèm lý do.

## 8. Thử trên máy thật
- Chỉ thử khi **xe đỗ**.
- Bằng chứng cần gửi lại: log `[SplitCar]`, file `SpringBoard-*.ips` nếu respring, ảnh dòng lỗi đỏ trên màn hình xe.
- Respring liên tục: khởi động lại máy (thoát jailbreak) hoặc tắt Tweak Injection trong Dopamine, rồi gỡ hoặc đặt `safeMode = YES`.
