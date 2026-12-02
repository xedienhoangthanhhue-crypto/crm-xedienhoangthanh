# M11 — Nhân sự, chấm công định vị, bảng giá (tab `hr`, "Mục 7/7: Nhân sự & Bảng giá")

## Nhân sự
- Danh sách 47 người: mã NS-xx, tên, SĐT (che với người không có `hr.view`), phòng ban, chức danh, vai trò, tổ (lái xe), tổ trưởng, trạng thái kích hoạt, hoạt động.
- Thêm / sửa / khoá nhân sự (lưu MÁY CHỦ — legacy chỉ lưu trên máy). Thêm người → máy chủ sinh mã kích hoạt 6 số; xem mã cần `hr.activate_code` + MFA, chỉ hiện 1 lần, audit.
- Chia tổ lái xe (Thái Hòa / Thế Miếu), đánh dấu Tổ trưởng.

## Chấm công định vị (nút header "📍 Điểm danh")
- Lấy định vị trình duyệt → máy chủ tính khoảng cách tới nơi cho phép (KIỂM Ở MÁY CHỦ, legacy chỉ kiểm ở trình duyệt):
  mọi người: Bãi xe Trần Văn Kỳ, Bãi xe Dịch vụ (bán kính `att_radius` 150 m); quầy vé thêm "Trong Đại Nội" (16.46877,107.57833, 450 m).
- Vào / Ra, giờ máy chủ, nơi điểm danh. Sáng tự mở cho lái xe và quầy.
- Bảng quản lý: theo ngày (đúng giờ / trễ X phút / chưa điểm danh), theo tháng (ngày công, lần trễ, phút trễ); cấu hình giờ vào ca `att_start` 07:30, cho phép trễ `att_grace` 5 phút. Xuất CSV (chống công thức Excel).
- Kỷ luật theo Quy chế: KHÔNG phạt tiền; nhắc nhở → ký cam kết → đình chỉ phân công (đếm theo tháng) — chỉ hiển thị số lần, không tự xử lý.

## Bảng giá
- 8 gói T01–T08 (tên, nhóm, số phút, giá/xe, số khách tối đa, bật/tắt) sửa trực tiếp (`pricing.edit`, MFA, audit trước/sau).
- Tên, lộ trình, số phút KHÔNG còn viết cứng trong code (legacy có ROUTE_MINUTES cứng) — đọc từ bảng.

## Nghiệm thu
- Điểm danh giả toạ độ qua API (distance_m tự khai) → máy chủ tự tính lại, từ chối nếu xa.
- Thêm nhân sự trên máy A thấy ngay trên máy B.
