# PROMPT 3 — Database, RLS và phân quyền động

```text
Thiết kế database cho CRM Xe Điện Hoàng Thành v2. NGUYÊN TẮC SỐ 1: production đang chạy legacy trên CÙNG database.
Mọi migration phải TƯƠNG THÍCH NGƯỢC: legacy/index.html vẫn chạy được tới khi nhóm người dùng cuối cùng chuyển xong.
```

## 1. Migration gốc (baseline)
- Gom `legacy/sql/01 → 20` thành `supabase/migrations/0001_baseline.sql` sao cho `supabase db reset` dựng lại ĐÚNG cấu trúc production hiện tại (lấy schema thật bằng `supabase db dump --schema-only` từ production để đối chiếu; file legacy là tài liệu giải thích).
- Đánh dấu baseline đã áp dụng trên production (`supabase migration repair --status applied 0001`), KHÔNG chạy lại.
- Từ đó mọi thay đổi là migration mới, đánh số, mỗi migration một chủ đề.

## 2. Bảng hiện có (giữ tên + cột để legacy chạy song song)
| Bảng | Vai trò | Ghi chú giữ nguyên |
|---|---|---|
| `staff` | Nhân viên: code (NS-xx), full_name, phone, dept, job_title, role (enum app_role), team, is_leader, active, commission_per_car, auth_user_id, activation_code | Đăng nhập = SĐT → email ảo `<sđt>@nv.xedienhoangthanh.vn`; kích hoạt mã 6 số (trigger `link_staff_on_signup`) |
| `routes` | Gói: code T01–T08, name, route_group, duration_min (T01 30, T02 60, T03 90, T04 60, T05 90; T06–T08 null), price, max_guests, active | Giá theo XE |
| `vehicles` | 30 xe: code ("04","71"...), plate, seats, status ('Sẵn sàng','Đang chạy','Đang sạc','Bảo trì','Ngừng'), battery, driver_name, location, note, updated_at | Mã xe = tên xe trên GPS |
| `orders` | Đơn vé: code, created_at/by, customer_name/phone, source, ctv_code, route_code, guests, vehicles_needed, pickup (quầy), amount, payment_method, paid, status ('Chờ điều xe','Đang chạy','Hoàn tất','Hủy'), vehicle_codes, driver_codes, started_at, ended_at, overtime_min, overtime_amount, ctv_commission, reconciled, invoice_*, dropoff_photos | Trigger `orders_guard` + `orders_zz_car_check` (legacy/sql/20) |
| `driver_status` | Hàng lượt trong ngày: (day, staff_code) PK, car_code, state ('nghi','cho','toi_luot','dang_chay','tam_nghi','tan_ca'), queued_at, order_code, assigned_at, trips | Trigger `driver_status_fill`, `driver_status_after` |
| `driver_events` | kiem_xe, doi_xe, lam_thay, doc_duong; status cho_duyet/da_duyet/tu_choi/cho_xac_nhan/da_xac_nhan | |
| `expenses` | Phiếu chi: code, title, category, receiver, items jsonb, total (máy chủ cộng), payment_method, car_code, note | |
| `attendance` | Chấm công định vị: kind vao/ra, lat/lng, distance_m, note (nơi) — giờ máy chủ | |
| `app_settings` | key/value: bank_accounts (JSON nhiều tài khoản), att_start 07:30, att_grace 5, att_radius 150 ... | |
| `change_log` | Nhật ký trước/sau do trigger ghi (orders, routes, staff, app_settings, expenses) | Chỉ gd/kt đọc |
| `audit_logs` | Nhật ký chữ cũ (actor do trigger ép) | Giữ để đọc lịch sử; code mới ghi vào change_log/RPC |
| Storage `tra-khach` | Ảnh trả khách riêng tư, link ký thời hạn ngắn | |
| `customers`, `shift_closings`, `fb_posts`, bucket `fb-media` | Chưa dùng | Không xoá; module mới có thể dùng `customers`, `shift_closings` |

## 3. Bảng mới
- `ctv_leads` (Khách CTV giữ chỗ — xem modules/M04): id uuid, day date (giờ VN), created_at, ctv_code (máy chủ ghi), customer_name, phone (chuẩn hoá), phone_last3 (sinh tự động), guests, route_code, note, status ('moi','da_mua','huy','het_han'), order_code, used_by, used_at. Index (day, phone_last3). Unique (day, phone) khi status='moi'.
- Bảng phân quyền động (mục 5).
- `order_seq` / hàm `next_order_code()`: mã đơn `HD-yymmdd-NNNN` theo sequence ngày (thay mã sinh ở client).
- `quality_feedback` (phản hồi khách, sự cố) — đang chỉ lưu trên máy ở legacy.

