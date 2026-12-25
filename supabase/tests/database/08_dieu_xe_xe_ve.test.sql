-- M07 đợt 1: bảng điều xe, giao xe tay, XE VỀ (bù giờ do máy chủ tính), tiền lái xe thu dọc đường.
begin;
select no_plan();
-- 0053: ảnh trả khách phải có thật trong kho Storage; bài này dựng sẵn "ảnh đã tải lên" cho từng lái xe
create function pg_temp.obj(p_path text, p_uid uuid) returns void language sql security definer as $$
  insert into storage.objects (bucket_id, name, owner) values ('tra-khach', p_path, p_uid)
$$;
-- 0046: app gọi assign_cars_manual (bắt buộc lý do); bài này kiểm luật giao xe ở hàm gốc
grant execute on function public.assign_cars(text, text[]) to authenticated;
-- 0046 đã thu quyền ghi thẳng; cấp tạm trong bài này để vẫn kiểm được trigger bảo vệ (phòng thủ lớp hai)
grant insert, update, delete on public.orders, public.driver_status to authenticated;

insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('DX-BV', 'DX Quầy', '0955000001', 'Bán vé', 'ban_ve', '1', false),
  ('DX-DH', 'DX Điều hành', '0955000002', 'Điều hành', 'dieu_hanh', '1', false),
  ('DX-L1', 'DX Lái 1', '0955000003', 'Lái xe', 'lai_xe', '1', false),
  ('DX-L2', 'DX Lái 2', '0955000004', 'Lái xe', 'lai_xe', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', 'bv@dx.local', '{"phone":"0955000001","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000a2', 'dh@dx.local', '{"phone":"0955000002","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000a3', 'l1@dx.local', '{"phone":"0955000003","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000a4', 'l2@dx.local', '{"phone":"0955000004","code":"1"}');

insert into public.routes (code, name, route_group, duration_min, price) values ('ZT1', 'Gói thử 60 phút', 'Nhóm 1', 60, 300000);
insert into public.app_settings (key, value) values ('overtime_allowance_min', '0'), ('overtime_grace_min', '10')
  on conflict (key) do update set value = excluded.value;   -- các phần cũ kiểm cơ chế: không du di, ngưỡng 10
update public.vehicles set status = 'Bảo trì';
insert into public.vehicles (code, status, battery) values
  ('DX1', 'Sẵn sàng', 90), ('DX2', 'Sẵn sàng', 80), ('DX3', 'Sẵn sàng', 70), ('DX4', 'Sẵn sàng', 60);

-- đơn thử (chạy bằng quyền hệ thống nên không bị trigger đổi số)
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, paid) values
  ('HD-990101-0001', 'ZT1', 10, 2, 600000, 'Chờ điều xe', 'Đoàn thử', true),
  ('HD-990101-0002', 'ZT1', 3, 1, 300000, 'Chờ điều xe', 'Khách thử', true);

-- lái xe không xem được bảng điều xe
-- 0100: quầy không còn quyền dispatch.complete mặc định; test này kiểm hàm hoàn tất chuyến nên cấp riêng cho nhân viên quầy
insert into public.user_permission_overrides (staff_id, perm_key, effect, reason, created_by)
  select id, 'dispatch.complete', 'allow', 'test hàm complete_trip', 'ADMIN' from public.staff where code = 'DX-BV';

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a3","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.dispatch_board()$$, '42501', null, 'Lái xe không xem bảng điều xe');
select throws_ok($$select public.assign_cars('HD-990101-0001', array['DX1','DX2'])$$, '42501', null, 'Lái xe không giao xe tay');
select throws_ok($$select public.complete_trip('HD-990101-0001')$$, '42501', null, 'Lái xe không bấm XE VỀ');
reset role;

-- quầy giao xe tay
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
set local role authenticated;
create temp table _b as select public.dispatch_board() as b;
select is((select jsonb_array_length(b -> 'waiting') from _b), 2, 'Bảng điều xe: 2 đơn đang chờ');
select ok((select b::text !~ '0[0-9]{9}' from _b), 'Bảng điều xe không có số điện thoại khách');
select is((select jsonb_array_length(b -> 'ready') from _b), 4, 'Có 4 xe sẵn sàng');
select throws_ok($$select public.assign_cars('HD-990101-0001', array['DX1'])$$, 'P0001', null, 'Đoàn cần 2 xe, chọn 1 bị từ chối');
select throws_ok($$select public.assign_cars('HD-990101-0001', array['DX1','DX1'])$$, 'P0001', null, 'Chọn trùng một xe bị từ chối');
select lives_ok($$select public.assign_cars('HD-990101-0001', array['DX2','DX1'])$$, 'Giao 2 xe cho đoàn');
select throws_ok($$select public.assign_cars('HD-990101-0001', array['DX3','DX4'])$$, 'P0001', null, 'Đơn đã Đang chạy không giao lại');
select throws_ok($$select public.assign_cars('HD-990101-0002', array['DX1'])$$, 'P0001', 'Xe DX1 vừa được giao cho đơn khác, chọn xe khác', 'Xe vừa bị đơn khác giao → báo rõ');
reset role;
select is((select status from public.orders where code = 'HD-990101-0001'), 'Đang chạy', 'Đơn chuyển Đang chạy');
select is((select vehicle_codes from public.orders where code = 'HD-990101-0001'), 'DX1, DX2', 'Mã xe sắp theo thứ tự');
select ok((select started_at is not null from public.orders where code = 'HD-990101-0001'), 'Giờ chạy do máy chủ ghi');
select is((select count(*)::int from public.vehicles where code in ('DX1','DX2') and status = 'Đang chạy'), 2, 'Cả 2 xe Đang chạy');

select set_config('request.jwt.claims', '{}', true);
-- xe đang do lái xe giữ trong hàng lượt: không giao tay
select set_config('app.queue_sys', '1', true);
insert into public.driver_status (day, staff_code, car_code, state, queued_at)
values ((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'DX-L2', 'DX3', 'cho', now());
select set_config('app.queue_sys', '0', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.assign_cars('HD-990101-0002', array['DX3'])$$, 'P0001', null, 'Xe đang trong hàng lượt không giao tay');
select lives_ok($$select public.assign_cars('HD-990101-0002', array['DX4'])$$, 'Giao xe tự do DX4');
reset role;

select set_config('request.jwt.claims', '{}', true);
-- XE VỀ: quá giờ 60 phút → trần 300.000đ / xe; đoàn 2 xe → 600.000đ
update public.orders set started_at = now() - interval '120 minutes' where code = 'HD-990101-0001';
-- một lái xe vẫn ở đúng đơn này, một lái xe đã nhận lượt khác
select set_config('app.queue_sys', '1', true);
insert into public.driver_status (day, staff_code, car_code, state, order_code, queued_at)
values ((now() at time zone 'Asia/Ho_Chi_Minh')::date - 1, 'DX-L1', 'DX1', 'dang_chay', 'HD-990101-0001', now());
update public.driver_status set state = 'dang_chay', order_code = 'HD-990101-0002' where staff_code = 'DX-L2';
select set_config('app.queue_sys', '0', true);
update public.orders set driver_codes = 'DX-L1' where code = 'HD-990101-0001';

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
set local role authenticated;
create temp table _p as select public.trip_preview('HD-990101-0001') as p;
select is((select (p ->> 'overtime_min')::int from _p), 60, 'Xem trước: quá 60 phút');
select is((select (p ->> 'max_amount')::int from _p), 600000, 'Xem trước: bù giờ 2 xe = 600.000đ (máy chủ tính)');
select is((select (p ->> 'suggest')::int from _p), 600000, 'Gợi ý thu đủ');
select is((select (p ->> 'can_waive')::boolean from _p), false, 'Quầy không có quyền miễn bù giờ');
select throws_ok($$select public.complete_trip('HD-990101-0001', 0)$$, 'P0001', null, 'Miễn bù giờ không lý do bị từ chối');
select lives_ok($$select public.complete_trip('HD-990101-0001', 999999999)$$, 'Nhập vượt trần → máy chủ kẹp, vẫn hoàn tất');
reset role;
select is((select status from public.orders where code = 'HD-990101-0001'), 'Hoàn tất', 'Đơn Hoàn tất');
select is((select overtime_amount from public.orders where code = 'HD-990101-0001'), 600000, 'Bù giờ bị kẹp đúng trần 600.000đ');
select is((select amount from public.orders where code = 'HD-990101-0001'), 1200000, 'Tổng tiền = vé + bù giờ');
select ok((select ended_at is not null from public.orders where code = 'HD-990101-0001'), 'Giờ về do máy chủ ghi');
select is((select reconciled from public.orders where code = 'HD-990101-0001'), false, 'Có bù giờ → cần đối soát lại');
select is((select count(*)::int from public.vehicles where code in ('DX1','DX2') and status = 'Sẵn sàng'), 2, 'Xe về Sẵn sàng');
select is((select state from public.driver_status where staff_code = 'DX-L1'), 'nghi', 'Lái xe ở đúng đơn → về nghỉ');
select is((select trips from public.driver_status where staff_code = 'DX-L1'), 1, 'Tính 1 chuyến cho lái xe đó');
select is((select state from public.driver_status where staff_code = 'DX-L2'), 'dang_chay', 'Lái xe đã nhận chuyến khác không bị đá');
select throws_ok($$select public.complete_trip('HD-990101-0001')$$, 'P0001', null, 'Bấm XE VỀ lần 2 bị từ chối (chống trùng)');

select set_config('request.jwt.claims', '{}', true);
-- Điều hành miễn bù giờ có lý do → ghi nhật ký
update public.orders set started_at = now() - interval '90 minutes' where code = 'HD-990101-0002';
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a2","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.complete_trip('HD-990101-0002', 0, 'Xe hỏng giữa đường, khách đợi')$$, 'Điều hành miễn bù giờ (có lý do)');
reset role;
select is((select overtime_amount from public.orders where code = 'HD-990101-0002'), 0, 'Đã miễn bù giờ');
select is((select amount from public.orders where code = 'HD-990101-0002'), 300000, 'Tiền vé giữ nguyên');
select is((select overtime_min from public.orders where code = 'HD-990101-0002'), 30, 'Vẫn ghi số phút quá');
select is((select count(*)::int from public.change_log where tbl = 'orders' and row_key = 'HD-990101-0002' and op = 'WAIVE_OT'), 1, 'Nhật ký miễn bù giờ');

select set_config('request.jwt.claims', '{}', true);
-- đơn "quên bấm" từ ngày trước: quầy ghi 0đ kèm lý do được; không lý do thì không
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, paid, started_at, vehicle_codes)
values ('HD-990101-0003', 'ZT1', 2, 1, 300000, 'Đang chạy', 'Đơn cũ', true, now() - interval '2 days', 'DX4');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
set local role authenticated;
select is((select (public.trip_preview('HD-990101-0003') ->> 'odd')::boolean), true, 'Đơn ngày trước: cảnh báo quên bấm');
select is((select (public.trip_preview('HD-990101-0003') ->> 'suggest')::int), 0, 'Gợi ý 0đ');
select throws_ok($$select public.complete_trip('HD-990101-0003', 0)$$, 'P0001', null, 'Ghi 0đ cần lý do');
select lives_ok($$select public.complete_trip('HD-990101-0003', 0, 'Đơn hôm trước quên bấm')$$, 'Quầy ghi 0đ cho đơn quên bấm');
reset role;
select is((select overtime_amount from public.orders where code = 'HD-990101-0003'), 0, 'Đơn cũ không bị thu bù giờ');

