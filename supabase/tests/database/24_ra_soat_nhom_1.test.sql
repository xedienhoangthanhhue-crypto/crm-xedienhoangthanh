-- Rà soát nhóm 1: làm tròn bù giờ, xe không sẵn sàng khi giao tay, leo quyền.
begin;
select no_plan();

insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('RS-GD', 'RS Giám đốc', '0997000001', 'x', 'giam_doc', '1', false),
  ('RS-KT', 'RS Kế toán', '0997000002', 'x', 'ke_toan', '1', false),
  ('RS-DH', 'RS Điều hành', '0997000003', 'x', 'dieu_hanh', '1', false),
  ('RS-LX', 'RS Lái', '0997000004', 'x', 'lai_xe', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000b01', 'gd@rs.local', '{"phone":"0997000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000b02', 'kt@rs.local', '{"phone":"0997000002","code":"1"}'),
  ('00000000-0000-0000-0000-000000000b03', 'dh@rs.local', '{"phone":"0997000003","code":"1"}'),
  ('00000000-0000-0000-0000-000000000b04', 'lx@rs.local', '{"phone":"0997000004","code":"1"}');

-- T1: nhân trước chia sau, không thu thừa 1.000đ
insert into public.app_settings (key, value) values ('overtime_grace_min', '5'), ('overtime_allowance_min', '0')
  on conflict (key) do update set value = excluded.value;
select is(private.ot_max(400000, 60, 6, 1), 40000, 'Gói 400.000/60 phút quá 6 phút = 40.000đ (không thành 41.000đ)');
select is(private.ot_max(600000, 90, 15, 1), 100000, 'Gói 600.000/90 phút quá 15 phút = 100.000đ');
select is(private.ot_max(400000, 60, 40, 2), 534000, 'Quá 40 phút, 2 xe: làm tròn lên nghìn');
select is(private.ot_max(400000, null, 40, 1), 0, 'Gói không có thời lượng thì không bù giờ');

-- T8: giao tay cho lái xe có xe đang bảo trì bị từ chối
insert into public.vehicles (code, status, battery) values ('RSX1', 'Bảo trì', 80);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, customer_phone, paid)
  select 'HD-990150-0001', code, 2, 1, price, 'Chờ điều xe', 'A', '0905123101', true from public.routes where active limit 1;
select set_config('app.queue_sys', '1', true);
insert into public.driver_status (day, staff_code, car_code, state, queued_at)
  values ((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'RS-LX', 'RSX1', 'cho', now());
select set_config('app.queue_sys', '0', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000b03","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.order_assign_drivers('HD-990150-0001', array['RS-LX'])$$, 'P0001', null, 'Xe bảo trì không giao tay được');
reset role;
update public.vehicles set status = 'Sẵn sàng' where code = 'RSX1';
set local role authenticated;
select lives_ok($$select public.order_assign_drivers('HD-990150-0001', array['RS-LX'])$$, 'Xe sẵn sàng thì giao được');
reset role;

-- T9: không cấm quyền của Giám đốc; đổi tổ trưởng cần quyền phân quyền
insert into public.user_permission_overrides (staff_id, perm_key, effect, reason, created_by)
  select id, k, 'allow', 'thử', 'RS-GD' from public.staff, unnest(array['settings.roles', 'hr.edit']) k where code = 'RS-KT';
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000b02","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
select throws_ok($$select public.staff_override_set('RS-GD', 'report.view', 'deny', 'thử cấm')$$, 'P0001', null, 'Không cấm quyền của Giám đốc');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000b02","role":"authenticated","aal":"aal1"}', true);
set local role authenticated;
select throws_ok($$select public.hr_staff_save('RS-LX', 'RS Lái', '0997000004', 'x', null, 'lai_xe', 'Tổ Thái Hòa', true, 5000, false, 'nam')$$, '42501', null, 'Phong tổ trưởng không MFA bị từ chối');
reset role;

select * from finish();
rollback;
