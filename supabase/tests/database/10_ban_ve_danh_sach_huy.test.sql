-- M07 đợt 2: danh sách đơn Bán vé (SĐT che, tra 3 số cuối), hủy đơn có lý do, kho ảnh trả khách.
begin;
select no_plan();

insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('BL-BV', 'BL Quầy', '0957000001', 'Bán vé', 'ban_ve', '1', false),
  ('BL-GD', 'BL Giám đốc', '0957000002', 'Ban giám đốc', 'giam_doc', '1', false),
  ('BL-L1', 'BL Lái 1', '0957000003', 'Lái xe', 'lai_xe', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000c1', 'bv@bl.local', '{"phone":"0957000001","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000c2', 'gd@bl.local', '{"phone":"0957000002","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000c3', 'l1@bl.local', '{"phone":"0957000003","code":"1"}');

insert into public.routes (code, name, route_group, duration_min, price) values ('BT1', 'Gói thử 60 phút', 'Nhóm 1', 60, 300000);
insert into public.vehicles (code, status, battery) values ('BL1', 'Đang chạy', 80);

insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, customer_phone, paid, source, started_at, vehicle_codes, dropoff_photos) values
  ('HD-990103-0001', 'BT1', 2, 1, 300000, 'Chờ điều xe', 'Nguyễn Văn A', '0905123101', false, 'Khách tự đến', null, null, null),
  ('HD-990103-0002', 'BT1', 2, 1, 300000, 'Đang chạy', 'Trần B', '0905000777', true, 'Khách tự đến', now() - interval '20 minutes', 'BL1', 'x/a.jpg'),
  ('HD-990103-0003', 'BT1', 2, 1, 300000, 'Hoàn tất', 'Lê C', '0905000888', true, 'Khách tự đến', now() - interval '90 minutes', 'BL9', 'x/c.jpg'),
  ('HD-990103-0004', 'BT1', 2, 1, 300000, 'Hủy', 'Phạm D', '0905000999', true, 'Khách tự đến', null, null, 'x/d.jpg'),
  ('HD-990103-0005', 'BT1', 2, 1, 300000, 'Hoàn tất', 'Võ E', '0905000555', false, 'Khách tự đến', now() - interval '100 minutes', 'BL8', null);

-- lái xe không xem danh sách
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000c3","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.orders_list()$$, '42501', null, 'Lái xe không xem danh sách đơn');
select throws_ok($$select public.dropoff_gallery()$$, '42501', null, 'Lái xe không xem kho ảnh');
reset role;

-- quầy: lọc
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000c1","role":"authenticated"}', true);
set local role authenticated;
create temp table _l as select public.orders_list() as j;
select is((select count(*)::int from _l, jsonb_array_elements(j) e where e ->> 'code' in ('HD-990103-0001', 'HD-990103-0002', 'HD-990103-0005')), 3,
  'Đang xử lý gồm chờ xe, đang chạy và đơn chưa thu');
select is((select count(*)::int from _l, jsonb_array_elements(j) e where e ->> 'code' in ('HD-990103-0003', 'HD-990103-0004')), 0,
  'Đang xử lý không có đơn Hoàn tất đã thu / Hủy');
select is((select e ->> 'phone_masked' from _l, jsonb_array_elements(j) e where e ->> 'code' = 'HD-990103-0001'), '090****101', 'SĐT che');
select ok((select position('0905123101' in j::text) = 0 from _l), 'Kết quả không chứa SĐT đầy đủ');
select is((select jsonb_array_length(public.orders_list('huy')) from (select 1) s), 1, 'Lọc Hủy: 1 đơn hôm nay');
select is((select jsonb_array_length(public.orders_list('hoan_tat')) from (select 1) s), 2, 'Lọc Hoàn tất: 2 đơn hôm nay');
select throws_ok($$select public.orders_list('bay')$$, 'P0001', null, 'Bộ lọc sai bị từ chối');

