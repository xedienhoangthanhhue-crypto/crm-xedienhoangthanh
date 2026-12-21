-- 0119: ra ca ngoài phạm vi phải có LÝ DO (rồi vẫn được, có ghi chú); vào ca ngoài phạm vi vẫn bị chặn.
begin;
select no_plan();
insert into public.staff (code, full_name, phone, dept, role, activation_code) values
  ('RP-L1', 'RP Lái 1', '0958300001', 'Lái xe', 'lai_xe', '1'),
  ('RP-L2', 'RP Lái 2', '0958300002', 'Lái xe', 'lai_xe', '1'),
  ('RP-L3', 'RP Lái 3', '0958300003', 'Lái xe', 'lai_xe', '1');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000e1', 'l1@rp.local', '{"phone":"0958300001","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000e2', 'l2@rp.local', '{"phone":"0958300002","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000e3', 'l3@rp.local', '{"phone":"0958300003","code":"1"}');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e1","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.attendance_checkin('vao', 16.4800, 107.5711, 10, 'xe hỏng giữa đường')$$, 'P0001', null, 'Vào ca ngoài phạm vi vẫn bị chặn dù có lý do');
select throws_ok($$select public.attendance_checkin('ra', 16.4800, 107.5711, 10)$$, 'P0001', 'Ra ca ngoài phạm vi phải ghi lý do', 'Ra ca ngoài phạm vi KHÔNG có lý do bị từ chối');
select throws_ok($$select public.attendance_checkin('ra', 16.4800, 107.5711, 10, 'ab')$$, 'P0001', 'Ra ca ngoài phạm vi phải ghi lý do', 'Lý do quá ngắn bị từ chối');
select is(public.attendance_checkin('ra', 16.4800, 107.5711, 10, 'Đưa khách về khách sạn xa') ->> 'kind', 'ra', 'Ra ca ngoài phạm vi + lý do thì được');
reset role;
select ok((select note from public.attendance where staff_code = 'RP-L1' and kind = 'ra') like 'Ra ca ngoài phạm vi: cách % m. Lý do: Đưa khách về khách sạn xa', 'Ghi chú có khoảng cách và lý do');
select ok((select distance_m from public.attendance where staff_code = 'RP-L1' and kind = 'ra') > 0, 'Có ghi khoảng cách');

-- đứng tại bãi: không cần lý do, ghi tên bãi
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e2","role":"authenticated"}', true);
set local role authenticated;
select is(public.attendance_checkin('ra', 16.475690, 107.571145, 10) ->> 'kind', 'ra', 'Ra ca tại bãi không cần lý do');
reset role;
select is((select note from public.attendance where staff_code = 'RP-L2' and kind = 'ra'), 'Bãi xe Trần Văn Kỷ', 'Tại bãi: ghi tên bãi');

-- không lấy được vị trí: cũng phải có lý do
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e3","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.attendance_checkin('ra', null, null, null)$$, 'P0001', 'Ra ca không có vị trí phải ghi lý do', 'Không có vị trí, không lý do → từ chối');
select is(public.attendance_checkin('ra', null, null, null, 'Điện thoại hết pin GPS') ->> 'kind', 'ra', 'Không có vị trí + lý do → được');
reset role;
select is((select note from public.attendance where staff_code = 'RP-L3' and kind = 'ra'), 'Ra ca không lấy được vị trí. Lý do: Điện thoại hết pin GPS', 'Ghi chú không có vị trí + lý do');
select * from finish();
rollback;
