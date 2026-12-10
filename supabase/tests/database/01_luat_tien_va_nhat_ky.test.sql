-- Chuyển 13 mục của legacy/sql/99_tu_kiem_tra.sql sang pgTAP. Dữ liệu tự dựng, hoàn tác cuối file.
begin;
select no_plan();
-- 0046 đã thu quyền ghi thẳng; cấp tạm trong bài này để vẫn kiểm được trigger bảo vệ (phòng thủ lớp hai)
grant insert, update, delete on public.orders, public.driver_status to authenticated;

-- ---------- Dữ liệu thử: nhân viên + tài khoản đăng nhập (qua trigger kích hoạt thật) ----------
insert into public.staff (code, full_name, phone, dept, role, activation_code, commission_per_car) values
  ('TS-DH',  'Test Điều hành', '0911000001', 'Điều hành', 'dieu_hanh', '111111', 0),
  ('TS-CTV', 'Test CTV',       '0911000002', 'CTV',       'ctv',       '222222', 20000),
  ('TS-LX1', 'Test Lái xe 1',  '0911000003', 'Lái xe',    'lai_xe',    '333333', 0),
  ('TS-LX2', 'Test Lái xe 2',  '0911000004', 'Lái xe',    'lai_xe',    '444444', 0);

insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000a1', 'dh@test.local',  '{"phone":"0911000001","code":"111111"}'),
  ('00000000-0000-0000-0000-0000000000a2', 'ctv@test.local', '{"phone":"0911000002","code":"222222"}'),
  ('00000000-0000-0000-0000-0000000000a3', 'lx1@test.local', '{"phone":"0911000003","code":"333333"}'),
  ('00000000-0000-0000-0000-0000000000a4', 'lx2@test.local', '{"phone":"0911000004","code":"444444"}');

select ok((select count(*) = 4 from public.staff where auth_user_id is not null and code like 'TS-%'),
  'Kích hoạt bằng mã 6 số gắn đúng tài khoản cho 4 nhân viên');
select ok((select count(*) = 0 from public.staff where code like 'TS-%' and activation_code is not null),
  'Kích hoạt xong mã kích hoạt tự xóa');

-- Đoàn 2 xe đang chạy (hệ thống dựng, bỏ qua guard)
insert into public.orders (code, route_code, guests, vehicles_needed, amount, payment_method, paid, status,
                           started_at, vehicle_codes, driver_codes)
  values ('KT-2XE', 'T01', 10, 2, 0, 'Tiền mặt', true, 'Đang chạy', now() - interval '10 minutes', 'KT1, KT2', 'TS-LX1, TS-LX2');
