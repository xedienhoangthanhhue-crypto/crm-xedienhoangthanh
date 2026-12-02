# M12 — Tổng quan & báo cáo (tab `dashboard`, "Mục 1/7")

## Tổng quan
- MỘT ngày (mặc định hôm nay, giờ VN; qua 0h tự sang ngày mới) + bộ chọn ngày.
- Ô KPI: doanh thu, số khách, số đơn, số xe đang chạy / sẵn sàng / đang về bãi, hàng chờ, cảnh báo (quá giờ, đơn chờ lâu, xe pin thấp).
- Biểu đồ: doanh thu theo giờ, theo nguồn khách, theo gói, theo CTV.
- Bảng "Tổng kết theo ngày (30 ngày)".
- Đơn Hủy không tính.

## Báo cáo
- Kỳ bất kỳ (ngày/tuần/tháng/năm, so sánh kỳ trước) — tính trên MÁY CHỦ (RPC/view), không tải 30 ngày đơn về máy như legacy.
- Theo nguồn khách, gói, xe, lái xe (số chuyến), quầy, CTV; số chuyến hoàn thành chỉ tính đơn Hoàn tất.
- Xuất Excel server-side (`report.export`, MFA, giới hạn dòng, audit).

## Nghiệm thu
- Số liệu Tổng quan = tổng đơn trong ngày đó (đối chiếu SQL).
- Mở Tổng quan không tải danh sách đơn chi tiết.
