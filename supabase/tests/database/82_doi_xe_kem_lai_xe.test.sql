-- 0139: bảng Đội xe kèm tên lái xe nhận xe hôm nay; xe không hoạt động trong ngày được đánh dấu để ẩn.
begin;
select plan(7);
insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('DX-BV', 'DX Quầy', '0959000001', 'Bán vé', 'ban_ve', '1', false),
  ('DX-L1', 'DX Lái Một', '0959000002', 'Lái xe', 'lai_xe', '1', false),
  ('DX-L2', 'DX Lái Hai', '0959000003', 'Lái xe', 'lai_xe', '1', false),
  ('DX-L3', 'DX Lái Ba', '0959000004', 'Lái xe', 'lai_xe', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000008a1', 'bv@dx.local', '{"phone":"0959000001","code":"1"}'),
  ('00000000-0000-0000-0000-0000000008a2', 'l1@dx.local', '{"phone":"0959000002","code":"1"}');
insert into public.vehicles (code, status, battery) values ('DX1', 'Sẵn sàng', 90), ('DX2', 'Sẵn sàng', 90), ('DX3', 'Sẵn sàng', 90);
select set_config('app.queue_sys', '1', true);
insert into public.driver_status (day, staff_code, car_code, state, queued_at) values
  ((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'DX-L1', 'DX1', 'tan_ca', null),
  ((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'DX-L2', 'DX1', 'nghi', null),
  ((now() at time zone 'Asia/Ho_Chi_Minh')::date - 1, 'DX-L3', 'DX2', 'nghi', null);
select set_config('app.queue_sys', '0', true);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000008a1","role":"authenticated"}', true);
set local role authenticated;
create temp table _f as select x ->> 'code' as code, x from jsonb_array_elements(public.dispatch_board() -> 'fleet') x;
select is((select x ->> 'driver' from _f where code = 'DX1'), 'DX Lái Hai', 'Hai người cùng nhận một xe trong ngày: lấy người còn trong ca');
select is((select x ->> 'driver_state' from _f where code = 'DX1'), 'nghi', 'Trạng thái đi cùng đúng người đó');
select is((select x ->> 'worked_today' from _f where code = 'DX1'), 'true', 'Xe có người nhận hôm nay là có hoạt động');
select is((select x ->> 'worked_today' from _f where code = 'DX2'), 'false', 'Người nhận xe hôm qua không tính cho hôm nay');
select is((select x ->> 'driver' from _f where code = 'DX2'), '', 'Không hiện tên lái xe hôm qua');
select is((select x ->> 'worked_today' from _f where code = 'DX3'), 'false', 'Xe chưa ai nhận là không hoạt động');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000008a2","role":"authenticated"}', true);
select throws_ok('select public.dispatch_board()', '42501', null, 'Lái xe không xem được bảng điều xe');
select * from finish();
rollback;
