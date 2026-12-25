-- 0099: vé công khai hiện bù giờ tạm tính khi chuyến đang chạy; chuyến chưa quá giờ thì 0.
begin;
select no_plan();
insert into public.routes (code, name, route_group, duration_min, price) values ('TT1', 'Gói thử 30 phút', 'Nhóm 1', 30, 250000);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, paid, started_at) values
  ('HD-990201-0001', 'TT1', 3, 1, 250000, 'Đang chạy', 'Quá giờ', true, now() - interval '45 minutes'),
  ('HD-990201-0002', 'TT1', 3, 1, 250000, 'Đang chạy', 'Đúng giờ', true, now() - interval '10 minutes');
select is((public.public_trip_status((select public_token from public.orders where code = 'HD-990201-0001')) ->> 'live_overtime_min')::int, 15, 'Quá 15 phút');
select is((public.public_trip_status((select public_token from public.orders where code = 'HD-990201-0001')) ->> 'live_overtime_est')::int, 90000, 'Tạm tính 90.000đ (0124)');
select is((public.public_trip_status((select public_token from public.orders where code = 'HD-990201-0002')) ->> 'live_overtime_min')::int, 0, 'Chưa quá giờ thì 0 phút');
select is((public.public_trip_status((select public_token from public.orders where code = 'HD-990201-0002')) ->> 'live_overtime_est')::int, 0, 'Chưa quá giờ thì 0 đồng');
select is((public.public_trip_status((select public_token from public.orders where code = 'HD-990201-0001')) ->> 'overtime_charged')::int, 0, 'Chưa chốt: tiền đã thu vẫn 0');

-- 0128: mức trong bảng giá + đã thu hay chưa, khách (không đăng nhập) xem được
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, paid, overtime_min, overtime_amount, started_at, ended_at, ot_received_at) values
  ('HD-990201-0003', 'TT1', 3, 1, 310000, 'Hoàn tất', 'Trễ 12 phút', true, 12, 60000, now() - interval '42 minutes', now(), null),
  ('HD-990201-0004', 'TT1', 3, 1, 500000, 'Hoàn tất', 'Trễ 40 phút, đã thu', true, 40, 250000, now() - interval '70 minutes', now(), now()),
  ('HD-990201-0005', 'TT1', 3, 1, 297000, 'Hoàn tất', 'Giá cũ', true, 12, 47000, now() - interval '42 minutes', now(), null),
  ('HD-990201-0006', 'TT1', 3, 1, 250000, 'Hoàn tất', 'Trễ 4 phút', true, 4, 0, now() - interval '34 minutes', now(), null);
create temp table _t as select code, public_token as t from public.orders where code like 'HD-990201-%';
grant select on _t to anon;
set local role anon;
select is((select j ->> 'level_from' || '-' || (j ->> 'level_to') || '/' || (j ->> 'overtime_paid') from (select public.public_trip_status((select t from _t where code = 'HD-990201-0003')) j) x), '10-14/false', 'Trễ 12 phút: mức 10–14, chưa thu');
select is((select j ->> 'level_from' || '-' || coalesce(j ->> 'level_to', '') || '/' || (j ->> 'overtime_paid') from (select public.public_trip_status((select t from _t where code = 'HD-990201-0004')) j) x), '30-/true', 'Trễ 40 phút: mức từ 30, đã thu');
select is((select j ->> 'level_from' from (select public.public_trip_status((select t from _t where code = 'HD-990201-0005')) j) x), null, 'Tiền tính giá cũ: không ghi mức theo bảng');
select is((select j ->> 'level_from' from (select public.public_trip_status((select t from _t where code = 'HD-990201-0006')) j) x), null, 'Trễ 4 phút: không có mức');
select is((select j ->> 'level_from' || '-' || (j ->> 'level_to') from (select public.public_trip_status((select t from _t where code = 'HD-990201-0001')) j) x), '15-19', 'Đang chạy quá 15 phút: mức 15–19');
select is((select j ->> 'level_from' from (select public.public_trip_status((select t from _t where code = 'HD-990201-0002')) j) x), null, 'Đang chạy đúng giờ: không có mức');
reset role;
select * from finish();
rollback;
