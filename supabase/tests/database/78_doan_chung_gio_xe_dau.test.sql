-- 0133: xe nhận lời mời đi cùng đoàn tính giờ từ lúc xe mời quét vé; bảng tin ghi giờ nhận lời mời.
begin;
insert into public.app_settings (key, value) values ('counter_need_checkin', '0') on conflict (key) do update set value = '0';
insert into public.app_settings (key, value) values ('driver_need_checkin', '0') on conflict (key) do update set value = '0';
select no_plan();
grant insert, update, delete on public.orders, public.driver_status to authenticated;
create function pg_temp.tok(p_code text) returns uuid language sql security definer as $$ select public_token from public.orders where code = p_code $$;
create function pg_temp.inv(p_to text) returns bigint language sql security definer as $$ select max(id) from public.group_invites where to_code = p_to $$;

insert into public.staff (code, full_name, phone, dept, role, activation_code) values
  ('DG-L1', 'DG Lái 1', '0956000001', 'Lái xe', 'lai_xe', '1'), ('DG-L2', 'DG Lái 2', '0956000002', 'Lái xe', 'lai_xe', '1'),
  ('DG-L3', 'DG Lái 3', '0956000003', 'Lái xe', 'lai_xe', '1'), ('DG-BV', 'DG Quầy', '0956000005', 'Bán vé', 'ban_ve', '1');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000c21', 'l1@dg.local', '{"phone":"0956000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000c22', 'l2@dg.local', '{"phone":"0956000002","code":"1"}'),
  ('00000000-0000-0000-0000-000000000c23', 'l3@dg.local', '{"phone":"0956000003","code":"1"}'),
  ('00000000-0000-0000-0000-000000000c25', 'bv@dg.local', '{"phone":"0956000005","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('DG1', 'Gói DG', 'Nhóm 1', 30, 250000);
insert into public.vehicles (code, status, battery) values ('DGV1', 'Sẵn sàng', 90), ('DGV2', 'Sẵn sàng', 90), ('DGV3', 'Sẵn sàng', 90);
-- Lái 3 vừa xong chuyến trước cách đây 4 phút (sau lúc xe đầu quét vé)
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, paid, driver_codes, vehicle_codes, started_at, ended_at)
values ('DG-CU', 'DG1', 7, 1, 250000, 'Hoàn tất', true, 'DG-L3', 'DGV3', now() - interval '30 minutes', now() - interval '4 minutes');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000c25","role":"authenticated"}', true);
set local role authenticated;
create temp table _s as select public.sell_order('cccccccc-0000-0000-0000-000000000078', 'Sau Điện Thái Hòa', 21, 'DG1', 'Tiền mặt', 'Khách tự đến', null, 'Khách DG', '') as r;
reset role;
do $$ declare i int; begin
  for i in 1..3 loop
    perform set_config('request.jwt.claims', format('{"sub":"00000000-0000-0000-0000-000000000c2%s","role":"authenticated"}', i), true);
    set local role authenticated;
    perform public.driver_take_car('DGV' || i, 80, '{"tires":true,"lights":true,"brakes":true,"mirrors":true,"seats":true}'::jsonb);
    reset role;
  end loop;
end $$;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000c21","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.driver_start(pg_temp.tok((select r -> 'codes' ->> 0 from _s)))$$, 'Lái 1 quét vé đầu của đoàn');
select lives_ok($$select public.driver_group_invite(array['DG-L2','DG-L3'])$$, 'Lái 1 mời lái 2 và lái 3');
reset role;
-- now() đứng yên trong một giao dịch: lùi giờ quét của xe đầu 9 phút để thấy được chênh lệch
select set_config('request.jwt.claims', '', true);
update public.orders set started_at = now() - interval '9 minutes' where code = (select r -> 'codes' ->> 0 from _s);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000c22","role":"authenticated"}', true);
set local role authenticated;
create temp table _a2 as select public.driver_group_answer(pg_temp.inv('DG-L2'), true) as r;
reset role;
select is((select r ->> 'result' from _a2), 'accepted', 'Lái 2 đồng ý');
select is((select started_at from public.orders where code = (select r ->> 'order_code' from _a2)), now() - interval '9 minutes', 'Xe đi cùng tính giờ từ lúc xe mời quét vé');
select ok((select pickup_scanned_at is null from public.orders where code = (select r ->> 'order_code' from _a2)), 'Xe đi cùng không ghi là đã quét vé');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000c23","role":"authenticated"}', true);
set local role authenticated;
create temp table _a3 as select public.driver_group_answer(pg_temp.inv('DG-L3'), true) as r;
reset role;
select is((select started_at from public.orders where code = (select r ->> 'order_code' from _a3)), now() - interval '4 minutes', 'Xe vừa xong chuyến trước: tính từ lúc xong chuyến đó, không chồng giờ');

-- Lái xe không tự sửa giờ được, kể cả khi có cờ hệ thống chung
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000c22","role":"authenticated"}', true);
set local role authenticated;
update public.orders set started_at = now() where code = (select r ->> 'order_code' from _a2);
select set_config('app.queue_sys', '1', true);
update public.orders set started_at = now() - interval '2 hours' where code = (select r ->> 'order_code' from _a2);
select set_config('app.group_start', '1', true);
update public.orders set started_at = now() + interval '1 hour' where code = (select r ->> 'order_code' from _a2);
update public.orders set started_at = null where code = (select r ->> 'order_code' from _a2);
select set_config('app.group_start', '0', true);
select set_config('app.queue_sys', '0', true);
reset role;
select is((select started_at from public.orders where code = (select r ->> 'order_code' from _a2)), now() - interval '9 minutes', 'Không sửa được giờ bắt đầu: không muộn hơn, không xóa, không có cờ đoàn thì không sớm hơn');

-- Bảng tin: xe đi cùng có giờ nhận lời mời, xe tự quét thì không
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000c25","role":"authenticated"}', true);
set local role authenticated;
create temp table _f as select x from jsonb_array_elements(public.trip_feed() -> 'rows') x;
select ok((select x ->> 'group_accepted_at' is not null from _f where x ->> 'code' = (select r ->> 'order_code' from _a2)), 'Bảng tin có giờ nhận lời mời');
select ok((select x ->> 'group_accepted_at' is null and x ->> 'pickup_scanned_at' is not null from _f where x ->> 'code' = (select r -> 'codes' ->> 0 from _s)), 'Xe tự quét vé không ghi đi cùng đoàn');
reset role;

-- Tiền: gói 30 phút, xe mời quét cách đây 36 phút → trễ 6 phút, 30.000đ (đúng bảng giá)
select set_config('request.jwt.claims', '', true);
update public.orders set started_at = now() - interval '36 minutes' where code = (select r ->> 'order_code' from _a2);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000c22","role":"authenticated"}', true);
update public.orders set status = 'Hoàn tất' where code = (select r ->> 'order_code' from _a2);
select is((select array[overtime_min, overtime_amount] from public.orders where code = (select r ->> 'order_code' from _a2)), array[6, 30000], 'Trễ 6 phút tính theo giờ chung của đoàn');

select * from finish();
rollback;
