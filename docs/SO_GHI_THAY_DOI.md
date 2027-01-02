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

## Điều chỉnh M05 — camera trả khách trên iPhone / Zalo (04/12/2026)
- Trình duyệt trong Zalo (iOS) ép mọi luồng camera `getUserMedia` thành trình phát video toàn màn hình (nút ▶, "Phát trực tiếp"). iPhone/Zalo → dùng **camera gốc** của máy qua `<input type="file" accept="image/*" capture="environment">`; bấm ĐÃ TRẢ KHÁCH là hiện camera có nút chụp. Ảnh vẫn được đóng dấu "mã đơn · lái xe · xe · ngày giờ", nén 1280 px JPEG q0.7, xem lại rồi mới gửi.
- Android / máy tính vẫn dùng camera trong trang, nhưng hiển thị bằng canvas (thẻ video ẩn) nên không bị chèn nút phát.
- Chủ đã thử trên iPhone: chụp → xem lại → gửi → đơn Hoàn tất.

## M07 (đợt 1) — Điều xe
- `0012_dieu_xe_xe_ve.sql`: `dispatch_board` (1 lần gọi: hàng chờ, xe đang chạy, xe sẵn sàng, đội xe — KHÔNG có SĐT khách), `assign_cars` (giao xe tay: khoá advisory `queue_dispatch` → từng xe theo thứ tự mã → đơn; đủ số xe, không trùng, xe vừa bị quầy khác giao → "Xe X vừa được giao cho đơn khác, chọn xe khác"; không giao tay xe đang nằm trong hàng lượt, không giao tay đơn đã giao cho hàng lượt), `trip_preview` (số phút quá, trần bù giờ, đơn "quên bấm"), `complete_trip` (**XE VỀ**), `road_cash_pending` + `road_cash_received` (tiền lái xe thu dọc đường).
- `complete_trip`: bù giờ = `ceil(price / duration_min × phút quá × số xe / 1000) × 1000` tính bằng giờ máy chủ; quầy nhập vượt trần → máy chủ kẹp. Giảm/miễn cần quyền `dispatch.overtime_waive` + lý do (ghi `change_log` op `WAIVE_OT`); riêng đơn ngày trước hoặc quá 3 giờ (khả năng quên bấm) quầy ghi 0đ kèm lý do được mà không cần quyền miễn. Chỉ nhả xe không còn chạy đơn khác; chỉ trả lái xe về nghỉ khi họ vẫn ở ĐÚNG đơn này (không đá mất lượt mới). Đơn đã Hoàn tất bấm lại → từ chối.
- Khác legacy: ghi đơn/xe/lái xe nằm trong MỘT giao dịch ở máy chủ (legacy lưu đơn trước rồi ghi xe/lái xe từng bước từ trình duyệt, mất mạng giữa chừng sẽ lệch).
- `src/features/dispatch`: màn `/dieu-xe` — hàng chờ ("Thứ tự #n", "⏱ Đã chờ X phút", đỏ khi ≥ 10 phút, dự kiến giờ có xe, ô chọn xe gợi ý ⭐), xe đang chạy (đếm ngược, đỏ khi quá giờ, "🔔 Sắp về bãi" ≤ 5 phút), đội xe ("🔙 Đang về bãi"), khung "Quy tắc Điều phối công bằng", hộp "Khách đi quá giờ" (Modal), phiếu bù giờ chỉ in SAU khi máy chủ lưu xong, panel "💵 Khách dọc đường — lái xe thu, quầy chưa nhận". Tự tải lại mỗi 15 giây.
- pgTAP `08_dieu_xe_xe_ve` (51 mục). Vitest `dispatch.test.ts` (17 mục: ước giờ có xe, đếm ngược, xe đang về).
- Thử trên DB thật (giao dịch hoàn lại): 3 đơn thử cũ (HD-261202-0001, HD-261203-0001, HD-261203-0002) được nhận ra là "quên bấm" và gợi ý 0đ — chủ bấm "Hoàn tất chuyến" cho từng đơn ở /dieu-xe để dọn.
- Chưa làm của M07 (đợt 2): danh sách đơn Bán vé có bộ lọc, tra 3 số cuối / tên / mã đơn, Hủy đơn (lý do), xem ảnh trả khách (link ký), "📷 Kho ảnh trả khách", "✅ Khách đã đi", modal "Tạo khách hàng & xuất vé" (đoàn/đặt trước), in lại vé.

## M07 — Đối chiếu bù giờ giữa 2 quầy (04/12/2026, theo yêu cầu chủ)
- Tiền bù giờ chỉ thu ở quầy Hiển Nhơn nhưng quầy Thái Hòa cũng phải kiểm tra chéo được. `0013_doi_chieu_bu_gio.sql`: `complete_trip` ghi thêm `change_log` op `TRIP_DONE` (người bấm XE VỀ, phút quá, trần, số thu) cho mọi chuyến; RPC `overtime_report(ngày)` (quyền dispatch.* / ticket.view / finance.reconcile — cả 2 quầy xem được, lái xe không) trả các chuyến quá giờ trong ngày: ai bấm XE VỀ, quầy bán vé, trần máy chủ, đã thu, lý do miễn.
- Màn `/dieu-xe` có khung "⏱ Bù giờ — đối chiếu giữa 2 quầy" (chọn ngày): tổng đã thu / theo máy chủ tính / số đơn giảm-miễn; dòng giảm/miễn tô vàng kèm lý do, thiếu lý do báo đỏ. Chuyến lái xe tự báo trả khách (không qua XE VỀ) hiện "Lái xe báo trả khách".
- Chỉ xem. Chưa có nút "quầy Thái Hòa xác nhận đã nhận tiền bù giờ" — sẽ gộp vào đối soát (M09) nếu chủ cần.

## M07 — Chống gian lận bù giờ, đợt A (04/12/2026, theo yêu cầu chủ)
Bối cảnh: trước đây cả nhóm Zalo thấy giờ đón / giờ trả nên kiểm tra chéo được; trong hệ thống chỉ quầy vé thấy, quầy + lái xe có thể thu tiền mặt của khách, không in phiếu rồi bấm "miễn". Phần mềm không chặn được tiền mặt ngoài hệ thống, nên làm cho việc đó **lộ ra, khó giấu, có dấu vết**.
- `0014_bu_gio_chong_gian_lan.sql`:
  - `orders.dropoff_at` = **giờ máy chủ ghi lúc lái xe gửi ảnh trả khách** (`order_add_dropoff_photo`, cả legacy cũng đi qua hàm này). Trigger chặn mọi cách sửa trực tiếp (lái xe, quầy). `complete_trip` / `trip_preview` tính bù giờ **đến giờ ảnh**, không phải giờ quầy bấm XE VỀ → bấm trễ không làm giảm tiền; giờ về (`ended_at`) cũng là giờ ảnh. Chưa có ảnh thì tính đến bây giờ.
  - **Ngưỡng miễn tự động** `app_settings.overtime_grace_min` (mặc định **10 phút**, chủ chọn): quá ≤ 10 phút → máy chủ không tính tiền, quầy không phải quyết gì; quá hơn thì tính **cả** số phút quá. Một hàm duy nhất `private.ot_max` dùng cho `orders_guard`, `complete_trip`, các báo cáo. ⚠ Nới so với luật legacy 16–20 theo quyết định của chủ.
  - `orders_guard` viết lại (cùng logic, thêm ngưỡng miễn; hàm hệ thống như `complete_trip` được đặt giờ trả).
  - `trip_feed(ngày)` — **bảng tin chuyến**: ai có quyền xem đơn cũng thấy giờ đón, giờ trả (theo ảnh), phút quá, trần máy chủ, đã thu, người bấm XE VỀ, lý do miễn.
  - `waive_stats(từ, đến)` — thống kê miễn **theo nhân viên quầy** và **theo lái xe** (7 ngày); chỉ quyền `report.view` (giám đốc, kế toán).
  - `complete_trip` ghi `change_log` `TRIP_DONE` (kèm giờ đón / giờ ảnh / giờ trả) cho mọi chuyến.
- `/dieu-xe`: khung **📋 Bảng tin chuyến hôm nay** (chuyến bị miễn tô đỏ), hộp XE VỀ ghi rõ "tính đến giờ lái xe gửi ảnh", quá trong ngưỡng thì hoàn tất luôn không hỏi; khung **🕵️ Miễn bù giờ theo người** tô đỏ ⚠ người miễn ≥ 3 chuyến và ≥ 40% số chuyến quá giờ.
- pgTAP `08` thêm 20 mục (ngưỡng 10 phút, bấm trễ vẫn tính theo giờ ảnh, lái xe không sửa được giờ trả, bảng tin / thống kê đúng quyền). Vitest thêm 8 mục.
- **Đợt B (chờ làm)**: quầy tự miễn tối đa **50.000đ**/chuyến (chủ chốt) kèm lý do chọn sẵn; trên mức đó chuyến ở trạng thái "chờ duyệt" cho tới khi điều hành / giám đốc duyệt, người đề nghị không tự duyệt; chuyến chưa xử lý chặn chốt ca; mã QR trên vé để khách tự xem "quá bao nhiêu phút, bù giờ bao nhiêu", kèm dòng "Mọi khoản thu thêm đều có phiếu in từ hệ thống" và số khiếu nại (lưu trong `app_settings`, không viết cứng trong code).

## M07 — Du di xuống xe (04/12/2026, theo yêu cầu chủ)
- Khách xuống xe thường còn chào hỏi, trò chuyện nên lái xe chụp ảnh trễ vài phút; "làm kỹ quá cũng không được". `0015_du_di_xuong_xe.sql`: `app_settings.overtime_allowance_min` (mặc định **5**, máy chủ kẹp 0–5) được **trừ vào số phút quá** trước khi tính tiền (`private.ot_max`, một nơi duy nhất cho `orders_guard`, `complete_trip`, mọi báo cáo).
- Công thức: phút tính = quá − du di; nếu phút tính ≤ ngưỡng miễn (`overtime_grace_min`, 10) thì **không thu**; còn lại thu theo đúng số phút tính. Ví dụ gói 60 phút, quá 14 phút → tính 9 → không thu; quá 25 phút → tính 20 phút → 20 × giá/phút. `orders.overtime_min` vẫn lưu số phút quá THẬT.
- Hai mức cộng lại: quá **tối đa 15 phút thật** thì không thu (5 du di + 10 ngưỡng). Muốn chặt hơn, giảm ngưỡng hoặc du di bằng một migration cập nhật `app_settings` (màn Cài đặt ở M13).
- Hộp XE VỀ ghi rõ "Trừ 5 phút khách xuống xe → tính tiền N phút".
- pgTAP `08` thêm 10 mục (14 phút → 0đ, 25 phút → 100.000đ, vẫn ghi 25 phút thật); các phần cũ của `08` đặt du di = 0 để giữ phép tính thuần.

## M07 — Chốt du di 7 phút (04/12/2026, theo chủ)
- `0016_du_di_7_phut.sql`: gộp thành **một** mức du di: `overtime_allowance_min = 7`, `overtime_grace_min = 0` (bỏ ngưỡng 10 phút riêng và mức 5 phút trước đó). Phút tính tiền = quá − 7 (không âm). Quá ≤ 7 phút → không thu; quá 8 phút → tính 1 phút; quá 25 phút → tính 18 phút (gói 60 phút, 300.000đ → 90.000đ). Máy chủ kẹp du di trong 0–10 phút. Số phút quá thật vẫn lưu ở `orders.overtime_min`.
- pgTAP `08` (96 mục) kiểm cả cơ chế (du di 0 / 5 / ngưỡng 10) lẫn cấu hình thật (7 phút, không ngưỡng).

## M07 — Chốt cuối: du di 5 phút (04/12/2026, theo chủ) — thay thế mục "du di 7 phút" và "du di xuống xe" ở trên
- `0017_du_di_5_phut.sql`: `overtime_grace_min = 5`, `overtime_allowance_min = 0`. **Quá ≤ 5 phút → không thu; quá trên 5 phút → thu ĐỦ số phút thật** (không trừ 5). Gói 60 phút (300.000đ, 5.000đ/phút): quá 5 → 0đ; quá 6 → 30.000đ; quá 25 → 125.000đ.
- Cơ chế "trừ du di" (`overtime_allowance_min`) vẫn còn trong code nhưng đặt 0. Chỉnh sau bằng `app_settings` (màn Cài đặt ở M13). pgTAP `08` (102 mục) kiểm cả 4 cấu hình đã từng dùng.

## M07 đợt B — Duyệt miễn bởi người thứ hai + mã QR trên vé (04/12/2026)
- `0018_duyet_mien_bu_gio_qr.sql`:
  - **Quầy tự miễn tối đa `app_settings.waive_limit_counter` = 50.000đ/chuyến** (kèm lý do). Điều hành / giám đốc (`dispatch.overtime_waive`) miễn thẳng; đơn quên bấm (0đ) vẫn như cũ.
  - Quầy xin miễn **trên mức** → chuyến vẫn Hoàn tất nhưng bù giờ **tạm thu đủ**, `orders.ot_waive_status = 'cho_duyet'` (kèm số tiền xin miễn, lý do, người xin). Người có `dispatch.overtime_waive` duyệt hoặc từ chối bằng `overtime_waive_decide` (từ chối bắt buộc lý do). **Người xin không tự duyệt**; đơn đã đối soát phải nhờ kế toán. Duyệt → hạ bù giờ và tiền đơn, đánh dấu cần đối soát lại; mọi quyết định ghi `change_log` `WAIVE_DECIDE`.
  - Các cột duyệt miễn, `dropoff_at`, `public_token` chỉ hàm hệ thống ghi được; quầy / lái xe ghi thẳng bị trả về giá trị cũ. `orders_guard` chỉ cho hàm hệ thống **giảm** tiền bù giờ sau khi hoàn tất.
  - `waive_pending()` (danh sách chờ duyệt, cờ `mine`), `unresolved_trips(ngày)` (cho M09 chặn chốt ca), `trip_feed` thêm trạng thái duyệt, `trip_preview` thêm `waive_limit`.
  - `orders.public_token` + `public_trip_status(token)` cho khách quét QR (anon gọi được): chỉ mã đơn, tuyến, giờ đón/trả, phút quá, tiền bù giờ, số khiếu nại — **không có tên, SĐT, lái xe**.
- Giao diện: hộp XE VỀ báo "Quầy chỉ tự miễn tối đa 50.000đ… cần duyệt, trong lúc chờ vẫn thu đủ" và đổi nút thành "Hoàn tất & gửi xin duyệt miễn"; khung **⚖️ Chờ duyệt miễn bù giờ** đầu `/dieu-xe` (duyệt / từ chối có ô lý do); bảng tin chuyến tô vàng CHỜ DUYỆT, đỏ khi TỪ CHỐI, ghi người xin và người duyệt.
- Vé 80mm: mã QR (tạo cục bộ bằng thư viện `qrcode`, không gọi dịch vụ ngoài) + dòng "Mọi khoản thu thêm đều có phiếu in từ hệ thống. Khiếu nại: <số trong cài đặt>". Trang công khai `/ve/[token]` (proxy cho đi qua không cần đăng nhập, không index).
- Kiểm thử: pgTAP mới `09` (45 mục: miễn nhỏ, xin miễn lớn, ghi thẳng bị chặn, quyền duyệt, duyệt / từ chối, tự duyệt bị chặn, điều hành miễn thẳng, trang công khai không lộ dữ liệu); `08` chỉnh theo quy tắc mới; Vitest thêm 5 mục. Tổng pgTAP 706 đạt.

## M07 đợt 2 — Màn Bán vé: danh sách đơn, hủy có lý do, kho ảnh (04/12/2026)
- `0019_ban_ve_danh_sach_huy_kho_anh.sql`:
  - `orders_list(bộ lọc, ngày, nguồn, CTV, chữ tra)`: **Đang xử lý** (mặc định: chờ xe, đang chạy **và đơn chưa thu tiền**, không giới hạn ngày), Hoàn tất, Hủy, Tất cả; mặc định hôm nay theo giờ Việt Nam. Tra **3 số cuối SĐT** / tên / mã đơn (30 ngày gần nhất). SĐT chỉ trả dạng che `090****101`; tra có giới hạn 60 lần/phút và ghi `change_log` `PHONE_LOOKUP` (không ghi số đã tra).
  - `order_cancel(mã, lý do)`: quyền `ticket.cancel`, **bắt buộc lý do**, không hủy đơn Hoàn tất / đã Hủy; đơn đang chạy thì trả xe về Sẵn sàng và đưa lái xe về nghỉ (không tính chuyến). Ghi `change_log` `CANCEL` kèm lý do, trạng thái trước đó, đã thu hay chưa.
  - `dropoff_gallery(ngày)`: ảnh trả khách theo ngày, bỏ đơn Hủy.
- `/ban-ve`: lọc theo tab + ngày + nguồn + CTV, ô tra (chữ tra đi qua Server Action, không nằm trên URL), mỗi đơn có 🖨️ In vé, 📷 Ảnh trả khách (link ký 5 phút, kho riêng tư), ✕ Hủy đơn (hộp có ô lý do, cảnh báo hoàn tiền nếu đã thu); nút **➕ Tạo khách hàng & xuất vé** mở biểu mẫu bán dùng chung với Bán nhanh (cùng RPC `sell_order`); khung **📷 Kho ảnh trả khách** theo ngày.
- Mặc định chỉ **Giám đốc** có `ticket.cancel` (Quầy bán vé chưa được cấp); cấp thêm qua màn phân quyền.
- Kiểm thử: pgTAP `10` (28 mục: lọc, SĐT che, tra, nhật ký, quyền hủy, hủy đơn chờ xe / đang chạy, không hủy Hoàn tất, kho ảnh bỏ đơn Hủy); tổng pgTAP 734 đạt. Vitest thêm 3 mục.

## M07 — Không hủy chuyến khi xe đã chạy (04/12/2026, theo chủ)
- `0020_khong_huy_don_dang_chay.sql`: `order_cancel` chỉ hủy được đơn **Chờ điều xe**. Đơn Đang chạy (khách đã lên xe) bị từ chối với mọi vai trò, kể cả Giám đốc; muốn kết thúc thì bấm XE VỀ (tính theo giờ thực tế). Nút ✕ Hủy đơn chỉ hiện ở đơn chờ xe. Xe đã giao cho đơn chờ nhưng chưa chạy thì được trả về Sẵn sàng khi hủy.
- Còn chờ chủ chốt: hoàn tiền khi khách đã chuyển khoản mà hủy lúc chưa chạy, phí hủy, ai được hoàn, và đổi gói/số khách khi xe chưa chạy.

## M07 — Ảnh vé lúc đón khách, đối chiếu hai đầu (04/12/2026, chủ đề xuất)
- Lái xe **chụp ảnh vé của khách trước khi báo ĐÃ ĐÓN KHÁCH**, rồi chụp ảnh khách xuống xe khi trả → hai ảnh, hai giờ do máy chủ ghi, đối chiếu được.
- `0021_anh_ve_luc_don.sql`: `orders.pickup_photos`, `orders.pickup_photo_at` (giờ máy chủ, quầy / lái xe không sửa được qua trigger); `order_add_pickup_photo` (chỉ lái xe đang tới lượt đơn đó, đường dẫn phải mang mã của chính mình); **`driver_pickup` từ chối nếu chưa có ảnh vé của chính lái xe** ("Chụp ảnh vé của khách trước khi báo đã đón khách"). `app_settings.pickup_photo_since` = thời điểm bật: chuyến cũ hơn không bị coi là thiếu ảnh. `trip_feed` thêm `pickup_photo_at`, `pickup_required`; `dropoff_gallery` trả thêm ảnh vé; danh sách đơn tính "có ảnh" cả hai đầu.
- Lái xe: nút ở màn TỚI LƯỢT đổi thành **📷 CHỤP VÉ & ĐÃ ĐÓN KHÁCH** (iPhone / Zalo dùng camera gốc, nơi khác camera trong trang); ảnh đóng dấu "ĐÓN · mã đơn · lái xe · xe · giờ", ảnh trả khách đóng dấu "TRẢ · …". Ảnh vé lưu ở `tra-khach/<ngày>/ve/…`.
- Quầy / điều hành: bảng tin chuyến ghi "🎫 Ảnh vé lúc HH:mm" hoặc **⚠ Thiếu ảnh vé lúc đón**; hộp "Ảnh vé & ảnh trả khách" hiện hai ảnh cạnh nhau; kho ảnh hiện cặp ảnh theo đơn, thiếu đầu nào báo đầu đó.
- pgTAP: `06` sửa theo luật mới (+5 mục), `11` mới (7 mục); tổng 746 đạt. Vitest +1.
- ⚠ Triển khai: migration chạy trước, app sau. Lái xe dùng bản app cũ sẽ bấm ĐÃ ĐÓN KHÁCH bị từ chối cho tới khi app mới lên (cần tải lại trang). Legacy không đi qua `driver_pickup` nên không ảnh hưởng.

