-- Bắt đầu chuyến không quét được vé: chỉ khi quầy cho phép, có lý do (0046).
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
select throws_ok($$select public.driver_pickup()$$, 'P0001', null, 'Không quét, quầy chưa cho phép → không đón được');
select throws_ok($$select public.driver_pickup(gen_random_uuid())$$, 'P0001', 'Mã này không phải vé của công ty', 'Mã lạ bị từ chối');
select throws_ok($$select public.order_allow_start('HD-990108-0001', 'vé rách')$$, '42501', null, 'Lái xe không tự cho phép mình');
select throws_ok($$update public.orders set pickup_skip_reason = 'giả'$$, '42501', null, 'Không ghi thẳng vào đơn được');
reset role;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000302","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.order_allow_start('HD-990108-0001', 'ab')$$, 'P0001', null, 'Lý do quá ngắn bị từ chối');
select lives_ok($$select public.order_allow_start('HD-990108-0001', 'Vé khách bị rách')$$, 'Quầy cho xe chạy kèm lý do');
reset role;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000301","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.driver_pickup()$$, 'Được quầy cho phép thì đón không cần quét');
reset role;
select is((select status from public.orders where code = 'HD-990108-0001'), 'Đang chạy', 'Đơn chuyển Đang chạy');
select ok(exists (select 1 from public.change_log where row_key = 'HD-990108-0001' and op = 'START_NO_SCAN' and actor = 'LD-BV'), 'Nhật ký người cho phép');
select ok(exists (select 1 from public.change_log where row_key = 'HD-990108-0001' and op = 'PICKUP_NO_SCAN' and actor = 'LD-L1'), 'Nhật ký chạy không quét');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000302","role":"authenticated"}', true);
set local role authenticated;
select is((select e ->> 'pickup_skip_reason' from jsonb_array_elements(public.trip_feed() -> 'rows') e where e ->> 'code' = 'HD-990108-0001'),
  'Vé khách bị rách (cho phép: LD Quầy)', 'Bảng tin hiện lý do và người cho phép');
reset role;
select * from finish();
rollback;
