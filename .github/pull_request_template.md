<!-- Mẫu theo AGENTS.md mục 6.6.3. PR mã nguồn mở ở dạng draft. Merge do anh Đạt, hoặc Claude theo ủy quyền và điều kiện ở AGENTS.md 7.1. -->

## Nhận diện
- **Nhiệm vụ:** NV-xxxxxxxx-xx
- **Mã SC:**
- **Loại:** mã nguồn / tài liệu / CI
- **Developer:**
- **Reviewer:**
- **Tờ trình:** Claude (khối kết luận Reviewer chép nguyên văn, AGENTS.md 2.3). Link tờ trình theo Head SHA: 
- **Chủ dự án:** anh Đạt

## Mốc
| Mục | Giá trị |
|---|---|
| Commit cơ sở | |
| Head SHA khi bàn giao | |
| Version trong `control` | |
| CI run / job | |
| Artifact | |
| SHA-256 của file .deb (từ log CI) | |
| SHA-256 của file .deb (kiểm độc lập) | |

## Phạm vi
- Đã duyệt ở cổng 1 (dẫn hồ sơ):
- Bất biến phải giữ:
- File thay đổi:

## Kiểm thử
- Test tự động (tên, kết quả):
- Kiểm tra độ nhạy:
- Phần chưa kiểm được (UIKit, thiết bị):

## Giới hạn chưa xác minh
-

## Trạng thái ba cổng và các quyết định riêng
- [ ] Cổng 1: phương án (ngày, nguồn quyết định)
- [ ] Cổng 2: bản kiểm thử (SHA nguồn + CI run + artifact + SHA-256 của .deb)
- [ ] Cổng 3: kết quả thử trên xe
- [ ] Merge: quyết định riêng (repo, số PR, nhánh đích, **Head SHA đầy đủ**, nguồn quyết định)
- [ ] Nghiệm thu / Cập nhật Sileo / Phát hành: mỗi quyết định ghi riêng

Merge, nghiệm thu, cập nhật Sileo và phát hành là bốn quyết định riêng của anh Đạt. Claude chỉ bấm merge khi đủ năm điều kiện ở AGENTS.md 7.1, có khoá SHA.

---
Dòng đầu của mỗi bình luận rà soát:
`[NV-xxxxxxxx-xx] [Vòng n] [Head <SHA>] [Rà soát | Giải trình | Tờ trình | Quyết định]`
