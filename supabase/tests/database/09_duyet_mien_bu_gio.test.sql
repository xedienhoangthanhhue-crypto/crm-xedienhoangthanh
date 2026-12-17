-- M07 đợt B: quầy tự miễn trong mức, vượt mức thì chờ người thứ hai duyệt; QR công khai không lộ dữ liệu khách.
begin;
select no_plan();
-- 0046 đã thu quyền ghi thẳng; cấp tạm trong bài này để vẫn kiểm được trigger bảo vệ (phòng thủ lớp hai)
grant insert, update, delete on public.orders, public.driver_status to authenticated;

insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('WV-BV', 'WV Quầy', '0956000001', 'Bán vé', 'ban_ve', '1', false),
  ('WV-DH', 'WV Điều hành', '0956000002', 'Điều hành', 'dieu_hanh', '1', false),
  ('WV-D2', 'WV Điều hành 2', '0956000003', 'Điều hành', 'dieu_hanh', '1', false),
  ('WV-L1', 'WV Lái 1', '0956000004', 'Lái xe', 'lai_xe', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000b1', 'bv@wv.local', '{"phone":"0956000001","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000b2', 'dh@wv.local', '{"phone":"0956000002","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000b3', 'd2@wv.local', '{"phone":"0956000003","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000b4', 'l1@wv.local', '{"phone":"0956000004","code":"1"}');

insert into public.routes (code, name, route_group, duration_min, price) values ('WT1', 'Gói thử 60 phút', 'Nhóm 1', 60, 300000);
insert into public.app_settings (key, value) values ('overtime_allowance_min', '0'), ('overtime_grace_min', '0'),
  ('complaint_phone', '0900000000')
  on conflict (key) do update set value = excluded.value;

insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, paid, started_at) values
  ('HD-990102-0001', 'WT1', 2, 1, 300000, 'Đang chạy', 'Nhỏ', true, now() - interval '66 minutes'),   -- quá 6 phút = 30.000đ
  ('HD-990102-0002', 'WT1', 10, 2, 600000, 'Đang chạy', 'Lớn', true, now() - interval '120 minutes'), -- quá 60 phút × 2 xe = 600.000đ
  ('HD-990102-0003', 'WT1', 10, 2, 600000, 'Đang chạy', 'Lớn 2', true, now() - interval '120 minutes'),
  ('HD-990102-0004', 'WT1', 2, 1, 300000, 'Đang chạy', 'Điều hành miễn', true, now() - interval '120 minutes');

-- ===== quầy miễn nhỏ (≤ 50.000đ): xong ngay =====
-- 0100: quầy không còn quyền dispatch.complete mặc định; test này kiểm hàm hoàn tất chuyến nên cấp riêng cho nhân viên quầy
insert into public.user_permission_overrides (staff_id, perm_key, effect, reason, created_by)
  select id, 'dispatch.complete', 'allow', 'test hàm complete_trip', 'ADMIN' from public.staff where code = 'WV-BV';

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b1","role":"authenticated"}', true);
set local role authenticated;
select is((select (public.trip_preview('HD-990102-0001') ->> 'waive_limit')::int), 50000, 'Xem trước báo mức quầy tự miễn');
select lives_ok($$select public.complete_trip('HD-990102-0001', 0, 'khách quen, trả xe chậm')$$, 'Quầy miễn 30.000đ có lý do');
reset role;
select is((select overtime_amount from public.orders where code = 'HD-990102-0001'), 0, 'Đã miễn ngay');
select is((select ot_waive_status from public.orders where code = 'HD-990102-0001'), null, 'Không cần duyệt');

-- ===== quầy miễn lớn (> 50.000đ): chờ duyệt, tạm thu đủ =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b1","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.complete_trip('HD-990102-0002', 0)$$, 'P0001', null, 'Miễn không lý do bị từ chối');
select lives_ok($$select public.complete_trip('HD-990102-0002', 0, 'xe hỏng giữa đường')$$, 'Quầy xin miễn 600.000đ');
reset role;
select is((select status from public.orders where code = 'HD-990102-0002'), 'Hoàn tất', 'Chuyến vẫn Hoàn tất');
select is((select overtime_amount from public.orders where code = 'HD-990102-0002'), 600000, 'Tạm thu đủ 600.000đ');
select is((select ot_waive_status from public.orders where code = 'HD-990102-0002'), 'cho_duyet', 'Chờ duyệt');
select is((select ot_waive_by from public.orders where code = 'HD-990102-0002'), 'WV-BV', 'Ghi người đề nghị');
select is((select amount from public.orders where code = 'HD-990102-0002'), 1200000, 'Tiền đơn gồm cả bù giờ tạm thu');

-- quầy ghi thẳng cột duyệt: bị trả về giá trị cũ
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b1","role":"authenticated"}', true);
set local role authenticated;
update public.orders set ot_waive_status = 'da_duyet', overtime_amount = 0 where code = 'HD-990102-0002';
reset role;
select is((select ot_waive_status from public.orders where code = 'HD-990102-0002'), 'cho_duyet', 'Quầy không tự đổi trạng thái duyệt');
select is((select overtime_amount from public.orders where code = 'HD-990102-0002'), 600000, 'Quầy không tự hạ tiền bù giờ');

-- quyền duyệt
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b1","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.overtime_waive_decide('HD-990102-0002', true)$$, '42501', null, 'Quầy không được duyệt');
select throws_ok($$select public.waive_pending()$$, '42501', null, 'Quầy không xem danh sách chờ duyệt');
select is((select (public.unresolved_trips() ->> 'waive_pending')::int), 1, 'Quầy (người chốt ca) thấy còn 1 chuyến chờ duyệt');
reset role;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b4","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.overtime_waive_decide('HD-990102-0002', true)$$, '42501', null, 'Lái xe không được duyệt');
select throws_ok($$select public.unresolved_trips()$$, '42501', null, 'Lái xe không đếm chuyến chưa xử lý');
reset role;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b2","role":"authenticated"}', true);
set local role authenticated;
select is((select jsonb_array_length(public.waive_pending())), 1, 'Điều hành thấy 1 đề nghị chờ duyệt');
select is((select (public.unresolved_trips() ->> 'waive_pending')::int), 1, 'Đếm chuyến chờ duyệt = 1 (chặn chốt ca)');
select throws_ok($$select public.overtime_waive_decide('HD-990102-0002', false)$$, 'P0001', null, 'Từ chối phải ghi lý do');
select lives_ok($$select public.overtime_waive_decide('HD-990102-0002', true)$$, 'Điều hành duyệt miễn');
select throws_ok($$select public.overtime_waive_decide('HD-990102-0002', true)$$, 'P0001', null, 'Không duyệt lần 2');
reset role;
select is((select overtime_amount from public.orders where code = 'HD-990102-0002'), 0, 'Sau duyệt: bù giờ về 0');
select is((select amount from public.orders where code = 'HD-990102-0002'), 600000, 'Sau duyệt: tiền đơn chỉ còn vé');
select is((select ot_waive_status from public.orders where code = 'HD-990102-0002'), 'da_duyet', 'Trạng thái đã duyệt');
select is((select ot_waive_decided_by from public.orders where code = 'HD-990102-0002'), 'WV-DH', 'Ghi người duyệt');
select is((select reconciled from public.orders where code = 'HD-990102-0002'), false, 'Đối soát lại sau khi đổi tiền');
select is((select count(*)::int from public.change_log where tbl = 'orders' and row_key = 'HD-990102-0002' and op = 'WAIVE_DECIDE'), 1, 'Nhật ký duyệt');

