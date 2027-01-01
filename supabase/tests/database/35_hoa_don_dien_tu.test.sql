-- Hóa đơn điện tử: chỉ kế toán / giám đốc xuất; chặn trùng; tổng khớp tiền thu; khóa đơn đã xuất hóa đơn.
begin;
-- Bài này kiểm với cấu hình năm 2026 (8%, C26…); đổi thuế năm 2027 đã có bài 81
update public.app_settings set value = '2999-01-01' where key = 'einvoice_vat_next_from';
select no_plan();
update public.app_settings set value = '0' where key = 'einvoice_locked';

insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('EI-KT', 'EI Kế toán', '0993000001', 'Kế toán', 'ke_toan', '1', false),
  ('EI-BV', 'EI Quầy',    '0993000002', 'Bán vé',  'ban_ve',  '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000e01', 'kt@ei.local', '{"phone":"0993000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000e02', 'bv@ei.local', '{"phone":"0993000002","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('EI1', 'Gói EI', 'Nhóm 1', 60, 300000);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, paid, payment_method, counter,
                           invoice_company, invoice_tax_code, invoice_address) values
  ('EI-0001', 'EI1', 2, 1, 300000, 'Hoàn tất',   true, 'Tiền mặt', 'Cửa Hiển Nhơn', 'Công ty Thử', '0100109106', '1 Lê Lợi, Huế'),
  ('EI-0002', 'EI1', 2, 1, 300000, 'Đang chạy',  true, 'Tiền mặt', 'Cửa Hiển Nhơn', 'Công ty Thử', '0100109106', '1 Lê Lợi, Huế'),
  ('EI-0003', 'EI1', 2, 1, 300000, 'Hoàn tất',   true, 'Chuyển khoản', 'Cửa Hiển Nhơn', 'Công ty Thử', '0100109106', '1 Lê Lợi, Huế');

-- Quầy bị từ chối
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000e02","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.einvoice_list()$$, '42501', null, 'Quầy KHÔNG xem danh sách hóa đơn');
select throws_ok($$select public.einvoice_prepare('EI-0001', 'Công ty Thử', '0100109106', '1 Lê Lợi', null)$$, '42501', null, 'Quầy KHÔNG xuất hóa đơn');
select is((select count(*)::int from public.einvoices), 0, 'Quầy không đọc được bảng hóa đơn');
reset role;

-- Kế toán
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000e01","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.einvoice_prepare('EI-0001', 'Công ty Thử', '0100109106', '1 Lê Lợi', null)$$, 'P0001',
  'Chưa cấu hình hóa đơn: điền thuế suất, mẫu số, ký hiệu, tên và địa chỉ bên bán ở phần Cài đặt hóa đơn', 'Thiếu cấu hình thì từ chối, câu rõ ràng');
select lives_ok($$select public.einvoice_save_settings(8, '1/001', 'C26THT', 'Công ty Hoàng Thành', '2 Trần Hưng Đạo, Huế')$$, 'Lưu cấu hình');
select throws_ok($$select public.einvoice_save_settings(30, '1/001', 'C26THT', 'A B C', 'D E F')$$, 'P0001', null, 'Thuế suất vô lý bị từ chối');
select ok(jsonb_array_length(public.einvoice_list() -> 'eligible') = 2, 'Có 2 đơn đủ điều kiện (đơn đang chạy không có)');
select throws_ok($$select public.einvoice_prepare('EI-0002', 'Công ty Thử', '0100109106', '1 Lê Lợi', null)$$, 'P0001', null, 'Đơn đang chạy không xuất được');
select throws_ok($$select public.einvoice_prepare('EI-0001', 'Công ty Thử', '123', '1 Lê Lợi', null)$$, 'P0001', null, 'MST sai bị từ chối');

select is(public.einvoice_prepare('EI-0001', 'Công ty Thử', '0100109106', '1 Lê Lợi', 'a@b.vn') -> 'lines' -> 0 ->> 'ticket', '300000', 'Prepare ok, dòng vé 300000');
select throws_ok($$select public.einvoice_prepare('EI-0001', 'Công ty Thử', '0100109106', '1 Lê Lợi', null)$$, 'P0001', null, 'Prepare lần 2 cùng đoàn bị từ chối');
reset role;
select is((select count(*)::int from public.einvoices where group_key = 'EI-0001'), 1, 'Chỉ 1 dòng hóa đơn');
select set_config('ei.id', (select id::text from public.einvoices where group_key = 'EI-0001'), false);

