-- Quầy gõ số khách CTV → hiện tên CTV (không báo CTV); mua vé → báo CTV; tự gắn CTV khi trùng SĐT.
begin;
-- 0102: quầy phải vào ca mới bán vé; test này không kiểm điều đó (xem test 65)
insert into public.app_settings (key, value) values ('counter_need_checkin', '0') on conflict (key) do update set value = '0';
select no_plan();
insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('NT-CTV', 'NT CTV An', '0999100001', 'CTV', 'ctv', '1', false),
  ('NT-CTV2', 'NT CTV Binh', '0999100002', 'CTV', 'ctv', '1', false),
  ('NT-BV', 'NT Bán vé', '0999100003', 'Bán vé', 'ban_ve', '1', false),
  ('NT-LX', 'NT Lái xe', '0999100004', 'Lái xe', 'lai_xe', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000e21', 'ctv@nt.local', '{"phone":"0999100001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000e22', 'ctv2@nt.local', '{"phone":"0999100002","code":"1"}'),
  ('00000000-0000-0000-0000-000000000e23', 'bv@nt.local', '{"phone":"0999100003","code":"1"}'),
  ('00000000-0000-0000-0000-000000000e24', 'lx@nt.local', '{"phone":"0999100004","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('NT1', 'Gói NT', 'Nhóm 1', 60, 300000);
insert into public.ctv_leads (id, ctv_code, customer_name, phone, guests, route_code) values
  ('00000000-0000-0000-0000-0000000e2e01', 'NT-CTV', 'Chị Lan', '0905123456', 2, 'NT1'),
  ('00000000-0000-0000-0000-0000000e2e02', 'NT-CTV', 'Anh Nam', '0905777888', 3, 'NT1');

-- Lái xe không có quyền
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000e24","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.lead_match_phone('0905123456')$$, '42501', null, 'Lái xe KHÔNG dùng so khớp SĐT khách CTV');
reset role;

-- Quầy gõ đủ số
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000e23","role":"authenticated"}', true);
set local role authenticated;
select is(public.lead_match_phone('0905123456') -> 'match' ->> 'ctv_name', 'NT CTV An', 'Gõ đúng số → hiện tên CTV');
select is(public.lead_match_phone('0905123456') -> 'match' ->> 'phone_masked', '090****456', 'SĐT chỉ dạng che');
select ok(public.lead_match_phone('0905123456')::text !~ '0905123456', 'Không lộ SĐT đủ');
select is(public.lead_match_phone('0900000000') -> 'match', 'null'::jsonb, 'Số không phải khách CTV → không có');
select is(public.lead_match_phone('09051')  -> 'match', 'null'::jsonb, 'Chưa gõ đủ số → không có');
reset role;
select is((select count(*)::int from public.ctv_notifications where ctv_code = 'NT-CTV'), 0, 'Quầy gõ số chỉ hiện tên CTV, CTV CHƯA nhận thông báo nào');

-- Bán vé cho khách trùng SĐT nhưng quầy không chọn CTV: máy chủ tự gắn
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000e23","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.sell_order('00000000-0000-0000-0000-0000000e2e11'::uuid, 'Cửa Hiển Nhơn', 2, 'NT1', 'Tiền mặt', 'Khách tự đến', null, null, '0905777888')$$, 'Bán vé cho khách trùng SĐT khách CTV');
reset role;
select is((select ctv_code from public.orders where request_id = '00000000-0000-0000-0000-0000000e2e11'), 'NT-CTV', 'Đơn tự gắn CTV');
select is((select source from public.orders where request_id = '00000000-0000-0000-0000-0000000e2e11'), 'CTV', 'Nguồn khách tự chuyển thành CTV');
select is((select status from public.ctv_leads where id = '00000000-0000-0000-0000-0000000e2e02'), 'da_mua', 'Khách CTV chuyển sang đã mua');
select is((select count(*)::int from public.ctv_notifications where kind = 'da_mua' and ctv_code = 'NT-CTV'), 1, 'CTV nhận thông báo "đã mua vé"');

-- CTV đọc thông báo của mình; CTV khác không thấy
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000e21","role":"authenticated"}', true);
set local role authenticated;
select is((public.my_notifications() ->> 'unread')::int, 1, 'CTV có 1 thông báo chưa đọc (đã mua vé)');
select lives_ok($$select public.notifications_mark_read()$$, 'CTV đánh dấu đã đọc');
select is((public.my_notifications() ->> 'unread')::int, 0, 'Còn 0 chưa đọc');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000e22","role":"authenticated"}', true);
set local role authenticated;
select is((public.my_notifications() ->> 'unread')::int, 0, 'CTV khác không thấy thông báo của người khác');
select is((select count(*)::int from public.ctv_notifications), 0, 'RLS: CTV khác không đọc được bảng thông báo của người khác');
reset role;
select * from finish();
rollback;