select set_config('app.queue_sys', '1', true);
insert into public.driver_status (day, staff_code, car_code, state, order_code) values
  ((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'TS-LX1', 'KT1', 'dang_chay', 'KT-2XE'),
  ((now() at time zone 'Asia/Ho_Chi_Minh')::date, 'TS-LX2', 'KT2', 'dang_chay', 'KT-2XE');
select set_config('app.queue_sys', '0', true);

-- ================= vai trò ĐIỀU HÀNH =================
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
set local role authenticated;

-- 1. Gửi số tiền 1đ → máy chủ tính lại theo bảng giá
insert into public.orders (code, route_code, guests, vehicles_needed, amount, payment_method, paid, status, started_at, ctv_code)
  values ('KT-1', 'T02', 2, 1, 1, 'Tiền mặt', true, 'Đang chạy', now() - interval '75 minutes', 'TS-CTV');
reset role;
select is((select amount from public.orders where code = 'KT-1'), (select price from public.routes where code = 'T02'),
  '1. Giá vé do máy chủ tính, không theo số tiền client gửi');

-- 2. Điều hành sửa tiền / gói / đối soát / bù giờ khống
set local role authenticated;
update public.orders set amount = 999, route_code = 'T05', reconciled = true, paid = false,
  status = 'Hoàn tất', overtime_amount = 5000000, overtime_min = 500 where code = 'KT-1';
reset role;
select ok((select route_code = 'T02' and paid and not reconciled and overtime_min <= 16
           and amount = (select price from public.routes where code = 'T02') + overtime_amount
           from public.orders where code = 'KT-1'),
  '2. Không sửa được tiền/gói/đã thu/đối soát; bù giờ bị kẹp theo máy chủ');

-- 3. Hoa hồng CTV do máy chủ tính
select is((select ctv_commission from public.orders where code = 'KT-1'),
  (select commission_per_car from public.staff where code = 'TS-CTV'), '3. Hoa hồng CTV máy chủ tính');

-- 4. Đơn đã Hoàn tất không hủy/mở lại được
set local role authenticated;
update public.orders set status = 'Hủy' where code = 'KT-1';
reset role;
select is((select status from public.orders where code = 'KT-1'), 'Hoàn tất', '4. Không hủy được đơn đã hoàn tất');

-- 5. Giao 1 xe cho 2 đơn đang chạy
set local role authenticated;
select throws_ok(
  $$insert into public.orders (code, route_code, guests, vehicles_needed, amount, payment_method, paid, status, vehicle_codes)
    values ('KT-TRUNG', 'T01', 2, 1, 0, 'Tiền mặt', true, 'Đang chạy', 'KT1')$$,
  'P0001', null, '5. Chặn giao trùng xe');

-- 6. Phiếu chi không ghi thẳng vào bảng được (0050: chỉ qua RPC expense_create có kiểm quyền)
select throws_ok(
  $$insert into public.expenses (code, title, receiver, items)
    values ('KT-PC', 'kiem tra', 'A', '[{"name":"x","qty":-5,"unit":"cai","price":100000}]'::jsonb)$$,
  '42501', null, '6. Không ghi thẳng phiếu chi qua API');
-- 7. Giả tên người ghi nhật ký
insert into public.audit_logs (actor_id, action) values (1, 'KT gia mao');
reset role;
select is((select actor_id from public.audit_logs where action = 'KT gia mao'),
  (select id from public.staff where code = 'TS-DH'), '7. Nhật ký ghi đúng người làm, không giả được');

-- ================= vai trò LÁI XE =================
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a3","role":"authenticated"}', true);
set local role authenticated;

-- 8. Lái xe tự sửa số chuyến / tự nhảy trạng thái
update public.driver_status set trips = 80, state = 'toi_luot', order_code = 'HD-X'
  where day = (now() at time zone 'Asia/Ho_Chi_Minh')::date and staff_code = 'TS-LX1';
reset role;
select ok((select trips = 0 and state = 'dang_chay' and order_code = 'KT-2XE' from public.driver_status
           where staff_code = 'TS-LX1' and day = (now() at time zone 'Asia/Ho_Chi_Minh')::date),
  '8. Lái xe không tự sửa số chuyến / trạng thái');

-- 9. Lái xe bỏ "đã thu", hủy đơn, sửa SĐT
set local role authenticated;
update public.orders set paid = false where code = 'KT-2XE';
update public.orders set status = 'Hủy', customer_phone = '0999' where code = 'KT-2XE';
-- 10. Lái xe chỉ thấy đơn của mình
create temp table _r10 as select count(*)::int as n from public.orders where code = 'KT-1';
reset role;
select ok((select paid and status = 'Đang chạy' and customer_phone is distinct from '0999'
           from public.orders where code = 'KT-2XE'),
  '9. Lái xe không hủy đơn / bỏ "đã thu" / sửa SĐT');
select is((select n from _r10), 0, '10. Lái xe không xem được đơn của người khác');

-- 11. Đoàn 2 xe: xe đầu trả khách → đơn vẫn chạy; xe cuối trả khách → tự hoàn tất
set local role authenticated;
update public.driver_status set state = 'nghi'
  where day = (now() at time zone 'Asia/Ho_Chi_Minh')::date and staff_code = 'TS-LX1';
reset role;
select is((select status from public.orders where code = 'KT-2XE'), 'Đang chạy', '11a. Xe đầu về, đơn đoàn vẫn đang chạy');
update public.driver_status set state = 'cho'
  where day = (now() at time zone 'Asia/Ho_Chi_Minh')::date and staff_code = 'TS-LX2';
select is((select status from public.orders where code = 'KT-2XE'), 'Hoàn tất', '11b. Xe cuối về, đoàn tự hoàn tất');

-- 12. Số chuyến +1 do máy chủ
select is((select trips from public.driver_status
           where staff_code = 'TS-LX1' and day = (now() at time zone 'Asia/Ho_Chi_Minh')::date), 1,
  '12. Số chuyến máy chủ tự +1');

-- 13. Nhật ký thay đổi tự ghi trên đơn
select ok((select count(*) >= 2 from public.change_log where row_key = 'KT-1'), '13. change_log tự ghi cho đơn KT-1');

-- 14. Mã đơn do máy chủ cấp, tăng dần, đúng định dạng (0002)
-- 0050: chỉ hàm bán vé (SECURITY DEFINER) gọi được next_order_code, nên gọi bằng quyền hệ thống
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
create temp table _codes as select public.next_order_code() as a, public.next_order_code() as b;
reset role;
select ok((select a ~ '^HD-[0-9]{6}-[0-9]{4}$' and b > a from _codes), '14. Mã đơn HD-yymmdd-NNNN do máy chủ cấp, tăng dần');

select * from finish();
rollback;
