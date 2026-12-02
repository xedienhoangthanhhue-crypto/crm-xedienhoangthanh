# M06 — Nhật ký lái xe: kiểm xe, đổi xe, làm thay ca, khách dọc đường, báo hỏng

Bảng `driver_events` (giữ nguyên). Mọi thao tác qua RPC, giờ + người gửi do máy chủ ghi.

## Kiểm xe đầu ca (`kiem_xe`)
Gắn với NHẬN XE (M05): % pin + 5 mục tick. Thiếu mục → không nhận xe được. Lưu ok/không, ghi chú.

## Báo hỏng
Lái xe mô tả lỗi ("lốp sau xẹp, đèn trái không sáng") → xe chuyển "Bảo trì", báo điều hành + kỹ thuật. Báo hỏng được CHÍNH xe đang giữ.
Kỹ thuật "sửa xong báo sẵn sàng" (Quy chế) → xe "Sẵn sàng".

## Đổi xe (`doi_xe`) / Làm thay ca (`lam_thay`)
Lái xe chọn xe mới + lý do (xe hỏng, hết pin, đổi với người khác, Vận hành yêu cầu) hoặc chọn người được làm thay.
Trạng thái "Chờ xác nhận" → Tổ trưởng hoặc Vận hành bấm **Xác nhận** (Quy chế Điều 7.4). Không đổi xe khi đang có khách.

## Khách dọc đường (`doc_duong`) — đã bỏ bước quầy duyệt
Lái xe (không đang tới lượt/đang chạy/tan ca; xe không Bảo trì) bấm "🙋 Có khách dọc đường" → số khách, gói (đang bật), đón ở đâu →
xác nhận "Thu tiền mặt …đ, về nộp quầy" → RPC `road_order_create`: máy chủ tạo đơn "Đang chạy", giá bảng giá, payment
"Tiền mặt (lái xe thu)", paid = false, event da_duyet, lái xe "đang chạy". Quầy thấy ở danh sách "chưa nộp tiền" (M02) tới khi bấm "Lái xe đã nộp".

## Nghiệm thu
- Tạo khách dọc đường: KHÔNG sinh chuông "chờ duyệt" ở quầy (lỗi legacy #1), KHÔNG tạo đơn trùng.
- Đơn dọc đường chưa nộp tiền vẫn hiện ở quầy kể cả khi đã Hoàn tất (lỗi legacy #14 lần 2).
- Đổi xe chưa xác nhận thì xe cũ vẫn tính cho lái xe đó.
