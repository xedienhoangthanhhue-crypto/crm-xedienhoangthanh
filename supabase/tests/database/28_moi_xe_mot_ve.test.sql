-- 10/12/2026: mỗi xe một vé, lái xe tự quét QR nhận chuyến; quyền + từ chối của các hàm mới.
begin;
-- 0102: quầy phải vào ca mới bán vé; test này không kiểm điều đó (xem test 65)
insert into public.app_settings (key, value) values ('counter_need_checkin', '0') on conflict (key) do update set value = '0';
select no_plan();
insert into public.app_settings (key, value) values ('driver_need_checkin', '0') on conflict (key) do update set value = '0';
grant insert, update, delete on public.orders, public.driver_status to authenticated;
-- mã QR trên vé của một đơn (lái xe không đọc được đơn đang chờ qua RLS)
create function pg_temp.tok(p_code text) returns uuid language sql security definer as $$
  select public_token from public.orders where code = p_code
$$;

insert into public.staff (code, full_name, phone, dept, role, activation_code) values
  ('MX-L1', 'MX Lái 1', '0956000001', 'Lái xe', 'lai_xe', '1'),
  ('MX-L2', 'MX Lái 2', '0956000002', 'Lái xe', 'lai_xe', '1'),
  ('MX-BV', 'MX Quầy',  '0956000003', 'Bán vé', 'ban_ve', '1'),
  ('MX-KT', 'MX Kế toán', '0956000004', 'Kế toán', 'ke_toan', '1');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000f1', 'l1@mx.local', '{"phone":"0956000001","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000f2', 'l2@mx.local', '{"phone":"0956000002","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000f3', 'bv@mx.local', '{"phone":"0956000003","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000f4', 'kt@mx.local', '{"phone":"0956000004","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('MX1', 'Gói MX', 'Nhóm 1', 60, 300000);
insert into public.vehicles (code, status, battery) values ('MXV1', 'Sẵn sàng', 90), ('MXV2', 'Sẵn sàng', 90);

-- Quầy bán 15 khách → 3 vé: 7 + 7 + 1
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000f3","role":"authenticated"}', true);
set local role authenticated;
create temp table _s as select public.sell_order('bbbbbbbb-0000-0000-0000-000000000001', 'Sau Điện Thái Hòa', 15, 'MX1', 'Tiền mặt', 'Khách tự đến', null, 'Khách MX', '0911222333') as r;
create temp table _dup as select public.sell_order('bbbbbbbb-0000-0000-0000-000000000001', 'Sau Điện Thái Hòa', 15, 'MX1', 'Tiền mặt') as r;
reset role;
select is((select jsonb_array_length(r -> 'codes') from _s), 3, '15 khách → 3 vé');
select is((select string_agg(guests::text, '+' order by group_seq) from public.orders where code in (select jsonb_array_elements_text(r -> 'codes') from _s)), '7+7+1', 'Chia 7 + 7 + 1');
select is((select sum(amount)::int from public.orders where code in (select jsonb_array_elements_text(r -> 'codes') from _s)), 900000, 'Tiền = 300.000 × 3 xe');
select is((select r ->> 'duplicate' from _dup), 'true', 'Bấm đúp trả lại đúng đoàn vừa bán');
select is((select jsonb_array_length(r -> 'codes') from _dup), 3, 'Bấm đúp vẫn thấy đủ 3 vé');
select is((select count(*)::int from public.orders where customer_name = 'Khách MX'), 3, 'Bấm đúp không sinh thêm vé');
select is((select count(distinct customer_phone)::int from public.orders where customer_name = 'Khách MX'), 1, 'Cả đoàn cùng một SĐT');

-- Quầy không phải lái xe: không nhận chuyến
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000f3","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.driver_start(gen_random_uuid())$$, '42501', null, 'Quầy không nhận chuyến được');
select throws_ok($$select public.driver_waiting_phone('x')$$, '42501', null, 'Quầy không xem SĐT qua đường lái xe');
select throws_ok($$select public.driver_trip_report(current_date, current_date)$$, '42501', null, 'Quầy không xem số chuyến tính lương');
reset role;

-- Lái xe chưa vào ca: không quét được
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000f1","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.driver_start(pg_temp.tok((select r ->> 'code' from _s)))$$, 'P0001', null, 'Chưa vào ca / chưa nhận xe thì không nhận chuyến');
select throws_ok($$select public.order_start_manual((select r ->> 'code' from _s), 'MX-L1', 'vé rách')$$, '42501', null, 'Lái xe không tự cho mình chạy');
select lives_ok($$select public.driver_take_car('MXV1', 80, '{"tires":true,"lights":true,"brakes":true,"mirrors":true,"seats":true}'::jsonb)$$, 'Lái 1 nhận xe');
create temp table _w as select public.driver_waiting() as w;
select ok((select jsonb_array_length(w -> 'rows') >= 3 from _w), 'Lái xe thấy khách chờ');
select ok((select w::text like '%0911222333%' from _w) is false, 'Danh sách chờ không chứa SĐT đầy đủ');
select ok((select w::text like '%091****2333%' from _w), 'Danh sách chờ chỉ có SĐT che');
select throws_ok($$select public.driver_waiting_phone((select r ->> 'code' from _s))$$, 'P0001', null, 'Lái xe không xem được số đủ của khách đang chờ');
reset role;

