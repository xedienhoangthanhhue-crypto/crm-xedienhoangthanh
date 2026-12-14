-- Khách CTV vào hàng chờ mang theo gói + CTV; waitlist_get / waitlist_list trả ra để Bán nhanh điền sẵn.
begin;
select no_plan();
insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('HG-CTV', 'HG CTV Lan', '0999300001', 'CTV', 'ctv', '1', false),
  ('HG-BV', 'HG Bán vé', '0999300003', 'Bán vé', 'ban_ve', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000a31', 'ctv@hg.local', '{"phone":"0999300001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000a33', 'bv@hg.local', '{"phone":"0999300003","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('HG1', 'Gói HG', 'Nhóm 1', 60, 300000);
insert into public.ctv_leads (id, ctv_code, customer_name, phone, guests, route_code) values
  ('00000000-0000-0000-0000-0000000a3e01', 'HG-CTV', 'Chị Mai', '0905444555', 3, 'HG1');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000a33","role":"authenticated"}', true);
set local role authenticated;
select set_config('t.wid', public.lead_to_waitlist('00000000-0000-0000-0000-0000000a3e01') ->> 'id', true);
select is(public.waitlist_get(current_setting('t.wid')::uuid) ->> 'route_code', 'HG1', 'waitlist_get trả gói');
select is(public.waitlist_get(current_setting('t.wid')::uuid) ->> 'ctv_name', 'HG CTV Lan', 'waitlist_get trả tên CTV');
select is(public.waitlist_get(current_setting('t.wid')::uuid) ->> 'phone', '090****4555', 'SĐT che');
select is(public.waitlist_list() -> 'rows' -> 0 ->> 'route_name', 'Gói HG', 'waitlist_list trả tên gói');
select is(public.waitlist_list() -> 'rows' -> 0 ->> 'ctv_name', 'HG CTV Lan', 'waitlist_list trả tên CTV');
select ok(public.waitlist_list()::text !~ '0905444555', 'Không lộ SĐT đủ');
reset role;
select is((select route_code from public.waitlist where customer_name = 'Chị Mai'), 'HG1', 'Hàng chờ giữ gói khách muốn đi');
select is((select ctv_code from public.waitlist where customer_name = 'Chị Mai'), 'HG-CTV', 'Hàng chờ giữ CTV');
select * from finish();
rollback;
