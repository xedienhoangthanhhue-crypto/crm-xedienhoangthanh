-- M06 Nhật ký lái xe: báo hỏng, xe sửa xong, làm thay ca, xác nhận, khách dọc đường.
begin;
select no_plan();
insert into public.app_settings (key, value) values ('driver_need_checkin', '0') on conflict (key) do update set value = '0';

insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('NK-L1', 'NK Lái 1', '0966000001', 'Lái xe', 'lai_xe',    '1', false),
  ('NK-L2', 'NK Lái 2', '0966000002', 'Lái xe', 'lai_xe',    '1', false),
  ('NK-TT', 'NK Tổ trưởng', '0966000003', 'Lái xe', 'lai_xe', '1', true),
  ('NK-KT', 'NK Kỹ thuật', '0966000004', 'Kỹ thuật', 'ky_thuat', '1', false),
  ('NK-BV', 'NK Quầy', '0966000005', 'Bán vé', 'ban_ve', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000f1', 'l1@test.local', '{"phone":"0966000001","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000f2', 'l2@test.local', '{"phone":"0966000002","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000f3', 'tt@test.local', '{"phone":"0966000003","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000f4', 'kt@test.local', '{"phone":"0966000004","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000f5', 'bv@test.local', '{"phone":"0966000005","code":"1"}');

update public.vehicles set status = 'Bảo trì';
insert into public.vehicles (code, status, battery) values ('NK1', 'Sẵn sàng', 90), ('NK2', 'Sẵn sàng', 80);

-- Lái 1 nhận xe NK1, Lái 2 nhận NK2
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000f1","role":"authenticated"}', true);
set local role authenticated;
select public.driver_take_car('NK1', 80, '{"tires":true,"lights":true,"brakes":true,"mirrors":true,"seats":true}'::jsonb);
select throws_ok($$select public.driver_report_fault('  ')$$, 'P0001', null, 'Báo hỏng phải có mô tả');
select throws_ok($$select public.driver_cover('NK-L1')$$, 'P0001', 'Chọn người bạn làm thay', 'Không làm thay chính mình');
select lives_ok($$select public.driver_cover('NK-L2')$$, 'Ghi làm thay ca cho Lái 2');
select throws_ok($$select public.driver_cover('NK-L2')$$, 'P0001', null, 'Không ghi trùng làm thay ca');
select throws_ok($$select public.event_confirm(1)$$, '42501', null, 'Lái xe thường không xác nhận được');
reset role;
select is((select status from public.driver_events where kind = 'lam_thay' and staff_code = 'NK-L1'), 'cho_xac_nhan', 'Làm thay ca: Chờ xác nhận');

-- Tổ trưởng xác nhận
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000f3","role":"authenticated"}', true);
set local role authenticated;
create temp table _ev as select * from public.driver_events_today();
select lives_ok($$select public.event_confirm((select id from public.driver_events where kind = 'lam_thay' limit 1))$$, 'Tổ trưởng xác nhận');
select throws_ok($$select public.event_confirm((select id from public.driver_events where kind = 'lam_thay' limit 1))$$, 'P0001', null, 'Xác nhận 2 lần bị từ chối');
reset role;
select ok((select count(*) >= 2 from _ev), 'Tổ trưởng thấy nhật ký của mọi lái xe');
select is((select status from public.driver_events where kind = 'lam_thay'), 'da_xac_nhan', 'Đã xác nhận');
select is((select handled_by from public.driver_events where kind = 'lam_thay'), 'NK-TT', 'Người xác nhận do máy chủ ghi');

-- Lái 1 chỉ thấy nhật ký của mình
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000f1","role":"authenticated"}', true);
set local role authenticated;
select is((select count(distinct staff_code)::int from public.driver_events_today()), 1, 'Lái xe chỉ thấy nhật ký của mình');

-- Khách dọc đường
create temp table _r as select public.driver_road_order(3, 'T02', 'trước Điện Kiến Trung') as r;
reset role;
select ok((select r ->> 'code' ~ '^HD-\d{8}-\d{4}$' from _r), 'Mã đơn dọc đường do máy chủ cấp (cùng định dạng)');
select is((select status from public.orders where code = (select r ->> 'code' from _r)), 'Đang chạy', 'Đơn dọc đường Đang chạy');
select is((select paid from public.orders where code = (select r ->> 'code' from _r)), false, 'Chưa nộp tiền');
select is((select payment_method from public.orders where code = (select r ->> 'code' from _r)), 'Tiền mặt (lái xe thu)', 'Lái xe thu tiền mặt');
select is((select amount from public.orders where code = (select r ->> 'code' from _r)), (select price from public.routes where code = 'T02'), 'Tiền theo bảng giá');
select is((select status from public.driver_events where kind = 'doc_duong'), 'da_duyet', 'Không có bước chờ duyệt ở quầy');
select is((select state from public.driver_status where staff_code = 'NK-L1'), 'dang_chay', 'Lái xe chuyển Đang chạy');
select is((select count(*)::int from public.orders where customer_name = 'Khách dọc đường'), 1, 'Chỉ 1 đơn (không trùng)');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000f1","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.driver_road_order(2, 'T02')$$, 'P0001', null, 'Đang chạy thì không nhận thêm khách dọc đường');
select throws_ok($$select public.driver_report_fault('lốp xẹp')$$, 'P0001', null, 'Đang có khách thì không báo hỏng');
reset role;

-- Lái 2: báo hỏng khi đang chờ lượt
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000f2","role":"authenticated"}', true);
set local role authenticated;
select public.driver_take_car('NK2', 70, '{"tires":true,"lights":true,"brakes":true,"mirrors":true,"seats":true}'::jsonb);
select public.driver_checkin(16.4693, 107.5777, 5);
select lives_ok($$select public.driver_report_fault('lốp sau xẹp, đèn trái không sáng')$$, 'Lái 2 báo hỏng xe đang giữ');
select throws_ok($$select public.driver_road_order(2, 'T02')$$, 'P0001', null, 'Xe bảo trì không nhận khách dọc đường');
reset role;
select is((select status from public.vehicles where code = 'NK2'), 'Bảo trì', 'Xe báo hỏng → Bảo trì');
select is((select state from public.driver_status where staff_code = 'NK-L2'), 'nghi', 'Rời hàng khi xe hỏng');
select is((select car_code from public.driver_status where staff_code = 'NK-L2'), null, '0050: Báo hỏng là rời xe hỏng, phải nhận xe khác');
select is((select ok from public.driver_events where staff_code = 'NK-L2' and kind = 'kiem_xe' order by id desc limit 1), false, 'Ghi nhật ký báo hỏng');

-- Kỹ thuật báo sửa xong; lái xe thì không
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000f2","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.vehicle_mark_ready('NK2')$$, '42501', null, 'Lái xe không tự báo sửa xong');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000f4","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.vehicle_mark_ready('NK2')$$, 'Kỹ thuật báo sửa xong');
select throws_ok($$select public.vehicle_mark_ready('NK2')$$, 'P0001', null, 'Xe đã sẵn sàng thì không báo lại');
reset role;
select is((select status from public.vehicles where code = 'NK2'), 'Sẵn sàng', 'Xe về Sẵn sàng');

