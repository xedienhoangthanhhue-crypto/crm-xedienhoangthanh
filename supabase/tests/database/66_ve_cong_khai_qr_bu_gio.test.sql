-- 0103: vé công khai chỉ đưa QR + số tiền khi chuyến xong, còn bù giờ chưa thu.
begin;
select plan(7);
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
select * from finish();
rollback;
