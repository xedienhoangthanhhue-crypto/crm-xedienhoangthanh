-- 0141: lái xe thấy đủ xe, đổi chéo xe người khác đang rảnh, đổi xe giữa chuyến không đổi giờ / tiền.
begin;
select no_plan();
insert into public.app_settings (key, value) values ('counter_need_checkin', '0'), ('driver_need_checkin', '0') on conflict (key) do update set value = '0';
create function pg_temp.tok(p_code text) returns uuid language sql security definer as $$ select public_token from public.orders where code = p_code $$;
create function pg_temp.la(p_n text) returns void language plpgsql as $$
begin perform set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000c0' || p_n || '","role":"authenticated"}', true); end $$;
insert into public.staff (code, full_name, phone, dept, role, activation_code) values
  ('DX-L1', 'DX Lái 1', '0958000001', 'Lái xe', 'lai_xe', '1'), ('DX-L2', 'DX Lái 2', '0958000002', 'Lái xe', 'lai_xe', '1'),
  ('DX-L3', 'DX Lái 3', '0958000003', 'Lái xe', 'lai_xe', '1'), ('DX-BV', 'DX Quầy', '0958000004', 'Bán vé', 'ban_ve', '1');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000c01', 'l1@dx.local', '{"phone":"0958000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000c02', 'l2@dx.local', '{"phone":"0958000002","code":"1"}'),
  ('00000000-0000-0000-0000-000000000c03', 'l3@dx.local', '{"phone":"0958000003","code":"1"}'),
  ('00000000-0000-0000-0000-000000000c04', 'bv@dx.local', '{"phone":"0958000004","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('DX1', 'Gói DX', 'Nhóm 1', 60, 300000);
update public.vehicles set status = 'Ngừng';
insert into public.vehicles (code, status, battery) values ('DXA', 'Sẵn sàng', 90), ('DXB', 'Sẵn sàng', 90), ('DXC', 'Sẵn sàng', 90), ('DXD', 'Đang sạc', 90), ('DXE', 'Bảo trì', 90);

select pg_temp.la('4'); set local role authenticated;
create temp table _s as select public.sell_order('dddddddd-0000-0000-0000-000000000001', 'Sau Điện Thái Hòa', 14, 'DX1', 'Tiền mặt') as r;
select throws_ok('select public.driver_cars()', '42501', null, 'Quầy không có quyền lái xe → không gọi được danh sách xe');
select throws_ok($$select public.driver_take_car('DXA')$$, '42501', null, 'Quầy không đổi xe được');
reset role;
set local role anon;
select throws_ok('select public.driver_cars()', '42501', null, 'Khách vãng lai không gọi được');
reset role;

select pg_temp.la('1'); set local role authenticated;
select lives_ok($$select public.driver_take_car('DXA')$$, 'Lái 1 nhận xe A'); reset role;
select pg_temp.la('2'); set local role authenticated;
select throws_ok($$select public.driver_take_car('DXA')$$, 'P0001', null, 'Chưa giữ xe nào thì không lấy xe người khác');
select lives_ok($$select public.driver_take_car('DXB')$$, 'Lái 2 nhận xe B'); reset role;
select pg_temp.la('3'); set local role authenticated;
select lives_ok($$select public.driver_take_car('DXC')$$, 'Lái 3 nhận xe C'); reset role;

-- Danh sách đủ xe
select pg_temp.la('1'); set local role authenticated;
select is((select string_agg(x ->> 'code', ',') from jsonb_array_elements(public.driver_cars()) x), 'DXA,DXB,DXC,DXD,DXE', 'Thấy đủ xe đang dùng');
select is((select x ->> 'holder' from jsonb_array_elements(public.driver_cars()) x where x ->> 'code' = 'DXB'), 'DX Lái 2', 'Ghi rõ ai đang giữ');
-- Đổi chéo khi cả hai đang rảnh
select throws_ok($$select public.driver_take_car('DXB')$$, 'P0001', 'Chọn lý do đổi xe', 'Đổi xe phải có lý do');
select is(public.driver_take_car('DXB', null, null, 'Khác') ->> 'with_car', 'DXA', 'Đổi chéo: người kia nhận xe A'); reset role;
select is((select string_agg(staff_code || '=' || car_code, ',' order by staff_code) from public.driver_status where staff_code like 'DX-%'), 'DX-L1=DXB,DX-L2=DXA,DX-L3=DXC', 'Hai người đổi chỗ cho nhau');
select ok((select notice like 'DX Lái 1 đã lấy xe DXB%Bạn giữ xe DXA.' from public.driver_status where staff_code = 'DX-L2'), 'Người kia có thông báo');
select is((select string_agg(v.code || '=' || s.code, ',' order by v.code) from public.vehicles v join public.staff s on s.id = v.driver_id where v.code like 'DX%'), 'DXA=DX-L2,DXB=DX-L1,DXC=DX-L3', 'Tên đứng xe đổi theo');

-- Đổi giữa chuyến
select pg_temp.la('1'); set local role authenticated;
select lives_ok($$select public.driver_start(pg_temp.tok((select r ->> 'code' from _s)))$$, 'Lái 1 nhận khách bằng xe B'); reset role;
create temp table _truoc as select started_at, amount, paid, status, driver_codes from public.orders where code = (select r ->> 'code' from _s);
select pg_temp.la('2'); set local role authenticated;
select throws_ok($$select public.driver_take_car('DXB', null, null, 'Khác')$$, 'P0001', 'Xe DXB đang chở khách, chọn xe khác', 'Không lấy xe đang chở khách của người khác'); reset role;
select pg_temp.la('1'); set local role authenticated;
select throws_ok($$select public.driver_take_car('DXB', null, null, 'Khác')$$, 'P0001', null, 'Chọn lại đúng xe đang chạy → báo');
select throws_ok($$select public.driver_take_car('DXE', null, null, 'Khác')$$, 'P0001', 'Xe DXE đang bảo trì, chọn xe khác', 'Xe bảo trì không lấy được');
select throws_ok($$select public.driver_take_car('DXD')$$, 'P0001', 'Chọn lý do đổi xe', 'Giữa chuyến cũng phải có lý do');
select is(public.driver_take_car('DXC', null, null, 'Xe hỏng') ->> 'running', 'true', 'Xe hỏng giữa chuyến → lấy xe C'); reset role;
select is((select vehicle_codes from public.orders where code = (select r ->> 'code' from _s)), 'DXC', 'Vé ghi xe mới');
select is((select row(o.started_at, o.amount, o.paid, o.status, o.driver_codes)::text from public.orders o where code = (select r ->> 'code' from _s)), (select row(t.*)::text from _truoc t), 'Giờ chạy, tiền, trạng thái, lái xe không đổi');
select is((select status || '/' || (driver_id is null) from public.vehicles where code = 'DXB'), 'Bảo trì/true', 'Xe hỏng chuyển Bảo trì, không đưa cho ai');
select is((select status from public.vehicles where code = 'DXC'), 'Đang chạy', 'Xe mới đang chạy');
select ok((select car_code is null and notice like '%chọn xe khác%' from public.driver_status where staff_code = 'DX-L3'), 'Lái 3 không bị giao xe hỏng, được nhắc chọn xe khác');
select is((select state || '/' || order_code from public.driver_status where staff_code = 'DX-L1'), 'dang_chay/' || (select r ->> 'code' from _s), 'Lái 1 vẫn đang chạy chuyến cũ');
select is((select count(*)::int from public.change_log where op = 'CAR_SWAP' and row_key = (select r ->> 'code' from _s)), 1, 'Có nhật ký đổi xe giữa chuyến');
select pg_temp.la('1'); set local role authenticated;
select lives_ok($$select public.driver_take_car('DXA', null, null, 'Đổi theo điều hành')$$, 'Đổi lần nữa giữa chuyến, lấy xe của lái 2'); reset role;
select is((select status || '/' || location from public.vehicles where code = 'DXC') like 'Sẵn sàng/Đang về bãi%', true, 'Xe cũ về bãi');
select is((select car_code from public.driver_status where staff_code = 'DX-L2'), 'DXC', 'Lái 2 nhận xe C');
-- Lái 2 chạy được ngay bằng xe vừa nhận, hai vé hai xe
select pg_temp.la('2'); set local role authenticated;
select lives_ok($$select public.driver_start(pg_temp.tok((select r -> 'codes' ->> 1 from _s)))$$, 'Lái 2 nhận khách bằng xe C'); reset role;
select is((select string_agg(vehicle_codes, ',' order by group_seq) from public.orders where code in (select jsonb_array_elements_text(r -> 'codes') from _s)), 'DXA,DXC', 'Mỗi vé một xe');
select * from finish();
rollback;