-- Báo cáo bù giờ: quầy nào cũng xem được để đối chiếu; lái xe thì không
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a3","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.overtime_report()$$, '42501', null, 'Lái xe không xem báo cáo bù giờ');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
set local role authenticated;
create temp table _o as select public.overtime_report() as r;
select is((select jsonb_array_length(r -> 'rows') from _o), 3, 'Báo cáo hôm nay có 3 chuyến quá giờ');
select is((select (x ->> 'charged')::int from _o, jsonb_array_elements(r -> 'rows') x where x ->> 'code' = 'HD-990101-0001'), 600000, 'Đã thu 600.000đ');
select is((select (x ->> 'max')::int from _o, jsonb_array_elements(r -> 'rows') x where x ->> 'code' = 'HD-990101-0001'), 600000, 'Trần máy chủ 600.000đ');
select is((select x ->> 'by' from _o, jsonb_array_elements(r -> 'rows') x where x ->> 'code' = 'HD-990101-0001'), 'DX Quầy', 'Ghi người bấm XE VỀ');
select is((select x ->> 'drivers' from _o, jsonb_array_elements(r -> 'rows') x where x ->> 'code' = 'HD-990101-0001'), 'DX Lái 1', 'Báo cáo bù giờ có tên lái xe chạy chuyến');
select is((select (x ->> 'charged')::int from _o, jsonb_array_elements(r -> 'rows') x where x ->> 'code' = 'HD-990101-0002'), 0, 'Đơn được miễn: thu 0đ');
select is((select (x ->> 'max')::int from _o, jsonb_array_elements(r -> 'rows') x where x ->> 'code' = 'HD-990101-0002'), 150000, 'Đơn được miễn: vẫn thấy trần 150.000đ');
select is((select x ->> 'reason' from _o, jsonb_array_elements(r -> 'rows') x where x ->> 'code' = 'HD-990101-0002'), 'Xe hỏng giữa đường, khách đợi', 'Thấy lý do miễn');
select is((select jsonb_array_length(public.overtime_report(current_date + 5) -> 'rows')), 0, 'Ngày khác không có dòng nào');
reset role;

