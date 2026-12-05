-- M13: phân quyền (MFA, chống leo quyền), ngân hàng, nhật ký che SĐT, chất lượng dịch vụ.
begin;
select no_plan();

insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('CD-GD', 'CD Giám đốc', '0996000001', 'x', 'giam_doc', '1', false),
  ('CD-KT', 'CD Kế toán', '0996000002', 'x', 'ke_toan', '1', false),
  ('CD-BV', 'CD Quầy', '0996000003', 'x', 'ban_ve', '1', false),
  ('CD-LX', 'CD Lái', '0996000004', 'x', 'lai_xe', '1', false),
  ('CD-DH', 'CD Điều hành', '0996000005', 'x', 'dieu_hanh', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000a01', 'gd@cd.local', '{"phone":"0996000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000a02', 'kt@cd.local', '{"phone":"0996000002","code":"1"}'),
  ('00000000-0000-0000-0000-000000000a03', 'bv@cd.local', '{"phone":"0996000003","code":"1"}'),
  ('00000000-0000-0000-0000-000000000a04', 'lx@cd.local', '{"phone":"0996000004","code":"1"}'),
  ('00000000-0000-0000-0000-000000000a05', 'dh@cd.local', '{"phone":"0996000005","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('CDR', 'Gói CD', 'Nhóm 1', 60, 300000);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, customer_phone, paid)
  values ('HD-990140-0001', 'CDR', 2, 1, 300000, 'Chờ điều xe', 'A', '0905123101', true);

-- ===== Giám đốc có MFA =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000a01","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
select lives_ok($$select public.role_perm_set('ke_toan', 'fleet.view', true, 'Cho kế toán xem đội xe')$$, 'Giám đốc cấp quyền cho vai trò');
select throws_ok($$select public.role_perm_set('giam_doc', 'fleet.view', false, 'thử')$$, 'P0001', null, 'Vai trò Giám đốc cố định');
select throws_ok($$select public.role_perm_set('ke_toan', 'fleet.view', false, '')$$, 'P0001', null, 'Đổi phân quyền thiếu lý do bị từ chối');
select lives_ok($$select public.role_perm_set('ke_toan', 'fleet.view', false, 'Thu hồi')$$, 'Thu hồi quyền');
select lives_ok($$select public.staff_override_set('CD-BV', 'report.view', 'allow', 'Cho xem báo cáo')$$, 'Cho phép riêng một người');
reset role;
select is((select count(*)::int from public.user_effective_permissions e join public.staff s on s.id = e.staff_id where s.code = 'CD-BV' and e.perm_key = 'report.view'), 1, 'Quyền hiệu lực được dựng lại');
set local role authenticated;
select lives_ok($$select public.staff_override_set('CD-BV', 'report.view', 'inherit', 'Kế thừa lại')$$, 'Về kế thừa');
select throws_ok($$select public.staff_override_set('CD-GD', 'report.view', 'deny', 'tự cấm')$$, 'P0001', null, 'Không tự sửa quyền của chính mình');
reset role;

-- ===== Chống leo quyền: kế toán (có MFA, được cấp settings.roles) không cấp quyền mình không có =====
insert into public.user_permission_overrides (staff_id, perm_key, effect, reason, created_by)
  select id, 'settings.roles', 'allow', 'thử', 'CD-GD' from public.staff where code = 'CD-KT';
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000a02","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
select throws_ok($$select public.role_perm_set('lai_xe', 'ticket.sell', true, 'leo quyền')$$, 'P0001', null, 'Không cấp quyền mình không có');
select throws_ok($$select public.role_perm_set('ke_toan', 'report.view', false, 'tự cắt')$$, 'P0001', null, 'Không sửa vai trò của chính mình');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000a02","role":"authenticated","aal":"aal1"}', true);
set local role authenticated;
select throws_ok($$select public.role_perm_set('lai_xe', 'report.view', true, 'thử')$$, '42501', null, 'Đổi phân quyền không MFA bị từ chối');
reset role;

-- ===== Người không có quyền =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000a03","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
select throws_ok($$select public.roles_matrix()$$, '42501', null, 'Quầy không xem ma trận quyền');
select throws_ok($$select public.bank_accounts_save('[]'::jsonb)$$, '42501', null, 'Quầy không sửa ngân hàng');
select throws_ok($$select public.audit_search()$$, '42501', null, 'Quầy không xem nhật ký');
select throws_ok($$select public.settings_get()$$, '42501', null, 'Quầy không xem cấu hình');
reset role;

-- ===== Ngân hàng (giám đốc có settings.bank_accounts qua % ) =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000a01","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
select throws_ok($$select public.bank_accounts_save('[{"bank_code":"BIDV","acc":"12","name":"CTY A","default":true}]'::jsonb)$$, 'P0001', null, 'Số tài khoản quá ngắn bị từ chối');
select throws_ok($$select public.bank_accounts_save('[{"bank_code":"XXX","acc":"123456789","name":"CTY A","default":true}]'::jsonb)$$, 'P0001', null, 'Ngân hàng ngoài danh sách bị từ chối');
select throws_ok($$select public.bank_accounts_save('[{"bank_code":"BIDV","acc":"123456789","name":"CTY A","default":true},{"bank_code":"VCB","acc":"987654321","name":"CA NHAN","default":true}]'::jsonb)$$, 'P0001', null, 'Hai tài khoản mặc định bị từ chối');
select lives_ok($$select public.bank_accounts_save('[{"bank_code":"BIDV","acc":"123456789","name":"CTY HOANG THANH","default":true},{"bank_code":"VCB","acc":"987654321","name":"CA NHAN","default":false}]'::jsonb)$$, 'Lưu 2 tài khoản');
reset role;
select is((select value from public.app_settings where key = 'bank_acc'), '123456789', 'Tài khoản mặc định sao sang bank_acc cho vé / legacy');
select is((select value from public.app_settings where key = 'bank_code'), 'BIDV', 'bank_code theo tài khoản mặc định');

-- ===== Cấu hình chung =====
set local role authenticated;
select lives_ok($$select public.settings_general_save('0234 3999 999', 'Thái Hòa|Chương Đức', 5)$$, 'Lưu cấu hình chung');
select throws_ok($$select public.settings_general_save('abc', '', 5)$$, 'P0001', null, 'SĐT khiếu nại sai bị từ chối');
reset role;
select is((select value from public.app_settings where key = 'overtime_grace_min'), '5', 'Ngưỡng miễn bù giờ đã lưu');

-- ===== Nhật ký che SĐT =====
update public.orders set customer_phone = '0905123199' where code = 'HD-990140-0001';
set local role authenticated;
create temp table _a as select public.audit_search('orders', 'HD-990140-0001', null, null, null, 50) as r;
reset role;
select is((select count(*)::int from _a, jsonb_array_elements(r) e where e::text like '%0905123%'), 0, 'Nhật ký không lộ SĐT khách');
select is((select count(*)::int > 0 from _a, jsonb_array_elements(r) e where e::text like '%090****3199%'), true, 'SĐT che dạng 090****3199 (hiện 4 số cuối)');

-- ===== Chất lượng dịch vụ =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000a03","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.feedback_create('su_co', 2, 'HD-990140-0001', null, null, 'Khách báo xe rung lắc')$$, 'Quầy ghi sự cố');
select throws_ok($$select public.feedback_create('su_co', 9, null, null, null, 'Sao sai')$$, 'P0001', null, 'Số sao ngoài 1–5 bị từ chối');
select throws_ok($$select public.feedback_create('khen', 5, 'HD-KHONG-CO', null, null, 'Khen')$$, 'P0001', null, 'Đơn không tồn tại bị từ chối');
select throws_ok($$select public.feedback_handle(1, 'da_xu_ly', 'xong')$$, '42501', null, 'Quầy không xử lý phản hồi');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000a05","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.feedback_handle((select min(id) from public.service_feedback), 'da_xu_ly', '')$$, 'P0001', null, 'Đã xử lý phải ghi cách xử lý');
select lives_ok($$select public.feedback_handle((select min(id) from public.service_feedback), 'da_xu_ly', 'Đã kiểm tra xe, không có lỗi')$$, 'Điều hành xử lý phản hồi');
select is((select jsonb_array_length(public.feedback_list())), 1, 'Điều hành thấy phản hồi');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000a04","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.feedback_create('khen', 5, null, null, null, 'Lái xe không ghi được')$$, '42501', null, 'Lái xe không ghi phản hồi');
reset role;

select * from finish();
rollback;
