> **Không còn dùng từ AGENTS.md 3.0.** Giữ lại để đọc hồ sơ cũ. Nhiệm vụ mới chỉ cần mô tả PR.

# Mẫu hồ sơ nhiệm vụ SplitCar (Quy chế 2.1, AGENTS.md mục 6.1)

**Phiên bản mẫu:** `yaml_phien_ban: 2` (Quy chế 2.1). Hồ sơ đã lập theo mẫu 2.0 (`yaml_phien_ban: 1`) **giữ nguyên, không sửa lại**. Ánh xạ khoá cũ sang mới:

| Mẫu 2.0 | Mẫu 2.1 |
|---|---|
| `nguoi.tong_hop: bo` | `nguoi.to_trinh: claude` |
| `ky_thuat.ket_luan_bo` | `ky_thuat.to_trinh` |
| `thay_doi_tieu_chi[].danh_gia_bo` | `thay_doi_tieu_chi[].danh_gia_reviewer` |
| `chu_du_an.cong_2.can_cu_tong_hop_bo` | `chu_du_an.cong_2.can_cu_to_trinh` |
| trạng thái `cho-tong-hop` | trạng thái `cho-to-trinh` |

**Lưu hồ sơ ở đâu:**
- Lưu **ngoài commit đang được rà soát**: trên PR hoặc Issue của nhiệm vụ, trong Project, hoặc trong một commit tài liệu riêng sau khi đã chốt kết luận. Lý do: nếu sửa hồ sơ ngay trong commit đang rà thì SHA đổi, sinh ra vòng lặp cập nhật SHA (AGENTS.md mục 6.1).
- Tên file gợi ý: `docs/nhiem-vu/<ma_nhiem_vu>.md`.

**Phần YAML:**
- Chỉ để dễ đọc và đối chiếu. **Không có công cụ đọc tự động** (Control Center đã ngừng, AGENTS.md mục 9); không viết công cụ mới.
- YAML **chỉ là dữ liệu mô tả**. Không dùng YAML để cấp quyền (AGENTS.md mục 6.3).

**Hồ sơ tách ba phần riêng:**
- `cong_viec`: trạng thái công việc;
- `ky_thuat`: kết luận kỹ thuật;
- `chu_du_an`: quyết định của chủ dự án.

**Mục không áp dụng:** với nhiệm vụ chỉ sửa tài liệu, các mục CI, kiểm tra độ nhạy, mã SC hay thử thiết bị ghi `khong_ap_dung` và kèm lý do.

