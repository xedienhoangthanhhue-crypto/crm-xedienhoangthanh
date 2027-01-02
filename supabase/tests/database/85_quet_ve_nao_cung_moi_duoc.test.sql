-- Đoàn nhiều vé: quét vé nào trước cũng mời được lái xe cho các vé còn lại (lái xe hỏi 02/01/2027).
begin;
select no_plan();
insert into public.app_settings (key, value) values ('counter_need_checkin', '0'), ('driver_need_checkin', '0') on conflict (key) do update set value = '0';
create function pg_temp.tok(p_code text) returns uuid language sql security definer as $$ select public_token from public.orders where code = p_code $$;
create function pg_temp.la(p_n int) returns void language plpgsql as $$
begin perform set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000d0' || p_n || '","role":"authenticated"}', true); end $$;
insert into public.staff (code, full_name, phone, dept, role, activation_code)
select 'QV-L' || n, 'QV Lái ' || n, '095900000' || n, 'Lái xe', 'lai_xe', '1' from generate_series(1, 7) n;
insert into public.staff (code, full_name, phone, dept, role, activation_code) values ('QV-BV', 'QV Quầy', '0959000009', 'Bán vé', 'ban_ve', '1');
insert into auth.users (id, email, raw_user_meta_data)
select ('00000000-0000-0000-0000-000000000d0' || n)::uuid, 'l' || n || '@qv.local', jsonb_build_object('phone', '095900000' || n, 'code', '1') from generate_series(1, 9) n where n <> 8;
insert into public.routes (code, name, route_group, duration_min, price) values ('QV1', 'Gói QV', 'Nhóm 1', 60, 300000);
insert into public.vehicles (code, status, battery) select 'QVX' || n, 'Sẵn sàng', 90 from generate_series(1, 7) n;
select pg_temp.la(9); set local role authenticated;
create temp table _a as select public.sell_order('eeeeeeee-0000-0000-0000-000000000001', 'Sau Điện Thái Hòa', 21, 'QV1', 'Tiền mặt') as r;
create temp table _b as select public.sell_order('eeeeeeee-0000-0000-0000-000000000002', 'Sau Điện Thái Hòa', 14, 'QV1', 'Tiền mặt') as r;
reset role;
do $$ begin
  for n in 1..7 loop perform pg_temp.la(n); perform public.driver_take_car('QVX' || n); end loop;
end $$;

-- Đoàn 3 vé: quét vé CUỐI trước
select pg_temp.la(1); set local role authenticated;
select lives_ok($$select public.driver_start(pg_temp.tok((select r -> 'codes' ->> 2 from _a)))$$, 'Quét vé thứ 3 trước');
select is(public.driver_group_panel() -> 'pick' ->> 'free', '2', 'Quét vé cuối vẫn mời được 2 xe');
select is(public.driver_group_panel() -> 'team', '{"size":3,"remaining":2,"cars":["QVX1"]}'::jsonb, 'Ghi đoàn 3 xe, thiếu 2, đã có xe 1');
select is(public.driver_group_invite(array['QV-L2', 'QV-L3']) ->> 'invited', '2', 'Gửi 2 lời mời'); reset role;
select pg_temp.la(2); set local role authenticated;
select is(public.driver_group_answer((public.driver_group_panel() -> 'incoming' -> 0 ->> 'id')::bigint, true) ->> 'order_code', (select r -> 'codes' ->> 0 from _a), 'Người đồng ý trước nhận vé 1'); reset role;
select pg_temp.la(3); set local role authenticated;
select is(public.driver_group_answer((public.driver_group_panel() -> 'incoming' -> 0 ->> 'id')::bigint, true) ->> 'order_code', (select r -> 'codes' ->> 1 from _a), 'Người đồng ý sau nhận vé 2'); reset role;
select pg_temp.la(1); set local role authenticated;
select is(public.driver_group_panel() -> 'team', '{"size":3,"remaining":0,"cars":["QVX2","QVX3","QVX1"]}'::jsonb, 'Đủ 3 xe thì ghi đủ, kể tên xe theo thứ tự vé'); reset role;
select pg_temp.la(7); set local role authenticated;
select ok(public.driver_group_panel() -> 'team' = 'null'::jsonb, 'Lái xe không chạy đoàn thì không thấy thông tin đoàn'); reset role;
select is((select count(distinct started_at)::int from public.orders where code in (select jsonb_array_elements_text(r -> 'codes') from _a)), 1, 'Cả đoàn chung giờ');

-- Đoàn 2 vé: quét vé DƯỚI trước
select pg_temp.la(4); set local role authenticated;
select lives_ok($$select public.driver_start(pg_temp.tok((select r -> 'codes' ->> 1 from _b)))$$, 'Quét vé dưới trước');
select is(public.driver_group_panel() -> 'pick' ->> 'free', '1', 'Quét vé dưới vẫn mời được');
select lives_ok($$select public.driver_group_invite(array['QV-L5'])$$, 'Mời lái 5'); reset role;
-- Lái khác quét thẳng vé còn lại trong lúc lời mời đang chờ
select pg_temp.la(6); set local role authenticated;
select lives_ok($$select public.driver_start(pg_temp.tok((select r -> 'codes' ->> 0 from _b)))$$, 'Lái 6 quét thẳng vé trên');
select ok(public.driver_group_panel() -> 'pick' = 'null'::jsonb, 'Đoàn đủ xe thì không còn bảng mời'); reset role;
select * from finish();
rollback;
