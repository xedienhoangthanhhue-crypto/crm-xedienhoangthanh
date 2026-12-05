-- M08 Đội xe: danh sách, thêm/sửa, trạng thái, nhập nhiều chỉ thêm, ngừng xe.
begin;
select no_plan();

insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('DX-KT', 'DX Kỹ thuật', '0991000001', 'Kỹ thuật', 'ky_thuat', '1', false),
  ('DX-BV', 'DX Quầy', '0991000002', 'Bán vé', 'ban_ve', '1', false),
  ('DX-L1', 'DX Lái 1', '0991000003', 'Lái xe', 'lai_xe', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000501', 'kt@dx.local', '{"phone":"0991000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000502', 'bv@dx.local', '{"phone":"0991000002","code":"1"}'),
  ('00000000-0000-0000-0000-000000000503', 'l1@dx.local', '{"phone":"0991000003","code":"1"}');
insert into public.vehicles (code, status, battery, seats) values ('XA1', 'Sẵn sàng', 90, 7), ('XA2', 'Đang chạy', 80, 7);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000501","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.fleet_save(' xb 7 ', '75HC 00077', 7, 'Sẵn sàng', 'DX Lái 1', 'xe mới', null, true)$$, 'Kỹ thuật thêm xe (mã được chuẩn hóa)');
select is((select count(*)::int from public.vehicles where code = 'XB7'), 1, 'Mã xe in hoa, bỏ khoảng trắng');
select throws_ok($$select public.fleet_save('XB7', null, 7, 'Sẵn sàng', null, null, null, true)$$, 'P0001', null, 'Thêm trùng số hiệu bị từ chối');
select throws_ok($$select public.fleet_save('bad code!', null, 7, 'Sẵn sàng', null, null, null, true)$$, 'P0001', null, 'Số hiệu có ký tự lạ bị từ chối');
select lives_ok($$select public.fleet_save('XB7', '75HC 00078', 16, 'Đang sạc', null, 'đổi', '2027-01-01', false)$$, 'Sửa xe');
select is((select seats from public.vehicles where code = 'XB7'), 16, 'Số chỗ đã sửa');
select lives_ok($$select public.fleet_save('XA2', null, 7, 'Bảo trì', null, null, null, false)$$, 'Sửa xe đang chạy không lỗi');
select is((select status from public.vehicles where code = 'XA2'), 'Đang chạy', 'Xe đang chạy giữ trạng thái');
select is((select (public.fleet_import('[{"code":"xc1","plate":"P1","seats":7},{"code":"XA1"},{"code":""}]'::jsonb)) ->> 'added'), '1', 'Nhập nhiều: thêm 1 xe mới');
select is((select count(*)::int from public.vehicles where code = 'XA1'), 1, 'Xe trùng bị bỏ qua, không ghi đè');
select throws_ok($$select public.fleet_retire('XA2', 'bán xe')$$, 'P0001', null, 'Xe đang chạy không ngừng được');
select throws_ok($$select public.fleet_retire('XB7', 'x')$$, 'P0001', null, 'Ngừng xe phải ghi lý do');
select lives_ok($$select public.fleet_retire('XB7', 'bán xe')$$, 'Ngừng xe có lý do');
reset role;
select is((select status from public.vehicles where code = 'XB7'), 'Ngừng', 'Xe chuyển Ngừng, không xóa cứng');
select ok(exists (select 1 from public.change_log where tbl = 'vehicles' and row_key = 'XB7' and op = 'FLEET_RETIRE'), 'Có nhật ký ngừng xe');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000502","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.fleet_save('XZ', null, 7, 'Sẵn sàng', null, null, null, true)$$, '42501', null, 'Quầy không thêm xe');
select lives_ok($$select public.fleet_set_status('XA1', 'Đang sạc')$$, 'Quầy đổi trạng thái xe');
select throws_ok($$select public.fleet_set_status('XA2', 'Bảo trì')$$, 'P0001', null, 'Xe đang chạy không đổi trạng thái');
select ok((select jsonb_array_length(public.fleet_list() -> 'rows')) >= 3, 'Quầy xem được danh sách đội xe');
reset role;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000503","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.fleet_list()$$, '42501', null, 'Lái xe không xem danh sách đội xe');
select throws_ok($$select public.fleet_set_status('XA1', 'Sẵn sàng')$$, '42501', null, 'Lái xe không đổi trạng thái qua màn Đội xe');
reset role;
select * from finish();
rollback;