## Lái xe xem SĐT khách (04/12/2026, chủ chốt — thay luật 13 cũ)
- Lý do: trên Zalo lái xe vẫn gõ SĐT khách dưới ảnh vé để liên lạc; chủ muốn bỏ bước gõ lại mà vẫn gọi được khách.
- `0022_lai_xe_xem_sdt_khach.sql`: `driver_customer_phone()` — chỉ SĐT của **đơn lái xe đang giữ** (tới lượt / đang chạy), xong chuyến là hết xem được; tối đa 20 lần/phút; mỗi lần ghi `change_log` `PHONE_VIEW` (không ghi số). Không có SĐT trong `driver_home`, bảng điều xe hay realtime; lái xe vẫn không đọc được cột SĐT trực tiếp từ bảng.
- Màn lái xe: nút **📞 Xem SĐT khách** ở màn TỚI LƯỢT và màn đang chạy; bấm mới lấy, hiện dạng bấm để gọi, tự ẩn sau 1 phút, không lưu trình duyệt.
- Đã sửa AGENTS.md (cả hai bản), 02_DATABASE_PHAN_QUYEN, M05, 07_RA_SOAT. pgTAP `12` (6 mục); tổng 752 đạt.
- Rủi ro chủ cần biết: lái xe có thể chép số khách ra ngoài. Giảm bằng: chỉ đơn đang giữ, nhật ký từng lần xem (đối chiếu số lần xem với số chuyến), và có thể báo lái xe xem quá nhiều lần so với số chuyến.

## Khách quên đồ / đi lạc (04/12/2026, chủ nêu)
- Lý do chủ cho lái xe xem SĐT: (1) khách quên đồ gọi chủ / điều hành → nhìn SĐT biết lái xe nào chở đoàn đó; (2) khách đi lạc → lái xe gọi được khách.
- (2) đã đáp ứng bằng nút Xem SĐT khách (0022) trong lúc chạy. (1): `0023_tra_sdt_ra_lai_xe.sql` — `orders_list` tra được **cả số điện thoại** (84… / +84 → 0…) ngoài 3 số cuối, trả thêm **tên lái xe**, giờ đón, giờ trả; màn Bán vé hiện dòng "🧑‍✈️ Lái xe … · đón … · trả …". SĐT vẫn hiện dạng che; vẫn giới hạn tần suất và ghi nhật ký (không ghi số). Ai có `ticket.view` (quầy, điều hành, giám đốc, kế toán, kinh doanh) tra được trong 30 ngày.
- Chưa làm: lái xe không xem được SĐT sau khi xong chuyến (khách quên đồ thì lái xe không tự gọi lại được; phải qua điều hành); ghi nhận đồ thất lạc thành một mục riêng.

## Ba việc nhỏ rút ra từ quy trình Zalo (05/12/2026)
- `0024_diem_tra_trung_khach_huy_don.sql`:
  1. **Điểm trả khách**: `orders.dropoff_place` (chỉ hàm hệ thống ghi), `driver_dropoff(p_place)` ghi điểm trả (đoàn nhiều xe gộp các điểm khác nhau); danh sách điểm trong `app_settings.dropoff_places` (Thái Hòa | Chương Đức | Hòa Bình | Kiến Trung), `driver_home` trả thêm `places`. Màn lái xe: chọn một điểm hoặc "Khác…" gõ tay (khách xin điểm riêng); **chưa chọn điểm thì chưa bấm ĐÃ TRẢ KHÁCH được**. Bảng tin chuyến và danh sách Bán vé hiện "📍 trả tại …". Thay tin Zalo "<tên> trả <điểm> @nhân viên bán vé".
  2. **Cảnh báo trùng khách**: `duplicate_check(SĐT)` — cùng SĐT còn đơn (không Hủy) hôm nay thì ô SĐT ở Bán nhanh / Bán vé hiện khung vàng liệt kê mã đơn; **chỉ nhắc, không chặn bán**. Không trả SĐT, giới hạn 60 lần/phút, lỗi mạng thì bỏ qua.
  3. **Đơn hủy lúc lái xe đang ra đón**: `order_cancel` đưa lái xe về hàng chờ ở **đúng vị trí cũ** (giữ `queued_at`), ghi `driver_status.notice`; màn lái xe hiện khung vàng "Đơn … đã bị hủy — bạn quay lại đúng vị trí cũ" kèm nút Đã đọc (`driver_ack_notice`); máy chủ chạy lại giao khách ngay nên người vừa về hàng có thể nhận đơn đang chờ.
- `driver_dropoff()` không tham số bị thay bằng `driver_dropoff(p_place)`. Lái xe đang mở app cũ gọi bản cũ sẽ lỗi cho tới khi tải lại trang.
- pgTAP `13` (16 mục); tổng 772 đạt.

## Đổi gói / đổi số khách cho đơn chưa chạy (05/12/2026)
- `0025_doi_goi_doi_so_khach.sql`: RPC `order_change(code, gói, số khách, lý do, cách thu thêm)`; quyền mới `ticket.change` (Giám đốc, Bán vé, Điều hành). Chỉ đổi khi đơn **Chờ điều xe** và lái xe **chưa chụp vé lúc đón**; đơn đang chạy / hoàn tất / hủy thì không.
- Tiền do máy chủ tính lại = giá gói × ceil(số khách / 7). **Tăng tiền**: quầy phải chọn cách khách trả thêm, ghi `order_adjustments` loại `thu_them` (đã thu). **Giảm tiền** (hoàn khách): chỉ người có `ticket.cancel` (Giám đốc); ghi `order_adjustments` loại `hoan`, `settled=false` để M09 chi hoàn và đóng.
- Đổi số xe khi đã giao lái xe: lái xe về lại ĐÚNG vị trí cũ trong hàng (kèm thông báo), máy chủ giao lại theo số xe mới.
- `orders_guard` chỉ cho đổi gói / số xe / tiền khi hàm này bật cờ `app.order_change`; sửa thẳng bảng vẫn bị trả về giá trị cũ. Audit: `change_log` op `CHANGE` (trước/sau + lý do + chênh lệch).
- Bán vé: nút "✎ Đổi gói / số khách" kèm xem trước tiền; pgTAP `14` (21 mục), Vitest 89.
- Việc còn lại: M09 phải liệt kê/chi các khoản `hoan` chưa settled và chặn chốt ca khi còn; chưa in phiếu thu bổ sung.

## Chủ chốt hoàn tiền khi hủy (05/12/2026)
- Hủy đơn chưa chạy: **hoàn 100%**, kể cả khi đã gán xe. Xe / lái xe về hàng chờ giữ vị trí cũ để nhận khách kế tiếp (đã có từ 0024).
- `0026_huy_don_hoan_100.sql`: `order_cancel` ghi khoản `hoan` bằng đúng số tiền đã thu vào `order_adjustments` (chưa chi) để M09 chi hoàn. Hoàn tiền vẫn chỉ Giám đốc (ticket.cancel). pgTAP 14 thêm 3 mục (806 đạt).

## Quầy vé được hủy / hoàn tiền; vé giấy sau khi hủy (05/12/2026)
- `0027_quay_ve_hoan_tien.sql`: vai trò Bán vé có `ticket.cancel` → quầy hủy đơn chưa chạy (hoàn 100%) và giảm tiền khi đổi gói. Điều hành chỉ đổi không giảm tiền. Mọi lần hủy/hoàn vẫn ghi `change_log` + `order_adjustments`, Giám đốc/kế toán đối soát ở M09.
- **Vé giấy đã in**: trang QR `/ve/<token>` của đơn hủy hiện khung đỏ "VÉ ĐÃ HỦY — KHÔNG CÒN GIÁ TRỊ" (trước đây ghi nhầm "chuyến chưa kết thúc"). Hộp hủy nhắc quầy thu lại vé giấy. Vé giấy của đơn đã đổi: QR luôn hiện thông tin MỚI.
- Còn thiếu (cần chủ quyết): chốt cuối ca đối chiếu số vé hủy với tiền hoàn; chưa có số seri trên vé giấy.

## Không chụp được ảnh vé lúc đón → ghi lý do (05/12/2026)
- Chủ chốt: lái xe không chụp được ảnh vé thì **phải ghi lý do**, vẫn được báo ĐÃ ĐÓN KHÁCH (không chặn chuyến).
- `0028_ly_do_khong_chup_ve.sql`: `driver_pickup(p_skip_reason)`; không có ảnh của chính lái xe thì cần lý do 3–200 ký tự, máy chủ lưu `orders.pickup_skip_reason` (chỉ hàm hệ thống ghi) + `change_log` op `PICKUP_NO_PHOTO`. Bảng tin điều xe hiện "⚠ Không chụp vé: <lý do>".
- Màn lái xe: link "Không chụp được vé?" → chọn lý do nhanh hoặc gõ → "ĐÃ ĐÓN KHÁCH (không có ảnh vé)". pgTAP 15 (7 mục), tổng 813.
- Việc còn lại (M09/M13): báo cáo lái xe hay "không chụp vé" nhiều lần để quản lý nhắc.

## BỎ tự động xếp lượt — quầy vé chọn lái xe chạy chuyến (05/12/2026)
- Chủ chốt: lái xe tự thỏa thuận thứ tự với nhau, **báo SẴN SÀNG** trên app (đã nhận xe); quầy vé chọn lái xe / xe chạy từng chuyến. Hệ thống KHÔNG tự giao khách theo hàng lượt nữa.
- `0029_quay_chon_lai_xe_bo_tu_dong.sql`:
  - `queue_dispatch()` thành hàm rỗng (giữ tên cho hàm cũ gọi); `sell_order` không tự chọn xe — đơn mới luôn **Chờ điều xe**.
  - `order_assign_drivers(đơn, [lái xe])`: quầy chọn lái xe đã sẵn sàng (đủ số xe của đơn, khoá chống giao trùng); lái xe nhận thông báo TỚI LƯỢT → ảnh vé → đón → ảnh trả như cũ. `order_unassign(đơn, lý do)`: gỡ để chọn người khác (chưa chụp vé / chưa chạy). Ghi `change_log` ASSIGN / UNASSIGN. Cần quyền `dispatch.assign`.
  - `dispatch_board` trả thêm `ready_drivers`; đơn chờ trả tên lái xe + xe đã giao.
  - Hủy đơn / đổi số xe / lái xe "không đón được": lái xe về trạng thái sẵn sàng, đơn quay lại danh sách quầy chọn.
- Màn Điều xe: mỗi đơn chờ có ô chọn lái xe (theo giờ báo sẵn sàng), nút "Giao N lái xe ra đón khách"; đơn đã giao có nút "Gỡ lái xe". Giữ đường "Giao xe không qua app lái xe" cho lái xe chưa dùng app.
- Màn lái xe: "ĐIỂM DANH LƯỢT" → "BÁO SẴN SÀNG"; số thứ tự chỉ để tham khảo. Các chức năng đẩy lên/xuống hàng của tổ trưởng vẫn còn nhưng không còn ý nghĩa giao khách — cân nhắc gỡ ở bước sau.
- pgTAP 16 (19 mục), tổng 835 đạt. Lái xe đang mở app cũ nên tải lại trang.

## M08 Đội xe & GPS (05/12/2026)
- `0030_doi_xe.sql`: RPC `fleet_list` (xe + số chuyến hôm nay + chuyến đang chạy), `fleet_save` (thêm/sửa; không đổi số hiệu xe có sẵn), `fleet_set_status` (Sẵn sàng / Đang sạc / Bảo trì; từ chối xe đang chạy hoặc đang được giao đón khách), `fleet_retire` (Ngừng xe có lý do, không xoá cứng; từ chối xe đang chạy / có lái xe giữ), `fleet_import` (chỉ THÊM, bỏ qua trùng, tối đa 200). Ghi `change_log` FLEET_*. Quyền: `fleet.view` xem, `fleet.edit` sửa, đổi trạng thái cho cả người có `dispatch.assign` (quầy).
- Trang `/doi-xe`: thẻ xe như legacy, lọc trạng thái (thêm "Đã ngừng"), + Thêm xe, Nhập nhiều xe, Tải .csv (UTF-8 BOM), Sửa, Ngừng xe (hộp lý do thay confirm).
- Bản đồ GPS: Route Handler `/api/gps` (cần đăng nhập + quyền `fleet.gps`), gọi GoTrack LẦN LƯỢT từng `GPS_APIKEY*`, timeout 8s, cache 15s, lỗi nghỉ 30s, tài khoản lỗi giữ vị trí cũ; mã GPS không xuống trình duyệt (đã grep bundle sạch). Bản đồ Leaflet nền Esri vệ tinh/đường phố, biển 4 bãi, ghim xe màu theo trạng thái (xanh lá / xanh dương / vàng nhấp nháy khi còn ≤ 10 phút / đỏ khi quá giờ / xám khi chưa có trong Đội xe), tooltip tốc độ + km hôm nay + cập nhật. Hiện ở Đội xe và Bán nhanh; 15 giây/lần chỉ khi tab mở.
- KHÔNG làm: "vị trí mô phỏng theo giờ chạy" của legacy khi GPS mất — thay bằng báo rõ "GPS đang mất kết nối" và giữ vị trí cuối (không bịa vị trí).
- pgTAP 17 (21 mục), tổng 856; Vitest 97.

## M09 Đối soát tiền & phiếu chi (migration 0031)
- Trang `/doi-soat`: chọn ngày (giờ VN), 4 thẻ số liệu (Tổng thu, Chờ đối soát, Chi phí + hoa hồng CTV, Lợi nhuận gộp + biên %), bảng giao dịch lọc theo cách trả / trạng thái, "Xác nhận khớp" từng đơn và "Đối soát tất cả khoản chờ" (báo số đơn bị bỏ).
- Đơn chỉ đối soát được khi đã thu + Hoàn tất + không chờ duyệt miễn bù giờ; máy chủ kiểm lại.
- Phiếu chi `PC-yymmdd-nnn` do máy chủ cấp, tổng tiền máy chủ cộng; bắt buộc ghi người nhận; sửa (expense.edit), xoá mềm có lý do (expense.delete); in tại `/in/phieu-chi/[mã]`.
- Hoàn tiền cho khách: danh sách khoản chờ, nút "Đã hoàn" (Tiền mặt / Chuyển khoản QR).
- Chốt ca theo quầy: quầy nhập tiền thực đếm, máy chủ so với số hệ thống (có tính khoản hoàn chưa chi); lệch phải ghi lý do. Ca đã chốt khoá hủy/đổi đơn của quầy-ngày đó; mở lại cần finance.edit_money + MFA + lý do.
- Chưa làm: xác nhận chuyển khoản (`mark_paid`), khoá ca cho các thao tác khác ngoài hủy/đổi đơn.

## Lái xe xem SĐT khách thêm 3 giờ sau chuyến (migration 0032)
- Chủ chốt 05/12/2026. `driver_customer_phone()`: đơn đang giữ ưu tiên; không có thì lấy chuyến Hoàn tất gần nhất của chính lái xe trong 3 giờ. Quá 3 giờ hoặc chuyến người khác → từ chối. Vẫn giới hạn tần suất + nhật ký PHONE_VIEW.
- Màn chờ lượt có nút "SĐT khách chuyến vừa xong". AGENTS 13 đã sửa.

### Đổi thời hạn xem SĐT: 3 giờ → 2 ngày (migration 0033)
Chủ chốt 05/12/2026. Chỉ đổi khoảng thời gian trong `driver_customer_phone()`; mọi giới hạn khác giữ nguyên.

## M10 CTV & hoa hồng (migration 0034)
- Trang `/ctv`: chọn kỳ (Hôm nay / Tuần này / Tháng này / khoảng ngày), 4 thẻ (hoa hồng đã chốt + dự kiến, doanh thu mang về, khách CTV ghi, tỉ lệ chuyển đổi) và bảng theo từng CTV: khách ghi, khách mua, chuyển đổi, đơn, xe, doanh thu, mức/xe, hoa hồng chốt, dự kiến.
- `ctv_report()`: máy chủ tính. Hoa hồng đã chốt = tổng `orders.ctv_commission` của đơn Hoàn tất (đổi mức sau không đổi số cũ); dự kiến = xe của đơn chưa xong × mức hiện tại; đơn Hủy không tính.
- CTV (`commission.view_own`) chỉ thấy số của mình; kinh doanh / kế toán / giám đốc thấy tất cả.
- "Xuất Excel" (file CSV mở bằng Excel): cần `report.export` (MFA), tối đa 200 CTV, ghi nhật ký `EXPORT_CTV`.
- Chưa làm: thêm CTV mới và sửa mức hoa hồng (thuộc M11 Nhân sự); Best Seller / lịch ca CTV (chờ chủ duyệt, HUMAN_TODO).

## M11 Nhân sự, chấm công định vị, bảng giá (migration 0035)
- Trang `/nhan-su` có 3 tab theo quyền: **Nhân sự** (hr.view), **Chấm công** (hr.attendance_view), **Bảng giá** (hr.view / pricing.edit).
- Nhân sự lưu ở máy chủ: thêm (máy chủ cấp mã NS-xx và mã kích hoạt 6 số), sửa, khoá/mở khoá có lý do (không xoá cứng, không tự khoá mình), chia tổ Thế Miếu / Thái Hòa + tổ trưởng, mức hoa hồng CTV. Thêm người và đổi vai trò là quyền nhạy cảm `settings.roles` (MFA). Mã kích hoạt: cần `hr.activate_code` + MFA, **chỉ xem được 1 lần**, có "Cấp lại mã", nhật ký không chứa mã.
- Chấm công: nút "📍 Điểm danh" trên header cho mọi nhân sự có tài khoản. Máy chủ tự tính khoảng cách (haversine) tới Bãi xe Trần Văn Kỳ, Bãi xe Dịch vụ (bán kính `att_radius`, mặc định 150 m), quầy vé thêm Đại Nội (450 m); xa thì từ chối, `distance_m`/nơi/giờ do máy chủ ghi đè. Trigger chạy cả với bản legacy ghi thẳng bảng (legacy phải gửi toạ độ).
- Bảng quản lý theo ngày (đúng giờ / trễ X phút / chưa điểm danh), tổng hợp tháng (ngày công, lần trễ, phút trễ), cấu hình giờ vào ca / cho phép trễ / bán kính (settings.general), xuất CSV chống công thức Excel. Chỉ hiển thị số lần, không tự xử lý kỷ luật.
- Bảng giá: sửa/thêm gói cần `pricing.edit` (MFA) + lý do, giá bội số 1.000đ, ghi trước/sau (`PRICING_EDIT`). Tên gói, số phút đọc từ bảng.
- Chưa làm: đặt lại mật khẩu cho người đã kích hoạt (cần khoá máy chủ, chờ duyệt); chỉ giám đốc có quyền hr.* theo mặc định — cấp cho kế toán/điều hành bằng phân quyền; thêm CTV chọn vai trò "Cộng tác viên" ở form nhân sự.

## M12 Tổng quan & báo cáo (migration 0036)
- Trang `/tong-quan`, 2 tab. **Tổng quan** (report.view hoặc ticket.view): một ngày giờ VN + bộ chọn ngày; ô KPI (doanh thu, khách, đơn, hàng chờ, xe đang chạy / sẵn sàng / sạc-bảo trì), cảnh báo (chuyến quá giờ, đơn chờ trên 10 phút, xe pin ≤ 20%), biểu đồ thanh theo giờ / nguồn khách / gói / CTV, bảng tổng kết 30 ngày. Đơn Hủy không tính; doanh thu = tiền đã thu.
- **Báo cáo** (report.view): kỳ bất kỳ (hôm nay / tuần / tháng / năm / khoảng ngày), so với kỳ liền trước cùng độ dài, theo nguồn, gói, quầy, CTV; số chuyến theo xe và lái xe chỉ tính đơn Hoàn tất. Tất cả tính ở máy chủ (`dashboard_day`, `report_period`), màn không tải danh sách đơn.
- Xuất Excel (CSV): report.export + MFA, giới hạn 500 dòng mỗi bảng, ghi `EXPORT_REPORT`, chống công thức Excel.

