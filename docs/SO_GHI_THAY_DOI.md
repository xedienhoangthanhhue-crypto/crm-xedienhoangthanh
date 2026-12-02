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
