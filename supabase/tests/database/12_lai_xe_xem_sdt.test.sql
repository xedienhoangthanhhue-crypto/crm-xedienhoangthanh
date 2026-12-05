-- Lái xe chỉ xem được SĐT của đơn mình đang giữ; có nhật ký; hết chuyến thì không xem được.
begin;
select no_plan();

insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('SD-L1', 'SD Lái 1', '0959000001', 'Lái xe', 'lai_xe', '1', false),
  ('SD-L2', 'SD Lái 2', '0959000002', 'Lái xe', 'lai_xe', '1', false),
  ('SD-BV', 'SD Quầy', '0959000003', 'Bán vé', 'ban_ve', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000f1', 'l1@sd.local', '{"phone":"0959000001","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000f2', 'l2@sd.local', '{"phone":"0959000002","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000f3', 'bv@sd.local', '{"phone":"0959000003","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('ST1', 'Gói thử 60 phút', 'Nhóm 1', 60, 300000);
insert into public.vehicles (code, status, battery) values ('SD1', 'Sẵn sàng', 90);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, customer_phone, paid, vehicle_codes, driver_codes) values
  ('HD-990105-0001', 'ST1', 2, 1, 300000, 'Chờ điều xe', 'Khách A', '0905123101', true, 'SD1', 'SD-L1');
select set_config('app.queue_sys', '1', true);
insert into public.driver_status (day, staff_code, car_code, state, order_code, queued_at)
values ((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'SD-L1', 'SD1', 'toi_luot', 'HD-990105-0001', now());
insert into public.driver_status (day, staff_code, car_code, state, queued_at)
values ((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'SD-L2', null, 'cho', now());
select set_config('app.queue_sys', '0', true);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000f1","role":"authenticated"}', true);
set local role authenticated;
select is((select public.driver_customer_phone()), '0905123101', 'Lái xe đang giữ đơn xem được SĐT khách');
reset role;
select is((select count(*)::int from public.change_log where op = 'PHONE_VIEW' and actor = 'SD-L1' and row_key = 'HD-990105-0001'), 1, 'Mỗi lần xem được ghi nhật ký');
select is((select count(*)::int from public.change_log where op = 'PHONE_VIEW' and new_data::text like '%0905%'), 0, 'Nhật ký không chứa số điện thoại');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000f2","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.driver_customer_phone()$$, 'P0001', null, 'Lái xe không có khách thì không xem được');
reset role;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000f3","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.driver_customer_phone()$$, '42501', null, 'Người không phải lái xe không dùng hàm này');
reset role;

-- hết chuyến: về nghỉ; đơn chưa Hoàn tất → không xem được
select set_config('app.queue_sys', '1', true);
update public.driver_status set state = 'nghi', order_code = null where staff_code = 'SD-L1';
select set_config('app.queue_sys', '0', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000f1","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.driver_customer_phone()$$, 'P0001', null, 'Đơn chưa hoàn tất, hết giữ → không xem được');
reset role;

-- đơn Hoàn tất trong 2 ngày → xem được; quá 2 ngày → không
alter table public.orders disable trigger user;
update public.orders set status = 'Hoàn tất', started_at = now() - interval '2 hours', ended_at = now() - interval '1 hour' where code = 'HD-990105-0001';
alter table public.orders enable trigger user;
set local role authenticated;
select is((select public.driver_customer_phone()), '0905123101', 'Xong chuyến 1 giờ vẫn xem được SĐT');
reset role;
alter table public.orders disable trigger user;
update public.orders set ended_at = now() - interval '3 days' where code = 'HD-990105-0001';
alter table public.orders enable trigger user;
set local role authenticated;
select throws_ok($$select public.driver_customer_phone()$$, 'P0001', null, 'Quá 2 ngày sau chuyến không xem được');
reset role;
alter table public.orders disable trigger user;
update public.orders set ended_at = now() - interval '1 hour' where code = 'HD-990105-0001';
alter table public.orders enable trigger user;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000f2","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.driver_customer_phone()$$, 'P0001', null, 'Không phải chuyến của mình thì không xem');
reset role;

select * from finish();
rollback;