-- ===== từ chối: giữ nguyên tiền =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b1","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.complete_trip('HD-990102-0003', 100000, 'khách nghèo')$$, 'Quầy xin giảm còn 100.000đ (miễn 500.000đ)');
reset role;
select is((select ot_waive_amount from public.orders where code = 'HD-990102-0003'), 500000, 'Số tiền xin miễn = 500.000đ');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b3","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.overtime_waive_decide('HD-990102-0003', false, 'không có bằng chứng')$$, 'Từ chối kèm lý do');
reset role;
select is((select overtime_amount from public.orders where code = 'HD-990102-0003'), 600000, 'Từ chối: vẫn thu đủ');
select is((select ot_waive_status from public.orders where code = 'HD-990102-0003'), 'tu_choi', 'Trạng thái từ chối');

-- ===== người đề nghị không tự duyệt =====
select set_config('request.jwt.claims', '{}', true);
update public.orders set ot_waive_status = 'cho_duyet', ot_waive_by = 'WV-DH', ot_waive_amount = 100000 where code = 'HD-990102-0003';
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b2","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.overtime_waive_decide('HD-990102-0003', true)$$, 'P0001', null, 'Người đề nghị không tự duyệt');
reset role;

-- ===== điều hành miễn thẳng, không qua chờ duyệt =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b2","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.complete_trip('HD-990102-0004', 0, 'sự cố do công ty')$$, 'Điều hành miễn trực tiếp');
reset role;
select is((select ot_waive_status from public.orders where code = 'HD-990102-0004'), null, 'Điều hành miễn không cần duyệt');
select is((select overtime_amount from public.orders where code = 'HD-990102-0004'), 0, 'Đã miễn');

-- ===== trang công khai (QR) =====
select set_config('request.jwt.claims', '{}', true);
create temp table _tk as select public_token as t from public.orders where code = 'HD-990102-0002';
grant select on _tk to anon;
set local role anon;
select is((select public.public_trip_status((select t from _tk)) ->> 'code'), 'HD-990102-0002', 'Khách quét QR thấy mã đơn');
select is((select public.public_trip_status((select t from _tk)) ->> 'complaint_phone'), '0900000000', 'Số khiếu nại đọc từ cài đặt');
select ok((select not (public.public_trip_status((select t from _tk)) ? 'customer_name')), 'Không lộ tên khách');
select ok((select not (public.public_trip_status((select t from _tk)) ? 'customer_phone')), 'Không lộ SĐT');
select ok((select not (public.public_trip_status((select t from _tk)) ? 'drivers')), 'Không lộ lái xe');
select is((select public.public_trip_status('11111111-1111-1111-1111-111111111111'::uuid)), null, 'Mã lạ → không có gì');
select throws_ok($$select public.waive_pending()$$, '42501', null, 'Ẩn danh không xem danh sách chờ duyệt');
reset role;

select * from finish();
rollback;
