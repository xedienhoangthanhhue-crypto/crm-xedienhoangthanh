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
