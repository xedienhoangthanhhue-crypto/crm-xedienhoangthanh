-- 0101: bảng Điều xe cho biết xe của lái xe đang tạm nghỉ (driver_state).
begin;
select plan(3);
insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('TN-BV', 'TN Quầy', '0958000001', 'Bán vé', 'ban_ve', '1', false),
  ('TN-L1', 'TN Lái 1', '0958000002', 'Lái xe', 'lai_xe', '1', false),
  ('TN-L2', 'TN Lái 2', '0958000003', 'Lái xe', 'lai_xe', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000003b1', 'bv@tn.local', '{"phone":"0958000001","code":"1"}');
insert into public.vehicles (code, status, battery) values ('TN1', 'Sẵn sàng', 90), ('TN2', 'Sẵn sàng', 90), ('TN3', 'Sẵn sàng', 90);
select set_config('app.queue_sys', '1', true);
insert into public.driver_status (day, staff_code, car_code, state, queued_at) values
  ((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'TN-L1', 'TN1', 'tam_nghi', now()),
  ((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'TN-L2', 'TN2', 'cho', now());
select set_config('app.queue_sys', '0', true);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000003b1","role":"authenticated"}', true);
set local role authenticated;
select is((select x ->> 'driver_state' from jsonb_array_elements(public.dispatch_board() -> 'fleet') x where x ->> 'code' = 'TN1'), 'tam_nghi', 'Xe của lái xe tạm nghỉ báo tam_nghi');
select is((select x ->> 'driver_state' from jsonb_array_elements(public.dispatch_board() -> 'fleet') x where x ->> 'code' = 'TN2'), 'cho', 'Xe của lái xe đang chờ báo cho');
select is((select x ->> 'driver_state' from jsonb_array_elements(public.dispatch_board() -> 'fleet') x where x ->> 'code' = 'TN3'), null, 'Xe chưa ai nhận thì để trống');
select * from finish();
rollback;
