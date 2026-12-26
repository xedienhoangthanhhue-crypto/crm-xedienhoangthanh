-- 0134: GPS tự ghi xe về bãi. Quầy ghi được mọi xe, lái xe chỉ xe của mình, tín hiệu cũ hơn lúc trả khách thì bỏ.
begin;
select no_plan();
insert into public.staff (code, full_name, phone, dept, role, activation_code) values
  ('GV-L1', 'GV Lái 1', '0958500001', 'Lái xe', 'lai_xe', '1'),
  ('GV-B1', 'GV Quầy', '0958500002', 'Bán vé', 'ban_ve', '1'),
  ('GV-K1', 'GV Kế toán', '0958500003', 'Kế toán', 'ke_toan', '1');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', 'l1@gv.local', '{"phone":"0958500001","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000a2', 'b1@gv.local', '{"phone":"0958500002","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000a3', 'k1@gv.local', '{"phone":"0958500003","code":"1"}');
insert into public.vehicles (code, plate, seats, status, battery, location, updated_at) values
  ('G91', '75HC-00191', 7, 'Sẵn sàng', 90, 'Đang về bãi · trả khách 09:05', now() - interval '20 minutes'),
  ('G92', '75HC-00192', 7, 'Sẵn sàng', 90, 'Đang về bãi · trả khách 09:05', now() - interval '20 minutes'),
  ('G93', '75HC-00193', 7, 'Đang chạy', 90, 'Đang chạy', now() - interval '20 minutes'),
  ('G94', '75HC-00194', 7, 'Sẵn sàng', 90, 'Đang về bãi · trả khách 09:05', now() - interval '20 minutes'),
  ('G95', '75HC-00195', 7, 'Ngừng', 90, 'Đang về bãi · trả khách 09:05', now() - interval '20 minutes'),
  ('G96', '75HC-00196', 7, 'Sẵn sàng', 90, 'Đang về bãi · trả khách 09:05', now() - interval '20 minutes');
select set_config('app.queue_sys', '1', true);
insert into public.driver_status (day, staff_code, car_code, state) values
  ((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'GV-L1', 'G91', 'nghi');
select set_config('app.queue_sys', '0', true);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
set local role authenticated;
select is(public.cars_arrived_by_gps(jsonb_build_array(
    jsonb_build_object('code', 'G91', 'at', now() - interval '2 minutes'),
    jsonb_build_object('code', 'G92', 'at', now() - interval '2 minutes'))) -> 'cars',
  '["G91"]'::jsonb, 'Lái xe chỉ ghi được xe của mình');
reset role;
select is((select location from public.vehicles where code = 'G91'),
  'Bãi xe · GPS báo lúc ' || to_char((now() - interval '2 minutes') at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI DD/MM'), 'Ghi giờ GPS báo');
select is((select location from public.vehicles where code = 'G92'), 'Đang về bãi · trả khách 09:05', 'Xe người khác không đổi');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a2","role":"authenticated"}', true);
set local role authenticated;
select is(public.cars_arrived_by_gps(jsonb_build_array(
    jsonb_build_object('code', 'G92', 'at', now() - interval '2 minutes'),
    jsonb_build_object('code', 'G93', 'at', now() - interval '2 minutes'),
    jsonb_build_object('code', 'G94', 'at', now() - interval '25 minutes'),
    jsonb_build_object('code', 'G95', 'at', now() - interval '2 minutes'),
    jsonb_build_object('code', 'G96', 'at', now() + interval '1 hour'))) -> 'cars',
  '["G92"]'::jsonb, 'Quầy ghi mọi xe; bỏ xe đang chạy, tín hiệu cũ, xe ngừng, giờ tương lai');
select is(public.cars_arrived_by_gps(jsonb_build_array(jsonb_build_object('code', 'G92', 'at', now()))) -> 'cars',
  '[]'::jsonb, 'Gọi lần nữa không đổi gì');
select throws_ok($$select public.cars_arrived_by_gps('{}'::jsonb)$$, 'P0001', 'Danh sách xe chưa đúng', 'Dữ liệu sai thì từ chối');
reset role;
select is((select location from public.vehicles where code = 'G93'), 'Đang chạy', 'Xe đang chở khách giữ nguyên');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a3","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.cars_arrived_by_gps('[]'::jsonb)$$, '42501', null, 'Kế toán không có quyền');
reset role;
select ok(not has_function_privilege('anon', 'public.cars_arrived_by_gps(jsonb)', 'execute'), 'Khách không gọi được');
select * from finish();
rollback;