select set_config('request.jwt.claims', '{}', true);
-- khách dọc đường lái xe thu tiền: quầy nhận tiền
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, paid, payment_method, driver_codes)
values ('HD-990101-0004', 'ZT1', 2, 1, 300000, 'Hoàn tất', 'Khách dọc đường', false, 'Tiền mặt (lái xe thu)', 'DX-L1');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a3","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.road_cash_pending()$$, '42501', null, 'Lái xe không xem danh sách tiền chờ nộp');
select throws_ok($$select public.road_cash_received('HD-990101-0004')$$, '42501', null, 'Lái xe không tự xác nhận đã nộp');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
set local role authenticated;
select is((select jsonb_array_length(public.road_cash_pending())), 1, 'Quầy thấy 1 khoản lái xe chưa nộp');
select lives_ok($$select public.road_cash_received('HD-990101-0004')$$, 'Quầy nhận tiền lái xe nộp');
select throws_ok($$select public.road_cash_received('HD-990101-0004')$$, 'P0001', null, 'Nhận 2 lần bị từ chối');
select is((select jsonb_array_length(public.road_cash_pending())), 0, 'Danh sách chờ nộp trống');
reset role;
select is((select paid from public.orders where code = 'HD-990101-0004'), true, 'Đơn đã thu');

