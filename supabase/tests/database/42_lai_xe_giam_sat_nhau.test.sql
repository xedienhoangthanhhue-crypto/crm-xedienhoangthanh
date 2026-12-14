-- Lái xe xem chéo nhau (không SĐT / tiền) và tự báo điểm trả khi đang chạy.
begin;
select no_plan();

insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('GS-L1', 'GS Lái 1', '0995000001', 'Lái xe', 'lai_xe', '1', false),
  ('GS-L2', 'GS Lái 2', '0995000002', 'Lái xe', 'lai_xe', '1', false),
  ('GS-BV', 'GS Kế toán', '0995000003', 'Kế toán', 'ke_toan', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000b01', 'l1@gs.local', '{"phone":"0995000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000b02', 'l2@gs.local', '{"phone":"0995000002","code":"1"}'),
  ('00000000-0000-0000-0000-000000000b03', 'bv@gs.local', '{"phone":"0995000003","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('GS1', 'Gói GS', 'Nhóm 1', 60, 300000);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, paid, payment_method, counter, started_at, driver_codes, vehicle_codes, customer_name, customer_phone) values
  ('GS-0001', 'GS1', 3, 1, 300000, 'Đang chạy', true, 'Tiền mặt', 'Q1', now() - interval '20 minutes', 'GS-L1', '91', 'Khách bí mật', '0901112233');
alter table public.driver_status disable trigger user;
insert into public.driver_status (day, staff_code, car_code, state, order_code, trips)
  values ((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'GS-L1', '91', 'dang_chay', 'GS-0001', 0),
         ((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'GS-L2', '92', 'cho', null, 0);
alter table public.driver_status enable trigger user;

-- Bán vé không xem được
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000b03","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.driver_board()$$, '42501', null, 'Kế toán KHÔNG xem bảng giám sát lái xe');
reset role;

-- Lái xe 2 (không có chuyến) xem được chuyến của lái xe 1
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000b02","role":"authenticated"}', true);
set local role authenticated;
select is(jsonb_array_length(public.driver_board() -> 'running'), 1, 'Lái xe thấy chuyến đang chạy của đồng nghiệp');
select is(public.driver_board() -> 'running' -> 0 ->> 'full_name', 'GS Lái 1', 'Thấy tên lái xe đang chở');
select ok(public.driver_board()::text !~ '0901112233' and public.driver_board()::text !~ 'Khách bí mật' and public.driver_board()::text !~ 'amount',
  'Bảng giám sát KHÔNG có SĐT, tên khách, tiền');
select is(jsonb_array_length(public.driver_board() -> 'trips'), 1, 'Danh sách chuyến trong ngày có chuyến này');
reset role;

-- Lái xe 1 trả khách → điểm trả hiện cho đồng nghiệp (máy chủ ghi khi báo trả khách)
select set_config('app.queue_sys', '1', true);
update public.orders set dropoff_place = 'Hòa Bình' where code = 'GS-0001';
select set_config('app.queue_sys', '0', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000b02","role":"authenticated"}', true);
set local role authenticated;
select is(public.driver_board() -> 'running' -> 0 ->> 'dropoff_place', 'Hòa Bình', 'Đồng nghiệp thấy điểm trả');
select is((public.driver_board() -> 'running' -> 0 ->> 'return_min')::int, 10, 'Thấy số phút về bãi');
reset role;

select * from finish();
rollback;
