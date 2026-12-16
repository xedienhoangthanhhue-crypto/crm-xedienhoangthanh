-- M05 Lái xe & Hàng lượt: nhận xe, điểm danh (máy chủ kiểm khoảng cách), tới lượt, đón/trả khách (bắt buộc ảnh),
-- đoàn nhiều xe, tạm nghỉ/tan ca, sắp xếp hàng, chống sửa trực tiếp.
begin;
-- 0102: quầy phải vào ca mới bán vé; test này không kiểm điều đó (xem test 65)
insert into public.app_settings (key, value) values ('counter_need_checkin', '0') on conflict (key) do update set value = '0';
select no_plan();
insert into public.app_settings (key, value) values ('driver_need_checkin', '0') on conflict (key) do update set value = '0';
-- mã QR trên vé của một đơn
create function pg_temp.tok(p_code text) returns uuid language sql security definer as $$
  select public_token from public.orders where code = p_code
$$;
-- 0053: ảnh trả khách phải có thật trong kho Storage; bài này dựng sẵn "ảnh đã tải lên" cho từng lái xe
create function pg_temp.obj(p_path text, p_uid uuid) returns void language sql security definer as $$
  insert into storage.objects (bucket_id, name, owner) values ('tra-khach', p_path, p_uid)
$$;
-- 0046 đã thu quyền ghi thẳng; cấp tạm trong bài này để vẫn kiểm được trigger bảo vệ (phòng thủ lớp hai)
grant insert, update, delete on public.orders, public.driver_status to authenticated;

insert into public.staff (code, full_name, phone, dept, role, activation_code) values
  ('HL-L1', 'HL Lái 1',  '0955000001', 'Lái xe', 'lai_xe', '1'),
  ('HL-L2', 'HL Lái 2',  '0955000002', 'Lái xe', 'lai_xe', '1'),
  ('HL-L3', 'HL Lái 3',  '0955000003', 'Lái xe', 'lai_xe', '1'),
  ('HL-BV', 'HL Quầy',   '0955000004', 'Bán vé', 'ban_ve', '1'),
  ('HL-CT', 'HL CTV',    '0955000005', 'CTV',    'ctv',    '1');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000e1', 'l1@test.local', '{"phone":"0955000001","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000e2', 'l2@test.local', '{"phone":"0955000002","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000e3', 'l3@test.local', '{"phone":"0955000003","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000e4', 'bv@test.local', '{"phone":"0955000004","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000e5', 'ct@test.local', '{"phone":"0955000005","code":"1"}');

update public.vehicles set status = 'Bảo trì';
insert into public.app_settings (key, value) values ('depot_check', 'on') on conflict (key) do update set value = 'on';
insert into public.vehicles (code, status, battery) values
  ('HL1', 'Sẵn sàng', 90), ('HL2', 'Sẵn sàng', 80), ('HL3', 'Sẵn sàng', 70), ('HL4', 'Bảo trì', 60);

-- ================= Lái xe 1: nhận xe =================
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e1","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.driver_take_car('HL1', 150, '{"tires":true,"lights":true,"brakes":true,"mirrors":true,"seats":true}'::jsonb)$$,
  'P0001', null, 'Pin 150% → từ chối');
select throws_ok($$select public.driver_take_car('HL4', 80, '{"tires":true,"lights":true,"brakes":true,"mirrors":true,"seats":true}'::jsonb)$$,
  'P0001', null, 'Xe bảo trì không nhận được');
select lives_ok($$select public.driver_take_car('HL1', 80, '{"tires":true,"lights":true,"brakes":true,"mirrors":true,"seats":true}'::jsonb)$$,
  'Kiểm đủ → nhận xe HL1');
-- điểm danh từ xa (~1 km) bị MÁY CHỦ từ chối
select throws_ok($$select public.driver_checkin(16.4783, 107.5777, 10)$$, 'P0001', null, 'Điểm danh cách bãi ~1 km → máy chủ từ chối');
select lives_ok($$select public.driver_checkin(16.4693, 107.5777, 10)$$, 'Điểm danh tại bãi → vào hàng');
reset role;
select is((select state from public.driver_status where staff_code = 'HL-L1' and day = (now() at time zone 'Asia/Ho_Chi_Minh')::date),
  'cho', 'Lái 1 đang chờ lượt');
select is((select battery from public.vehicles where code = 'HL1'), 80, 'Pin xe cập nhật từ lúc nhận xe');

-- ================= Lái xe 2: xe bị giữ, nhận xe khác, vào hàng sau =================
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e2","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.driver_take_car('HL1', 80, '{"tires":true,"lights":true,"brakes":true,"mirrors":true,"seats":true}'::jsonb)$$,
  'P0001', null, 'Xe HL1 đang do Lái 1 giữ → từ chối');
