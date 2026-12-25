-- 0120: lái xe bấm "Đã về bãi" → xe hết nhãn "Đang về bãi"; chỉ đổi xe của chính mình, đang chạy khách thì từ chối.
begin;
select no_plan();
insert into public.staff (code, full_name, phone, dept, role, activation_code) values
  ('VB-L1', 'VB Lái 1', '0958400001', 'Lái xe', 'lai_xe', '1'),
  ('VB-L2', 'VB Lái 2', '0958400002', 'Lái xe', 'lai_xe', '1'),
  ('VB-L3', 'VB Lái 3', '0958400003', 'Lái xe', 'lai_xe', '1'),
  ('VB-K1', 'VB Kế toán', '0958400004', 'Kế toán', 'ke_toan', '1');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000f1', 'l1@vb.local', '{"phone":"0958400001","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000f2', 'l2@vb.local', '{"phone":"0958400002","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000f3', 'l3@vb.local', '{"phone":"0958400003","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000f4', 'k1@vb.local', '{"phone":"0958400004","code":"1"}');
insert into public.vehicles (code, plate, seats, status, battery, location) values
  ('V91', '75HC-00091', 7, 'Sẵn sàng', 90, 'Đang về bãi · trả khách 09:05'),
  ('V92', '75HC-00092', 7, 'Sẵn sàng', 90, 'Đang về bãi · trả khách 09:05'),
  ('V93', '75HC-00093', 7, 'Đang chạy', 90, 'Đang chạy');
select set_config('app.queue_sys', '1', true);
insert into public.driver_status (day, staff_code, car_code, state) values
  ((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'VB-L1', 'V91', 'nghi'),
  ((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'VB-L2', 'V92', 'nghi'),
  ((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'VB-L3', 'V93', 'dang_chay');
select set_config('app.queue_sys', '0', true);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000f1","role":"authenticated"}', true);
set local role authenticated;
select is(public.driver_arrived() ->> 'changed', 'true', 'Lái xe bấm Đã về bãi → đổi vị trí xe');
select is(public.driver_arrived() ->> 'changed', 'false', 'Bấm lần nữa không đổi gì');
reset role;
select is((select location from public.vehicles where code = 'V91'), 'Bãi xe', 'Xe của mình hết nhãn Đang về bãi');
select is((select location from public.vehicles where code = 'V92'), 'Đang về bãi · trả khách 09:05', 'Xe người khác không bị đổi');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000f3","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.driver_arrived()$$, 'P0001', 'Xe đang chạy khách, trả khách xong mới báo về bãi', 'Đang chạy khách thì từ chối');
reset role;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000f4","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.driver_arrived()$$, '42501', null, 'Kế toán không có quyền');
reset role;
select * from finish();
rollback;
