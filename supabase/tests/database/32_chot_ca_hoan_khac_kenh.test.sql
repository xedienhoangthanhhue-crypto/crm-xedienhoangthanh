-- Chốt ca: tiền hoàn chia đúng kênh; chưa nhận tiền bù giờ thì chưa chốt ca; chấm công/khách hàng không ghi thẳng.
begin;
select no_plan();

insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('HK-BV', 'HK Quầy', '0993000001', 'Bán vé', 'ban_ve', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000901', 'bv@hk.local', '{"phone":"0993000001","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('HK1', 'Gói HK', 'Nhóm 1', 60, 300000);

-- 1) Khách trả tiền mặt, hủy, kế toán hoàn bằng chuyển khoản: két tiền mặt còn giữ, chuyển khoản đã chi
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, paid, payment_method, counter) values
  ('HD-990111-0001', 'HK1', 2, 1, 300000, 'Hủy', 'A', true, 'Tiền mặt', 'Cửa Hiển Nhơn');
insert into public.order_adjustments (order_code, kind, amount, old_amount, new_amount, reason, settled, settled_at, settled_method)
  values ('HD-990111-0001', 'hoan', 300000, 300000, 0, 'Hủy thử', true, now(), 'Chuyển khoản QR');
update public.orders set created_at = now() where code like 'HD-990111-%';
select is((private.shift_expected((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'Cửa Hiển Nhơn') ->> 'cash_refund')::int, 300000, 'Hoàn khác kênh: tiền mặt còn nằm trong két');
select is((private.shift_expected((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'Cửa Hiển Nhơn') ->> 'transfer_refund')::int, -300000, 'Hoàn khác kênh: chuyển khoản đã chi ra');

-- 2) Đơn tiền mặt 300.000 + thu thêm QR 150.000, hủy, chưa chi hoàn: chia theo kênh khách đã trả
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, paid, payment_method, counter) values
  ('HD-990111-0002', 'HK1', 2, 1, 450000, 'Hủy', 'B', true, 'Tiền mặt', 'Cửa Hiển Nhơn');
insert into public.order_adjustments (order_code, kind, amount, old_amount, new_amount, method, reason)
  values ('HD-990111-0002', 'thu_them', 150000, 300000, 450000, 'Chuyển khoản QR', 'Nâng gói thử');
insert into public.order_adjustments (order_code, kind, amount, old_amount, new_amount, reason)
  values ('HD-990111-0002', 'hoan', 450000, 450000, 0, 'Hủy thử');
update public.orders set created_at = now() where code like 'HD-990111-%';
select is((private.shift_expected((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'Cửa Hiển Nhơn') ->> 'cash_refund')::int, 600000, 'Hoàn đơn đã nâng gói: phần tiền mặt 300.000 cộng vào két tiền mặt');
select is((private.shift_expected((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'Cửa Hiển Nhơn') ->> 'transfer_refund')::int, -150000, 'Hoàn đơn đã nâng gói: phần QR 150.000 cộng vào chuyển khoản');

-- 3) Còn tiền bù giờ lái xe chưa nộp quầy: không chốt ca
insert into public.orders (code, route_code, guests, vehicles_needed, amount, overtime_amount, status, customer_name, paid, payment_method, counter, ended_at) values
  ('HD-990111-0003', 'HK1', 2, 1, 400000, 100000, 'Hoàn tất', 'C', true, 'Tiền mặt', 'Cửa Hiển Nhơn', now());
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000901","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.shift_close('Cửa Hiển Nhơn', null, 0, 0, 'thử')$$, 'P0001', null, 'Bù giờ chưa nộp → không chốt ca');
reset role;
update public.orders set ot_received_at = now(), ot_method = 'Tiền mặt' where code = 'HD-990111-0003';
set local role authenticated;
select lives_ok($$select public.shift_close('Cửa Hiển Nhơn', null, 0, 0, 'thử')$$, 'Nhận đủ bù giờ → chốt ca được');

-- 4) Chấm công / khách hàng không ghi thẳng
select throws_ok($$insert into public.attendance (kind, lat, lng, distance_m) values ('vao', 16.46, 107.58, 0)$$, '42501', null, 'Không ghi thẳng bảng chấm công');
select throws_ok($$insert into public.customers (phone, full_name) values ('0900000000', 'x')$$, '42501', null, 'Không ghi thẳng bảng khách hàng');
reset role;
select * from finish();
rollback;
