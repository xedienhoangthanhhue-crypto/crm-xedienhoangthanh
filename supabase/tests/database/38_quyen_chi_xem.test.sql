-- Quyền CHỈ XEM: xem được Điều xe, Hàng chờ, Hàng lượt, Đội xe nhưng KHÔNG thao tác được.
begin;
select no_plan();

insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('VW-DH', 'VW Điều hành chỉ xem', '0994000001', 'Điều hành', 'dieu_hanh', '1', false),
  ('VW-BV', 'VW Bán vé', '0994000002', 'Bán vé', 'ban_ve', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000d01', 'dh@vw.local', '{"phone":"0994000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000d02', 'bv@vw.local', '{"phone":"0994000002","code":"1"}');

-- chỉ xem: gỡ mọi quyền thao tác của Điều hành, cấp 3 quyền xem (đội xe đã có fleet.view)
insert into public.user_permission_overrides (staff_id, perm_key, effect, reason)
  select s.id, k, 'deny', 'chỉ xem' from public.staff s,
    unnest(array['ticket.sell','ticket.change','ticket.view','dispatch.assign','dispatch.complete','dispatch.overtime_waive',
                 'fleet.edit','fleet.gps','queue.self','queue.reorder','queue.pass_other','queue.confirm_swap','waitlist.manage',
                 'quality.create','quality.manage','expense.create','lead.lookup']) k
   where s.code = 'VW-DH';
insert into public.user_permission_overrides (staff_id, perm_key, effect, reason)
  select s.id, k, 'allow', 'chỉ xem' from public.staff s, unnest(array['dispatch.view','waitlist.view','queue.view']) k where s.code = 'VW-DH';

select ok(not exists (select 1 from public.role_permissions where perm_key in ('dispatch.view','waitlist.view','queue.view') and role_key <> 'giam_doc'),
  'Không vai trò nào có sẵn quyền chỉ xem (trừ Giám đốc)');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000d01","role":"authenticated"}', true);
set local role authenticated;
-- XEM được
select lives_ok($$select public.dispatch_board()$$, 'Chỉ-xem: xem bảng Điều xe');
select lives_ok($$select public.trip_feed(null)$$, 'Chỉ-xem: xem dòng chuyến');
select lives_ok($$select public.waitlist_list()$$, 'Chỉ-xem: xem Hàng chờ');
select lives_ok($$select public.driver_home()$$, 'Chỉ-xem: xem Hàng lượt');
select lives_ok($$select public.driver_waiting()$$, 'Chỉ-xem: xem khách chờ xe');
select lives_ok($$select public.driver_events_today()$$, 'Chỉ-xem: xem nhật ký hàng lượt');
select lives_ok($$select public.fleet_list()$$, 'Chỉ-xem: xem Đội xe');
-- KHÔNG thao tác được
select throws_ok($$select public.waitlist_add('0905123456', 2, 'x', null, false)$$, '42501', null, 'Chỉ-xem: KHÔNG đăng ký hàng chờ');
select throws_ok($$select public.waitlist_call(gen_random_uuid())$$, '42501', null, 'Chỉ-xem: KHÔNG gọi khách hàng chờ');
select throws_ok($$select public.waitlist_get(gen_random_uuid())$$, '42501', null, 'Chỉ-xem: KHÔNG xem chi tiết / SĐT hàng chờ');
select throws_ok($$select public.assign_cars_manual('x', array['01'], 'y')$$, '42501', null, 'Chỉ-xem: KHÔNG giao xe');
select throws_ok($$select public.driver_start(gen_random_uuid())$$, '42501', null, 'Chỉ-xem: KHÔNG nhận chuyến');
select throws_ok($$select public.driver_roster()$$, '42501', null, 'Chỉ-xem: KHÔNG xem danh sách thao tác hàng lượt');
reset role;

-- Bán vé (không có quyền xem) vẫn xem Hàng chờ được nhờ quyền thao tác cũ, và KHÔNG có quyền chỉ xem
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000d02","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.waitlist_list()$$, 'Bán vé vẫn xem Hàng chờ như cũ');
reset role;

select * from finish();
rollback;