```markdown
---
yaml_phien_ban: 2
ma_nhiem_vu: NV-YYYYMMDD-01
loai: ma-nguon                  # ma-nguon | tai-lieu | chan-doan | phan-phoi
ma_sc: [SC-039.2]               # hoặc [] kèm ly_do_khong_ap_dung
tieu_de: "<mô tả ngắn>"

nguoi:
  developer: claude             # claude | codex
  reviewer: codex               # phải khác developer (AGENTS.md 2.1)
  to_trinh: claude              # người soạn tờ trình (AGENTS.md 2.3, 2.4)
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
  trang_thai: du-thao           # du-thao | cho-cong-1 | dang-trien-khai | dang-ra-soat | cho-to-trinh | cho-cong-2 | dang-thu | cho-cong-3 | ket-thuc | huy
  vong_phan_bien: 0             # tối đa hai vòng phản biện tự động (AGENTS.md 5)

ky_thuat:
  # Lịch sử rà soát KHỞI TẠO RỖNG. Chỉ thêm phần tử khi đã có lượt rà thực tế kèm báo cáo.
  # Dữ liệu mẫu hay cờ hiệu lực KHÔNG phải bằng chứng rà soát.
  ra_soat: []
  # Mỗi phần tử khi có lượt rà thực tế:
  # - luot: 1                       # lượt rà (1, 2; xác minh SHA cuối ghi luot: xac-minh)
  #   sha: <SHA đầy đủ 40 ký tự>
  #   nguoi_ra_soat: codex
  #   bao_cao: "<tên file hoặc liên kết báo cáo>"
  #   ket_luan: chua-dat           # dat | dat-mot-phan | chua-dat
  #   hieu_luc: con-hieu-luc       # con-hieu-luc | can-doi-chieu-lai (khi nội dung được rà đã đổi)
  #   phat_hien:
  #     - ma: P1
  #       muc_do: cao              # cao | trung-binh | thap
  #       phan_loai: xac-nhan      # xac-nhan | tiem-an | gia-dinh | ngoai-pham-vi | hoan
  #       tac_dong: can-thu        # can-thu | can-nghiem-thu | theo-doi
  #       vi_tri: "<file:dòng theo SHA trên>"
  #       nguon_bang_chung: truc-tiep   # truc-tiep (tự kiểm chứng) | tiep-nhan (lấy từ báo cáo khác, ghi rõ nguồn)
  #       nguon: "<tên báo cáo nếu tiep-nhan>"
  #       cach_kiem_chung: "<lệnh/kịch bản/ca test tái hiện>"
  #       de_xuat_sua: "<...>"
  #       tra_loi_developer: null   # dong-y | mot-phan | khong, kèm lý do
  to_trinh: null                # { sha: <SHA đầy đủ>, link_ket_luan_reviewer: "...", link_to_trinh: "...", de_xuat_phan_loai: dat|can-du-lieu-thiet-bi|hoan|chua-dat-an-toan, y_kien_reviewer: dong-y|khong|chua, ngay: ... }
  thay_doi_tieu_chi: []         # { ngay, tieu_chi_cu, tieu_chi_moi, ly_do, anh_huong, danh_gia_reviewer, duyet: anh-dat|chua }

# Mỗi quyết định PHẢI tham chiếu đúng đối tượng được duyệt (hồ sơ, SHA, artifact, SHA-256, PR).
# Quyết định KHÔNG tự kế thừa sang SHA/phiên bản/artifact khác khi chưa được anh Đạt xác nhận lại.
chu_du_an:
  cong_1: { duyet: false, ngay: null, ho_so: null, commit_co_so: null, quyen_cap: [] }
  cong_2: { duyet: false, ngay: null, sha_nguon: null, ci_run: null, artifact: null, sha256_deb: null, can_cu_ra_soat: null, can_cu_to_trinh: null }
  cong_3: { duyet: false, ngay: null, sha256_deb: null, ket_qua: null }
  merge: { quyet_dinh: null, sha: null, nhanh_dich: null, ngay: null }
  nghiem_thu: { quyet_dinh: null, sha: null, ngay: null }
  cap_nhat_sileo: { quyet_dinh: null, nguoi_thuc_hien: null, sha256_deb: null, pr: null, ngay: null }
  phat_hanh: { quyet_dinh: null, sha: null, ngay: null }
  lich_su: []                   # { ngay, quyet_dinh, doi_tuong: "<hồ sơ/SHA/artifact/PR>", noi_dung }

khong_ap_dung: []               # vd: [{ muc: ci, ly_do: "nhiệm vụ chỉ sửa tài liệu" }]
---

# <Mã nhiệm vụ>: <tiêu đề>

## 1. Vấn đề cần giải quyết
- Mô tả lỗi hoặc yêu cầu, kèm bằng chứng gốc (log, báo cáo, SHA).

## 2. Dữ liệu thực sự quan sát được
- Những gì đã thấy trên thiết bị hoặc trong log.
- Những gì **chưa** quan sát được.

## 3. Chính sách và bất biến (người soạn hồ sơ đề xuất, bên còn lại phản biện, duyệt ở cổng 1; AGENTS.md 2.4)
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
Bảng bắt đầu **rỗng**. Mỗi dòng tương ứng một phát hiện của một lượt rà **có thật**, gắn với SHA đầy đủ, người rà và báo cáo.

| Lượt | SHA đầy đủ | Người rà / báo cáo | # | Mức độ | file:dòng | Phân loại | Tác động | Nguồn bằng chứng (trực tiếp / tiếp nhận từ …) | Cách kiểm chứng | Đề xuất sửa | Developer trả lời | Hiệu lực |
|---|---|---|---|---|---|---|---|---|---|---|---|---|

## 9. Bất đồng (Claude lưu riêng từng điểm, Codex kiểm phần của mình; AGENTS.md 5.1)
| Điểm | Claude | Codex | Bằng chứng | Ảnh hưởng | Cần anh Đạt phân xử |
|---|---|---|---|---|---|

## 10. Tờ trình và phân loại
- Tờ trình theo AGENTS.md 2.3: khối kết luận Reviewer chép nguyên văn ở đầu. Lưu link kết luận gốc và link tờ trình, theo đúng SHA.
- Phân loại sau tối đa hai vòng phản biện tự động: Đạt / Cần dữ liệu thiết bị / Hoãn / Chưa đạt an toàn. Claude đề xuất, Reviewer ghi đồng ý hay không, anh Đạt quyết.

## 11. Quyết định của chủ dự án
- Cổng 1: duyệt hồ sơ, commit cơ sở, quyền cấp.
- Cổng 2: duyệt SHA nguồn, CI run, artifact, SHA-256; căn cứ là kết luận rà soát còn hiệu lực và tờ trình (AGENTS.md 2.3).
- Cổng 3.
- Merge, nghiệm thu, cập nhật Sileo, phát hành: ghi **riêng** từng quyết định, mỗi quyết định có **đối tượng cụ thể**.
- Quyết định không kế thừa sang phiên bản khác khi chưa được xác nhận lại.
- Thu hồi quyền khi nhiệm vụ kết thúc. Quyền không chuyển sang nhiệm vụ mới.
```
