# M05 — Lái xe & Hàng lượt (PWA trên điện thoại)

## Luồng lái xe (y như tab `drivers` của legacy, nút TO, dùng một tay)
1. **VÀO CA** → 2. **NHẬN XE**: chọn xe (chỉ xe chưa ai giữ hôm nay, không Bảo trì/Ngừng), nhập % pin, tick đủ kiểm xe
   (🛞 lốp, 💡 đèn-xi nhan-còi, 🛑 phanh, 🪞 gương, 🧹 ghế & sàn); xe lỗi → "Báo hỏng" (M06). Có thể chọn "Làm thay ca cho: …" (M06).
3. **ĐIỂM DANH LƯỢT**: định vị ≤ 250 m từ bãi xe điện Thái Hòa → vào cuối hàng (giờ máy chủ). Máy chủ PHẢI kiểm khoảng cách (legacy chỉ kiểm ở trình duyệt).
4. Chờ: thấy vị trí mình trong hàng, **người đứng trên (đi trước) và dưới (đi sau)** (tên + xe), danh sách cả hàng (mở/đóng).
5. **TỚI LƯỢT**: màn vàng toàn màn hình + chuông lặp + rung; hiện gói, số khách, điểm đón (SĐT khách ẩn mặc định; lái xe bấm "Xem SĐT khách" mới hiện, có nhật ký — chủ chốt 04/12/2026).
   - **ĐÃ ĐÓN KHÁCH** → đơn "Đang chạy" (giờ bắt đầu = giờ máy chủ), đếm ngược thời gian gói.
   - **NHƯỜNG LƯỢT** (vắng/bận) → xuống cuối hàng, đơn chuyển người kế tiếp (`queue_pass`). Không nhảy lại đúng đơn vừa nhường khi còn người khác.
   - Không bấm sau 3 phút → tô vàng cho tổ trưởng/quầy thấy để "Chuyển lượt".
6. **📷 ĐÃ TRẢ KHÁCH**: bắt buộc chụp ảnh bằng camera trong app (không chọn ảnh có sẵn); ảnh đóng dấu "mã đơn · lái xe · xe · ngày giờ",
   nén 1280px JPEG, xem lại (Chụp lại / Gửi ảnh) → upload bucket `tra-khach` → RPC `order_add_dropoff_photo` (nối thêm, không ghi đè) →
   RPC `driver_dropoff`: máy chủ +1 chuyến, xe "Sẵn sàng · Đang về bãi · trả khách HH:MM"; đoàn nhiều xe: xe CUỐI về thì máy chủ tự Hoàn tất đơn + tính bù giờ.
   - **Đông khách** (có đơn chờ trong 24h, hàng trống): tự vào hàng lại, khỏi điểm danh; báo "🔥 Khách đang đợi — về là đón".
7. **TẠM NGHỈ** / quay lại; **TAN CA** (xe → Đang sạc, xoá vị trí cũ). Quay lại sau tan ca: nếu xe đã có người khác nhận → phải nhận xe lại.
8. **Khách dọc đường** (M06), **Đổi xe** (M06).

## Tổ trưởng / quầy / điều hành
- Bảng hàng lượt: sắp lại thứ tự (kéo thả hoặc nút lên/xuống) qua RPC `queue_reorder` (audit), "Chuyển lượt" người vắng, chia tổ (`set_staff_team`).
- Tổ trưởng thao tác trên CHÍNH mình vẫn theo luật lái xe (không tự sửa số chuyến, giờ xếp hàng).

## Luật máy chủ (đã có trong legacy/sql/09,18,19,20 — giữ nguyên hành vi, chuyển sang RPC)
- Thứ tự hàng = `queued_at` giờ máy chủ; lái xe không tự chen.
- `queue_dispatch`: khoá advisory, đơn chờ cũ nhất (≤ 24h) → n người đầu hàng (n = số xe); không đủ người thì dừng.
- Trạng thái hợp lệ: nghi→cho; cho→toi_luot (chỉ máy chủ); toi_luot→dang_chay hoặc cho (nhường); dang_chay→nghi/cho (trả khách); →tam_nghi/tan_ca khi không có khách.
- 1 xe chỉ 1 người giữ/ngày (trừ người đã tan ca); không đổi xe khi đang có khách.
- Lái xe chỉ đọc đơn của mình; số đơn đang chờ qua `queue_waiting_count()`.

## PWA
manifest + icon logo công ty, chạy toàn màn hình; Service worker chỉ cache vỏ giao diện, KHÔNG cache dữ liệu đơn/SĐT;
Wake Lock giữ màn hình sáng khi đang chờ lượt; thông báo "tới lượt" bằng chuông + rung (và Web Push nếu được cấp quyền).

## Realtime & 4G (xem 05_HIEU_NANG.md)
Lái xe chỉ nghe thay đổi `driver_status` hôm nay + đơn của mình; mỗi sự kiện chỉ cập nhật dòng thay đổi (không tải lại 30 ngày như legacy).

## Nghiệm thu
- Mô phỏng 100 lượt xe / 29 lái xe (legacy/sql/98) trên staging: 0 lỗi, chia lượt chênh ≤ 1 chuyến, 0 xe trùng.
- 2 lái xe cùng đoàn bấm trả khách cùng giây → đơn Hoàn tất đúng 1 lần, không mất ảnh của nhau.
- Lái xe gọi API sửa trips/state/car_code/queued_at → bị chặn.
- Điểm danh lượt từ xa 1 km → máy chủ từ chối.
- E2E trên khung điện thoại 375×812: vào ca → trả khách → vào hàng lại.
