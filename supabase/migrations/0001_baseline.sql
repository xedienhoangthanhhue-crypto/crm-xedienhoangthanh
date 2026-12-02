-- 0001_baseline: gom legacy/sql 01→20 (trừ 98 mô phỏng, 99 tự kiểm tra) theo đúng thứ tự.
-- Production đã chạy các file này: đánh dấu đã áp dụng bằng 'supabase migration repair --status applied 0001', KHÔNG chạy lại.

-- ======== legacy/sql/01_schema.sql ========
-- =====================================================================
-- CRM XE ĐIỆN HOÀNG THÀNH — CƠ SỞ DỮ LIỆU GIAI ĐOẠN 1
-- Cách dùng: Supabase > SQL Editor > New query > dán toàn bộ file > Run.
-- Chạy 1 lần. Sau đó chạy tiếp 02_seed.sql.
-- =====================================================================

-- ---------- Vai trò trong hệ thống ----------
create type app_role as enum ('giam_doc', 'dieu_hanh', 'ke_toan', 'ban_ve', 'lai_xe', 'kinh_doanh', 'ctv', 'ky_thuat');

-- ---------- Nhân sự ----------
create table staff (
  id            bigint generated always as identity primary key,
  code          text unique not null,              -- NS-01 ...
  full_name     text not null,
  phone         text,
  dept          text not null,                     -- Lái xe điện, Bán vé & Chốt trực, ...
  job_title     text,                              -- Lái xe, Bán vé, Kế toán trưởng...
  role          app_role not null,
  team          text,                              -- Tổ Thế Miếu / Tổ Thái Hòa (lái xe)
  active        boolean not null default true,
  auth_user_id  uuid unique references auth.users(id) on delete set null,  -- tài khoản đăng nhập
  created_at    timestamptz not null default now()
);

-- ---------- Bảng giá tuyến (TB 0511/HT-TB) ----------
create table routes (
  code          text primary key,                  -- T01...
  name          text not null,
  route_group   text not null,                     -- Nhóm 1/2/3
  duration_min  int,                               -- null = theo tuyến
  price         int not null,                      -- VNĐ / xe
  max_guests    int not null default 7,
  active        boolean not null default true
);

-- ---------- Xe ----------
create table vehicles (
  code          text primary key,                  -- HT-01...
  plate         text,                              -- biển số
  seats         int not null default 7,
  status        text not null default 'San sang'
                check (status in ('San sang','Dang chay','Dang sac','Bao tri','Ngung')),
  battery       int check (battery between 0 and 100),
  driver_id     bigint references staff(id),       -- tài xế đang nhận xe hôm nay
  location      text,
  next_maint    date,
  note          text,
  updated_at    timestamptz not null default now()
);

-- ---------- Khách hàng ----------
create table customers (
  id            bigint generated always as identity primary key,
  full_name     text,
  phone         text,
  source        text,                              -- Khách tự đến / CTV / TikTok / Facebook / Khách đoàn / HDV
  ctv_id        bigint references staff(id),
  company_name  text, tax_code text, company_addr text,   -- xuất hóa đơn điện tử
  created_at    timestamptz not null default now()
);
create index customers_phone_idx on customers (phone);

-- ---------- Đơn / vé ----------
create table orders (
  id              bigint generated always as identity primary key,
  code            text unique not null,            -- HD-yyyymmdd-xxx
  created_at      timestamptz not null default now(),
  created_by      bigint references staff(id),     -- nhân viên quầy tạo đơn
  counter         text,                            -- Thái Hòa / Hiển Nhơn
  customer_id     bigint references customers(id),
  route_code      text not null references routes(code),
  guests          int not null check (guests > 0),
  vehicles_needed int not null default 1,
  pickup          text,
  amount          int not null,                    -- tiền vé
  payment_method  text check (payment_method in ('Tien mat','Chuyen khoan','Vi dien tu')),
  paid            boolean not null default false,
  status          text not null default 'Cho dieu xe'
                  check (status in ('Cho dieu xe','Dang chay','Hoan tat','Huy')),
  vehicle_code    text references vehicles(code),
  driver_id       bigint references staff(id),
  started_at      timestamptz,                     -- giờ khách lên xe
  ended_at        timestamptz,                     -- giờ trả khách
  overtime_min    int not null default 0,
  overtime_amount int not null default 0,          -- tiền bù giờ thu thêm
  reconciled      boolean not null default false,
  note            text
);
create index orders_created_idx on orders (created_at);

-- ---------- Chốt ca / đối soát ----------
create table shift_closings (
  id              bigint generated always as identity primary key,
  shift_date      date not null default current_date,
  counter         text not null,                   -- Thái Hòa / Hiển Nhơn
  closed_by       bigint references staff(id),
  expected_cash   int not null default 0,
  counted_cash    int not null default 0,
  expected_transfer int not null default 0,
  counted_transfer  int not null default 0,
  order_count     int not null default 0,
  note            text,
  created_at      timestamptz not null default now()
);

-- ---------- Nhật ký thao tác ----------
create table audit_logs (
  id         bigint generated always as identity primary key,
  at         timestamptz not null default now(),
  actor_id   bigint references staff(id),
  action     text not null
);

-- =====================================================================
-- PHÂN QUYỀN (Row Level Security)
-- =====================================================================
create or replace function my_role() returns app_role
language sql stable security definer set search_path = public as $$
  select role from staff where auth_user_id = auth.uid() and active
$$;

create or replace function my_staff_id() returns bigint
language sql stable security definer set search_path = public as $$
  select id from staff where auth_user_id = auth.uid() and active
$$;

alter table staff          enable row level security;
alter table routes         enable row level security;
alter table vehicles       enable row level security;
alter table customers      enable row level security;
alter table orders         enable row level security;
alter table shift_closings enable row level security;
alter table audit_logs     enable row level security;

-- Mọi nhân viên đã đăng nhập: được xem
create policy read_staff     on staff          for select using (my_role() is not null);
create policy read_routes    on routes         for select using (my_role() is not null);
create policy read_vehicles  on vehicles       for select using (my_role() is not null);
create policy read_customers on customers      for select using (my_role() is not null);
create policy read_orders    on orders         for select using (
  my_role() in ('giam_doc','dieu_hanh','ke_toan','ban_ve','kinh_doanh')
  or driver_id = my_staff_id()                                  -- lái xe chỉ thấy chuyến của mình
  or (my_role() = 'ctv' and customer_id in (select id from customers where ctv_id = my_staff_id()))
);
create policy read_closings  on shift_closings for select using (my_role() in ('giam_doc','dieu_hanh','ke_toan','ban_ve'));
create policy read_audit     on audit_logs     for select using (my_role() in ('giam_doc','dieu_hanh','ke_toan'));

-- Ghi dữ liệu theo vai trò
create policy write_staff    on staff     for all using (my_role() = 'giam_doc') with check (my_role() = 'giam_doc');
create policy write_routes   on routes    for all using (my_role() = 'giam_doc') with check (my_role() = 'giam_doc');
create policy write_vehicles on vehicles  for all
  using (my_role() in ('giam_doc','dieu_hanh','ky_thuat','lai_xe'))
  with check (my_role() in ('giam_doc','dieu_hanh','ky_thuat','lai_xe'));
create policy ins_customers  on customers for insert with check (my_role() in ('giam_doc','dieu_hanh','ban_ve','kinh_doanh','ctv'));
create policy upd_customers  on customers for update using (my_role() in ('giam_doc','dieu_hanh','ban_ve','kinh_doanh'));
create policy ins_orders     on orders    for insert with check (my_role() in ('giam_doc','dieu_hanh','ban_ve'));
create policy upd_orders     on orders    for update using (
  my_role() in ('giam_doc','dieu_hanh','ban_ve','ke_toan') or driver_id = my_staff_id()
);
create policy ins_closings   on shift_closings for insert with check (my_role() in ('giam_doc','dieu_hanh','ke_toan','ban_ve'));
create policy ins_audit      on audit_logs for insert with check (my_role() is not null);

-- Cập nhật thời gian thực cho màn hình hàng chờ / đội xe
alter publication supabase_realtime add table orders, vehicles;

-- ======== legacy/sql/03_auth.sql ========
-- =====================================================================
-- ĐĂNG NHẬP BẰNG SỐ ĐIỆN THOẠI + MẬT KHẨU (kích hoạt bằng mã 6 số)
-- Chạy SAU 01 và 02. Chạy 1 lần.
--
-- Cách hoạt động:
--  1. Mỗi nhân viên có 1 "mã kích hoạt" 6 số (cột activation_code trong bảng staff).
--  2. Lần đầu vào web, nhân viên chọn "Kích hoạt tài khoản", nhập SĐT + mã kích hoạt
--     + tự đặt mật khẩu. Hệ thống chỉ chấp nhận khi SĐT và mã khớp đúng 1 nhân viên.
--  3. Kích hoạt xong, mã tự xóa. Từ đó đăng nhập bằng SĐT + mật khẩu.
--  Quên mật khẩu: xem hướng dẫn ở cuối file.
-- =====================================================================

alter table staff add column if not exists activation_code text;

-- Mỗi SĐT chỉ thuộc 1 nhân viên
create unique index if not exists staff_phone_uniq
  on staff ((regexp_replace(phone, '\D', '', 'g')))
  where phone is not null and phone <> '';

-- Sinh mã kích hoạt cho mọi người chưa có tài khoản
update staff
   set activation_code = lpad((floor(random() * 1000000))::int::text, 6, '0')
 where auth_user_id is null;

-- Nhân viên đăng nhập KHÔNG được xem mã kích hoạt của người khác
revoke select on staff from anon, authenticated;
grant select (id, code, full_name, phone, dept, job_title, role, team, active, auth_user_id, created_at)
  on staff to authenticated;

-- Tự gắn tài khoản đăng nhập vào đúng nhân viên khi kích hoạt
create or replace function public.link_staff_on_signup()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_phone text := regexp_replace(coalesce(new.raw_user_meta_data->>'phone', ''), '\D', '', 'g');
  v_code  text := coalesce(new.raw_user_meta_data->>'code', '');
  v_id    bigint;
begin
  select id into v_id
    from staff
   where regexp_replace(coalesce(phone, ''), '\D', '', 'g') = v_phone
     and v_phone <> ''
     and activation_code = v_code
     and auth_user_id is null
     and active
   limit 1;

  if v_id is null then
    raise exception 'Sai so dien thoai hoac ma kich hoat';
  end if;

  update staff set auth_user_id = new.id, activation_code = null where id = v_id;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created_link_staff on auth.users;
create trigger on_auth_user_created_link_staff
  after insert on auth.users
  for each row execute function public.link_staff_on_signup();

-- =====================================================================
-- XEM MÃ KÍCH HOẠT ĐỂ PHÁT CHO NHÂN VIÊN (chạy riêng khi cần):
--   select code, full_name, phone, activation_code from staff
--   where auth_user_id is null order by code;
--
-- NHÂN VIÊN QUÊN MẬT KHẨU (chạy riêng, thay NS-11 bằng mã nhân viên):
--   1) Authentication > Users > tìm người đó > Delete user
--   2) update staff set activation_code = lpad((floor(random()*1000000))::int::text, 6, '0')
--      where code = 'NS-11';
--   3) Đưa mã mới cho nhân viên kích hoạt lại.
-- =====================================================================

-- ======== legacy/sql/04_quyen_quan_tri_huy.sql ========
-- Cấp quyền quản trị CRM cho Lê Văn Huy (NS-03), giữ chức danh Trưởng nhóm Kinh doanh
update staff set role = 'giam_doc' where code = 'NS-03';
select code, full_name, job_title, role from staff where code in ('NS-01','NS-03');

