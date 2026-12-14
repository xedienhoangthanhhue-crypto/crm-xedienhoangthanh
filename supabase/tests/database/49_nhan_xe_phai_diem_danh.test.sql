-- 0080: nhận xe không còn kiểm lốp/gương/pin; phải điểm danh vào ca trước.
begin;
select no_plan();
insert into public.staff (code, full_name, phone, dept, role, activation_code) values
  ('DD-L1', 'DD Lái 1', '0967000001', 'Lái xe', 'lai_xe', '1'),
  ('DD-L2', 'DD Lái 2', '0967000002', 'Lái xe', 'lai_xe', '1');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000b41', 'l1@dd.local', '{"phone":"0967000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000b42', 'l2@dd.local', '{"phone":"0967000002","code":"1"}');
update public.vehicles set status = 'Bảo trì';
insert into public.vehicles (code, status, battery) values ('DD1', 'Sẵn sàng', 90), ('DD2', 'Sẵn sàng', 80);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000b41","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.driver_take_car('DD1')$$, 'P0001', 'Bạn cần điểm danh vào ca trước khi chọn xe. Bấm nút 📍 Điểm danh rồi chọn Vào ca', 'Chưa điểm danh → không chọn được xe');
select lives_ok($$select public.attendance_checkin('vao', 16.475690, 107.571145, 20)$$, 'Điểm danh vào ca đúng bãi xe');
select is(public.driver_take_car('DD1') ->> 'car', 'DD1', 'Điểm danh xong → chọn xe, không cần kiểm xe / pin');
select is(public.driver_take_car('DD1') ->> 'battery', null, 'Không gửi pin thì không ghi pin');
select lives_ok($$select public.attendance_checkin('ra', 16.475690, 107.571145, 20)$$, 'Ra ca');
reset role;

-- Ra ca rồi thì lái xe khác (chưa điểm danh) vẫn bị chặn; tắt cài đặt thì không chặn
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000b42","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.driver_take_car('DD2')$$, 'P0001', null, 'Lái xe khác chưa điểm danh → từ chối');
reset role;
insert into public.app_settings (key, value) values ('driver_need_checkin', '0') on conflict (key) do update set value = '0';
set local role authenticated;
select is(public.driver_take_car('DD2', 55) ->> 'car', 'DD2', 'Tắt điều kiện điểm danh thì chọn xe được, pin 55 được ghi');
reset role;
select is((select battery from public.vehicles where code = 'DD2'), 55, 'Pin ghi khi có gửi');
select * from finish();
rollback;
