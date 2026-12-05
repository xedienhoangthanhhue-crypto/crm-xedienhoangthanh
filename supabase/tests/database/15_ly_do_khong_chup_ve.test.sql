-- Lái xe không chụp được ảnh vé lúc đón → phải ghi lý do.
begin;
select no_plan();

insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('LD-L1', 'LD Lái 1', '0980000001', 'Lái xe', 'lai_xe', '1', false),
  ('LD-BV', 'LD Quầy', '0980000002', 'Bán vé', 'ban_ve', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000301', 'l1@ld.local', '{"phone":"0980000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000302', 'bv@ld.local', '{"phone":"0980000002","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('LD1', 'Gói A', 'Nhóm 1', 60, 300000);
insert into public.vehicles (code, status, battery) values ('LV1', 'Sẵn sàng', 90);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, paid, vehicle_codes, driver_codes) values
  ('HD-990108-0001', 'LD1', 2, 1, 300000, 'Chờ điều xe', 'Khách A', true, 'LV1', 'LD-L1');
select set_config('app.queue_sys', '1', true);
insert into public.driver_status (day, staff_code, car_code, state, order_code, queued_at) values
  ((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'LD-L1', 'LV1', 'toi_luot', 'HD-990108-0001', now());
select set_config('app.queue_sys', '0', true);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000301","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.driver_pickup()$$, 'P0001', 'Chụp ảnh vé của khách, hoặc ghi lý do không chụp được', 'Không ảnh, không lý do → không đón được');
select throws_ok($$select public.driver_pickup('ab')$$, 'P0001', 'Chụp ảnh vé của khách, hoặc ghi lý do không chụp được', 'Lý do quá ngắn bị từ chối');
select lives_ok($$select public.driver_pickup('Điện thoại hết pin, khách không có vé giấy')$$, 'Có lý do → được báo đã đón');
reset role;
select is((select status from public.orders where code = 'HD-990108-0001'), 'Đang chạy', 'Đơn chuyển Đang chạy');
select is((select pickup_skip_reason from public.orders where code = 'HD-990108-0001'), 'Điện thoại hết pin, khách không có vé giấy', 'Lý do được lưu');
select ok(exists (select 1 from public.change_log where tbl = 'orders' and row_key = 'HD-990108-0001' and op = 'PICKUP_NO_PHOTO' and actor = 'LD-L1'), 'Có nhật ký PICKUP_NO_PHOTO');

-- quầy thấy lý do trên bảng tin; không sửa thẳng được
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000302","role":"authenticated"}', true);
set local role authenticated;
update public.orders set pickup_skip_reason = 'giả' where code = 'HD-990108-0001';
select is((select e ->> 'pickup_skip_reason' from jsonb_array_elements(public.trip_feed() -> 'rows') e where e ->> 'code' = 'HD-990108-0001'),
  'Điện thoại hết pin, khách không có vé giấy', 'Bảng tin hiện lý do; sửa thẳng bị trả về giá trị cũ');
reset role;
select * from finish();
rollback;