-- ======== legacy/sql/05_quyen_quan_tri_thay_toan.sql ========
-- Cấp quyền quản trị CRM cho Thầy Hoàng Kim Toản (NS-02), giữ chức danh Cố vấn Giám đốc
update staff set role = 'giam_doc' where code = 'NS-02';
select code, full_name, job_title, role from staff where code in ('NS-01','NS-02','NS-03');

-- ======== legacy/sql/06_xe_va_don_ve.sql ========
-- =====================================================================
-- NÂNG CẤP BẢNG XE + ĐƠN VÉ ĐỂ WEB LƯU THẬT TRÊN SUPABASE
-- Chạy 1 lần, sau các file 01–05.
-- =====================================================================

-- ---------- XE ----------
alter table vehicles drop constraint if exists vehicles_status_check;
update vehicles set status = case status
  when 'San sang' then 'Sẵn sàng' when 'Dang chay' then 'Đang chạy'
  when 'Dang sac' then 'Đang sạc' when 'Bao tri' then 'Bảo trì' when 'Ngung' then 'Ngừng'
  else status end;
alter table vehicles alter column status set default 'Sẵn sàng';
alter table vehicles add constraint vehicles_status_check
  check (status in ('Sẵn sàng', 'Đang chạy', 'Đang sạc', 'Bảo trì', 'Ngừng'));
alter table vehicles add column if not exists driver_name text;   -- tên tài xế phụ trách
alter table vehicles alter column battery set default 100;

-- ---------- ĐƠN VÉ ----------
alter table orders drop constraint if exists orders_status_check;
alter table orders drop constraint if exists orders_payment_method_check;
alter table orders alter column status set default 'Chờ điều xe';
alter table orders add constraint orders_status_check
  check (status in ('Chờ điều xe', 'Đang chạy', 'Hoàn tất', 'Hủy'));
alter table orders add column if not exists customer_name  text;
alter table orders add column if not exists customer_phone text;
alter table orders add column if not exists source         text;   -- CTV / TikTok / Facebook / Khách đoàn / Khách tự đến
alter table orders add column if not exists ctv_code       text;
alter table orders add column if not exists vehicle_codes  text;   -- 1 đơn có thể nhiều xe: "HT-01, HT-02"
create index if not exists orders_phone_idx on orders (customer_phone);

-- CTV xem được đơn khách do chính mình giới thiệu (ctv_code = mã nhân viên)
drop policy if exists read_orders on orders;
create policy read_orders on orders for select using (
  my_role() in ('giam_doc','dieu_hanh','ke_toan','ban_ve','kinh_doanh')
  or driver_id = my_staff_id()
  or (my_role() = 'ctv' and ctv_code = (select code from staff where id = my_staff_id()))
);

-- Kế toán xem được bảng xe; điều hành/kỹ thuật/lái xe cập nhật trạng thái xe (đã có)
-- Bán vé được cập nhật đơn (điều xe, hoàn tất, đối soát) — đã có trong 01_schema.sql

-- ======== legacy/sql/07_hoa_hong_ctv.sql ========
-- =====================================================================
-- HOA HỒNG CTV: tính theo số xe, mặc định 5.000đ / xe (sửa được từng người)
-- =====================================================================
alter table staff  add column if not exists commission_per_car int not null default 5000;
alter table orders add column if not exists ctv_commission int not null default 0;  -- chốt khi hoàn tất chuyến
grant select (commission_per_car) on staff to authenticated;

-- ======== legacy/sql/08_phieu_thu.sql ========
-- =====================================================================
-- PHIẾU THU TỰ ĐỘNG: lưu thông tin tài khoản ngân hàng nhận chuyển khoản
-- (in mã VietQR trên phiếu thu). Chạy 1 lần, sau các file 01–07.
-- =====================================================================
create table if not exists app_settings (
  key        text primary key,
  value      text,
  updated_at timestamptz not null default now()
);
alter table app_settings enable row level security;

drop policy if exists read_settings on app_settings;
create policy read_settings on app_settings for select to authenticated using (true);

drop policy if exists write_settings on app_settings;
create policy write_settings on app_settings for all to authenticated
  using (my_role() in ('giam_doc','ke_toan'))
  with check (my_role() in ('giam_doc','ke_toan'));

grant select, insert, update on app_settings to authenticated;

-- ---------- ĐIỂM DANH BẰNG ĐỊNH VỊ (bãi xe Trần Văn Kỳ) ----------
create table if not exists attendance (
  id          bigint generated always as identity primary key,
  staff_code  text,                                  -- tự điền theo người đăng nhập
  kind        text not null check (kind in ('vao','ra')),   -- vào ca / tan ca
  at          timestamptz not null default now(),    -- giờ MÁY CHỦ, nhân viên không sửa được
  lat         double precision,
  lng         double precision,
  accuracy_m  int,
  distance_m  int,                                   -- cách bãi xe bao nhiêu mét
  note        text
);
create index if not exists attendance_at_idx on attendance (at);

-- Giờ và người điểm danh luôn do hệ thống điền (chống sửa giờ trên điện thoại)
create or replace function attendance_fill() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.at := now();
  new.staff_code := (select code from staff where id = my_staff_id());
  if new.staff_code is null then raise exception 'Tài khoản chưa gắn nhân viên'; end if;
  return new;
end $$;
drop trigger if exists attendance_fill_trg on attendance;
create trigger attendance_fill_trg before insert on attendance for each row execute function attendance_fill();

alter table attendance enable row level security;
drop policy if exists att_insert on attendance;
create policy att_insert on attendance for insert to authenticated with check (my_role() is not null);
drop policy if exists att_read on attendance;
create policy att_read on attendance for select to authenticated using (
  my_role() in ('giam_doc','ke_toan','dieu_hanh')
  or staff_code = (select code from staff where id = my_staff_id())
);
drop policy if exists att_delete on attendance;
create policy att_delete on attendance for delete to authenticated using (my_role() = 'giam_doc');
grant select, insert, delete on attendance to authenticated;

-- ---------- BÁN NHANH: quầy vé tự giao xe ----------
-- Nhân viên bán vé được cập nhật trạng thái xe (giao xe / xe về), không được xóa xe
drop policy if exists upd_vehicles_ban_ve on vehicles;
create policy upd_vehicles_ban_ve on vehicles for update
  using (my_role() = 'ban_ve') with check (my_role() = 'ban_ve');

-- ======== legacy/sql/09_hang_luot_lai_xe.sql ========
-- =====================================================================
-- HÀNG LƯỢT LÁI XE (thay cho điểm danh lượt trên nhóm Zalo)
-- 1 hàng chung tại Điện Thái Hòa cho 2 tổ (Thái Hòa / Thế Miếu).
-- Leader: NS-23 Hồ Hữu Lâm, NS-18 Mai Xuân An. Chạy 1 lần, sau file 08.
-- =====================================================================

-- ---------- Leader + mã nhân viên của người đang đăng nhập ----------
alter table staff add column if not exists is_leader boolean not null default false;
update staff set is_leader = true where code in ('NS-23', 'NS-18');
grant select (is_leader) on staff to authenticated;

create or replace function my_code() returns text
language sql stable security definer set search_path = public as $$
  select code from staff where id = my_staff_id()
$$;
create or replace function is_leader() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select is_leader from staff where id = my_staff_id()), false)
$$;
-- Người được sắp xếp hàng lượt: giám đốc, điều hành, quầy vé, leader
create or replace function is_queue_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(my_role() in ('giam_doc','dieu_hanh','ban_ve'), false) or is_leader()
$$;

