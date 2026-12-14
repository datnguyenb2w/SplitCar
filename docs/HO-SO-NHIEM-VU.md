# Mẫu hồ sơ nhiệm vụ SplitCar (Quy chế 2.0, AGENTS.md mục 6.1)

Mỗi nhiệm vụ lưu một file `docs/nhiem-vu/<MA>.md`. Cách làm:
- Sao chép toàn bộ khối dưới đây.
- Phần đầu YAML dùng cho SplitCar Control Center đọc tự động. **Giữ nguyên tên các khoá.**
- Mỗi khi trạng thái hoặc SHA thay đổi, cập nhật lại phần YAML.

```markdown
---
ma_nhiem_vu: NV-YYYYMMDD-01        # ví dụ NV-20261215-01
ma_sc: [SC-039.2]                   # các mã SC liên quan
tieu_de: "<mô tả ngắn>"
trang_thai: du-thao                 # du-thao | cho-cong-1 | dang-trien-khai | dang-ra-soat | cho-cong-2 | dang-thu | cho-cong-3 | dat | can-du-lieu-thiet-bi | hoan | chua-dat-an-toan | huy
developer: claude                   # claude | codex
reviewer: codex                     # khác developer (AGENTS.md 2.1)
tong_hop: bo
chu_du_an: anh-dat
commit_co_so: <SHA đầy đủ>          # đã được anh Đạt merge hoặc ghi rõ lý do
nhanh: claude/<ten>                 # hoặc codex/<ma-nhiem-vu>
quyen:
  ghi_nhanh: [claude/<ten>]         # chỉ các nhánh được ghi trong nhiệm vụ này
  cap_ngay: YYYY-MM-DD
  da_kiem_tra_thuc_te: false        # true sau khi kiểm tra quyền thật trên GitHub
  thu_hoi_ngay: null                # điền khi nhiệm vụ kết thúc
cong_1: { duyet: false, ngay: null }
cong_2: { duyet: false, ngay: null, sha_ban_thu: null, ci_run: null, sha256_deb: null }
cong_3: { duyet: false, ngay: null, ket_qua: null }
vong_phan_bien: 0                   # tối đa 2 (AGENTS.md 5)
sha_da_ra_soat: []                  # mỗi lượt rà ghi SHA; SHA đổi -> "can-doi-chieu-lai"
---

# <Mã nhiệm vụ>: <tiêu đề>

## 1. Vấn đề cần giải quyết
- Mô tả lỗi hoặc yêu cầu, kèm bằng chứng gốc (log, báo cáo, SHA).

## 2. Dữ liệu thực sự quan sát được
- Những gì đã thấy trên thiết bị hoặc trong log.
- Những gì **chưa** quan sát được.

## 3. Chính sách và bất biến (Bơ chốt, duyệt ở cổng 1)
- Hành vi bắt buộc.
- Hành vi khi thiếu dữ liệu (ví dụ fail-closed).
- Các bất biến an toàn. Tiêu chí phải độc lập với trạng thái nội bộ của mã đang kiểm.

## 4. Phạm vi
- **Được sửa:** …
- **Không thay đổi:** …
- **Điều kiện dừng:** …

## 5. Tiêu chí nghiệm thu
- Tiêu chí cho test tự động: ca nào, kết quả mong đợi.
- Tiêu chí cần thiết bị: T1, T4, …

## 6. Tình huống đối chứng do Reviewer nêu trước
- Các cặp tình huống không phân biệt được bằng dữ liệu quan sát, và hành vi đã chốt cho từng cặp.

## 7. Báo cáo triển khai (Developer)
- Commit SHA, diff, danh sách file.
- Kết quả từng ca test. Kiểm tra độ nhạy, ghi cả các lỗi cài vào mà test không bắt được.
- CI run, tên artifact, SHA-256 của file .deb.
- Giới hạn chưa xác minh. Chỉ khẳng định những gì đã kiểm.

## 8. Báo cáo rà soát (Reviewer)
| # | SHA | file:dòng | Phân loại | Tác động | Bằng chứng / ca test thất bại | Developer trả lời |
|---|---|---|---|---|---|---|
|   |     |           | xác nhận / tiềm ẩn / giả định / ngoài phạm vi / hoãn | cản thử / cản nghiệm thu / theo dõi |  | đồng ý / một phần / không, kèm lý do |

## 9. Bất đồng (Bơ lưu riêng từng điểm, AGENTS.md 5.1)
| Điểm | Claude | Codex | Bơ | Bằng chứng | Ảnh hưởng | Cần anh Đạt phân xử |
|---|---|---|---|---|---|---|

## 10. Tổng hợp của Bơ
- Phân loại sau tối đa hai vòng: Đạt / Cần dữ liệu thiết bị / Hoãn / Chưa đạt an toàn.

## 11. Quyết định của chủ dự án
- Cổng 1: …
- Cổng 2: …
- Cổng 3: …
- Thu hồi quyền: …
```