## M13 Cài đặt (migration 0037)
- Trang `/cai-dat` (mục "Cài đặt" mới, nhóm Hệ thống), tab theo quyền:
  - **Phân quyền**: ma trận vai trò × quyền (checkbox) và quyền theo người (Kế thừa / Cho phép / Cấm + cột Kết quả). Cần settings.roles + MFA + lý do; chống leo quyền (chỉ cấp quyền mình có, không sửa quyền của chính mình / vai trò mình giữ, vai trò Giám đốc cố định); nhật ký ghi người thật.
  - **Tài khoản ngân hàng**: tối đa 5, chọn ngân hàng trong danh sách (có BIDV), đúng 1 mặc định, xem thử QR. Mặc định được sao sang `bank_code/bank_acc/bank_name` nên vé và legacy chạy như cũ. Số tài khoản do người dùng tự nhập; cần settings.bank_accounts + MFA.
  - **Cấu hình chung**: SĐT khiếu nại, điểm trả khách, ngưỡng miễn bù giờ. Giờ vào ca / cho phép trễ / bán kính nằm ở Nhân sự → Chấm công.
  - **Nhật ký** (audit.view): lọc bảng, mã, người làm, ngày; xem trước/sau; SĐT che dạng 090****3199, số tài khoản và mã kích hoạt không hiển thị.
  - **Chất lượng dịch vụ**: quyền mới `quality.create` (giám đốc, điều hành, quầy vé) và `quality.manage` (giám đốc, điều hành); ghi khen / góp ý / sự cố / đồ thất lạc gắn đơn, xe, lái xe, đánh giá sao, trạng thái, người xử lý; đã xử lý phải ghi cách xử lý.
- Bỏ như đã chốt: giả lập vai trò, sao lưu JSON trên máy, quy trình 6 bước trình diễn.
- Chưa làm: "ước tính phút gói T06–T08" và "quầy mặc định" (chưa có chỗ nào trong code dùng các giá trị này).

## Sau rà soát độc lập (đợt 1)
- 0039: chặn dò mã kích hoạt — sai 5 lần / 30 phút theo SĐT thì khoá (`activation_check`, `activation_fail`); test pgTAP 23.
- Đổi trạng thái xe: Server Action kiểm quyền `fleet.edit` hoặc `dispatch.assign`.
- CSV đội xe / CTV: chống công thức Excel (ô bắt đầu `= + - @` thêm dấu nháy).
- seed.sql: mã kích hoạt ngẫu nhiên, không cố định.
- 0040 (nhóm 1 sau rà soát): bù giờ nhân trước chia sau (hết thu thừa 1.000đ); `driver_dropoff` khoá đơn trước khoá dòng lái xe (hết deadlock với XE VỀ); giao tay và nhận xe kiểm trạng thái xe; không cấm quyền Giám đốc; đổi tổ trưởng cần `settings.roles`. Test 24.
- 0041: lead_create không tiết lộ CTV đang giữ khách + giới hạn tần suất; gps-map dùng formatDateTime.
- Màn đăng ký/nhập mã MFA TOTP tại /xac-thuc (bấm vào tên ở header). Trước đó chưa có màn nên mọi thao tác cần AAL2 đều bị chặn. Chưa thử trên tài khoản thật.

## 08/12/2026 — Che SĐT khách, cấp lại mật khẩu (0042)
- Bỏ quyền đọc `orders.customer_phone`/`invoice_phone`, bảng `customers`, `change_log`; bỏ `orders` khỏi realtime. Bản cũ dùng database khác nên không bị ảnh hưởng. Thêm cột vào `orders` phải `grant select (cột)`.
- Vé in hiện SĐT dạng `090****3101` (`order_receipt_phones`).
- Nhân sự → "Cấp lại mật khẩu": `hr_account_reset` (MFA, lý do, nhật ký) rồi xoá tài khoản đăng nhập, cấp mã kích hoạt mới. Dùng được cả khi mất điện thoại xác thực 2 lớp.
- Chưa chụp ảnh giao diện so với legacy, chưa thử với tài khoản thật.

## 09/12/2026 — Quét QR để chạy, lái xe thu bù giờ (0043–0046)

- Vé in đủ SĐT khách (0043); đối soát được ngay khi đã thu (0044); màn chốt ca hiện số theo máy (0045).
- 0046 (chủ chốt): lái xe quét mã QR trên vé để bắt đầu chuyến, thay ảnh vé. Không quét được: quầy bấm "Cho xe chạy" + lý do; giao xe không qua app cũng bắt buộc lý do. Cả hai hiện ở bảng tin chuyến.
- Tiền bù giờ do LÁI XE thu; mục "Tiền bù giờ lái xe chưa nộp" ở Đối soát; chưa nộp thì chưa đối soát đơn; ca quầy không tính tiền bù giờ.
- Thu quyền ghi thẳng `orders`, `driver_status` của `authenticated` (đóng nhóm 2 và phần driver_status của nhóm 3).
- Chưa làm (đợt 2): đối chiếu GPS để phát hiện xe chạy không có chuyến / quét trễ.
- 09/12/2026 (0047): chủ chốt TẠM TẮT xác thực 2 lớp trên production (`private.switches`, `mfa = off`). Trái AGENTS 15 trong thời gian tắt. Bật lại: `delete from private.switches where key = 'mfa';`

## 10/12/2026 — Mỗi xe một vé, lái xe tự xếp (0048)

- Chủ chốt: lái xe tự thống nhất thứ tự đón và ca làm trong nhóm Zalo; hệ thống KHÔNG xếp lượt, quầy không giao lái xe nữa.
- Bán vé: đoàn N khách ra `ceil(N/7)` vé (7 + 7 + … + phần còn lại), mỗi vé 1 xe, tiền = giá gói. Các vé cùng đoàn có `group_id`, `group_seq`, `group_size`; chỉ vé đầu mang mã chống bấm đúp, bấm đúp trả lại cả đoàn. Máy in tất cả vé một lượt.
- Lái xe đã Vào ca + nhận xe quét QR trên vé → `driver_start`: máy chủ ghi tên lái xe, số xe, giờ bắt đầu; quầy thấy ngay ở Điều xe. Mỗi vé tính giờ riêng, xe nào trả khách thì vé đó Hoàn tất.
- Không quét được: quầy chọn lái xe đã nhận xe + lý do → `order_start_manual` (ghi `START_NO_SCAN`).
- Lái xe xem khách đang chờ (`driver_waiting`, xếp theo giờ mua vé, SĐT che) — 0049: chủ chốt lái xe KHÔNG xem được số đủ của khách đang chờ (sợ lái xe gọi khách bỏ mua vé ra đón riêng); `driver_waiting_phone` luôn từ chối.
- Giữ cảnh báo đỏ khách chờ từ 10 phút (màn Điều xe và màn lái xe).
- Số chuyến tính lương: `driver_trip_report(từ, đến)` (quyền `finance.reconcile`): 1 chuyến = 1 vé Hoàn tất của lái xe đó. Chưa có màn hình, mới có hàm.
- `order_change`: một vé không đổi lên quá 7 khách (hủy và bán lại).
- Bỏ khỏi giao diện: BÁO SẴN SÀNG, tới lượt, giao lái xe, gỡ lái xe, giao xe tay, bảng sắp xếp hàng lượt. Các hàm cũ (`order_assign_drivers`, `assign_cars_manual`, `order_unassign`, `driver_pickup`) vẫn còn trong DB cho bản cũ, app mới không gọi nữa.
- Test: pgTAP 06, 14, 16 sửa theo luồng mới; thêm 28.

## 10/12/2026 — Sửa theo báo cáo test tải cao điểm (0050)

AI khác test 27 tài khoản TEST, 100 vé. Đã kiểm chứng từng mục rồi mới sửa. Hai mục chủ chốt GIỮ NGUYÊN: lái xe chỉ điểm danh ở 2 bãi (không ở Đại Nội); quầy vé được xem doanh thu cả công ty ở Tổng quan.

- Mất 4G không văng màn trắng: mọi nút gọi máy chủ trên màn lái xe + nút điểm danh đi qua `safeAction` (báo tiếng Việt); thêm `src/app/(app)/error.tsx` làm lớp dự phòng.
- Thu quyền ghi thẳng `expenses`, `driver_events` (bỏ policy insert/update/delete + revoke) — chỉ qua RPC. `next_order_code()` chỉ hàm bán vé gọi được.
- Bán nhanh gửi `leadId` khi bán cho khách CTV giữ chỗ (trước đó CTV mất hoa hồng, giữ chỗ không đóng).
- Chốt ca (`shift_expected`): tiền thu thêm khi đổi gói cộng vào đúng cách khách trả thêm.
- Nhận xe đang sạc → Sẵn sàng; đổi xe thì xe cũ bỏ tên lái xe; danh sách nhận xe bỏ xe đang chạy; bỏ câu "đang đang chạy".
- Báo hỏng xe: lái xe rời xe hỏng (phải nhận xe khác). "Cho xe chạy" ở quầy chỉ liệt kê lái xe có xe Sẵn sàng.
- Số chuyến ở Báo cáo kỳ và Đội xe: chuyến Hoàn tất theo ngày TRẢ KHÁCH (khớp `driver_trip_report`). Doanh thu vẫn theo ngày bán (đã gồm bù giờ).
- `orders_guard`: `search_path ''` + tên đầy đủ.
- Vé mới hiện ngay ở màn lái xe: trigger phát tín hiệu rỗng `orders-pulse` (không mã vé, không SĐT); vẫn giữ tải lại 20 giây phòng rớt kênh.
- Giao diện: hộp hỏi lại trước TAN CA; nút đầu trang cao 44px trên điện thoại; gỡ ô "Tra nhanh 3 số cuối" bị khoá (tra giữ chỗ CTV vẫn ở Bán nhanh); sửa chữ cũ (thời xếp lượt, chỗ cài tài khoản ngân hàng); đơn khách dọc đường hiện đúng "Lái xe đang giữ tiền"; hết lỗi hydrate #418 ở Bán nhanh.
- Dọn action thừa ở màn lái xe (`checkinAction`, `passAction`, `reorderAction`).
- Giữ nguyên có chủ ý: màn Điều xe vẫn hiện vé chờ từ hôm trước (để quầy hủy/hoàn), màn lái xe chỉ hiện vé trong 1 ngày; lái xe tạm nghỉ vẫn nhận được khách dọc đường.
- Test: pgTAP 01, 07, 21 sửa theo luật mới; thêm 29.

## 10/12/2026 — Sửa theo báo cáo test vòng 2, 1000 vé (0051)

AI khác chạy 1000 vé với 25 lái xe + 2 quầy: tiền, bù giờ, hoa hồng, chốt ca khớp từng đồng; không trùng vé, không xe chạy 2 đơn. Đã kiểm chứng từng mục rồi mới sửa.

- Chống "bão tải lại" giờ cao điểm (gặp 86 lỗi quá thời gian ở mốc 320–500 vé): tín hiệu `orders-pulse` chỉ phát khi HÀNG CHỜ đổi (vé mới chờ xe, vé được nhận / hủy), không phát khi gắn ảnh, trả khách, bù giờ. Màn lái xe / Điều xe / Bán nhanh dùng chung `useLiveRefresh`: mỗi máy chờ ngẫu nhiên 0,5–3 giây, tối đa 1 lần / 5 giây, bỏ qua khi tab ẩn hoặc mất mạng, có mạng lại thì tải bù. Bỏ kênh `driver-status-today` (lỗi `invalid column for filter day`, nghe trạng thái cả đội không cần thiết).
- Mất mạng ở quầy / điều xe / kế toán / đội xe / nhân sự / cài đặt / CTV: mọi nút gọi máy chủ đi qua `safeAction` (trước chỉ màn lái xe). Nút "Thử lại" ở `error.tsx` vẫn dùng `retry` (đúng Next.js 16.3+; báo cáo nhầm sang `reset` của bản cũ), thêm dự phòng tải lại trang.
- Tan ca rồi quay lại: nhận xe khác không bắt nhập "lý do đổi xe"; tạm nghỉ sau tan ca mà xe cũ đã có người nhận thì rời xe; quay lại với xe cũ thì xe Đang sạc → Sẵn sàng. Mỗi lái xe chỉ đứng tên 1 xe.
- Xe "Đang sạc" không nhận chuyến (phải nhận lại xe, kiểm xe trước).
- Chốt ca: số đơn chuyển khoản / tiền mặt đếm cả đơn trả thêm bằng cách đó khi đổi gói (tiền không đổi).
- Tổng quan + Báo cáo kỳ: ô "Hoàn tất" và biểu đồ 30 ngày đếm theo NGÀY TRẢ KHÁCH (khớp số chuyến lái xe, đội xe). Doanh thu vẫn theo ngày bán.
- Bán nhanh: bấm "Bỏ" khách CTV giữ chỗ thì trả nguồn khách / CTV / tên về mặc định.
- Chữ cũ: tiêu đề Bán nhanh và Lái xe theo quy trình quét QR; câu sau khi trả khách; chỗ cài tài khoản ngân hàng trên vé.
- Test: pgTAP 29 sửa tên trigger; thêm 30. Vitest thêm `refresh-delay.test.ts`.

## 10/12/2026 — Ảnh minh hoạ cho Hướng dẫn & SOP (0052)
Chủ yêu cầu mỗi bước hướng dẫn có ảnh chi tiết cho nhân viên dễ hiểu.

- 33 ảnh chụp màn hình thật (`public/huong-dan/*.jpg`, 1,9 MB) bằng tài khoản TEST và dữ liệu thử. Khung đỏ + số trên ảnh khớp số thứ tự dòng hướng dẫn. Gắn vào 10/12 SOP (các bước có màn hình quầy / lái xe / kế toán) và các phân hệ. Bấm ảnh mở ảnh gốc để phóng to; bản in SOP in kèm ảnh.
- Ảnh không có dữ liệu khách thật: SĐT thử 0999…, mã QR chuyển khoản và số tài khoản bị làm mờ.
- Viết lại chữ cũ SOP-LX-02 (còn "TỚI LƯỢT", "QUÉT VÉ & BẮT ĐẦU", "trả đơn về quầy" từ trước 0048) và câu các bước khác cho khớp số trên ảnh.
- Chưa có ảnh: Nhân sự, Cài đặt, CTV / hoa hồng, sửa xe ở Đội xe, đối soát / phiếu chi của kế toán — cần tài khoản có quyền Giám đốc để chụp.
- `0052`: bảng "Tổng kết theo ngày (30 ngày)" ở Tổng quan in "10T00:00:00+00:00/12/2026" (có từ 0036: `generate_series` trả timestamptz). Trả kiểu date; màn hình cắt 10 ký tự cho chắc. Test pgTAP 30 thêm 1 kiểm tra; Vitest kiểm mọi ảnh có file và được dùng.

## 10/12/2026 — Vẽ lại Bản đồ xe trực tiếp
Chủ báo phóng to bản đồ không thấy rõ (ghim số xe đè lên nhau, che tên bãi).

- Xe đứng yên cách bãi dưới 200 m gom vào ô của bãi: tên bãi, số xe, các ô số xe theo màu trạng thái. Rê chuột lên số xe để xem chi tiết. Bốn ô đặt bốn hướng khác nhau (Trần Văn Kỳ trên, Thái Hòa trái, Dịch vụ / Bến xe phải) để không chồng nhau.
- Xe đang chạy / đỗ ngoài bãi vẫn cắm ghim theo vị trí thật; ghim sát nhau trên màn hình xếp lưới, tính lại khi phóng to.
- Nút "⛶ Phóng to bản đồ" mở toàn màn hình (Esc / "✕ Thu nhỏ" để về). Sửa lỗi nền trắng khi phóng to (React ghi đè lớp `leaflet-container`).
- Ảnh vệ tinh phóng tới mức 20 (dùng ảnh mức 18 phóng lên), không còn ô trống. Mở ra tự canh thấy đủ 4 bãi.

## 11/12/2026 — Sửa theo báo cáo kiểm thử độc lập (0053)
Hai AI kiểm thử độc lập (báo cáo trong bản sao `test crm`, nhánh `qa/kiem-thu`) tìm 19 lỗi; em kiểm lại từng lỗi trên database thật rồi sửa. Gốc chung: vài bảng cho người dùng ghi THẲNG qua API, bỏ qua các hàm đã kiểm quyền.
- QA-101: không ghi thẳng bảng cài đặt (Kế toán sửa được hạn mức tự miễn, ngưỡng bù giờ, tài khoản ngân hàng). Chỉ ghi qua hàm có quyền.
- QA-102: không chèn thẳng "đã chốt ca" giả (tiền 0, khoá quầy khác). Chỉ qua `shift_close`.
- QA-103: ảnh trả khách phải CÓ THẬT trong kho, do chính người gắn tải lên, tên khớp mã đơn + mã lái xe (trước đây gắn đường dẫn bịa được).
- QA-104: không PATCH thẳng trạng thái xe (xe Bảo trì thành Sẵn sàng). Đổi qua hàm có quyền.
- QA-105 + QA-108: bỏ hàm cũ `road_order_create`; các hàm cũ `queue_*`, `set_staff_team`, `order_add_dropoff_photo` không còn mở cho người chưa đăng nhập.
- QA-106: CTV và lái xe chỉ đọc dòng nhân sự của chính mình (trước đọc được SĐT + hoa hồng của tất cả).
- QA-107: `queue_pass` không còn lọt kiểm quyền khi người gọi không phải nhân viên.
- QA-109: không chèn thẳng nhật ký (`audit_logs`).
- QA-110: kho ảnh trả khách chỉ lái xe, quầy, điều hành, giám đốc được tải lên.
- QA-112: `order_add_dropoff_photo` đổi sang `search_path = ''`.
- QA-005: số lượng phiếu chi gõ "1.5" không còn thành 15 (hàm `toQty`).
- Chưa sửa (Low, giữ lại): QA-001…004, 006…008 (NaN khi chuỗi giờ sai, đọc số âm thành chữ…); QA-111 MFA đang tắt cố ý, nhắc bật trước khi chạy thật.
- Bài test của AI kiểm thử (`31_qa_tien_quyen`) đã đưa vào bộ test, giờ xanh cả.

## 11/12/2026 — Sửa theo báo cáo kiểm thử tổng hợp (0054)
- QR trên vé lấy tên miền từ cấu hình (`APP_URL` / tên miền production của Vercel), không tin header người gọi gửi.
- Kích hoạt tài khoản: mọi lỗi đều đếm vào giới hạn thử và trả cùng một câu, người ngoài không dò ra SĐT nào đã kích hoạt.
- Chấm công và khách hàng: khoá ghi thẳng bảng, chỉ ghi qua hàm của hệ thống.
- Chốt ca: tiền hoàn chia theo kênh khách đã trả (tiền mặt / chuyển khoản, kể cả đơn đã nâng gói), trừ đúng kênh đã chi ra.
- Chốt ca: còn chuyến lái xe chưa nộp tiền bù giờ thì chưa chốt được.
- Đọc tiền bằng chữ với số âm.

## 11/12/2026 — Giao diện điện thoại
- Thanh đầu trang chỉ một hàng: menu, tên màn, Điểm danh, nút tài khoản (tên, hướng dẫn, đăng xuất nằm trong nút này).
- Danh sách dài (Điều xe, Bán vé, Bán nhanh) hiện 20 dòng đầu, có nút "Xem thêm".
- Nút bấm và ô chọn trên điện thoại cao tối thiểu 44px.

## 11/12/2026 — Mã đơn theo ngày tháng năm (0055)
- Mã đơn mới: HD-ddmmyyyy-NNNN (vd HD-11122026-0001), số cuối chạy từ 0001 mỗi ngày giờ Việt Nam, nên số lớn nhất trong ngày = số vé đã bán hôm đó.
- Vé / phiếu thu chỉ in một số (mã đơn), bỏ số "VE-…" trùng. Đơn cũ giữ mã cũ.

## Hàng chờ đăng ký (migration 0057) — 11/12/2026
- Khách đăng ký chờ khi hết xe (SĐT, số khách, tên). Hệ thống cấp số thứ tự theo ngày, tính phút chờ.
- Màn mới "Hàng chờ đăng ký" (`/hang-cho`): banner gợi ý "Có N xe sẵn sàng, gọi khách #a, #b"; nút Gọi / Bán vé / Bỏ qua / Hủy (bỏ qua và hủy phải có lý do).
- SĐT chỉ hiện che; bấm "Gọi" mới hiện đủ số (giới hạn tần suất + ghi `PHONE_VIEW`), giữ chỗ 10 phút.
- "Bán vé" mở Bán nhanh điền sẵn số khách; `sell_order` nhận thêm `p_waitlist_id`, tự lấy SĐT và đóng dòng chờ trong cùng giao dịch.
- Quyền mới `waitlist.manage` cho giám đốc, điều hành, quầy bán vé. Cuối ngày dòng chưa bán tự hết hạn.
- Kèm 23 test pgTAP (cho phép + từ chối) và test Vitest cho gợi ý gọi khách.
- Cũng ghi nhận: migration 0056 (Điều xe hiện SĐT che) và nút "Hủy đơn" có lý do ở khách đang chờ xe.

