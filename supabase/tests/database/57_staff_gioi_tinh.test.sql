-- 0092: giới tính chỉ nhận 'nam' / 'nu' hoặc để trống; attendance_me trả đúng giới tính của chính mình.
begin;
select no_plan();
insert into public.staff (code, full_name, phone, dept, role, activation_code, gender) values
  ('GT-NAM', 'GT Nam', '0971000001', 'Lái xe', 'lai_xe', '1', 'nam'),
  ('GT-TRONG', 'GT Trống', '0971000002', 'Lái xe', 'lai_xe', '1', null);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000f31', 'n@gt.local', '{"phone":"0971000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000f32', 't@gt.local', '{"phone":"0971000002","code":"1"}');

select throws_ok($$update public.staff set gender = 'khac' where code = 'GT-NAM'$$, '23514', null, 'Giới tính lạ bị CHECK từ chối');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000f31","role":"authenticated"}', true);
set local role authenticated;
select is(public.attendance_me() ->> 'gender', 'nam', 'attendance_me trả giới tính của mình');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000f32","role":"authenticated"}', true);
set local role authenticated;
select is(public.attendance_me() -> 'gender', 'null'::jsonb, 'Chưa có giới tính thì trả null');
reset role;

select * from finish();
rollback;
