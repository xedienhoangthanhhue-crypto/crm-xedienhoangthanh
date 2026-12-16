-- 0102: quầy vé phải điểm danh VÀO CA mới bán được vé; ra ca thì bán lại bị chặn; điều hành không bị ràng buộc.
begin;
select plan(6);
insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('VC-BV', 'VC Quầy', '0959000001', 'Bán vé', 'ban_ve', '1', false),
  ('VC-DH', 'VC Điều hành', '0959000002', 'Điều hành', 'dieu_hanh', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000004b1', 'bv@vc.local', '{"phone":"0959000001","code":"1"}'),
  ('00000000-0000-0000-0000-0000000004b2', 'dh@vc.local', '{"phone":"0959000002","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('VC1', 'Gói thử', 'Nhóm 1', 30, 250000)
  on conflict (code) do nothing;
insert into public.app_settings (key, value) values ('counter_need_checkin', '1')
  on conflict (key) do update set value = '1';

select is(private.tv_mask('0352314727'), '035****4727', 'Tivi che 3 số giữa như các màn khác');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000004b1","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.sell_order(gen_random_uuid(), 'Sau Điện Thái Hòa', 2, 'VC1', 'Tiền mặt')$$, 'P0001', null, 'Quầy chưa vào ca: không bán được vé');

select public.attendance_checkin('vao', 16.475690, 107.571145, 20);
select lives_ok($$select public.sell_order(gen_random_uuid(), 'Sau Điện Thái Hòa', 2, 'VC1', 'Tiền mặt')$$, 'Quầy đã vào ca: bán được');

select public.attendance_checkin('ra', 16.475690, 107.571145, 20);
reset role;
update public.attendance set at = at + interval '1 minute' where staff_code = 'VC-BV' and kind = 'ra';  -- cùng một giao dịch nên now() trùng nhau
set local role authenticated;
select throws_ok($$select public.sell_order(gen_random_uuid(), 'Sau Điện Thái Hòa', 2, 'VC1', 'Tiền mặt')$$, 'P0001', null, 'Quầy đã ra ca: không bán được nữa');

reset role;
update public.app_settings set value = '0' where key = 'counter_need_checkin';
set local role authenticated;
select lives_ok($$select public.sell_order(gen_random_uuid(), 'Sau Điện Thái Hòa', 2, 'VC1', 'Tiền mặt')$$, 'Tắt cài đặt thì bán được như cũ');

reset role;
update public.app_settings set value = '1' where key = 'counter_need_checkin';
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000004b2","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.sell_order(gen_random_uuid(), 'Sau Điện Thái Hòa', 2, 'VC1', 'Tiền mặt')$$, 'Điều hành không bị ràng buộc điểm danh quầy');
select * from finish();
rollback;