## Tivi /tivi và trang khách /luot (migration 0058–0060) — 12/12/2026
- `/tivi` (màn hình tivi) và `/luot` (khách quét QR xem lượt) mở cho người chưa đăng nhập, dữ liệu qua `public.tv_board()`.
- Hiện số thứ tự đăng ký, SĐT che kiểu `0352***727` (chủ chốt 12/12/2026: 4 số đầu + 3 số cuối), số phút chờ, xe sẵn sàng / đang về / đang chạy. Không tên, mã đơn, SĐT đầy đủ.
- Khách xem lượt bằng SỐ THỨ TỰ quầy báo khi đăng ký (không trùng trong ngày).

## Sửa theo báo cáo test vòng 4 (migration 0062) — 12/12/2026
- Khách nước ngoài gõ chữ vào ô SĐT / WhatsApp bị từ chối (trước đây tự cắt chữ rồi lưu số sai).
- Số quốc tế ngắn (6–7 số) vẫn có SĐT che (`12***56`), không còn rỗng hay `***`.
- Trang `/luot`: chỉ khớp khi gõ đúng 3 số cuối hoặc từ 7 số trở lên; ví dụ gợi ý đổi thành `12 hoặc 727`.
- Tivi: mỗi dòng hiện số khách, tối đa 8 dòng, chữ co lại trên màn hẹp. Màn quầy: giữ chỗ hết hạn hiện chữ đỏ.

## Tivi hiện số xe và tên khách (12/12/2026, chủ yêu cầu)
- `0063`: `tv_board()` thêm `name` (tên khách ghi ở hàng chờ, cắt 40 ký tự). Quyết định của chủ: tên hiện công khai trên /tivi; mã đơn và SĐT đủ vẫn không lộ.
- Tivi: "N khách" đổi thành "N xe" (ceil(N/7)), thêm tên nếu có.

## M14 Hóa đơn điện tử Viettel (12/12/2026)
- `0064`: quyền `finance.einvoice_view/issue` (giám đốc, kế toán), bảng `einvoices` (RLS), RPC `einvoice_list/prepare/set_payload/record/recheck_ticket/get/save_settings`, trigger khóa tiền / hủy đơn đã có hóa đơn. Số `0057`/test `33` trong đầu bài đã bị dùng nên đổi thành `0064`/test `35`.
- Màn `/hoa-don-dien-tu`: cài đặt (thuế, mẫu số, ký hiệu, bên bán), danh sách đoàn chờ xuất, hóa đơn đã xuất, Kiểm tra lại, tải PDF.
- Tài khoản Viettel ở biến môi trường `SINVOICE_*` (chưa cài: nút Xuất báo chưa nối Viettel). Chưa thử với Viettel thật; phần `getPdf` chờ xác nhận định dạng file (mảng byte hay Base64).
- Chưa làm (đợt 2): chạy tự động định kỳ, hóa đơn thay thế / điều chỉnh, khách lẻ không lấy hóa đơn.

## M14b Xuất hóa đơn ngay lúc bán (12/12/2026, chủ chốt)
- Khách đề nghị hóa đơn (tích ô trong Bán nhanh) thì sau khi lưu đơn, máy chủ gửi Viettel ngay và in số hóa đơn, ký hiệu, mã tra cứu lên vé. Khách không đề nghị thì không có hóa đơn.
- Đoàn nhiều xe: MỘT hóa đơn, mọi vé in cùng số. Hóa đơn lúc bán chỉ có tiền vé; bù giờ thu thêm sau KHÔNG vào hóa đơn (chủ: khách bù giờ thì trả tiền, không xuất).
- Đơn đã xuất hóa đơn: khóa đổi tiền vé / hủy (chủ: xuất vé rồi khả năng đổi trả thấp). Bù giờ thu thêm vẫn ghi được.
- Lỗi Viettel / chưa nối Viettel không làm hỏng việc bán: vé in "Hóa đơn chưa có số", kế toán xuất hoặc Kiểm tra lại ở màn Hóa đơn điện tử.
- `0065`: `einvoice_prepare_sale`, `einvoice_for_order`; quầy (ticket.invoice) chỉ ghi hóa đơn của chính mình vừa tạo trong 15 phút; trigger khóa chỉ phần tiền vé.

## Bán vé tự đối soát + gọn tivi (13/12/2026, chủ chốt)
- `0066`: quyền riêng `finance.reconcile_own` (Bán vé, Giám đốc). Bán vé đối soát được đơn DO MÌNH BÁN (tiền mặt lẫn chuyển khoản, chủ: quầy thu trực tiếp, loa công ty báo tiền về). Đơn người khác bị từ chối; "Đối soát tất cả khoản chờ" chỉ khớp đơn của mình. Không cấp `finance.reconcile` chung vì quyền đó còn mở báo cáo lương / bù giờ.
- Trigger `orders_guard` chỉ cho phép đặt `reconciled` khi `reconcile_order` bật cờ `app.reconcile`; Bán vé không tự gỡ đối soát. Sửa tiền / mở lại vẫn Giám đốc, Kế toán.
- `requirePermission` nhận mảng quyền (có một trong các quyền là đủ).
- Tivi `/tivi`: bỏ khung "Xe đang chạy".
- Đối soát tiền: cột Trạng thái dạng nhãn màu (xanh "✓ Đã đối soát", vàng "⏳ Chờ đối soát", đỏ hồng khi bị vướng), nút "Xác nhận khớp" màu xanh lá.

## Quyền chỉ xem + quyền riêng từng người (13/12/2026, chủ chốt)
- `0067`: ba quyền chỉ xem `dispatch.view` (Điều xe), `waitlist.view` (Hàng chờ), `queue.view` (Hàng lượt), không vai trò nào có sẵn (trừ Giám đốc), gán cho từng người bằng quyền riêng. Các RPC ĐỌC (`dispatch_board`, `trip_feed`, `overtime_report`, `waitlist_list`, `driver_home`, `driver_waiting`, `driver_events_today`) nhận thêm quyền xem; mọi RPC GHI vẫn kiểm quyền thao tác như cũ.
- Màn Hàng chờ ẩn ô đăng ký và nút Gọi / Bán vé / Bỏ qua / Hủy khi chỉ có quyền xem.
- Bác Sử (NS-100): Điều hành nhưng chỉ xem Điều xe, Hàng lượt, Hàng chờ, Đội xe. Anh Thạnh (NS-101): Điều hành xem hết, bị chặn `ticket.sell` và `ticket.change`. Cả hai là quyền riêng (bảng `user_permission_overrides`), không đổi vai trò.

## Màn "Ca làm hôm nay" cho bên quản lý xe (13/12/2026, chủ chốt)
- `0068`: quyền `shift.view` (chỉ Giám đốc có sẵn, gán từng người) + RPC `shift_board(p_day)` chỉ đọc. Màn `/ca-lam-viec`: ai đã điểm danh / chưa, giờ vào, giờ ra, đi trễ, lái xe đi xe nào, trạng thái (đang chạy / chờ lượt / tạm nghỉ / ra ca), số chuyến, xe nào đang có người nhận. Lọc Lái xe / Bán vé / Chưa điểm danh, chọn ngày xem lại. Tự cập nhật 30 giây. Không hiện SĐT.
- Dành cho bác Sử và anh Thạnh (quản lý xe).

## Màn Bán vé gọn hơn, quầy không hủy đơn (13/12/2026, chủ chốt)
- `0069`: gỡ quyền `ticket.cancel` khỏi Bán vé (chủ: khách mua vé xong 1–2 phút là lên xe). Giám đốc vẫn hủy khi bán nhầm (lý do, hoàn 100%, nhật ký). Bán nhầm gói / số khách: quầy dùng "Đổi gói / số khách" khi xe chưa chạy.
- Danh sách vé: ô tra khách và 4 nút lọc ở trên; ngày / nguồn / CTV / Xóa lọc gom vào "Lọc thêm". Mỗi vé có nút "In vé" lớn; "Đổi gói / số khách" và "Hủy đơn" (chỉ Giám đốc) nằm trong "⋯ Thêm".
- Hàng chờ đăng ký (quầy) và tivi: khách đã được GỌI thì cả ô đổi nền vàng, chữ đậm tối, số thứ tự nền đen, để dễ nhận biết.

## Sửa theo báo cáo test vòng 5 (13/12/2026)
- `0070`: `sell_order` khóa theo mã chống bấm đúp (bấm song song cùng mã không còn lỗi trùng), SĐT phải 10–11 số bắt đầu bằng 0 (khách nước ngoài để trống), MST chỉ 10 hoặc 13 số, không có chữ (13 số lưu dạng `xxxxxxxxxx-xxx`). `einvoice_set_payload` / `einvoice_record` kiểm quyền trước khi tra hóa đơn (lái xe nhận 42501). `order_change` không còn bảo quầy "hủy vé". `finance_day` trả cờ `mine`.
- `app_settings`: người đăng nhập không đọc được toạ độ bãi (`depot_lat/lng/radius_m`) và cấu hình hóa đơn (`einvoice_*`); app đọc cấu hình hóa đơn qua RPC nên không ảnh hưởng.
- Đối soát: quầy chỉ thấy nút "Xác nhận khớp" ở đơn của mình. Bán vé: ghi chú hóa đơn nói rõ khi chưa nối Viettel. Tivi: "N xe" không xuống dòng; trang /luot bỏ dòng "Xe đang chạy". Hướng dẫn: chỉ Giám đốc hủy đơn.
- Không sửa: `driver_start` quá 25 giây khi 25 người bấm cùng lúc là do hai bên test chạy cùng lúc trên một database (không có khóa chung trong code); `fleet_set_status`, `ot_receive`, `refund_settle` cho quầy là theo thiết kế.

## Giờ xe về bãi theo điểm trả khách (14/12/2026, chủ chốt)
- `0071`: thêm điểm trả "Nguyễn Hoàng"; cài đặt `dropoff_return_min` = Chương Đức 5 phút, Hòa Bình 10, Kiến Trung 10, Nguyễn Hoàng 15 (Thái Hòa không tính). Khi lái xe báo đã trả khách (hoặc quầy hoàn tất chuyến), máy chủ ghi giờ dự kiến về bãi vào vị trí xe: "Đang về bãi · trả khách 09:05 · về bãi 09:15". Đoàn trả nhiều điểm: lấy điểm lâu nhất.
- Hiển thị: Điều xe (quầy) "Dự kiến về bãi lúc 09:15 (còn 10 phút)", tivi `/tivi` khung "Xe sắp về bãi", trang `/luot` (lái xe) "Xe đang về bãi: 12 (còn 7 phút)".

## Lái xe giám sát chéo nhau (14/12/2026, chủ chốt)
- `0072`: RPC `driver_board()` (quyền `queue.self` / `queue.reorder` / `queue.view`) trả xe đang chở khách (lái xe, xe, gói, giờ đi, còn bao lâu, điểm trả, số phút về bãi) và mọi chuyến đã chạy trong ngày của từng lái xe. KHÔNG có SĐT, tên khách, tiền, toạ độ.
- Điểm trả và giờ về bãi tự hiện khi lái xe bấm "Đã trả khách" như cũ, không có nút báo riêng.
- Màn mới `/lai-xe/giam-sat` (nút "Xem xe khác đang chạy & chuyến trong ngày" ở đầu màn Lái xe): thẻ từng xe đang chạy (quá giờ đỏ) + danh sách chuyến trong ngày theo từng lái xe.

## Hiện khoảng cách khi điểm danh (14/12/2026, chủ chốt)
- `0073`: RPC `attendance_distance(lat, lng)` chỉ đọc: máy chủ trả tên bãi gần nhất, số mét, bán kính cho phép, còn phải lại gần bao nhiêu mét. Không trả toạ độ bãi, không ghi điểm danh.
- Hộp "Điểm danh": mở ra là tự đo, hiện "Bạn đang cách Bãi xe Trần Văn Kỳ khoảng 320 m" + xanh (trong phạm vi, điểm danh được) hoặc đỏ (cần lại gần thêm N m). Nút "Đo lại".

## Khách chờ xe: tô màu theo đoàn (14/12/2026, chủ chốt)
- `0074`: `driver_waiting` trả thêm `group_id`. Danh sách "Khách đang chờ xe" của lái xe: các vé cùng một đoàn nhiều xe cùng màu (thanh màu bên trái + nhãn "ĐOÀN A · 3 xe · còn N vé chờ"); đoàn khác màu khác chữ. Vé lẻ giữ nguyên.

## Khách phàn nàn: tra ai chạy chuyến (14/12/2026, chủ chốt)
- `0075`: RPC `trip_lookup(q)` cho quầy vé, lái xe, điều hành, giám đốc (quyền hàng lượt hoặc `ticket.view`). Gõ 3 số cuối hoặc CẢ SỐ SĐT khách (chủ chốt: gõ full vẫn phải ra), hoặc mã vé (từ 4 ký tự) → xe nào, lái xe nào, đón / trả lúc mấy giờ, trả ở đâu. Kết quả luôn chỉ hiện SĐT dạng che, không bao giờ trả số đủ; giới hạn 30 lần / phút; tra theo SĐT ghi nhật ký `PHONE_LOOKUP`. Bỏ đơn đã hủy, 30 ngày gần nhất, tối đa 30 dòng.
- Ô "🔎 Khách phàn nàn: ai chạy chuyến này?" ở đầu trang `/lai-xe/giam-sat`. Danh sách đơn ở Bán vé: dòng xe + lái xe nay là khung xanh nổi bật.

## Khách CTV: hiện tên CTV + thông báo trong ứng dụng (14/12/2026, chủ chốt, cách A)
- `0076`: bảng `ctv_notifications` (RLS: CTV chỉ đọc thông báo của mình, giám đốc đọc hết; ghi qua RPC / trigger). RPC `lead_match_phone(phone)`: quầy gõ ĐỦ SĐT (10 số) ở Bán nhanh hoặc Hàng chờ, trùng khách CTV giữ chỗ hôm nay thì trả tên CTV (SĐT che), báo CTV "khách đã tới quầy" (một lần / khách), ghi nhật ký `PHONE_LOOKUP`.
- `sell_order` tự gắn CTV (nguồn `CTV`, hoa hồng) khi SĐT khách trùng khách CTV giữ chỗ hôm nay dù quầy không bấm chọn (kể cả bán từ Hàng chờ). Khách chuyển "Đã mua vé" thì trigger báo CTV "đã mua vé <mã đơn>".
- CTV: chuông "🔔 Thông báo" ở đầu trang (số đỏ chưa đọc), tự cập nhật 20 giây, có thông báo mới thì hiện toast + rung. Chưa gửi Zalo / SMS (cách B làm sau khi có tài khoản dịch vụ).

## CTV chỉ được báo khi khách đã mua vé (14/12/2026, chủ chốt)
- `0077`: `lead_match_phone` không còn gửi thông báo "khách tới quầy" (quầy vẫn thấy tên CTV khi gõ đủ SĐT). CTV chỉ nhận thông báo "đã mua vé".

## 14/12/2026 — Quầy xem khách CTV và đưa vào hàng chờ (0078)
- Trang **Khách CTV** của quầy vé giờ hiện danh sách khách CTV gửi hôm nay: giờ gửi, số khách, gói, tên CTV, SĐT che (`090****456`), trạng thái (Chưa tới quầy / Đang trong hàng chờ / Đã mua vé).
- Ô tra: 3 số cuối, số đủ (kể cả +84), tên khách hoặc tên CTV. Tự tải lại 20 giây.
- Nút **⏳ Đưa vào hàng chờ** (quyền `waitlist.manage`): máy chủ lấy SĐT trong DB theo id, không đưa số đủ xuống trình duyệt; không đưa trùng, không đưa khách đã mua vé.
- RPC mới `lead_board(q)`, `lead_to_waitlist(id)`. Test `47_quay_xem_khach_ctv.test.sql`.

## 14/12/2026 — Hàng chờ giữ gói và CTV, Bán nhanh điền sẵn (0079)
- Khách CTV đưa vào hàng chờ mang theo **gói khách muốn đi** và **CTV giới thiệu** (cột mới `waitlist.route_code`, `ctv_code`).
- Màn Hàng chờ hiện thêm dòng 🎫 gói và 🤝 CTV. Bấm "Bán vé" thì Bán nhanh điền sẵn gói, tên, số khách, SĐT (che, chỉ đọc), mở sẵn ô tên.
- Bán xong, hệ thống tự gắn CTV (khớp SĐT với khách CTV) để tính hoa hồng và báo CTV. Test `48_hang_cho_giu_goi_ctv.test.sql`.

## 14/12/2026 — Hàng chờ: ô tra "khách đứng thứ mấy" (không cần migration)
- Đầu màn Hàng chờ có ô 🔎 tra theo số thứ tự, 3–4 số cuối SĐT, số đủ (kể cả +84) hoặc tên. Hiện: đứng thứ mấy, phía trước còn bao nhiêu đơn (khách, xe), đã chờ bao lâu, đã được gọi chưa.
- Tra ngay trên danh sách đang hiển thị (SĐT đã che), không gọi máy chủ, không lộ số đủ.

## 14/12/2026 — Nhận xe phải điểm danh, bỏ kiểm xe/pin (0080)
- Lái xe **điểm danh vào ca xong mới chọn được xe** (máy chủ kiểm: lần điểm danh gần nhất hôm nay phải là "vào ca"). Chưa điểm danh thì màn Lái xe hiện nút to 📍 ĐIỂM DANH thay cho ô chọn xe. Cài đặt `driver_need_checkin` = `0` để tắt điều kiện này (mặc định bật).
- Bỏ phần tick kiểm lốp / đèn / phanh / gương / ghế và ô nhập % pin khi nhận xe. `driver_take_car` vẫn nhận pin tuỳ chọn.
- Nút 📍 Điểm danh trên thanh trên cùng to hơn, tiêu đề hộp "📍 ĐIỂM DANH". Điểm danh xong màn tự tải lại.
- Cập nhật chữ trong trang Hướng dẫn. Test `49_nhan_xe_phai_diem_danh.test.sql`.

## 14/12/2026 — Báo cáo quầy vé chi tiết + xuất file (0081)
- Trang **Tổng quan** có thẻ thứ ba **Báo cáo quầy vé** (ai có quyền xem đơn vé đều thấy). Chọn Hôm nay / Tuần này / Tháng này hoặc khoảng ngày (tối đa 3 tháng).
- Hiện: tổng tiền vé, tiền mặt, chuyển khoản, tiền bù giờ, số xe đi, số đơn / khách, đơn hoàn tất / đang chạy / chờ xe, đơn hủy và tiền hoàn.
- Bảng **từng gói** (số đơn, khách, xe, tiền), theo cách thanh toán, theo quầy, theo nguồn khách; **chi tiết từng đơn** (mã, giờ bán, quầy, gói, khách, xe, tiền, thanh toán, nguồn / CTV, trạng thái, xe và lái xe). SĐT khách chỉ ở dạng che.
- Nút **⬇ Xuất file Excel** (CSV có tiếng Việt) cho quầy vé, kế toán, giám đốc: quyền mới `report.counter_export` (nhạy cảm → MFA khi bật), tối đa 3000 đơn, ghi nhật ký `EXPORT_REPORT`.
- RPC `counter_report(từ, đến, xuất?)`. Test `50_bao_cao_quay_ve.test.sql`, `counter.test.ts`.

## Xuất báo cáo quầy vé ra Excel (.xlsx) có màu, kẻ bảng
- Thay file CSV bằng file Excel thật: trang "Tổng hợp" (tiêu đề, chỉ số chính, từng gói / thanh toán / quầy / nguồn, có dòng Cộng) và trang "Chi tiết đơn" (tiêu đề cố định, bộ lọc, đơn hủy tô hồng, số và giờ là dữ liệu thật).
- Không thêm thư viện: tự viết bộ ghi xlsx (`reports/domain/xlsx.ts`). Không đổi database; quyền và ghi nhật ký xuất giữ nguyên.

## Hàng chờ tách đoàn thành từng xe, tô màu theo đoàn (0082)
- Đăng ký chờ hoặc đưa khách CTV vào hàng chờ: đoàn N khách được tách thành `ceil(N/7)` ô, mỗi ô một xe (7, 7, 7, 4…), cùng mã đoàn. Màn Hàng chờ tô màu và ghi "Đoàn A · xe 2/4"; mỗi ô gọi / bán vé / bỏ qua riêng. Dòng cũ giữ nguyên. Migration `0082`, test pgTAP `51`.

## Quầy xem SĐT đủ khách CTV (0083) — chủ chốt 14/12/2026
- Bảng "Khách CTV hôm nay" của quầy hiện SĐT ĐỦ (ngoại lệ AGENTS 13). Vẫn kiểm quyền, giới hạn 60 lần/phút/người, ghi `PHONE_VIEW` (không ghi số, tối đa 1 dòng/10 phút/người). Các màn khác vẫn che. Test pgTAP 47 cập nhật.

