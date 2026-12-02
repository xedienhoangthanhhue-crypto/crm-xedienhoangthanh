# PROMPT 2 — Hạ tầng và cấu trúc dự án

```text
Dựng khung dự án "hoang-thanh-crm-v2" (vertical slice, route mỏng).

.
├── AGENTS.md, biome.json, next.config.ts, vercel.json (regions: ["sin1"])
├── public/ (manifest.webmanifest + icon PWA thật lấy từ logo công ty; sw.js KHÔNG cache dữ liệu API)
├── supabase/ (config.toml, migrations/, seed.sql (dữ liệu giả), tests/)
├── e2e/ (Playwright; tài khoản thử đọc từ biến môi trường E2E_*)
├── docs/ (HUMAN_TODO.md, các file đặc tả trong bộ tài liệu này)
├── legacy/ (bản CRM cũ để tham chiếu giao diện — KHÔNG import vào app)
└── src/
    ├── proxy.ts              (Next 16: làm mới phiên, chặn route chưa đăng nhập, route theo quyền hiệu lực, mặc định từ chối)
    ├── app/
    │   ├── (auth)/dang-nhap, (auth)/kich-hoat
    │   ├── (app)/layout.tsx  (sidebar + header giống legacy)
    │   ├── (app)/ban-nhanh, tong-quan, ban-ve, dieu-xe, doi-xe, doi-soat, ctv, nhan-su, cai-dat
    │   ├── (lai-xe)/lai-xe   (layout riêng cho điện thoại, không sidebar)
    │   ├── (ctv)/ctv/khach   (layout điện thoại cho CTV ghi khách)
    │   └── api/gps/route.ts  (thay legacy/api/gps.js)
    ├── features/<ten>/       index.ts, domain/, schemas.ts, data/{queries,mappers}.ts, actions.ts, components/
    ├── shared/               auth/{session,require-permission,permission-keys}.ts, db/types.ts, errors.ts,
    │                         i18n/vi.ts, lib/{format-datetime,format-vnd,phone}.ts, ui/ (bộ giao diện giống legacy)
    └── lib/supabase/         server.ts, browser.ts (auth UI + Realtime + upload ảnh), admin.ts (server-only)

Features: auth, quick-sale (Bán nhanh), orders (Bán vé), dispatch (Điều xe), fleet (Đội xe + GPS), driver-queue (Lái xe & hàng lượt),
driver-events (kiểm xe, đổi xe, làm thay, dọc đường, báo hỏng), ctv-leads (Khách CTV giữ chỗ), commission (CTV & hoa hồng),
finance (Đối soát + phiếu chi), hr (nhân sự, chấm công), pricing (bảng giá), dashboard (tổng quan, báo cáo), settings (quyền,
tài khoản ngân hàng, cấu hình), receipts (vé / phiếu thu / bù giờ 80mm), audit.

Quy tắc phụ thuộc (dependency-cruiser): như CRM_PROMPT_PACK_GENERIC Prompt 2 (app → index.ts; domain thuần; data không react;
components không data; feature ↔ feature qua index.ts).

Công cụ: TS strict + noUncheckedIndexedAccess + exactOptionalPropertyTypes; Biome (quoteStyle 'single', khớp code ngay từ đầu);
dependency-cruiser; Vitest; pgTAP; Playwright + axe-core; pnpm.
Scripts: dev, build, start, lint ("biome check . && depcruise src"), format, typecheck, test, e2e, db:types, db:reset, db:test.

Server Action 5 bước: (1) Zod → (2) requirePermission() → (3) RPC bằng client theo phiên → (4) map lỗi Postgres → ActionResult
→ (5) revalidate. Không throw qua ranh giới.

Môi trường:
- Local: supabase start, seed giả (8 gói thật, 30 xe mã thật, nhân viên GIẢ).
- Staging: project Supabase MỚI (ap-southeast-1), Vercel preview, dữ liệu giả.
- Production: project Supabase HIỆN TẠI (đang có dữ liệu thật, phải nâng gói Pro trước go-live để có backup hằng ngày),
  Vercel gói Pro (dùng thương mại), domain crm.xedienhoangthanhhue.vn (chuyển sau cùng, xem 06).

Biến môi trường: NEXT_PUBLIC_SUPABASE_URL, NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY, SUPABASE_SECRET_KEY (server, scope đúng),
GPS_APIKEY, GPS_APIKEY_2 (server), SENTRY_* (tuỳ chọn), APP_URL. Có .env.example giá trị giả.

Header bảo mật: CSP (connect-src Supabase + wss + img.vietqr.io; img-src self data: blob: img.vietqr.io server.arcgisonline.com
(bản đồ Esri) + Supabase storage), HSTS, X-Content-Type-Options, Referrer-Policy, Permissions-Policy cho phép camera=(self),
geolocation=(self) (lái xe chụp ảnh, điểm danh). Đăng xuất bằng POST.

Thư viện giao diện: Tailwind (theme từ 03_GIAO_DIEN.md), lucide-react (cùng bộ icon legacy đang dùng), Leaflet cho bản đồ
(dynamic import), Chart.js hoặc tương đương cho Tổng quan (dynamic import). Tất cả đóng gói khi build — KHÔNG dùng CDN như legacy.

Nghiệm thu: install, lint, typecheck, test, build xanh; trang đăng nhập + kích hoạt hiển thị giống legacy; import sai tầng bị chặn.
```
