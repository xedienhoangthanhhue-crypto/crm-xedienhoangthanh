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
