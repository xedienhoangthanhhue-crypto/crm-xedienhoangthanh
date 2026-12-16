-- 0099: vé công khai hiện bù giờ tạm tính khi chuyến đang chạy; chuyến chưa quá giờ thì 0.
begin;
select plan(5);
insert into public.routes (code, name, route_group, duration_min, price) values ('TT1', 'Gói thử 30 phút', 'Nhóm 1', 30, 250000);
insert into public.app_settings (key, value) values ('overtime_allowance_min', '5'), ('overtime_grace_min', '5')
  on conflict (key) do update set value = excluded.value;
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, paid, started_at) values
  ('HD-990201-0001', 'TT1', 3, 1, 250000, 'Đang chạy', 'Quá giờ', true, now() - interval '45 minutes'),
  ('HD-990201-0002', 'TT1', 3, 1, 250000, 'Đang chạy', 'Đúng giờ', true, now() - interval '10 minutes');
select is((public.public_trip_status((select public_token from public.orders where code = 'HD-990201-0001')) ->> 'live_overtime_min')::int, 15, 'Quá 15 phút');
select is((public.public_trip_status((select public_token from public.orders where code = 'HD-990201-0001')) ->> 'live_overtime_est')::int, 84000, 'Tạm tính 84.000đ (trừ 5 phút miễn)');
select is((public.public_trip_status((select public_token from public.orders where code = 'HD-990201-0002')) ->> 'live_overtime_min')::int, 0, 'Chưa quá giờ thì 0 phút');
select is((public.public_trip_status((select public_token from public.orders where code = 'HD-990201-0002')) ->> 'live_overtime_est')::int, 0, 'Chưa quá giờ thì 0 đồng');
select is((public.public_trip_status((select public_token from public.orders where code = 'HD-990201-0001')) ->> 'overtime_charged')::int, 0, 'Chưa chốt: tiền đã thu vẫn 0');
select * from finish();
rollback;