## Viết lại Hướng dẫn & SOP (15/12/2026)
- Thêm SOP-QV-03 "Hàng chờ đăng ký khi hết xe" (8 bước: đăng ký, khách CTV tới quầy, đoàn tách xe, tra thứ tự, gọi, bán vé, bỏ qua/hủy, tivi và trang xem lượt), mục hướng dẫn "Hàng chờ đăng ký", phần quầy xem khách CTV, báo cáo quầy vé + xuất Excel. Cập nhật SOP-CTV-01, vai trò Bán vé / Điều hành / Giám đốc (thêm màn Hàng chờ) và quy tắc SĐT che. Chưa có ảnh chụp cho các mục mới.
- Thêm 8 ảnh minh hoạ cho SOP-QV-03 (hàng chờ, khách CTV ở quầy, đoàn tách xe, tra thứ tự, gọi / bán vé / bỏ qua) và báo cáo quầy vé (chụp bằng tài khoản TEST-BV2, dữ liệu thử đã dọn).

## Ca làm hôm nay đếm thêm Kỹ thuật (0084) — 15/12/2026
- Màn Ca làm hôm nay đếm thêm nhân viên Kỹ thuật (Tý, Lâm): tổng 36 = 31 lái xe + 3 bán vé + 2 kỹ thuật; có thêm ô lọc Kỹ thuật. Điều hành, kế toán, kinh doanh, giám đốc vẫn không đếm. Đã khoá NS-99 và 27 tài khoản TEST-LX / TEST-BV (chỉ tắt, không xoá).

## Sửa: tắt điểm danh phải mở được chọn xe ở màn Lái xe (15/12/2026)
- Màn Lái xe còn tự chặn chọn xe khi chưa điểm danh dù công tắc `driver_need_checkin` đã tắt. Nay màn đọc công tắc và cho chọn xe khi tắt. Không đổi database.

## Tổ trưởng: màn "Tổ của tôi" và nền khác màu (0085) — 15/12/2026
- Quyền mới `team.view` chỉ gán cho vai trò phụ `to_truong` (lái xe có dấu tổ trưởng). RPC `team_board(p_day)` chỉ trả người CÙNG `staff.team` với tổ trưởng gọi (giờ vào / ra, trễ, xe, chuyến; không SĐT, không toạ độ). Người không phải tổ trưởng hoặc chưa có tổ bị từ chối ở DB.
- Màn `/to-cua-toi` dùng lại bảng ca làm, bỏ phần xe. Lái xe không có sidebar nên nút "Tổ của tôi" nằm trên đầu trang.
- Tổ trưởng có nền vàng nhạt, đầu trang viền vàng và nhãn "Tổ trưởng" để phân biệt với lái xe thường.
- Giám đốc không có `team.view` (test 02 cập nhật). Test pgTAP 52 (cho phép + từ chối), vitest nav.

## Tổ trưởng xem doanh thu và từng chuyến của tổ (0086) — 15/12/2026
- Quyền mới `team.revenue` chỉ gán cho vai trò phụ `to_truong` (Giám đốc không cần). RPC `team_revenue(p_from, p_to)` chỉ trả chuyến do người CÙNG `staff.team` chạy: doanh thu (tiền + bù giờ, chỉ đơn Hoàn tất), số chuyến, số khách, từng người và từng chuyến. Tối đa 31 ngày và 400 dòng mỗi lần.
- SĐT khách trong danh sách chuyến LUÔN che (090****111). Chưa có ngoại lệ số đủ cho tổ trưởng (AGENTS 13).
- Hiện trên màn `/to-cua-toi`, dưới bảng ca làm; có nút Hôm nay / Tuần này / Tháng này và chọn khoảng ngày.
- Test pgTAP 53 (cho phép + từ chối), 02 cập nhật, vitest `team.test.ts`.

## Tổ trưởng xem SĐT đủ của chuyến trong tổ (0088) — chủ chốt 15/12/2026
- Ngoại lệ AGENTS 13: trong danh sách "Từng chuyến" của màn Tổ của tôi, tổ trưởng thấy SĐT ĐỦ của khách. Chỉ chuyến do người CÙNG tổ chạy, tối đa 400 dòng / 31 ngày.
- Giới hạn 30 lần xem / phút / người, ghi `PHONE_VIEW` (không ghi số) tối đa 1 dòng / 10 phút / người. `team_revenue` nay là hàm VOLATILE vì có ghi nhật ký.
- Các màn khác của lái xe vẫn che; lái xe thường vẫn không xem số đủ.

## Ra ca không cần đã vào ca (0089) — 15/12/2026
- Hôm nay điểm danh tắt nên sáng chưa ai vào ca; nay bật lại thì chị lái xe không ra ca được ("Bạn chưa điểm danh vào ca hôm nay"). `attendance_checkin('ra')` nay cho ra ca dù chưa vào ca; vẫn kiểm vị trí và chặn ra ca hai lần.
- Nút "Ra ca" trên màn Điểm danh bật khi chưa ra ca. Màn Ca làm hôm nay hiện "Đã ra ca" cho người chỉ có giờ ra (trước đó hiện "Chưa điểm danh"). Test pgTAP 54, vitest `personStatus`.

## Tài khoản thử bỏ qua định vị khi điểm danh (0090) — 15/12/2026
- `app_settings.att_skip_location` liệt kê mã tài khoản thử (mặc định `TEST-LX01`) được vào ca / ra ca không cần định vị. Chỉ mã bắt đầu `TEST-` mới được bỏ qua; tài khoản thật KHÔNG bao giờ được bỏ qua, dù có ghi tên trong danh sách (kiểm ở DB, `private.att_skip`).
- Màn Điểm danh của tài khoản thử không hỏi GPS, hiện dòng "Tài khoản thử: không cần định vị". Dòng điểm danh ghi chú "Tài khoản thử (bỏ qua vị trí)". Test pgTAP 55.
- Hết thử: xoá giá trị `att_skip_location` (hoặc khoá tài khoản thử).

## Bỏ nút Tan ca, chỉ còn Điểm danh → Ra ca (0091) — chủ chốt 15/12/2026
- Xoá nút "🏁 TAN CA" và hộp xác nhận trên màn Lái xe. Lái xe hết ca chỉ bấm "📍 Điểm danh" → "Ra ca".
- `attendance_checkin('ra')` của lái xe nay cũng làm việc của tan ca: trạng thái `tan_ca`, xe về "Đang sạc" ở "Bãi sạc (tan ca)", thôi nhận khách. Đang có khách (`toi_luot`, `dang_chay`) thì báo "Bạn đang có khách, xong chuyến mới ra ca". Chưa vào ca mà ra ca vẫn được (0089). Test pgTAP 56.
- Cập nhật chữ trong Hướng dẫn & SOP. Ảnh `lx-nghi-tan-ca` còn cũ (còn nút Tan ca), cần chụp lại bằng tài khoản thử.

## Màn Lái xe: chữ "VÀO CA" to tràn màn hình trước khi vào ca (15/12/2026)
- Lái xe chưa vào ca (hoặc đã ra ca) thấy một khối xanh cao gần hết màn hình với nút chữ rất to "📍 VÀO CA" (bấm mở hộp Điểm danh). Vào ca xong mới hiện danh sách chọn xe. Không đổi database.
- Hộp Điểm danh: lúc đo vị trí hiện chữ nhấp nháy "📡 Đang load định vị, chờ vài giây…"; bấm Vào ca / Ra ca thì nút hiện "📡 Đang lấy định vị…" rồi "Đang ghi…". Không đổi database.
- Gộp thành MỘT màn: khối "VÀO CA" ở màn Lái xe có luôn dòng đang load định vị / khoảng cách tới bãi và nút VÀO CA to, bấm là vào ca ngay, không mở hộp thứ hai. Nút "📍 Điểm danh" trên đầu trang vẫn dùng cho Ra ca. Logic điểm danh dùng chung (`use-checkin`). Không đổi database.
- Khối VÀO CA thân thiện hơn: chào "Chào buổi sáng" cố định kèm tên ("Chào buổi sáng An 👋"), một câu vui đổi theo ngày, các dòng định vị viết lại gần gũi (đang hỏi vệ tinh, tới bãi rồi, còn xa bãi chút xíu). Câu chữ ở `features/hr/domain/friendly.ts` có test. Không đổi database.
- Vào ca trễ: ngoài dòng "trễ N phút", hiện thêm lời nhắn nhẹ "Hôm nay chị Thư đi trễ N phút nè, nhưng không sao đâu nha, lần sau chị đi sớm hơn nhé 😊" (anh / chị theo giới tính; chưa biết thì không xưng). Chữ ở `friendly.ts` có test. Không đổi database.

## 15/12/2026 — Nhân sự bắt buộc chọn giới tính (0093)
- Form Thêm/Sửa nhân sự có ô "Giới tính (anh / chị)" bắt buộc; máy chủ từ chối nếu thiếu.
- Tổ chọn được: "Tổ anh An", "Tổ anh Lâm" (sửa lỗi lái xe đã chia tổ mới không sửa được trong Nhân sự).

## 15/12/2026 — Bù giờ: trừ 5 phút cho khách
- Chủ chốt: thu = số phút quá trừ 5 (quá 20 phút thu 15, quá 30 phút thu 25); quá ≤ 5 phút không thu. Chỉ đổi cài đặt `overtime_allowance_min` 0 → 5, không đổi code. Quầy miễn ≤ 50.000đ kèm lý do, trên đó điều hành/giám đốc duyệt sau (trong ca).

## 15/12/2026 — Đoàn nhiều xe: lái xe quét đầu tiên mời lái xe đi cùng (0094)
- Chủ chốt: vẫn MỖI XE MỘT VÉ (đoàn N khách → ceil(N/7) vé). Lái xe quét vé đầu tiên của đoàn thì thấy danh sách lái xe đang rảnh (đã vào ca, có xe, chưa chở khách, xe sẵn sàng) và mời đủ số xe còn thiếu.
- Lái xe được mời phải BẤM ĐỒNG Ý (hiện nút to ở đầu màn Lái xe, hạn 5 phút); đồng ý thì máy chủ gắn vé còn chờ của đoàn vào xe họ (`start_trip`, nhật ký `GROUP_ACCEPT`), từ chối thì không ảnh hưởng. Vé không ai nhận vẫn quét tay như cũ.
- Bảng mới `group_invites` (RLS bật, không policy: chỉ qua RPC `driver_group_panel/invite/answer`). Nhật ký `GROUP_INVITE`, `GROUP_DECLINE`. Cùng quyền `queue.self`. Tiền, bù giờ, hoa hồng không đổi (tính từng vé). Ngoại lệ so với AGENTS 21 (lái xe tự quét từng vé) đã được chủ đồng ý.
- Test pgTAP 58.
- Giờ bắt đầu: cả đoàn cùng một giờ = giờ máy chủ ghi lúc lái xe đầu quét vé; người đồng ý chậm vẫn tính từ giờ đó (không kéo giờ được, bù giờ đủ cho mọi xe).

## 16/12/2026 — Nút "🏠 Trang chủ" cho lái xe / CTV
- Tổ trưởng báo màn "Tổ của tôi" không có chỗ quay về. Người dùng không có menu bên (lái xe, CTV) thấy nút Trang chủ trên đầu mọi màn phụ (trừ màn chính và Hướng dẫn, vốn đã có nút riêng).

## 16/12/2026 — Sửa lỗi danh sách hóa đơn điện tử (0095)
- `einvoice_list` báo "subquery uses ungrouped column o.group_id" trên Postgres thật (PGlite bỏ qua nên test nội bộ vẫn xanh): màn Hóa đơn điện tử của Giám đốc/Kế toán không tải được danh sách chờ xuất. Sửa bằng cách gom nhóm trước rồi lọc ở lớp ngoài; kết quả giữ nguyên. CI GitHub (supabase test db) đỏ vì lỗi này từ 12/12.

## 16/12/2026 — Bác Sử, anh Thạnh chỉ điểm danh, không tính đi trễ (0096)
- Chủ chốt: NS-100 (Bác Sử) và NS-101 (anh Thạnh) vẫn điểm danh nhưng số phút trễ luôn là 0 ở mọi nơi (lời nhắn khi vào ca, Ca làm hôm nay, Tổ của tôi, báo cáo điểm danh ngày và tháng).
- Danh sách nằm ở `app_settings.att_no_late` (mã cách nhau dấu phẩy), thêm / bớt người chỉ cần sửa cài đặt. Test pgTAP 59.

## 16/12/2026 — Đầu trang của tổ trưởng không còn tràn màn hình điện thoại
- Các nút Tổ trưởng / Trang chủ / Tổ của tôi / Điểm danh xuống dòng thay vì tràn ngang (kiểm ở 360 và 390 px: không có thanh cuộn ngang).

## 16/12/2026 — Ca làm hôm nay: lái xe đã nhận xe hiện "Sẵn sàng", không phải "Tạm nghỉ"
- Từ khi bỏ hàng lượt, lái xe nhận xe xong ở trạng thái `nghi` (sẵn sàng, chưa chở khách) nhưng màn Ca làm / Tổ của tôi gọi nó là "Tạm nghỉ". Sửa: có xe → "Sẵn sàng", chưa nhận xe → "Đang trong ca", chỉ ai bấm TẠM NGHỈ mới hiện "Tạm nghỉ". Chỉ đổi cách hiển thị, không đổi dữ liệu.

## 16/12/2026 — Menu Tài khoản của tổ trưởng không còn bị cắt trên điện thoại
- Sau khi đầu trang xuống dòng, nút Tài khoản nằm ở mép trái nên menu (Tên, Về màn làm việc, Đăng xuất) mở ra bị cắt khỏi màn hình. Nút Tài khoản được đẩy về mép phải; kiểm ở 390 px menu nằm trọn trong màn hình ở cả màn Hướng dẫn và Tổ của tôi.

## 16/12/2026 — Danh sách đơn Bán vé: nút "Đã nhận tiền từ lái xe" cho khách dọc đường
- Đơn khách dọc đường lái xe thu tiền mặt hiện "CHƯA THU TIỀN" nhưng nút nhận tiền chỉ có ở màn Điều xe. Thêm nút ngay trong Danh sách đơn (quyền `finance.mark_paid`: Giám đốc, Kế toán, Bán vé), gọi cùng RPC `road_cash_received` (máy chủ kiểm đúng loại đơn, chưa thu, chưa hủy). Không đổi cơ sở dữ liệu.

## 16/12/2026 — Miễn định vị vào ca cho một người trong một ngày (0097)
- Chủ cho NS-127 vào ca hôm nay không cần định vị. Thêm `app_settings.att_skip_today` (dạng `NS-127:2026-12-16`, ngày giờ Việt Nam, qua ngày tự hết); `private.att_skip` đọc thêm cài đặt này. Ghi chú điểm danh: "Chủ cho miễn định vị hôm nay". Người khác vẫn phải định vị. Test 60.

## 16/12/2026 — Màn lái xe: "Làm thay ca" tách thành ô riêng
- Trước đây "Làm thay ca" nằm trong ô "Báo hỏng xe". Nay là ô riêng 🤝 Làm thay ca, đặt ngay dưới "Báo hỏng xe". Chức năng không đổi.

## 16/12/2026 — Làm thay ca ghi được ngay ở bước chọn xe (0098)
- Ô "🤝 Làm thay ca" hiện luôn dưới nút NHẬN XE (ngay sau khi điểm danh). `driver_cover` không còn bắt phải nhận xe trước: chưa có xe thì `car_code` của dòng nhật ký để trống. Tổ trưởng/vận hành vẫn xác nhận. Test 61.

## 16/12/2026 — Quét QR vé khi chuyến đang chạy hiện bù giờ tạm tính (0099)
- `public_trip_status` thêm `live_overtime_min` / `live_overtime_est` cho đơn Đang chạy: phút quá giờ và bù giờ tạm tính do máy chủ tính (cùng công thức `complete_trip`, qua `private.ot_max`). Trang `/ve/<mã>` hiện khung vàng "Đang đi quá giờ N phút, tạm tính X đồng, số cuối chốt khi trả xe". Đúng giờ thì giữ dòng cũ. Test 62.

## 16/12/2026 — Điều xe: xe của lái xe đang tạm nghỉ hiện "☕ Tạm nghỉ" (0101)
- Khung "Đội xe sẵn sàng tại bến" trước đây vẫn ghi "Sẵn sàng" cho xe mà lái xe đang Tạm nghỉ. `dispatch_board` thêm khóa `driver_state` cho từng xe; màn Điều xe hiện nhãn xám "☕ Tạm nghỉ". Test 64.

## 16/12/2026 — Quầy phải vào ca mới bán vé; tivi che SĐT giống các màn khác (0102)
- Báo cáo test vòng 6 (BUG-01, Q8): quầy chưa vào ca / đã ra ca vẫn bán được vé. `sell_order` nay chặn vai Bán vé khi lần điểm danh gần nhất hôm nay không phải "vào" ("Bạn cần điểm danh vào ca trước khi bán vé…"). Cài đặt `counter_need_checkin` = '0' để tắt. Điều hành / giám đốc không bị ràng buộc. Test 65; các test cũ có bán vé tắt cài đặt này.
- Báo cáo test vòng 6 (BUG-07): tivi che `0352***727` còn màn khác `035****4727`, ghép được 8/10 số. `private.tv_mask` dùng chung `private.mask_phone` (3 đầu + **** + 4 cuối, che đúng 3 số giữa). Test 34 chỉnh theo.

## 0103 — Vé công khai có QR chuyển khoản bù giờ (16/12/2026)
- `0103`: `public_trip_status` thêm `pay_amount` và `pay_bank`. Chỉ khi chuyến Hoàn tất, bù giờ > 0, lái xe chưa thu, quầy chưa nhận và không chờ duyệt miễn.
- Trang `/ve/<mã>` hiện số tiền cần trả và mã QR VietQR của công ty (nội dung `BG <mã vé>`). Chuyến đang chạy chỉ hiện số tạm tính, chưa có QR vì số còn tăng.
- pgTAP `66`.

## 16/12/2026 — Nội dung chuyển khoản bù giờ thống nhất "<mã vé> tien bu gio"
- Trang vé công khai, màn lái xe và phiếu bù giờ cùng dùng nội dung `<mã vé> tien bu gio` (trước đây 3 kiểu: `BG <mã>`, `BG <mã>`, `<mã>-BG`). Chỉ đổi giao diện, không có migration.

## Hóa đơn điện tử: sửa địa chỉ đăng nhập Viettel (17/12/2026)
- `sinvoice.ts`: đăng nhập gọi `<gốc máy chủ>/auth/login` (đúng tài liệu Viettel), không còn ghép từ `SINVOICE_BASE_URL`. Các hàm nghiệp vụ vẫn dưới `SINVOICE_BASE_URL`.
- Cài đặt hóa đơn (app_settings, không phải migration): loại 5, mẫu 5/001, ký hiệu C26GPA, thuế 8 phần trăm.

## Vé: thông tin công ty khớp với hóa đơn Viettel (17/12/2026)
- `COMPANY` trong `receipt.ts`: tên đầy đủ (CÔNG TY CỔ PHẦN ĐẦU TƯ THƯƠNG MẠI HOÀNG THÀNH), địa chỉ 19/14 Trần Văn Ký, Phường Phú Xuân, Thành phố Huế, Việt Nam, điện thoại 02343686868 (trước đây tên viết tắt, "Kỳ", 090 581 1101). Chỉ đổi giao diện, không có migration.

## 17/12/2026 — Hóa đơn vé cho khách lẻ, in số hóa đơn lên vé (0104)
- Khách lẻ (không tên công ty, không MST) cũng xuất được hóa đơn: người mua ghi "Khách lẻ".
- Công tắc `einvoice_retail_auto` (mặc định TẮT '0'). Bật '1' thì bán xong CRM tự gọi Viettel; tắt thì không làm gì.
- Vé in dòng "Loại mẫu · Ký hiệu · Số" khi đã có số. Viettel chậm quá 15 giây hoặc lỗi thì vẫn in vé không số; kế toán bấm Kiểm tra lại ở màn Hóa đơn điện tử.
- Đơn chưa thu hoặc 0 đồng: bỏ qua. Đơn đã có hóa đơn không hủy / đổi tiền vé được (cần hóa đơn điều chỉnh).

## 17/12/2026 — Chân vé: thông tin tra cứu hóa đơn Viettel
- Vé có số hóa đơn in thêm: đơn vị cung cấp (Viettel, MST 0107109106), link tra cứu và mã số bí mật.

- Chân vé có số hóa đơn đổi câu thành "Vé đã xuất hóa đơn điện tử...". Vé không có số giữ câu cũ.

