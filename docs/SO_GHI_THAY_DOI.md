# Sổ ghi thay đổi

## Bước 2 — Hạ tầng (a7c9ea0)
- Khung Next.js 16, Tailwind 4, Biome, dependency-cruiser (swc), Vitest, CI.
- Trang đăng nhập / kích hoạt theo legacy.

## Bước 3 — Database và phân quyền
- `0001_baseline.sql`: gom legacy/sql 01→20 (bỏ BOM). **Chưa đối chiếu với `supabase db dump --schema-only` của production** — việc này người có quyền production phải làm trước khi `migration repair`.
- `0002`: `next_order_code()` — mã đơn `HD-yymmdd-NNNN` theo ngày VN do máy chủ cấp.
- `0003`: `ctv_leads` (RLS, ẩn cột SĐT, unique (day, phone) khi 'moi').
- `0004`: `quality_feedback`.
- `0005`: phân quyền động (modules, permissions, roles, role_permissions, user_roles, overrides, user_effective_permissions), `my_access()`, `private.assert_perm()`, quyền nhạy cảm cần AAL2.
- `supabase/seed.sql`: 8 gói thật, 30 xe mã giả, 8 nhân viên giả.
- pgTAP: `01` (13 mục của 99_tu_kiem_tra + kích hoạt + mã đơn), `02` (ma trận vai trò × quyền, override, MFA).
- `pnpm db:check`: chạy toàn bộ migration + seed + test trên PGlite khi không có Docker (shim pgTAP). CI chạy pgTAP thật.
- Mật khẩu tối thiểu 8 ký tự (02 §5).

## Bước 4 — Khung giao diện (03_GIAO_DIEN)
- `src/features/shell`: sidebar (288px, royal-gradient) + header theo legacy; mục sidebar ẩn/hiện theo quyền từ `my_access()` (AGENTS 7); lái xe và CTV không có sidebar; điện thoại: sidebar trượt + lớp phủ.
- Tiêu đề/phụ đề từng màn lấy NGUYÊN VĂN `VIEW_META` (có test). Thêm mục "Khách CTV" cạnh "CTV & Hoa hồng".
- `src/shared/ui`: `Modal` (thẻ `<dialog>`, đầu royal-gradient, Esc/click nền để đóng), `Toast` (3 loại, tự tắt 4 giây, có ✕).
- Đường dẫn: `/ban-nhanh /lai-xe /tong-quan /ban-ve /dieu-xe /doi-xe /doi-soat /ctv /khach-ctv /nhan-su`. Mỗi trang gọi `requireView()`; chưa đủ quyền → về màn đầu tiên được phép. Nội dung từng màn là khung chờ, thay dần ở M02–M13.
- Kích hoạt tài khoản dùng khoá máy chủ (`auth.admin.createUser`) vì Supabase đám mây từ chối email ảo khi `signUp` công khai.
- Bỏ so với legacy (03 §5): nút "Đổi" vai trò giả lập, badge đếm số liệu (cần dữ liệu thật, làm ở các module).
- Chưa làm ở khung: ô "Tra nhanh 3 số cuối SĐT" (đang vô hiệu, làm ở M04) và nút "📍 Điểm danh" (M05).

## M02 + M03 — Bán nhanh, vé 80mm
- `0006_ban_nhanh.sql`: cột `orders.request_id` (unique) + RPC `sell_order` — `assert_perm('ticket.sell')`, mã đơn do máy chủ, tiền = giá × số xe (trigger `orders_guard`), khoá advisory khi chọn xe, giao xe ít chuyến/pin cao nhất hoặc chuyển cho `queue_dispatch` khi có hàng lượt, bấm BÁN 2 lần cùng `request_id` chỉ ra 1 đơn.
- `0007_cap_quyen_bang.sql`: **Supabase đám mây mới không tự cấp quyền bảng** (legacy dựa vào cấp mặc định) → trang báo "permission denied for table orders". Cấp SELECT cho `authenticated` ở các bảng nghiệp vụ, thu hồi TRUNCATE/TRIGGER/REFERENCES, bỏ quyền bảng của `anon`.
- `src/features/sales`: màn `/ban-nhanh` (số khách, 8 gói, tiền mặt/QR, thông tin khách, hoá đơn công ty, phím tắt 1–8 / +- / Enter), danh sách xe đang chạy (đếm ngược, quá giờ đỏ) và đơn chờ; Server Action `sellAction` (Zod → quyền → RPC → map lỗi); mất mạng → "CHƯA LƯU ĐƯỢC VÉ", không mở vé.
- `/in/ve/[code]`: vé 80mm đọc từ máy chủ sau khi lưu; `?mode=bugio` = phiếu thu bù giờ; QR VietQR; copy gửi Zalo. Người thu = người tạo đơn.
- pgTAP `03_ban_nhanh` (26 mục: mã đơn, tiền, giao xe, chống bấm đúp, hết xe, hàng lượt, từ chối vai trò/đầu vào) và `04_cap_quyen_bang`.
- Khác legacy: nội dung QR chuyển khoản là mã tạm `HT-XXXXXX` (mã đơn do máy chủ cấp chỉ có SAU khi lưu — AGENTS 20), cần đối chiếu theo số tiền + giờ.
- Chưa có ở màn Bán nhanh: nút XE VỀ (M07), duyệt khách dọc đường (M06), "Lái xe đã nộp" (M07), chọn khách CTV giữ chỗ (M04), bản đồ xe (M08).