select lives_ok($$select public.driver_take_car('HL2', 70, '{"tires":true,"lights":true,"brakes":true,"mirrors":true,"seats":true}'::jsonb)$$, 'Lái 2 nhận HL2');
select pg_sleep(0.01);
select lives_ok($$select public.driver_checkin(16.4694, 107.5778, 20)$$, 'Lái 2 điểm danh');
create temp table _home2 as select public.driver_home() as h;
reset role;
select is((select h -> 'rows' -> 0 ->> 'staff_code' from _home2), 'HL-L1', 'Hàng: Lái 1 đứng đầu (vào trước)');
select is((select h -> 'rows' -> 1 ->> 'staff_code' from _home2), 'HL-L2', 'Hàng: Lái 2 đứng thứ hai');
select ok(not (select h::text like '%customer_phone%' from _home2), 'driver_home không chứa SĐT khách');

-- ================= Lái xe không sửa trực tiếp được trips/thứ tự (trigger legacy vẫn chặn) =================
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e2","role":"authenticated"}', true);
set local role authenticated;
update public.driver_status set trips = 99, state = 'toi_luot', order_code = 'HD-GIA' where staff_code = 'HL-L2';
reset role;
select is((select trips from public.driver_status where staff_code = 'HL-L2'), 0, 'Sửa trực tiếp trips bị chặn');
select is((select state from public.driver_status where staff_code = 'HL-L2'), 'cho', 'Tự đặt "tới lượt" bị chặn');

-- ================= Quầy bán vé → lái xe tự quét QR nhận chuyến (10/12/2026) =================
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e4","role":"authenticated"}', true);
set local role authenticated;
create temp table _s1 as select public.sell_order('aaaaaaaa-0000-0000-0000-000000000001', 'Sau Điện Thái Hòa', 3, 'T02', 'Tiền mặt') as r;
select is((select state from public.driver_status where staff_code = 'HL-L1'), 'cho', 'Bán vé xong KHÔNG tự giao: Lái 1 vẫn chờ');
select is((select r ->> 'status' from _s1), 'Chờ điều xe', 'Vé chờ lái xe quét');
select is((select jsonb_array_length(r -> 'codes') from _s1), 1, '3 khách → 1 vé');
reset role;

-- Lái 2 chưa nhận chuyến: không trả khách được
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e2","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.driver_dropoff()$$, 'P0001', 'Bạn chưa có chuyến đang chạy', 'Chưa chạy không trả khách được');
reset role;

-- Lái 1 quét QR trên vé → nhận chuyến, bắt đầu tính giờ
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e1","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.driver_start(gen_random_uuid())$$, 'P0001', 'Mã này không phải vé của công ty', 'Mã lạ bị từ chối');
select lives_ok($$select public.driver_start(pg_temp.tok((select r ->> 'code' from _s1)))$$, 'Lái 1 quét vé, nhận chuyến');
select throws_ok($$select public.driver_dropoff()$$, 'P0001', 'Chụp ảnh khách xuống xe trước khi báo đã trả khách', 'Chưa có ảnh → không trả khách được');
reset role;
select is((select status from public.orders where code = (select r ->> 'code' from _s1)), 'Đang chạy', 'Đơn Đang chạy');
select ok((select started_at is not null from public.orders where code = (select r ->> 'code' from _s1)), 'Giờ bắt đầu do máy chủ ghi');
select is((select driver_codes from public.orders where code = (select r ->> 'code' from _s1)), 'HL-L1', 'Máy chủ ghi tên lái xe trên vé');
select is((select vehicle_codes from public.orders where code = (select r ->> 'code' from _s1)), 'HL1', 'Máy chủ ghi số xe trên vé');
select is((select status from public.vehicles where code = 'HL1'), 'Đang chạy', 'Xe Đang chạy');
-- Lái 2 quét lại vé đã có người nhận → từ chối
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e2","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.driver_start(pg_temp.tok((select r ->> 'code' from _s1)))$$, 'P0001', null, 'Vé đã có xe nhận, xe khác không nhận được');
reset role;