-- ===== Đợt A chống gian lận: ngưỡng miễn 10 phút, giờ trả theo ảnh, bảng tin, thống kê =====
select set_config('request.jwt.claims', '{}', true);
insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader)
values ('DX-KT', 'DX Kế toán', '0955000005', 'Kế toán', 'ke_toan', '1', false);
insert into auth.users (id, email, raw_user_meta_data)
values ('00000000-0000-0000-0000-0000000000a5', 'kt@dx.local', '{"phone":"0955000005","code":"1"}');
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, paid, started_at, driver_codes) values
  ('HD-990101-0005', 'ZT1', 2, 1, 300000, 'Đang chạy', 'Quá 8 phút', true, now() - interval '68 minutes', 'DX-L1'),
  ('HD-990101-0006', 'ZT1', 2, 1, 300000, 'Đang chạy', 'Quầy bấm trễ', true, now() - interval '100 minutes', 'DX-L1'),
  ('HD-990101-0007', 'ZT1', 2, 1, 300000, 'Đang chạy', 'Ảnh lái xe', true, now() - interval '10 minutes', 'DX-L1');
select set_config('app.queue_sys', '1', true);
update public.orders set dropoff_at = started_at + interval '75 minutes' where code = 'HD-990101-0006';
select set_config('app.queue_sys', '0', true);

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
set local role authenticated;
select is((select (public.trip_preview('HD-990101-0005') ->> 'max_amount')::int), 0, 'Quá 8 phút trong ngưỡng 10 phút: không tính tiền');
select is((select (public.trip_preview('HD-990101-0005') ->> 'grace_min')::int), 10, 'Ngưỡng miễn tự động 10 phút');
select lives_ok($$select public.complete_trip('HD-990101-0005')$$, 'Trong ngưỡng: hoàn tất, không cần lý do');
select is((select (public.trip_preview('HD-990101-0006') ->> 'overtime_min')::int), 15, 'Bấm trễ: vẫn tính đến giờ lái xe gửi ảnh (quá 15 phút)');
select is((select (public.trip_preview('HD-990101-0006') ->> 'max_amount')::int), 75000, 'Trần theo giờ ảnh: 75.000đ');
select lives_ok($$select public.complete_trip('HD-990101-0006')$$, 'Quầy bấm XE VỀ trễ');
reset role;
select is((select overtime_amount from public.orders where code = 'HD-990101-0005'), 0, 'Trong ngưỡng: thu 0đ');
select is((select overtime_min from public.orders where code = 'HD-990101-0005'), 8, 'Vẫn ghi số phút quá thật');
select is((select overtime_amount from public.orders where code = 'HD-990101-0006'), 75000, 'Bấm trễ không làm giảm tiền: thu 75.000đ');
select is((select ended_at from public.orders where code = 'HD-990101-0006'),
          (select started_at + interval '75 minutes' from public.orders where code = 'HD-990101-0006'), 'Giờ trả = giờ ảnh, không phải giờ bấm');

