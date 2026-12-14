-- Tra cứu ai chạy chuyến khi khách phàn nàn.
begin;
select no_plan();
insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('TC-LX', 'TC Lái xe', '0998000001', 'Lái xe', 'lai_xe', '1', false),
  ('TC-LX2', 'TC Lái xe hai', '0998000002', 'Lái xe', 'lai_xe', '1', false),
  ('TC-KT', 'TC Kỹ thuật', '0998000003', 'Kỹ thuật', 'ky_thuat', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000d11', 'lx@tc.local', '{"phone":"0998000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000d13', 'kt@tc.local', '{"phone":"0998000003","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('TC1', 'Gói TC', 'Nhóm 1', 60, 300000);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, paid, payment_method, counter, started_at, driver_codes, vehicle_codes, customer_phone) values
  ('TC-0001', 'TC1', 2, 1, 300000, 'Hoàn tất', true, 'Tiền mặt', 'Q1', now() - interval '2 hours', 'TC-LX2', '12', '0905123456'),
  ('TC-0002', 'TC1', 2, 1, 300000, 'Hủy', true, 'Tiền mặt', 'Q1', null, null, null, '0905999456');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000d13","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.trip_lookup('456')$$, '42501', null, 'Kỹ thuật KHÔNG tra chuyến');
reset role;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000d11","role":"authenticated"}', true);
set local role authenticated;
select is(jsonb_array_length(public.trip_lookup('456') -> 'rows'), 1, 'Lái xe tra 3 số cuối → thấy chuyến (đơn hủy bị loại)');
select is(public.trip_lookup('456') -> 'rows' -> 0 ->> 'drivers', 'TC Lái xe hai', 'Thấy tên lái xe chạy chuyến');
select is(public.trip_lookup('456') -> 'rows' -> 0 ->> 'cars', '12', 'Thấy số xe');
select is(public.trip_lookup('456') -> 'rows' -> 0 ->> 'phone_masked', '090****456', 'SĐT chỉ dạng che');
select ok(public.trip_lookup('456')::text !~ '0905123456', 'Không lộ SĐT đủ');
select is(public.trip_lookup('0905123456') -> 'rows' -> 0 ->> 'code', 'TC-0001', 'Gõ cả số SĐT vẫn ra chuyến');
select is(public.trip_lookup('+84 905 123 456') -> 'rows' -> 0 ->> 'code', 'TC-0001', 'Gõ kiểu +84 cũng ra');
select ok(public.trip_lookup('0905123456')::text !~ '0905123456', 'Gõ cả số nhưng kết quả vẫn che SĐT');
select throws_ok($$select public.trip_lookup('12345')$$, 'P0001', null, 'Số lưng chừng (5 số) bị từ chối');
select throws_ok($$select public.trip_lookup('12')$$, 'P0001', null, 'Quá ngắn bị từ chối');
select is(jsonb_array_length(public.trip_lookup('TC-0001') -> 'rows'), 1, 'Tra theo mã vé');
reset role;
select ok(exists (select 1 from public.change_log where op = 'PHONE_LOOKUP' and actor = 'TC-LX'), 'Tra theo SĐT có nhật ký');
select * from finish();
rollback;
