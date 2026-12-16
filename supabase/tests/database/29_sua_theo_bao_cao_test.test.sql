-- 0050: sửa theo báo cáo test tải cao điểm 10/12/2026 — ghi thẳng bị chặn, chốt ca tách cách trả, nhận xe, báo hỏng.
begin;
-- 0102: quầy phải vào ca mới bán vé; test này không kiểm điều đó (xem test 65)
insert into public.app_settings (key, value) values ('counter_need_checkin', '0') on conflict (key) do update set value = '0';
select no_plan();
insert into public.app_settings (key, value) values ('driver_need_checkin', '0') on conflict (key) do update set value = '0';

insert into public.staff (code, full_name, phone, dept, role, activation_code) values
  ('SB-L1', 'SB Lái 1', '0957000001', 'Lái xe', 'lai_xe', '1'),
  ('SB-L2', 'SB Lái 2', '0957000002', 'Lái xe', 'lai_xe', '1'),
  ('SB-BV', 'SB Quầy',  '0957000003', 'Bán vé', 'ban_ve', '1');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000005b1', 'l1@sb.local', '{"phone":"0957000001","code":"1"}'),
  ('00000000-0000-0000-0000-0000000005b2', 'l2@sb.local', '{"phone":"0957000002","code":"1"}'),
  ('00000000-0000-0000-0000-0000000005b3', 'bv@sb.local', '{"phone":"0957000003","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('SB1', 'Gói SB', 'Nhóm 1', 60, 250000);
insert into public.vehicles (code, status, battery) values
  ('SBV1', 'Đang sạc', 40), ('SBV2', 'Đang chạy', 90), ('SBV3', 'Sẵn sàng', 90);

-- ---------- 1. Ghi thẳng phiếu chi / nhật ký lái xe bị chặn ----------
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000005b3","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$insert into public.expenses (code, title, receiver, items) values ('SB-HACK', 'x', 'y', '[]'::jsonb)$$,
  '42501', null, 'Quầy không ghi thẳng phiếu chi qua API');
select throws_ok($$select public.next_order_code()$$, '42501', null, 'Quầy không tự xin mã đơn');
reset role;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000005b1","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$insert into public.driver_events (staff_code, kind, car_code, ok) values ('SB-L1', 'kiem_xe', 'SBV3', true)$$,
  '42501', null, 'Lái xe không ghi thẳng nhật ký');
select throws_ok($$update public.driver_events set ok = false$$, '42501', null, 'Lái xe không sửa thẳng nhật ký');
select throws_ok($$delete from public.expenses$$, '42501', null, 'Lái xe không xoá thẳng phiếu chi');
select throws_ok($$select public.next_order_code()$$, '42501', null, 'Lái xe không tự xin mã đơn');

-- ---------- 2. Nhận xe đang sạc → Sẵn sàng; xe đang chạy không có trong danh sách nhận xe ----------
create temp table _h as select public.driver_home() as r;
select lives_ok($$select public.driver_take_car('SBV1', 40, '{"tires":true,"lights":true,"brakes":true,"mirrors":true,"seats":true}'::jsonb)$$,
  'Nhận xe đang sạc');
select throws_ok($$select public.driver_take_car('SBV2', 90, '{"tires":true,"lights":true,"brakes":true,"mirrors":true,"seats":true}'::jsonb)$$,
  'P0001', 'Xe SBV2 đang chở khách, chọn xe khác', 'Câu báo xe đang chạy không lặp chữ "đang"');
reset role;
select ok(not ((select r -> 'cars' from _h) ? 'SBV2'), 'Danh sách nhận xe bỏ xe đang chạy');
select ok((select r -> 'cars' from _h) ? 'SBV3', 'Danh sách nhận xe có xe sẵn sàng');
select is((select status from public.vehicles where code = 'SBV1'), 'Sẵn sàng', 'Xe đang sạc có người nhận → Sẵn sàng');

-- Đổi xe: xe cũ không còn ghi tên lái xe
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000005b1","role":"authenticated"}', true);
set local role authenticated;
select public.driver_take_car('SBV3', 90, '{"tires":true,"lights":true,"brakes":true,"mirrors":true,"seats":true}'::jsonb, 'Xe cũ yếu pin');
reset role;
select is((select driver_id from public.vehicles where code = 'SBV1'), null, 'Đổi xe: xe cũ bỏ tên lái xe');

-- ---------- 3. Báo hỏng: rời xe, quầy không thấy trong "Cho xe chạy" ----------
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000005b3","role":"authenticated"}', true);
select ok((select r -> 'ready_drivers' from (select public.dispatch_board() as r) b) @> '[{"staff_code":"SB-L1"}]',
  'Trước khi hỏng: lái xe có trong danh sách cho xe chạy');
-- xe chuyển Bảo trì bởi kỹ thuật (không qua lái xe) → lái xe không còn trong danh sách
update public.vehicles set status = 'Bảo trì' where code = 'SBV3';
select ok(not ((select r -> 'ready_drivers' from (select public.dispatch_board() as r) b) @> '[{"staff_code":"SB-L1"}]'),
  'Xe bảo trì: lái xe không hiện ở danh sách cho xe chạy');
update public.vehicles set status = 'Sẵn sàng' where code = 'SBV3';

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000005b1","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.driver_report_fault('phanh kêu to')$$, 'Lái xe báo hỏng');
reset role;
select is((select car_code from public.driver_status where staff_code = 'SB-L1'), null, 'Báo hỏng: lái xe rời xe hỏng');
select is((select driver_id from public.vehicles where code = 'SBV3'), null, 'Xe hỏng không còn ghi tên lái xe');

-- ---------- 4. Chốt ca: tiền thu thêm cộng đúng cách trả ----------
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000005b3","role":"authenticated"}', true);
set local role authenticated;
create temp table _sell as select public.sell_order('cccccccc-0000-0000-0000-000000000050', 'Sau Điện Thái Hòa', 2, 'SB1', 'Tiền mặt') as r;
reset role;
-- đổi gói lên 400.000, khách trả thêm 150.000 bằng chuyển khoản (dựng như order_change ghi)
select set_config('request.jwt.claims', '', true);
update public.orders set amount = 400000 where code = (select r ->> 'code' from _sell);
insert into public.order_adjustments (order_code, by_code, kind, amount, old_amount, new_amount, method, reason, settled)
  values ((select r ->> 'code' from _sell), 'SB-BV', 'thu_them', 150000, 250000, 400000, 'Chuyển khoản QR', 'đổi gói', true);
create temp table _sh as
  select private.shift_expected((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'Sau Điện Thái Hòa') as r;
select is((select (r ->> 'cash_sales')::int from _sh), 250000, 'Chốt ca: tiền mặt chỉ phần bán lúc đầu');
select is((select (r ->> 'transfer_sales')::int from _sh), 150000, 'Chốt ca: phần trả thêm bằng chuyển khoản vào cột chuyển khoản');
select is((select (r ->> 'cash_orders')::int from _sh), 1, 'Chốt ca: vẫn đếm 1 đơn tiền mặt');

-- ---------- 5. Luật bảo mật hàm ----------
select ok((select 'search_path=""' = any (proconfig) from pg_proc where proname = 'orders_guard'),
  'orders_guard: search_path rỗng (AGENTS 11)');
select ok(exists (select 1 from pg_trigger where tgname = 'orders_pulse_ins'), 'Có tín hiệu vé mới cho màn lái xe');
select ok(not has_function_privilege('authenticated', 'private.orders_pulse()', 'execute'),
  'Tài khoản thường không gọi hàm phát tín hiệu');

select * from finish();
rollback;