-- lái xe gửi ảnh → máy chủ ghi giờ trả; lái xe không tự sửa giờ trả
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a3","role":"authenticated"}', true);
set local role authenticated;
select pg_temp.obj('2026-12-04/HD-990101-0007_DX-L1_090000.jpg', '00000000-0000-0000-0000-0000000000a3');
select lives_ok($$select public.order_add_dropoff_photo('HD-990101-0007', '2026-12-04/HD-990101-0007_DX-L1_090000.jpg')$$, 'Lái xe gắn ảnh trả khách');
update public.orders set dropoff_at = now() - interval '300 minutes' where code = 'HD-990101-0007';
reset role;
select is((select dropoff_at from public.orders where code = 'HD-990101-0007'), now(), 'Giờ trả do máy chủ ghi, lái xe sửa trực tiếp không được');

-- bảng tin: quầy xem được, lái xe thì không
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a3","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.trip_feed()$$, '42501', null, 'Lái xe không xem bảng tin chuyến');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a2","role":"authenticated"}', true);
set local role authenticated;
select ok((select jsonb_array_length(public.trip_feed() -> 'rows')) >= 5, 'Điều hành xem được bảng tin chuyến');
select is((select (x ->> 'max')::int from jsonb_array_elements(public.trip_feed() -> 'rows') x where x ->> 'code' = 'HD-990101-0006'), 75000, 'Bảng tin có trần máy chủ tính');
select throws_ok($$select public.waive_stats()$$, '42501', null, 'Điều hành không xem thống kê miễn theo người');
reset role;

