-- 0051: sửa theo báo cáo test vòng 2 (1000 vé) — tín hiệu hàng chờ, tan ca rồi quay lại, xe đang sạc, chốt ca, số chuyến.
begin;
-- 0102: quầy phải vào ca mới bán vé; test này không kiểm điều đó (xem test 65)
insert into public.app_settings (key, value) values ('counter_need_checkin', '0') on conflict (key) do update set value = '0';
select no_plan();
insert into public.app_settings (key, value) values ('driver_need_checkin', '0') on conflict (key) do update set value = '0';

insert into public.staff (code, full_name, phone, dept, role, activation_code) values
  ('SC-L1', 'SC Lái 1', '0958000001', 'Lái xe', 'lai_xe', '1'),
  ('SC-L2', 'SC Lái 2', '0958000002', 'Lái xe', 'lai_xe', '1'),
  ('SC-BV', 'SC Quầy',  '0958000003', 'Bán vé', 'ban_ve', '1');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000005c1', 'l1@sc.local', '{"phone":"0958000001","code":"1"}'),
  ('00000000-0000-0000-0000-0000000005c2', 'l2@sc.local', '{"phone":"0958000002","code":"1"}'),
  ('00000000-0000-0000-0000-0000000005c3', 'bv@sc.local', '{"phone":"0958000003","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('SC1', 'Gói SC', 'Nhóm 1', 60, 250000);
insert into public.vehicles (code, status, battery) values ('SCV1', 'Sẵn sàng', 90), ('SCV2', 'Sẵn sàng', 90);

create temp table _ok as select '{"tires":true,"lights":true,"brakes":true,"mirrors":true,"seats":true}'::jsonb as c;
grant select on _ok to authenticated;

-- ---------- 1. Tan ca rồi nhận xe khác: không phải "đổi xe" ----------
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000005c1","role":"authenticated"}', true);
set local role authenticated;
select public.driver_take_car('SCV1', 90, (select c from _ok));
select public.driver_set_state('tan_ca');
select lives_ok($$select public.driver_take_car('SCV2', 80, (select c from _ok))$$,
  'Tan ca rồi nhận xe khác không bắt nhập lý do đổi xe');
reset role;
select is((select count(*)::int from public.driver_events where staff_code = 'SC-L1' and kind = 'doi_xe'), 0,
  'Không ghi nhật ký đổi xe khi quay lại sau tan ca');
select is((select driver_id from public.vehicles where code = 'SCV1'), null, 'Xe cũ không còn đứng tên lái xe');
select is((select status from public.vehicles where code = 'SCV1'), 'Đang sạc', 'Xe cũ vẫn ở bãi sạc');

-- ---------- 2. Tan ca → tạm nghỉ khi xe đã có người khác nhận: rời xe ----------
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000005c1","role":"authenticated"}', true);
set local role authenticated;
select public.driver_set_state('tan_ca');                       -- SCV2 về bãi sạc
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000005c2","role":"authenticated"}', true);
set local role authenticated;
select public.driver_take_car('SCV2', 70, (select c from _ok));  -- lái xe 2 nhận SCV2
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000005c1","role":"authenticated"}', true);
set local role authenticated;
create temp table _tn as select public.driver_set_state('tam_nghi') as r;
reset role;
select is((select (r ->> 'car_lost')::boolean from _tn), true, 'Tạm nghỉ sau tan ca: báo mất xe khi xe đã có người nhận');
select is((select car_code from public.driver_status where staff_code = 'SC-L1'), null, 'Tạm nghỉ sau tan ca: rời xe người khác đang giữ');

-- ---------- 3. Tan ca rồi quay lại với xe cũ: xe về Sẵn sàng ----------
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000005c2","role":"authenticated"}', true);
set local role authenticated;
select public.driver_set_state('tan_ca');
select is((select status from public.vehicles where code = 'SCV2'), 'Đang sạc', 'Tan ca: xe về bãi sạc');
select public.driver_set_state('nghi');
reset role;
select is((select car_code from public.driver_status where staff_code = 'SC-L2'), 'SCV2', 'Quay lại: giữ xe cũ');
select is((select status from public.vehicles where code = 'SCV2'), 'Sẵn sàng', 'Quay lại với xe cũ: xe Sẵn sàng');

-- ---------- 4. Xe đang sạc không nhận chuyến ----------
update public.vehicles set status = 'Đang sạc' where code = 'SCV2';
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000005c3","role":"authenticated"}', true);
set local role authenticated;
create temp table _s1 as select public.sell_order('cccccccc-0000-0000-0000-000000000051', 'Sau Điện Thái Hòa', 2, 'SC1', 'Tiền mặt') as r;
grant select on _s1 to authenticated;
select throws_ok($$select public.order_start_manual((select r ->> 'code' from _s1), 'SC-L2', 'lái xe không quét được')$$,
  'P0001', 'Xe SCV2 đang sạc (nhận lại xe, kiểm xe trước), không nhận chuyến được', 'Xe đang sạc không nhận chuyến');
reset role;

-- ---------- 5. Tín hiệu hàng chờ: chỉ khi vé vào / rời hàng chờ ----------
-- Máy kiểm tra cục bộ không có Supabase Realtime: dựng tạm hàm gửi ghi vào bảng (chỉ khi thiếu; giao dịch rollback).
do $$
begin
  if to_regclass('realtime.messages') is null then
    create schema if not exists realtime;
    create table realtime.messages (topic text, event text, payload jsonb);
    create function realtime.send(payload jsonb, event text, topic text, private boolean default true) returns void
      language sql as 'insert into realtime.messages (topic, event, payload) values (topic, event, payload)';
  end if;
end $$;
create temp table _n0 as select count(*)::int as n from realtime.messages where topic = 'orders-pulse';
select set_config('request.jwt.claims', '', true);
update public.orders set dropoff_photos = 'x.jpg' where code = (select r ->> 'code' from _s1);
select is((select count(*)::int from realtime.messages where topic = 'orders-pulse'), (select n from _n0),
  'Sửa đơn không đổi hàng chờ: không phát tín hiệu');
update public.orders set status = 'Hủy' where code = (select r ->> 'code' from _s1);
select ok((select count(*)::int from realtime.messages where topic = 'orders-pulse') > (select n from _n0),
  'Vé rời hàng chờ: phát tín hiệu');
select ok(exists (select 1 from pg_trigger where tgname = 'orders_pulse_ins')
      and exists (select 1 from pg_trigger where tgname = 'orders_pulse_upd')
      and not exists (select 1 from pg_trigger where tgname = 'orders_pulse_trg'), 'Trigger tín hiệu tách thêm / sửa');

-- ---------- 6. Chốt ca: đếm đơn trả thêm bằng chuyển khoản ----------
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000005c3","role":"authenticated"}', true);
set local role authenticated;
create temp table _s2 as select public.sell_order('cccccccc-0000-0000-0000-000000000052', 'Cửa Hiển Nhơn', 2, 'SC1', 'Tiền mặt') as r;
reset role;
select set_config('request.jwt.claims', '', true);
update public.orders set amount = 400000 where code = (select r ->> 'code' from _s2);
insert into public.order_adjustments (order_code, by_code, kind, amount, old_amount, new_amount, method, reason, settled)
  values ((select r ->> 'code' from _s2), 'SC-BV', 'thu_them', 150000, 250000, 400000, 'Chuyển khoản QR', 'đổi gói', true);
create temp table _sh as
  select private.shift_expected((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'Cửa Hiển Nhơn') as r;
select is((select (r ->> 'transfer_orders')::int from _sh), 1, 'Chốt ca: đơn trả thêm bằng chuyển khoản được đếm');
select is((select (r ->> 'cash_orders')::int from _sh), 1, 'Chốt ca: vẫn đếm đơn tiền mặt');
select is((select (r ->> 'transfer_sales')::int from _sh), 150000, 'Chốt ca: tiền chuyển khoản không đổi');

-- ---------- 7. Số chuyến Hoàn tất theo giờ trả khách ----------
insert into public.staff (code, full_name, phone, dept, role, activation_code) values ('SC-GD', 'SC GĐ', '0958000004', 'x', 'giam_doc', '1');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000005c4', 'gd@sc.local', '{"phone":"0958000004","code":"1"}');
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, paid, counter, vehicle_codes, driver_codes) values
  ('HD-990131-0001', 'SC1', 2, 1, 250000, 'Hoàn tất', 'Bán hôm qua, trả hôm nay', true, 'Sau Điện Thái Hòa', 'SCV1', 'SC-L1');
update public.orders set created_at = now() - interval '2 days', ended_at = now() where code = 'HD-990131-0001';
create temp table _base as
  select count(*)::int as n from public.orders
   where status = 'Hoàn tất' and ended_at >= (now() at time zone 'Asia/Ho_Chi_Minh')::date::timestamp at time zone 'Asia/Ho_Chi_Minh';
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000005c4","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
create temp table _d as select public.dashboard_day() as r;
create temp table _p as select public.report_period((now() at time zone 'Asia/Ho_Chi_Minh')::date, (now() at time zone 'Asia/Ho_Chi_Minh')::date) as r;
reset role;
select is((select (r -> 'kpi' ->> 'done')::int from _d), (select n from _base), 'Tổng quan: chuyến bán hôm trước, trả hôm nay tính hôm nay');
select is((select (r -> 'cur' ->> 'done')::int from _p), (select n from _base), 'Báo cáo kỳ: Hoàn tất theo giờ trả khách');
select is((select (x ->> 'done')::int from _d, jsonb_array_elements(r -> 'days') x
            where (x ->> 'day')::date = (now() at time zone 'Asia/Ho_Chi_Minh')::date), (select n from _base),
  'Biểu đồ 30 ngày: Hoàn tất theo ngày trả khách');
-- 0052: ngày trong bảng 30 ngày là "YYYY-MM-DD", không kèm giờ / múi giờ
select is((select count(*)::int from _d, jsonb_array_elements(r -> 'days') x
            where x ->> 'day' !~ '^\d{4}-\d{2}-\d{2}$'), 0, 'Bảng 30 ngày trả ngày dạng YYYY-MM-DD');

select * from finish();
rollback;
