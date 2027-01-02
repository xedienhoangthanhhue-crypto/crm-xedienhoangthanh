-- 0124: giá bù giờ theo bảng mức; đơn cũ giữ số tiền cũ; bảng giá chỉ đọc.
begin;
select no_plan();
insert into public.staff (code, full_name, phone, dept, role, activation_code) values
  ('BG-BV', 'BG Quầy', '0994000001', 'Bán vé', 'ban_ve', '1'),
  ('BG-DH', 'BG Điều hành', '0994000002', 'Điều hành', 'dieu_hanh', '1');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000f01', 'bv@bg.local', '{"phone":"0994000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000f02', 'dh@bg.local', '{"phone":"0994000002","code":"1"}');

-- ===== từng ranh giới của bảng =====
select is((select string_agg(m || '=' || private.ot_max(400000, 60, m, 1), ' ' order by m)
             from unnest(array[0,5,6,9,10,14,15,19,20,24,25,29,30,59,60,90,300]) m),
  '0=0 5=0 6=30000 9=30000 10=60000 14=60000 15=90000 19=90000 20=120000 24=120000 25=150000 29=150000 30=250000 59=250000 60=250000 90=250000 300=250000',
  'Đủ mọi ranh giới của bảng giá');
select is(private.ot_max(250000, 30, 12, 1), 60000, 'Giá bù giờ không phụ thuộc gói');
select is(private.ot_max(400000, 60, 12, 2), 120000, 'Hai xe: nhân đôi');
select is(private.ot_max(200000, null, 40, 1), 0, 'Gói không có thời lượng: không bù giờ');
select is(private.ot_billed(12), 10, 'Trễ 12 phút tính 10 phút');
select is(private.ot_grace(), 5, 'Trễ tới 5 phút không thu');
-- 0144: riêng gói 30 phút miễn tới 6 phút
select is((select string_agg(d || ':' || m || '=' || private.ot_max(250000, d, m, 1), ' ' order by d, m)
             from unnest(array[30, 60, 90]) d, unnest(array[5, 6, 7, 10]) m),
  '30:5=0 30:6=0 30:7=30000 30:10=60000 60:5=0 60:6=30000 60:7=30000 60:10=60000 90:5=0 90:6=30000 90:7=30000 90:10=60000',
  'Gói 30 phút miễn tới 6 phút, gói 60 và 90 phút tới 5 phút');
select is(private.ot_billed(6) || '|' || private.ot_label(6), '5|Phí phụ trội thời gian sử dụng xe điện (5 phút)', 'Trễ 6 phút: tên dòng hóa đơn 5 phút');

-- ===== bảng giá: đọc được, không ghi được =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000f01","role":"authenticated"}', true);
set local role authenticated;
select is((select count(*)::int from public.overtime_rates), 6, 'Quầy đọc được bảng giá');
select throws_ok($$update public.overtime_rates set amount = 1000$$, '42501', null, 'Quầy không sửa được bảng giá');
select throws_ok($$insert into public.overtime_rates values (1, 1, 1000, 'x')$$, '42501', null, 'Quầy không thêm được mức giá');
reset role;
set local role anon;
select throws_ok($$select * from public.overtime_rates$$, '42501', null, 'Người ngoài không đọc bảng giá');
reset role;

-- ===== hoàn tất chuyến trễ 12 phút; đơn cũ giữ tiền cũ =====
select set_config('request.jwt.claims', '', true);
insert into public.routes (code, name, route_group, duration_min, price) values ('BG1', 'Gói BG', 'Nhóm 1', 60, 400000);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, paid, started_at) values
  ('BG-0001', 'BG1', 4, 1, 400000, 'Đang chạy', true, now() - interval '72 minutes');
insert into public.routes (code, name, route_group, duration_min, price) values ('BG30', 'Gói BG 30', 'Nhóm 1', 30, 250000);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, paid, started_at) values
  ('BG-0030', 'BG30', 4, 1, 250000, 'Đang chạy', true, now() - interval '36 minutes');
insert into public.orders (code, route_code, guests, vehicles_needed, amount, overtime_min, overtime_amount, status, paid, started_at, ended_at) values
  ('BG-0002', 'BG1', 4, 1, 447000, 12, 47000, 'Hoàn tất', true, now() - interval '72 minutes', now());
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000f02","role":"authenticated"}', true);
set local role authenticated;
select is((select (public.trip_preview('BG-0001') ->> 'max_amount')::int), 60000, 'Xem trước: 60.000đ');
select is((select (public.trip_preview('BG-0001') ->> 'counted_min')::int), 10, 'Xem trước: tính 10 phút');
select is((select x ->> 'max_amount' || '|' || (x ->> 'grace_min') from public.trip_preview('BG-0030') x), '0|6', 'Gói 30 phút trễ 6 phút: không thu, ghi miễn tới 6 phút');
select lives_ok($$select public.complete_trip('BG-0030')$$, 'Hoàn tất gói 30 phút trễ 6 phút');
select lives_ok($$select public.complete_trip('BG-0001')$$, 'Hoàn tất chuyến trễ 12 phút');
select is((select (x ->> 'max')::int from jsonb_array_elements(public.overtime_report() -> 'rows') x where x ->> 'code' = 'BG-0002'), 47000,
  'Báo cáo đơn cũ theo giá cũ, không tính lại');
reset role;
select is((select overtime_amount from public.orders where code = 'BG-0030'), 0, 'Gói 30 phút trễ 6 phút: chốt 0đ');
select is((select overtime_amount from public.orders where code = 'BG-0001'), 60000, 'Chuyến mới thu 60.000đ');
select is((select amount from public.orders where code = 'BG-0001'), 460000, 'Tổng đơn = vé + bù giờ');
select is((select overtime_amount from public.orders where code = 'BG-0002'), 47000, 'Đơn đã hoàn tất giữ số tiền cũ');
select * from finish();
rollback;
