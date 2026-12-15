-- Màn "Ca làm hôm nay": chỉ người có quyền shift.view xem; đếm đúng điểm danh + xe; không lộ SĐT.
begin;
select no_plan();

insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('SH-DH', 'SH Quản lý xe', '0995000001', 'Điều hành', 'dieu_hanh', '1', false),
  ('SH-BV', 'SH Bán vé',     '0995000002', 'Bán vé',    'ban_ve',    '1', false),
  ('SH-LX1','SH Lái xe 1',   '0995000003', 'Lái xe',    'lai_xe',    '1', false),
  ('SH-LX2','SH Lái xe 2',   '0995000004', 'Lái xe',    'lai_xe',    '1', false),
  ('SH-KT', 'SH Kỹ thuật',   '0995000005', 'Kỹ thuật',  'ky_thuat',  '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000c01', 'dh@sh.local', '{"phone":"0995000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000c02', 'bv@sh.local', '{"phone":"0995000002","code":"1"}');
insert into public.user_permission_overrides (staff_id, perm_key, effect, reason)
  select id, 'shift.view', 'allow', 'thử' from public.staff where code = 'SH-DH';

insert into public.vehicles (code, plate, seats, status) values ('SHX1', '75A-000.01', 7, 'Sẵn sàng')
on conflict (code) do nothing;
-- SH-LX1 đã vào ca 07:00 (giờ VN) và đang chạy xe SHX1; SH-LX2 chưa điểm danh
alter table public.attendance disable trigger user;
insert into public.attendance (staff_code, kind, at, lat, lng, note)
  values ('SH-LX1', 'vao', ((now() at time zone 'Asia/Ho_Chi_Minh')::date + time '07:00') at time zone 'Asia/Ho_Chi_Minh', 16.46, 107.58, 'Bãi thử');
alter table public.attendance enable trigger user;
alter table public.driver_status disable trigger user;
insert into public.driver_status (day, staff_code, car_code, state, trips)
  values ((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'SH-LX1', 'SHX1', 'dang_chay', 3);
alter table public.driver_status enable trigger user;

select ok(not exists (select 1 from public.role_permissions where perm_key = 'shift.view' and role_key <> 'giam_doc'), 'Không vai trò nào có sẵn quyền xem ca (trừ Giám đốc)');

-- Quản lý xem được
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000c01","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.shift_board(null)$$, 'Người có shift.view xem được ca làm');
select is((select x ->> 'car' from jsonb_array_elements(public.shift_board(null) -> 'people') x where x ->> 'code' = 'SH-LX1'), 'SHX1', 'Hiện đúng xe lái xe đang đi');
select is((select x ->> 'state' from jsonb_array_elements(public.shift_board(null) -> 'people') x where x ->> 'code' = 'SH-LX1'), 'dang_chay', 'Hiện đúng trạng thái đang chạy');
select is((select (x ->> 'trips')::int from jsonb_array_elements(public.shift_board(null) -> 'people') x where x ->> 'code' = 'SH-LX1'), 3, 'Hiện đúng số chuyến');
select ok((select x ->> 'vao' from jsonb_array_elements(public.shift_board(null) -> 'people') x where x ->> 'code' = 'SH-LX1') is not null, 'Có giờ vào ca');
select ok((select x ->> 'vao' from jsonb_array_elements(public.shift_board(null) -> 'people') x where x ->> 'code' = 'SH-LX2') is null, 'Người chưa điểm danh không có giờ vào');
select is((select x ->> 'driver' from jsonb_array_elements(public.shift_board(null) -> 'cars') x where x ->> 'code' = 'SHX1'), 'SH Lái xe 1', 'Danh sách xe hiện người đang giữ');
select ok(public.shift_board(null)::text !~ '0995000003', 'KHÔNG có SĐT nhân viên trong kết quả');
select is((select x ->> 'role' from jsonb_array_elements(public.shift_board(null) -> 'people') x where x ->> 'code' = 'SH-KT'), 'ky_thuat', 'Nhân viên kỹ thuật được đếm vào ca làm');
select ok(not exists (select 1 from jsonb_array_elements(public.shift_board(null) -> 'people') x where x ->> 'code' = 'SH-DH'), 'Điều hành không bị đếm');
select throws_ok($$select public.shift_board('1999-01-01')$$, 'P0001', 'Ngày không hợp lệ', 'Ngày vô lý bị từ chối');
reset role;

-- Bán vé (không có quyền) bị từ chối
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000c02","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.shift_board(null)$$, '42501', null, 'Bán vé KHÔNG xem được ca làm');
reset role;

-- Chưa đăng nhập bị từ chối
set local role anon;
select throws_ok($$select public.shift_board(null)$$, '42501', null, 'Anon KHÔNG xem được ca làm');
reset role;

select * from finish();
rollback;
