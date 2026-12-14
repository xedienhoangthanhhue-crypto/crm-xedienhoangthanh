-- 0081: báo cáo quầy vé chi tiết: tiền, số xe, từng gói, từng đơn; xuất file cần quyền riêng (+ MFA).
begin;
select no_plan();
insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('BQ-BV', 'BQ Bán vé', '0968000001', 'Bán vé', 'ban_ve', '1', false),
  ('BQ-LX', 'BQ Lái xe', '0968000002', 'Lái xe', 'lai_xe', '1', false),
  ('BQ-DH', 'BQ Điều hành', '0968000003', 'x', 'dieu_hanh', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000c51', 'bv@bq.local', '{"phone":"0968000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000c52', 'lx@bq.local', '{"phone":"0968000002","code":"1"}'),
  ('00000000-0000-0000-0000-000000000c53', 'dh@bq.local', '{"phone":"0968000003","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values
  ('BQ1', 'Gói BQ 60', 'Nhóm 1', 60, 400000), ('BQ2', 'Gói BQ 90', 'Nhóm 1', 90, 600000);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, customer_phone, paid, source, counter, payment_method, vehicle_codes, driver_codes) values
  ('HD-990131-0001', 'BQ1', 14, 2, 800000, 'Hoàn tất', 'A', '0905123456', true, 'CTV', 'Sau Điện Thái Hòa', 'Tiền mặt', 'BQ1X, BQ2X', 'BQ-LX'),
  ('HD-990131-0002', 'BQ2', 2, 1, 600000, 'Chờ điều xe', 'B', null, true, 'Khách tự đến', 'Cửa Hiển Nhơn', 'Chuyển khoản QR', null, null),
  ('HD-990131-0003', 'BQ1', 2, 1, 400000, 'Hủy', 'C', null, true, 'Khách tự đến', 'Cửa Hiển Nhơn', 'Tiền mặt', null, null),
  ('HD-990131-0004', 'BQ1', 3, 1, 400000, 'Đang chạy', 'D', null, true, 'Khách tự đến', 'Sau Điện Thái Hòa', 'Tiền mặt', 'BQ1X', 'BQ-LX');
update public.orders set created_at = now() where code like 'HD-990131-%';

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000c52","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.counter_report((now() at time zone 'Asia/Ho_Chi_Minh')::date, (now() at time zone 'Asia/Ho_Chi_Minh')::date)$$, '42501', null, 'Lái xe KHÔNG xem báo cáo quầy vé');
reset role;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000c51","role":"authenticated"}', true);
set local role authenticated;
create temp table _r as select public.counter_report((now() at time zone 'Asia/Ho_Chi_Minh')::date, (now() at time zone 'Asia/Ho_Chi_Minh')::date) as r;
grant select on _r to public;
select is((select (r -> 'summary' ->> 'orders')::int from _r), 3, 'Bán vé: 3 đơn (đơn hủy không tính)');
select is((select (r -> 'summary' ->> 'cars')::int from _r), 4, 'Số xe đi = 2 + 1 + 1');
select is((select (r -> 'summary' ->> 'amount')::int from _r), 1800000, 'Tổng tiền vé');
select is((select (r -> 'summary' ->> 'cash')::int from _r), 1200000, 'Tiền mặt');
select is((select (r -> 'summary' ->> 'transfer')::int from _r), 600000, 'Chuyển khoản');
select is((select (r -> 'summary' ->> 'cancelled')::int from _r), 1, 'Số đơn hủy');
select is((select jsonb_array_length(r -> 'routes') from _r), 2, 'Có 2 gói');
select is((select (x ->> 'orders')::int from _r, jsonb_array_elements(r -> 'routes') x where x ->> 'code' = 'BQ1'), 2, 'Gói BQ1: 2 đơn (không tính hủy)');
select is((select jsonb_array_length(r -> 'rows') from _r), 4, 'Chi tiết có đủ 4 dòng kể cả đơn hủy');
select ok((select r::text !~ '0905123456' from _r), 'Không lộ SĐT đủ');
select throws_ok($$select public.counter_report((now() at time zone 'Asia/Ho_Chi_Minh')::date - 200, (now() at time zone 'Asia/Ho_Chi_Minh')::date)$$, 'P0001', null, 'Kỳ quá 3 tháng bị từ chối');
select throws_ok($$select public.counter_report((now() at time zone 'Asia/Ho_Chi_Minh')::date, (now() at time zone 'Asia/Ho_Chi_Minh')::date, true)$$, '42501', null, 'Xuất file không MFA bị từ chối');
reset role;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000c51","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
select lives_ok($$select public.counter_report((now() at time zone 'Asia/Ho_Chi_Minh')::date, (now() at time zone 'Asia/Ho_Chi_Minh')::date, true)$$, 'Có MFA: quầy vé xuất được');
reset role;
select is((select count(*)::int from public.change_log where op = 'EXPORT_REPORT' and row_key = 'counter_report'), 1, 'Xuất file được ghi nhật ký');

-- Điều hành xem được nhưng không có quyền xuất
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000c53","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
select lives_ok($$select public.counter_report((now() at time zone 'Asia/Ho_Chi_Minh')::date, (now() at time zone 'Asia/Ho_Chi_Minh')::date)$$, 'Điều hành xem được');
select throws_ok($$select public.counter_report((now() at time zone 'Asia/Ho_Chi_Minh')::date, (now() at time zone 'Asia/Ho_Chi_Minh')::date, true)$$, '42501', null, 'Điều hành KHÔNG xuất file');
reset role;
select * from finish();
rollback;
