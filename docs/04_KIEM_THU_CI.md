# PROMPT 5 — Kiểm thử và CI

```text
Thiết lập kiểm thử + CI cho CRM Xe Điện Hoàng Thành v2 theo PROMPT 5 của CRM_PROMPT_PACK_GENERIC, cộng các mục RIÊNG dưới đây.
```

## Unit (Vitest) — domain thuần
- Tiền: giá = price × ceil(khách/7); bù giờ = ceil(price/duration × phút quá × số xe / 1000) × 1000 (phút quá tính ceil); hoa hồng = số xe × mức CTV.
- Thời gian: "hôm nay" giờ VN quanh 23:59–00:01; đơn tạo 23:58 thuộc ngày nào; đếm ngược gói qua 12h trưa.
- SĐT: `+84 905 123 456`, `84905123456`, `0905-123-456` → `0905123456`; 3 số cuối.
- Hàng lượt: hàm thuần chọn người đầu hàng, ETA giờ có xe (gói không giờ T06 20′/T07 25′/T08 25′).

## DB (pgTAP) — bắt buộc
- Chuyển nguyên 13 mục của `legacy/sql/99_tu_kiem_tra.sql`: giá máy chủ; không sửa tiền/gói/đã thu/đối soát; trần bù giờ; hoa hồng; không hủy đơn Hoàn tất;
  chặn trùng xe; phiếu chi không âm; nhật ký đúng người; lái xe không sửa số chuyến/trạng thái; lái xe không hủy/bỏ đã thu/sửa SĐT; lái xe chỉ thấy đơn mình;
  đoàn nhiều xe tự Hoàn tất khi xe cuối về; số chuyến +1 do máy chủ; change_log tự ghi.
- Thêm (từ 2 lần rà soát AI): thứ tự trigger (car_check chạy SAU guard); đổi `code` không lách được; deadlock 2 đơn chọn xe ngược thứ tự; khách dọc đường không sinh "chờ duyệt";
  `road_order_create` chặn tới lượt/tan ca/xe bảo trì; tan ca rồi quay lại không giữ xe người khác; tổ trưởng tự sửa dòng mình bị chặn như lái xe;
  nhường lượt ở đoàn đã chạy không kẹt đơn; ảnh trả khách chỉ nối thêm; XE VỀ của quầy không mất bù giờ.
- M04: CTV không đọc lead người khác; tra 3 số cuối chỉ ra lead hôm nay, SĐT che; 2 quầy dùng 1 lead cùng lúc → 1 đơn.
- Mỗi quyền: 1 test cho phép + 1 test từ chối. Helper `tests.authenticate_as(staff_code)`.

## Mô phỏng tải (staging, mỗi release)
- `legacy/sql/98_mo_phong_sang_dong_khach.sql` (2 kịch bản: rải đều 7h–10h, dồn 100 xe trong 1 giờ) → yêu cầu: 0 lỗi, mọi đơn Hoàn tất, doanh thu khớp bảng giá,
  0 xe trùng, đoàn đủ xe, chênh số chuyến ≤ 1, `queue_dispatch` < 50ms.
- Thêm kịch bản ĐỒNG THỜI thật: script k6/Node mở 2 phiên quầy + 29 phiên lái xe gọi RPC song song trong 15 phút (dữ liệu staging).

## E2E (Playwright + axe)
- Quầy: Bán nhanh tiền mặt → in vé; chuyển khoản QR → xác nhận → in; khách CTV (tra 3 số) → bán → đơn vào hàng chờ; XE VỀ có bù giờ.
- Lái xe (viewport 375×812, cấp quyền geolocation + camera giả): vào ca → nhận xe → điểm danh lượt → tới lượt → đón → trả khách (ảnh) → vào hàng lại; khách dọc đường.
- CTV: ghi khách → thấy "Đã mua vé" sau khi quầy bán.
- Kế toán: đối soát chỉ đơn đã thu; chốt ca.
- Tài khoản thử đọc từ `E2E_*`, tự skip khi thiếu.
- So sánh giao diện: ảnh chụp từng màn với ảnh legacy lưu trong `e2e/__baseline__/` (ngưỡng sai khác để người duyệt xem, không tự fail).

## CI
Như bộ chung (lint, typecheck, test, supabase start + test db, db:types diff, build, e2e, gitleaks, audit) + bước grep bundle không có `GPS_APIKEY`, SĐT thật, mã kích hoạt.
