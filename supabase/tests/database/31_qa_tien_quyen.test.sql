-- QA 10/12/2026 (kiểm thử độc lập). Mỗi dòng "ok" mô tả hành vi ĐÚNG mong muốn.
-- Dòng "not ok" = LỖI ĐÃ XÁC NHẬN, mã QA-xxx ghi trong mô tả, chi tiết ở qa/bugs.md. KHÔNG sửa test cho xanh.
begin;
-- 0102: quầy phải vào ca mới bán vé; test này không kiểm điều đó (xem test 65)
insert into public.app_settings (key, value) values ('counter_need_checkin', '0') on conflict (key) do update set value = '0';
select no_plan();
insert into public.app_settings (key, value) values ('driver_need_checkin', '0') on conflict (key) do update set value = '0';
create function pg_temp.tok(p_code text) returns uuid language sql security definer as $$
  select public_token from public.orders where code = p_code $$;

insert into public.staff (code, full_name, phone, dept, role, activation_code) values
  ('QA-L1', 'QA Lái 1', '0957000001', 'Lái xe', 'lai_xe', '1'),
  ('QA-BV', 'QA Quầy',  '0957000003', 'Bán vé', 'ban_ve', '1'),
  ('QA-KT', 'QA Kế toán', '0957000004', 'Kế toán', 'ke_toan', '1'),
  ('QA-CTV', 'QA CTV', '0957000005', 'CTV', 'ctv', '1');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000aa01', 'l1@qa.local', '{"phone":"0957000001","code":"1"}'),
  ('00000000-0000-0000-0000-00000000aa03', 'bv@qa.local', '{"phone":"0957000003","code":"1"}'),
  ('00000000-0000-0000-0000-00000000aa04', 'kt@qa.local', '{"phone":"0957000004","code":"1"}'),
  ('00000000-0000-0000-0000-00000000aa05', 'ctv@qa.local', '{"phone":"0957000005","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('QA1', 'Gói QA 60p', 'Nhóm 1', 60, 300000);
insert into public.vehicles (code, status, battery) values ('QAV1', 'Sẵn sàng', 90), ('QAV9', 'Bảo trì', 50);

-- ===== QA-101: Kế toán ghi THẲNG bảng app_settings, vượt qua quyền settings.general =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000aa04","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.settings_general_save('', '', 5)$$, '42501', null, 'Kế toán KHÔNG có quyền cấu hình chung qua hàm (đúng)');
select throws_ok($$update public.app_settings set value = '99999999' where key = 'waive_limit_counter'$$, '42501', null, 'QA-101: ghi thẳng bảng cài đặt bị chặn (hạn mức)');
select throws_ok($$update public.app_settings set value = '999' where key = 'overtime_grace_min'$$, '42501', null, 'QA-101: ghi thẳng bảng cài đặt bị chặn (ngưỡng)');
reset role;
select is((select value from public.app_settings where key = 'waive_limit_counter'), '50000',
  'QA-101: Kế toán không được tự nâng hạn mức quầy tự miễn bù giờ (50.000đ) bằng cách ghi thẳng bảng');
select is((select value from public.app_settings where key = 'overtime_grace_min'), '5',
  'QA-101: Kế toán không được đổi ngưỡng miễn bù giờ thành 999 phút (hàm chỉ cho 0–60)');

-- ===== QA-102: Quầy chèn THẲNG một dòng chốt ca giả, bỏ qua mọi kiểm tra của shift_close =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000aa03","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$insert into public.shift_closings (shift_date, counter, closed_by, expected_cash, counted_cash, expected_transfer, counted_transfer, order_count)
  values (current_date, 'Cửa Hiển Nhơn', null, 0, 0, 0, 0, 0)$$, '42501', null,
  'QA-102: Quầy không được chèn thẳng dòng chốt ca (tiền dự kiến = 0, không ghi nhật ký)');
reset role;

-- ===== QA-103: Lái xe "chụp ảnh trả khách" bằng đường dẫn bịa, sớm → giờ kết thúc bị chốt sớm, mất tiền bù giờ =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000aa03","role":"authenticated"}', true);
set local role authenticated;
create temp table _s as select public.sell_order('cccccccc-0000-0000-0000-000000000001', 'Sau Điện Thái Hòa', 4, 'QA1', 'Tiền mặt', 'Khách tự đến', null, 'Khách QA', '0911000111') as r;
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000aa01","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.driver_take_car('QAV1', 80, '{"tires":true,"lights":true,"brakes":true,"mirrors":true,"seats":true}'::jsonb)$$, 'Lái QA nhận xe');
select lives_ok($$select public.driver_start(pg_temp.tok((select r ->> 'code' from _s)))$$, 'Lái QA quét vé');
-- chưa hề upload ảnh nào vào Storage
select throws_ok($$select public.order_add_dropoff_photo((select r ->> 'code' from _s), 'khong-co-that/x_QA-L1_.jpg')$$, 'P0001', null,
  'QA-103a: Không gắn được "ảnh" không có trong kho Storage');
