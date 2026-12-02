# M02 — Bán nhanh (quầy vé)

## Nghiệp vụ (y như legacy, tab `quick`)
1. Quầy chọn **quầy đang đứng** (Thái Hòa / Hiển Nhơn) — nhớ theo thiết bị.
2. **Số khách**: nút − / + và ô số lớn (1–99). Số xe = ceil(khách / 7), hiện ngay.
3. **Gói**: 8 nút gói (phím tắt 1–8), hiện tên gói + giá/xe + tổng tiền (giá × số xe) — số tiền chỉ để XEM, máy chủ tính lại.
4. **Thanh toán**: Tiền mặt / Chuyển khoản.
   - Chuyển khoản: hiện **QR VietQR** (tài khoản mặc định trong cài đặt, nội dung = mã đơn) → quầy thấy tiền về bấm **"ĐÃ NHẬN TIỀN · XUẤT VÉ"**; "Hủy · khách chưa chuyển" thì bỏ mã đơn đã giữ.
5. Thêm (mục gấp "Thêm thông tin"): tên khách, SĐT, **nguồn khách** (Khách tự đến, CTV, TikTok, Facebook, Khách đoàn, HDV đặt trước, Khách trong/ngoài), chọn **CTV** khi nguồn = CTV, **xuất hoá đơn công ty** (tên công ty, MST ≥ 10 số, địa chỉ, SĐT).
6. Ô **"Khách CTV: 3 số cuối SĐT"** (M04) → chọn khách CTV đã giữ chỗ → điền sẵn mọi ô.
7. **BÁN** (phím Enter): RPC `sell_order` → máy chủ cấp mã, tính tiền, lưu → **chỉ khi lưu thành công** mới mở vé để in (M03).
   - Có lái xe trong hàng lượt hôm nay → đơn "Chờ điều xe", máy chủ `queue_dispatch` giao cho người đầu hàng.
   - Không có hàng lượt → máy chủ tự gán xe "Sẵn sàng" ít chuyến nhất (đủ số xe), đơn "Đang chạy"; không đủ xe → đơn chờ, nút "GIAO XE".
8. Danh sách bên cạnh: đơn đang chạy (đếm ngược thời gian gói, ⏱ quá giờ đỏ), đơn chờ xe (⏱ đã chờ X phút + giờ dự kiến có xe), xe đang về bãi (🔙), **đơn khách dọc đường chưa nộp tiền** (kể cả đã Hoàn tất) với nút **"Lái xe đã nộp"**, nút **XE VỀ** (M07).
9. Cảnh báo nổi khi có lái xe báo khách dọc đường / xe sắp về bãi (có chuông).

## Luật máy chủ (RPC `sell_order`)
- Đầu vào: counter, guests, route_code, payment_method, source, ctv_code?, customer_name?, phone?, invoice?, lead_id?.
- Kiểm `ticket.sell`; gói phải `active`; guests 1–99; MST hợp lệ nếu có hoá đơn.
- Tính: vehicles = ceil(guests/7); amount = price × vehicles; code = `next_order_code()`; created_by = người gọi; paid = true (tiền mặt hoặc CK đã xác nhận).
- Gán lead CTV (M04) trong CÙNG giao dịch: lead phải status 'moi', cùng ngày; chuyển 'da_mua' + order_code.
- Gán xe (không hàng lượt): khoá advisory theo xe, chọn xe Sẵn sàng; xe đang chạy đơn khác → lỗi rõ ràng.
- Trả về: mã đơn, số tiền, số xe, xe đã gán — client in đúng số máy chủ trả.

## Nghiệm thu
- 2 quầy bấm BÁN cùng giây khi chỉ còn 1 xe → 1 đơn có xe, 1 đơn chờ; không xe nào chạy 2 đơn; không ghi đè trạng thái xe của quầy kia (lỗi legacy).
- Mất mạng khi bấm BÁN → không mở vé, báo "CHƯA LƯU ĐƯỢC VÉ".
- Gửi amount giả từ client → bị bỏ qua.
- Bấm BÁN 2 lần nhanh → 1 đơn.
- Giao diện giống tab Bán nhanh legacy (nút gói to, ô số khách 3xl, màu vàng-tím).