-- Quầy bán vé không dùng được RPC lái xe
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000f5","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.driver_road_order(2, 'T02')$$, '42501', null, 'Quầy không tạo khách dọc đường thay lái xe');
select throws_ok($$select public.driver_report_fault('x y z')$$, '42501', null, 'Quầy không báo hỏng thay lái xe');
reset role;

-- Công tắc kiểm tra vị trí: TẮT thì điểm danh ở xa vẫn được; BẬT lại thì bị chặn
insert into public.app_settings (key, value) values ('depot_check', 'off') on conflict (key) do update set value = 'off';
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000f2","role":"authenticated"}', true);
set local role authenticated;
select public.driver_take_car('NK2', 80, '{"tires":true,"lights":true,"brakes":true,"mirrors":true,"seats":true}'::jsonb);
select lives_ok($$select public.driver_checkin(null, null)$$, 'Tắt kiểm tra vị trí: điểm danh không cần toạ độ');
reset role;
select is((select state from public.driver_status where staff_code = 'NK-L2'), 'cho', 'Đã vào hàng khi tắt kiểm tra vị trí');
update public.app_settings set value = 'on' where key = 'depot_check';
update public.driver_status set state = 'nghi' where staff_code = 'NK-L2';
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000f2","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.driver_checkin(16.4783, 107.5777, 10)$$, 'P0001', null, 'Bật lại kiểm tra: cách ~1 km bị từ chối');
reset role;

select * from finish();
rollback;
