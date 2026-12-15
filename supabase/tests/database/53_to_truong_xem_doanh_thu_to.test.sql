-- Tổ trưởng chỉ xem doanh thu / chuyến của người CÙNG TỔ, SĐT đủ có nhật ký; người khác bị từ chối.
begin;
select no_plan();

insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader, team) values
  ('TR-TT', 'TR Tổ trưởng',   '0997000001', 'Lái xe', 'lai_xe', '1', true,  'TR Tổ A'),
  ('TR-A2', 'TR Lái xe A2',   '0997000002', 'Lái xe', 'lai_xe', '1', false, 'TR Tổ A'),
  ('TR-B1', 'TR Lái xe B1',   '0997000003', 'Lái xe', 'lai_xe', '1', false, 'TR Tổ B'),
  ('TR-LX', 'TR Lái xe thường','0997000004', 'Lái xe', 'lai_xe', '1', false, 'TR Tổ A'),
  ('TR-BV', 'TR Bán vé',      '0997000005', 'Bán vé', 'ban_ve', '1', false, null);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000e01', 'tt@tr.local', '{"phone":"0997000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000e02', 'lx@tr.local', '{"phone":"0997000004","code":"1"}'),
  ('00000000-0000-0000-0000-000000000e03', 'bv@tr.local', '{"phone":"0997000005","code":"1"}');

-- 2 chuyến hoàn tất của A2 (tổ A), 1 chuyến của B1 (tổ B), 1 đơn bị hủy của A2
alter table public.orders disable trigger user;
insert into public.orders (code, route_code, guests, vehicles_needed, amount, payment_method, paid, status, driver_codes, customer_phone, started_at, ended_at, source, counter)
select v.c, 'T01', 3, 1, v.amt, 'cash', true, v.st, v.drv, v.ph, now() - interval '1 hour', now() - interval '10 minutes', 'counter', 'Quầy thử'
from (values
  ('TR-ORD-1', 400000, 'Hoàn tất', 'TR-A2', '0901234567'),
  ('TR-ORD-2', 600000, 'Hoàn tất', 'TR-A2', '0901234568'),
  ('TR-ORD-3', 500000, 'Hoàn tất', 'TR-B1', '0901234569'),
  ('TR-ORD-4', 700000, 'Hủy',      'TR-A2', '0901234570')) as v(c, amt, st, drv, ph);
alter table public.orders enable trigger user;

select ok(exists (select 1 from public.role_permissions where role_key = 'to_truong' and perm_key = 'team.revenue'), 'Vai trò tổ trưởng có quyền team.revenue');
select ok(not exists (select 1 from public.role_permissions where perm_key = 'team.revenue' and role_key <> 'to_truong'), 'Chỉ vai trò tổ trưởng có team.revenue');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000e01","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.team_revenue(null, null)$$, 'Tổ trưởng xem được doanh thu của tổ');
select is((select (x ->> 'revenue')::int from jsonb_array_elements(public.team_revenue(null, null) -> 'members') x where x ->> 'code' = 'TR-A2'), 1000000, 'Doanh thu A2 = 400k + 600k (không tính đơn hủy)');
select is((select (x ->> 'trips')::int from jsonb_array_elements(public.team_revenue(null, null) -> 'members') x where x ->> 'code' = 'TR-A2'), 2, 'A2 có 2 chuyến hoàn tất');
select ok(not exists (select 1 from jsonb_array_elements(public.team_revenue(null, null) -> 'members') x where x ->> 'code' = 'TR-B1'), 'KHÔNG thấy người của tổ khác');
select ok(not exists (select 1 from jsonb_array_elements(public.team_revenue(null, null) -> 'trips') x where x ->> 'code' = 'TR-ORD-3'), 'KHÔNG thấy chuyến của tổ khác');
select ok(not exists (select 1 from jsonb_array_elements(public.team_revenue(null, null) -> 'trips') x where x ->> 'code' = 'TR-ORD-4'), 'Đơn hủy không nằm trong danh sách chuyến');
select is((select x ->> 'phone' from jsonb_array_elements(public.team_revenue(null, null) -> 'trips') x where x ->> 'code' = 'TR-ORD-1'), '0901234567', 'Tổ trưởng thấy SĐT đủ của chuyến trong tổ');
select ok(public.team_revenue(null, null)::text !~ '0901234569', 'KHÔNG thấy SĐT khách của tổ khác');
select throws_ok($$select public.team_revenue('2020-01-01', current_date)$$, 'P0001', null, 'Khoảng ngày quá dài bị từ chối');
reset role;
select is((select count(*)::int from public.change_log where actor = 'TR-TT' and op = 'PHONE_VIEW'), 1, 'Mỗi lần xem SĐT đủ ghi nhật ký PHONE_VIEW (gộp 10 phút)');
select ok(not exists (select 1 from public.change_log where actor = 'TR-TT' and op = 'PHONE_VIEW' and new_data::text ~ '09012345'), 'Nhật ký KHÔNG chứa số điện thoại');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000e02","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.team_revenue(null, null)$$, '42501', null, 'Lái xe thường KHÔNG xem được doanh thu tổ');
reset role;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000e03","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.team_revenue(null, null)$$, '42501', null, 'Bán vé KHÔNG xem được doanh thu tổ');
reset role;

set local role anon;
select throws_ok($$select public.team_revenue(null, null)$$, '42501', null, 'Anon KHÔNG xem được doanh thu tổ');
reset role;

select * from finish();
rollback;