set local role authenticated;
select throws_ok($$select public.einvoice_set_payload(current_setting('ei.id')::bigint,
  '{"summarizeInfo":{"totalAmountWithTax":299999}}'::jsonb, 277777, 22222, 299999)$$, 'P0001', null, 'Tổng khác tiền đã thu bị từ chối');
select throws_ok($$select public.einvoice_set_payload(current_setting('ei.id')::bigint,
  '{"summarizeInfo":{"totalAmountWithTax":300000},"buyerPhoneNumber":"0905"}'::jsonb, 277778, 22222, 300000)$$, 'P0001', null, 'Payload có SĐT người mua bị từ chối');
select lives_ok($$select public.einvoice_set_payload(current_setting('ei.id')::bigint,
  '{"summarizeInfo":{"totalAmountWithTax":300000},"generalInvoiceInfo":{"templateCode":"1/001"}}'::jsonb, 277778, 22222, 300000)$$, 'Tổng khớp thì lưu được');
select throws_ok($$select public.einvoice_recheck_ticket(current_setting('ei.id')::bigint)$$, 'P0001', null, 'Kiểm tra lại trước 90 giây bị từ chối');
select lives_ok($$select public.einvoice_record(current_setting('ei.id')::bigint, '{"kind":"unknown","error_code":"TIMEOUT"}'::jsonb)$$, 'Ghi kết quả không rõ');
reset role;
select is((select status from public.einvoices where group_key = 'EI-0001'), 'khong_ro', 'Trạng thái không rõ');

-- lùi 91 giây rồi kiểm tra lại được
update public.einvoices set last_sent_at = now() - interval '91 seconds' where group_key = 'EI-0001';
set local role authenticated;
select lives_ok($$select public.einvoice_recheck_ticket(current_setting('ei.id')::bigint)$$, 'Sau 90 giây kiểm tra lại được');
select lives_ok($$select public.einvoice_record(current_setting('ei.id')::bigint, '{"kind":"ok","invoice_no":"C26THT1"}'::jsonb)$$, 'Ghi có số hóa đơn');
select lives_ok($$select public.einvoice_record(current_setting('ei.id')::bigint, '{"kind":"unknown"}'::jsonb)$$, 'Ghi đè lần sau không lỗi');
reset role;
select is((select status from public.einvoices where group_key = 'EI-0001'), 'da_phat_hanh', 'Đã phát hành không lùi trạng thái');
select is((select invoice_no from public.einvoices where group_key = 'EI-0001'), 'C26THT1', 'Số hóa đơn được giữ');

-- khóa đơn đã có hóa đơn
select throws_ok($$update public.orders set status = 'Hủy' where code = 'EI-0001'$$, 'P0001', null, 'Đơn đã xuất hóa đơn không hủy được');
select lives_ok($$update public.orders set note = 'ghi chú' where code = 'EI-0001'$$, 'Sửa ghi chú vẫn được');

-- 0136: đoàn công ty 2 vé, chờ xuất từng vé; đoàn cũ đã có hóa đơn gộp thì không xuất lại
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, paid, payment_method, counter, group_id,
                           invoice_company, invoice_tax_code, invoice_address) values
  ('EI-0011', 'EI1', 7, 1, 300000, 'Hoàn tất', true, 'Tiền mặt', 'Cửa Hiển Nhơn', '00000000-0000-0000-0000-0000000000c1', 'Công ty Mới', '0100109106', '1 Lê Lợi, Huế'),
  ('EI-0012', 'EI1', 7, 1, 300000, 'Hoàn tất', true, 'Tiền mặt', 'Cửa Hiển Nhơn', '00000000-0000-0000-0000-0000000000c1', 'Công ty Mới', '0100109106', '1 Lê Lợi, Huế'),
  ('EI-0021', 'EI1', 7, 1, 300000, 'Hoàn tất', true, 'Tiền mặt', 'Cửa Hiển Nhơn', '00000000-0000-0000-0000-0000000000c2', 'Công ty Cũ', '0100109106', '1 Lê Lợi, Huế'),
  ('EI-0022', 'EI1', 7, 1, 300000, 'Hoàn tất', true, 'Tiền mặt', 'Cửa Hiển Nhơn', '00000000-0000-0000-0000-0000000000c2', 'Công ty Cũ', '0100109106', '1 Lê Lợi, Huế');
