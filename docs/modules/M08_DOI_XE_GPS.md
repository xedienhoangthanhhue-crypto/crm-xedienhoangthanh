# M08 — Đội xe & định vị GPS

## Đội xe (tab `fleet`, "Mục 4/7")
- Danh sách 30 xe: mã, biển số ("75HC 000xx"), số ghế, trạng thái, pin, tài xế giữ hôm nay, vị trí chữ, chuyến hôm nay, ngày bảo trì tới, ghi chú. Lọc theo trạng thái, xuất CSV.
- Thêm/sửa xe (quyền `fleet.edit`); nhập nhiều xe chỉ THÊM (không có "xoá toàn bộ rồi nạp lại"); xoá = chuyển "Ngừng" (không xoá cứng; không xoá xe đang chạy).
- Lái xe/quầy chỉ đổi trạng thái, pin, vị trí, tài xế (qua RPC); không đổi mã/biển số/ghế.

## Bản đồ GPS (Đội xe + Bán nhanh)
- Route Handler `/api/gps` (thay legacy/api/gps.js): kiểm đăng nhập; gọi GoTrack `tracking-vehicles` cho MỖI mã trong env `GPS_APIKEY`, `GPS_APIKEY_2`, … LẦN LƯỢT (song song dễ bị 429);
  timeout 8s; cache 15s; lỗi thì nghỉ 30s (kể cả khi chưa có dữ liệu); 1 tài khoản lỗi vẫn giữ vị trí cũ xe của tài khoản đó (có giới hạn thời gian);
  GoTrack trả danh sách rỗng = mã sai (502); trả `{at, cars:[{code, plate, lat, lng, speed, status, statusSec, dayKm, at}], accounts, stale}`.
- Bản đồ Leaflet, nền ảnh vệ tinh / đường phố Esri (OSM không dùng được), biển tên luôn hiện: 🅿️ BÃI XE ĐIỆN THÁI HÒA (16.4693,107.5777), 📍 BÃI XE DỊCH VỤ · điểm danh (16.471338,107.581577),
  📍 BÃI XE TRẦN VĂN KỲ · điểm danh (16.475690,107.571145), 🚏 BẾN XE NGUYỄN HOÀNG (16.466844,107.582626).
- Ghim xe: 🛺 mã xe, màu theo trạng thái (sẵn sàng xanh lá, đang chạy xanh dương, sắp về vàng nhấp nháy, quá giờ đỏ, khác xám); xe có GPS nhưng không có trong Đội xe → xám "Chưa có trong Đội xe".
  Tooltip: gói, số khách, còn/quá X phút, pin, "🛰️ Đang chạy 14 km/h · hôm nay 8,9 km · cập nhật 1 phút trước".
- Nhãn chế độ: "🛰️ Vị trí thật · Anh Minh GPS · 30 xe · HH:MM:SS"; GPS mất kết nối > 2 phút → báo rõ "GPS đang mất kết nối" (và dùng vị trí mô phỏng theo giờ chạy như legacy).
- Mở Bán nhanh / Đội xe là lấy GPS ngay; sau đó 15s/lần, chỉ khi tab đang mở.

## Nghiệm thu
- Không lộ mã GoTrack ra trình duyệt (grep bundle).
- Tắt mạng GoTrack giả lập → trang không treo, hiện "mất kết nối".
