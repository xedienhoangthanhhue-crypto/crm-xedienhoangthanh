-- Hóa đơn xuất ngay lúc bán: quầy chỉ xuất cho đơn có thông tin công ty, ghi hóa đơn của chính mình; mỗi vé một hóa đơn (0136).
begin;
-- Bài này kiểm với cấu hình năm 2026 (8%, C26…); đổi thuế năm 2027 đã có bài 81
update public.app_settings set value = '2999-01-01' where key = 'einvoice_vat_next_from';
select no_plan();
update public.app_settings set value = '0' where key = 'einvoice_locked';

insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('EL-BV1', 'EL Quầy 1', '0992000001', 'Bán vé', 'ban_ve', '1', false),
  ('EL-BV2', 'EL Quầy 2', '0992000002', 'Bán vé', 'ban_ve', '1', false),
  ('EL-LX',  'EL Lái xe', '0992000003', 'Lái xe', 'lai_xe', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000f01', 'bv1@el.local', '{"phone":"0992000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000f02', 'bv2@el.local', '{"phone":"0992000002","code":"1"}'),
  ('00000000-0000-0000-0000-000000000f03', 'lx@el.local',  '{"phone":"0992000003","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('EL1', 'Gói EL', 'Nhóm 1', 60, 300000);
insert into public.app_settings (key, value) values
  ('einvoice_vat_percent', '8'), ('einvoice_template_code', '1/001'), ('einvoice_series', 'C26GPA'),
  ('einvoice_seller_name', 'Công ty Hoàng Thành'), ('einvoice_seller_address', 'Huế')
on conflict (key) do update set value = excluded.value;
-- đoàn 2 xe chưa chạy (đã thu), 1 đơn lẻ không có thông tin công ty
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, paid, payment_method, counter, group_id,
                           invoice_company, invoice_tax_code, invoice_address) values
  ('EL-0001', 'EL1', 14, 1, 300000, 'Chờ điều xe', true, 'Tiền mặt', 'Cửa Hiển Nhơn', '00000000-0000-0000-0000-00000000aaaa', 'Công ty Thử', '0100109106', '1 Lê Lợi, Huế'),
  ('EL-0002', 'EL1', 14, 1, 300000, 'Chờ điều xe', true, 'Tiền mặt', 'Cửa Hiển Nhơn', '00000000-0000-0000-0000-00000000aaaa', 'Công ty Thử', '0100109106', '1 Lê Lợi, Huế');
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, paid, payment_method, counter) values
  ('EL-0003', 'EL1', 2, 1, 300000, 'Chờ điều xe', true, 'Tiền mặt', 'Cửa Hiển Nhơn');

-- Lái xe bị từ chối
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000f03","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.einvoice_prepare_sale('EL-0001')$$, '42501', null, 'Lái xe KHÔNG xuất hóa đơn lúc bán');
reset role;

-- Quầy 1
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000f01","role":"authenticated"}', true);
set local role authenticated;
select is(public.einvoice_prepare_sale('EL-0003') ->> 'skip', 'true', 'Khách lẻ khi công tắc tự xuất TẮT thì bỏ qua, không xuất (0104)');
select throws_ok($$select public.einvoice_prepare('EL-0001', 'X Y Z', '0100109106', 'A B C', null)$$, '42501', null, 'Quầy KHÔNG dùng hàm của kế toán');
select throws_ok($$select public.einvoice_prepare_sale('EL-0001', 'khong-phai-email')$$, 'P0001', null, 'Email nhận hóa đơn sai định dạng bị từ chối (0115)');
select is(jsonb_array_length(public.einvoice_prepare_sale('EL-0001', 'ketoan@thu.vn') -> 'lines'), 1, 'Vé 1 của đoàn công ty: hóa đơn chỉ 1 dòng (0136)');
select throws_ok($$select public.einvoice_prepare_sale('EL-0001')$$, 'P0001', null, 'Cùng một vé không xuất hóa đơn lần hai');
select is(public.einvoice_prepare_sale('EL-0002') -> 'lines' -> 0 ->> 'order_code', 'EL-0002', 'Vé 2 của đoàn: hóa đơn riêng (0136)');
reset role;
select set_config('el.id', (select id::text from public.einvoices where group_key = 'EL-0001'), false);
select is((select count(*)::int from public.einvoices where order_codes && array['EL-0001','EL-0002']), 2, 'Đoàn công ty 2 vé = 2 hóa đơn');
select set_config('el.id2', (select id::text from public.einvoices where group_key = 'EL-0002'), false);
select is((select buyer_email from public.einvoices where id = current_setting('el.id')::bigint), 'ketoan@thu.vn', 'Email quầy nhập lúc bán được chuyển vào hóa đơn (0115)');

set local role authenticated;
select lives_ok($$select public.einvoice_set_payload(current_setting('el.id')::bigint,
  '{"summarizeInfo":{"totalAmountWithTax":300000},"generalInvoiceInfo":{"templateCode":"1/001","invoiceSeries":"C26GPA"}}'::jsonb, 277778, 22222, 300000)$$, 'Quầy lưu nội dung hóa đơn của mình');
select lives_ok($$select public.einvoice_record(current_setting('el.id')::bigint, '{"kind":"ok","invoice_no":"31858","reservation_code":"ABC123"}'::jsonb)$$, 'Quầy ghi số hóa đơn');
select is(public.einvoice_for_order('EL-0001') ->> 'invoice_no', '31858', 'Vé 1 in số 31858');
select lives_ok($$select public.einvoice_record(current_setting('el.id2')::bigint, '{"kind":"ok","invoice_no":"31859"}'::jsonb)$$, 'Ghi số cho vé 2');
select is(public.einvoice_for_order('EL-0002') ->> 'invoice_no', '31859', 'Vé 2 của đoàn in số RIÊNG');
select is(public.einvoice_for_order('EL-0001') ->> 'series', 'C26GPA', 'Có ký hiệu để in');
select is(public.einvoice_for_order('EL-0003'), null::jsonb, 'Vé không hóa đơn thì không có số');
reset role;

-- Quầy 2 không ghi đè hóa đơn của quầy 1
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000f02","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.einvoice_record(current_setting('el.id')::bigint, '{"kind":"ok","invoice_no":"999"}'::jsonb)$$, '42501', null, 'Quầy khác KHÔNG ghi hóa đơn của quầy 1');
reset role;
select is((select invoice_no from public.einvoices where id = current_setting('el.id')::bigint), '31858', 'Số hóa đơn giữ nguyên');

-- Khóa: không hủy đơn đã xuất hóa đơn, nhưng bù giờ thu thêm vẫn được
select throws_ok($$update public.orders set status = 'Hủy' where code = 'EL-0002'$$, 'P0001', null, 'Đơn đã xuất hóa đơn không hủy được');
select lives_ok($$update public.orders set note = 'khách thêm' where code = 'EL-0001'$$, 'Sửa ghi chú vẫn được');

select * from finish();
rollback;