## 4. RLS (mục tiêu cuối; làm dần, không phá legacy)
- Danh mục (routes, vehicles đọc): authenticated đọc.
- `orders`: KHÔNG policy INSERT/UPDATE cho vai trò vận hành ở trạng thái cuối — mọi ghi qua RPC: `sell_order`, `start_trip`, `complete_trip`,
  `mark_paid`, `reconcile_orders`, `cancel_order`, `road_order_create`, `order_add_dropoff_photo`, `assign_cars`.
  Trong giai đoạn chuyển: giữ policy + trigger hiện có cho legacy; khi legacy tắt → migration bỏ policy ghi trực tiếp.
- Đọc SĐT khách: RPC che `090****101`; lái xe chỉ thấy SĐT khách của đơn mình đang giữ qua `driver_customer_phone()` (có giới hạn tần suất + nhật ký; chủ chốt 04/12/2026); CTV chỉ thấy khách của mình.
- `driver_status`: lái xe chỉ sửa dòng mình qua RPC (`driver_check_in`, `driver_take_car`, `driver_pickup`, `driver_dropoff`, `driver_pause`,
  `driver_end_shift`, `queue_pass`); điều hành/quầy/tổ trưởng sắp hàng qua RPC `queue_reorder` (có audit).
- Policy dùng `(select auth.uid())` + hàm `private.*` STABLE; index mọi cột trong điều kiện RLS.

## 5. Phân quyền động (thay 8 vai trò cứng + bảng tick trên máy của legacy)
Bảng: modules, permissions, roles, role_permissions, user_roles, user_permission_overrides, user_effective_permissions (như prompt pack chung).
Vai trò mặc định ánh xạ từ `staff.role` hiện tại (giữ enum app_role để legacy chạy).

Danh mục quyền khởi đầu (khai báo cả trong permission-keys.ts):
| Module | Quyền |
|---|---|
| ban_ve | `ticket.sell`, `ticket.view`, `ticket.cancel` (cần lý do), `ticket.invoice` |
| dieu_xe | `dispatch.assign`, `dispatch.complete`, `dispatch.overtime_waive` (miễn/giảm bù giờ, có lý do) |
| hang_luot | `queue.self` (lái xe), `queue.reorder`, `queue.pass_other`, `queue.confirm_swap` (xác nhận đổi xe/làm thay) |
| doi_xe | `fleet.view`, `fleet.edit`, `fleet.gps` |
| ctv | `lead.create` (CTV ghi khách), `lead.lookup` (quầy tra 3 số cuối), `lead.report`, `commission.view_own`, `commission.view_all` |
| tai_chinh | `finance.mark_paid`, `finance.reconcile`, `finance.edit_money` (MFA), `expense.create`, `expense.edit`, `expense.delete` |
| nhan_su | `hr.view`, `hr.edit`, `hr.attendance_view`, `hr.activate_code` (MFA, xem/cấp mã kích hoạt) |
| bang_gia | `pricing.edit` (MFA) |
| bao_cao | `report.view`, `report.export` (MFA, giới hạn dòng) |
| cai_dat | `settings.roles` (MFA), `settings.bank_accounts` (MFA), `settings.general`, `audit.view` |

Vai trò mặc định → quyền:
- giam_doc: tất cả. ke_toan: ticket.view, finance.*, expense.*, report.*, commission.view_all, audit.view, settings.bank_accounts.
- dieu_hanh: ticket.sell/view, dispatch.*, queue.*, fleet.*, expense.create, lead.lookup.
- ban_ve: ticket.sell/view/invoice, dispatch.assign/complete, finance.mark_paid, queue.reorder, queue.pass_other, lead.lookup, fleet.view, fleet.gps.
- lai_xe: queue.self. Tổ trưởng (is_leader): + queue.reorder, queue.pass_other, queue.confirm_swap (CHỈ với người khác; trên dòng của chính mình vẫn theo luật lái xe).
- kinh_doanh: lead.create, lead.report, commission.view_all, ticket.view.
- ctv: lead.create, commission.view_own.
- ky_thuat: fleet.view, fleet.edit, expense.create.

Xác thực: giữ đăng nhập SĐT + mật khẩu + kích hoạt mã 6 số (người dùng đã quen). Thêm: đặt lại mật khẩu do quản lý cấp mã mới (không xoá tài khoản tay như legacy),
giới hạn thử sai mã kích hoạt, mật khẩu tối thiểu 8, MFA TOTP bắt buộc cho giam_doc và ke_toan khi làm thao tác nhạy cảm.

## 6. Nghiệm thu
- `supabase db reset` + `supabase test db` xanh; pgTAP: mỗi quyền 1 test cho phép + 1 test từ chối.
- Chuyển hết 13 mục của `legacy/sql/99_tu_kiem_tra.sql` thành pgTAP (phải ĐẠT).
- `legacy/sql/98_mo_phong_sang_dong_khach.sql` chạy trên staging: 100 lượt xe, 0 lỗi, tiền khớp, 0 xe trùng.
- Token lái xe gọi PostgREST trực tiếp không đọc được SĐT khách trực tiếp từ bảng (chỉ qua `driver_customer_phone()` cho đơn đang giữ), không sửa được tiền/số chuyến/xe người khác.
- Security Advisor không còn ERROR.