## 17/12/2026 — Khách lẻ: mỗi vé một hóa đơn riêng (0105)
- Đoàn khách lẻ nhiều xe: mỗi vé một hóa đơn, một số riêng. Khách công ty vẫn một hóa đơn cho cả đoàn.
- Số trên vé chỉ in phần số (32132), bỏ tiền tố ký hiệu Viettel trả kèm.
- Hóa đơn đã phát hành trước đó (HD-17122026-0005..0007 gộp một hóa đơn 1.200.000) không đổi.

## 17/12/2026 — Điểm danh: thêm điểm thứ 3 cho lái xe (0106)
- Lái xe điểm danh được thêm ở 46 Đinh Công Tráng (Trường Thêm), bán kính chung 150 m, dành cho lái xe quên điểm danh ở bãi. Vai khác không dùng điểm này.

## 16/12/2026 — Quầy vé không hoàn tất chuyến; quầy xin miễn bù giờ sau chuyến (0107)
- Chủ sợ lái xe đang chạy mà quầy bấm trả khách nhầm. Bỏ quyền `dispatch.complete` khỏi vai Bán vé; chỉ lái xe (Đã trả khách, có ảnh), điều hành và giám đốc hoàn tất. Nút "Hoàn tất chuyến & Trả xe" tự ẩn với quầy.
- Quyền mới `dispatch.overtime_request` (Bán vé, Giám đốc). RPC `ot_waive_candidates()` (danh sách bù giờ hôm nay chưa thu) và `overtime_waive_request(code, số tiền miễn, lý do)`: chỉ khi lái xe chưa thu tiền khách, trong ngày, ca chưa chốt, mỗi đơn một lần (ghi `da_duyet`, chống chia nhỏ để vượt mức). ≤ 50.000đ áp luôn; trên mức chờ `overtime_waive_decide`. Khung "Bù giờ chưa thu" ở màn Điều xe.
- Test 63; test 02/08/09 chỉnh theo bảng quyền mới.

## 17/12/2026 — Vé theo mẫu vé Viettel (0108)
- Vé bán in theo bố cục vé Viettel: tên công ty, địa chỉ, MST, SĐT, "Loại mẫu · Ký hiệu · Số", "VÉ DỊCH VỤ XE ĐIỆN", tên gói đúng như trong hệ thống, giá VND/Lượt, "Giá trên đã bao gồm N% thuế GTGT", ngày giờ có giây, tra cứu Viettel ở cuối.
- Giữ thêm thông tin của mình: mã đơn, khách, số khách, xe, hình thức, nhân viên thu, mã QR xem giờ / bù giờ, số khiếu nại.
- Phiếu bù giờ giữ bố cục cũ. `einvoice_for_order` trả thêm thuế suất (0108).

## 17/12/2026 — Duyệt miễn bù giờ: tự hiện đề nghị mới, lý do phải rõ ràng (0109)
- Người duyệt (điều hành, giám đốc) ở màn Điều xe tự tải lại mỗi 20 giây khi đang xem; có đề nghị mới thì báo ngay, không phải bấm tải lại.
- Lý do xin miễn phải từ 8 ký tự, ít nhất 2 từ, không phải chữ cho có ("xác nhận", "ok", "đồng ý"...). Kiểm cả ở form và ở máy chủ. Nút đổi tên "Gửi đề nghị miễn" để khỏi nhầm.

- Bảng tin chuyến: dòng "CHỜ DUYỆT" có nút "Duyệt / từ chối ở khung trên" (nhảy tới khung chờ duyệt) cho người có quyền; tài khoản không có quyền thấy dòng giải thích rõ. Không đổi database.

- Chân vé có số hóa đơn: câu mới "Vé đã xuất hoá đơn điện tử, quý khách cần hoá đơn giá trị gia tăng. Vui lòng truy cập vào link tra cứu và mã số bí mật ở bên dưới."

## 18/12/2026 — Quét vé bằng ảnh thư viện, tô màu để mọi người cùng biết (0110)
- Màn quét QR của lái xe: sau 8 giây chưa nhận được mã (hoặc camera không mở được) hiện nút "📷 Chọn ảnh mã QR từ thư viện". Chỉ nhận ảnh chụp trong 3 phút gần nhất; ảnh cũ bị từ chối.
- Chuyến nhận bằng ảnh thư viện: `orders.pickup_via_gallery`, nhật ký `PICKUP_SCAN_GALLERY`. `driver_start(token, gallery)` (mặc định false, app cũ vẫn chạy).
- Bảng tin chuyến (quầy, điều hành) và bảng giám sát chéo của lái xe tô màu tím viền nét đứt kèm nhãn "📷 Nhận chuyến bằng ảnh thư viện".
- Giới hạn: máy chủ không phân biệt được ảnh thật hay ảnh cũ; cờ do app gửi, dùng để đối soát.

## 18/12/2026 — Công tắc tổng KHÓA hóa đơn điện tử (0111)
- `app_settings.einvoice_locked` mặc định '1' (KHÓA). Khóa thì máy chủ chặn mọi đường tạo / gửi lại hóa đơn: khách lẻ, khách công ty, quầy bán vé, kế toán bấm Xuất, Kiểm tra lại.
- Bán vé và in vé bình thường (vé không có số hóa đơn). Quầy tích ô hóa đơn công ty thì báo "đang bị khóa, chưa gửi Viettel".
- Không có màn hình nào đổi công tắc; chỉ mở khóa bằng lệnh có xác nhận của chủ. Màn Hóa đơn điện tử hiện thanh đỏ khi đang khóa.

## 18/12/2026 — Vé in gọn giống vé Viettel
- Vé (chế độ "vé") bỏ dòng đọc số tiền bằng chữ, bảng thông tin (mã đơn, khách, SĐT, xe, thành tiền, hình thức), nhân viên thu, số khiếu nại. Giữ: câu hướng dẫn tra cứu hoá đơn, mã QR xem giờ đón/trả, câu cảm ơn, khối Viettel ở cuối. Phiếu bù giờ giữ bố cục cũ.
- SĐT công ty in trên vé đổi thành 0905811101.

## 18/12/2026 — Vé in thử nghiệm
- Chủ yêu cầu: vé (chế độ "vé") chỉ còn dòng chữ to "ĐÂY LÀ MẪU ĐANG THỬ NGHIỆM, CHỈ LƯU HÀNH NỘI BỘ VÀ KHÔNG CÓ GIÁ TRỊ", số phút của gói và mã QR. Công tắc `TICKET_TEST_MODE` trong `src/features/sales/domain/receipt.ts` (đổi `false` để trả vé về bình thường).

## 18/12/2026 — Đơn "Đang chạy" hiện gói và số phút đã chạy
- Màn Bán vé, danh sách đơn: đơn đang chạy có khung "Đang chạy gói …, đã chạy N phút / M phút, còn K phút" (xanh); quá giờ thì đỏ "quá X phút". Tự cập nhật mỗi 30 giây. Chỉ để xem, bù giờ vẫn do máy chủ tính.

## 18/12/2026 — Điểm danh: báo lỗi định vị rõ nguyên nhân
- Lấy vị trí thử GPS chính xác 10 giây, chậm thì tự thử lại bằng định vị thường (20 giây). Bị chặn / ở trong Zalo-Facebook / hết giờ / không có tín hiệu: mỗi trường hợp một câu báo riêng kèm cách xử lý. Máy chủ vẫn kiểm khoảng cách như cũ.

## 19/12/2026 — Qua ngày là dọn hàng chờ (migration 0112)
- Đơn "Chờ điều xe" của ngày TRƯỚC không còn hiện ở: hàng chờ Điều xe, hàng lượt lái xe, tivi, số đơn chờ, ô "Đang xử lý" của Bán vé, khung chờ ở Bán nhanh. Đơn không bị hủy, không đụng tiền, vẫn tìm được ở "Tất cả" hoặc lọc theo ngày. Đơn đang chạy và đơn chưa thu tiền vẫn hiện như cũ. "Hôm nay" tính theo giờ Việt Nam.

## 19/12/2026 — Bán nhanh nhập SỐ XE thay cho số khách
- Ô "① SỐ KHÁCH" đổi thành "① SỐ XE" (1–14 xe, nút nhanh 1/2/3/4). Số khách của đơn = số xe × 7; máy chủ vẫn tính số xe và tiền như cũ (AGENTS 16). Không đổi database.

## 19/12/2026 — Quét QR bằng ảnh đọc được nhiều hơn
- Ảnh chụp/ảnh thư viện: đọc bằng bộ đọc có sẵn của điện thoại (nếu có), rồi ảnh nguyên ở 3 cỡ, rồi cắt 9 vùng chồng nhau để mã QR nhỏ ở góc được phóng to. Tối đa 10 giây rồi báo chụp lại. Thử với ảnh mô phỏng 12 triệu điểm ảnh, mã QR chỉ 6–7% bề ngang, nghiêng, mờ: cũ đọc 2/5, mới 4/5. Camera quét trực tiếp giữ nguyên.

## 19/12/2026 — Trả vé về bản thật
- Tắt chế độ vé thử nghiệm (`TICKET_TEST_MODE = false`): vé in lại đủ tên công ty, MST, SĐT, tên gói, giá, ngày giờ, lời cảm ơn và mã QR. Không đụng hóa đơn điện tử (vẫn khóa).

## 19/12/2026 — Vé: mã QR căn giữa
- Mã QR xem giờ đón/trả và dòng "Quét mã xem giờ đón, giờ trả và tiền bù giờ" nằm cuối vé (chỉ hiện khi vé có mã QR); mã QR căn giữa cho thẳng với dòng chữ.

## 19/12/2026 — Vé: thêm "(nếu có)" sau dòng quét mã
- Cuối vé: "Quét mã xem giờ đón, giờ trả và tiền bù giờ (nếu có)".

## 19/12/2026 — Vé: xuống dòng tên công ty và địa chỉ
- Tên công ty: dòng 1 "CÔNG TY CỔ PHẦN ĐẦU TƯ", dòng 2 "THƯƠNG MẠI HOÀNG THÀNH". Địa chỉ: dòng 2 bắt đầu từ "Thành phố Huế, Việt Nam". (Thầy Toán góp ý.)

## 19/12/2026 — Hóa đơn: bỏ mã đơn khỏi tên hàng hóa
- Tên hàng trên hóa đơn Viettel: "Vé xe điện <tên gói>" (trước có thêm "– mã HD-…"); dòng bù giờ: "Phí bù giờ". Chỉ áp dụng hóa đơn phát hành từ giờ, hóa đơn đã phát hành giữ nguyên.

## 19/12/2026 — Hóa đơn: tên hàng giống kế toán xuất tay
- Tên hàng trên hóa đơn Viettel chỉ còn tên gói (vd "Tham quan Đại Nội 60 phút"), không còn chữ "Vé xe điện" và mã đơn, giống các hóa đơn 32243–32262 do kế toán xuất tay.

## 19/12/2026 — Hóa đơn: cách thanh toán luôn ghi TM/CK
- Hóa đơn Viettel luôn ghi "TM/CK" (mã 3), giống hóa đơn kế toán xuất tay, dù khách trả tiền mặt hay chuyển khoản.

## 19/12/2026 — Địa chỉ "Trần Văn Kỷ"
- Theo chủ: địa chỉ người bán ghi "Trần Văn Kỷ" cho khớp hồ sơ Viettel. Hóa đơn: sửa cài đặt `einvoice_seller_address` trên database thật. Vé in: sửa trong code.

## 19/12/2026 — Đổi mọi chỗ "Trần Văn Kỳ" thành "Trần Văn Kỷ" (0113)
- Chủ chốt: "Kỷ" là tên đúng. Đổi tên bãi điểm danh (hàm `private.att_nearest`, migration 0113), nhãn bản đồ xe, hướng dẫn, nút điểm danh, địa chỉ ở i18n. Ghi chú điểm danh cũ trong database giữ nguyên chữ "Kỳ". Tài liệu `docs/legacy` giữ nguyên vì là bản lưu.

## 19/12/2026 — Hóa đơn: dòng bù giờ giống kế toán (0114)
- Dòng bù giờ trên hóa đơn Viettel: "Phí phụ trội thời gian sử dụng xe điện (N phút)" (trước là "Phí bù giờ"). Migration 0114 thêm số phút bù giờ vào dữ liệu hóa đơn; mọi kiểm tra khác giữ nguyên như 0111 (khóa tổng vẫn còn).

## 19/12/2026 — Đối soát: quầy vé không thấy ô "Chi phí vận hành & hoa hồng CTV"
- Ô này chỉ hiện với người có quyền đối soát toàn bộ (`finance.reconcile`: Giám đốc, Kế toán…). Quầy vé (chỉ có `finance.reconcile_own`) không thấy ô, màn còn 3 ô: Tổng thu, Chờ đối soát, Lợi nhuận gộp. Đây mới là ẩn trên màn hình; dữ liệu vẫn nằm trong gói trang gửi về máy.

## 20/12/2026 — Tổ trưởng không thấy chữ "Trễ N phút"
- Màn Ca của tổ (/to-cua-toi) không hiện "Trễ N phút" ở cột Giờ vào. Màn Ca làm việc của quầy/Giám đốc vẫn hiện.

## 20/12/2026 — Bật lại vé in thử nghiệm
- `TICKET_TEST_MODE = true`: vé in chỉ còn khung cảnh báo "mẫu đang thử nghiệm, chỉ lưu hành nội bộ, không có giá trị", số phút của gói và mã QR (theo yêu cầu chủ). Tắt lại bằng cách đặt `false`.

## 20/12/2026 — Chữ trên vé thử nghiệm
- Khung cảnh báo: "Đây là mẫu thử nghiệm, không có giá trị về vé cũng như hóa đơn". Dưới mã QR thêm dòng "Lái xe quét khi khách vừa lên xe".

## 20/12/2026 — Ô email nhận hóa đơn ở màn bán vé (0115)
- Màn bán vé, phần hóa đơn công ty: thêm ô "Email nhận hóa đơn" (không bắt buộc). Email chỉ chuyển qua Viettel, không lưu vào đơn.
- Migration 0115: `einvoice_prepare_sale(p_order_code, p_email default null)`; app cũ gọi 1 tham số vẫn chạy. Kiểm định dạng email ở cả app và database.

## 20/12/2026 — Trả vé về kiểu thật
- `TICKET_TEST_MODE = false`: vé in lại đầy đủ thông tin như vé thật (theo yêu cầu chủ). Vé thử nghiệm vẫn còn trong code, bật lại bằng `true`.

## 21/12/2026 — Thiết kế lại vé thử nghiệm
- Vé thử (khi bật `TICKET_TEST_MODE`): khung "MẪU THỬ NGHIỆM, không có giá trị về vé cũng như hóa đơn", số phút to, mã QR, khung đen "LÁI XE PHẢI QUÉT VÉ khi khách đã lên xe và xe chuẩn bị di chuyển". Hiện cờ vẫn TẮT (đang bán vé thật).

## 21/12/2026 — Bật vé thử nghiệm kiểu mới
- `TICKET_TEST_MODE = true` theo yêu cầu chủ: vé in ra là vé thử nghiệm (không có giá trị). Tắt lại bằng `false`.

## 21/12/2026 — Trang khách quét QR hiện số xe và tên lái xe (0116)
- Trang /ve/<mã> thêm 2 dòng "Số xe" và "Lái xe" khi xe đã nhận chuyến (Đang chạy / Hoàn tất). Chưa nhận chuyến thì không hiện. Không hiện SĐT lái xe.
- Migration 0116 cập nhật `public_trip_status` (chỉ thêm khóa `vehicle_codes`, `driver_names`).
- Cùng 0116: trang khách quét QR khi chuyến đang chạy hiện "Đã chạy N phút (gói M phút)" (giờ máy chủ, khóa `elapsed_min`).

## 21/12/2026 — Vé thử: bỏ dòng "XE ĐIỆN HOÀNG THÀNH · HUẾ" ở đầu vé (chủ yêu cầu).

## 21/12/2026 — Trang khách quét QR hiện SĐT lái xe (0117)
- Thêm dòng "SĐT lái xe" (số của nhân viên, không phải khách) khi xe đã nhận chuyến. Migration 0117 chỉ thêm khóa `driver_phones` vào `public_trip_status`. Chủ chốt 21/12/2026.

## 21/12/2026 — Trang khách quét QR: tạm gác bù giờ
- Chuyến quá giờ chỉ ghi "Chuyến đi quá giờ." (đang chạy: "Chuyến đang đi quá giờ."). Bỏ số phút quá, số tiền, câu "phiếu in từ hệ thống" và mã QR chuyển khoản bù giờ. Chủ chốt 21/12/2026 (tạm gác bù giờ). Dữ liệu bù giờ vẫn tính ở máy chủ, chỉ không hiện ra trang khách.

## 21/12/2026 — Chuyển về vé thật
- `TICKET_TEST_MODE = false` theo yêu cầu chủ: vé in lại đầy đủ thông tin như vé thật. Vé thử (kiểu mới) vẫn còn trong code, bật lại bằng `true`.

## 21/12/2026 — Vé: "Loại mẫu" luôn ghi số đầu ("5"), theo hóa đơn chị Tiên xuất tay
- Thêm `templateNo()`: "5/001" → "5". Dùng ở mọi chỗ in loại mẫu trên vé và nội dung Zalo. Chủ chốt 21/12/2026: lấy mẫu chị Tiên làm chuẩn (file Viettel: Ký hiệu mẫu hóa đơn = 5).

## 21/12/2026 — Màn Bán nhanh: hiện tên lái xe theo ngày
- "Xe đang chạy": cạnh số xe hiện tên lái xe đang chạy vé (người giữ đơn; không có thì người nhận xe đó trong ngày). "Đang chờ xe": "Đã giao <tên>" thay cho mã NS. Chủ yêu cầu 21/12/2026. Không đổi database.

## 21/12/2026 — Bán nhiều vé: cửa sổ in không bị trình duyệt chặn
- Lỗi: bán 5 vé một lúc, máy chủ xuất 5 hóa đơn nối tiếp mất vài giây, trình duyệt chặn cửa sổ in (hết "vừa bấm") nên vé lưu mà giấy không ra.
- Sửa: mở sẵn cửa sổ in ngay lúc bấm BÁN, lưu xong mới nạp trang vé vào; lưu lỗi thì đóng cửa sổ. (quick-sell.tsx)

## 21/12/2026 — Màn lái xe: khối bù giờ chỉ báo "trễ giờ" và số phút
- Chủ chốt: quầy vé thu bù giờ. Lái xe chỉ thấy "Khách đã trễ giờ — Trễ N phút", KHÔNG thấy số tiền, không còn nút thu tiền. Thông báo khi trả khách cũng bỏ số tiền.

## 21/12/2026 — Trang khách quét QR: hiện số phút đi quá giờ (không hiện tiền)
- Đang chạy quá giờ: "Chuyến đang đi quá giờ N phút." Đã xong quá giờ: "Chuyến đi quá giờ N phút." Vẫn không hiện tiền, không có QR trả tiền (đang gác bù giờ). Số phút do máy chủ tính, không đổi database.

## 21/12/2026 — Xác nhận ĐÃ IN vé + danh sách "Chưa in" (migration 0118)
- Trình duyệt không biết giấy đã ra thật chưa, nên quầy bấm "Đã in rồi". Sau khi bán hiện hộp "Đã in vé chưa?" (Đã in rồi / In lại / Để sau). Vé chưa xác nhận nằm trong khối đỏ "CÓ N VÉ CHƯA IN" ở trang Bán nhanh (In lại, Đã in rồi, Đã in hết).
- DB: orders thêm print_pending (mặc định true cho đơn mới, đơn cũ false), printed_at, printed_by; RPC ticket_mark_printed(text[]), tickets_unprinted(); trigger log_orders tự ghi nhật ký. Test pgTAP 71.
- Hóa đơn vẫn xuất lúc bán, không đợi in. Phím Enter (BÁN) bị chặn khi hộp "Đã in vé chưa?" đang mở.
- Vé giấy: câu dưới QR đổi thành "Quét mã xem giờ đón, giờ trả và số phút đi quá giờ (nếu có)".

