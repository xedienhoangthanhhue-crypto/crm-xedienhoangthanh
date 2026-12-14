-- Khách chờ xe trả mã đoàn để lái xe thấy các xe cùng một đoàn.
begin;
select no_plan();
insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('GR-LX', 'GR Lái xe', '0997000001', 'Lái xe', 'lai_xe', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000c11', 'lx@gr.local', '{"phone":"0997000001","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('GR1', 'Gói GR', 'Nhóm 1', 60, 300000);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, paid, payment_method, counter, group_id, group_seq, group_size, customer_phone) values
  ('GR-0001', 'GR1', 7, 1, 300000, 'Chờ điều xe', true, 'Tiền mặt', 'Q1', '00000000-0000-0000-0000-00000000bbbb', 1, 2, '0905123456'),
  ('GR-0002', 'GR1', 3, 1, 300000, 'Chờ điều xe', true, 'Tiền mặt', 'Q1', '00000000-0000-0000-0000-00000000bbbb', 2, 2, '0905123456');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000c11","role":"authenticated"}', true);
set local role authenticated;
select is((select count(*)::int from jsonb_array_elements(public.driver_waiting() -> 'rows') r
           where r ->> 'group_id' = '00000000-0000-0000-0000-00000000bbbb'), 2, 'Hai vé cùng đoàn có cùng mã đoàn');
select ok(public.driver_waiting()::text !~ '0905123456', 'Vẫn không lộ SĐT đủ');
reset role;
select * from finish();
rollback;
