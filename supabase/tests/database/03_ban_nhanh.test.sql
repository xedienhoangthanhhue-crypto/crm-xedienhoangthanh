-- M02 Bán nhanh: RPC sell_order (cho phép + từ chối + bất biến tiền + chống bấm đúp + giao xe).
begin;
-- 0102: quầy phải vào ca mới bán vé; test này không kiểm điều đó (xem test 65)
insert into public.app_settings (key, value) values ('counter_need_checkin', '0') on conflict (key) do update set value = '0';
select no_plan();

insert into public.staff (code, full_name, phone, dept, role, activation_code) values
  ('BN-BV',  'BN Quầy',    '0933000001', 'Bán vé', 'ban_ve', '1'),
  ('BN-LX',  'BN Lái xe',  '0933000002', 'Lái xe', 'lai_xe', '1'),
  ('BN-CTV', 'BN CTV',     '0933000003', 'CTV',    'ctv',    '1');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000c1', 'bv@test.local',  '{"phone":"0933000001","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000c2', 'lx@test.local',  '{"phone":"0933000002","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000c3', 'ctv@test.local', '{"phone":"0933000003","code":"1"}');

-- Đội xe thử riêng: loại các xe seed ra khỏi cuộc thử
update public.vehicles set status = 'Bảo trì';
insert into public.vehicles (code, status, battery) values ('BN1', 'Sẵn sàng', 90), ('BN2', 'Sẵn sàng', 80), ('BN3', 'Sẵn sàng', 70);

-- ================= Quầy bán vé =================
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000c1","role":"authenticated"}', true);
set local role authenticated;
create temp table _r1 as select public.sell_order('11111111-1111-1111-1111-111111111111', 'Sau Điện Thái Hòa', 1, 'T02', 'Tiền mặt') as r;
create temp table _r1b as select public.sell_order('11111111-1111-1111-1111-111111111111', 'Sau Điện Thái Hòa', 1, 'T02', 'Tiền mặt') as r;
reset role;

select ok((select r ->> 'code' ~ '^HD-\d{8}-\d{4}$' from _r1), 'Mã đơn do máy chủ cấp (HD-ddmmyyyy-NNNN)');
select is((select (r ->> 'amount')::int from _r1), (select price from public.routes where code = 'T02'),
  'Số tiền = giá gói × 1 xe (máy chủ tính)');
select is((select r ->> 'status' from _r1), 'Chờ điều xe', 'Bán vé KHÔNG tự chọn xe: đơn Chờ điều xe (quầy chọn ở màn Điều xe)');
select is((select r ->> 'vehicle_codes' from _r1), '', 'Chưa gán xe nào');
select is((select status from public.vehicles where code = 'BN1'), 'Sẵn sàng', 'Xe vẫn Sẵn sàng');
select is((select r ->> 'code' from _r1b), (select r ->> 'code' from _r1), 'Bấm BÁN 2 lần (cùng request_id) → cùng một đơn');
select is((select count(*)::int from public.orders where request_id = '11111111-1111-1111-1111-111111111111'), 1,
  'Bấm BÁN 2 lần → chỉ 1 đơn trong DB');
select is((select created_by from public.orders where code = (select r ->> 'code' from _r1)),
  (select id from public.staff where code = 'BN-BV'), 'Người tạo đơn do máy chủ ghi');

-- 15 khách → 3 xe, tiền = giá × 3, lấy hết xe còn lại
set local role authenticated;
create temp table _r2 as select public.sell_order('22222222-2222-2222-2222-222222222222', 'Cửa Hiển Nhơn', 15, 'T01', 'Chuyển khoản QR',
  'HDV đặt trước', null, 'Trưởng đoàn', '+84 933 000 111', '{"company":"Cty A","tax":"0123456789","address":"Huế"}'::jsonb) as r;
reset role;
select is((select (r ->> 'vehicles')::int from _r2), 3, '15 khách → 3 xe');
select is((select (r ->> 'amount')::int from _r2), (select price * 3 from public.routes where code = 'T01'), 'Tiền = giá × 3 xe');
select is((select customer_phone from public.orders where code = (select r ->> 'code' from _r2)), '0933000111',
  'SĐT chuẩn hoá 84… → 0…');

-- Hết xe: không đủ xe → đơn chờ, KHÔNG xe nào chạy 2 đơn
select is((select r ->> 'status' from _r2), 'Chờ điều xe', 'Chỉ còn 2/3 xe → đơn vào hàng chờ');
select is((select count(*)::int from public.vehicles where status = 'Đang chạy' and code like 'BN%'), 0,
  'Bán vé không giữ xe nào');

-- Từ chối đầu vào sai
set local role authenticated;
select throws_ok($$select public.sell_order(gen_random_uuid(), 'Sau Điện Thái Hòa', 0, 'T02', 'Tiền mặt')$$, 'P0001', 'Số khách phải từ 1 đến 99', 'Từ chối số khách 0');
select throws_ok($$select public.sell_order(gen_random_uuid(), 'Sau Điện Thái Hòa', 100, 'T02', 'Tiền mặt')$$, 'P0001', 'Số khách phải từ 1 đến 99', 'Từ chối 100 khách');
select throws_ok($$select public.sell_order(gen_random_uuid(), 'Sau Điện Thái Hòa', 1, 'KHONG-CO', 'Tiền mặt')$$, 'P0001', null, 'Từ chối gói không tồn tại');
select throws_ok($$select public.sell_order(gen_random_uuid(), 'Sau Điện Thái Hòa', 1, 'T02', 'Tiền mặt', 'CTV')$$, 'P0001', 'Chọn CTV đã giới thiệu khách', 'Nguồn CTV phải chọn CTV');
select throws_ok($$select public.sell_order(gen_random_uuid(), 'Sau Điện Thái Hòa', 1, 'T02', 'Tiền mặt', 'Khách đoàn', null, null, null, '{"company":"A","tax":"123","address":"x"}'::jsonb)$$,
  'P0001', null, 'MST dưới 10 số bị từ chối');
select throws_ok($$select public.sell_order(null, 'Sau Điện Thái Hòa', 1, 'T02', 'Tiền mặt')$$, 'P0001', null, 'Thiếu mã chống bấm đúp bị từ chối');
reset role;

-- Gói ngừng bán
update public.routes set active = false where code = 'T08';
set local role authenticated;
select throws_ok($$select public.sell_order(gen_random_uuid(), 'Sau Điện Thái Hòa', 1, 'T08', 'Tiền mặt')$$, 'P0001', null, 'Gói đã ngừng bán bị từ chối');
reset role;

-- ================= Có hàng lượt: giao cho người đầu hàng =================
-- đơn chờ đời trước (cần 3 xe) đứng trước trong hàng → huỷ để thử đơn mới
update public.orders set status = 'Hủy' where code = (select r ->> 'code' from _r2);
update public.vehicles set status = 'Sẵn sàng' where code = 'BN2';
select set_config('app.queue_sys', '1', true);
insert into public.driver_status (day, staff_code, car_code, state, queued_at)
  values ((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'BN-LX', 'BN2', 'cho', now());
select set_config('app.queue_sys', '0', true);
set local role authenticated;
create temp table _r3 as select public.sell_order('33333333-3333-3333-3333-333333333333', 'Sau Điện Thái Hòa', 2, 'T02', 'Tiền mặt') as r;
reset role;
select is((select r ->> 'driver_codes' from _r3), '', 'Có lái xe sẵn sàng vẫn KHÔNG tự giao — quầy chọn');
select is((select r ->> 'status' from _r3), 'Chờ điều xe', 'Đơn giao theo hàng lượt chờ lái xe nhận (Chờ điều xe)');
select is((select status from public.vehicles where code = 'BN2'), 'Sẵn sàng', 'Giao theo hàng lượt không tự đổi trạng thái xe');

-- ================= Từ chối theo quyền =================
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000c2","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.sell_order(gen_random_uuid(), 'Sau Điện Thái Hòa', 1, 'T02', 'Tiền mặt')$$, '42501', null, 'Lái xe không bán vé được');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000c3","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.sell_order(gen_random_uuid(), 'Sau Điện Thái Hòa', 1, 'T02', 'Tiền mặt')$$, '42501', null, 'CTV không bán vé được');
reset role;
select set_config('request.jwt.claims', '{}', true);
set local role anon;
select throws_ok($$select public.sell_order(gen_random_uuid(), 'Sau Điện Thái Hòa', 1, 'T02', 'Tiền mặt')$$, '42501', null, 'Chưa đăng nhập không gọi được sell_order');
reset role;

select * from finish();
rollback;