-- Quét QR: nhận chuyến, máy chủ ghi tên + xe + giờ
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000f1","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.driver_start(pg_temp.tok((select r ->> 'code' from _s)))$$, 'Lái 1 quét vé đầu');
select throws_ok($$select public.driver_start(pg_temp.tok((select r -> 'codes' ->> 1 from _s)))$$, 'P0001', null, 'Đang chở khách: chưa nhận thêm vé');
reset role;
select is((select driver_codes || '/' || vehicle_codes || '/' || status from public.orders where code = (select r ->> 'code' from _s)), 'MX-L1/MXV1/Đang chạy', 'Vé ghi lái xe + xe + Đang chạy');
select ok((select started_at is not null and pickup_scanned_at is not null from public.orders where code = (select r ->> 'code' from _s)), 'Giờ bắt đầu và giờ quét do máy chủ ghi');
select is((select status from public.orders where code = (select r -> 'codes' ->> 1 from _s)), 'Chờ điều xe', 'Vé còn lại vẫn chờ xe khác');

-- Quầy cho xe chạy khi không quét được: bắt buộc lý do
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000f3","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.order_start_manual((select r -> 'codes' ->> 1 from _s), 'MX-L2', 'ab')$$, 'P0001', null, 'Lý do quá ngắn bị từ chối');
select throws_ok($$select public.order_start_manual((select r -> 'codes' ->> 1 from _s), 'KHONG-CO', 'vé rách')$$, 'P0001', null, 'Lái xe không tồn tại bị từ chối');
select throws_ok($$select public.order_start_manual((select r -> 'codes' ->> 1 from _s), 'MX-L2', 'vé rách')$$, 'P0001', null, 'Lái xe chưa nhận xe thì không cho chạy');
reset role;

-- Đổi vé không vượt 7 khách
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000f3","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.order_change((select r -> 'codes' ->> 2 from _s), null, 8, 'thêm người', 'Tiền mặt')$$, 'P0001', null, 'Không tăng 1 vé lên quá 7 khách');
reset role;

-- Số chuyến: kế toán xem được
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000f4","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.driver_trip_report(current_date - 1, current_date + 1)$$, 'Kế toán xem số chuyến');
select throws_ok($$select public.driver_trip_report(current_date, current_date + 100)$$, 'P0001', null, 'Khoảng ngày quá dài bị từ chối');
reset role;
select * from finish();
rollback;
