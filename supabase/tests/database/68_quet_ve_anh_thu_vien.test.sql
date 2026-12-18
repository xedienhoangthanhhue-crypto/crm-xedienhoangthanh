-- 0110: quét vé bằng ảnh thư viện: ghi cờ + nhật ký, bảng tin chuyến (quầy/điều hành) và bảng giám sát chéo (lái xe) đều thấy.
begin;
insert into public.app_settings (key, value) values ('counter_need_checkin', '0'), ('driver_need_checkin', '0')
  on conflict (key) do update set value = '0';
select no_plan();
create function pg_temp.tok(p_code text) returns uuid language sql security definer as $$
  select public_token from public.orders where code = p_code
$$;
insert into public.staff (code, full_name, phone, dept, role, activation_code) values
  ('GL-L1', 'GL Lái 1', '0958000001', 'Lái xe', 'lai_xe', '1'),
  ('GL-L2', 'GL Lái 2', '0958000002', 'Lái xe', 'lai_xe', '1'),
  ('GL-BV', 'GL Quầy',  '0958000005', 'Bán vé', 'ban_ve', '1');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000b1', 'l1@gl.local', '{"phone":"0958000001","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000b2', 'l2@gl.local', '{"phone":"0958000002","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000b5', 'bv@gl.local', '{"phone":"0958000005","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('GL1', 'Gói GL', 'Nhóm 1', 60, 300000);
insert into public.vehicles (code, status, battery) values ('GLV1', 'Sẵn sàng', 90), ('GLV2', 'Sẵn sàng', 90);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, paid, payment_method, counter) values
  ('GL-0001', 'GL1', 2, 1, 300000, 'Chờ điều xe', true, 'Tiền mặt', 'Cửa Hiển Nhơn'),
  ('GL-0002', 'GL1', 2, 1, 300000, 'Chờ điều xe', true, 'Tiền mặt', 'Cửa Hiển Nhơn');

do $$ declare i int; begin
  for i in 1..2 loop
    perform set_config('request.jwt.claims', format('{"sub":"00000000-0000-0000-0000-0000000000b%s","role":"authenticated"}', i), true);
    set local role authenticated;
    perform public.driver_take_car('GLV' || i, 80, '{"tires":true,"lights":true,"brakes":true,"mirrors":true,"seats":true}'::jsonb);
    reset role;
  end loop;
end $$;

-- Lái 1 quét bằng camera (không cờ)
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b1","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.driver_start(pg_temp.tok('GL-0001'))$$, 'Quét bằng camera (bản app cũ, không tham số) vẫn chạy');
reset role;
select is((select pickup_via_gallery from public.orders where code = 'GL-0001'), false, 'Camera: không đánh dấu thư viện');

-- Lái 2 quét bằng ảnh thư viện
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b2","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.driver_start(pg_temp.tok('GL-0002'), true)$$, 'Quét bằng ảnh thư viện');
-- Lái xe thấy cờ ở bảng giám sát chéo
select ok(exists (select 1 from jsonb_array_elements(public.driver_board() -> 'running') r
                   where r ->> 'car_code' = 'GLV2' and (r ->> 'via_gallery')::boolean),
          'Lái xe thấy chuyến nhận bằng ảnh thư viện ở bảng giám sát chéo');
reset role;
select is((select pickup_via_gallery from public.orders where code = 'GL-0002'), true, 'Thư viện: đánh dấu');
select is((select count(*)::int from public.change_log where row_key = 'GL-0002' and op = 'PICKUP_SCAN_GALLERY'), 1, 'Nhật ký PICKUP_SCAN_GALLERY');
select is((select count(*)::int from public.change_log where row_key = 'GL-0001' and op = 'PICKUP_SCAN'), 1, 'Camera: nhật ký PICKUP_SCAN thường');

-- Quầy vé (ticket.view) xem bảng tin chuyến thấy cờ
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b5","role":"authenticated"}', true);
set local role authenticated;
select is((select (r ->> 'pickup_via_gallery')::boolean from jsonb_array_elements(public.trip_feed() -> 'rows') r where r ->> 'code' = 'GL-0002'),
          true, 'Quầy thấy cờ ở bảng tin chuyến');
select is((select (r ->> 'pickup_via_gallery')::boolean from jsonb_array_elements(public.trip_feed() -> 'rows') r where r ->> 'code' = 'GL-0001'),
          false, 'Chuyến quét camera không có cờ');
reset role;
select * from finish();
rollback;
