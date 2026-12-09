-- Công tắc xác thực 2 lớp: mặc định bật; tắt thì quyền nhạy cảm không đòi mã, phân quyền vẫn giữ nguyên.
begin;
select no_plan();

insert into public.staff (code, full_name, phone, dept, role, activation_code) values
  ('MF-GD', 'MF Giám đốc', '0960000001', 'x', 'giam_doc', '1'),
  ('MF-LX', 'MF Lái', '0960000002', 'x', 'lai_xe', '1');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000b11', 'gd@mf.local', '{"phone":"0960000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000b12', 'lx@mf.local', '{"phone":"0960000002","code":"1"}');

select ok(not has_table_privilege('authenticated', 'private.switches', 'insert'), 'Không bật/tắt được qua API');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000b11","role":"authenticated","aal":"aal1"}', true);
select throws_ok($$select private.assert_perm('settings.roles')$$, '42501', 'Thao tác này cần xác thực 2 lớp (MFA)', 'Mặc định vẫn đòi mã');
insert into private.switches (key, value) values ('mfa', 'off') on conflict (key) do update set value = 'off';
select lives_ok($$select private.assert_perm('settings.roles')$$, 'Tắt rồi thì không đòi mã');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000b12","role":"authenticated","aal":"aal1"}', true);
select throws_ok($$select private.assert_perm('settings.roles')$$, '42501', null, 'Người không có quyền vẫn bị từ chối');

select * from finish();
rollback;
