-- Hóa đơn vé khách lẻ: công tắc tắt thì bỏ qua; bật thì xuất "Khách lẻ" không MST; số in lên vé có mẫu số.
begin;
-- Bài này kiểm với cấu hình năm 2026 (8%, C26…); đổi thuế năm 2027 đã có bài 81
update public.app_settings set value = '2999-01-01' where key = 'einvoice_vat_next_from';
select no_plan();
update public.app_settings set value = '0' where key = 'einvoice_locked';

insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('KL-BV1', 'KL Quầy 1', '0993000001', 'Bán vé', 'ban_ve', '1', false),
  ('KL-LX',  'KL Lái xe', '0993000003', 'Lái xe', 'lai_xe', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000e01', 'bv1@kl.local', '{"phone":"0993000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000e03', 'lx@kl.local',  '{"phone":"0993000003","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('KL1', 'Gói KL', 'Nhóm 1', 60, 300000);
insert into public.app_settings (key, value) values
  ('einvoice_vat_percent', '8'), ('einvoice_template_code', '5/001'), ('einvoice_series', 'C26GPA'),
  ('einvoice_seller_name', 'Công ty Hoàng Thành'), ('einvoice_seller_address', 'Huế')
on conflict (key) do update set value = excluded.value;
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, paid, payment_method, counter) values
  ('KL-0001', 'KL1', 2, 1, 300000, 'Chờ điều xe', true, 'Tiền mặt', 'Cửa Hiển Nhơn'),
  ('KL-0002', 'KL1', 2, 1, 300000, 'Chờ điều xe', false, 'Tiền mặt', 'Cửa Hiển Nhơn');

select is((select value from public.app_settings where key = 'einvoice_retail_auto'), '0', 'Công tắc khách lẻ mặc định TẮT');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000e03","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.einvoice_prepare_sale('KL-0001')$$, '42501', null, 'Lái xe KHÔNG xuất hóa đơn');
reset role;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000e01","role":"authenticated"}', true);
set local role authenticated;
select is(public.einvoice_prepare_sale('KL-0001') ->> 'skip', 'true', 'Công tắc tắt: bỏ qua êm');
reset role;
update public.app_settings set value = '1' where key = 'einvoice_retail_auto';
set local role authenticated;
select is(public.einvoice_prepare_sale('KL-0002') ->> 'skip', 'true', 'Đơn chưa thu: bỏ qua');
select is(public.einvoice_prepare_sale('KL-0001') -> 'buyer' ->> 'company', 'Khách lẻ', 'Bật công tắc: người mua là Khách lẻ');
reset role;
select is((select buyer_tax_code from public.einvoices where 'KL-0001' = any(order_codes)), null, 'Không có mã số thuế người mua');
select set_config('kl.id', (select id::text from public.einvoices where 'KL-0001' = any(order_codes)), false);
set local role authenticated;
select lives_ok($$select public.einvoice_set_payload(current_setting('kl.id')::bigint,
  '{"summarizeInfo":{"totalAmountWithTax":300000},"generalInvoiceInfo":{"templateCode":"5/001","invoiceSeries":"C26GPA"}}'::jsonb, 277778, 22222, 300000)$$, 'Lưu nội dung');
select lives_ok($$select public.einvoice_record(current_setting('kl.id')::bigint, '{"kind":"ok","invoice_no":"32126","reservation_code":"X1"}'::jsonb)$$, 'Ghi số');
select is(public.einvoice_for_order('KL-0001') ->> 'invoice_no', '32126', 'Vé in số 32126');
select is(public.einvoice_for_order('KL-0001') ->> 'template', '5/001', 'Có mẫu số để in');
reset role;

-- 0105: đoàn khách lẻ 2 vé → mỗi vé một hóa đơn riêng
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, paid, payment_method, counter, group_id) values
  ('KL-0010', 'KL1', 7, 1, 300000, 'Chờ điều xe', true, 'Tiền mặt', 'Cửa Hiển Nhơn', '00000000-0000-0000-0000-00000000bbbb'),
  ('KL-0011', 'KL1', 7, 1, 300000, 'Chờ điều xe', true, 'Tiền mặt', 'Cửa Hiển Nhơn', '00000000-0000-0000-0000-00000000bbbb');
set local role authenticated;
select is(jsonb_array_length(public.einvoice_prepare_sale('KL-0010') -> 'lines'), 1, 'Vé 1 của đoàn: hóa đơn chỉ 1 dòng');
select is(jsonb_array_length(public.einvoice_prepare_sale('KL-0011') -> 'lines'), 1, 'Vé 2 của đoàn: hóa đơn riêng, 1 dòng');
reset role;
select is((select count(*)::int from public.einvoices where order_codes && array['KL-0010','KL-0011']), 2, 'Hai vé = hai hóa đơn');

select * from finish();
rollback;
