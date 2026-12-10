-- Bỏ tự động xếp lượt: quầy chọn lái xe cho đơn; gỡ để chọn lại.
begin;
select no_plan();

insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('QC-L1', 'QC Lái 1', '0990000001', 'Lái xe', 'lai_xe', '1', false),
  ('QC-L2', 'QC Lái 2', '0990000002', 'Lái xe', 'lai_xe', '1', false),
  ('QC-L3', 'QC Lái 3', '0990000003', 'Lái xe', 'lai_xe', '1', false),
  ('QC-BV', 'QC Quầy', '0990000004', 'Bán vé', 'ban_ve', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000401', 'l1@qc.local', '{"phone":"0990000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000402', 'l2@qc.local', '{"phone":"0990000002","code":"1"}'),
  ('00000000-0000-0000-0000-000000000404', 'bv@qc.local', '{"phone":"0990000004","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('QR1', 'Gói A', 'Nhóm 1', 60, 300000);
insert into public.vehicles (code, status, battery) values ('QV1', 'Sẵn sàng', 90), ('QV2', 'Sẵn sàng', 80), ('QV3', 'Sẵn sàng', 70);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, paid) values
  ('HD-990109-0001', 'QR1', 3, 1, 300000, 'Chờ điều xe', 'Khách A', true),
  ('HD-990109-0002', 'QR1', 10, 2, 600000, 'Chờ điều xe', 'Khách B', true);
select set_config('app.queue_sys', '1', true);
insert into public.driver_status (day, staff_code, car_code, state, queued_at) values
  ((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'QC-L1', 'QV1', 'cho', now() - interval '2 hours'),
  ((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'QC-L2', 'QV2', 'cho', now() - interval '1 hour'),
  ((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'QC-L3', 'QV3', 'nghi', now());
select set_config('app.queue_sys', '0', true);

select is((select driver_codes from public.orders where code = 'HD-990109-0001'), null, 'Đơn chờ vẫn chưa có lái xe');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000404","role":"authenticated"}', true);
set local role authenticated;
select is((select public.queue_dispatch()), 0, 'Không còn tự động giao theo hàng lượt');
select is((select jsonb_array_length(public.dispatch_board() -> 'ready_drivers')), 3, 'Bảng điều xe liệt kê 3 lái xe đã nhận xe (chờ và chưa báo)');
select throws_ok($$select public.order_assign_drivers('HD-990109-0001', array['QC-L1', 'QC-L2'])$$, 'P0001', null, 'Chọn sai số xe bị từ chối');
select throws_ok($$select public.order_assign_drivers('HD-990109-0001', array['QC-L3'])$$, 'P0001', null, 'Lái xe chưa sẵn sàng bị từ chối');
select lives_ok($$select public.order_assign_drivers('HD-990109-0001', array['QC-L2'])$$, 'Quầy chọn Lái 2 (không cần theo thứ tự đến)');
reset role;
select is((select state from public.driver_status where staff_code = 'QC-L2'), 'toi_luot', 'Lái 2 tới lượt');
select is((select vehicle_codes from public.orders where code = 'HD-990109-0001'), 'QV2', 'Đơn ghi xe của lái xe được chọn');
select is((select state from public.driver_status where staff_code = 'QC-L1'), 'cho', 'Lái 1 vẫn sẵn sàng');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000404","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.order_assign_drivers('HD-990109-0001', array['QC-L1'])$$, 'P0001', null, 'Đơn đã giao thì không giao đè');
select throws_ok($$select public.order_assign_drivers('HD-990109-0002', array['QC-L2', 'QC-L1'])$$, 'P0001', null, 'Lái xe đã được giao đơn khác bị từ chối');
select throws_ok($$select public.order_unassign('HD-990109-0001', 'x')$$, 'P0001', null, 'Gỡ lái xe phải ghi lý do');
select lives_ok($$select public.order_unassign('HD-990109-0001', 'lái xe báo bận')$$, 'Quầy gỡ lái xe');
reset role;
select is((select state from public.driver_status where staff_code = 'QC-L2'), 'cho', 'Lái 2 về sẵn sàng');
select ok((select notice like '%HD-990109-0001%' from public.driver_status where staff_code = 'QC-L2'), 'Lái 2 được báo');
select is((select driver_codes from public.orders where code = 'HD-990109-0001'), null, 'Đơn về lại chưa có lái xe');

-- đoàn 2 xe
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000404","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.order_assign_drivers('HD-990109-0002', array['QC-L1', 'QC-L2'])$$, 'Đoàn 2 xe giao 2 lái xe');
reset role;
select is((select vehicle_codes from public.orders where code = 'HD-990109-0002'), 'QV1, QV2', 'Ghi đủ 2 xe');

-- lái xe không tự giao được
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000401","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.order_assign_drivers('HD-990109-0001', array['QC-L1'])$$, '42501', null, 'Lái xe không được giao đơn');
reset role;
select * from finish();
rollback;
