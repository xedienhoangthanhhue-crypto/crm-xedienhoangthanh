-- Hiện khoảng cách tới bãi điểm danh: máy chủ tính, không lộ toạ độ bãi.
begin;
select no_plan();
insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('KC-LX', 'KC Lái xe', '0996000001', 'Lái xe', 'lai_xe', '1', false),
  ('KC-BV', 'KC Bán vé', '0996000002', 'Bán vé', 'ban_ve', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000c01', 'lx@kc.local', '{"phone":"0996000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000c02', 'bv@kc.local', '{"phone":"0996000002","code":"1"}');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000c01","role":"authenticated"}', true);
set local role authenticated;
select is(public.attendance_distance(16.475690, 107.571145) ->> 'place', 'Bãi xe Trần Văn Kỷ', 'Đứng tại bãi Trần Văn Kỷ → đúng bãi');
select is((public.attendance_distance(16.475690, 107.571145) ->> 'ok')::boolean, true, 'Trong bán kính → ok');
select is((public.attendance_distance(16.475690, 107.571145) ->> 'distance_m')::int, 0, 'Cách 0 m');
select is((public.attendance_distance(16.4800, 107.5711) ->> 'ok')::boolean, false, 'Xa bãi → không ok');
select ok((public.attendance_distance(16.4800, 107.5711) ->> 'need_m')::int > 0, 'Cho biết còn phải đi thêm bao nhiêu mét');
select ok(public.attendance_distance(16.4800, 107.5711)::text !~ '16\.47', 'Không lộ toạ độ bãi');
select isnt(public.attendance_distance(16.46877, 107.57833) ->> 'place', 'Trong Đại Nội', 'Lái xe không có điểm Đại Nội');
select is(public.attendance_distance(16.468540831625685, 107.57777040968138) ->> 'place', '46 Đinh Công Tráng (Trường Thêm)', 'Lái xe có điểm thứ 3 Trường Thêm');
select is((public.attendance_distance(16.468540831625685, 107.57777040968138) ->> 'ok')::boolean, true, 'Đứng tại điểm Trường Thêm → ok');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000c02","role":"authenticated"}', true);
set local role authenticated;
select is(public.attendance_distance(16.46877, 107.57833) ->> 'place', 'Trong Đại Nội', 'Quầy vé có điểm Đại Nội');
select isnt(public.attendance_distance(16.468540831625685, 107.57777040968138) ->> 'place', '46 Đinh Công Tráng (Trường Thêm)', 'Quầy vé KHÔNG dùng điểm Trường Thêm của lái xe');
reset role;
select * from finish();
rollback;
