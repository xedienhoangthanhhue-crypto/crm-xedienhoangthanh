-- 0090: tài khoản TEST- trong danh sách bỏ qua định vị; tài khoản thật thì không, dù có ghi tên.
begin;
select no_plan();
insert into public.staff (code, full_name, phone, dept, role, activation_code) values
  ('TEST-DV1', 'DV Thử', '0969000001', 'Lái xe', 'lai_xe', '1'),
  ('DV-THAT',  'DV Thật', '0969000002', 'Lái xe', 'lai_xe', '1');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000f11', 't@dv.local', '{"phone":"0969000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000f12', 'r@dv.local', '{"phone":"0969000002","code":"1"}');
update public.app_settings set value = 'TEST-LX01, TEST-DV1, DV-THAT' where key = 'att_skip_location';

select ok(private.att_skip('TEST-DV1'), 'Tài khoản thử trong danh sách được bỏ qua');
select ok(not private.att_skip('DV-THAT'), 'Tài khoản thật KHÔNG được bỏ qua dù có ghi tên');
select ok(not private.att_skip('TEST-KHAC'), 'Tài khoản thử chưa liệt kê thì không bỏ qua');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000f11","role":"authenticated"}', true);
set local role authenticated;
select is((public.attendance_me() ->> 'skip_location')::boolean, true, 'attendance_me báo bỏ qua định vị');
select lives_ok($$select public.attendance_checkin('vao', 0, 0, null)$$, 'Tài khoản thử vào ca ở xa bãi vẫn được');
select lives_ok($$select public.attendance_checkin('ra', 0, 0, null)$$, 'Tài khoản thử ra ca ở xa bãi vẫn được');
reset role;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000f12","role":"authenticated"}', true);
set local role authenticated;
select is((public.attendance_me() ->> 'skip_location')::boolean, false, 'Tài khoản thật không bỏ qua định vị');
select throws_ok($$select public.attendance_checkin('vao', 16.0, 108.0, 20)$$, 'P0001', null, 'Tài khoản thật điểm danh ở xa bị từ chối');
reset role;

select * from finish();
rollback;
