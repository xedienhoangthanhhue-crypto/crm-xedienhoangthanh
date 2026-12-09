-- Ảnh vé lúc đón: chỉ hàm hệ thống ghi; bảng tin báo thiếu ảnh; kho ảnh trả về cả hai đầu.
begin;
select no_plan();
-- 0046 đã thu quyền ghi thẳng; cấp tạm trong bài này để vẫn kiểm được trigger bảo vệ (phòng thủ lớp hai)
grant insert, update, delete on public.orders, public.driver_status to authenticated;

insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('PV-BV', 'PV Quầy', '0958000001', 'Bán vé', 'ban_ve', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000d1', 'bv@pv.local', '{"phone":"0958000001","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('PT1', 'Gói thử 60 phút', 'Nhóm 1', 60, 300000);

insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, paid, started_at, dropoff_photos) values
  ('HD-990104-0001', 'PT1', 2, 1, 300000, 'Đang chạy', 'Thiếu ảnh vé', true, now(), null),
  ('HD-990104-0002', 'PT1', 2, 1, 300000, 'Đang chạy', 'Có ảnh vé', true, now(), 'y/b_PV-L1_1.jpg');
select set_config('app.queue_sys', '1', true);
update public.orders set pickup_photos = 'y/b_PV-L1_0.jpg', pickup_photo_at = now() where code = 'HD-990104-0002';
select set_config('app.queue_sys', '0', true);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000d1","role":"authenticated"}', true);
set local role authenticated;
update public.orders set pickup_photos = 'z/forged_PV-BV_1.jpg', pickup_photo_at = now() where code = 'HD-990104-0001';
select throws_ok($$select public.order_add_pickup_photo('HD-990104-0001', 'z/a_PV-BV_2.jpg')$$, '42501', null, 'Quầy không gắn ảnh vé thay lái xe');
reset role;
select is((select pickup_photos from public.orders where code = 'HD-990104-0001'), null, 'Ghi thẳng ảnh vé bị trả về giá trị cũ');
select is((select pickup_photo_at from public.orders where code = 'HD-990104-0001'), null, 'Ghi thẳng giờ ảnh vé bị trả về giá trị cũ');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000d1","role":"authenticated"}', true);
set local role authenticated;
select is((select (e ->> 'pickup_required')::boolean from jsonb_array_elements(public.trip_feed() -> 'rows') e where e ->> 'code' = 'HD-990104-0001'),
  true, 'Chuyến mới bắt buộc có ảnh vé');
select ok((select e ->> 'pickup_photo_at' is null from jsonb_array_elements(public.trip_feed() -> 'rows') e where e ->> 'code' = 'HD-990104-0001'), 'Bảng tin thấy chuyến thiếu ảnh vé');
select ok((select e ->> 'pickup_photo_at' is not null from jsonb_array_elements(public.trip_feed() -> 'rows') e where e ->> 'code' = 'HD-990104-0002'), 'Chuyến có ảnh vé có giờ ảnh');
select is((select e ->> 'pickup_photos' from jsonb_array_elements(public.dropoff_gallery() -> 'rows') e where e ->> 'code' = 'HD-990104-0002'),
  'y/b_PV-L1_0.jpg', 'Kho ảnh trả cả ảnh vé lúc đón');
reset role;

select * from finish();
rollback;
