-- 0131: màn lái xe chỉ báo trễ của chuyến hôm nay; khoản ngày cũ vẫn còn ở Đối soát, tiền giữ nguyên.
begin;
select no_plan();
insert into public.staff (code, full_name, phone, dept, role, activation_code) values
  ('TN-L1', 'TN Lái 1', '0996000001', 'Lái xe', 'lai_xe', '1'),
  ('TN-L2', 'TN Lái 2', '0996000002', 'Lái xe', 'lai_xe', '1'),
  ('TN-KT', 'TN Kế toán', '0996000003', 'Kế toán', 'ke_toan', '1');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000b21', 'l1@tn.local', '{"phone":"0996000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000b22', 'l2@tn.local', '{"phone":"0996000002","code":"1"}'),
  ('00000000-0000-0000-0000-000000000b23', 'kt@tn.local', '{"phone":"0996000003","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('TN1', 'Gói TN', 'Nhóm 1', 60, 400000);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, overtime_min, overtime_amount, status, paid, driver_codes, ended_at) values
  ('TN-0001', 'TN1', 7, 1, 460000, 13, 60000, 'Hoàn tất', true, 'TN-L1', now() - interval '1 day'),
  ('TN-0002', 'TN1', 7, 1, 430000, 6, 30000, 'Hoàn tất', true, 'TN-L1', now());

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000b21","role":"authenticated"}', true);
set local role authenticated;
select is((select jsonb_agg(x ->> 'code') from jsonb_array_elements(public.driver_ot_due() -> 'rows') x), '["TN-0002"]'::jsonb, 'Lái xe chỉ thấy chuyến trễ hôm nay');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000b22","role":"authenticated"}', true);
set local role authenticated;
select is((select jsonb_array_length(public.driver_ot_due() -> 'rows')), 0, 'Lái xe khác không thấy');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000b23","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.driver_ot_due()$$, '42501', null, 'Không phải lái xe thì không gọi được');
select is((select count(*)::int from jsonb_array_elements(public.ot_pending()) x where x ->> 'code' like 'TN-%'), 2, 'Kế toán vẫn thấy cả khoản hôm qua');
reset role;
select is((select overtime_amount from public.orders where code = 'TN-0001'), 60000, 'Tiền chuyến hôm qua giữ nguyên');
select * from finish();
rollback;