select throws_ok($$select public.driver_dropoff('Thái Hòa')$$, 'P0001', 'Chụp ảnh khách xuống xe trước khi báo đã trả khách', 'QA-103: chưa có ảnh thật thì chưa báo trả khách được');
reset role;
-- ảnh thật: nằm trong kho, do chính lái xe tải lên, tên có mã đơn + mã lái xe; người khác không gắn hộ được
create function pg_temp.obj(p_path text, p_uid uuid) returns void language sql security definer as $$
  insert into storage.objects (bucket_id, name, owner) values ('tra-khach', p_path, p_uid)
$$;
select pg_temp.obj('2026-12-11/' || (select r ->> 'code' from _s) || '_QA-L1_090000.jpg', '00000000-0000-0000-0000-00000000aa01');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000aa01","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.order_add_dropoff_photo((select r ->> 'code' from _s), '2026-12-11/' || (select r ->> 'code' from _s) || '_QA-L1_090000.jpg')$$, 'QA-103: ảnh thật của chính lái xe gắn được');
reset role;
-- Giả lập thời gian: chuyến bắt đầu 150 phút trước, lái xe gắn "ảnh" bịa ở phút thứ 30 (dropoff_at do hàm trên ghi)
set local session_replication_role = replica;   -- bỏ qua trigger bảo vệ chỉ để DỰNG tình huống (started_at bị khoá)
update public.orders set started_at = now() - interval '150 minutes',
       dropoff_at = coalesce(dropoff_at, now()) - interval '120 minutes' where code = (select r ->> 'code' from _s);
set local session_replication_role = origin;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000aa01","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.driver_dropoff('Thái Hòa')$$, 'Lái QA báo trả khách sau 150 phút thật');
reset role;
select ok((select overtime_min >= 85 from public.orders where code = (select r ->> 'code' from _s)),
  'QA-103b: Chạy thật 150 phút gói 60 phút phải tính bù giờ ~90 phút, không lấy giờ "ảnh" gắn sớm');
select ok(exists(select 1 from storage.objects o join public.orders x on position(o.name in x.dropoff_photos) > 0
                  where x.code = (select r ->> 'code' from _s)),
  'QA-103c: Đơn hoàn tất phải có ảnh trả khách thật trong kho');

-- ===== QA-104: Lái xe đổi thẳng trạng thái xe đang Bảo trì thành Sẵn sàng (việc của kỹ thuật) =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000aa01","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$update public.vehicles set status = 'Sẵn sàng', battery = 100 where code = 'QAV9'$$, '42501', null, 'QA-104: ghi thẳng bảng xe bị chặn');
reset role;
select is((select status from public.vehicles where code = 'QAV9'), 'Bảo trì',
  'QA-104: Lái xe không được tự đưa xe Bảo trì về Sẵn sàng bằng API');

-- ===== QA-105: Hàm cũ road_order_create bỏ qua quyền động (queue.self) =====
insert into public.user_permission_overrides (staff_id, perm_key, effect, reason)
  select id, 'queue.self', 'deny', 'QA thử khoá' from public.staff where code = 'QA-L1';
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000aa01","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.driver_road_order(2, 'QA1', 'thử')$$, '42501', null, 'Hàm mới: lái xe bị khoá quyền thì không tạo khách dọc đường (đúng)');
select throws_ok($$select public.road_order_create(2, 'QA1', 'thử')$$, '42501', null,
  'QA-105: Hàm cũ road_order_create cũng phải chặn lái xe đã bị khoá quyền');
reset role;

-- ===== QA-106: CTV / lái xe đọc được SĐT + hoa hồng của toàn bộ nhân viên =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000aa05","role":"authenticated"}', true);
set local role authenticated;
create temp table _st as select count(*)::int n from public.staff where phone is not null and code <> 'QA-CTV';
reset role;
select is((select n from _st), 0, 'QA-106: CTV (người ngoài) không đọc được SĐT của nhân viên khác');


-- ===== QA-107: queue_pass kiểm quyền sai khi người gọi không phải nhân viên (NULL lọt qua) =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000ffff","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.queue_pass('QA-L1')$$, 'P0001', 'Không có quyền',
  'QA-107: Người không phải nhân viên gọi queue_pass phải bị báo "Không có quyền" ngay dòng đầu');
reset role;

-- ===== Đúng thiết kế (bằng chứng không phải lỗi) =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000aa01","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$insert into public.attendance (staff_code, kind, lat, lng) values ('QA-BV', 'vao', 0, 0)$$, '42501', null,
  'Chấm công giả toạ độ / giả người bị khoá ghi thẳng (đúng)');
select throws_ok($$select activation_code from public.staff limit 1$$, '42501', null, 'Lái xe không đọc được mã kích hoạt (đúng)');
select throws_ok($$select * from public.orders limit 1$$, '42501', null, 'Lái xe không đọc thẳng bảng orders (đúng)');
select throws_ok($$select public.order_assign_drivers('x', array['QA-L1'])$$, '42501', null, 'Hàm cũ order_assign_drivers chặn lái xe (đúng)');
select throws_ok($$select public.assign_cars_manual('x', array['QAV1'], 'abc')$$, '42501', null, 'Hàm cũ assign_cars_manual chặn lái xe (đúng)');
reset role;
select * from finish();
rollback;
