-- 0091: ra ca (điểm danh) của lái xe = tan ca: trả xe về bãi sạc; đang có khách thì chưa ra ca được.
begin;
select no_plan();
insert into public.staff (code, full_name, phone, dept, role, activation_code) values
  ('TC-L1', 'TC Lái 1', '0970000001', 'Lái xe', 'lai_xe', '1'),
  ('TC-L2', 'TC Lái 2', '0970000002', 'Lái xe', 'lai_xe', '1');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000f21', 'l1@tc.local', '{"phone":"0970000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000f22', 'l2@tc.local', '{"phone":"0970000002","code":"1"}');
update public.vehicles set status = 'Bảo trì';
insert into public.vehicles (code, status, battery) values ('TC1', 'Sẵn sàng', 90), ('TC2', 'Sẵn sàng', 90);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000f21","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.attendance_checkin('vao', 16.475690, 107.571145, 20)$$, 'Vào ca');
select is(public.driver_take_car('TC1') ->> 'car', 'TC1', 'Nhận xe TC1');
select lives_ok($$select public.attendance_checkin('ra', 16.475690, 107.571145, 20)$$, 'Ra ca');
reset role;
select is((select state from public.driver_status where staff_code = 'TC-L1' and day = (now() at time zone 'Asia/Ho_Chi_Minh')::date), 'tan_ca', 'Ra ca = tan ca');
select is((select status from public.vehicles where code = 'TC1'), 'Đang sạc', 'Xe về bãi sạc');
select ok((select driver_id is null from public.vehicles where code = 'TC1'), 'Xe không còn gắn lái xe');

-- đang có khách thì chưa ra ca được
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000f22","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.attendance_checkin('vao', 16.475690, 107.571145, 20)$$, 'Lái 2 vào ca');
select is(public.driver_take_car('TC2') ->> 'car', 'TC2', 'Lái 2 nhận xe');
reset role;
select set_config('app.queue_sys', '1', true);
update public.driver_status set state = 'dang_chay' where staff_code = 'TC-L2' and day = (now() at time zone 'Asia/Ho_Chi_Minh')::date;
select set_config('app.queue_sys', '0', true);
set local role authenticated;
select throws_ok($$select public.attendance_checkin('ra', 16.475690, 107.571145, 20)$$, 'P0001', 'Bạn đang có khách, xong chuyến mới ra ca', 'Đang có khách → chưa ra ca được');
reset role;
select is((select state from public.driver_status where staff_code = 'TC-L2' and day = (now() at time zone 'Asia/Ho_Chi_Minh')::date), 'dang_chay', 'Vẫn đang chạy, không bị tan ca');

select * from finish();
rollback;
