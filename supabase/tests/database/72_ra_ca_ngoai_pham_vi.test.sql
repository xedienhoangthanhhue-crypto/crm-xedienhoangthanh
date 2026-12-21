-- 0119: ra ca ngoài phạm vi vẫn được và có ghi chú; vào ca ngoài phạm vi vẫn bị chặn.
begin;
select no_plan();
insert into public.staff (code, full_name, phone, dept, role, activation_code) values
  ('RP-L1', 'RP Lái 1', '0958300001', 'Lái xe', 'lai_xe', '1'),
  ('RP-L2', 'RP Lái 2', '0958300002', 'Lái xe', 'lai_xe', '1');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000e1', 'l1@rp.local', '{"phone":"0958300001","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000e2', 'l2@rp.local', '{"phone":"0958300002","code":"1"}');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e1","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.attendance_checkin('vao', 16.4800, 107.5711, 10)$$, 'P0001', null, 'Vào ca ngoài phạm vi vẫn bị chặn');
select is(public.attendance_checkin('ra', 16.4800, 107.5711, 10) ->> 'kind', 'ra', 'Ra ca ngoài phạm vi vẫn được');
reset role;
select ok((select note from public.attendance where staff_code = 'RP-L1' and kind = 'ra') like 'Ra ca ngoài phạm vi: cách %', 'Ghi chú ngoài phạm vi');
select ok((select distance_m from public.attendance where staff_code = 'RP-L1' and kind = 'ra') > 0, 'Có ghi khoảng cách');

-- ra ca đứng tại bãi: ghi tên bãi như thường
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e2","role":"authenticated"}', true);
set local role authenticated;
select is(public.attendance_checkin('ra', 16.475690, 107.571145, 10) ->> 'kind', 'ra', 'Ra ca tại bãi vẫn được');
reset role;
select is((select note from public.attendance where staff_code = 'RP-L2' and kind = 'ra'), 'Bãi xe Trần Văn Kỷ', 'Tại bãi: ghi tên bãi, không ghi ngoài phạm vi');
select * from finish();
rollback;
