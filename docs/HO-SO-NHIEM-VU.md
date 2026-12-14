# Mẫu hồ sơ nhiệm vụ SplitCar (Quy chế 2.0, AGENTS.md mục 6.1)

**Lưu hồ sơ ở đâu:**
- Lưu **ngoài commit đang được rà soát**: trong Project, trong Control Center, hoặc trong một commit tài liệu riêng sau khi đã chốt kết luận. Lý do: nếu sửa hồ sơ ngay trong commit đang rà thì SHA đổi, sinh ra vòng lặp cập nhật SHA (AGENTS.md mục 6.1).
- Tên file gợi ý: `docs/nhiem-vu/<ma_nhiem_vu>.md`.

**Phần YAML:**
- Dùng cho SplitCar Control Center đọc tự động. **Giữ nguyên tên các khoá.**
- YAML **chỉ là dữ liệu mô tả**. Không dùng YAML để cấp quyền (AGENTS.md mục 6.3).

**Hồ sơ tách ba phần riêng:**
- `cong_viec`: trạng thái công việc;
- `ky_thuat`: kết luận kỹ thuật;
- `chu_du_an`: quyết định của chủ dự án.

**Mục không áp dụng:** với nhiệm vụ chỉ sửa tài liệu, các mục CI, kiểm tra độ nhạy, mã SC hay thử thiết bị ghi `khong_ap_dung` và kèm lý do.

```markdown
---
yaml_phien_ban: 1
ma_nhiem_vu: NV-YYYYMMDD-01
loai: ma-nguon                  # ma-nguon | tai-lieu | chan-doan | phan-phoi
ma_sc: [SC-039.2]               # hoặc [] kèm ly_do_khong_ap_dung
tieu_de: "<mô tả ngắn>"

nguoi:
  developer: claude             # claude | codex
  reviewer: codex               # phải khác developer (AGENTS.md 2.1)
  tong_hop: bo
  chu_du_an: anh-dat

ma_nguon:
  commit_co_so: <SHA đầy đủ>
  co_so_da_merge: true          # false -> phải có ngoai_le_co_so
  ngoai_le_co_so: null          # { duyet_cong_1: <ngày>, ly_do: "...", pham_vi_ke_thua: "..." }
  nhanh: claude/<ten>
  sha_ban_giao_hien_tai: null   # SHA Developer bàn giao gần nhất

quyen:                          # chỉ là bản ghi; quyền thật phải cấu hình trên GitHub
  ghi_nhanh: []                 # danh sách nhánh được ghi trong nhiệm vụ này
  pr_phan_phoi: false           # quyền chuẩn bị PR vào splitcar-repo (cấp riêng mỗi lần)
  cap_ngay: null
  da_kiem_tra_thuc_te: false
  thu_hoi_ngay: null

cong_viec:
  trang_thai: du-thao           # du-thao | cho-cong-1 | dang-trien-khai | dang-ra-soat | cho-tong-hop | cho-cong-2 | dang-thu | cho-cong-3 | ket-thuc | huy
  vong_phan_bien: 0             # tối đa 2 vòng tự động (AGENTS.md 5)

ky_thuat:
  ra_soat:                      # một dòng cho mỗi lượt rà
    - { vong: 1, sha: <SHA>, nguoi: codex, ket_luan: chua-dat, hieu_luc: con-hieu-luc }   # hieu_luc: con-hieu-luc | can-doi-chieu-lai
  ket_luan_bo: null             # dat | can-du-lieu-thiet-bi | hoan | chua-dat-an-toan
  thay_doi_tieu_chi: []         # { ngay, tieu_chi_cu, tieu_chi_moi, ly_do, anh_huong, danh_gia_bo, duyet: anh-dat|chua }

chu_du_an:
  cong_1: { duyet: false, ngay: null }
  cong_2: { duyet: false, ngay: null, sha_nguon: null, ci_run: null, artifact: null, sha256_deb: null }
  cong_3: { duyet: false, ngay: null, ket_qua: null }
  merge: { quyet_dinh: null, sha: null, ngay: null }
  nghiem_thu: { quyet_dinh: null, ngay: null }
  cap_nhat_sileo: { quyet_dinh: null, sha256_deb: null, pr: null, ngay: null }
  phat_hanh: { quyet_dinh: null, ngay: null }
  lich_su: []                   # { ngay, quyet_dinh, noi_dung }

khong_ap_dung: []               # vd: [{ muc: ci, ly_do: "nhiệm vụ chỉ sửa tài liệu" }]
---

# <Mã nhiệm vụ>: <tiêu đề>

## 1. Vấn đề cần giải quyết
- Mô tả lỗi hoặc yêu cầu, kèm bằng chứng gốc (log, báo cáo, SHA).

## 2. Dữ liệu thực sự quan sát được
- Những gì đã thấy trên thiết bị hoặc trong log.
- Những gì **chưa** quan sát được.

## 3. Chính sách và bất biến (Bơ chốt, duyệt ở cổng 1)
- Hành vi bắt buộc.
- Hành vi khi thiếu dữ liệu (fail-closed).
- Bất biến an toàn. Tiêu chí phải độc lập với trạng thái nội bộ của mã đang kiểm.

## 4. Phạm vi
- **Được sửa:** …
- **Không thay đổi:** …
- **Điều kiện dừng:** …

## 5. Tiêu chí nghiệm thu
- Tiêu chí cho test tự động. Tiêu chí cần thiết bị.
- Lịch sử thay đổi tiêu chí: ghi theo khoá `ky_thuat.thay_doi_tieu_chi`. **Bổ sung ca kiểm chứng** khác với **đổi tiêu chí** (AGENTS.md 4.1).

## 6. Tình huống đối chứng do Reviewer nêu trước

## 7. Báo cáo triển khai (Developer)
- SHA bàn giao, diff, danh sách file, kết quả từng ca test, kiểm tra độ nhạy, CI run, artifact, SHA-256, giới hạn chưa xác minh.
- Chỉ khẳng định những gì đã kiểm.

## 8. Lịch sử rà soát theo SHA (Reviewer)
| Vòng | SHA | # | file:dòng | Phân loại | Tác động | Bằng chứng / ca test thất bại | Developer trả lời | Hiệu lực |
|---|---|---|---|---|---|---|---|---|
|  |  |  |  | xác nhận / tiềm ẩn / giả định / ngoài phạm vi / hoãn | cản thử / cản nghiệm thu / theo dõi |  | đồng ý / một phần / không, kèm lý do | còn hiệu lực / cần đối chiếu lại |

## 9. Bất đồng (Bơ lưu riêng từng điểm, AGENTS.md 5.1)
| Điểm | Claude | Codex | Bơ | Bằng chứng | Ảnh hưởng | Cần anh Đạt phân xử |
|---|---|---|---|---|---|---|

## 10. Kết luận của Bơ
- Phân loại sau tối đa hai vòng: Đạt / Cần dữ liệu thiết bị / Hoãn / Chưa đạt an toàn.

## 11. Quyết định của chủ dự án
- Cổng 1, cổng 2 (SHA nguồn, CI run, artifact, SHA-256), cổng 3.
- Merge, nghiệm thu, cập nhật Sileo, phát hành: ghi riêng từng quyết định.
- Thu hồi quyền.
```