-- thống kê miễn theo người: kế toán / giám đốc
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a5","role":"authenticated"}', true);
set local role authenticated;
create temp table _w as select public.waive_stats() as w;
select is((select (x ->> 'waived')::int from _w, jsonb_array_elements(w -> 'counters') x where x ->> 'code' = 'DX-DH'), 1, 'Điều hành DX-DH miễn 1 chuyến');
select is((select (x ->> 'waived_amount')::int from _w, jsonb_array_elements(w -> 'counters') x where x ->> 'code' = 'DX-DH'), 150000, 'Tổng tiền miễn của DX-DH');
select ok((select (x ->> 'trips')::int >= 3 from _w, jsonb_array_elements(w -> 'counters') x where x ->> 'code' = 'DX-BV'), 'Quầy DX-BV đã bấm XE VỀ từ 3 chuyến');
select ok((select (x ->> 'trips')::int >= 3 from _w, jsonb_array_elements(w -> 'drivers') x where x ->> 'code' = 'DX-L1'), 'Thống kê theo lái xe');
reset role;

-- ===== Du di xuống xe: trừ 5 phút trước khi tính tiền =====
select set_config('request.jwt.claims', '{}', true);
insert into public.app_settings (key, value) values ('overtime_allowance_min', '5') on conflict (key) do update set value = excluded.value;
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, paid, started_at) values
  ('HD-990101-0008', 'ZT1', 2, 1, 300000, 'Đang chạy', 'Quá 14 phút', true, now() - interval '74 minutes'),
  ('HD-990101-0009', 'ZT1', 2, 1, 300000, 'Đang chạy', 'Quá 25 phút', true, now() - interval '85 minutes');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
set local role authenticated;
select is((select (public.trip_preview('HD-990101-0008') ->> 'overtime_min')::int), 14, 'Quá 14 phút thật');
select is((select (public.trip_preview('HD-990101-0008') ->> 'allowance_min')::int), 5, 'Du di xuống xe 5 phút');
select is((select (public.trip_preview('HD-990101-0008') ->> 'counted_min')::int), 9, 'Phút tính tiền = 14 − 5 = 9');
select is((select (public.trip_preview('HD-990101-0008') ->> 'max_amount')::int), 0, '9 phút ≤ ngưỡng miễn 10 → không thu');
select is((select (public.trip_preview('HD-990101-0009') ->> 'overtime_min')::int), 25, 'Quá 25 phút thật');
select is((select (public.trip_preview('HD-990101-0009') ->> 'counted_min')::int), 20, 'Phút tính tiền = 25 − 5 = 20');
select is((select (public.trip_preview('HD-990101-0009') ->> 'max_amount')::int), 100000, 'Tiền = 20 phút × 5.000đ');
select lives_ok($$select public.complete_trip('HD-990101-0009')$$, 'Hoàn tất chuyến quá 25 phút');
reset role;
select is((select overtime_amount from public.orders where code = 'HD-990101-0009'), 100000, 'Thu 100.000đ (đã trừ du di)');
select is((select overtime_min from public.orders where code = 'HD-990101-0009'), 25, 'Vẫn ghi số phút quá thật 25');

-- ===== Cấu hình thật chủ chốt: du di 7 phút, không ngưỡng riêng =====
select set_config('request.jwt.claims', '{}', true);
insert into public.app_settings (key, value) values ('overtime_allowance_min', '7'), ('overtime_grace_min', '0')
  on conflict (key) do update set value = excluded.value;
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, paid, started_at) values
  ('HD-990101-0010', 'ZT1', 2, 1, 300000, 'Đang chạy', 'Quá 7 phút', true, now() - interval '67 minutes'),
  ('HD-990101-0011', 'ZT1', 2, 1, 300000, 'Đang chạy', 'Quá 8 phút', true, now() - interval '68 minutes'),
  ('HD-990101-0012', 'ZT1', 2, 1, 300000, 'Đang chạy', 'Quá 25 phút', true, now() - interval '85 minutes');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