insert into public.einvoices (group_key, order_codes, transaction_uuid, buyer_company, buyer_address, vat_percent, status, invoice_no, total_with_tax, created_by, created_at)
values ('00000000-0000-0000-0000-0000000000c2', array['EI-0021','EI-0022'], 'uuid-gop-cu-0136', 'Công ty Cũ', '1 Lê Lợi, Huế', 8, 'da_phat_hanh', 'C26THT9', 600000, 'EI-KT', '2026-12-27 15:00+07');
set local role authenticated;
select is((select string_agg(x ->> 'group_key', ',' order by x ->> 'group_key') from jsonb_array_elements(public.einvoice_list() -> 'eligible') x
            where x ->> 'company' in ('Công ty Mới', 'Công ty Cũ')), 'EI-0011,EI-0012', 'Chờ xuất: mỗi vé một dòng, vé trong hóa đơn gộp cũ không hiện');
select is(jsonb_array_length(public.einvoice_prepare('EI-0011', 'Công ty Mới', '0100109106', '1 Lê Lợi', null) -> 'lines'), 1, 'Kế toán xuất từng vé');
select throws_ok($$select public.einvoice_prepare('EI-0022', 'Công ty Cũ', '0100109106', '1 Lê Lợi', null)$$, 'P0001', 'Vé EI-0022 đã nằm trong hóa đơn số C26THT9', 'Vé trong hóa đơn gộp cũ không xuất lần hai');
reset role;

-- 0137: khóa cuối ở bảng, mọi loại hóa đơn mới chỉ được đúng một vé
select throws_ok($$insert into public.einvoices (group_key, order_codes, transaction_uuid, buyer_company, buyer_address, vat_percent, status, created_by, kind) values ('GOP-1', array['EI-0011','EI-0012'], 'uuid-gop-moi-0137-a', 'Công ty Mới', '', 8, 'dang_gui', 'EI-KT', 've')$$, '23514', null, 'Hóa đơn mới gộp 2 vé bị từ chối');
select throws_ok($$insert into public.einvoices (group_key, order_codes, transaction_uuid, buyer_company, buyer_address, vat_percent, status, created_by, kind) values ('GOP-2', array['EI-0011','EI-0012'], 'uuid-gop-moi-0137-b', 'Công ty Mới', '', 8, 'dang_gui', 'EI-KT', 'bu_gio')$$, '23514', null, 'Hóa đơn bù giờ gộp 2 vé bị từ chối');
select throws_ok($$insert into public.einvoices (group_key, order_codes, transaction_uuid, buyer_company, buyer_address, vat_percent, status, created_by, kind) values ('GOP-3', array[]::text[], 'uuid-gop-moi-0137-c', 'Công ty Mới', '', 8, 'dang_gui', 'EI-KT', 've')$$, '23514', null, 'Hóa đơn không có vé bị từ chối');
select throws_ok($$update public.einvoices set order_codes = array['EI-0011','EI-0012'] where group_key = 'EI-0011'$$, '23514', null, 'Không thêm vé vào hóa đơn mới được');
select lives_ok($$insert into public.einvoices (group_key, order_codes, transaction_uuid, buyer_company, buyer_address, vat_percent, status, created_by, kind) values ('EI-0012', array['EI-0012'], 'uuid-mot-ve-0137', 'Công ty Mới', '', 8, 'dang_gui', 'EI-KT', 've')$$, 'Hóa đơn một vé vẫn tạo được');
select lives_ok($$update public.einvoices set buyer_email = 'a@b.vn' where transaction_uuid = 'uuid-gop-cu-0136'$$, 'Hóa đơn gộp cũ vẫn cập nhật được');

select * from finish();
rollback;
