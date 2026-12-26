-- Ma trận phân quyền mặc định (02_DATABASE_PHAN_QUYEN.md §5): mỗi (vai trò × quyền) = 1 test cho phép HOẶC từ chối.
-- Danh sách kỳ vọng viết tay, độc lập với migration, để khoá hành vi.
begin;
select no_plan();

insert into public.staff (code, full_name, phone, dept, role, is_leader, activation_code) values
  ('PQ-GD',  'PQ Giám đốc', '0922000001', 'x', 'giam_doc',   false, '1'),
  ('PQ-KT',  'PQ Kế toán',  '0922000002', 'x', 'ke_toan',    false, '1'),
  ('PQ-DH',  'PQ Điều hành','0922000003', 'x', 'dieu_hanh',  false, '1'),
  ('PQ-BV',  'PQ Quầy',     '0922000004', 'x', 'ban_ve',     false, '1'),
  ('PQ-LX',  'PQ Lái xe',   '0922000005', 'x', 'lai_xe',     false, '1'),
  ('PQ-TT',  'PQ Tổ trưởng','0922000006', 'x', 'lai_xe',     true,  '1'),
  ('PQ-KD',  'PQ Kinh doanh','0922000007','x', 'kinh_doanh', false, '1'),
  ('PQ-CTV', 'PQ CTV',      '0922000008', 'x', 'ctv',        false, '1'),
  ('PQ-KY',  'PQ Kỹ thuật', '0922000009', 'x', 'ky_thuat',   false, '1'),
  ('PQ-NGH', 'PQ Nghỉ việc','0922000010', 'x', 'giam_doc',   false, '1');
update public.staff set active = false where code = 'PQ-NGH';

create temp table _expected (staff_code text, perms text[]);
insert into _expected values
  -- team.view chỉ dành cho tổ trưởng (màn xem tổ của chính mình), Giám đốc không cần
  ('PQ-GD',  (select array_agg(key) from public.permissions where key not in ('team.view', 'team.revenue'))),
  ('PQ-KT',  array['ticket.view','finance.mark_paid','finance.reconcile','finance.edit_money','finance.einvoice_view','finance.einvoice_issue','expense.create',
                    'expense.edit','expense.delete','report.view','report.export','report.counter_export','commission.view_all','audit.view',
                    'settings.bank_accounts']),
  ('PQ-DH',  array['ticket.sell','ticket.view','ticket.change','dispatch.assign','dispatch.complete','dispatch.overtime_waive',
                    'queue.self','queue.reorder','queue.pass_other','queue.confirm_swap','fleet.view','fleet.edit',
                    'fleet.gps','expense.create','lead.lookup','quality.create','quality.manage','waitlist.manage']),
  ('PQ-BV',  array['ticket.sell','ticket.view','ticket.change','ticket.invoice','dispatch.assign','dispatch.overtime_request',
                    'finance.mark_paid','finance.reconcile_own','report.counter_export','queue.reorder','queue.pass_other','lead.lookup','fleet.view','fleet.gps','quality.create','waitlist.manage']),
  ('PQ-LX',  array['queue.self']),
  ('PQ-TT',  array['queue.self','queue.reorder','queue.pass_other','queue.confirm_swap','team.view','team.revenue']),
  ('PQ-KD',  array['lead.create','lead.report','commission.view_all','ticket.view']),
  ('PQ-CTV', array['lead.create','commission.view_own']),
  ('PQ-KY',  array['fleet.view','fleet.edit','expense.create']),
  ('PQ-NGH', array[]::text[]);

-- Mỗi (nhân viên × quyền): có đúng như kỳ vọng
select ok(
  (e.perm_key is not null) = (x.perm_key = any (x.perms)),
  x.staff_code || ' ' || case when x.perm_key = any (x.perms) then 'ĐƯỢC' else 'KHÔNG được' end || ' ' || x.perm_key
)
from (
  select ex.staff_code, ex.perms, p.key as perm_key from _expected ex cross join public.permissions p
) x
join public.staff s on s.code = x.staff_code
left join public.user_effective_permissions e on e.staff_id = s.id and e.perm_key = x.perm_key
order by x.staff_code, x.perm_key;

-- Danh mục quyền khớp migration: mọi quyền thuộc 1 module có thật
select ok((select count(*) = 0 from public.permissions p left join public.modules m on m.key = p.module_key
           where m.key is null), 'Mọi quyền thuộc một module có thật');

