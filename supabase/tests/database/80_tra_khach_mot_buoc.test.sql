-- 0135: ảnh trả khách và đóng chuyến là MỘT giao dịch, gửi lại không đóng hai lần.
begin;
select no_plan();
insert into public.app_settings (key, value) values ('driver_need_checkin', '0') on conflict (key) do update set value = '0';

insert into public.staff (code, full_name, phone, dept, role, activation_code) values
  ('MB-L1', 'MB Lái 1', '0961000001', 'Lái xe', 'lai_xe', '1'),
  ('MB-L2', 'MB Lái 2', '0961000002', 'Lái xe', 'lai_xe', '1'),
  ('MB-BV', 'MB Quầy', '0961000003', 'Bán vé', 'ban_ve', '1');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000bb01', 'l1@mb.local', '{"phone":"0961000001","code":"1"}'),
  ('00000000-0000-0000-0000-00000000bb02', 'l2@mb.local', '{"phone":"0961000002","code":"1"}'),
  ('00000000-0000-0000-0000-00000000bb03', 'bv@mb.local', '{"phone":"0961000003","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('MB1', 'Gói thử 60 phút', 'Nhóm 1', 60, 400000);
insert into public.vehicles (code, status, battery) values ('MBV1', 'Đang chạy', 90), ('MBV2', 'Đang chạy', 90);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, customer_phone, paid, started_at, vehicle_codes, driver_codes) values
  ('HD-990135-0001', 'MB1', 2, 1, 400000, 'Đang chạy', 'Khách A', '0905000111', true, now() - interval '38 minutes', 'MBV1', 'MB-L1'),
  ('HD-990135-0002', 'MB1', 2, 1, 400000, 'Đang chạy', 'Khách B', '0905000222', true, now() - interval '80 minutes', 'MBV2', 'MB-L2');
select set_config('app.queue_sys', '1', true);
insert into public.driver_status (day, staff_code, car_code, state, order_code, queued_at) values
  ((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'MB-L1', 'MBV1', 'dang_chay', 'HD-990135-0001', now() - interval '3 hours'),
  ((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'MB-L2', 'MBV2', 'dang_chay', 'HD-990135-0002', now() - interval '3 hours');
select set_config('app.queue_sys', '0', true);
insert into storage.objects (bucket_id, name, owner) values
  ('tra-khach', '2026-12-27/HD-990135-0001_MB-L1_154710.jpg', '00000000-0000-0000-0000-00000000bb01'),
  ('tra-khach', '2026-12-27/HD-990135-0002_MB-L2_154710.jpg', '00000000-0000-0000-0000-00000000bb02');

-- người không được phép
set local role anon;
select throws_ok($$select public.driver_finish_trip('HD-990135-0001', '2026-12-27/HD-990135-0001_MB-L1_154710.jpg', 'Thái Hòa')$$, '42501', null, 'Khách chưa đăng nhập bị chặn');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000bb03","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.driver_finish_trip('HD-990135-0001', '2026-12-27/HD-990135-0001_MB-L1_154710.jpg', 'Thái Hòa')$$, '42501', null, 'Quầy không có quyền báo trả khách thay lái xe');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000bb02","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.driver_finish_trip('HD-990135-0001', '2026-12-27/HD-990135-0001_MB-L1_154710.jpg', 'Thái Hòa')$$, 'P0001', 'Đơn này không phải của bạn', 'Lái xe khác không đóng hộ được');
reset role;

-- ảnh không có thật: không ghi gì, chuyến vẫn chạy
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000bb01","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.driver_finish_trip('HD-990135-0001', '2026-12-27/HD-990135-0001_MB-L1_000000.jpg', 'Thái Hòa')$$, 'P0001', null, 'Ảnh không có trong kho thì không đóng chuyến');
reset role;
select is((select status || '/' || coalesce(dropoff_photos, 'trống') from public.orders where code = 'HD-990135-0001'), 'Đang chạy/trống', 'Bị từ chối thì đơn giữ nguyên');

-- một lần gọi: gắn ảnh + đóng chuyến
set local role authenticated;
select is((select public.driver_finish_trip('HD-990135-0001', '2026-12-27/HD-990135-0001_MB-L1_154710.jpg', 'Thái Hòa') ->> 'finished'), 'true', 'Gửi ảnh là đóng chuyến luôn');
reset role;
select ok((select status = 'Hoàn tất' and dropoff_at = ended_at and dropoff_place = 'Thái Hòa' and overtime_min = 0 and amount = 400000
             from public.orders where code = 'HD-990135-0001'), 'Giờ ảnh trùng giờ trả, đi 38 phút không bị tính trễ');
select ok((select state in ('nghi', 'cho') and order_code is null and trips = 1 from public.driver_status where staff_code = 'MB-L1'), 'Lái xe được trả về bến, tính 1 chuyến');
select is((select status from public.vehicles where code = 'MBV1'), 'Sẵn sàng', 'Xe được nhả');

-- mạng yếu, máy gửi lại đúng ảnh đó
set local role authenticated;
select is((select public.driver_finish_trip('HD-990135-0001', '2026-12-27/HD-990135-0001_MB-L1_154710.jpg', 'Thái Hòa') ->> 'finished'), 'true', 'Gửi lại lần hai vẫn báo đã xong');
select throws_ok($$select public.driver_finish_trip('HD-990135-0001', '2026-12-27/HD-990135-0001_MB-L1_161433.jpg', 'Thái Hòa')$$, 'P0001', null, 'Chuyến đã đóng thì không nhận ảnh mới');
reset role;
select is((select trips from public.driver_status where staff_code = 'MB-L1'), 1, 'Gửi lại không cộng thêm chuyến');
select is((select dropoff_photos from public.orders where code = 'HD-990135-0001'), '2026-12-27/HD-990135-0001_MB-L1_154710.jpg', 'Gửi lại không nhân đôi ảnh');

-- trễ thật vẫn tính đủ
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000bb02","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.driver_finish_trip('HD-990135-0002', '2026-12-27/HD-990135-0002_MB-L2_154710.jpg', 'Thái Hòa')$$, 'Chuyến 80 phút đóng được');
reset role;
select ok((select overtime_min between 20 and 21 and overtime_amount > 0 and amount = 400000 + overtime_amount from public.orders where code = 'HD-990135-0002'), 'Trễ thật 20 phút vẫn tính bù giờ như cũ');

select * from finish();
rollback;
