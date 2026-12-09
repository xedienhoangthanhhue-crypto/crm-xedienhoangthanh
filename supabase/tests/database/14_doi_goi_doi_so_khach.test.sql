-- Đổi gói / đổi số khách cho đơn chưa chạy.
begin;
select no_plan();
-- 0046 đã thu quyền ghi thẳng; cấp tạm trong bài này để vẫn kiểm được trigger bảo vệ (phòng thủ lớp hai)
grant insert, update, delete on public.orders, public.driver_status to authenticated;

insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('DG-L1', 'DG Lái 1', '0970000001', 'Lái xe', 'lai_xe', '1', false),
  ('DG-L2', 'DG Lái 2', '0970000002', 'Lái xe', 'lai_xe', '1', false),
  ('DG-BV', 'DG Quầy', '0970000003', 'Bán vé', 'ban_ve', '1', false),
  ('DG-GD', 'DG Giám đốc', '0970000004', 'Ban giám đốc', 'giam_doc', '1', false),
  ('DG-DH', 'DG Điều hành', '0970000005', 'Điều hành', 'dieu_hanh', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000201', 'l1@dg.local', '{"phone":"0970000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000202', 'l2@dg.local', '{"phone":"0970000002","code":"1"}'),
  ('00000000-0000-0000-0000-000000000203', 'bv@dg.local', '{"phone":"0970000003","code":"1"}'),
  ('00000000-0000-0000-0000-000000000204', 'gd@dg.local', '{"phone":"0970000004","code":"1"}'),
  ('00000000-0000-0000-0000-000000000205', 'dh@dg.local', '{"phone":"0970000005","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values
  ('DG1', 'Gói A', 'Nhóm 1', 60, 300000), ('DG2', 'Gói B', 'Nhóm 1', 90, 500000);
insert into public.vehicles (code, status, battery) values ('DV1', 'Sẵn sàng', 90), ('DV2', 'Sẵn sàng', 80);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, customer_phone, paid, vehicle_codes, driver_codes) values
  ('HD-990107-0001', 'DG1', 3, 1, 300000, 'Chờ điều xe', 'Khách A', '0905000111', true, 'DV1', 'DG-L1'),
  ('HD-990107-0002', 'DG1', 3, 1, 300000, 'Đang chạy', 'Khách B', '0905000222', true, 'DV2', 'DG-L2');
select set_config('app.queue_sys', '1', true);
insert into public.driver_status (day, staff_code, car_code, state, order_code, queued_at) values
  ((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'DG-L1', 'DV1', 'toi_luot', 'HD-990107-0001', now() - interval '2 hours');
select set_config('app.queue_sys', '0', true);

-- Quầy: đổi sang gói đắt hơn, phải chọn cách thu thêm
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000203","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.order_change('HD-990107-0001', 'DG2', null, 'khách đổi ý')$$, 'P0001', null, 'Tăng tiền mà không chọn cách thu thêm thì bị từ chối');
select throws_ok($$select public.order_change('HD-990107-0001', 'DG2', null, 'ab')$$, 'P0001', null, 'Lý do quá ngắn bị từ chối');
select lives_ok($$select public.order_change('HD-990107-0001', 'DG2', null, 'khách đổi sang gói dài', 'Tiền mặt')$$, 'Quầy đổi gói đắt hơn, thu thêm');
reset role;
select is((select amount from public.orders where code = 'HD-990107-0001'), 500000, 'Tiền do máy chủ tính lại: 500.000');
select is((select route_code from public.orders where code = 'HD-990107-0001'), 'DG2', 'Gói đã đổi');
select is((select driver_codes from public.orders where code = 'HD-990107-0001'), 'DG-L1', 'Cùng số xe: lái xe giữ nguyên');
select is((select amount from public.order_adjustments where order_code = 'HD-990107-0001'), 200000, 'Ghi khoản thu thêm 200.000');
select ok((select settled from public.order_adjustments where order_code = 'HD-990107-0001'), 'Thu thêm đã thu tại quầy');

-- Điều hành (có ticket.change, không có ticket.cancel): giảm tiền / hoàn khách bị từ chối
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000205","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.order_change('HD-990107-0001', 'DG1', null, 'khách bớt gói')$$, '42501', null, 'Điều hành không được giảm tiền / hoàn khách');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000203","role":"authenticated"}', true);
-- Quầy sửa thẳng tiền / gói vẫn bị chặn
update public.orders set amount = 1000, route_code = 'DG1' where code = 'HD-990107-0001';
select is((select amount from public.orders where code = 'HD-990107-0001'), 500000, 'Sửa thẳng tiền bị trả về giá trị cũ');
-- Đơn đang chạy không đổi được
select throws_ok($$select public.order_change('HD-990107-0002', 'DG2', null, 'khách đổi ý', 'Tiền mặt')$$, 'P0001', null, 'Đơn đang chạy không đổi được');
-- Lái xe không có quyền
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000201","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.order_change('HD-990107-0001', 'DG1', null, 'tự đổi')$$, '42501', null, 'Lái xe không đổi được đơn');
reset role;

-- Giám đốc: tăng số khách từ 3 lên 9 → 2 xe; lái xe về lại vị trí cũ; hoàn nếu giảm
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000204","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.order_change('HD-990107-0001', null, 9, 'thêm người', 'Chuyển khoản QR')$$, 'Giám đốc tăng số khách → 2 xe');
reset role;
select is((select vehicles_needed from public.orders where code = 'HD-990107-0001'), 2, 'Số xe = ceil(9/7) = 2');
select is((select amount from public.orders where code = 'HD-990107-0001'), 1000000, 'Tiền = 500.000 × 2 xe');
select ok((select queued_at < now() - interval '1 hour' from public.driver_status where staff_code = 'DG-L1'), 'Lái xe giữ vị trí cũ trong hàng');
select ok((select notice like '%HD-990107-0001%' from public.driver_status where staff_code = 'DG-L1'), 'Lái xe được báo đơn đổi số xe');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000204","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.order_change('HD-990107-0001', 'DG1', 3, 'khách bớt người')$$, 'Giám đốc giảm gói và số khách → hoàn khách');
reset role;
select is((select amount from public.orders where code = 'HD-990107-0001'), 300000, 'Tiền về 300.000');
select is((select kind || ':' || amount::text || ':' || settled::text from public.order_adjustments where order_code = 'HD-990107-0001' order by id desc limit 1),
  'hoan:700000:false', 'Khoản hoàn 700.000 ghi lại, chưa chi');
select ok(exists (select 1 from public.change_log where tbl = 'orders' and row_key = 'HD-990107-0001' and op = 'CHANGE'), 'Có nhật ký CHANGE');

-- Hủy đơn chưa chạy (đã gán xe): hoàn 100%, lái xe về hàng giữ vị trí
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000204","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.order_cancel('HD-990107-0001', 'khách không đi nữa')$$, 'Giám đốc hủy đơn đã gán xe');
reset role;
select is((select kind || ':' || amount::text || ':' || settled::text from public.order_adjustments where order_code = 'HD-990107-0001' order by id desc limit 1),
  'hoan:300000:false', 'Hủy đơn ghi khoản hoàn 100% (300.000), chưa chi');
select is((select state from public.driver_status where staff_code = 'DG-L1'), 'cho', 'Lái xe về hàng chờ cho khách kế tiếp');
select * from finish();
rollback;
