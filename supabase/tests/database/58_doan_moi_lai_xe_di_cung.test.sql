-- 0094: đoàn nhiều xe, lái xe quét đầu tiên mời lái xe đi cùng; người được mời bấm đồng ý mới nhận vé.
begin;
-- 0102: quầy phải vào ca mới bán vé; test này không kiểm điều đó (xem test 65)
insert into public.app_settings (key, value) values ('counter_need_checkin', '0') on conflict (key) do update set value = '0';
select no_plan();
insert into public.app_settings (key, value) values ('driver_need_checkin', '0') on conflict (key) do update set value = '0';
grant insert, update, delete on public.orders, public.driver_status to authenticated;
create function pg_temp.tok(p_code text) returns uuid language sql security definer as $$
  select public_token from public.orders where code = p_code
$$;

create function pg_temp.inv(p_to text) returns bigint language sql security definer as $f$
  select max(id) from public.group_invites where to_code = p_to
$f$;

insert into public.staff (code, full_name, phone, dept, role, activation_code) values
  ('GM-L1', 'GM Lái 1', '0957000001', 'Lái xe', 'lai_xe', '1'),
  ('GM-L2', 'GM Lái 2', '0957000002', 'Lái xe', 'lai_xe', '1'),
  ('GM-L3', 'GM Lái 3', '0957000003', 'Lái xe', 'lai_xe', '1'),
  ('GM-L4', 'GM Lái 4', '0957000004', 'Lái xe', 'lai_xe', '1'),
  ('GM-BV', 'GM Quầy',  '0957000005', 'Bán vé', 'ban_ve', '1');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', 'l1@gm.local', '{"phone":"0957000001","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000a2', 'l2@gm.local', '{"phone":"0957000002","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000a3', 'l3@gm.local', '{"phone":"0957000003","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000a4', 'l4@gm.local', '{"phone":"0957000004","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000a5', 'bv@gm.local', '{"phone":"0957000005","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('GM1', 'Gói GM', 'Nhóm 1', 60, 300000);
insert into public.vehicles (code, status, battery) values ('GMV1', 'Sẵn sàng', 90), ('GMV2', 'Sẵn sàng', 90), ('GMV3', 'Sẵn sàng', 90), ('GMV4', 'Sẵn sàng', 90);

-- Quầy bán 15 khách → 3 vé
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a5","role":"authenticated"}', true);
set local role authenticated;
create temp table _s as select public.sell_order('cccccccc-0000-0000-0000-000000000001', 'Sau Điện Thái Hòa', 15, 'GM1', 'Tiền mặt', 'Khách tự đến', null, 'Khách GM', '0911333444') as r;
select throws_ok($$select public.driver_group_panel()$$, '42501', null, 'Quầy không xem bảng đoàn của lái xe');
select throws_ok($$select public.driver_group_invite(array['GM-L2'])$$, '42501', null, 'Quầy không mời lái xe');
select throws_ok($$select public.driver_group_answer(1, true)$$, '42501', null, 'Quầy không trả lời lời mời');
reset role;

-- 4 lái xe nhận xe
do $$ declare i int; begin
  for i in 1..4 loop
    perform set_config('request.jwt.claims', format('{"sub":"00000000-0000-0000-0000-0000000000a%s","role":"authenticated"}', i), true);
    set local role authenticated;
    perform public.driver_take_car('GMV' || i, 80, '{"tires":true,"lights":true,"brakes":true,"mirrors":true,"seats":true}'::jsonb);
    reset role;
  end loop;
end $$;

-- Lái 1 chưa chạy vé: chưa mời được
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.driver_group_invite(array['GM-L2'])$$, 'P0001', null, 'Chưa quét vé thì chưa mời được');
-- Lái 1 quét vé đầu tiên
select lives_ok($$select public.driver_start(pg_temp.tok((select r -> 'codes' ->> 0 from _s)))$$, 'Lái 1 quét vé đầu của đoàn');
create temp table _p as select public.driver_group_panel() as p;
select is((select (p -> 'pick' ->> 'remaining')::int from _p), 2, 'Còn thiếu 2 xe');
select is((select jsonb_array_length(p -> 'pick' -> 'candidates') from _p), 3, 'Danh sách có 3 lái xe rảnh (không có chính mình)');
select ok((select p::text not like '%0911333444%' from _p), 'Bảng đoàn không chứa SĐT khách');
select throws_ok($$select public.driver_group_invite(array['GM-L2','GM-L3','GM-L4'])$$, 'P0001', null, 'Mời nhiều hơn số xe còn thiếu bị từ chối');
select throws_ok($$select public.driver_group_invite(array['GM-L1'])$$, 'P0001', null, 'Không tự mời chính mình');
select throws_ok($$select public.driver_group_invite(array['KHONG-CO'])$$, 'P0001', null, 'Mời người không rảnh / không tồn tại bị từ chối');
select lives_ok($$select public.driver_group_invite(array['GM-L2','GM-L3'])$$, 'Mời 2 lái xe đi cùng');
select throws_ok($$select public.driver_group_invite(array['GM-L4'])$$, 'P0001', null, 'Đã đủ lời mời cho 2 xe còn thiếu');
reset role;

-- Chưa đồng ý thì vé chưa gắn xe
select is((select count(*)::int from public.orders where group_id = (select group_id from public.orders where code = (select r -> 'codes' ->> 0 from _s)) and status = 'Chờ điều xe'), 2, 'Chưa ai đồng ý: 2 vé vẫn chờ');

-- Người ngoài đoàn không trả lời thay được
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a4","role":"authenticated"}', true);
set local role authenticated;
select throws_ok(format($$select public.driver_group_answer(%s, true)$$, pg_temp.inv('GM-L2')), 'P0001', null, 'Người khác không trả lời thay lời mời của người ta');
reset role;

-- Lái 2 thấy lời mời, đồng ý
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a2","role":"authenticated"}', true);
set local role authenticated;
create temp table _p2 as select public.driver_group_panel() as p;
select is((select jsonb_array_length(p -> 'incoming') from _p2), 1, 'Lái 2 thấy 1 lời mời');
select is((select p -> 'incoming' -> 0 ->> 'from_name' from _p2), 'GM Lái 1', 'Lời mời ghi tên người mời');
select is(public.driver_group_answer((select (p -> 'incoming' -> 0 ->> 'id')::bigint from _p2), true) ->> 'result', 'accepted', 'Lái 2 đồng ý → nhận vé');
reset role;
select is((select driver_codes from public.orders where code = (select r -> 'codes' ->> 1 from _s)), 'GM-L2', 'Vé thứ 2 gắn lái xe 2');
select is((select status from public.orders where code = (select r -> 'codes' ->> 1 from _s)), 'Đang chạy', 'Vé thứ 2 đang chạy');
select is((select started_at from public.orders where code = (select r -> 'codes' ->> 1 from _s)), (select started_at from public.orders where code = (select r -> 'codes' ->> 0 from _s)), 'Giờ bắt đầu của người đồng ý = giờ người mời quét');
select is((select count(*)::int from public.change_log where op = 'GROUP_ACCEPT' and actor = 'GM-L2'), 1, 'Nhật ký ghi GROUP_ACCEPT');

-- Lái 3 từ chối
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a3","role":"authenticated"}', true);
set local role authenticated;
create temp table _p3 as select public.driver_group_panel() as p;
select is(public.driver_group_answer((select (p -> 'incoming' -> 0 ->> 'id')::bigint from _p3), false) ->> 'result', 'declined', 'Lái 3 từ chối');
select throws_ok(format($$select public.driver_group_answer(%s, true)$$, (select (p -> 'incoming' -> 0 ->> 'id') from _p3)), 'P0001', null, 'Đã từ chối thì không đồng ý lại được');
reset role;
select is((select state from public.driver_status where staff_code = 'GM-L3' and day = (now() at time zone 'Asia/Ho_Chi_Minh')::date), 'nghi', 'Lái 3 vẫn rảnh sau khi từ chối');

-- Còn 1 vé: lái 1 mời tiếp lái 4
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
set local role authenticated;
select is((public.driver_group_panel() -> 'pick' ->> 'free')::int, 1, 'Còn 1 chỗ trống để mời');
select lives_ok($$select public.driver_group_invite(array['GM-L4'])$$, 'Mời lái 4');
reset role;
-- Lái 4 nhận
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a4","role":"authenticated"}', true);
set local role authenticated;
select is(public.driver_group_answer(pg_temp.inv('GM-L4'), true) ->> 'result', 'accepted', 'Lái 4 đồng ý');
reset role;
select is((select count(*)::int from public.orders where group_id = (select group_id from public.orders where code = (select r -> 'codes' ->> 0 from _s)) and status = 'Đang chạy'), 3, 'Cả 3 vé đã có xe');

select * from finish();
rollback;
