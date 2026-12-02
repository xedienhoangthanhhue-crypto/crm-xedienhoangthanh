# Phụ lục — Lỗi thật đã gặp ở CRM Xe Điện Hoàng Thành (cấm lặp lại)

Nguồn: 2 lần rà soát độc lập (Antigravity/Gemini) + vận hành thử 11/2026. Đã vá trên legacy (SQL 16–20); bản v2 phải tránh ngay từ thiết kế.

| Lỗi | Hậu quả | Luật / module |
|---|---|---|
| Giá vé, bù giờ, hoa hồng do trình duyệt tính rồi gửi lên | Sửa được tiền qua API | AGENTS 16–19 |
| Quầy/kế toán/lái xe sửa được mọi cột đơn (RLS theo dòng, không theo cột) | Đổi số tiền, bỏ cờ đã thu | AGENTS 19, M02 |
| Lái xe tự đặt đơn "Hủy" | Doanh thu biến mất | M07 |
| Lái xe gửi started_at tương lai / nhảy thẳng Chờ → Hoàn tất | Né bù giờ | AGENTS 19 |
| Lái xe xoá ảnh trả khách sau khi xong | Mất chứng cứ | M05 |
| Nhật ký do giao diện tự ghi chữ, ai cũng ghi, giả được người làm | Không truy được ai sửa | AGENTS 14 |
| Nút "xoá toàn bộ xe rồi nạp lại" | Mất dữ liệu 1 cú bấm | M08 |
| Mã đơn sinh ở client theo giây + 1 số ngẫu nhiên | 2 quầy cùng giây trùng mã | AGENTS 20 |
| Kho ảnh Fanpage để công khai | Lộ ảnh | 02 §2 |
| Trigger ép mọi "khách dọc đường" về "chờ duyệt" (kể cả vé tự tạo) | Quầy duyệt ra đơn trùng; lái xe bị khoá | M06 |
| Khách dọc đường khi đang "tới lượt" | Bỏ rơi khách của quầy | M06 |
| Trigger chặn trùng xe chạy TRƯỚC trigger khoá cột (thứ tự theo tên) | Lách chặn trùng xe bằng cách đổi mã đơn | 04 pgTAP |
| Khoá advisory theo thứ tự xe chưa sắp xếp | Deadlock 2 quầy | M07 |
| `queue_dispatch` dùng SKIP LOCKED | Nhảy cóc đơn khi 2 quầy cùng lúc | M05 |
| XE VỀ của quầy chạy song song cập nhật lái xe → trigger tự hoàn tất đơn trước với bù giờ 0 | Mất tiền bù giờ | M07 |
| Lưu đơn không chờ máy chủ rồi in vé | In vé "ma" khi mất mạng | M02, M03 |
| Bán trùng xe bị từ chối → trả xe về Sẵn sàng | Ghi đè xe đang chạy của quầy kia | M02 |
| "Xe về" trả lái xe về nghỉ theo mã người, không theo mã đơn | Đá mất lượt mới vừa nhận | M07 |
| 2 xe cùng đoàn trả khách cùng giây, mỗi máy tưởng người kia chưa về | Đơn kẹt "Đang chạy" mãi | M05 |
| Ảnh trả khách ghi đè cả chuỗi | Mất ảnh xe kia | M05 |
| Nhường lượt khi đoàn đã chạy / người cuối rời đơn qua nhường lượt | Đơn kẹt | M05 |
| Tan ca rồi "quay lại làm tiếp" giữ nguyên xe | 2 người giữ 1 xe | M05 |
| Tổ trưởng là "admin hàng lượt" nên trên dòng của chính mình được sửa số chuyến, giờ xếp hàng | Tự chen lượt | M05 |
| Lái xe đọc được mọi đơn "chờ điều xe" kèm SĐT | Lộ SĐT khách | AGENTS 13 |
| So khớp mã lái xe bằng LIKE '%NS-1%' | NS-10 đọc đơn của NS-100 | 02 §4 |
| Điểm danh / điểm danh lượt chỉ kiểm khoảng cách ở trình duyệt | Chấm công từ nhà | M05, M11 |
| Phiếu chi chấp nhận số lượng / đơn giá âm | Làm đẹp lợi nhuận | M09 |
| Đối soát hàng loạt gồm cả đơn chưa thu / đang chạy | Số đối soát sai | M09 |
| Ô "hôm nay" cộng dữ liệu 30 ngày | Báo cáo sai | M09, M12 |
| Lọc "Tiền mặt" bỏ sót "Tiền mặt (lái xe thu)" | Thiếu tiền dọc đường | M09 |
| Đơn dọc đường chưa nộp tiền biến mất khi Hoàn tất | Quầy quên thu | M02 |
| Mỗi thay đổi tải lại 30 ngày trên mọi máy | 4G chậm, tốn dữ liệu | 05 |
| Phân quyền giao diện đọc bảng tick lưu trên máy | Ai cũng tự cấp quyền | M13 |
| Lái xe vẫn thấy ô tra SĐT, vào được Cài đặt | Lộ dữ liệu | M01 |
| Dữ liệu người dùng chèn thẳng vào innerHTML / onclick | XSS chạy trên máy giám đốc | 03, AGENTS 30 |
| Hủy QR chuyển khoản nhưng giữ mã đơn cũ | Đơn sau dùng lại mã | M02 |
| Vé chuyển khoản đã thu vẫn in "chưa cài tài khoản" | Vé xấu | M03 |
| "Xe sắp về" so giờ HH:MM không kèm ngày | Báo nhầm hôm sau | M07 |
| Đơn chờ sót từ hôm trước làm "đông khách" kẹt mãi | Lái xe tự vào hàng sai | M05 |
| GPS: 1 tài khoản lỗi xoá mất xe; không timeout; không nghỉ khi lỗi | Bản đồ trống, bị GoTrack chặn | M08 |
| File chứa mã API để trong thư mục deploy | Suýt công khai mã | AGENTS 10 |
| Một AI khác tự viết lại 2.954 dòng và khuyên chạy SQL chưa kiểm | Rủi ro production | 07: AI rà soát CHỈ ĐỌC |
