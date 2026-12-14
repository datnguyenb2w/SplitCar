# DX-001: Đề xuất bổ sung quy tắc kỹ thuật rút ra từ 0.2.5-7.x

- **Người đề xuất:** Claude
- **Ngày:** 14/12/2026
- **Trạng thái:** **ĐỀ XUẤT**. Đề xuất này chưa phải quy định bắt buộc.
- **Nguồn gốc:** nội dung từng là mục 10b trong dự thảo AGENTS.md (commit `15b1a5e`). Theo kết luận rà soát vòng 1 của Bơ, nội dung này được tách ra thành đề xuất riêng.

## Nội dung đề xuất

1. **Kiểm tra chữ ký đầy đủ trước khi gọi API riêng.** Trước khi gọi, phải kiểm tra chữ ký đầy đủ (type encoding đã chuẩn hoá) trên lớp thật của đối tượng. Chỉ dùng `respondsToSelector:` là chưa đủ.
2. **Không xác định được trạng thái thì chọn hướng an toàn (fail-closed).** Ưu tiên giữ CarPlay gốc, chấp nhận việc chức năng của SplitCar hiện chậm hoặc không hiện. Hiện chính sách này đã được áp dụng theo quyết định của Bơ cho SC-039 ở bản 0.2.5-7.4. Đề xuất ở đây là mở rộng nó thành **nguyên tắc chung** cho cả dự án.
3. **Tách logic quyết định sang C thuần khi kiểm thử được bằng C.** Tweak và mô hình kiểm thử dùng chung một bản logic này.

## Quy trình duyệt

Bơ đánh giá, sau đó anh Đạt duyệt. Đề xuất chỉ có hiệu lực sau khi được đưa vào AGENTS.md bằng một nhiệm vụ tài liệu riêng.
