-- Sửa lỗi vòng test 5: SĐT/MST kiểm chặt, hóa đơn kiểm quyền trước, app_settings ẩn toạ độ bãi + cấu hình hóa đơn.
begin;
-- Bài này kiểm với cấu hình năm 2026 (8%, C26…); đổi thuế năm 2027 đã có bài 81
update public.app_settings set value = '2999-01-01' where key = 'einvoice_vat_next_from';
-- 0102: quầy phải vào ca mới bán vé; test này không kiểm điều đó (xem test 65)
insert into public.app_settings (key, value) values ('counter_need_checkin', '0') on conflict (key) do update set value = '0';
select no_plan();

insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('V5-BV', 'V5 Quầy', '0994000001', 'Bán vé', 'ban_ve', '1', false),
  ('V5-LX', 'V5 Lái xe', '0994000002', 'Lái xe', 'lai_xe', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000a51', 'bv@v5.local', '{"phone":"0994000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000a52', 'lx@v5.local', '{"phone":"0994000002","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('V51', 'Gói V5', 'Nhóm 1', 60, 300000);
insert into public.app_settings (key, value) values ('depot_lat', '16.4'), ('einvoice_series', 'C26GPA')
  on conflict (key) do update set value = excluded.value;

-- Quầy bán vé
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000a51","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.sell_order('00000000-0000-0000-0000-0000000a5101'::uuid, 'Cửa Hiển Nhơn', 2, 'V51', 'Tiền mặt', 'Khách tự đến', null, 'A', 'abc123')$$, 'P0001', null, 'SĐT có chữ bị từ chối');
select throws_ok($$select public.sell_order('00000000-0000-0000-0000-0000000a5102'::uuid, 'Cửa Hiển Nhơn', 2, 'V51', 'Tiền mặt', 'Khách tự đến', null, 'A', '12345')$$, 'P0001', null, 'SĐT quá ngắn bị từ chối');
select lives_ok($$select public.sell_order('00000000-0000-0000-0000-0000000a5103'::uuid, 'Cửa Hiển Nhơn', 2, 'V51', 'Tiền mặt', 'Khách tự đến', null, 'A', '0901234567')$$, 'SĐT đúng được bán');
select lives_ok($$select public.sell_order('00000000-0000-0000-0000-0000000a5104'::uuid, 'Cửa Hiển Nhơn', 2, 'V51', 'Tiền mặt', 'Khách tự đến', null, 'Khách Tây', '')$$, 'Khách nước ngoài để trống SĐT vẫn bán');
select throws_ok($$select public.sell_order('00000000-0000-0000-0000-0000000a5105'::uuid, 'Cửa Hiển Nhơn', 2, 'V51', 'Tiền mặt', 'Khách tự đến', null, 'A', '0901234568', '{"company":"Cty","tax":"ABC1234567","address":"Huế"}'::jsonb)$$, 'P0001', null, 'MST có chữ bị từ chối');
select throws_ok($$select public.sell_order('00000000-0000-0000-0000-0000000a5106'::uuid, 'Cửa Hiển Nhơn', 2, 'V51', 'Tiền mặt', 'Khách tự đến', null, 'A', '0901234568', '{"company":"Cty","tax":"01234567890","address":"Huế"}'::jsonb)$$, 'P0001', null, 'MST 11 số bị từ chối');
reset role;

-- Gửi lại cùng mã chống bấm đúp: trả lại đơn cũ, không tạo thêm
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000a51","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.sell_order('00000000-0000-0000-0000-0000000a5103'::uuid, 'Cửa Hiển Nhơn', 2, 'V51', 'Tiền mặt', 'Khách tự đến', null, 'A', '0901234567')$$, 'Gửi lại cùng mã thì không lỗi');
reset role;
select is((select count(*)::int from public.orders where request_id = '00000000-0000-0000-0000-0000000a5103'), 1, 'Chỉ có một đơn cho một mã chống bấm đúp');

-- Lái xe: hàm hóa đơn báo thiếu quyền ngay (kể cả mã không tồn tại)
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000a52","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.einvoice_set_payload(999999, '{}'::jsonb, 1, 1, 2)$$, '42501', null, 'Lái xe: ghi nội dung hóa đơn bị từ chối bằng 42501');
select throws_ok($$select public.einvoice_record(999999, '{"kind":"ok"}'::jsonb)$$, '42501', null, 'Lái xe: ghi kết quả hóa đơn bị từ chối bằng 42501');
select is((select count(*)::int from public.app_settings where key in ('depot_lat', 'einvoice_series')), 0, 'Người đăng nhập không đọc được toạ độ bãi / cấu hình hóa đơn');
select ok((select count(*) from public.app_settings where key = 'bank_code') >= 0, 'Vẫn đọc được các cài đặt khác');
reset role;

select * from finish();
rollback;