## M04 — Khách CTV giữ chỗ
- `0008_khach_ctv_giu_cho.sql`: RPC `lead_create` (SĐT chuẩn hoá, báo "đã được CTV … ghi lúc …" khi trùng), `my_leads_today` (CTV thấy SĐT đầy đủ của khách mình), `lead_cancel`, `lead_lookup` (3 số cuối, SĐT che `090****456`, giới hạn 60 lần/phút/người bằng `private.lookup_hits`), `private.expire_leads` (pg_cron 23:59 nếu bật; không có thì lead cũ vẫn không hiện vì mọi truy vấn lọc theo hôm nay). `sell_order` thêm `p_lead_id`: khoá lead trong cùng giao dịch, lấy CTV + SĐT từ lead, chuyển `da_mua`.
- `src/features/leads`: màn `/khach-ctv` (form CTV nút to, danh sách "Khách tôi tư vấn hôm nay", huỷ qua hộp thoại), ô "Khách CTV: 3 số cuối SĐT" trong Bán nhanh (tra sau 250ms, bấm Dùng điền sẵn số khách/gói/CTV/tên).
- Quy ước mới: feature có thêm `server.ts` cho phần chỉ chạy ở máy chủ (client không import được `index.ts` nếu index kéo theo `server-only`). Luật dependency-cruiser cho phép `index.ts` và `server.ts`.
- pgTAP `05_khach_ctv` (30 mục: cô lập giữa CTV, SĐT không đọc trực tiếp, tra 3 số, lead hôm qua, giới hạn tần suất, bán gắn lead, 2 quầy cùng lead, hoa hồng).
- Chưa làm: thống kê chuyển đổi theo CTV (M10); ô "Tra nhanh 3 số cuối" trên header vẫn vô hiệu (dùng ô trong Bán nhanh).

