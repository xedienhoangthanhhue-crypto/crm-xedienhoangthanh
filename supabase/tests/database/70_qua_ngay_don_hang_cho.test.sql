-- 0112: qua ngày là dọn hàng chờ. Đơn "Chờ điều xe" của ngày trước không hiện ở hàng chờ Điều xe,
-- hàng lượt lái xe, ô "Đang xử lý" của Bán vé; không bị hủy. Đơn hôm nay vẫn hiện bình thường.
begin;
select no_plan();
insert into public.staff (code, full_name, phone, dept, role, activation_code) values
  ('QN-BV', 'QN Quầy', '0958100001', 'Bán vé', 'ban_ve', '1'),
  ('QN-L1', 'QN Lái 1', '0958100002', 'Lái xe', 'lai_xe', '1');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000c1', 'bv@qn.local', '{"phone":"0958100001","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000c2', 'l1@qn.local', '{"phone":"0958100002","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('QN1', 'Gói QN', 'Nhóm 1', 60, 300000);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, paid, payment_method, counter, created_at) values
  ('QN-CU', 'QN1', 2, 1, 300000, 'Chờ điều xe', true, 'Tiền mặt', 'Cửa Hiển Nhơn', now() - interval '1 day 3 hours'),
  ('QN-MOI', 'QN1', 2, 1, 300000, 'Chờ điều xe', true, 'Tiền mặt', 'Cửa Hiển Nhơn', now());
-- bảo đảm đơn "cũ" thật sự thuộc ngày trước theo giờ Việt Nam
update public.orders set created_at = ((now() at time zone 'Asia/Ho_Chi_Minh')::date - 1)::timestamp at time zone 'Asia/Ho_Chi_Minh' + interval '10 hours'
 where code = 'QN-CU';
update public.orders set created_at = ((now() at time zone 'Asia/Ho_Chi_Minh')::date)::timestamp at time zone 'Asia/Ho_Chi_Minh' + interval '1 minute'
 where code = 'QN-MOI';

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000c1","role":"authenticated"}', true);
set local role authenticated;
select ok(exists (select 1 from jsonb_array_elements(public.dispatch_board() -> 'waiting') w where w ->> 'code' = 'QN-MOI'),
          'Hàng chờ Điều xe: đơn hôm nay hiện');
select ok(not exists (select 1 from jsonb_array_elements(public.dispatch_board() -> 'waiting') w where w ->> 'code' = 'QN-CU'),
          'Hàng chờ Điều xe: đơn của ngày trước đã dọn');
select ok(exists (select 1 from jsonb_array_elements(public.orders_list('dang_xu_ly')) o where o ->> 'code' = 'QN-MOI'),
          'Đang xử lý: đơn hôm nay hiện');
select ok(not exists (select 1 from jsonb_array_elements(public.orders_list('dang_xu_ly')) o where o ->> 'code' = 'QN-CU'),
          'Đang xử lý: đơn chờ của ngày trước đã dọn');
select ok(exists (select 1 from jsonb_array_elements(public.orders_list('tat_ca', ((now() at time zone 'Asia/Ho_Chi_Minh')::date - 1))) o where o ->> 'code' = 'QN-CU'),
          'Đơn cũ vẫn tìm được khi lọc theo ngày hôm trước');
reset role;
select is((select status from public.orders where code = 'QN-CU'), 'Chờ điều xe', 'Đơn cũ không bị hủy, trạng thái giữ nguyên');
select is((select amount from public.orders where code = 'QN-CU'), 300000, 'Không đụng tiền');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000c2","role":"authenticated"}', true);
set local role authenticated;
select ok(not exists (select 1 from jsonb_array_elements(public.driver_waiting() -> 'rows') w where w ->> 'code' = 'QN-CU'),
          'Lái xe: hàng lượt không còn đơn của ngày trước');
select ok(exists (select 1 from jsonb_array_elements(public.driver_waiting() -> 'rows') w where w ->> 'code' = 'QN-MOI'),
          'Lái xe: hàng lượt vẫn thấy đơn hôm nay');
reset role;
select * from finish();
rollback;
