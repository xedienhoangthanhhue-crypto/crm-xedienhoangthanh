-- Quầy xem danh sách khách CTV (SĐT che), tra cứu, đưa vào hàng chờ.
begin;
select no_plan();
insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('QC-CTV', 'QC CTV An', '0999200001', 'CTV', 'ctv', '1', false),
  ('QC-BV', 'QC Bán vé', '0999200003', 'Bán vé', 'ban_ve', '1', false),
  ('QC-KT', 'QC Kỹ thuật', '0999200004', 'Kỹ thuật', 'ky_thuat', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000f21', 'ctv@qc.local', '{"phone":"0999200001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000f23', 'bv@qc.local', '{"phone":"0999200003","code":"1"}'),
  ('00000000-0000-0000-0000-000000000f24', 'kt@qc.local', '{"phone":"0999200004","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('QC1', 'Gói QC', 'Nhóm 1', 60, 300000);
insert into public.ctv_leads (id, ctv_code, customer_name, phone, guests, route_code, status) values
  ('00000000-0000-0000-0000-0000000f2e01', 'QC-CTV', 'Chị Lan', '0905123456', 2, 'QC1', 'moi'),
  ('00000000-0000-0000-0000-0000000f2e02', 'QC-CTV', 'Anh Nam', '0905777888', 3, 'QC1', 'moi'),
  ('00000000-0000-0000-0000-0000000f2e03', 'QC-CTV', 'Cô Hoa', '0905999000', 1, 'QC1', 'da_mua');

-- Không quyền
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000f24","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.lead_board(null)$$, '42501', null, 'Kỹ thuật KHÔNG xem bảng khách CTV');
select throws_ok($$select public.lead_to_waitlist('00000000-0000-0000-0000-0000000f2e01')$$, '42501', null, 'Kỹ thuật KHÔNG đưa vào hàng chờ');
reset role;


-- CTV không có quyền waitlist
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000f21","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.lead_to_waitlist('00000000-0000-0000-0000-0000000f2e01')$$, '42501', null, 'CTV KHÔNG đưa khách vào hàng chờ');
reset role;

-- Quầy
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000f23","role":"authenticated"}', true);
set local role authenticated;
select is(jsonb_array_length(public.lead_board(null) -> 'rows'), 3, 'Quầy thấy 3 khách CTV hôm nay');
select is(jsonb_array_length(public.lead_board('456') -> 'rows'), 1, 'Tra 3 số cuối');
select is(jsonb_array_length(public.lead_board('0905777888') -> 'rows'), 1, 'Tra số đủ');
select is(jsonb_array_length(public.lead_board('+84 905 777 888') -> 'rows'), 1, 'Tra số đủ dạng +84');
select is(jsonb_array_length(public.lead_board('hoa') -> 'rows'), 1, 'Tra theo tên khách');
select is(jsonb_array_length(public.lead_board('an') -> 'rows'), 3, 'Tra theo tên CTV');
select ok(public.lead_board(null)::text ~ '0905123456', 'Quầy thấy SĐT đủ (chủ chốt 14/12/2026)');
select is(public.lead_board('456') -> 'rows' -> 0 ->> 'phone_masked', '090****456', 'SĐT che');

select throws_ok($$select public.lead_to_waitlist('00000000-0000-0000-0000-0000000f2e03')$$, 'P0001', null, 'Khách đã mua vé không vào hàng chờ');
select ok((public.lead_to_waitlist('00000000-0000-0000-0000-0000000f2e01') ->> 'seq')::int >= 1, 'Đưa khách chưa mua vào hàng chờ');
select throws_ok($$select public.lead_to_waitlist('00000000-0000-0000-0000-0000000f2e01')$$, 'P0001', 'Khách này đã đăng ký chờ rồi', 'Không đưa trùng');
select is((public.lead_board('456') -> 'rows' -> 0 ->> 'in_waitlist')::boolean, true, 'Bảng báo đã trong hàng chờ');
reset role;
select is((select count(*)::int from public.change_log where op = 'PHONE_VIEW' and tbl = 'ctv_leads'), 1, 'Ghi nhật ký xem SĐT, một dòng trong 10 phút');
select ok(not exists (select 1 from public.change_log where op = 'PHONE_VIEW' and tbl = 'ctv_leads' and new_data::text ~ '0905'), 'Nhật ký không ghi số');

select is((select phone from public.waitlist where customer_name = 'Chị Lan'), '0905123456', 'Hàng chờ giữ đúng SĐT, guests');
select is((select guests from public.waitlist where customer_name = 'Chị Lan'), 2, 'Hàng chờ giữ số khách');
select ok((select note from public.waitlist where customer_name = 'Chị Lan') like 'Khách CTV QC CTV An%', 'Ghi chú có tên CTV');
select * from finish();
rollback;
