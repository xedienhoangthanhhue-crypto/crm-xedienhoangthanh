# M10 — CTV & hoa hồng (tab `marketing`, "Mục 6/7")

## Nghiệp vụ
- Hoa hồng CHỈ cho CTV, **5.000đ / xe** (mức riêng từng người ở `staff.commission_per_car`), chốt khi đơn Hoàn tất (snapshot vào `orders.ctv_commission`).
  Không theo %. Đơn Hủy không có hoa hồng.
- Bảng theo CTV và kỳ (ngày / tuần / tháng): số khách CTV ghi (M04), số đơn mua, tỉ lệ chuyển đổi, số xe, doanh thu mang về, hoa hồng. Xuất Excel (server, `report.export`).
- CTV đăng nhập chỉ thấy số của mình (`commission.view_own`).
- Thêm CTV mới = thêm nhân sự vai trò ctv ở M11 (legacy chỉ lưu trên máy — bỏ).
- (Đợt sau, chờ duyệt — HUMAN_TODO) Best Seller 200k/tháng theo Quy chế, lịch ca CTV 7h30–11h30 / 13h–17h tại G1/G2, điểm danh CTV.

## Nghiệm thu
- Hoa hồng tính đúng cho đơn từ lead CTV và đơn chọn CTV tay.
- Sửa mức hoa hồng sau khi đơn đã chốt không đổi số cũ.
