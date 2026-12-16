-- 0098: ghi làm thay ca được khi chưa nhận xe; người không phải lái xe vẫn bị từ chối.
begin;
select plan(4);
insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('LT-L1', 'LT Lái 1', '0966100001', 'Lái xe', 'lai_xe', '1', false),
  ('LT-L2', 'LT Lái 2', '0966100002', 'Lái xe', 'lai_xe', '1', false),
  ('LT-BV', 'LT Quầy', '0966100003', 'Bán vé', 'ban_ve', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000001a1', 'lt1@test.local', '{"phone":"0966100001","code":"1"}'),
  ('00000000-0000-0000-0000-0000000001a3', 'lt3@test.local', '{"phone":"0966100003","code":"1"}');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000001a1","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.driver_cover('LT-L2')$$, 'Chưa nhận xe vẫn ghi được làm thay ca');
select throws_ok($$select public.driver_cover('LT-L2')$$, 'P0001', null, 'Vẫn không ghi trùng');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000001a3","role":"authenticated"}', true);
select throws_ok($$select public.driver_cover('LT-L2')$$, '42501', null, 'Quầy vé không ghi làm thay ca được');

reset role;
select is((select car_code from public.driver_events where staff_code = 'LT-L1' and kind = 'lam_thay'), null::text, 'Chưa có xe thì ô xe để trống');
select * from finish();
rollback;
