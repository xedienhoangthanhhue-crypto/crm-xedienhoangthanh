# M07 — Điều xe + Bán vé (danh sách đơn)

## Bán vé (tab `ticketing`, "Mục 2/7")
- Danh sách đơn có bộ lọc: Đang xử lý (mặc định: chờ xe, đang chạy, **và đơn chưa thu tiền**), Hoàn tất, Hủy, theo ngày, theo nguồn, theo CTV.
- Tra 3 số cuối SĐT / tên / mã đơn (qua Server Action, SĐT che).
- Modal "Tạo khách hàng & xuất vé" (đoàn, đặt trước) — dùng chung RPC `sell_order` với Bán nhanh; chuyển khoản phải xác nhận "đã thấy tiền về".
- Mỗi đơn: In vé, Xem ảnh trả khách (link ký ngắn hạn), Hủy (quyền `ticket.cancel`, bắt buộc lý do, không hủy đơn Hoàn tất; lái xe không hủy được).
- "📷 Kho ảnh trả khách": xem ảnh theo ngày, bỏ đơn Hủy; mở đơn cũ không làm sai số liệu chung.

## Điều xe (tab `dispatch`, "Mục 3/7")
- Hàng chờ: thứ tự theo giờ bán, "⏱ Đã chờ X phút", dự kiến giờ có xe (xe sẵn sàng + xe đang chạy về sớm nhất; gói không tính giờ ước T06 20′, T07 25′, T08 25′).
- **Giao xe tay** (khi không dùng hàng lượt): chọn đủ số xe Sẵn sàng (gợi ý xe ít chuyến, pin ≥ 25%) → RPC `assign_cars` (khoá advisory theo xe, sắp xếp mã xe trước khi khoá; xe vừa bị quầy khác giao → lỗi rõ). Không giao tay vào đơn đã gán cho hàng lượt.
- Đang chạy: đồng hồ đếm ngược, tô đỏ quá giờ, "🔔 sắp về bãi" (≤ 5 phút, hoặc GPS < 80 m tới bãi).
- **XE VỀ**: RPC `complete_trip` → máy chủ tính bù giờ (trần), quầy được giảm/miễn (lý do, quyền `dispatch.overtime_waive`); đơn ngày trước hoặc quá > 3 giờ: gợi ý 0đ (khả năng quên bấm).
  Máy chủ lưu xong → trả xe Sẵn sàng → trả lái xe về nghỉ (chỉ khi vẫn đang ở ĐÚNG đơn này) → in phiếu bù giờ đúng số máy chủ. Chống bấm 2 lần.
- Quy tắc điều phối công bằng (khung tím bên phải, giữ câu chữ legacy).

## Nghiệm thu
- XE VỀ khi lái xe vừa nhận lượt mới → không đá mất lượt mới.
- Mất mạng khi XE VỀ → không in phiếu bù giờ, đơn vẫn Đang chạy.
- Bù giờ quầy nhập > trần → máy chủ kẹp, phiếu in số đã kẹp.
