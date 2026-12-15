-- 0089: chưa vào ca hôm nay vẫn được ra ca (một lần); vẫn kiểm vị trí; không ra ca hai lần.
begin;
select no_plan();
insert into public.staff (code, full_name, phone, dept, role, activation_code) values
  ('RC-L1', 'RC Lái 1', '0968000001', 'Lái xe', 'lai_xe', '1');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000f01', 'l1@rc.local', '{"phone":"0968000001","code":"1"}');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000f01","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.attendance_checkin('ra', 16.0, 108.0, 20)$$, 'P0001', null, 'Ra ca ở xa bãi vẫn bị từ chối');
select lives_ok($$select public.attendance_checkin('ra', 16.475690, 107.571145, 20)$$, 'Chưa vào ca vẫn ra ca được');
select throws_ok($$select public.attendance_checkin('ra', 16.475690, 107.571145, 20)$$, 'P0001', 'Bạn đã điểm danh ra ca rồi', 'Ra ca lần hai bị từ chối');
reset role;
select is((select count(*)::int from public.attendance where staff_code = 'RC-L1' and kind = 'ra'), 1, 'Có đúng một dòng ra ca');

select * from finish();
rollback;
