-- M12: Tổng quan = tổng đơn trong ngày; đơn Hủy không tính; báo cáo kỳ + so sánh; xuất cần MFA.
begin;
select no_plan();

insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('TQ-GD', 'TQ Giám đốc', '0995000001', 'x', 'giam_doc', '1', false),
  ('TQ-L1', 'TQ Lái', '0995000002', 'Lái xe', 'lai_xe', '1', false),
  ('TQ-KT', 'TQ Kế toán', '0995000003', 'x', 'ke_toan', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000901', 'gd@tq.local', '{"phone":"0995000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000902', 'l1@tq.local', '{"phone":"0995000002","code":"1"}'),
  ('00000000-0000-0000-0000-000000000903', 'kt@tq.local', '{"phone":"0995000003","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('TQR', 'Gói TQ', 'Nhóm 1', 60, 300000);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, paid, source, counter, vehicle_codes, driver_codes) values
  ('HD-990130-0001', 'TQR', 14, 2, 600000, 'Hoàn tất', 'A', true, 'CTV', 'Sau Điện Thái Hòa', 'TQ1, TQ2', 'TQ-L1'),
  ('HD-990130-0002', 'TQR', 2, 1, 300000, 'Chờ điều xe', 'B', true, 'Facebook', 'Cửa Hiển Nhơn', null, null),
  ('HD-990130-0003', 'TQR', 2, 1, 300000, 'Hủy', 'C', true, 'Facebook', 'Cửa Hiển Nhơn', null, null),
  ('HD-990130-0004', 'TQR', 3, 1, 300000, 'Hoàn tất', 'D', false, null, 'Sau Điện Thái Hòa', 'TQ1', 'TQ-L1');
update public.orders set created_at = now(), ended_at = case when status = 'Hoàn tất' then now() end where code like 'HD-990130-%';

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000901","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
create temp table _d as select public.dashboard_day() as r;
create temp table _p as select public.report_period(current_date - 6, current_date) as r;
reset role;
select is((select (r -> 'kpi' ->> 'orders')::int from _d), 3, 'Tổng quan: 3 đơn (đơn Hủy không tính)');
select is((select (r -> 'kpi' ->> 'revenue')::int from _d), 900000, 'Doanh thu = đơn đã thu chưa hủy');
select is((select (r -> 'kpi' ->> 'guests')::int from _d), 19, 'Số khách');
select is((select (r -> 'kpi' ->> 'done')::int from _d), 2, 'Chuyến hoàn thành chỉ đơn Hoàn tất');
select is((select (r -> 'waiting')::int from _d), 1, 'Hàng chờ 1 đơn');
select is((select (r -> 'days' -> 0 ->> 'orders')::int from _d), 3, 'Bảng 30 ngày: hôm nay 3 đơn');
select is((select jsonb_array_length(r -> 'days') from _d), 30, 'Bảng 30 ngày đủ 30 dòng');
select is((select (e ->> 'orders')::int from _d, jsonb_array_elements(r -> 'sources') e where e ->> 'name' = 'CTV'), 1, 'Theo nguồn: CTV 1 đơn');
select is((select (r -> 'cur' ->> 'revenue')::int from _p), 900000, 'Báo cáo kỳ khớp doanh thu');
select is((select (r -> 'prev' ->> 'orders')::int from _p), 0, 'Kỳ trước chưa có đơn');
select is((select (e ->> 'trips')::int from _p, jsonb_array_elements(r -> 'cars') e where e ->> 'name' = 'TQ1'), 2, 'Số chuyến xe TQ1 = 2 đơn Hoàn tất');
select is((select (e ->> 'trips')::int from _p, jsonb_array_elements(r -> 'drivers') e where e ->> 'code' = 'TQ-L1'), 2, 'Số chuyến lái xe = 2');

-- từ chối
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000902","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.dashboard_day()$$, '42501', null, 'Lái xe không xem tổng quan');
select throws_ok($$select public.report_period(current_date, current_date)$$, '42501', null, 'Lái xe không xem báo cáo');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000903","role":"authenticated","aal":"aal1"}', true);
set local role authenticated;
select lives_ok($$select public.report_period(current_date, current_date)$$, 'Kế toán xem báo cáo');
select throws_ok($$select public.report_period(current_date, current_date, true)$$, '42501', null, 'Xuất báo cáo không MFA bị từ chối');
select throws_ok($$select public.report_period(current_date, current_date - 1)$$, 'P0001', null, 'Kỳ ngược bị từ chối');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000903","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
select lives_ok($$select public.report_period(current_date, current_date, true)$$, 'Có MFA xuất được');
reset role;
select is((select count(*)::int from public.change_log where op = 'EXPORT_REPORT' and actor = 'TQ-KT'), 1, 'Xuất báo cáo được ghi nhật ký');

select * from finish();
rollback;
