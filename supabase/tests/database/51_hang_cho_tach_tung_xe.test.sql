-- Đoàn nhiều xe ở hàng chờ được tách thành từng ô (7 khách / ô), cùng mã đoàn; người không có quyền bị từ chối.
begin;
select no_plan();
insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('TX-BV', 'TX Bán vé', '0999400003', 'Bán vé', 'ban_ve', '1', false),
  ('TX-LX', 'TX Lái xe', '0999400004', 'Lái xe', 'lai_xe', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000a51', 'bv@tx.local', '{"phone":"0999400003","code":"1"}'),
  ('00000000-0000-0000-0000-000000000a52', 'lx@tx.local', '{"phone":"0999400004","code":"1"}');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000a52","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.waitlist_add('0905111222', 25, 'Đoàn')$$, '42501', null, 'Lái xe không đăng ký hàng chờ được');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000a51","role":"authenticated"}', true);
select public.waitlist_add('0905111222', 25, 'Đoàn');
select is(jsonb_array_length(public.waitlist_list() -> 'rows'), 4, '25 khách tách thành 4 ô');
select is((select string_agg(x ->> 'guests', ',' order by (x ->> 'seq')::int) from jsonb_array_elements(public.waitlist_list() -> 'rows') x), '7,7,7,4', 'Chia 7 + 7 + 7 + 4');
select is((select count(distinct x ->> 'group_id')::int from jsonb_array_elements(public.waitlist_list() -> 'rows') x), 1, 'Cả 4 ô cùng mã đoàn');
select is((select min((x ->> 'group_size')::int) from jsonb_array_elements(public.waitlist_list() -> 'rows') x), 4, 'Đoàn có 4 xe');
select throws_ok($$select public.waitlist_add('0905111222', 3, 'Trùng')$$, 'P0001', 'Khách này đã đăng ký chờ rồi', 'Cùng SĐT không đăng ký lần hai');
select public.waitlist_add('0905333444', 5, 'Lẻ');
select is(jsonb_array_length(public.waitlist_list() -> 'rows'), 5, 'Khách lẻ 5 người chỉ một ô');
select ok(public.waitlist_list()::text !~ '0905111222', 'Không lộ SĐT đủ');
select * from finish();
rollback;
