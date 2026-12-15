-- Tổ trưởng chỉ xem giờ vào / ra của người CÙNG TỔ; lái xe thường, bán vé, người chưa có tổ đều bị từ chối.
begin;
select no_plan();

insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader, team) values
  ('TT-TT1', 'TT Tổ trưởng A', '0996000001', 'Lái xe', 'lai_xe', '1', true,  'TT Tổ A'),
  ('TT-A2',  'TT Lái xe A2',   '0996000002', 'Lái xe', 'lai_xe', '1', false, 'TT Tổ A'),
  ('TT-B1',  'TT Lái xe B1',   '0996000003', 'Lái xe', 'lai_xe', '1', false, 'TT Tổ B'),
  ('TT-LX',  'TT Lái xe thường','0996000004', 'Lái xe', 'lai_xe', '1', false, 'TT Tổ A'),
  ('TT-TT0', 'TT Trưởng chưa tổ','0996000005', 'Lái xe', 'lai_xe', '1', true,  null),
  ('TT-BV',  'TT Bán vé',      '0996000006', 'Bán vé', 'ban_ve', '1', false, null);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000d01', 'tt1@tt.local', '{"phone":"0996000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000d02', 'lx@tt.local',  '{"phone":"0996000004","code":"1"}'),
  ('00000000-0000-0000-0000-000000000d03', 'tt0@tt.local', '{"phone":"0996000005","code":"1"}'),
  ('00000000-0000-0000-0000-000000000d04', 'bv@tt.local',  '{"phone":"0996000006","code":"1"}');

alter table public.attendance disable trigger user;
insert into public.attendance (staff_code, kind, at, lat, lng, note) values
  ('TT-A2', 'vao', ((now() at time zone 'Asia/Ho_Chi_Minh')::date + time '07:00') at time zone 'Asia/Ho_Chi_Minh', 16.46, 107.58, 'Bãi thử'),
  ('TT-A2', 'ra',  ((now() at time zone 'Asia/Ho_Chi_Minh')::date + time '11:00') at time zone 'Asia/Ho_Chi_Minh', 16.46, 107.58, 'Bãi thử'),
  ('TT-B1', 'vao', ((now() at time zone 'Asia/Ho_Chi_Minh')::date + time '07:10') at time zone 'Asia/Ho_Chi_Minh', 16.46, 107.58, 'Bãi thử');
alter table public.attendance enable trigger user;

select ok(exists (select 1 from public.role_permissions where role_key = 'to_truong' and perm_key = 'team.view'), 'Vai trò tổ trưởng có quyền team.view');
select ok(not exists (select 1 from public.role_permissions where perm_key = 'team.view' and role_key <> 'to_truong'), 'Chỉ vai trò tổ trưởng có team.view');

-- Tổ trưởng tổ A xem được
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000d01","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.team_board(null)$$, 'Tổ trưởng xem được ca của tổ');
select is(public.team_board(null) ->> 'team', 'TT Tổ A', 'Trả đúng tên tổ');
select ok((select x ->> 'vao' from jsonb_array_elements(public.team_board(null) -> 'people') x where x ->> 'code' = 'TT-A2') is not null, 'Thấy giờ vào của người cùng tổ');
select ok((select x ->> 'ra' from jsonb_array_elements(public.team_board(null) -> 'people') x where x ->> 'code' = 'TT-A2') is not null, 'Thấy giờ ra của người cùng tổ');
select ok(not exists (select 1 from jsonb_array_elements(public.team_board(null) -> 'people') x where x ->> 'code' = 'TT-B1'), 'KHÔNG thấy người của tổ khác');
select ok(exists (select 1 from jsonb_array_elements(public.team_board(null) -> 'people') x where x ->> 'code' = 'TT-TT1'), 'Thấy cả chính mình');
select ok(public.team_board(null)::text !~ '0996000002', 'KHÔNG có SĐT trong kết quả');
select throws_ok($$select public.team_board('1999-01-01')$$, 'P0001', 'Ngày không hợp lệ', 'Ngày vô lý bị từ chối');
reset role;

-- Lái xe thường (không phải tổ trưởng) bị từ chối
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000d02","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.team_board(null)$$, '42501', null, 'Lái xe thường KHÔNG xem được ca của tổ');
reset role;

-- Tổ trưởng chưa được xếp tổ bị từ chối
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000d03","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.team_board(null)$$, '42501', null, 'Tổ trưởng chưa có tổ KHÔNG xem được gì');
reset role;

-- Bán vé bị từ chối
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000d04","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.team_board(null)$$, '42501', null, 'Bán vé KHÔNG xem được ca của tổ');
reset role;

set local role anon;
select throws_ok($$select public.team_board(null)$$, '42501', null, 'Anon KHÔNG xem được ca của tổ');
reset role;

select * from finish();
rollback;