-- Tổ trưởng chỉ cộng thêm cho lái xe
update public.staff set role = 'ban_ve' where code = 'PQ-TT';
select ok((select count(*) = 0 from public.user_effective_permissions e join public.staff s on s.id = e.staff_id
           where s.code = 'PQ-TT' and e.perm_key = 'queue.confirm_swap'),
  'Cờ tổ trưởng không cộng quyền khi vai trò không phải lái xe');
update public.staff set role = 'lai_xe' where code = 'PQ-TT';

-- Override: deny gỡ quyền, allow thêm quyền, đều tự dựng lại
insert into public.user_permission_overrides (staff_id, perm_key, effect, reason)
  select id, 'ticket.sell', 'deny', 'thử' from public.staff where code = 'PQ-BV';
insert into public.user_permission_overrides (staff_id, perm_key, effect, reason)
  select id, 'report.view', 'allow', 'thử' from public.staff where code = 'PQ-LX';
select ok(not exists (select 1 from public.user_effective_permissions e join public.staff s on s.id = e.staff_id
                      where s.code = 'PQ-BV' and e.perm_key = 'ticket.sell'), 'Override deny gỡ quyền của vai trò');
select ok(exists (select 1 from public.user_effective_permissions e join public.staff s on s.id = e.staff_id
                  where s.code = 'PQ-LX' and e.perm_key = 'report.view'), 'Override allow thêm quyền');
select throws_ok($$insert into public.user_permission_overrides (staff_id, perm_key, effect, reason)
                    select id, 'ticket.sell', 'allow', '  ' from public.staff where code = 'PQ-KY'$$,
  '23514', null, 'Override bắt buộc có lý do');

-- Đổi vai trò tự cập nhật quyền hiệu lực
update public.staff set role = 'ctv' where code = 'PQ-KY';
select ok(not exists (select 1 from public.user_effective_permissions e join public.staff s on s.id = e.staff_id
                      where s.code = 'PQ-KY' and e.perm_key = 'fleet.edit'), 'Đổi vai trò dựng lại quyền hiệu lực');
update public.staff set role = 'ky_thuat' where code = 'PQ-KY';

-- ---------- assert_perm / my_access dưới danh nghĩa người dùng ----------
insert into public.staff (code, full_name, phone, dept, role, activation_code)
  values ('PQ-TMP', 'PQ Tạm', '0922000011', 'x', 'lai_xe', '1');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000b1', 'gd@test.local', '{"phone":"0922000001","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000b2', 'lx@test.local', '{"phone":"0922000005","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000b3', 'tmp@test.local', '{"phone":"0922000011","code":"1"}');
update public.staff set active = false where code = 'PQ-TMP';

-- Lái xe
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b2","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select private.assert_perm('queue.self')$$, 'Lái xe qua assert_perm(queue.self)');
select throws_ok($$select private.assert_perm('ticket.sell')$$, '42501', null, 'Lái xe bị từ chối assert_perm(ticket.sell)');
create temp table _acc_lx as select public.my_access() as a;
reset role;
select is((select a ->> 'role' from _acc_lx), 'lai_xe', 'my_access trả đúng vai trò');
select ok(not ((select a -> 'permissions' from _acc_lx) ? 'ticket.sell'), 'my_access không chứa quyền không có');

-- Giám đốc: quyền nhạy cảm cần AAL2
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b1","role":"authenticated","aal":"aal1"}', true);
set local role authenticated;
select lives_ok($$select private.assert_perm('ticket.sell')$$, 'Giám đốc qua quyền thường ở AAL1');
select throws_ok($$select private.assert_perm('settings.roles')$$, '42501', 'Thao tác này cần xác thực 2 lớp (MFA)',
  'Quyền nhạy cảm bị từ chối ở AAL1');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b1","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
select lives_ok($$select private.assert_perm('settings.roles')$$, 'Quyền nhạy cảm được phép ở AAL2');
reset role;

-- Nhân viên nghỉ việc (tài khoản còn nhưng active=false) → TỪ CHỐI
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b3","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select private.assert_perm('queue.self')$$, '42501', null, 'Nhân viên đã nghỉ việc bị từ chối');
create temp table _acc_none as select public.my_access() as a;
reset role;
select ok((select a is null from _acc_none), 'my_access = null khi không xác định được người dùng');

-- Bảng phân quyền: không ghi trực tiếp được
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b1","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
select throws_ok($$insert into public.role_permissions (role_key, perm_key) values ('lai_xe', 'ticket.sell')$$,
  '42501', null, 'Giám đốc cũng không ghi thẳng role_permissions (phải qua RPC)');
reset role;

select * from finish();
rollback;
