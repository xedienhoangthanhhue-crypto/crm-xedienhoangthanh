-- 0118: quầy xác nhận đã in vé. Đơn mới mặc định "chưa in"; đơn cũ không bị đòi; người không có quyền bị từ chối.
begin;
select no_plan();
insert into public.staff (code, full_name, phone, dept, role, activation_code) values
  ('DI-BV', 'DI Quầy', '0958200001', 'Bán vé', 'ban_ve', '1'),
  ('DI-L1', 'DI Lái 1', '0958200002', 'Lái xe', 'lai_xe', '1');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000d1', 'bv@di.local', '{"phone":"0958200001","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000d2', 'l1@di.local', '{"phone":"0958200002","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('DI1', 'Gói DI', 'Nhóm 1', 60, 300000);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, paid, payment_method, counter) values
  ('DI-MOI', 'DI1', 2, 1, 300000, 'Chờ điều xe', true, 'Tiền mặt', 'Cửa Hiển Nhơn'),
  ('DI-HUY', 'DI1', 2, 1, 300000, 'Chờ điều xe', true, 'Tiền mặt', 'Cửa Hiển Nhơn');
update public.orders set status = 'Hủy' where code = 'DI-HUY';

select is((select print_pending from public.orders where code = 'DI-MOI'), true, 'Đơn mới mặc định chưa in');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000d1","role":"authenticated"}', true);
set local role authenticated;
select ok(exists (select 1 from jsonb_array_elements(public.tickets_unprinted()) t where t ->> 'code' = 'DI-MOI'),
          'Danh sách chưa in có vé mới');
select ok(not exists (select 1 from jsonb_array_elements(public.tickets_unprinted()) t where t ->> 'code' = 'DI-HUY'),
          'Đơn hủy không nằm trong danh sách chưa in');
select is(public.ticket_mark_printed(array['DI-MOI']), 1, 'Xác nhận đã in: 1 vé');
select is(public.ticket_mark_printed(array['DI-MOI']), 0, 'Bấm lại không ghi đè (0 vé)');
select ok(not exists (select 1 from jsonb_array_elements(public.tickets_unprinted()) t where t ->> 'code' = 'DI-MOI'),
          'Sau khi xác nhận, vé hết khỏi danh sách');
reset role;
select is((select printed_by from public.orders where code = 'DI-MOI'), 'DI-BV', 'Ghi đúng người bấm');
select ok((select printed_at from public.orders where code = 'DI-MOI') is not null, 'Ghi giờ bấm');
select is((select amount from public.orders where code = 'DI-MOI'), 300000, 'Không đụng tiền');

-- Từ chối: người không có quyền xem vé
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000d2","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.ticket_mark_printed(array['DI-MOI'])$$, '42501', null, 'Lái xe không xác nhận đã in được');
select throws_ok($$select public.tickets_unprinted()$$, '42501', null, 'Lái xe không xem được danh sách chưa in');
reset role;

-- Anonymous không gọi được
set local role anon;
select throws_ok($$select public.tickets_unprinted()$$, '42501', null, 'Chưa đăng nhập không gọi được');
reset role;
select * from finish();
rollback;