-- tra 3 số cuối
select is((select jsonb_array_length(public.orders_list('tat_ca', null, null, null, '101')) from (select 1) s), 1, 'Tra 3 số cuối 101 → 1 đơn');
select is((select public.orders_list('tat_ca', null, null, null, '101') -> 0 ->> 'code'), 'HD-990103-0001', 'Đúng đơn của khách');
select is((select jsonb_array_length(public.orders_list('tat_ca', null, null, null, '0905123101')) from (select 1) s), 1, 'Tra cả số điện thoại → 1 đơn');
select is((select jsonb_array_length(public.orders_list('tat_ca', null, null, null, '+84 905 123 101')) from (select 1) s), 1, 'Tra số dạng +84 vẫn ra đúng đơn');
select is((select jsonb_array_length(public.orders_list('tat_ca', null, null, null, '0905123999')) from (select 1) s), 0, 'Số khác → không ra đơn nào');
select ok((select public.orders_list('tat_ca', null, null, null, '0905123101') -> 0 ? 'drivers'), 'Kết quả có trường lái xe');
select is((select jsonb_array_length(public.orders_list('tat_ca', null, null, null, 'trần')) from (select 1) s), 1, 'Tra theo tên');
select is((select jsonb_array_length(public.orders_list('tat_ca', null, null, null, '0003')) from (select 1) s), 1, 'Tra theo mã đơn');
reset role;
select ok((select count(*) >= 1 from public.change_log where op = 'PHONE_LOOKUP' and actor = 'BL-BV'), 'Tra theo SĐT được ghi nhật ký');
select ok((select count(*) = 0 from public.change_log where op = 'PHONE_LOOKUP' and new_data::text like '%101%'), 'Nhật ký không chứa số đã tra');

-- hủy đơn
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000c3","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.order_cancel('HD-990103-0001', 'khách đổi ý')$$, '42501', null, 'Lái xe không có quyền hủy');
reset role;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000c2","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.order_cancel('HD-990103-0001', '')$$, 'P0001', null, 'Hủy không lý do bị từ chối');
select throws_ok($$select public.order_cancel('HD-990103-0003', 'nhầm')$$, 'P0001', null, 'Không hủy đơn Hoàn tất');
select lives_ok($$select public.order_cancel('HD-990103-0001', 'khách đổi ý, chưa lên xe')$$, 'Giám đốc hủy đơn chờ xe');
select throws_ok($$select public.order_cancel('HD-990103-0002', 'nhập nhầm số khách')$$, 'P0001', null, 'Xe đã chạy thì không hủy được, kể cả Giám đốc');
select throws_ok($$select public.order_cancel('HD-990103-0001', 'lần hai')$$, 'P0001', null, 'Không hủy 2 lần');
reset role;
select is((select status from public.orders where code = 'HD-990103-0001'), 'Hủy', 'Đơn chờ xe đã Hủy');
select is((select status from public.orders where code = 'HD-990103-0002'), 'Đang chạy', 'Đơn đang chạy giữ nguyên');
select is((select status from public.vehicles where code = 'BL1'), 'Đang chạy', 'Xe đang chạy giữ nguyên');
select is((select status from public.orders where code = 'HD-990103-0003'), 'Hoàn tất', 'Đơn Hoàn tất giữ nguyên');
select is((select count(*)::int from public.change_log where tbl = 'orders' and op = 'CANCEL' and row_key = 'HD-990103-0001'
  and new_data ->> 'reason' = 'khách đổi ý, chưa lên xe'), 1, 'Nhật ký hủy có lý do');

-- kho ảnh: bỏ đơn Hủy
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000c1","role":"authenticated"}', true);
set local role authenticated;
select is((select count(*)::int from jsonb_array_elements(public.dropoff_gallery() -> 'rows') e
            where e ->> 'code' = 'HD-990103-0004'), 0, 'Kho ảnh bỏ đơn Hủy');
reset role;
update public.orders set dropoff_at = now() where code = 'HD-990103-0003';
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000c1","role":"authenticated"}', true);
set local role authenticated;
select is((select count(*)::int from jsonb_array_elements(public.dropoff_gallery() -> 'rows') e
            where e ->> 'code' = 'HD-990103-0003'), 1, 'Kho ảnh có đơn Hoàn tất có ảnh');
reset role;

select * from finish();
rollback;