-- Ảnh của người khác không tính
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e1","role":"authenticated"}', true);
set local role authenticated;
select pg_temp.obj('2026-12-03/' || (select r ->> 'code' from _s1) || '_HL-L9_101010.jpg', '00000000-0000-0000-0000-0000000000e1');
select throws_ok($$select public.order_add_dropoff_photo((select r ->> 'code' from _s1), '2026-12-03/' || (select r ->> 'code' from _s1) || '_HL-L9_101010.jpg')$$, 'P0001', 'Tên ảnh không khớp đơn và lái xe', 'Ảnh mang tên người khác không gắn được (0053)');
select throws_ok($$select public.driver_dropoff()$$, 'P0001', 'Chụp ảnh khách xuống xe trước khi báo đã trả khách', 'Ảnh mang tên người khác không đủ điều kiện');
select pg_temp.obj('2026-12-03/' || (select r ->> 'code' from _s1) || '_HL-L1_101011.jpg', '00000000-0000-0000-0000-0000000000e1');
select public.order_add_dropoff_photo((select r ->> 'code' from _s1), '2026-12-03/' || (select r ->> 'code' from _s1) || '_HL-L1_101011.jpg');
create temp table _d1 as select public.driver_dropoff() as r;
reset role;
select is((select r ->> 'trips' from _d1), '1', 'Máy chủ +1 chuyến');
select is((select r ->> 'finished' from _d1), 'true', 'Đơn 1 xe: trả khách → Hoàn tất');
select is((select status from public.orders where code = (select r ->> 'code' from _s1)), 'Hoàn tất', 'Đơn Hoàn tất');
select is((select state from public.driver_status where staff_code = 'HL-L1'), 'nghi', 'Không có khách chờ → Lái 1 nghỉ, khỏi tự vào hàng');
select is((select status from public.vehicles where code = 'HL1'), 'Sẵn sàng', 'Xe về Sẵn sàng');
select ok((select location like 'Đang về bãi · trả khách %' from public.vehicles where code = 'HL1'), 'Ghi vị trí đang về bãi');

-- ================= Đoàn 2 xe: xe CUỐI trả khách mới hoàn tất =================
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e3","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.driver_take_car('HL3', 60, '{"tires":true,"lights":true,"brakes":true,"mirrors":true,"seats":true}'::jsonb)$$, 'Lái 3 nhận HL3');
select lives_ok($$select public.driver_checkin(16.4693, 107.5777, 5)$$, 'Lái 3 vào hàng');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e4","role":"authenticated"}', true);
set local role authenticated;
create temp table _s2 as select public.sell_order('aaaaaaaa-0000-0000-0000-000000000002', 'Sau Điện Thái Hòa', 10, 'T02', 'Tiền mặt') as r;
reset role;
-- Mỗi xe một vé: 10 khách → 2 vé (7 + 3), mỗi vé 1 xe, tiền = giá × 1
select is((select jsonb_array_length(r -> 'codes') from _s2), 2, '10 khách → 2 vé');
select is((select count(*)::int from public.orders where group_id is not null and group_size = 2 and group_id = (select group_id from public.orders where code = (select r -> 'codes' ->> 0 from _s2))), 2, 'Hai vé cùng một đoàn');
select is((select string_agg(guests::text, '+' order by group_seq) from public.orders where code in (select jsonb_array_elements_text(r -> 'codes') from _s2)), '7+3', 'Chia 7 + 3 khách');
select is((select max(vehicles_needed) from public.orders where code in (select jsonb_array_elements_text(r -> 'codes') from _s2)), 1, 'Mỗi vé 1 xe');
select is((select sum(amount)::int from public.orders where code in (select jsonb_array_elements_text(r -> 'codes') from _s2)), (select price * 2 from public.routes where code = 'T02'), 'Tổng tiền = giá × 2 xe');