## M05 (đợt 1) — Lái xe & Hàng lượt
- `0009_lai_xe_hang_luot.sql`: RPC `driver_take_car` (xe chưa ai giữ, không Bảo trì/Ngừng, pin 0–100, tick đủ 5 mục kiểm xe, đổi xe bắt buộc lý do, ghi `driver_events` kiem_xe/doi_xe), `driver_checkin` (**máy chủ** so khoảng cách Haversine tới bãi Thái Hòa ≤ 250 m — cài đặt `depot_lat/depot_lng/depot_radius_m` trong `app_settings`; cho phép GPS kém nếu sai số ≤ 100 m; toạ độ không lưu), `driver_pickup` (giờ bắt đầu = giờ máy chủ), `driver_dropoff` (**bắt buộc đã có ảnh mang mã chính lái xe đó**; +1 chuyến; đông khách thì tự vào hàng lại; xe CUỐI của đoàn trả khách → Hoàn tất + bù giờ do `orders_guard`), `driver_set_state` (tạm nghỉ / tan ca / quay lại; tan ca → xe Đang sạc; quay lại mà xe đã bị nhận → phải nhận xe lại), `driver_pass` (bọc `queue_pass`, có kiểm quyền queue.self / queue.pass_other), `queue_reorder` (đẩy lên/xuống 1 bậc, quyền queue.reorder), `driver_home` (1 lần gọi cho cả màn, KHÔNG có SĐT khách). Sắp xếp / chuyển lượt ghi `change_log`.
- Tương thích ngược: policy + trigger cho phép lái xe ghi thẳng `driver_status` của legacy GIỮ NGUYÊN để legacy chạy song song. Trigger vẫn chặn sửa trips/state/queued_at, nhưng **điểm danh từ xa qua đường ghi thẳng chưa bị chặn** — chỉ chặn được ở bước cắt chuyển (xem HUMAN_TODO).
- `src/features/drivers`: màn `/lai-xe` — nhận xe (kiểm xe), ĐIỂM DANH LƯỢT (định vị), chờ lượt (vị trí, người trên/dưới, cả hàng mở/đóng, "🔥 đang có N đơn chờ"), TỚI LƯỢT toàn màn vàng + chuông Web Audio + rung, ĐÃ ĐÓN KHÁCH / NHƯỜNG LƯỢT, đang chạy (đếm ngược), 📷 ĐÃ TRẢ KHÁCH (camera trong app, không chọn ảnh có sẵn, đóng dấu, 1280px JPEG q0.7, xem lại → upload bucket `tra-khach` → `order_add_dropoff_photo` → `driver_dropoff`), tạm nghỉ / tan ca. Bảng hàng cho tổ trưởng/quầy: lên/xuống, chuyển lượt người quá 3 phút.
- Realtime chỉ nghe `driver_status` của hôm nay; mất kênh thì tải lại mỗi 20 giây. Wake Lock giữ màn hình sáng khi chờ lượt.
- PWA: `public/manifest.webmanifest` (standalone), `public/sw.js` chỉ cache `/_next/static/` và icon — không cache trang/API/ảnh/dữ liệu. Icon `public/icon.svg` là tạm (chữ "HT").
- Quầy bán vé thấy thêm mục "Lái xe & Hàng lượt" (có `queue.reorder`) như legacy.
- pgTAP `06_lai_xe_hang_luot` (60 mục): nhận xe, từ xa 1 km bị từ chối, vào hàng đúng thứ tự, tự sửa trips/state bị chặn, tới lượt, đón/trả, ảnh người khác không tính, đoàn 2 xe (ảnh cả 2 còn), tan ca/quay lại, sắp hàng, nhường/chuyển lượt, CTV bị từ chối.
- Chưa làm của M05 (đợt sau): "Làm thay ca" + báo hỏng + khách dọc đường (M06), chia tổ (`set_staff_team`) trên bảng hàng, kéo-thả, Web Push, mô phỏng 100 lượt/29 lái xe, E2E 375×812.

## M06 — Nhật ký lái xe
- `0010_nhat_ky_lai_xe.sql`: `driver_report_fault` (báo hỏng CHÍNH xe đang giữ → xe Bảo trì, rời hàng; không báo khi đang có khách), `vehicle_mark_ready` (fleet.edit: Bảo trì → Sẵn sàng), `driver_cover` (làm thay ca, chờ xác nhận, không ghi trùng), `event_confirm` (queue.confirm_swap), `driver_events_today` (lái xe chỉ thấy của mình), `driver_roster`, `driver_road_order` (khách dọc đường không cần duyệt; **mã đơn do `next_order_code()`** thay cho mã `HD-yymmdd-hhmmss+ngẫu nhiên` của legacy; tiền theo bảng giá, tiền mặt lái xe thu, chưa nộp).
- Giao diện `/lai-xe`: ô "Có khách dọc đường" (hộp thoại xác nhận thu tiền), "Báo hỏng xe · làm thay ca", bảng nhật ký hôm nay có nút Xác nhận / Xe sửa xong.
- pgTAP `07_nhat_ky_lai_xe` (33 mục). Lỗi tự bắt: `PERFORM set_config` làm mất `FOUND` → dùng `GET DIAGNOSTICS`.
- Đổi xe vẫn đổi ngay + ghi chờ xác nhận (giống legacy); chưa làm kiểu "xe cũ vẫn tính tới khi xác nhận". Danh sách "chưa nộp tiền" ở quầy thuộc M07.

## Điều chỉnh M05 — tắt kiểm tra vị trí điểm danh (theo yêu cầu chủ, 03/12/2026)
- `0011_tat_kiem_tra_vi_tri.sql`: công tắc `app_settings.depot_check` (`on`/`off`). Đặt `off` → `driver_checkin` bỏ qua kiểm tra khoảng cách; app không xin GPS. Luật 250 m vẫn còn trong code, bật lại bằng `update app_settings set value='on' where key='depot_check'`.
- Đang để `off` trên Supabase. pgTAP kiểm cả hai chế độ.
