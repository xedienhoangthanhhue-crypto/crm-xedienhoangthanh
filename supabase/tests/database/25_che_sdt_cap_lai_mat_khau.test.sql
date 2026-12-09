-- SĐT khách không đọc thẳng được; vé in lấy số đã che; cấp lại mật khẩu có phân quyền.
begin;
select no_plan();

insert into public.staff (code, full_name, phone, dept, role, activation_code) values
  ('CS-GD', 'CS Giám đốc', '0996000001', 'x', 'giam_doc', '1'),
  ('CS-BV', 'CS Bán vé', '0996000002', 'x', 'ban_ve', '1'),
  ('CS-LX', 'CS Lái', '0996000003', 'x', 'lai_xe', '1'),
  ('CS-KT', 'CS Kế toán', '0996000004', 'x', 'ke_toan', '1'),
  ('CS-NH', 'CS Nhân sự', '0996000005', 'x', 'dieu_hanh', '1'),
  ('CS-MOI', 'CS Chưa kích hoạt', '0996000006', 'x', 'lai_xe', '1');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000c01', 'gd@cs.local', '{"phone":"0996000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000c02', 'bv@cs.local', '{"phone":"0996000002","code":"1"}'),
  ('00000000-0000-0000-0000-000000000c03', 'lx@cs.local', '{"phone":"0996000003","code":"1"}'),
  ('00000000-0000-0000-0000-000000000c04', 'kt@cs.local', '{"phone":"0996000004","code":"1"}'),
  ('00000000-0000-0000-0000-000000000c05', 'nh@cs.local', '{"phone":"0996000005","code":"1"}');
insert into public.user_permission_overrides (staff_id, perm_key, effect, reason, created_by)
  select id, 'hr.activate_code', 'allow', 'thử', 'CS-GD' from public.staff where code = 'CS-NH';
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, customer_phone, invoice_phone, paid)
  select 'HD-990160-0001', code, 2, 1, price, 'Chờ điều xe', 'A', '0905123101', '0905999888', true from public.routes where active limit 1;

-- Cột mới của orders phải được cấp quyền đọc (trừ hai cột SĐT)
select is((select count(*)::int from information_schema.columns
            where table_schema = 'public' and table_name = 'orders'
              and not has_column_privilege('authenticated', 'public.orders', column_name, 'select')), 2,
  'Chỉ đúng hai cột SĐT bị khoá đọc');
select is((select count(*)::int from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'orders'), 0,
  'orders không còn trong realtime');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000c02","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select customer_phone from public.orders$$, '42501', null, 'Quầy không đọc thẳng được SĐT khách');
select throws_ok($$select invoice_phone from public.orders$$, '42501', null, 'Không đọc thẳng được SĐT hoá đơn');
select throws_ok($$select phone from public.customers$$, '42501', null, 'Không đọc thẳng được bảng khách');
select lives_ok($$select code, customer_name from public.orders$$, 'Cột khác của đơn vẫn đọc được');
select is(public.order_receipt_phones('HD-990160-0001') ->> 'phone', '0905123101', 'Vé in nhận đủ số (chủ chốt 09/12/2026)');
select is(public.order_receipt_phones('HD-990160-0001') ->> 'invoice_phone', '0905999888', 'SĐT hoá đơn cũng đủ số');
reset role;
select is((select count(*)::int from public.change_log where op = 'PHONE_VIEW' and actor = 'CS-BV' and row_key = 'HD-990160-0001'), 2,
  'Mỗi lần mở vé được ghi nhật ký');
select is((select count(*)::int from public.change_log where op = 'PHONE_VIEW' and new_data::text like '%0905%'), 0,
  'Nhật ký không chứa số điện thoại');
insert into public.change_log (actor, tbl, row_key, op)
  select 'CS-BV', 'orders', 'x', 'PHONE_VIEW' from generate_series(1, 200);
set local role authenticated;
select is(public.order_receipt_phones('HD-990160-0001') ->> 'phone', '090****3101', 'Mở quá nhiều vé trong 1 giờ thì chỉ còn số che');
reset role;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000c03","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.order_receipt_phones('HD-990160-0001')$$, '42501', null, 'Lái xe không có quyền xem vé');
reset role;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000c01","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
select throws_ok($$select * from public.change_log$$, '42501', null, 'Giám đốc cũng chỉ xem nhật ký qua màn đã che');
reset role;

-- Cấp lại mật khẩu
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000c01","role":"authenticated","aal":"aal1"}', true);
set local role authenticated;
select throws_ok($$select public.hr_account_reset('CS-LX', 'quên mật khẩu')$$, '42501', null, 'Không MFA thì từ chối');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000c02","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
select throws_ok($$select public.hr_account_reset('CS-LX', 'quên mật khẩu')$$, '42501', null, 'Quầy không cấp lại được');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000c05","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
select throws_ok($$select public.hr_account_reset('CS-GD', 'thử chiếm')$$, '42501', null, 'Không đủ quyền phân quyền thì không đụng được giám đốc');
select throws_ok($$select public.hr_account_reset('CS-KT', 'thử chiếm')$$, '42501', null, 'Kế toán cũng được bảo vệ');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000c01","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
select throws_ok($$select public.hr_account_reset('CS-GD', 'tự cấp')$$, 'P0001', null, 'Không tự cấp cho mình');
select throws_ok($$select public.hr_account_reset('CS-LX', '')$$, 'P0001', null, 'Phải có lý do');
select throws_ok($$select public.hr_account_reset('CS-MOI', 'quên mật khẩu')$$, 'P0001', null, 'Chưa kích hoạt thì dùng mã kích hoạt');
select is(public.hr_account_reset('CS-LX', 'quên mật khẩu'), '00000000-0000-0000-0000-000000000c03'::uuid, 'Giám đốc cấp lại được, trả đúng tài khoản cần xoá');
reset role;

-- máy chủ xoá tài khoản đăng nhập -> nhân viên về "chưa kích hoạt", cấp mã mới được
delete from auth.users where id = '00000000-0000-0000-0000-000000000c03';
set local role authenticated;
select lives_ok($$select public.hr_activation_reset('CS-LX')$$, 'Sau khi xoá tài khoản thì cấp được mã mới');
reset role;
select ok((select auth_user_id is null and activation_code ~ '^[0-9]{6}$' from public.staff where code = 'CS-LX'), 'Chờ kích hoạt lại bằng mã mới');
select is((select count(*)::int from public.change_log where op = 'ACCOUNT_RESET' and row_key = 'CS-LX'), 1, 'Có nhật ký cấp lại mật khẩu');

select * from finish();
rollback;