## 21/12/2026 — Ra ca ở đâu cũng được, ngoài phạm vi thì ghi chú (migration 0119)
- Ra ca ngoài phạm vi bãi vẫn cho; ghi chú "Ra ca ngoài phạm vi: cách <bãi> N m" (cột note + distance_m). Không lấy được vị trí (tắt GPS) vẫn ra ca, ghi "Ra ca không lấy được vị trí". VÀO CA vẫn phải trong phạm vi.
- Test pgTAP 72; test 20 và 54 bỏ dòng khẳng định "ra ca ở xa bị từ chối".
- (21/12) Lời nhắc ngoại lệ: ra ca ngoài phạm vi hiện thông báo "Đây chỉ là NGOẠI LỆ cho một vài lần…" và dòng nhắc cố định dưới nút Ra ca.
- (21/12, cập nhật 0119) Ra ca ngoài phạm vi / không lấy được vị trí PHẢI nhập lý do (≥ 3 chữ): hộp điểm danh hiện ô "Lý do" rồi mới ra ca. Ghi chú: "Ra ca ngoài phạm vi: cách <bãi> N m. Lý do: ...". Máy chủ cũng từ chối nếu thiếu lý do. attendance_checkin thêm tham số p_reason.

## 22/12/2026 — In vé KHÔNG có mã QR để bán lại vé trùng hóa đơn
- Chủ chốt: 27 vé đã có hóa đơn (trùng với vé máy pod) sẽ in lại và bán cho khách mới, thu tiền, không xuất hóa đơn nữa. QR trên vé cũ dẫn tới chuyến cũ nên in bản KHÔNG có QR.
- Trang /in/ve/<mã> nhận tham số `?noqr=1` (bỏ QR + câu dưới QR). Nút "In không QR" ở khối "Chưa in" (Bán nhanh) và ở danh sách đơn Bán vé. Vé bán bình thường vẫn có QR; không đổi database.

## 25/12/2026 — Lái xe bấm "ĐÃ VỀ BÃI THÁI HÒA" (migration 0120)
- Chủ chốt: xe trả khách xong cứ hiện "Đang về bãi" hoài, không biết xe đã tới bãi chưa. Màn Lái xe có thêm nút vàng "🅿️ ĐÃ VỀ BÃI THÁI HÒA" khi xe của mình đang mang nhãn "Đang về bãi".
- RPC `driver_arrived()` (quyền `queue.self`): đổi vị trí xe của chính người bấm thành "Bãi xe" (chỉ khi xe Sẵn sàng và đang "Đang về bãi"). Đang chạy khách thì từ chối. Màn Điều xe / tivi tự hết nhãn "Đang về bãi" cho xe đó. Test pgTAP 73.
- Cùng ngày (dữ liệu, không phải migration): mở khoá cổng hóa đơn và bật tự xuất theo yêu cầu chủ; sửa biển số 30 xe "75H-01xxx" → "75HC-000xx", điền 21 xe trống theo số xe.

## 25/12/2026 — Bảng "Bù giờ — đối chiếu 2 quầy" hiện tên lái xe (migration 0121)
- Chủ chốt: bảng chỉ có số xe, thiếu tên lái xe. Cột "Gói · xe" thêm dòng "🧑‍✈️ <tên lái xe>" (nhiều xe thì nhiều tên). RPC `overtime_report` trả thêm `drivers`. Test 08 thêm một dòng kiểm tên lái xe.

## 25/12/2026 — Gói đón/trả tại bến xe Nguyễn Hoàng không tính bù giờ (migration 0122)
- Chủ chốt: vé "Đón, trả tại bến xe Nguyễn Hoàng + Tham quan Đại Nội 60/90 phút" (T04, T05) không tính bù giờ.
- Thêm cột `routes.no_overtime` (T04, T05 = true). `complete_trip`, `trip_preview`, `orders_guard` và `public_trip_status` bỏ qua gói có cờ này: phút quá = 0, tiền bù giờ = 0, khách quét QR không thấy phút trễ. Đếm ngược giờ vẫn giữ. Chỉ áp cho chuyến tính từ nay; đơn đã hoàn tất không đổi. Test 08 thêm 5 dòng.

## 25/12/2026 — Gói bến xe không hiện "Quá giờ" / "Sắp về bãi" (migration 0123)
- Chủ chốt: chuyến đón/trả tại bến xe Nguyễn Hoàng (T04, T05) đừng báo trễ giờ. Các hàm hiển thị (`dispatch_board`, `driver_board`, `driver_home`, `fleet_list`, `trip_feed`, `dashboard_day`) coi gói có cờ `no_overtime` như gói không có thời lượng: không đếm ngược, không nhãn "Quá giờ N phút" / "Sắp về bãi", không tính vào số chuyến quá giờ ở tổng quan. Test 08 thêm một dòng.

## 25/12/2026 — In SĐT khách lên vé
- Chủ chốt: quầy xin SĐT khách lúc bán thì in luôn lên vé. Vé có thêm dòng "SĐT khách: …" ngay dưới giờ in (chỉ khi đơn có SĐT). Số đầy đủ lấy qua `order_receipt_phones()` như phiếu thu (ngoại lệ chủ chốt 09/12/2026: kiểm quyền `ticket.view`, ghi `PHONE_VIEW`, quá 200 vé/giờ/người thì trả số che). Không đổi database; các màn hình khác vẫn che SĐT.
- (25/12) Vé thêm một dòng "Khách hàng: Khách hàng cá nhân" cho vé KHÔNG yêu cầu hóa đơn công ty (chỉ in trên vé, không đổi dữ liệu). Vé xuất hóa đơn công ty vẫn có khung "Xuất HĐĐT cho: <công ty>".

