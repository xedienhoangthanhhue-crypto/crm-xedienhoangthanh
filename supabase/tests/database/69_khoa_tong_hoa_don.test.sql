-- 0111: công tắc tổng khóa hóa đơn: mặc định KHÓA; khóa thì cả quầy lẫn kế toán đều không tạo / gửi lại được.
begin;
-- Bài này kiểm với cấu hình năm 2026 (8%, C26…); đổi thuế năm 2027 đã có bài 81
update public.app_settings set value = '2999-01-01' where key = 'einvoice_vat_next_from';
select no_plan();
insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('KH-BV', 'KH Quầy', '0994000001', 'Bán vé', 'ban_ve', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000d01', 'bv@kh.local', '{"phone":"0994000001","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('KH1', 'Gói KH', 'Nhóm 1', 60, 300000);
insert into public.app_settings (key, value) values
  ('einvoice_vat_percent', '8'), ('einvoice_template_code', '5/001'), ('einvoice_series', 'C26GPA'),
  ('einvoice_seller_name', 'Công ty Hoàng Thành'), ('einvoice_seller_address', 'Huế')
on conflict (key) do update set value = excluded.value;
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, paid, payment_method, counter, invoice_company, invoice_tax_code, invoice_address) values
  ('KH-0001', 'KH1', 2, 1, 300000, 'Chờ điều xe', true, 'Tiền mặt', 'Cửa Hiển Nhơn', null, null, null),
  ('KH-0002', 'KH1', 2, 1, 300000, 'Chờ điều xe', true, 'Tiền mặt', 'Cửa Hiển Nhơn', 'Công ty Thử', '0100109106', '1 Lê Lợi, Huế');

select is((select value from public.app_settings where key = 'einvoice_locked'), '1', 'Mặc định KHÓA');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000d01","role":"authenticated"}', true);
set local role authenticated;
select is(public.einvoice_prepare_sale('KH-0001') ->> 'locked', 'true', 'Khóa: khách lẻ bỏ qua êm');
select is(public.einvoice_prepare_sale('KH-0002') ->> 'locked', 'true', 'Khóa: khách công ty cũng KHÔNG tạo hóa đơn');
reset role;
select is((select count(*)::int from public.einvoices), 0, 'Không có dòng hóa đơn nào được tạo');
-- kế toán / giám đốc (gọi thẳng lõi) cũng bị chặn
select throws_ok($$select private.einvoice_prepare_core('KH-0002', 'Công ty Thử', '0100109106', '1 Lê Lợi, Huế', null, false, false)$$, 'P0001', null, 'Khóa: đường của kế toán cũng bị chặn');
update public.app_settings set value = '0' where key = 'einvoice_locked';
set local role authenticated;
select isnt(public.einvoice_prepare_sale('KH-0002') ->> 'skip', 'true', 'Mở khóa (chỉ để test): công ty tạo được');
reset role;
select * from finish();
rollback;
