-- Quầy đăng ký chờ bằng SĐT của khách CTV giữ chỗ hôm nay: dòng chờ hiện CTV + gói; khách thường thì không; không quyền bị từ chối.
begin;
select no_plan();
insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('TY-BV', 'TY Bán vé', '0999500003', 'Bán vé', 'ban_ve', '1', false),
  ('TY-CTV', 'TY Cộng tác', '0999500005', 'CTV', 'ctv', '1', false),
  ('TY-LX', 'TY Lái xe', '0999500004', 'Lái xe', 'lai_xe', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000b51', 'bv@ty.local', '{"phone":"0999500003","code":"1"}'),
  ('00000000-0000-0000-0000-000000000b52', 'lx@ty.local', '{"phone":"0999500004","code":"1"}');
insert into public.ctv_leads (ctv_code, customer_name, phone, guests, route_code, day, status) values
  ('TY-CTV', 'Khách Giữ Chỗ', '0905777001', 7, 'T02', (now() at time zone 'Asia/Ho_Chi_Minh')::date, 'moi'),
  ('TY-CTV', 'Khách Hôm Qua', '0905777002', 7, 'T02', (now() at time zone 'Asia/Ho_Chi_Minh')::date - 1, 'moi');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000b52","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.waitlist_add('0905777001', 7)$$, '42501', null, 'Lái xe không đăng ký hàng chờ được');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000b51","role":"authenticated"}', true);
select public.waitlist_add('+84 905 777 001', 14);
select is(jsonb_array_length(public.waitlist_list() -> 'rows'), 2, '2 xe thành 2 ô');
select is((select count(*)::int from jsonb_array_elements(public.waitlist_list() -> 'rows') x
            where x ->> 'ctv_name' = 'TY Cộng tác' and x ->> 'route_name' is not null and x ->> 'name' = 'Khách Giữ Chỗ'), 2, 'Cả 2 ô hiện CTV, gói, tên khách');
select public.waitlist_add('0905777002', 7, 'Tên quầy gõ');
select is((select x ->> 'ctv_name' from jsonb_array_elements(public.waitlist_list() -> 'rows') x where x ->> 'name' = 'Tên quầy gõ'), null, 'Giữ chỗ hôm qua không tính');
select public.waitlist_add(null, 7, '2 khách áo đỏ', null, true);
select is((select x ->> 'ctv_name' from jsonb_array_elements(public.waitlist_list() -> 'rows') x where x ->> 'name' = '2 khách áo đỏ'), null, 'Khách nước ngoài không SĐT không gắn CTV');
select * from finish();
rollback;