## 25/12/2026 — Giá bù giờ theo bảng mức (migration 0124)
- Chủ chốt: đưa GIÁ bù giờ mới lên trước. Trễ tới 5' không thu; 6–9' 30k; 10–14' 60k; 15–19' 90k; 20–24' 120k; 25–29' 150k; từ 30' trở lên 250k (đúng bảng chủ gửi, chưa có mức cao hơn cho trễ trên 60'). Nhân số xe. Bảng `overtime_rates` chỉ đọc; đổi giá bằng migration.
- Chỉ áp cho chuyến hoàn tất từ lúc cập nhật; đơn cũ giữ số tiền cũ, báo cáo cũ không tính lại (`private.ot_full`).
- Bỏ ô "Ngưỡng miễn bù giờ" ở Cài đặt (ngưỡng 5' nằm trong bảng). Quyền miễn, cách thu, chốt ca, hóa đơn CHƯA đổi. Test pgTAP 74.

## 25/12/2026 — Quầy không được miễn bù giờ (migration 0125)
- Chủ chốt: "quầy không có quyền được miễn nữa". Bỏ `dispatch.overtime_request`, `dispatch.overtime_waive` khỏi vai trò ban_ve, hạn mức quầy tự miễn = 0. Chỉ điều hành / giám đốc (hoặc người được cấp quyền riêng) miễn, giảm, có lý do, trước khi thu tiền khách.
- Khung "Bù giờ chưa thu — miễn / giảm" ở Điều xe chỉ hiện với người có quyền. Test 02, 09, 31, 63 theo luật mới.

## 25/12/2026 — Ô "BÙ GIỜ" trong phần chọn gói (migration 0126)
- Chủ chốt: thêm phần bù giờ ở chỗ chọn gói để quầy dễ thấy. Dưới 8 gói vé (Bán nhanh, Bán vé) có ô "⏱️ BÙ GIỜ": có xe trả khách trễ giờ thì ô chuyển đỏ, ghi số xe và tổng tiền; bấm vào thấy từng xe, bảng giá và khoản đã thu.
- Quầy chọn tiền mặt / chuyển khoản → "ĐÃ THU TIỀN & IN VÉ BÙ GIỜ" → `ot_receive` ghi thu + quầy thu (`orders.ot_counter`) → hóa đơn RIÊNG (`einvoices.kind = 'bu_gio'`, cùng khóa tổng và công tắc với hóa đơn vé) → in vé bù giờ. Khoản đã thu mà chưa có số hóa đơn hiện "CHƯA CÓ HÓA ĐƠN" + nút gửi lại (`ot_collected_today`).
- Chốt ca: tiền bù giờ quầy thu cộng vào tiền mặt / chuyển khoản của quầy đó. Test pgTAP 75.

## 25/12/2026 — Ô "BÙ GIỜ" chỉ hiện chuyến hôm nay (migration 0127)
- Lỗi của 0126: mục "Đã thu hôm nay" lấy theo giờ bấm "đã nhận" nên hiện cả khoản của chuyến ngày cũ vừa được ghi nhận (11 khoản của 17–22/12), kèm nút "Xuất hóa đơn" mà máy chủ không cho dùng (quá 12 giờ).
- `ot_collected_today` trả thêm `today_trip`, `can_invoice`. Màn hình: "Đã thu hôm nay" và cảnh báo thiếu hóa đơn chỉ tính chuyến hôm nay; khoản ngày cũ gộp một dòng chữ nhỏ "kế toán xử lý". Mỗi khoản có thêm mã vé. Không đổi tiền, không đổi chốt ca. Test pgTAP 75.

## 25/12/2026 — Bù giờ hiện từng ô như ô vé
- Chủ chốt: "làm như vé bán luôn nhưng nằm dưới hoặc trong ngoặc để đỡ nhầm". Khung riêng viền nét đứt dưới 8 gói, 6 ô "(Bù giờ) Trễ … phút" + giá theo `overtime_rates`.
- Có xe trễ thì ô đúng mức viền đỏ, ghi số xe; bấm ô là mở thẳng phần thu tiền của xe đó (nhiều xe cùng mức thì chọn xe). Không bán bù giờ rời: phải gắn với chuyến đã trả khách để không thu / xuất hóa đơn hai lần. Tiền vẫn do máy chủ tính. Ô bù giờ không có phím tắt.

## 25/12/2026 — Mã QR trên vé to hơn, màn quét của lái xe đọc nhanh hơn
- Chủ chốt: "kiểm tra lại cái vé qr để lái xe dễ quét hơn". Từ 17/12 có 9/71 lượt quét phải chọn ảnh thư viện, 4 chuyến không quét.
- Vé: mỗi ô của mã đúng 1mm (8 chấm máy in nhiệt 203dpi), lề trắng 4 ô → cả khung mã 45mm (trước 25mm, mỗi ô 0,6mm nên dễ lem). Nội dung mã không đổi, vé đã in vẫn quét được.
- Màn quét: camera 1920×1080; dùng bộ đọc có sẵn của máy (Android), không có thì xoay vòng 3 cách (giữa khung nguyên nét, giữa khung thu nhỏ khi trời tối, cả khung); lấy nét liên tục; nút 🔦 Bật đèn khi máy có đèn; câu nhắc cách cầm máy.

## 25/12/2026 — Chữ tiêu đề trên vé
- Dòng "VÉ DỊCH VỤ XE ĐIỆN" bị lệch kiểu ở các chữ Ị, Ụ, Ệ (Arial Black không có các chữ này). Đổi sang chữ đậm thường, cỡ 22, giống vé bù giờ.

## 25/12/2026 — Chữ trên vé sát mép trên hơn
- Chủ chốt: đầu vé còn hở một đoạn. Lề trên của trang in 3mm → 0, bỏ đệm trên 1mm; vé thứ hai trở đi của đoàn cũng vậy. Đoạn còn lại là khoảng cách đầu in tới dao cắt của máy POS, phần mềm không bỏ được.

## 25/12/2026 — Khách quét vé thấy phí quá giờ (migration 0128)
- Chủ chốt: trang khách quét QR hiện thêm "Phí quá giờ theo bảng giá (10–14 phút): 60.000đ" và "Trả tại quầy vé, nhớ nhận vé bù giờ" (thay quyết định 21/12 chỉ hiện số phút). Đã thu / được miễn thì ghi rõ. Trễ tới 5 phút: khung xanh "Trong mức cho phép, không thu thêm" (xe còn chạy thì "chưa tính thêm phí"). Màn lái xe vẫn chỉ hiện số phút.
- `public_trip_status` trả thêm `level_from`, `level_to`, `overtime_paid`; tiền vẫn do máy chủ tính. Chuyến tính giá cũ thì không ghi mức. Test pgTAP 62.
- Sửa cùng ngày: chuyến được miễn ngay lúc trả khách (thu 0đ dù bảng giá có phí) hiện "Phí quá giờ đã được miễn", không ghi "trong mức cho phép".
- Vé giấy: câu dưới mã QR đổi thành "Quét mã xem giờ đón, giờ trả và phí quá giờ (nếu có)" (chủ duyệt 25/12/2026).
- Chủ bảo đưa trang khách quét vé và câu dưới mã QR về bản cũ (chỉ hiện số phút quá giờ, không hiện tiền). Bản mới để dành ở nhánh `ban-moi-khach-thay-phi`, chờ chủ bảo mới đưa lên lại. Migration 0128 giữ nguyên (chỉ thêm trường, bản cũ chạy bình thường).

## 26/12/2026 — Vé bù giờ in giống phiếu máy POS / Viettel

- Đối chiếu phiếu POS số 32611 (24/12/2026) với báo cáo Viettel và vé bù giờ của CRM. Phần gửi hóa đơn đã khớp (tên hàng, ĐVT Lượt, chưa thuế, thuế 8%, TM/CK, người mua); thử lại 25 tờ bù giờ kế toán xuất trong tháng 12: khớp 25/25.
- Tờ in: tiêu đề "VÉ DỊCH VỤ XE ĐIỆN" (trước: "VÉ BÙ GIỜ"), "VNĐ/Lượt", thứ tự dòng tới hết mã bí mật giống phiếu POS. Số phút trễ, vé gốc, xe, cách trả, khách hàng, người thu chuyển xuống dưới, vẫn giữ dòng "không dùng để lên xe". Vé thường không đổi.

## Ô email trong khung BÙ GIỜ (26/12/2026)
- `0129_email_hoa_don_bu_gio.sql`: `einvoice_prepare_overtime(p_order_code, p_email default null)`, app cũ gọi 1 tham số vẫn chạy. Email chỉ nằm ở dòng hóa đơn, không lưu vào đơn. Khách lẻ có email thì email đi kèm hóa đơn (trước đây bị bỏ). Gửi lại khi Viettel lỗi thì giữ email đã nhập. Không đụng công tắc / khóa tổng hóa đơn.
- Khung thu bù giờ: ô "Email nhận hóa đơn", không bắt buộc. Email sai thì báo ngay trong khung, chưa ghi thu tiền. Mọi lỗi lúc thu cũng hiện trong khung (trước đây thông báo bị khung che mờ).
- Luật kiểm email gom về `src/shared/lib/invoice-email.ts`, dùng chung cho bán vé, bù giờ và màn kế toán.
- Chạy migration TRƯỚC khi đưa app lên.
- Chưa thử với Viettel: hóa đơn khách lẻ vẫn gửi `buyerNotGetInvoice = 1`, chưa rõ Viettel có tự gửi mail trong trường hợp này. Khách công ty đã xác nhận nhận được mail (21/12/2026).

## Khung BÙ GIỜ thu gọn (26/12/2026)
- Bình thường còn 1 dòng "BÙ GIỜ · Chưa có xe nào cần thu", bấm Mở mới hiện 6 mức và nút "Xem tất cả / In lại". Có xe cần thu thì tự mở và chuyển đỏ, thu xong tự gọn lại. Quầy tự bấm Mở / Thu gọn được. Không đổi cách thu, không đổi database.

## Đồng hồ chuyến chạy đúng số phút của gói (26/12/2026)
- Lái xe báo: gói 60 phút vừa quét vé đã hiện "Còn 59 phút". Nguyên nhân: màn hình làm tròn lên số phút đã chạy. Chỉ sai phần hiển thị, máy chủ vẫn tính đủ 60 phút.
- `src/shared/lib/trip-clock.ts` dùng chung cho màn lái xe, giám sát lái xe, bản đồ xe, Bán nhanh, Bán vé, Điều xe (trước đây mỗi màn một cách). Trong gói: hết trọn phút mới trừ. Quá gói: làm tròn lên đúng như máy chủ tính bù giờ, để số phút khớp số tiền. Không đổi tiền, không đổi database.
- Màn lái xe và màn giám sát lái xe: đồng hồ hiện cả giây ("Còn 59:45", "Quá 5:05"), nhảy từng giây. Quá giờ thì ghi thêm "Tính trễ N phút" (lẻ giây tính tròn phút như máy chủ) để lái xe tra đúng bảng giá. Các màn của quầy vẫn hiện phút.

## Nút "Bán vé" ở bảng Khách CTV (26/12/2026)
- Màn Khách CTV của quầy: khách chưa tới quầy có thêm nút "🎫 Bán vé" ngay dưới nút "Đưa vào hàng chờ". Bấm là mở Bán nhanh (`/ban-nhanh?ctv=<mã giữ chỗ>`), điền sẵn gói, số xe, tên khách, nguồn CTV. Địa chỉ trang chỉ có mã giữ chỗ, không có SĐT; lúc bán máy chủ tự lấy SĐT + CTV từ giữ chỗ (đường bán có sẵn, không đổi database).
- Chỉ người có quyền bán vé mới thấy nút. Khách vừa được quầy khác bán hoặc đã vào hàng chờ thì Bán nhanh báo đỏ, để không bán nhầm thành khách lẻ.
- Sửa kèm: bán xong khách ở Hàng chờ rồi bán tiếp vé khác ngay trên màn đó thì bị báo "Khách này vừa được bán hoặc đã rời hàng chờ". Nay bán xong là bỏ mã dòng chờ cũ.

## Kho ảnh trả khách có tên lái xe và 3 mốc giờ (26/12/2026)
- Mỗi ô ảnh ở màn Bán vé hiện thêm tên lái xe dưới dòng số xe, chữ đậm trên nền vàng. Dòng số xe ghi tên gói thay cho số khách. Các ô chia nhau bằng đường kẻ ngang dọc.
- Mỗi ô ghi thêm "Đúng giờ" (xanh) / "Trễ N phút" (đỏ), lấy số phút trễ máy chủ đã chốt (`orders.overtime_min`) nên khớp tiền bù giờ. Gói ra bến xe và gói không có số phút ghi "Không tính giờ".
- Khung vàng "Thiếu ảnh vé" (lái xe quét QR, không còn chụp vé nên luôn trống) đổi thành 3 mốc: Xuất vé (`created_at`), Quét vé (`started_at`), Trả khách (`dropoff_at`). Bỏ dòng "Trả …" bên dưới vì trùng. Giờ Quét vé (nền xanh) và Trả khách (nền tím) in chữ to cho nổi. Đơn nào có ảnh vé thì vẫn có dòng "Xem ảnh vé".
- Đọc `orders` + tên nhân viên theo quyền người xem (RLS), không đổi database.

## Gửi ẢNH vé qua Zalo (26/12/2026)
- Trang in vé (vé xe và vé bù giờ): nút "Copy gửi Zalo" (chép chữ) đổi thành "📤 Gửi ảnh vé qua Zalo". Máy tính: copy ảnh tờ vé, qua Zalo nhấn Ctrl + V. Điện thoại: mở bảng chia sẻ của máy, chọn Zalo. Máy không cho copy ảnh thì chép chữ như trước.
- Ảnh chụp ngay trong trình duyệt (`src/shared/lib/element-to-png.ts`), không gửi lên máy chủ hay dịch vụ ngoài, không thêm thư viện. Đoàn nhiều xe: mỗi vé một nút, mỗi vé một ảnh.
- Bản in giấy không đổi.

## Quầy xin hủy bù giờ, trang "Yêu cầu nhân viên" (26/12/2026, migration 0130)
- Chủ chốt: có trường hợp bất khả kháng nên khung thu bù giờ thêm nút "🙏 Bất khả kháng: nhắn anh Thạnh xin hủy", bắt buộc ghi lý do. Quyết định 25/12 (0125) vẫn giữ: quầy KHÔNG tự miễn, chỉ được XIN; gửi rồi tiền vẫn nguyên cho tới khi có người đồng ý.
- Quầy có lại quyền `dispatch.overtime_request` (quyền xin). `overtime_cancel_request(mã, lý do)` xin hủy toàn bộ, số tiền máy chủ tự lấy. Đang chờ thì chưa thu, chưa chốt ca được. Khách chịu trả: `overtime_cancel_withdraw` rút yêu cầu rồi thu, có nhật ký `WAIVE_WITHDRAW`.
- Trang mới `/yeu-cau-nhan-vien` cho người có quyền `dispatch.overtime_waive` (anh Thạnh, điều hành, giám đốc): yêu cầu đang chờ, 7 ngày đã trả lời. Có yêu cầu thì đầu mọi trang hiện nút đỏ "🙋 1 yêu cầu", hỏi lại mỗi 20 giây và khi mở lại app.
- Quầy thấy câu trả lời ngay trong khung BÙ GIỜ (`waive_history`, quầy chỉ xem của hôm nay). Bị từ chối thì thu đủ, không xin lại.
- Chạy migration TRƯỚC khi đưa app lên. CRM không tự nhắn Zalo / điện thoại được.

## Màn lái xe chỉ báo trễ của chuyến hôm nay (26/12/2026, migration 0131)
- Chủ báo: chuyến trễ hôm qua (HD-25122026-0009) hôm nay vẫn hiện "KHÁCH ĐÃ TRỄ GIỜ". Nguyên nhân: khung hiện tới khi có người bấm "đã thu", không lọc theo ngày. `driver_ot_due` nay chỉ trả chuyến trả khách trong ngày (giờ Việt Nam).
- Khoản cũ chưa thu vẫn nằm ở Đối soát, không đổi tiền. App không đổi, chỉ đổi hàm trong database.

## Trang "Yêu cầu anh Thạnh duyệt" của quầy (26/12/2026, migration 0132)
- Menu quầy có trang con `/xin-duyet`, 3 cột: Chưa gửi (xe trễ hôm nay, chưa thu), Đã gửi chờ duyệt (ai gửi, lúc nào, lý do), Đã trả lời (7 ngày). Gửi và rút yêu cầu được ngay tại đây; thu tiền vẫn ở Bán nhanh. Tự tải lại mỗi 15 giây.
- Người có quyền duyệt (giám đốc có cả hai quyền) chỉ thấy "Yêu cầu nhân viên".
- `waive_history` thêm giờ gửi, quầy xem tối đa 7 ngày, yêu cầu còn chờ thì luôn hiện (còn chờ là chưa chốt ca được). `ot_waive_candidates` thêm số xe. Không đổi quyền, không đổi tiền. Chạy migration TRƯỚC khi đưa app lên.
- Sửa chữ cùng ngày (chủ yêu cầu): màn của quầy ghi chức danh thay tên riêng: "Yêu cầu điều hành duyệt", "gửi điều hành duyệt hủy", "Chờ điều hành duyệt". Người duyệt và quyền không đổi.

## Menu đậm hơn, rê chuột tới đâu sáng tới đó (26/12/2026)
- Mục menu đang mở tô vàng đậm hơn, chữ trắng, vạch vàng bên trái. Rê chuột vào mục nào thì mục đó sáng.
- Nút, gói vé, liên kết dạng nút trong trang và trong hộp thoại: có viền vàng khi rê chuột. Dòng trong bảng: nền vàng nhạt. Nút đang khóa thì không sáng.
- Chỉ áp dụng cho máy có chuột (`@media (hover: hover)`). Toàn bộ nằm trong `globals.css`, không đổi chức năng, không đổi database.
- Cùng ngày, chủ bảo đậm hơn nữa: tăng một nấc cho mục đang mở, mục rê chuột, viền nút và dòng bảng.

## Đoàn nhiều xe: xe đi cùng tính giờ từ lúc xe đầu quét vé (0133, 26/12/2026)
- Chủ hỏi "mấy cái chưa quét vé này là sao": đó là xe nhận lời mời đi cùng đoàn (bấm Đồng ý, không phải quét). Bảng tin chuyến giờ ghi "👥 Đi cùng đoàn, nhận chuyến lúc HH:mm"; xe không quét mà cũng không được mời thì vẫn báo vàng "Chưa quét vé". `trip_feed` thêm `group_accepted_at`.
- Sửa lỗi: quyết định 15/12 (cả đoàn chung giờ xe đầu quét) chưa từng có tác dụng vì `orders_guard` ghi đè lại `started_at`. Thêm một ngoại lệ có cờ riêng `app.group_start`, chỉ kéo sớm hơn.
- Xe còn chở khách chuyến trước lúc xe đầu quét thì tính từ lúc xong chuyến trước. Xe trong đoàn tự quét vé của mình thì vẫn theo giờ tự quét.
- Chỉ áp dụng cho chuyến mới, không sửa chuyến cũ. Màn lái xe báo rõ giờ tính chung khi được mời. Chạy migration TRƯỚC khi đưa app lên.

## Điều xe: biết xe đã về bãi nhờ GPS trên xe (26/12/2026)
- Khung "Đội xe sẵn sàng tại bến" lấy vị trí từ `/api/gps` (GoTrack, quyền `fleet.gps`, 20 giây/lần khi tab mở). Xe vừa trả khách: xanh "Đã về bãi" khi đứng trong 200 m quanh bãi Thái Hòa; chưa về thì ghi còn cách bao xa, đang chạy hay đứng yên; đứng ở bãi khác thì ghi tên bãi.
- Tín hiệu có trước lúc trả khách không được tính là đã về. Ngoài đường mà mất tín hiệu quá 5 phút thì báo mất tín hiệu. GPS lỗi thì quay về giờ dự kiến như cũ, không bịa vị trí.
- Chỉ hiển thị, chưa ghi vào database; nút "ĐÃ VỀ BÃI" của lái xe giữ nguyên. Danh sách bãi chuyển sang `fleet/domain/places.ts`, phần lấy GPS gom vào `use-gps.ts` (bản đồ dùng chung).
- Lái xe cũng xem được (chủ yêu cầu cùng ngày): màn "Xem xe đang chạy, xe về bãi & chuyến trong ngày" có mục "Xe vừa trả khách" (60 phút gần nhất, bỏ xe đang chở khách), xe đã về bãi đứng đầu. Dữ liệu lấy từ `/api/gps/ve-bai`: máy chủ tính sẵn câu trạng thái và khoảng cách, KHÔNG trả tọa độ; tọa độ vẫn chỉ ở `/api/gps` với quyền `fleet.gps`. Điều xe dùng chung đường này. Không đổi database, không đổi quyền.

## GPS tự ghi xe về bãi, lái xe khỏi bấm (0134, 26/12/2026)
- Chủ hỏi "xe nào về em tự biết luôn". Lái xe ít bấm nút: lúc kiểm tra có 14 xe còn nhãn "Đang về bãi", có xe trả khách từ 11:44.
- GPS thấy xe đứng yên trong 200 m quanh bãi Thái Hòa, tín hiệu sau lúc trả khách ít nhất 1 phút → vị trí xe thành "Bãi xe · GPS báo lúc HH:mm dd/mm". Chỉ đổi xe "Sẵn sàng" còn nhãn "Đang về bãi".
- Không có máy chủ chạy nền: máy quầy / điều hành / giám đốc đang mở CRM (trang nào cũng được) kiểm 30 giây/lần cho mọi xe; điện thoại lái xe đang mở màn lái xe thì kiểm xe của mình. Không ai mở thì khi có người mở lại mới ghi.
- `/api/gps/ve-bai` chỉ đọc, trả thêm `arrived`; ghi qua `gpsArrivedAction` → RPC `cars_arrived_by_gps` (có `fleet.gps`: mọi xe; lái xe: chỉ xe đang giữ). GPS lỗi thì không ghi. Nút "ĐÃ VỀ BÃI" giữ lại để dùng khi GPS mất tín hiệu.
- Chạy migration TRƯỚC khi đưa app lên.
- Sửa điểm bãi Thái Hòa cùng ngày: chủ gửi ảnh vệ tinh chỉ đúng sân xe. Điểm mới (16.468472, 107.577792) cách điểm cũ 93 m, trùng nơi điểm danh thứ ba. Vòng nhận vẫn 200 m; các điểm trả khách khác đều nằm ngoài vòng này. Không đổi database (`depot_lat/lng` là của kiểm tra vị trí cũ, đang tắt).
- Ghi rõ hơn cùng ngày (chủ gửi ảnh màn Điều xe): xe không có trong danh sách GPS thì ghi "Không thấy xe này trên GPS" (trước để trống, vd xe 51); xe mất tín hiệu thì hiện rõ mất bao lâu; xe đã rời bãi thì không còn chữ "Bãi xe" (vd xe 88) mà ghi "Không ở bãi Thái Hòa" kèm khoảng cách.

## Lái xe báo trả khách trong một bước (0135, 27/12/2026)
- Chủ hỏi vì sao vé HD-26122026-0045 (gói 60 phút) lái xe chụp ảnh trả khách 15:47 mà hệ thống ghi 16:14, trễ 6 phút. Nhật ký: ảnh tới máy chủ 15:47:24 (chậm 7,5 giây, các xe khác khoảng 0,6 giây) nhưng lần gọi thứ hai để đóng chuyến không tới. Chuyến vẫn "Đang chạy", lái xe chụp lại lúc 16:14 thì giờ trả bị ghi theo ảnh sau. Trong 154 vé có ảnh, chỉ vé này bị.
- Sửa: `driver_finish_trip` gắn ảnh và đóng chuyến trong một giao dịch. Gửi lại cùng ảnh thì nhận lại kết quả cũ, không cộng thêm chuyến. Giờ trả vẫn là giờ máy chủ lúc đóng chuyến, cách tính bù giờ không đổi.
- Màn lái xe: báo "Đang gửi ảnh, đừng tắt máy"; rớt mạng thì tự gửi lại 3 lần; vẫn không được thì khung đỏ "CHƯA GỬI ĐƯỢC, CHUYẾN VẪN ĐANG TÍNH GIỜ" kèm nút gửi lại đúng ảnh vừa chụp.
- Hai hàm cũ (`order_add_dropoff_photo`, `driver_dropoff`) giữ lại. Chạy migration TRƯỚC khi đưa app lên.
- Chủ yêu cầu cùng ngày: nút "ĐÃ TRẢ KHÁCH" trên màn lái xe đổi chữ thành "CHỤP ẢNH ĐỂ TRẢ KHÁCH" (bấm là mở camera, chưa phải đã xong). Đổi theo ở Hướng dẫn, chụp lại ảnh minh họa.
- Nút chính trên điện thoại (Chụp ảnh để trả khách, Quét QR nhận chuyến, Đã về bãi, Chụp, Gửi ảnh, Bán vé…) trả về cỡ to như thiết kế. Từ 11/12 quy tắc "nút cao tối thiểu 44px" vô tình ép các nút này nhỏ lại, máy Android thấy rõ nhất. Nút thường không đổi.
- Danh sách điểm trả khách (cài đặt `dropoff_places`) chủ xếp lại: Hiển Nhơn, Hòa Bình, Kiến Trung, Chương Đức, Nguyễn Hoàng, Khác. Bỏ Thái Hòa. Đổi thẳng trong cài đặt, có ghi nhật ký; vé cũ không đổi.
- Chủ chốt cùng ngày: màn lái xe hiện thêm SỐ TIỀN bù giờ (trước đó, từ 21/12, chỉ hiện số phút). Đang chạy quá giờ: "Bù giờ tạm tính" tra từ bảng `overtime_rates`; trả khách xong: số máy chủ đã chốt. Lái xe vẫn không có nút thu tiền, quầy thu như cũ. Trang khách quét QR không đổi.
- Khung đỏ "Khách đã trễ giờ" của lái xe có hai nút bấm mới mở: "Bảng giá" (tô vàng mức của khách này) và "QR công ty" (điền sẵn số tiền, nội dung giống QR ở quầy). Bình thường thu gọn. Quầy đang xin hủy thì ẩn QR. Hàm tạo QR và bảng mức chuyển vào `src/shared/lib` để quầy và lái xe dùng chung.
- Chủ bảo để trống mã QR trước khi lên web: nút "QR công ty" mở ra chỉ ghi "Chưa có mã QR." (chủ bảo bỏ câu mời khách ra quầy). Khi chủ cho hiện: đổi `SHOW_COMPANY_QR` trong `overtime-due.tsx`. QR ở quầy không đổi.

## Kho ảnh trả khách khỏi tải lại liên tục (27/12/2026)
- Supabase báo ngày 26/12 dùng 2,55 GB lưu lượng kho ảnh (gói miễn phí 5 GB/kỳ) trong khi cả kho chỉ có 71 MB. Nhật ký: hơn 6.200 lượt tải cho khoảng 50 ảnh, ba máy mở trang Bán vé cả ngày chiếm gần hết.
- Nguyên nhân: form bán vé nằm sẵn trong trang Bán vé nên trang tự làm mới mỗi 15 giây; mỗi lần lại ký link ảnh mới, trình duyệt coi là ảnh khác và tải lại toàn bộ.
- Sửa: ảnh xem qua link cố định `/api/anh/<đường dẫn>`, kiểm đăng nhập + `ticket.view` + RLS kho như cũ; trình duyệt người xem giữ 1 ngày. Bỏ hẳn việc ký link (khoảng 10.000 lượt gọi/ngày). Trang vẫn tự làm mới 15 giây, chất lượng ảnh không đổi, không đổi database.
- Kỳ Supabase tới 12/01/2027, còn 0,67 GB cho 16 ngày (khoảng 42 MB/ngày) nên giảm thêm: kho ảnh chỉ tải ảnh khi bấm "Xem ảnh" ở từng chuyến hoặc "Hiện tất cả ảnh"; giờ, gói, lái xe, đúng giờ / trễ vẫn hiện sẵn.
- Màn bán vé (Bán nhanh, Bán vé) hỏi lại máy chủ mỗi 45 giây thay cho 15 giây, thêm tín hiệu `orders-pulse` nên vé mới và vé vừa quét vẫn hiện sau vài giây. Trả khách và trả lời xin hủy bù giờ hiện chậm nhất khoảng 45 giây.

## 28/12/2026 — Mỗi vé một hóa đơn cho khách công ty (0136)
- Trước: đoàn công ty nhiều xe gộp một hóa đơn. Nay: mỗi vé một hóa đơn, một số riêng, như khách lẻ.
- Hóa đơn gộp đã phát hành giữ nguyên; máy chủ chặn xuất lại cho vé nằm trong hóa đơn gộp cũ.
- Màn Hóa đơn điện tử: danh sách chờ xuất hiện từng vé. Không đụng công tắc và khóa tổng hóa đơn.

## 28/12/2026 — Khóa chặn hóa đơn gộp ở database (0137)
- Bảng hóa đơn từ chối mọi hóa đơn mới có số vé khác 1, bất kể vé thường, bù giờ, khách lẻ hay công ty.
- 9 hóa đơn gộp cũ (17–27/12) giữ nguyên. Không đổi giao diện, không đụng công tắc và khóa tổng hóa đơn.

## Thuế GTGT 10% từ 01/01/2027 (29/12/2026)
- `0138_thue_10_tu_2027.sql`: hóa đơn vé bán từ 0h 01/01/2027 (giờ VN) tự tách thuế 10%; vé bán trong 2026 vẫn 8% dù xuất muộn; bù giờ theo ngày thu. Giá vé không đổi (đã gồm thuế).
- Ký hiệu hóa đơn tự đổi C26GPA → C27GPA cùng lúc, theo ngày xuất (Viettel tự tạo ký hiệu mới).
- Màn Hóa đơn điện tử hiện dòng báo thuế và ký hiệu sắp đổi; sau ngày đổi, ô thuế suất và ký hiệu sửa mức mới.
- Không đụng công tắc / khóa tổng hóa đơn.

## Ảnh trả khách rõ hơn, kho ảnh hiện sẵn (01/01/2027)
- Ảnh lái xe chụp từ nay: cạnh dài 1600 px, chất lượng 0.8 (trước 1280 px, 0.7). Ảnh cũ giữ nguyên.
- Kho ảnh trả khách hiện ảnh luôn, khung ảnh cao hơn; bỏ nút "Xem ảnh" / "Hiện tất cả ảnh". Kéo tới đâu tải tới đó, trình duyệt giữ 1 ngày.

## Bảng Đội xe hôm nay ở màn Điều xe (01/01/2027)
- `0139_doi_xe_kem_lai_xe.sql`: `dispatch_board().fleet` trả tên lái xe nhận xe hôm nay (xe đang chạy: lái xe của chuyến) và `worked_today`.
- Xe sẵn sàng ở trên, đang chạy ở giữa, tạm nghỉ / tan ca ở dưới; xe hôm nay không ai nhận và không chạy chuyến nào thì ẩn, có dòng đếm số xe ẩn.

## Số thứ tự hàng chờ tự dồn lên (01/01/2027)
- Chủ chốt: không giữ số cố định trong ngày nữa. Số hiện ở Hàng chờ, tivi, /luot, Bán nhanh = vị trí đang đứng (1, 2, 3…), người trước mua vé / hủy thì người sau lên một số.
- Chỉ đổi phần hiển thị, `waitlist.seq` trong DB giữ nguyên để xếp thứ tự và tra nhật ký. Không có migration.
- /luot ghim khách theo khoá cố định (giờ đăng ký + số DB) nên số dồn lên vẫn theo đúng người.

## Vé bù giờ đã thu: dễ thấy, in lại được mọi ngày (01/01/2027)
- Bán vé: đơn có bù giờ hiện khung riêng (số phút, tiền, đã thu / chưa thu, số hóa đơn) và nút "In vé bù giờ"; dòng tiền tách "vé + bù giờ = tổng".
- Bán nhanh, khung BÙ GIỜ: dòng đầu ghi đã thu mấy vé; mở khung là thấy ngay danh sách đã thu kèm nút In lại.
- Mục "Bù giờ" riêng (/bu-gio) ở cột trái cho ai có quyền thu tiền: cần thu, đã thu, in lại, bảng giá. Khung ở Bán nhanh vẫn giữ.
- Chỉ đọc dữ liệu sẵn có, không có migration.

## Hàng chờ: nhập số xe và tên, nhận ngay khách CTV (0140, 01/01/2027)
- Ô "Số khách" đổi thành "Số xe" (số khách = số xe × 7, giống Bán nhanh); dòng chờ hiện số xe và tên, không hiện số khách.
- Gõ đủ SĐT trùng khách CTV giữ chỗ hôm nay: hiện khung CTV nhanh hơn, và `waitlist_add` ghi luôn CTV + gói vào dòng chờ. Không có tên thì lấy tên CTV đã ghi.

## Thu bù giờ: hỏi lại trước khi ra hóa đơn (01/01/2027)
- Màn Đối soát, "Tiền bù giờ chưa thu": bỏ nút chạm một lần là thu và ra hóa đơn; nay bấm "Thu tiền…" mở hộp hỏi lại, phải chọn cách trả.
- Cả hai nơi thu đều cảnh báo: ra hóa đơn thuế ngay, đã xuất tay bên Viettel thì đừng bấm. Danh sách đã thu có giờ thu.
- Bảng giao dịch ở Đối soát ghi rõ "vé + bù giờ" dưới số tiền. Không có migration, không đổi cách tính tiền và cách xuất hóa đơn.

## Lái xe đổi xe: hiện đủ xe, đổi chéo, đổi giữa chuyến (0141, 02/01/2027)
- Ô Đổi xe hiện mọi xe đang dùng (`driver_cars()`), ghi rõ ai giữ. Xe người khác giữ mà đang rảnh thì chọn được: hai người đổi xe cho nhau, người kia nhận thông báo. Xe hỏng / hết pin thì không đưa cho người kia.
- Đang chở khách vẫn đổi được: vé sang xe mới; giờ chạy, tiền, hóa đơn giữ nguyên. Xe cũ: hỏng → Bảo trì, hết pin → Đang sạc, còn lại → đang về bãi.
- Một xe vẫn không chạy 2 vé. Nhật ký op CAR_SWAP.

## Lái xe thấy đoàn đủ hay thiếu xe (0142, 02/01/2027)
- Trang Lái xe, khi đang chạy vé của đoàn nhiều xe: dòng xanh "Đoàn đã đủ 2 xe: xe 22, xe 76", hoặc dòng vàng "Đoàn 3 xe, còn thiếu 1 xe. Đã có: …".
- Quét vé nào của đoàn trước cũng mời được (có test 85). Không đổi cách mời, vé, tiền, hóa đơn.

## Bù giờ miễn phí tới 6 phút (0143, 02/01/2027)
- Mọi gói có bù giờ: trễ tới đúng 6 phút không thu, mức đầu là 7–9 phút 30.000đ (trước là 6–9). Các mức khác giữ nguyên. Chỉ áp cho chuyến trả khách từ lúc đổi.
- Màn lái xe: trong 6 phút đầu chỉ báo "Khách đã trễ giờ N phút", không hiện tiền; qua 6 phút hiện số tiền tạm tính.
- Đơn cũ trễ 6 phút đã chốt 30.000đ vẫn nằm ở mức đầu để quầy thu và ra hóa đơn đúng tên dòng.

## Miễn 6 phút chỉ cho gói 30 phút (0144, 02/01/2027)
- Chủ chốt lại: gói tham quan 30 phút trễ tới 6 phút không thu; gói 60 và 90 phút trở lại như cũ, tới 5 phút. Bảng mức về lại 6–9 phút: 30.000đ.
- Màn lái xe hiện số tiền theo đúng gói đang chạy. Lúc 0143 còn chạy không có chuyến 60 / 90 phút nào trễ đúng 6 phút.

## Miễn 6 phút cho mọi gói (0145, 02/01/2027)
- Chủ chốt lại: cả gói 30, 60 và 90 phút trễ tới đúng 6 phút không thu, qua 6 phút mới thu. Mức đầu 7–9 phút: 30.000đ. Thay cho 0144.