-- Lái 2 quét vé 1, Lái 3 quét vé 2; mỗi xe tính giờ riêng
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e2","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.driver_start(pg_temp.tok((select r -> 'codes' ->> 0 from _s2)))$$, 'Lái 2 quét vé 1');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e3","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.driver_start(pg_temp.tok((select r -> 'codes' ->> 1 from _s2)))$$, 'Lái 3 quét vé 2');
select pg_temp.obj('2026-12-03/' || (select r -> 'codes' ->> 1 from _s2) || '_HL-L3_101012.jpg', '00000000-0000-0000-0000-0000000000e3');
select public.order_add_dropoff_photo((select r -> 'codes' ->> 1 from _s2), '2026-12-03/' || (select r -> 'codes' ->> 1 from _s2) || '_HL-L3_101012.jpg');
create temp table _d3 as select public.driver_dropoff() as r;
reset role;
select is((select r ->> 'finished' from _d3), 'true', 'Xe thứ nhất trả khách: vé của xe đó Hoàn tất');
select is((select status from public.orders where code = (select r -> 'codes' ->> 1 from _s2)), 'Hoàn tất', 'Vé 2 Hoàn tất');
select is((select status from public.orders where code = (select r -> 'codes' ->> 0 from _s2)), 'Đang chạy', 'Vé 1 vẫn Đang chạy (xe khác còn chở khách)');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e2","role":"authenticated"}', true);
set local role authenticated;
select pg_temp.obj('2026-12-03/' || (select r -> 'codes' ->> 0 from _s2) || '_HL-L2_101013.jpg', '00000000-0000-0000-0000-0000000000e2');
select public.order_add_dropoff_photo((select r -> 'codes' ->> 0 from _s2), '2026-12-03/' || (select r -> 'codes' ->> 0 from _s2) || '_HL-L2_101013.jpg');
create temp table _d2 as select public.driver_dropoff() as r;
reset role;
select is((select r ->> 'finished' from _d2), 'true', 'Xe còn lại trả khách → vé 1 Hoàn tất');
select is((select count(*)::int from public.orders where status = 'Hoàn tất' and code in (select jsonb_array_elements_text(r -> 'codes') from _s2)), 2, 'Số chuyến: 2 xe = 2 vé Hoàn tất');

-- ================= Tạm nghỉ / tan ca =================
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e2","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.driver_set_state('tam_nghi')$$, 'Tạm nghỉ khi rảnh');
select lives_ok($$select public.driver_set_state('tan_ca')$$, 'Tan ca');
select throws_ok($$select public.driver_checkin(16.4693, 107.5777)$$, 'P0001', 'Bạn đã tan ca, bấm Quay lại ca trước', 'Tan ca rồi không điểm danh thẳng được');
reset role;
select is((select status from public.vehicles where code = 'HL2'), 'Đang sạc', 'Tan ca → xe Đang sạc');
-- xe HL2 có người khác nhận trong lúc Lái 2 đã tan ca
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e1","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.driver_take_car('HL2', 90, '{"tires":true,"lights":true,"brakes":true,"mirrors":true,"seats":true}'::jsonb, 'Xe cũ hết pin')$$,
  'Lái 1 đổi sang xe HL2 (lý do ghi nhận)');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e2","role":"authenticated"}', true);
set local role authenticated;
select is((select (public.driver_set_state('nghi') ->> 'car_lost')::boolean), true, 'Quay lại sau tan ca: xe đã có người nhận → phải nhận xe lại');
reset role;

-- ================= Sắp xếp hàng (quầy) =================
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e3","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.driver_checkin(16.4693, 107.5777)$$, 'Lái 3 vào hàng lại');
select throws_ok($$select public.queue_reorder('HL-L3', 'up')$$, '42501', null, 'Lái xe không có quyền sắp xếp hàng');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e1","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.driver_checkin(16.4693, 107.5777)$$, 'Lái 1 vào hàng (sau Lái 3)');
reset role;
select is((select staff_code from public.driver_status where state = 'cho' order by queued_at limit 1), 'HL-L3', 'Lái 3 đứng đầu');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e4","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.queue_reorder('HL-L1', 'up')$$, 'Quầy đẩy Lái 1 lên 1 bậc');
reset role;
select is((select staff_code from public.driver_status where state = 'cho' order by queued_at limit 1), 'HL-L1', 'Lái 1 lên đầu hàng');
select is((select count(*)::int from public.change_log where tbl = 'driver_status' and op = 'REORDER'), 1, 'Sắp xếp được ghi nhật ký');

-- ================= Nhường / chuyển lượt có kiểm quyền =================
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e3","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.driver_pass()$$,'Lái xe tự nhường lượt (không tới lượt thì không đổi gì)');
select throws_ok($$select public.driver_pass('HL-L1')$$, '42501', null, 'Lái xe không chuyển lượt của người khác');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e4","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.driver_pass('HL-L1')$$,'Quầy chuyển lượt người khác');
reset role;
select is((select count(*)::int from public.change_log where tbl = 'driver_status' and op = 'PASS'), 2, 'Nhường / chuyển lượt được ghi nhật ký');

-- ================= CTV không dùng được =================
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e5","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.driver_home()$$, '42501', null, 'CTV không đọc được màn lái xe');
select throws_ok($$select public.driver_checkin(16.4693, 107.5777)$$, '42501', null, 'CTV không điểm danh được');
select throws_ok($$select public.driver_pass()$$, '42501', null, 'CTV không nhường lượt được');
reset role;

select * from finish();
rollback;
