-- 0103: vé công khai chỉ đưa QR + số tiền khi chuyến xong, còn bù giờ chưa thu.
begin;
select plan(14);
insert into public.routes (code, name, route_group, duration_min, price) values ('TT1', 'Gói thử 30 phút', 'Nhóm 1', 30, 250000);
insert into public.app_settings (key, value) values ('bank_code', 'MB'), ('bank_acc', '0123456789'), ('bank_name', 'CONG TY THU')
  on conflict (key) do update set value = excluded.value;
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, paid, started_at, ended_at, overtime_min, overtime_amount) values
  ('HD-990301-0001', 'TT1', 3, 1, 334000, 'Hoàn tất', 'Quá giờ chưa thu', true, now() - interval '50 minutes', now(), 15, 84000),
  ('HD-990301-0002', 'TT1', 3, 1, 250000, 'Hoàn tất', 'Đúng giờ', true, now() - interval '50 minutes', now(), 0, 0),
  ('HD-990301-0003', 'TT1', 3, 1, 334000, 'Đang chạy', 'Đang chạy', true, now() - interval '50 minutes', null, 0, 0);
select is((public.public_trip_status((select public_token from public.orders where code = 'HD-990301-0001')) ->> 'pay_amount')::int, 84000, 'Hoàn tất, bù giờ chưa thu: đưa số tiền');
select is(public.public_trip_status((select public_token from public.orders where code = 'HD-990301-0001')) -> 'pay_bank' ->> 'acc', '0123456789', 'Có tài khoản công ty để tạo QR');
select is((public.public_trip_status((select public_token from public.orders where code = 'HD-990301-0002')) ->> 'pay_amount')::int, 0, 'Đúng giờ: không có số tiền');
select ok(public.public_trip_status((select public_token from public.orders where code = 'HD-990301-0002')) -> 'pay_bank' = 'null'::jsonb, 'Đúng giờ: không lộ tài khoản');
select is((public.public_trip_status((select public_token from public.orders where code = 'HD-990301-0003')) ->> 'pay_amount')::int, 0, 'Đang chạy: chưa có số cuối nên không QR');
update public.orders set ot_collected_at = now() where code = 'HD-990301-0001';
select is((public.public_trip_status((select public_token from public.orders where code = 'HD-990301-0001')) ->> 'pay_amount')::int, 0, 'Lái xe đã thu: hết QR');
select is((public.public_trip_status((select public_token from public.orders where code = 'HD-990301-0001')) ->> 'allowance_min')::int, private.ot_allowance(), 'Có số phút miễn để hiện "đã trừ"');
-- 0116: số xe + tên lái xe chỉ hiện khi xe đã nhận chuyến
insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values ('TT-LX1', 'Lái Xe Thử', '0992000099', 'Lái xe', 'lai_xe', '1', false);
update public.orders set vehicle_codes = '88', driver_codes = 'TT-LX1' where code in ('HD-990301-0001', 'HD-990301-0003');
select is(public.public_trip_status((select public_token from public.orders where code = 'HD-990301-0003')) ->> 'vehicle_codes', '88', 'Đang chạy: hiện số xe (0116)');
select is(public.public_trip_status((select public_token from public.orders where code = 'HD-990301-0003')) ->> 'driver_names', 'Lái Xe Thử', 'Đang chạy: hiện tên lái xe (0116)');
select is(public.public_trip_status((select public_token from public.orders where code = 'HD-990301-0002')) ->> 'driver_names', '', 'Chưa gán xe: tên lái xe rỗng (0116)');
select is(public.public_trip_status((select public_token from public.orders where code = 'HD-990301-0003')) ->> 'driver_phones', '0992000099', 'Đang chạy: hiện SĐT lái xe (0117)');
select is(public.public_trip_status((select public_token from public.orders where code = 'HD-990301-0002')) ->> 'driver_phones', '', 'Chưa gán xe: SĐT lái xe rỗng (0117)');
select ok((public.public_trip_status((select public_token from public.orders where code = 'HD-990301-0003')) ->> 'elapsed_min')::int between 49 and 51, 'Đang chạy 50 phút: hiện đã chạy ~50 phút (0116)');
select is((public.public_trip_status((select public_token from public.orders where code = 'HD-990301-0002')) ->> 'elapsed_min')::int, 0, 'Đã xong: không đếm phút đã chạy (0116)');
select * from finish();
rollback;