set local role authenticated;
select is((select (public.trip_preview('HD-990101-0010') ->> 'max_amount')::int), 0, 'Du di 7 phút: quá 7 phút không thu');
select is((select (public.trip_preview('HD-990101-0011') ->> 'max_amount')::int), 5000, 'Quá 8 phút: tính 1 phút = 5.000đ');
select is((select (public.trip_preview('HD-990101-0012') ->> 'counted_min')::int), 18, 'Quá 25 phút: tính 18 phút');
select is((select (public.trip_preview('HD-990101-0012') ->> 'max_amount')::int), 90000, 'Quá 25 phút: 18 × 5.000đ = 90.000đ');
select lives_ok($$select public.complete_trip('HD-990101-0012')$$, 'Hoàn tất chuyến quá 25 phút');
reset role;
select is((select overtime_amount from public.orders where code = 'HD-990101-0012'), 90000, 'Thu 90.000đ');

-- ===== Cấu hình chủ chốt cuối: du di 5 phút, quá hơn thì thu đủ số phút thật =====
select set_config('request.jwt.claims', '{}', true);
insert into public.app_settings (key, value) values ('overtime_allowance_min', '0'), ('overtime_grace_min', '5')
  on conflict (key) do update set value = excluded.value;
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, paid, started_at) values
  ('HD-990101-0013', 'ZT1', 2, 1, 300000, 'Đang chạy', 'Quá 5 phút', true, now() - interval '65 minutes'),
  ('HD-990101-0014', 'ZT1', 2, 1, 300000, 'Đang chạy', 'Quá 6 phút', true, now() - interval '66 minutes'),
  ('HD-990101-0015', 'ZT1', 2, 1, 300000, 'Đang chạy', 'Quá 25 phút', true, now() - interval '85 minutes');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
set local role authenticated;
select is((select (public.trip_preview('HD-990101-0013') ->> 'max_amount')::int), 0, 'Du di 5 phút: quá 5 phút không thu');
select is((select (public.trip_preview('HD-990101-0014') ->> 'max_amount')::int), 30000, 'Quá 6 phút: thu đủ 6 phút = 30.000đ (không trừ)');
select is((select (public.trip_preview('HD-990101-0015') ->> 'max_amount')::int), 125000, 'Quá 25 phút: thu đủ 25 phút = 125.000đ');
select lives_ok($$select public.complete_trip('HD-990101-0015')$$, 'Hoàn tất chuyến quá 25 phút');
reset role;
select is((select overtime_amount from public.orders where code = 'HD-990101-0015'), 125000, 'Thu 125.000đ');
select is((select overtime_min from public.orders where code = 'HD-990101-0015'), 25, 'Ghi 25 phút quá');

-- 0122: gói bến xe (no_overtime) không tính bù giờ dù chạy quá giờ
select set_config('request.jwt.claims', '{}', true);
insert into public.routes (code, name, route_group, duration_min, price, no_overtime) values ('ZT2', 'Gói bến xe thử 60 phút', 'Nhóm 2', 60, 600000, true);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, paid, started_at, driver_codes)
values ('HD-990101-0777', 'ZT2', 2, 1, 600000, 'Đang chạy', 'Khách bến xe', true, now() - interval '100 minutes', 'DX-L1');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
set local role authenticated;
select is((select (public.trip_preview('HD-990101-0777') ->> 'overtime_min')::int), 0, 'Gói bến xe: chạy quá 40 phút vẫn không có phút bù giờ');
select is((select (public.trip_preview('HD-990101-0777') ->> 'max_amount')::int), 0, 'Gói bến xe: trần bù giờ 0đ');
select is((select x ->> 'duration_min' from jsonb_array_elements(public.dispatch_board() -> 'active') x where x ->> 'code' = 'HD-990101-0777'), null, 'Gói bến xe: bảng điều xe không có thời lượng → không đếm ngược / quá giờ');
select lives_ok($$select public.complete_trip('HD-990101-0777')$$, 'Gói bến xe: bấm XE VỀ không cần lý do');
reset role;
select is((select overtime_amount from public.orders where code = 'HD-990101-0777'), 0, 'Gói bến xe: thu bù giờ 0đ');
select is((select overtime_min from public.orders where code = 'HD-990101-0777'), 0, 'Gói bến xe: ghi 0 phút quá giờ');

select * from finish();
rollback;
