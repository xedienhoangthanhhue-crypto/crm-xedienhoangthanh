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
