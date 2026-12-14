-- Điểm trả, cảnh báo trùng khách, đơn hủy lúc lái xe đang ra đón.
begin;
select no_plan();
-- 0046 đã thu quyền ghi thẳng; cấp tạm trong bài này để vẫn kiểm được trigger bảo vệ (phòng thủ lớp hai)
grant insert, update, delete on public.orders, public.driver_status to authenticated;

insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('PL-L1', 'PL Lái 1', '0960000001', 'Lái xe', 'lai_xe', '1', false),
  ('PL-L2', 'PL Lái 2', '0960000002', 'Lái xe', 'lai_xe', '1', false),
  ('PL-BV', 'PL Quầy', '0960000003', 'Bán vé', 'ban_ve', '1', false),
  ('PL-GD', 'PL Giám đốc', '0960000004', 'Ban giám đốc', 'giam_doc', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000101', 'l1@pl.local', '{"phone":"0960000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000102', 'l2@pl.local', '{"phone":"0960000002","code":"1"}'),
  ('00000000-0000-0000-0000-000000000103', 'bv@pl.local', '{"phone":"0960000003","code":"1"}'),
  ('00000000-0000-0000-0000-000000000104', 'gd@pl.local', '{"phone":"0960000004","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('QT1', 'Gói thử 60 phút', 'Nhóm 1', 60, 300000);
insert into public.vehicles (code, status, battery) values ('PV1', 'Đang chạy', 90), ('PV2', 'Sẵn sàng', 80);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, customer_phone, paid, started_at, vehicle_codes, driver_codes, dropoff_photos) values
  ('HD-990106-0001', 'QT1', 2, 1, 300000, 'Đang chạy', 'Khách A', '0905000111', true, now() - interval '30 minutes', 'PV1', 'PL-L1', 'x/a_PL-L1_1.jpg'),
  ('HD-990106-0002', 'QT1', 2, 1, 300000, 'Chờ điều xe', 'Khách B', '0905000222', true, null, 'PV2', 'PL-L2', null);
select set_config('app.queue_sys', '1', true);
insert into public.driver_status (day, staff_code, car_code, state, order_code, queued_at) values
  ((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'PL-L1', 'PV1', 'dang_chay', 'HD-990106-0001', now() - interval '3 hours'),
  ((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'PL-L2', 'PV2', 'toi_luot', 'HD-990106-0002', now() - interval '2 hours');
select set_config('app.queue_sys', '0', true);

-- 1. điểm trả
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000101","role":"authenticated"}', true);
set local role authenticated;
select is((select jsonb_array_length(public.driver_home() -> 'places')), 5, 'Danh sách điểm trả mặc định có 5 điểm (kèm Nguyễn Hoàng)');
select lives_ok($$select public.driver_dropoff('Chương Đức')$$, 'Lái xe báo trả khách kèm điểm trả');
reset role;
select is((select dropoff_place from public.orders where code = 'HD-990106-0001'), 'Chương Đức', 'Đơn ghi điểm trả');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000103","role":"authenticated"}', true);
set local role authenticated;
update public.orders set dropoff_place = 'Giả mạo' where code = 'HD-990106-0001';
select is((select e ->> 'dropoff_place' from jsonb_array_elements(public.trip_feed() -> 'rows') e where e ->> 'code' = 'HD-990106-0001'),
  'Chương Đức', 'Quầy sửa thẳng điểm trả bị trả về giá trị cũ; bảng tin hiện điểm trả');
reset role;

-- 3. đơn hủy lúc lái xe đang ra đón
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000104","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.order_cancel('HD-990106-0002', 'khách không ra')$$, 'Hủy đơn lái xe đang ra đón');
reset role;
select is((select state from public.driver_status where staff_code = 'PL-L2'), 'cho', 'Lái xe về lại hàng chờ');
select ok((select queued_at < now() - interval '1 hour' from public.driver_status where staff_code = 'PL-L2'), 'Giữ nguyên vị trí cũ trong hàng');
select ok((select notice like '%HD-990106-0002%' from public.driver_status where staff_code = 'PL-L2'), 'Lái xe được báo đơn đã hủy');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000102","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.driver_ack_notice()$$, 'Lái xe đã đọc thông báo');
reset role;
select is((select notice from public.driver_status where staff_code = 'PL-L2'), null, 'Thông báo được xóa');

-- 2. cảnh báo trùng khách
select set_config('request.jwt.claims', '{}', true);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, customer_phone, paid) values
  ('HD-990106-0003', 'QT1', 2, 1, 300000, 'Chờ điều xe', 'Khách C', '0905123101', true),
  ('HD-990106-0004', 'QT1', 2, 1, 300000, 'Hủy', 'Khách D', '0905777888', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000103","role":"authenticated"}', true);
set local role authenticated;
select is((select jsonb_array_length(public.duplicate_check('+84 905 123 101'))), 1, 'Trùng SĐT hôm nay → báo 1 đơn');
select ok((select position('0905' in public.duplicate_check('0905123101')::text) = 0), 'Cảnh báo không lộ số điện thoại');
select is((select jsonb_array_length(public.duplicate_check('0905999999'))), 0, 'Số khác → không báo');
select is((select jsonb_array_length(public.duplicate_check('0905777888'))), 0, 'Đơn đã hủy không tính là trùng');
select is((select jsonb_array_length(public.duplicate_check('123'))), 0, 'Số quá ngắn → bỏ qua');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000101","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.duplicate_check('0905123101')$$, '42501', null, 'Lái xe không kiểm tra trùng khách');
reset role;

select * from finish();
rollback;