-- Leader / điều hành được chia tổ cho lái xe (chỉ cột team)
create or replace function set_staff_team(p_code text, p_team text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not (is_queue_admin()) then raise exception 'Không có quyền chia tổ'; end if;
  update staff set team = nullif(p_team, '') where code = p_code and role = 'lai_xe';
end $$;
grant execute on function set_staff_team(text, text) to authenticated;

-- ---------- Trạng thái lái xe trong ngày ----------
create table if not exists driver_status (
  day          date not null default (now() at time zone 'Asia/Ho_Chi_Minh')::date,
  staff_code   text not null,
  car_code     text,                     -- xe nhận hôm nay
  state        text not null default 'nghi'
               check (state in ('nghi','cho','toi_luot','dang_chay','tam_nghi','tan_ca')),
  queued_at    timestamptz,              -- giờ điểm danh lượt (MÁY CHỦ) → thứ tự hàng
  order_code   text,                     -- đơn đang giao cho người này
  assigned_at  timestamptz,              -- lúc tới lượt
  trips        int not null default 0,   -- số chuyến trong ngày
  updated_at   timestamptz not null default now(),
  primary key (day, staff_code)
);

-- Thứ tự hàng luôn theo giờ máy chủ; lái xe không tự chen lên được
create or replace function driver_status_fill() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.updated_at := now();
  -- Các hàm hệ thống (giao khách / chuyển lượt) tự đặt thứ tự, không can thiệp
  if current_setting('app.queue_sys', true) = '1' then return new; end if;
  if tg_op = 'INSERT' then
    if not is_queue_admin() then
      new.staff_code := my_code();
      new.day := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
    end if;
    if new.state = 'cho' then new.queued_at := clock_timestamp(); end if;
    return new;
  end if;
  if new.state = 'cho' and old.state is distinct from 'cho' then
    new.queued_at := clock_timestamp();           -- vào hàng = xếp cuối
  elsif new.queued_at is distinct from old.queued_at and not is_queue_admin() then
    new.queued_at := clock_timestamp();           -- lái xe tự "nhường lượt" = xuống cuối
  end if;
  if not is_queue_admin() then new.trips := greatest(new.trips, old.trips); end if;
  return new;
end $$;
drop trigger if exists driver_status_fill_trg on driver_status;
create trigger driver_status_fill_trg before insert or update on driver_status
  for each row execute function driver_status_fill();

alter table driver_status enable row level security;
drop policy if exists ds_read on driver_status;
create policy ds_read on driver_status for select to authenticated using (my_role() is not null);
drop policy if exists ds_insert on driver_status;
create policy ds_insert on driver_status for insert to authenticated
  with check (is_queue_admin() or staff_code = my_code());
drop policy if exists ds_update on driver_status;
create policy ds_update on driver_status for update to authenticated
  using (is_queue_admin() or staff_code = my_code())
  with check (is_queue_admin() or staff_code = my_code());
drop policy if exists ds_delete on driver_status;
create policy ds_delete on driver_status for delete to authenticated using (my_role() = 'giam_doc');
grant select, insert, update, delete on driver_status to authenticated;

do $$ begin
  alter publication supabase_realtime add table driver_status;
exception when duplicate_object then null; end $$;

-- ---------- Đơn: ghi lái xe phụ trách; lái xe xem/cập nhật chuyến của mình ----------
alter table orders add column if not exists driver_codes text;   -- "NS-23, NS-18"

drop policy if exists read_orders on orders;
create policy read_orders on orders for select using (
  my_role() in ('giam_doc','dieu_hanh','ke_toan','ban_ve','kinh_doanh')
  or driver_id = my_staff_id()
  or (my_role() = 'lai_xe' and (driver_codes like '%' || my_code() || '%' or status = 'Chờ điều xe'))
  or (my_role() = 'ctv' and ctv_code = (select code from staff where id = my_staff_id()))
);
drop policy if exists upd_orders on orders;
create policy upd_orders on orders for update using (
  my_role() in ('giam_doc','dieu_hanh','ban_ve','ke_toan')
  or driver_id = my_staff_id()
  or (my_role() = 'lai_xe' and driver_codes like '%' || my_code() || '%')
);

-- ---------- Siết quyền xe: lái xe chỉ được SỬA trạng thái, không thêm/xóa xe ----------
drop policy if exists write_vehicles on vehicles;
create policy write_vehicles on vehicles for all
  using (my_role() in ('giam_doc','dieu_hanh','ky_thuat'))
  with check (my_role() in ('giam_doc','dieu_hanh','ky_thuat'));
drop policy if exists upd_vehicles_lai_xe on vehicles;
create policy upd_vehicles_lai_xe on vehicles for update
  using (my_role() = 'lai_xe') with check (my_role() = 'lai_xe');

-- ---------- Tự giao khách cho người đứng đầu hàng ----------
-- Gọi sau mỗi lần bán vé và mỗi lần có người vào hàng. Đơn nhiều xe lấy nhiều người đầu hàng.
create or replace function queue_dispatch() returns int
language plpgsql security definer set search_path = public as $$
declare
  o record; heads text[]; cars text[]; n int; assigned int := 0;
  d date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  if my_role() is null then raise exception 'Không có quyền'; end if;
  perform set_config('app.queue_sys', '1', true);
  for o in
    select code, vehicles_needed from orders
    where status = 'Chờ điều xe' and driver_codes is null and created_at > now() - interval '1 day'
    order by created_at
    for update skip locked
  loop
    n := greatest(1, coalesce(o.vehicles_needed, 1));
    select array_agg(q.staff_code order by q.queued_at), array_agg(q.car_code order by q.queued_at)
      into heads, cars
      from (select staff_code, car_code, queued_at from driver_status
            where day = d and state = 'cho' and car_code is not null
            order by queued_at limit n for update skip locked) q;
    if heads is null or array_length(heads, 1) < n then exit; end if;
    update driver_status set state = 'toi_luot', order_code = o.code, assigned_at = now()
      where day = d and staff_code = any(heads);
    update orders set driver_codes = array_to_string(heads, ', '), vehicle_codes = array_to_string(cars, ', ')
      where code = o.code;
    assigned := assigned + 1;
  end loop;
  perform set_config('app.queue_sys', '0', true);
  return assigned;
end $$;
grant execute on function queue_dispatch() to authenticated;

-- Chuyển lượt (người tới lượt vắng mặt / tự nhường): đưa đơn cho người kế tiếp, người này xuống cuối hàng
create or replace function queue_pass(p_staff text) returns void
language plpgsql security definer set search_path = public as $$
declare d date := (now() at time zone 'Asia/Ho_Chi_Minh')::date; oc text;
begin
  if not (is_queue_admin() or p_staff = my_code()) then raise exception 'Không có quyền'; end if;
  select order_code into oc from driver_status where day = d and staff_code = p_staff and state = 'toi_luot';
  if oc is null then return; end if;
  perform set_config('app.queue_sys', '1', true);
  -- các xe khác cùng đoàn trở lại hàng, GIỮ NGUYÊN vị trí cũ
  update driver_status set state = 'cho', order_code = null, assigned_at = null
    where day = d and order_code = oc and state = 'toi_luot' and staff_code <> p_staff;
  update driver_status set state = 'cho', order_code = null, assigned_at = null, queued_at = clock_timestamp()
    where day = d and staff_code = p_staff;
  update orders set driver_codes = null, vehicle_codes = null where code = oc and status = 'Chờ điều xe';
  perform set_config('app.queue_sys', '0', true);
  perform queue_dispatch();
end $$;
grant execute on function queue_pass(text) to authenticated;

-- ======== legacy/sql/10_bai_fanpage.sql ========
-- 10_bai_fanpage.sql — Bài đăng Fanpage: soạn → chờ duyệt → Giám đốc duyệt → tự đăng/đặt lịch lên Facebook
-- Chạy 1 lần trong Supabase SQL Editor. Chạy lại cũng không sao.

create table if not exists fb_posts (
  id bigint generated always as identity primary key,
  title text,
  message text not null default '',
  media_type text not null default 'none' check (media_type in ('none','photo','video')),
  media_url text,
  scheduled_at timestamptz,               -- trống = đăng ngay khi duyệt
  status text not null default 'nhap'
    check (status in ('nhap','cho_duyet','da_len_lich','da_dang','loi','huy')),
  fb_post_id text,
  error text,
  created_by text default my_code(),
  approved_by text,
  approved_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table fb_posts enable row level security;

drop policy if exists fbp_read on fb_posts;
drop policy if exists fbp_insert on fb_posts;
drop policy if exists fbp_update_gd on fb_posts;
drop policy if exists fbp_update_kd on fb_posts;
drop policy if exists fbp_delete on fb_posts;

-- Xem: Giám đốc, Kinh doanh, Điều hành
create policy fbp_read on fb_posts for select to authenticated
  using (my_role() in ('giam_doc','kinh_doanh','dieu_hanh'));

-- Soạn bài: Giám đốc, Kinh doanh (chỉ ở trạng thái nháp / chờ duyệt)
create policy fbp_insert on fb_posts for insert to authenticated
  with check (my_role() in ('giam_doc','kinh_doanh') and status in ('nhap','cho_duyet'));

-- Giám đốc sửa mọi thứ (duyệt = đổi sang da_len_lich/da_dang, do máy chủ /api/fb-publish làm)
create policy fbp_update_gd on fb_posts for update to authenticated
  using (my_role() = 'giam_doc') with check (my_role() = 'giam_doc');

-- Kinh doanh chỉ sửa bài chưa duyệt, và không tự duyệt được
create policy fbp_update_kd on fb_posts for update to authenticated
  using (my_role() = 'kinh_doanh' and status in ('nhap','cho_duyet','loi'))
  with check (my_role() = 'kinh_doanh' and status in ('nhap','cho_duyet'));

-- Xoá: Giám đốc; Kinh doanh chỉ xoá nháp của mình
create policy fbp_delete on fb_posts for delete to authenticated
  using (my_role() = 'giam_doc' or (my_role() = 'kinh_doanh' and status = 'nhap' and created_by = my_code()));

create or replace function fb_posts_touch() returns trigger language plpgsql as $$
begin new.updated_at := now(); return new; end $$;
drop trigger if exists trg_fb_posts_touch on fb_posts;
create trigger trg_fb_posts_touch before update on fb_posts for each row execute function fb_posts_touch();

-- Kho ảnh/video cho bài đăng (công khai để Facebook tải được)
insert into storage.buckets (id, name, public)
values ('fb-media', 'fb-media', true)
on conflict (id) do update set public = true;

drop policy if exists fbm_upload on storage.objects;
drop policy if exists fbm_delete on storage.objects;
create policy fbm_upload on storage.objects for insert to authenticated
  with check (bucket_id = 'fb-media' and my_role() in ('giam_doc','kinh_doanh'));
create policy fbm_delete on storage.objects for delete to authenticated
  using (bucket_id = 'fb-media' and my_role() = 'giam_doc');

-- ======== legacy/sql/11_quy_trinh_dot1.sql ========
-- =====================================================================
-- ĐỢT 1 — CRM THEO QUY TRÌNH VẬN HÀNH (SOP quầy vé, SOP lái xe)
--  • Hóa đơn điện tử cho khách đoàn/HDV: tên công ty, MST, địa chỉ, SĐT
--  • Nhật ký lái xe: kiểm tra xe đầu ca, đổi xe, làm thay ca, khách dọc đường
-- Chạy 1 lần, sau file 09.
-- =====================================================================

-- ---------- Đơn: thông tin xuất hóa đơn + khách dọc đường ----------
alter table orders add column if not exists invoice_company text;
alter table orders add column if not exists invoice_tax_code text;
alter table orders add column if not exists invoice_address text;
alter table orders add column if not exists invoice_phone text;

-- ---------- Nhật ký lái xe trong ngày ----------
create table if not exists driver_events (
  id          bigint generated always as identity primary key,
  day         date not null default (now() at time zone 'Asia/Ho_Chi_Minh')::date,
  at          timestamptz not null default now(),
  staff_code  text not null,
  kind        text not null check (kind in ('kiem_xe','doi_xe','lam_thay','doc_duong')),
  car_code    text,
  ok          boolean,                 -- kiểm tra xe: true = xe ổn, false = báo hỏng
  data        jsonb not null default '{}'::jsonb,
  -- khách dọc đường: cho_duyet/da_duyet/tu_choi · đổi xe, làm thay ca: cho_xac_nhan/da_xac_nhan (Quy chế Điều 7.4)
  status      text check (status in ('cho_duyet','da_duyet','tu_choi','cho_xac_nhan','da_xac_nhan')),
  order_code  text,
  handled_by  text,
  handled_at  timestamptz
);
create index if not exists driver_events_day_idx on driver_events (day, staff_code);

-- Giờ và mã người gửi do MÁY CHỦ ghi; lái xe không sửa được của người khác
create or replace function driver_events_fill() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    new.at := now();
    new.day := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
    if not is_queue_admin() then new.staff_code := my_code(); end if;
    if new.kind = 'doc_duong' then new.status := 'cho_duyet';
    elsif new.kind in ('doi_xe','lam_thay') then new.status := 'cho_xac_nhan';
    else new.status := null; end if;
    new.handled_by := null; new.handled_at := null;
  else
    -- chỉ quầy/điều hành/leader được duyệt khách dọc đường
    if not is_queue_admin() then
      new.status := old.status; new.order_code := old.order_code;
      new.handled_by := old.handled_by; new.handled_at := old.handled_at;
    elsif new.status is distinct from old.status then
      new.handled_by := my_code(); new.handled_at := now();
    end if;
    new.at := old.at; new.day := old.day; new.staff_code := old.staff_code; new.kind := old.kind;
  end if;
  return new;
end $$;
drop trigger if exists driver_events_fill_trg on driver_events;
create trigger driver_events_fill_trg before insert or update on driver_events
  for each row execute function driver_events_fill();

alter table driver_events enable row level security;
drop policy if exists de_read on driver_events;
create policy de_read on driver_events for select to authenticated using (my_role() is not null);
drop policy if exists de_insert on driver_events;
create policy de_insert on driver_events for insert to authenticated
  with check (my_role() is not null and (is_queue_admin() or staff_code = my_code()));
drop policy if exists de_update on driver_events;
create policy de_update on driver_events for update to authenticated
  using (is_queue_admin() or staff_code = my_code())
  with check (is_queue_admin() or staff_code = my_code());
drop policy if exists de_delete on driver_events;
create policy de_delete on driver_events for delete to authenticated using (my_role() = 'giam_doc');
grant select, insert, update, delete on driver_events to authenticated;

do $$ begin
  alter publication supabase_realtime add table driver_events;
exception when duplicate_object then null; end $$;

-- ======== legacy/sql/12_anh_tra_khach.sql ========
-- 12. Ảnh trả khách: lái xe chụp ảnh khách vừa xuống xe khi bấm "ĐÃ TRẢ KHÁCH"
-- Chạy 1 lần trong Supabase → SQL Editor → Run. Chạy lại nhiều lần cũng không sao.

-- Đơn lưu đường dẫn ảnh (đoàn nhiều xe: mỗi lái xe 1 ảnh, cách nhau bằng dấu phẩy)
alter table orders add column if not exists dropoff_photos text;

-- Kho ảnh riêng tư (không công khai), mỗi ảnh tối đa 3 MB
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('tra-khach', 'tra-khach', false, 3145728, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update set public = false, file_size_limit = 3145728,
  allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp'];

-- Nhân viên đã đăng nhập (lái xe, quầy, điều hành...) được tải ảnh lên
drop policy if exists tra_khach_upload on storage.objects;
create policy tra_khach_upload on storage.objects for insert to authenticated
  with check (bucket_id = 'tra-khach' and my_role() is not null);

-- Ban giám đốc, vận hành, kế toán, quầy vé, kinh doanh xem được mọi ảnh; lái xe xem ảnh mình chụp
drop policy if exists tra_khach_read on storage.objects;
create policy tra_khach_read on storage.objects for select to authenticated
  using (bucket_id = 'tra-khach' and (
    my_role() in ('giam_doc', 'dieu_hanh', 'ke_toan', 'ban_ve', 'kinh_doanh') or owner = auth.uid()
  ));

-- ======== legacy/sql/14_phieu_chi.sql ========
-- 14. PHIẾU CHI VẬN HÀNH: lưu lên hệ thống, ghi rõ người nhận tiền và từng món
-- Chạy 1 lần trong Supabase → SQL Editor → Run. Chạy lại nhiều lần cũng không sao.

create table if not exists expenses (
  id            bigint generated always as identity primary key,
  code          text unique not null,                 -- PC-yymmdd-hhmmss
  at            timestamptz not null default now(),   -- giờ MÁY CHỦ
  day           date not null default (now() at time zone 'Asia/Ho_Chi_Minh')::date,
  created_by    text,                                 -- mã NV lập phiếu (máy chủ ghi)
  title         text not null,                        -- nội dung / lý do chi
  category      text,                                 -- Sửa chữa xe / Sạc điện / Văn phòng phẩm / Ăn uống / Khác
  receiver      text not null,                        -- người nhận tiền
  receiver_phone text,
  car_code      text,                                 -- chi cho xe nào (nếu có)
  payment_method text not null default 'Tiền mặt',
  items         jsonb not null default '[]'::jsonb,   -- [{name, qty, unit, price}]
  total         bigint not null default 0,            -- máy chủ tự cộng từ items
  note          text
);
create index if not exists expenses_day_idx on expenses (day);

create or replace function expenses_fill() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    new.at := now();
    new.day := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
    new.created_by := my_code();
  else
    new.at := old.at; new.day := old.day; new.created_by := old.created_by; new.code := old.code;
  end if;
  new.total := coalesce((select sum(round(coalesce((i->>'qty')::numeric, 0) * coalesce((i->>'price')::numeric, 0)))
                         from jsonb_array_elements(new.items) i), 0);
  return new;
end $$;
drop trigger if exists expenses_fill_trg on expenses;
create trigger expenses_fill_trg before insert or update on expenses
  for each row execute function expenses_fill();

alter table expenses enable row level security;
drop policy if exists exp_read on expenses;
create policy exp_read on expenses for select to authenticated
  using (my_role() in ('giam_doc','dieu_hanh','ke_toan','ban_ve','ky_thuat'));
drop policy if exists exp_insert on expenses;
create policy exp_insert on expenses for insert to authenticated
  with check (my_role() in ('giam_doc','dieu_hanh','ke_toan','ban_ve','ky_thuat'));
drop policy if exists exp_update on expenses;
create policy exp_update on expenses for update to authenticated
  using (my_role() in ('giam_doc','ke_toan')) with check (my_role() in ('giam_doc','ke_toan'));
drop policy if exists exp_delete on expenses;
create policy exp_delete on expenses for delete to authenticated using (my_role() = 'giam_doc');
grant select, insert, update, delete on expenses to authenticated;

-- ======== legacy/sql/15_khach_doc_duong_khong_duyet.sql ========
-- 15. KHÁCH DỌC ĐƯỜNG: BỎ BƯỚC QUẦY VÉ DUYỆT (anh Huy yêu cầu 27/11/2026)
-- Lái xe báo khách dọc đường → máy chủ tạo vé ngay cho đúng lái xe + xe đó, xe chạy luôn.
-- Tiền: lái xe thu tiền mặt, về nộp quầy (paid = false cho tới khi quầy bấm "Lái xe đã nộp").
-- Giá vé máy chủ tự lấy từ bảng giá (lái xe không sửa được giá).
-- Chạy 1 lần trong Supabase → SQL Editor → Run. Chạy lại nhiều lần cũng không sao.

create or replace function road_order_create(p_guests int, p_route text, p_note text)
returns text
language plpgsql security definer set search_path = public as $$
declare
  d      date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  me     text := my_code();
  ds     driver_status%rowtype;
  v_price int;
  v_code text;
begin
  if me is null or my_role() <> 'lai_xe' then
    raise exception 'Chỉ lái xe mới báo được khách dọc đường';
  end if;
  select * into ds from driver_status where day = d and staff_code = me;
  if not found or ds.car_code is null then
    raise exception 'Bạn chưa nhận xe hôm nay';
  end if;
  if ds.state = 'dang_chay' then
    raise exception 'Bạn đang có chuyến, trả khách xong mới nhận khách dọc đường';
  end if;
  select price into v_price from routes where code = p_route;
  if v_price is null then raise exception 'Gói không có trong bảng giá'; end if;

  v_code := 'HD-' || to_char(now() at time zone 'Asia/Ho_Chi_Minh', 'YYMMDD-HH24MISS') || floor(random() * 10)::int;

  insert into orders (code, created_by, customer_name, customer_phone, source, route_code, guests,
                      vehicles_needed, pickup, amount, payment_method, paid, status, reconciled,
                      vehicle_codes, started_at, driver_codes, driver_id)
  values (v_code, my_staff_id(), 'Khách dọc đường', '', 'Khách dọc đường', p_route,
          greatest(1, least(7, coalesce(p_guests, 1))), 1,
          'Dọc đường' || case when coalesce(trim(p_note), '') <> '' then ': ' || trim(p_note) else '' end,
          v_price, 'Tiền mặt (lái xe thu)', false, 'Đang chạy', false,
          ds.car_code, now(), me, my_staff_id());

  insert into driver_events (staff_code, kind, car_code, data, status, order_code)
  values (me, 'doc_duong', ds.car_code,
          jsonb_build_object('guests', p_guests, 'route', p_route, 'note', p_note, 'tu_dong', true),
          'da_duyet', v_code);

  update driver_status set state = 'dang_chay', order_code = v_code where day = d and staff_code = me;
  update vehicles set status = 'Đang chạy', location = 'Đang chạy tuyến (' || v_code || ')', updated_at = now()
    where code = ds.car_code;
  return v_code;
end $$;

grant execute on function road_order_create(int, text, text) to authenticated;

-- ======== legacy/sql/16_va_khan_khoa_tien_nhat_ky.sql ========
-- 16. GÓI VÁ KHẨN (27/11/2026) — theo bản đề xuất tái cấu trúc, mục 7
--  (1) Khóa tiền ở MÁY CHỦ: giá vé, bù giờ, hoa hồng CTV do CSDL tính; cột gốc của đơn không sửa được
--  (2) Nhật ký thay đổi do CSDL tự ghi (trước/sau), người dùng không ghi/sửa/xóa được
--  (3) Đóng kho ảnh Fanpage đang để công khai (kho trống, không dùng)
-- Giám đốc + Kế toán vẫn sửa được mọi thứ (mọi lần sửa đều vào nhật ký).
-- Chạy 1 lần trong Supabase → SQL Editor → Run. Chạy lại nhiều lần cũng không sao.

-- ============ (1) KHÓA TIỀN TRÊN BẢNG ĐƠN ============
create or replace function orders_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  r     text := my_role()::text;
  p     int;
  d     int;
  otmin int;
  maxot int;
begin
  if r is null then return new; end if;              -- chạy tay trong SQL Editor / hệ thống

  if tg_op = 'INSERT' then
    -- Giá vé = bảng giá × số xe. Trình duyệt gửi số tiền nào cũng bị thay.
    select price into p from routes where code = new.route_code;
    if p is null then raise exception 'Gói % không có trong bảng giá', new.route_code; end if;
    new.vehicles_needed := greatest(1, coalesce(new.vehicles_needed, 1));
    new.amount          := p * new.vehicles_needed;
    new.overtime_min    := 0;
    new.overtime_amount := 0;
    new.ctv_commission  := 0;
    new.reconciled      := false;
    new.created_at      := now();
    new.created_by      := my_staff_id();
    return new;
  end if;

  -- UPDATE
  if r in ('giam_doc', 'ke_toan') then return new; end if;

  -- Cột gốc: không ai khác được đổi
  new.code := old.code;  new.created_at := old.created_at;  new.created_by := old.created_by;
  new.route_code := old.route_code;  new.vehicles_needed := old.vehicles_needed;
  new.ctv_code := old.ctv_code;  new.source := old.source;
  if old.started_at is not null then new.started_at := old.started_at; end if;

  -- Đã thu tiền: chỉ được chuyển Chưa thu → Đã thu (quầy/điều hành), không được bỏ "đã thu"
  if old.paid then
    new.paid := true;  new.payment_method := old.payment_method;
  elsif new.paid and r = 'lai_xe' then
    new.paid := false; new.payment_method := old.payment_method;
  elsif not new.paid then
    new.payment_method := old.payment_method;
  end if;

  -- Đối soát: chỉ Giám đốc / Kế toán được đánh dấu "đã đối soát"
  if new.reconciled and not old.reconciled then new.reconciled := false; end if;

  -- Hoàn tất chuyến: máy chủ tính trần bù giờ + hoa hồng CTV
  if new.status = 'Hoàn tất' and old.status is distinct from 'Hoàn tất' then
    new.ended_at := now();
    select price, duration_min into p, d from routes where code = old.route_code;
    if d is not null and d > 0 and old.started_at is not null then
      otmin := greatest(0, ceil(extract(epoch from now() - old.started_at) / 60)::int - d);
      maxot := (ceil(p::numeric / d * otmin * old.vehicles_needed / 1000) * 1000)::int;
    else
      otmin := 0; maxot := 0;
    end if;
    -- quầy được miễn/giảm bù giờ, nhưng không được ghi quá mức máy chủ tính
    new.overtime_min    := least(greatest(coalesce(new.overtime_min, 0), 0), otmin);
    new.overtime_amount := least(greatest(coalesce(new.overtime_amount, 0), 0), maxot);
    new.ctv_commission  := case when coalesce(old.ctv_code, '') <> ''
      then old.vehicles_needed * coalesce((select commission_per_car from staff where code = old.ctv_code), 0)
      else 0 end;
  else
    new.overtime_min := old.overtime_min;  new.overtime_amount := old.overtime_amount;
    new.ended_at := old.ended_at;          new.ctv_commission := old.ctv_commission;
  end if;

  -- Tiền đơn = tiền vé gốc + bù giờ (không ai tự gõ số tiền được)
  new.amount := (old.amount - old.overtime_amount) + new.overtime_amount;
  return new;
end $$;

drop trigger if exists orders_guard_trg on orders;
create trigger orders_guard_trg before insert or update on orders
  for each row execute function orders_guard();


-- ============ (2) NHẬT KÝ THAY ĐỔI DO CSDL TỰ GHI ============
create table if not exists change_log (
  id        bigint generated always as identity primary key,
  at        timestamptz not null default now(),
  actor     text,                 -- mã NV (null = chạy tay trong SQL Editor)
  actor_role text,
  tbl       text not null,
  row_key   text,
  op        text not null,        -- INSERT / UPDATE / DELETE
  old_data  jsonb,                -- UPDATE: chỉ các cột bị đổi
  new_data  jsonb
);
create index if not exists change_log_at_idx on change_log (at);
create index if not exists change_log_key_idx on change_log (tbl, row_key);

alter table change_log enable row level security;
drop policy if exists cl_read on change_log;
create policy cl_read on change_log for select to authenticated using (my_role() in ('giam_doc', 'ke_toan'));
revoke insert, update, delete on change_log from authenticated, anon;
grant select on change_log to authenticated;

create or replace function log_change() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  o jsonb := case when tg_op <> 'INSERT' then to_jsonb(old) - 'activation_code' end;
  n jsonb := case when tg_op <> 'DELETE' then to_jsonb(new) - 'activation_code' end;
  k text  := coalesce(n ->> 'code', o ->> 'code', n ->> 'key', o ->> 'key', n ->> 'id', o ->> 'id');
  oc jsonb; nc jsonb;
begin
  if tg_op = 'UPDATE' then
    select jsonb_object_agg(e.key, o -> e.key), jsonb_object_agg(e.key, e.value)
      into oc, nc
      from jsonb_each(n) e where (o -> e.key) is distinct from e.value;
    if oc is null then return null; end if;        -- không đổi gì
    o := oc; n := nc;
  end if;
  insert into change_log (actor, actor_role, tbl, row_key, op, old_data, new_data)
  values (my_code(), my_role()::text, tg_table_name, k, tg_op, o, n);
  return null;
end $$;

drop trigger if exists log_orders on orders;
create trigger log_orders after insert or update or delete on orders for each row execute function log_change();
drop trigger if exists log_routes on routes;
create trigger log_routes after insert or update or delete on routes for each row execute function log_change();
drop trigger if exists log_staff on staff;
create trigger log_staff after insert or update or delete on staff for each row execute function log_change();
drop trigger if exists log_settings on app_settings;
create trigger log_settings after insert or update or delete on app_settings for each row execute function log_change();
drop trigger if exists log_expenses on expenses;
create trigger log_expenses after insert or update or delete on expenses for each row execute function log_change();

-- Nhật ký cũ (audit_logs, do giao diện ghi): không ai sửa/xóa được
revoke update, delete on audit_logs from authenticated, anon;


-- ============ (3) ĐÓNG KHO ẢNH FANPAGE (đang trống, không dùng) ============
update storage.buckets set public = false where id = 'fb-media';

-- ======== legacy/sql/17_sua_loi_ra_soat_ai.sql ========
-- 17. SỬA LỖI THEO BẢN RÀ SOÁT (27/11/2026)
--  (#1)  Khách dọc đường tự tạo vé bị trigger ép về "chờ duyệt" → quầy thấy chuông, có thể duyệt ra đơn TRÙNG
--  (#11) road_order_create: chặn khi lái xe đang "tới lượt"; mã đơn thêm 3 số ngẫu nhiên
--  (#2)  orders_guard: vá thêm (không gỡ cờ đối soát, không hủy/mở lại đơn đã xong, lái xe không hủy đơn,
--        lái xe không được miễn bù giờ, giờ bắt đầu chạy do máy chủ ghi, lái xe không sửa thông tin khách)
-- Chạy 1 lần trong Supabase → SQL Editor → Run. Chạy lại nhiều lần cũng không sao.

-- ---------- #1 ----------
create or replace function driver_events_fill() returns trigger
language plpgsql security definer set search_path = public as $$
declare auto boolean := coalesce(current_setting('app.road_auto', true), '') = '1';
begin
  if tg_op = 'INSERT' then
    new.at := now();
    new.day := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
    if not is_queue_admin() then new.staff_code := my_code(); end if;
    if new.kind = 'doc_duong' then
      -- vé tự tạo bởi road_order_create (cờ chỉ máy chủ đặt được) → đã có đơn, không chờ duyệt
      if auto then new.status := 'da_duyet'; else new.status := 'cho_duyet'; new.order_code := null; end if;
    elsif new.kind in ('doi_xe','lam_thay') then new.status := 'cho_xac_nhan';
    else new.status := null; end if;
    new.handled_by := null; new.handled_at := null;
  else
    if not is_queue_admin() then
      new.status := old.status; new.order_code := old.order_code;
      new.handled_by := old.handled_by; new.handled_at := old.handled_at;
    elsif new.status is distinct from old.status then
      new.handled_by := my_code(); new.handled_at := now();
    end if;
    new.at := old.at; new.day := old.day; new.staff_code := old.staff_code; new.kind := old.kind;
  end if;
  return new;
end $$;

-- dọn bản ghi đã lỡ bị ép "chờ duyệt" dù đã có vé
update driver_events set status = 'da_duyet'
  where kind = 'doc_duong' and status = 'cho_duyet' and data ->> 'tu_dong' = 'true';

-- ---------- #11 ----------
create or replace function road_order_create(p_guests int, p_route text, p_note text)
returns text
language plpgsql security definer set search_path = public as $$
declare
  d      date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  me     text := my_code();
  ds     driver_status%rowtype;
  v_price int;
  v_code text;
begin
  if me is null or my_role() <> 'lai_xe' then
    raise exception 'Chỉ lái xe mới báo được khách dọc đường';
  end if;
  select * into ds from driver_status where day = d and staff_code = me for update;
  if not found or ds.car_code is null then
    raise exception 'Bạn chưa nhận xe hôm nay';
  end if;
  if ds.state in ('dang_chay', 'toi_luot') then
    raise exception 'Bạn đang có khách (tới lượt / đang chạy), xong chuyến mới nhận khách dọc đường';
  end if;
  select price into v_price from routes where code = p_route;
  if v_price is null then raise exception 'Gói không có trong bảng giá'; end if;

  v_code := 'HD-' || to_char(now() at time zone 'Asia/Ho_Chi_Minh', 'YYMMDD-HH24MISS')
            || lpad(floor(random() * 1000)::int::text, 3, '0');

  insert into orders (code, created_by, customer_name, customer_phone, source, route_code, guests,
                      vehicles_needed, pickup, amount, payment_method, paid, status, reconciled,
                      vehicle_codes, started_at, driver_codes, driver_id)
  values (v_code, my_staff_id(), 'Khách dọc đường', '', 'Khách dọc đường', p_route,
          greatest(1, least(7, coalesce(p_guests, 1))), 1,
          'Dọc đường' || case when coalesce(trim(p_note), '') <> '' then ': ' || trim(p_note) else '' end,
          v_price, 'Tiền mặt (lái xe thu)', false, 'Đang chạy', false,
          ds.car_code, now(), me, my_staff_id());

  perform set_config('app.road_auto', '1', true);
  insert into driver_events (staff_code, kind, car_code, data, status, order_code)
  values (me, 'doc_duong', ds.car_code,
          jsonb_build_object('guests', p_guests, 'route', p_route, 'note', p_note, 'tu_dong', true),
          'da_duyet', v_code);
  perform set_config('app.road_auto', '', true);

  update driver_status set state = 'dang_chay', order_code = v_code where day = d and staff_code = me;
  update vehicles set status = 'Đang chạy', location = 'Đang chạy tuyến (' || v_code || ')', updated_at = now()
    where code = ds.car_code;
  return v_code;
end $$;
grant execute on function road_order_create(int, text, text) to authenticated;

-- ---------- #2 ----------
create or replace function orders_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  r     text := my_role()::text;
  p     int;
  d     int;
  otmin int;
  maxot int;
  done  boolean;
begin
  if r is null then return new; end if;              -- chạy tay trong SQL Editor / hệ thống

  if tg_op = 'INSERT' then
    select price into p from routes where code = new.route_code;
    if p is null then raise exception 'Gói % không có trong bảng giá', new.route_code; end if;
    new.vehicles_needed := greatest(1, coalesce(new.vehicles_needed, 1));
    new.amount          := p * new.vehicles_needed;
    new.overtime_min    := 0;
    new.overtime_amount := 0;
    new.ctv_commission  := 0;
    new.reconciled      := false;
    new.created_at      := now();
    new.created_by      := my_staff_id();
    if new.started_at is not null then new.started_at := now(); end if;
    return new;
  end if;

  if r in ('giam_doc', 'ke_toan') then return new; end if;

  -- Cột gốc
  new.code := old.code;  new.created_at := old.created_at;  new.created_by := old.created_by;
  new.route_code := old.route_code;  new.vehicles_needed := old.vehicles_needed;
  new.ctv_code := old.ctv_code;  new.source := old.source;
  -- Giờ bắt đầu chạy: máy chủ ghi, không sửa lại được
  if old.started_at is not null then new.started_at := old.started_at;
  elsif new.started_at is not null then new.started_at := now(); end if;
  -- Lái xe không sửa thông tin khách / hóa đơn
  if r = 'lai_xe' then
    new.customer_name := old.customer_name;  new.customer_phone := old.customer_phone;  new.guests := old.guests;
    new.invoice_company := old.invoice_company;  new.invoice_tax_code := old.invoice_tax_code;
    new.invoice_address := old.invoice_address;  new.invoice_phone := old.invoice_phone;
  end if;

  -- Trạng thái: đơn đã Hoàn tất / Hủy thì không mở lại, không đổi; lái xe không được hủy đơn
  if old.status in ('Hoàn tất', 'Hủy') then new.status := old.status; end if;
  if new.status = 'Hủy' and r = 'lai_xe' then new.status := old.status; end if;

  -- Đã thu tiền
  if old.paid then
    new.paid := true;  new.payment_method := old.payment_method;
  elsif new.paid and r = 'lai_xe' then
    new.paid := false; new.payment_method := old.payment_method;
  elsif not new.paid then
    new.payment_method := old.payment_method;
  end if;

  -- Hoàn tất chuyến: máy chủ tính bù giờ + hoa hồng
  done := new.status = 'Hoàn tất' and old.status is distinct from 'Hoàn tất';
  if done then
    new.ended_at := now();
    select price, duration_min into p, d from routes where code = old.route_code;
    if d is not null and d > 0 and old.started_at is not null then
      otmin := greatest(0, ceil(extract(epoch from now() - old.started_at) / 60)::int - d);
      maxot := (ceil(p::numeric / d * otmin * old.vehicles_needed / 1000) * 1000)::int;
    else
      otmin := 0; maxot := 0;
    end if;
    if r = 'lai_xe' then
      -- lái xe báo trả khách: tính đủ bù giờ, lái xe không tự miễn được (quầy/Giám đốc miễn sau nếu cần)
      new.overtime_min := otmin;  new.overtime_amount := maxot;
    else
      new.overtime_min    := least(greatest(coalesce(new.overtime_min, 0), 0), otmin);
      new.overtime_amount := least(greatest(coalesce(new.overtime_amount, 0), 0), maxot);
    end if;
    new.ctv_commission := case when coalesce(old.ctv_code, '') <> ''
      then old.vehicles_needed * coalesce((select commission_per_car from staff where code = old.ctv_code), 0)
      else 0 end;
  else
    new.overtime_min := old.overtime_min;  new.overtime_amount := old.overtime_amount;
    new.ended_at := old.ended_at;          new.ctv_commission := old.ctv_commission;
  end if;

  new.amount := (old.amount - old.overtime_amount) + new.overtime_amount;

  -- Đối soát: chỉ Giám đốc/Kế toán đổi được; tự bỏ "đã đối soát" khi phát sinh thêm bù giờ
  if done and new.overtime_amount > 0 then new.reconciled := false;
  else new.reconciled := old.reconciled; end if;
  return new;
end $$;

-- ======== legacy/sql/18_quyen_lai_xe_xe_hang_luot.sql ========
-- 18. ĐỢT 2 SỬA LỖI RÀ SOÁT (27/11/2026): siết quyền lái xe / quầy
--  (#5) Lái xe chỉ đọc đơn CỦA MÌNH (so khớp đúng mã, không còn LIKE); không đọc SĐT khách đơn đang chờ
--       → số đơn đang chờ lấy qua hàm queue_waiting_count()
--       Bảng khách hàng chỉ văn phòng/quầy đọc; nhật ký cũ (audit_logs) máy chủ tự ghi người làm
--       Lái xe / quầy chỉ đổi trạng thái, pin, vị trí, tài xế của xe; lái xe không đụng xe người khác đang giữ
--  (#3) Hàng lượt: lái xe không tự sửa số chuyến, không tự nhảy "tới lượt / đang chạy", không tự gán đơn,
--       không chiếm xe người khác đang giữ trong ngày
-- Chạy 1 lần trong Supabase → SQL Editor → Run. Chạy lại nhiều lần cũng không sao.

-- ---------- #5a: đơn ----------
create or replace function my_in_codes(p text) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(my_code() = any(string_to_array(replace(coalesce(p, ''), ' ', ''), ',')), false)
$$;

drop policy if exists read_orders on orders;
create policy read_orders on orders for select using (
  my_role() in ('giam_doc','dieu_hanh','ke_toan','ban_ve','kinh_doanh')
  or driver_id = my_staff_id()
  or (my_role() = 'lai_xe' and my_in_codes(driver_codes))
  or (my_role() = 'ctv' and ctv_code = my_code())
);
drop policy if exists upd_orders on orders;
create policy upd_orders on orders for update using (
  my_role() in ('giam_doc','dieu_hanh','ban_ve','ke_toan')
  or driver_id = my_staff_id()
  or (my_role() = 'lai_xe' and my_in_codes(driver_codes))
);

-- Lái xe cần biết "có khách đang chờ không" (chế độ đông khách) mà không cần xem đơn
create or replace function queue_waiting_count() returns int
language sql stable security definer set search_path = public as $$
  select case when my_role() is null then 0 else
    (select count(*)::int from orders
      where status = 'Chờ điều xe' and driver_codes is null and created_at > now() - interval '1 day') end
$$;
grant execute on function queue_waiting_count() to authenticated;

-- ---------- #5b: bảng khách hàng ----------
drop policy if exists read_customers on customers;
create policy read_customers on customers for select
  using (my_role() in ('giam_doc','dieu_hanh','ke_toan','ban_ve','kinh_doanh'));

-- ---------- #5c: nhật ký cũ: máy chủ tự ghi người làm + giờ ----------
create or replace function audit_fill() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if my_role() is not null then
    new.actor_id := my_staff_id();
    new.at := now();
  end if;
  return new;
end $$;
drop trigger if exists audit_fill_trg on audit_logs;
create trigger audit_fill_trg before insert on audit_logs for each row execute function audit_fill();

-- ---------- #5d: xe ----------
create or replace function vehicles_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare r text := my_role()::text; d date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  if r is null or r in ('giam_doc', 'dieu_hanh', 'ky_thuat') then return new; end if;
  if coalesce(current_setting('app.queue_sys', true), '') = '1' then return new; end if;
  -- lái xe / quầy: chỉ đổi trạng thái, pin, vị trí, tài xế
  new.code := old.code;  new.plate := old.plate;  new.seats := old.seats;
  new.note := old.note;  new.next_maint := old.next_maint;  new.driver_id := old.driver_id;
  new.updated_at := now();
  -- lái xe không được đụng xe người khác đang giữ hôm nay (bỏ qua lặng lẽ, không báo lỗi)
  if r = 'lai_xe' and exists (select 1 from driver_status
       where day = d and car_code = old.code and staff_code <> my_code() and state <> 'tan_ca') then
    return null;
  end if;
  return new;
end $$;
drop trigger if exists vehicles_guard_trg on vehicles;
create trigger vehicles_guard_trg before update on vehicles for each row execute function vehicles_guard();

-- ---------- #3: hàng lượt ----------
create or replace function driver_status_fill() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  adm boolean;
  d   date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  new.updated_at := now();
  -- Các hàm hệ thống (giao khách / chuyển lượt / khách dọc đường) tự đặt, không can thiệp
  if coalesce(current_setting('app.queue_sys', true), '') = '1' then return new; end if;
  adm := is_queue_admin();

  if tg_op = 'INSERT' then
    if not adm then
      new.staff_code := my_code();
      new.day := d;
      if new.state not in ('nghi', 'cho', 'tam_nghi', 'tan_ca') then new.state := 'nghi'; end if;
      new.order_code := null;  new.assigned_at := null;  new.trips := 0;
      if new.car_code is not null and exists (select 1 from driver_status
           where day = d and car_code = new.car_code and staff_code <> new.staff_code and state <> 'tan_ca') then
        raise exception 'Xe % đang do lái xe khác giữ hôm nay', new.car_code;
      end if;
    end if;
    if new.state = 'cho' then new.queued_at := clock_timestamp(); end if;
    return new;
  end if;

  if not adm then
    new.day := old.day;  new.staff_code := old.staff_code;  new.assigned_at := old.assigned_at;
    -- chỉ cho các bước hợp lệ: tới lượt → đón khách; đang chạy → trả khách (nghỉ / vào hàng)
    if old.state = 'toi_luot' and new.state not in ('toi_luot', 'dang_chay') then new.state := old.state; end if;
    if new.state = 'toi_luot' and old.state <> 'toi_luot' then new.state := old.state; end if;
    if new.state = 'dang_chay' and old.state not in ('toi_luot', 'dang_chay') then new.state := old.state; end if;
    if old.state = 'dang_chay' and new.state not in ('dang_chay', 'nghi', 'cho') then new.state := old.state; end if;
    -- đơn đang làm: không tự gán
    if new.state in ('toi_luot', 'dang_chay') then new.order_code := old.order_code; else new.order_code := null; end if;
    -- số chuyến: máy chủ tự +1 khi vừa trả khách
    new.trips := old.trips + case when old.state = 'dang_chay' and new.state in ('nghi', 'cho') then 1 else 0 end;
    -- xe: không đổi khi đang có khách; không lấy xe người khác đang giữ
    if new.car_code is distinct from old.car_code then
      if old.state in ('toi_luot', 'dang_chay') then
        new.car_code := old.car_code;
      elsif new.car_code is not null and exists (select 1 from driver_status
           where day = old.day and car_code = new.car_code and staff_code <> old.staff_code and state <> 'tan_ca') then
        raise exception 'Xe % đang do lái xe khác giữ hôm nay', new.car_code;
      end if;
    end if;
  end if;

  if new.state = 'cho' and old.state is distinct from 'cho' then
    new.queued_at := clock_timestamp();           -- vào hàng = xếp cuối
  elsif new.queued_at is distinct from old.queued_at and not adm then
    new.queued_at := clock_timestamp();           -- lái xe tự "nhường lượt" = xuống cuối
  end if;
  return new;
end $$;

-- road_order_create: bật cờ hệ thống khi cập nhật hàng lượt + xe (sau khi siết quyền ở trên)
create or replace function road_order_create(p_guests int, p_route text, p_note text)
returns text
language plpgsql security definer set search_path = public as $$
declare
  d      date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  me     text := my_code();
  ds     driver_status%rowtype;
  v_price int;
  v_code text;
begin
  if me is null or my_role() <> 'lai_xe' then
    raise exception 'Chỉ lái xe mới báo được khách dọc đường';
  end if;
  select * into ds from driver_status where day = d and staff_code = me for update;
  if not found or ds.car_code is null then
    raise exception 'Bạn chưa nhận xe hôm nay';
  end if;
  if ds.state in ('dang_chay', 'toi_luot') then
    raise exception 'Bạn đang có khách (tới lượt / đang chạy), xong chuyến mới nhận khách dọc đường';
  end if;
  select price into v_price from routes where code = p_route;
  if v_price is null then raise exception 'Gói không có trong bảng giá'; end if;

  v_code := 'HD-' || to_char(now() at time zone 'Asia/Ho_Chi_Minh', 'YYMMDD-HH24MISS')
            || lpad(floor(random() * 1000)::int::text, 3, '0');

  insert into orders (code, created_by, customer_name, customer_phone, source, route_code, guests,
                      vehicles_needed, pickup, amount, payment_method, paid, status, reconciled,
                      vehicle_codes, started_at, driver_codes, driver_id)
  values (v_code, my_staff_id(), 'Khách dọc đường', '', 'Khách dọc đường', p_route,
          greatest(1, least(7, coalesce(p_guests, 1))), 1,
          'Dọc đường' || case when coalesce(trim(p_note), '') <> '' then ': ' || trim(p_note) else '' end,
          v_price, 'Tiền mặt (lái xe thu)', false, 'Đang chạy', false,
          ds.car_code, now(), me, my_staff_id());

  perform set_config('app.road_auto', '1', true);
  insert into driver_events (staff_code, kind, car_code, data, status, order_code)
  values (me, 'doc_duong', ds.car_code,
          jsonb_build_object('guests', p_guests, 'route', p_route, 'note', p_note, 'tu_dong', true),
          'da_duyet', v_code);
  perform set_config('app.road_auto', '', true);

  perform set_config('app.queue_sys', '1', true);
  update driver_status set state = 'dang_chay', order_code = v_code where day = d and staff_code = me;
  update vehicles set status = 'Đang chạy', location = 'Đang chạy tuyến (' || v_code || ')', updated_at = now()
    where code = ds.car_code;
  perform set_config('app.queue_sys', '0', true);
  return v_code;
end $$;
grant execute on function road_order_create(int, text, text) to authenticated;

-- ======== legacy/sql/19_dieu_xe_tuan_tu_hoan_tat_doan.sql ========
-- 19. ĐỢT 3 SỬA LỖI RÀ SOÁT (28/11/2026)
--  (#7)  queue_dispatch chạy TUẦN TỰ (khóa chung) → không nhảy cóc đơn khi 2 quầy bán cùng lúc
--  (#7)  queue_pass: đoàn nhiều xe đã có xe khác đón khách → người nhường rút khỏi đơn (đơn không kẹt tên)
--  (#8)  Máy chủ chặn 1 xe bị giao cho 2 đơn đang chạy (2 quầy bấm cùng lúc)
--  (#8)  Đoàn nhiều xe: xe CUỐI CÙNG trả khách thì máy chủ tự hoàn tất đơn (2 lái xe bấm cùng giây không kẹt)
--  (#12) Phiếu chi: số lượng / đơn giá âm bị đưa về 0
-- Chạy 1 lần trong Supabase → SQL Editor → Run. Chạy lại nhiều lần cũng không sao.

-- ---------- #7a ----------
create or replace function queue_dispatch() returns int
language plpgsql security definer set search_path = public as $$
declare
  o record; heads text[]; cars text[]; n int; assigned int := 0;
  d date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  if my_role() is null then raise exception 'Không có quyền'; end if;
  perform pg_advisory_xact_lock(hashtext('queue_dispatch'));   -- mỗi lúc chỉ 1 lần giao khách
  perform set_config('app.queue_sys', '1', true);
  for o in
    select code, vehicles_needed from orders
    where status = 'Chờ điều xe' and driver_codes is null and created_at > now() - interval '1 day'
    order by created_at
    for update
  loop
    n := greatest(1, coalesce(o.vehicles_needed, 1));
    select array_agg(q.staff_code order by q.queued_at), array_agg(q.car_code order by q.queued_at)
      into heads, cars
      from (select staff_code, car_code, queued_at from driver_status
            where day = d and state = 'cho' and car_code is not null
            order by queued_at limit n for update) q;
    if heads is null or array_length(heads, 1) < n then exit; end if;
    update driver_status set state = 'toi_luot', order_code = o.code, assigned_at = now()
      where day = d and staff_code = any(heads);
    update orders set driver_codes = array_to_string(heads, ', '), vehicle_codes = array_to_string(cars, ', ')
      where code = o.code;
    assigned := assigned + 1;
  end loop;
  perform set_config('app.queue_sys', '0', true);
  return assigned;
end $$;
grant execute on function queue_dispatch() to authenticated;

-- ---------- #7b ----------
create or replace function queue_pass(p_staff text) returns void
language plpgsql security definer set search_path = public as $$
declare d date := (now() at time zone 'Asia/Ho_Chi_Minh')::date; oc text; mycar text; st text;
begin
  if not (is_queue_admin() or p_staff = my_code()) then raise exception 'Không có quyền'; end if;
  perform pg_advisory_xact_lock(hashtext('queue_dispatch'));
  select order_code, car_code into oc, mycar from driver_status where day = d and staff_code = p_staff and state = 'toi_luot';
  if oc is null then return; end if;
  select status into st from orders where code = oc;
  perform set_config('app.queue_sys', '1', true);
  if st is distinct from 'Chờ điều xe' then
    -- đoàn đã có xe khác đón khách: người nhường rút khỏi đơn, đơn chạy với các xe còn lại
    update orders set
      driver_codes  = nullif(array_to_string(array_remove(string_to_array(replace(coalesce(driver_codes, ''), ' ', ''), ','), p_staff), ', '), ''),
      vehicle_codes = nullif(array_to_string(array_remove(string_to_array(replace(coalesce(vehicle_codes, ''), ' ', ''), ','), mycar), ', '), '')
      where code = oc;
    update driver_status set state = 'cho', order_code = null, assigned_at = null, queued_at = clock_timestamp()
      where day = d and staff_code = p_staff;
    perform set_config('app.queue_sys', '0', true);
    return;
  end if;
  -- các xe khác cùng đoàn trở lại hàng, GIỮ NGUYÊN vị trí cũ
  update driver_status set state = 'cho', order_code = null, assigned_at = null
    where day = d and order_code = oc and state = 'toi_luot' and staff_code <> p_staff;
  update driver_status set state = 'cho', order_code = null, assigned_at = null, queued_at = clock_timestamp()
    where day = d and staff_code = p_staff;
  update orders set driver_codes = null, vehicle_codes = null where code = oc and status = 'Chờ điều xe';
  perform set_config('app.queue_sys', '0', true);
  perform queue_dispatch();
end $$;
grant execute on function queue_pass(text) to authenticated;

-- ---------- #8a: 1 xe không chạy 2 đơn cùng lúc ----------
create or replace function orders_car_check() returns trigger
language plpgsql security definer set search_path = public as $$
declare c text;
begin
  if new.status is distinct from 'Đang chạy' or coalesce(new.vehicle_codes, '') = '' then return new; end if;
  if tg_op = 'UPDATE' and old.status = 'Đang chạy' and old.vehicle_codes is not distinct from new.vehicle_codes then return new; end if;
  foreach c in array string_to_array(replace(new.vehicle_codes, ' ', ''), ',') loop
    continue when c = '';
    perform pg_advisory_xact_lock(hashtext('car:' || c));
    if exists (select 1 from orders o
               where o.code <> new.code and o.status = 'Đang chạy' and o.created_at > now() - interval '1 day'
                 and c = any(string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ','))) then
      raise exception 'Xe % đang chạy đơn khác (vừa được giao), chọn xe khác', c;
    end if;
  end loop;
  return new;
end $$;
drop trigger if exists orders_car_check_trg on orders;
create trigger orders_car_check_trg before insert or update on orders
  for each row execute function orders_car_check();

-- ---------- #8b: xe cuối cùng của đoàn trả khách → máy chủ tự hoàn tất đơn ----------
create or replace function driver_status_after() returns trigger
language plpgsql security definer set search_path = public as $$
declare oc text := old.order_code;
begin
  if old.state = 'dang_chay' and new.state is distinct from 'dang_chay' and oc is not null then
    perform pg_advisory_xact_lock(hashtext('order:' || oc));   -- 2 lái xe bấm cùng lúc: xếp hàng từng người
    if not exists (select 1 from driver_status
                   where day = old.day and order_code = oc and state in ('toi_luot', 'dang_chay')
                     and staff_code <> old.staff_code) then
      update orders set status = 'Hoàn tất' where code = oc and status = 'Đang chạy';
    end if;
  end if;
  return null;
end $$;
drop trigger if exists driver_status_after_trg on driver_status;
create trigger driver_status_after_trg after update on driver_status
  for each row execute function driver_status_after();

-- ---------- #12: phiếu chi không âm ----------
create or replace function expenses_fill() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    new.at := now();
    new.day := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
    new.created_by := my_code();
  else
    new.at := old.at; new.day := old.day; new.created_by := old.created_by; new.code := old.code;
  end if;
  -- số lượng / đơn giá âm → 0 (không tạo được phiếu chi âm làm đẹp lợi nhuận)
  new.items := coalesce((select jsonb_agg(i
      || jsonb_build_object('qty',   greatest(0, coalesce((i->>'qty')::numeric, 0)),
                            'price', greatest(0, coalesce((i->>'price')::numeric, 0))))
      from jsonb_array_elements(new.items) i), '[]'::jsonb);
  new.total := coalesce((select sum(round(coalesce((i->>'qty')::numeric, 0) * coalesce((i->>'price')::numeric, 0)))
                         from jsonb_array_elements(new.items) i), 0);
  return new;
end $$;

-- ======== legacy/sql/20_va_theo_ra_soat_lan2.sql ========
-- 20. SỬA THEO BẢN RÀ SOÁT LẦN 2 (Antigravity, 28/11/2026)
--  (1) Luật chặn trùng xe chạy SAU luật khóa tiền (không lách được bằng cách đổi mã đơn); sắp xếp xe trước khi khóa
--      (không kẹt chéo), chặn 1 đơn ghi 2 lần cùng 1 xe, xét cả đơn đặt từ hôm trước đang chạy
--  (2) Quầy bấm XE VỀ không còn bị mất bù giờ: luật tự hoàn tất đoàn chỉ chạy khi LÁI XE trả khách
--  (3) Lái xe không né bù giờ (giờ bắt đầu luôn do máy chủ ghi; không nhảy thẳng "chờ" → "hoàn tất"),
--      không sửa mã xe / mã lái xe / điểm đón / ghi chú; ảnh trả khách chỉ được THÊM, không xóa
--  (6) Tan ca rồi quay lại: nếu xe đã có người khác nhận thì phải nhận xe lại
--  (7) Nhường lượt khi đoàn đã chạy: không đụng đơn đã xong; người cuối rời đơn thì đơn tự hoàn tất
--  (12) Tổ trưởng thao tác trên CHÍNH mình cũng theo luật như lái xe (số chuyến, xe, giờ xếp hàng)
--  (13) Khách dọc đường: chặn khi đã tan ca, xe bảo trì/ngừng, gói đã tắt
--  (+)  Hàm nối ảnh trả khách order_add_dropoff_photo
-- Chạy 1 lần trong Supabase → SQL Editor → Run. Chạy lại nhiều lần cũng không sao.

-- ---------- (1) ----------
create or replace function orders_car_check() returns trigger
language plpgsql security definer set search_path = public as $$
declare c text; cars text[];
begin
  if new.status is distinct from 'Đang chạy' or coalesce(new.vehicle_codes, '') = '' then return new; end if;
  if tg_op = 'UPDATE' and old.status = 'Đang chạy' and old.vehicle_codes is not distinct from new.vehicle_codes then return new; end if;
  cars := array(select x from unnest(string_to_array(replace(new.vehicle_codes, ' ', ''), ',')) x where x <> '');
  if array_length(cars, 1) <> (select count(distinct x) from unnest(cars) x) then
    raise exception 'Một đơn không được ghi 2 lần cùng một xe';
  end if;
  -- khóa theo thứ tự cố định → 2 quầy chọn ngược thứ tự cũng không kẹt chéo
  foreach c in array array(select x from unnest(cars) x order by x) loop
    perform pg_advisory_xact_lock(hashtext('car:' || c));
    if exists (select 1 from orders o
               where o.code <> (case when tg_op = 'UPDATE' then old.code else new.code end)
                 and o.status = 'Đang chạy'
                 and coalesce(o.started_at, o.created_at) > now() - interval '1 day'
                 and c = any(string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ','))) then
      raise exception 'Xe % đang chạy đơn khác (vừa được giao), chọn xe khác', c;
    end if;
  end loop;
  return new;
end $$;
drop trigger if exists orders_car_check_trg on orders;
drop trigger if exists orders_zz_car_check_trg on orders;
-- tên bắt đầu "orders_zz" → chạy SAU orders_guard_trg (Postgres chạy trigger theo thứ tự tên)
create trigger orders_zz_car_check_trg before insert or update on orders
  for each row execute function orders_car_check();

-- ---------- (3) + (2 phần đơn) ----------
create or replace function orders_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  r     text := my_role()::text;
  sys   boolean := coalesce(current_setting('app.queue_sys', true), '') = '1';
  p     int;
  d     int;
  otmin int;
  maxot int;
  done  boolean;
begin
  if r is null then return new; end if;              -- chạy tay trong SQL Editor / hệ thống

  if tg_op = 'INSERT' then
    select price into p from routes where code = new.route_code;
    if p is null then raise exception 'Gói % không có trong bảng giá', new.route_code; end if;
    new.vehicles_needed := greatest(1, coalesce(new.vehicles_needed, 1));
    new.amount          := p * new.vehicles_needed;
    new.overtime_min    := 0;
    new.overtime_amount := 0;
    new.ctv_commission  := 0;
    new.reconciled      := false;
    new.created_at      := now();
    new.created_by      := my_staff_id();
    if new.started_at is not null or new.status = 'Đang chạy' then new.started_at := now(); end if;
    return new;
  end if;

  if r in ('giam_doc', 'ke_toan') then return new; end if;

  -- Cột gốc
  new.code := old.code;  new.created_at := old.created_at;  new.created_by := old.created_by;
  new.route_code := old.route_code;  new.vehicles_needed := old.vehicles_needed;
  new.ctv_code := old.ctv_code;  new.source := old.source;

  -- Lái xe: không sửa thông tin khách / hóa đơn / xe / lái xe / điểm đón / ghi chú
  if r = 'lai_xe' then
    new.customer_name := old.customer_name;  new.customer_phone := old.customer_phone;  new.guests := old.guests;
    new.invoice_company := old.invoice_company;  new.invoice_tax_code := old.invoice_tax_code;
    new.invoice_address := old.invoice_address;  new.invoice_phone := old.invoice_phone;
    new.pickup := old.pickup;  new.counter := old.counter;  new.note := old.note;
    if not sys then
      new.driver_codes := old.driver_codes;  new.vehicle_codes := old.vehicle_codes;  new.driver_id := old.driver_id;
    end if;
    -- ảnh trả khách: chỉ được nối thêm khi đơn đang chạy
    if new.dropoff_photos is distinct from old.dropoff_photos then
      if old.status <> 'Đang chạy' or (coalesce(old.dropoff_photos, '') <> ''
           and left(coalesce(new.dropoff_photos, ''), length(old.dropoff_photos)) <> old.dropoff_photos) then
        new.dropoff_photos := old.dropoff_photos;
      end if;
    end if;
    -- không nhảy thẳng từ "Chờ điều xe" sang "Hoàn tất"
    if old.status = 'Chờ điều xe' and new.status = 'Hoàn tất' then new.status := old.status; end if;
  end if;

  -- Trạng thái: đơn đã Hoàn tất / Hủy thì không mở lại; lái xe không được hủy đơn
  if old.status in ('Hoàn tất', 'Hủy') then new.status := old.status; end if;
  if new.status = 'Hủy' and r = 'lai_xe' then new.status := old.status; end if;

  -- Giờ bắt đầu chạy: luôn do máy chủ ghi, ghi 1 lần
  if old.started_at is not null then new.started_at := old.started_at;
  elsif new.started_at is not null or (new.status = 'Đang chạy' and old.status is distinct from 'Đang chạy') then
    new.started_at := now();
  end if;

  -- Đã thu tiền
  if old.paid then
    new.paid := true;  new.payment_method := old.payment_method;
  elsif new.paid and r = 'lai_xe' then
    new.paid := false; new.payment_method := old.payment_method;
  elsif not new.paid then
    new.payment_method := old.payment_method;
  end if;

  -- Hoàn tất chuyến: máy chủ tính bù giờ + hoa hồng
  done := new.status = 'Hoàn tất' and old.status is distinct from 'Hoàn tất';
  if done then
    new.ended_at := now();
    select price, duration_min into p, d from routes where code = old.route_code;
    if d is not null and d > 0 and new.started_at is not null then
      otmin := greatest(0, ceil(extract(epoch from now() - new.started_at) / 60)::int - d);
      maxot := (ceil(p::numeric / d * otmin * old.vehicles_needed / 1000) * 1000)::int;
    else
      otmin := 0; maxot := 0;
    end if;
    if r = 'lai_xe' then
      new.overtime_min := otmin;  new.overtime_amount := maxot;     -- lái xe không tự miễn bù giờ
    else
      new.overtime_min    := least(greatest(coalesce(new.overtime_min, 0), 0), otmin);
      new.overtime_amount := least(greatest(coalesce(new.overtime_amount, 0), 0), maxot);
    end if;
    new.ctv_commission := case when coalesce(old.ctv_code, '') <> ''
      then old.vehicles_needed * coalesce((select commission_per_car from staff where code = old.ctv_code), 0)
      else 0 end;
  else
    new.overtime_min := old.overtime_min;  new.overtime_amount := old.overtime_amount;
    new.ended_at := old.ended_at;          new.ctv_commission := old.ctv_commission;
  end if;

  new.amount := (old.amount - old.overtime_amount) + new.overtime_amount;

  if done and new.overtime_amount > 0 then new.reconciled := false;
  else new.reconciled := old.reconciled; end if;
  return new;
end $$;

-- ---------- (2) tự hoàn tất đoàn: CHỈ khi lái xe trả khách (quầy bấm XE VỀ tự lo phần đơn) ----------
create or replace function driver_status_after() returns trigger
language plpgsql security definer set search_path = public as $$
declare oc text := old.order_code;
begin
  if my_role() = 'lai_xe' and old.state = 'dang_chay' and new.state is distinct from 'dang_chay' and oc is not null then
    perform pg_advisory_xact_lock(hashtext('order:' || oc));
    if not exists (select 1 from driver_status
                   where day = old.day and order_code = oc and state in ('toi_luot', 'dang_chay')
                     and staff_code <> old.staff_code) then
      update orders set status = 'Hoàn tất' where code = oc and status = 'Đang chạy';
    end if;
  end if;
  return null;
end $$;

-- ---------- (6) + (12) hàng lượt ----------
create or replace function driver_status_fill() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  adm  boolean;
  self boolean;
  d    date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  new.updated_at := now();
  if coalesce(current_setting('app.queue_sys', true), '') = '1' then return new; end if;
  adm := is_queue_admin();

  if tg_op = 'INSERT' then
    self := new.staff_code = my_code() or new.staff_code is null;
    if not adm or self then
      new.staff_code := coalesce(case when adm then new.staff_code end, my_code());
      new.day := d;
      if new.state not in ('nghi', 'cho', 'tam_nghi', 'tan_ca') then new.state := 'nghi'; end if;
      new.order_code := null;  new.assigned_at := null;  new.trips := 0;
      if new.car_code is not null and exists (select 1 from driver_status
           where day = d and car_code = new.car_code and staff_code <> new.staff_code and state <> 'tan_ca') then
        raise exception 'Xe % đang do lái xe khác giữ hôm nay', new.car_code;
      end if;
    end if;
    if new.state = 'cho' then new.queued_at := clock_timestamp(); end if;
    return new;
  end if;

  self := old.staff_code = my_code();
  if not adm or self then      -- lái xe, hoặc tổ trưởng sửa CHÍNH dòng của mình
    new.day := old.day;  new.staff_code := old.staff_code;  new.assigned_at := old.assigned_at;
    if old.state = 'toi_luot' and new.state not in ('toi_luot', 'dang_chay') then new.state := old.state; end if;
    if new.state = 'toi_luot' and old.state <> 'toi_luot' then new.state := old.state; end if;
    if new.state = 'dang_chay' and old.state not in ('toi_luot', 'dang_chay') then new.state := old.state; end if;
    if old.state = 'dang_chay' and new.state not in ('dang_chay', 'nghi', 'cho') then new.state := old.state; end if;
    if new.state in ('toi_luot', 'dang_chay') then new.order_code := old.order_code; else new.order_code := null; end if;
    new.trips := old.trips + case when old.state = 'dang_chay' and new.state in ('nghi', 'cho') then 1 else 0 end;
    if new.car_code is distinct from old.car_code then
      if old.state in ('toi_luot', 'dang_chay') then
        new.car_code := old.car_code;
      elsif new.car_code is not null and exists (select 1 from driver_status
           where day = old.day and car_code = new.car_code and staff_code <> old.staff_code and state <> 'tan_ca') then
        raise exception 'Xe % đang do lái xe khác giữ hôm nay', new.car_code;
      end if;
    end if;
    -- tan ca rồi quay lại: xe đã có người khác nhận → phải nhận xe lại
    if old.state = 'tan_ca' and new.state <> 'tan_ca' and new.car_code is not null and exists (
         select 1 from driver_status where day = old.day and car_code = new.car_code
           and staff_code <> old.staff_code and state <> 'tan_ca') then
      new.car_code := null;
      if new.state = 'cho' then new.state := 'nghi'; end if;
    end if;
    -- giờ xếp hàng luôn là giờ máy chủ
    if new.state = 'cho' and old.state is distinct from 'cho' then new.queued_at := clock_timestamp();
    elsif new.queued_at is distinct from old.queued_at then new.queued_at := clock_timestamp(); end if;
    return new;
  end if;

  -- quầy / điều hành / tổ trưởng sắp xếp người khác
  if new.state = 'cho' and old.state is distinct from 'cho' then new.queued_at := clock_timestamp(); end if;
  return new;
end $$;

-- ---------- (7) nhường lượt ----------
create or replace function queue_pass(p_staff text) returns void
language plpgsql security definer set search_path = public as $$
declare d date := (now() at time zone 'Asia/Ho_Chi_Minh')::date; oc text; mycar text; st text;
begin
  if not (is_queue_admin() or p_staff = my_code()) then raise exception 'Không có quyền'; end if;
  perform pg_advisory_xact_lock(hashtext('queue_dispatch'));
  select order_code, car_code into oc, mycar from driver_status where day = d and staff_code = p_staff and state = 'toi_luot';
  if oc is null then return; end if;
  select status into st from orders where code = oc;
  perform set_config('app.queue_sys', '1', true);
  if st is distinct from 'Chờ điều xe' then
    if st = 'Đang chạy' then
      -- đoàn đã có xe khác đón khách: người nhường rút khỏi đơn
      update orders set
        driver_codes  = nullif(array_to_string(array_remove(string_to_array(replace(coalesce(driver_codes, ''), ' ', ''), ','), p_staff), ', '), ''),
        vehicle_codes = nullif(array_to_string(array_remove(string_to_array(replace(coalesce(vehicle_codes, ''), ' ', ''), ','), mycar), ', '), '')
        where code = oc;
    end if;
    update driver_status set state = 'cho', order_code = null, assigned_at = null, queued_at = clock_timestamp()
      where day = d and staff_code = p_staff;
    -- không còn xe nào của đoàn đang chạy → đơn tự hoàn tất
    if st = 'Đang chạy' and not exists (select 1 from driver_status where day = d and order_code = oc and state in ('toi_luot', 'dang_chay')) then
      perform set_config('app.queue_sys', '0', true);
      update orders set status = 'Hoàn tất' where code = oc and status = 'Đang chạy';
    end if;
    perform set_config('app.queue_sys', '0', true);
    perform queue_dispatch();
    return;
  end if;
  update driver_status set state = 'cho', order_code = null, assigned_at = null
    where day = d and order_code = oc and state = 'toi_luot' and staff_code <> p_staff;
  update driver_status set state = 'cho', order_code = null, assigned_at = null, queued_at = clock_timestamp()
    where day = d and staff_code = p_staff;
  update orders set driver_codes = null, vehicle_codes = null where code = oc and status = 'Chờ điều xe';
  perform set_config('app.queue_sys', '0', true);
  perform queue_dispatch();
end $$;
grant execute on function queue_pass(text) to authenticated;

-- ---------- (13) khách dọc đường ----------
create or replace function road_order_create(p_guests int, p_route text, p_note text)
returns text
language plpgsql security definer set search_path = public as $$
declare
  d      date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  me     text := my_code();
  ds     driver_status%rowtype;
  v_price int;
  v_code text;
begin
  if me is null or my_role() <> 'lai_xe' then
    raise exception 'Chỉ lái xe mới báo được khách dọc đường';
  end if;
  select * into ds from driver_status where day = d and staff_code = me for update;
  if not found or ds.car_code is null then
    raise exception 'Bạn chưa nhận xe hôm nay';
  end if;
  if ds.state in ('dang_chay', 'toi_luot') then
    raise exception 'Bạn đang có khách (tới lượt / đang chạy), xong chuyến mới nhận khách dọc đường';
  end if;
  if ds.state = 'tan_ca' then raise exception 'Bạn đã tan ca'; end if;
  if exists (select 1 from vehicles where code = ds.car_code and status in ('Bảo trì', 'Ngừng')) then
    raise exception 'Xe % đang bảo trì / ngừng chạy', ds.car_code;
  end if;
  select price into v_price from routes where code = p_route and active;
  if v_price is null then raise exception 'Gói không có trong bảng giá'; end if;

  v_code := 'HD-' || to_char(now() at time zone 'Asia/Ho_Chi_Minh', 'YYMMDD-HH24MISS')
            || lpad(floor(random() * 1000)::int::text, 3, '0');

  insert into orders (code, created_by, customer_name, customer_phone, source, route_code, guests,
                      vehicles_needed, pickup, amount, payment_method, paid, status, reconciled,
                      vehicle_codes, started_at, driver_codes, driver_id)
  values (v_code, my_staff_id(), 'Khách dọc đường', '', 'Khách dọc đường', p_route,
          greatest(1, least(7, coalesce(p_guests, 1))), 1,
          'Dọc đường' || case when coalesce(trim(p_note), '') <> '' then ': ' || trim(p_note) else '' end,
          v_price, 'Tiền mặt (lái xe thu)', false, 'Đang chạy', false,
          ds.car_code, now(), me, my_staff_id());

  perform set_config('app.road_auto', '1', true);
  insert into driver_events (staff_code, kind, car_code, data, status, order_code)
  values (me, 'doc_duong', ds.car_code,
          jsonb_build_object('guests', p_guests, 'route', p_route, 'note', p_note, 'tu_dong', true),
          'da_duyet', v_code);
  perform set_config('app.road_auto', '', true);

  perform set_config('app.queue_sys', '1', true);
  update driver_status set state = 'dang_chay', order_code = v_code where day = d and staff_code = me;
  update vehicles set status = 'Đang chạy', location = 'Đang chạy tuyến (' || v_code || ')', updated_at = now()
    where code = ds.car_code;
  perform set_config('app.queue_sys', '0', true);
  return v_code;
end $$;
grant execute on function road_order_create(int, text, text) to authenticated;

-- ---------- (+) nối ảnh trả khách ----------
create or replace function order_add_dropoff_photo(p_code text, p_path text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if my_role() is null then raise exception 'Cần đăng nhập'; end if;
  if p_path !~ '^[A-Za-z0-9._/-]{5,200}$' then raise exception 'Đường dẫn ảnh không hợp lệ'; end if;
  if not exists (select 1 from orders where code = p_code
                   and (my_in_codes(driver_codes) or driver_id = my_staff_id() or is_queue_admin())) then
    raise exception 'Đơn này không phải của bạn';
  end if;
  perform pg_advisory_xact_lock(hashtext('photo:' || p_code));
  update orders set dropoff_photos = concat_ws(',', nullif(dropoff_photos, ''), p_path) where code = p_code;
end $$;
grant execute on function order_add_dropoff_photo(text, text) to authenticated;
