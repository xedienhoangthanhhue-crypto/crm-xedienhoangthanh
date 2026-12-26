-- Quét mã trên vé để chạy; lái xe thu bù giờ; không ghi thẳng bảng (0046).
begin;
select no_plan();

insert into public.staff (code, full_name, phone, dept, role, activation_code) values
  ('QR-L1', 'QR Lái 1', '0970000001', 'x', 'lai_xe', '1'),
  ('QR-L2', 'QR Lái 2', '0970000002', 'x', 'lai_xe', '1'),
  ('QR-KT', 'QR Kế toán', '0970000003', 'x', 'ke_toan', '1');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000a11', 'l1@qr.local', '{"phone":"0970000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000a12', 'l2@qr.local', '{"phone":"0970000002","code":"1"}'),
  ('00000000-0000-0000-0000-000000000a13', 'kt@qr.local', '{"phone":"0970000003","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('QR1', 'Gói A', 'Nhóm 1', 60, 300000);
insert into public.vehicles (code, status, battery) values ('QX1', 'Sẵn sàng', 90);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, paid, payment_method, counter, vehicle_codes, driver_codes) values
  ('HD-990170-0001', 'QR1', 2, 1, 300000, 'Chờ điều xe', 'A', true, 'Tiền mặt', 'Cửa Hiển Nhơn', 'QX1', 'QR-L1'),
  ('HD-990170-0002', 'QR1', 2, 1, 300000, 'Chờ điều xe', 'B', true, 'Tiền mặt', 'Cửa Hiển Nhơn', null, null);
update public.orders set created_at = now() where code like 'HD-990170-%';
select set_config('app.queue_sys', '1', true);
insert into public.driver_status (day, staff_code, car_code, state, order_code, queued_at) values
  ((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'QR-L1', 'QX1', 'toi_luot', 'HD-990170-0001', now());
select set_config('app.queue_sys', '0', true);
create temp table _t as select code, public_token from public.orders where code like 'HD-990170-%';
grant select on _t to authenticated;

select ok(not has_table_privilege('authenticated', 'public.orders', 'update')
      and not has_table_privilege('authenticated', 'public.orders', 'insert')
      and not has_table_privilege('authenticated', 'public.driver_status', 'update'), 'Không ghi thẳng đơn / hàng lượt');
select ok(not has_function_privilege('authenticated', 'public.assign_cars(text, text[])', 'execute'), 'Giao xe tay phải qua hàm có lý do');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000a11","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.driver_pickup((select public_token from _t where code = 'HD-990170-0002'))$$,
  'P0001', 'Vé này của đơn HD-990170-0002 (chờ điều xe), không phải chuyến của bạn (HD-990170-0001)', 'Vé của đơn khác bị từ chối');
select lives_ok($$select public.driver_pickup((select public_token from _t where code = 'HD-990170-0001'))$$, 'Quét đúng vé thì chạy');
select throws_ok($$select public.driver_pickup((select public_token from _t where code = 'HD-990170-0001'))$$, 'P0001', 'Chưa tới lượt của bạn', 'Không quét lại lần hai');
reset role;
select ok((select status = 'Đang chạy' and pickup_scanned_at is not null and started_at is not null from public.orders where code = 'HD-990170-0001'), 'Ghi giờ quét và giờ chạy');

-- trả khách trễ: máy chủ tính bù giờ
select set_config('request.jwt.claims', '', true);
update public.orders set started_at = now() - interval '120 minutes' where code = 'HD-990170-0001';
update public.orders set status = 'Hoàn tất', ended_at = now() where code = 'HD-990170-0001';
update public.orders set overtime_amount = 100000, amount = 400000 where code = 'HD-990170-0001';

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000a12","role":"authenticated"}', true);
set local role authenticated;
select is((select jsonb_array_length(public.driver_ot_due() -> 'rows')), 0, 'Lái khác không thấy');
select throws_ok($$select public.driver_collect_overtime('HD-990170-0001', 'Tiền mặt')$$, 'P0001', 'Đây không phải chuyến của bạn', 'Lái khác không ghi thu được');
reset role;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000a13","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.reconcile_order('HD-990170-0001')$$, 'P0001', 'Đơn HD-990170-0001 lái xe chưa nộp tiền bù giờ', 'Chưa nộp thì chưa đối soát');
select is((select e ->> 'cash' from jsonb_array_elements(public.shift_preview() -> 'counters') e where e ->> 'counter' = 'Cửa Hiển Nhơn')::int,
  600000, 'Ca quầy không tính tiền bù giờ lái xe giữ');
reset role;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000a11","role":"authenticated"}', true);
set local role authenticated;
select is((select public.driver_ot_due() -> 'rows' -> 0 ->> 'amount'), '100000', 'Lái xe thấy số cần thu');
select throws_ok($$select public.driver_collect_overtime('HD-990170-0001', 'Ví')$$, 'P0001', 'Chọn cách khách trả', 'Cách trả lạ bị từ chối');
select lives_ok($$select public.driver_collect_overtime('HD-990170-0001', 'Tiền mặt')$$, 'Lái xe ghi đã thu');
select throws_ok($$select public.driver_collect_overtime('HD-990170-0001', 'Tiền mặt')$$, 'P0001', null, 'Không ghi thu hai lần');
select throws_ok($$select public.ot_receive('HD-990170-0001', null)$$, '42501', null, 'Lái xe không tự xác nhận đã nộp');
reset role;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000a13","role":"authenticated"}', true);
set local role authenticated;
select is((select jsonb_array_length(public.ot_pending())), 1, 'Kế toán thấy khoản lái xe đang giữ');
select lives_ok($$select public.ot_receive('HD-990170-0001', null)$$, 'Kế toán xác nhận đã nhận');
select throws_ok($$select public.ot_receive('HD-990170-0001', null)$$, 'P0001', null, 'Không nhận hai lần');
select lives_ok($$select public.reconcile_order('HD-990170-0001')$$, 'Nộp rồi thì đối soát được');
reset role;

select * from finish();
rollback;
