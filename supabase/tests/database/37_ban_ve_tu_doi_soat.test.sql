-- Bán vé tự đối soát đơn do chính mình bán; đơn người khác thì không; hủy/chưa thu vẫn bị chặn.
begin;
select no_plan();

insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('RC-BV1', 'RC Quầy 1', '0993000001', 'Bán vé', 'ban_ve', '1', false),
  ('RC-BV2', 'RC Quầy 2', '0993000002', 'Bán vé', 'ban_ve', '1', false),
  ('RC-LX',  'RC Lái xe', '0993000003', 'Lái xe', 'lai_xe', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000e01', 'bv1@rc.local', '{"phone":"0993000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000e02', 'bv2@rc.local', '{"phone":"0993000002","code":"1"}'),
  ('00000000-0000-0000-0000-000000000e03', 'lx@rc.local',  '{"phone":"0993000003","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('RC1', 'Gói RC', 'Nhóm 1', 60, 300000);

insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, paid, payment_method, counter, created_by) values
  ('RC-0001', 'RC1', 2, 1, 300000, 'Chờ điều xe', true,  'Tiền mặt',        'Q1', (select id from public.staff where code = 'RC-BV1')),
  ('RC-0002', 'RC1', 2, 1, 300000, 'Chờ điều xe', true,  'Chuyển khoản QR', 'Q1', (select id from public.staff where code = 'RC-BV1')),
  ('RC-0003', 'RC1', 2, 1, 300000, 'Chờ điều xe', true,  'Tiền mặt',        'Q2', (select id from public.staff where code = 'RC-BV2')),
  ('RC-0004', 'RC1', 2, 1, 300000, 'Chờ điều xe', false, 'Tiền mặt',        'Q1', (select id from public.staff where code = 'RC-BV1'));

select ok(exists (select 1 from public.role_permissions where role_key = 'ban_ve' and perm_key = 'finance.reconcile_own'), 'Vai trò Bán vé có quyền đối soát đơn của mình');
select ok(not exists (select 1 from public.role_permissions where role_key = 'ban_ve' and perm_key = 'finance.reconcile'), 'Bán vé KHÔNG có quyền đối soát chung');

-- Lái xe bị từ chối
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000e03","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.reconcile_order('RC-0001')$$, '42501', null, 'Lái xe KHÔNG đối soát');
reset role;

-- Quầy 1
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000e01","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.reconcile_order('RC-0001')$$, 'Quầy đối soát đơn tiền mặt của mình');
select throws_ok($$select public.reconcile_order('RC-0003')$$, 'P0001', null, 'Quầy KHÔNG đối soát đơn của quầy khác');
select throws_ok($$select public.reconcile_order('RC-0004')$$, 'P0001', null, 'Đơn chưa thu thì chưa đối soát');
select throws_ok($$select public.reconcile_order('RC-0001')$$, 'P0001', null, 'Đã đối soát rồi thì báo lỗi');
select is((public.reconcile_day(null) ->> 'done')::int, 1, 'Đối soát cả ngày: chỉ khớp đơn chuyển khoản của mình');
reset role;

select ok((select reconciled from public.orders where code = 'RC-0001'), 'Đơn RC-0001 đã đối soát');
select ok((select reconciled from public.orders where code = 'RC-0002'), 'Đơn RC-0002 đã đối soát (reconcile_day)');
select ok(not (select reconciled from public.orders where code = 'RC-0003'), 'Đơn quầy khác vẫn chưa đối soát');
select is((select count(*)::int from public.change_log where op = 'RECONCILE' and row_key in ('RC-0001', 'RC-0002') and actor_role = 'ban_ve'), 2, 'Có ghi nhật ký');

select * from finish();
rollback;
