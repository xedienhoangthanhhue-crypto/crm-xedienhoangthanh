-- 0138: thuế 8% đến hết 31/12/2026, 10% từ 01/01/2027, theo ngày bán vé.
begin;
select no_plan();
update public.app_settings set value = '0' where key = 'einvoice_locked';
insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('TH-BV', 'TH Quầy', '0995000001', 'Bán vé', 'ban_ve', '1', false),
  ('TH-KT', 'TH Kế toán', '0995000002', 'Kế toán', 'ke_toan', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000f01', 'bv@th.local', '{"phone":"0995000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000f02', 'kt@th.local', '{"phone":"0995000002","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('TH1', 'Gói TH', 'Nhóm 1', 60, 400000);
insert into public.app_settings (key, value) values
  ('einvoice_vat_percent', '8'), ('einvoice_template_code', '5/001'), ('einvoice_series', 'C26GPA'),
  ('einvoice_seller_name', 'Công ty Hoàng Thành'), ('einvoice_seller_address', 'Huế')
on conflict (key) do update set value = excluded.value;

select is((select value from public.app_settings where key = 'einvoice_vat_next_from'), '2027-01-01', 'Ngày đổi thuế 01/01/2027');
select is(private.einvoice_vat('2026-12-31'), 8::numeric, '31/12/2026 còn 8%');
select is(private.einvoice_vat('2027-01-01'), 10::numeric, '01/01/2027 là 10%');

select is(private.einvoice_series('2026-12-31'), 'C26GPA', '31/12/2026 còn ký hiệu C26GPA');
select is(private.einvoice_series('2027-01-01'), 'C27GPA', '01/01/2027 là C27GPA');

insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, paid, payment_method, counter) values
  ('TH-CU', 'TH1', 2, 1, 400000, 'Chờ điều xe', true, 'Tiền mặt', 'Cửa Hiển Nhơn'),
  ('TH-MOI', 'TH1', 2, 1, 400000, 'Chờ điều xe', true, 'Tiền mặt', 'Cửa Hiển Nhơn'),
  ('TH-GAN', 'TH1', 2, 1, 400000, 'Chờ điều xe', true, 'Tiền mặt', 'Cửa Hiển Nhơn');
alter table public.orders disable trigger user;
update public.orders set created_at = '2026-12-31 23:59:00+07' where code = 'TH-CU';
update public.orders set created_at = '2027-01-01 00:01:00+07' where code = 'TH-MOI';
alter table public.orders enable trigger user;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000f01","role":"authenticated"}', true);
select is((private.einvoice_prepare_core('TH-CU', null, null, null, null, true, true) ->> 'vat')::numeric, 8::numeric, 'Vé bán 23:59 ngày 31/12: 8%');
select is((private.einvoice_prepare_core('TH-MOI', null, null, null, null, true, true) ->> 'vat')::numeric, 10::numeric, 'Vé bán 00:01 ngày 01/01: 10%');
select is((select vat_percent from public.einvoices where group_key = 'TH-MOI'), 10::numeric, 'Vé in ghi 10%');

-- xuất lại sau khi bị từ chối: ghi lại đúng thuế suất
update public.einvoices set status = 'loi_du_lieu', vat_percent = 8 where group_key = 'TH-MOI';
select is((private.einvoice_prepare_core('TH-MOI', null, null, null, null, true, true) ->> 'vat')::numeric, 10::numeric, 'Xuất lại: vẫn 10%');
select is((select vat_percent from public.einvoices where group_key = 'TH-MOI'), 10::numeric, 'Xuất lại: sửa mức in trên vé');

-- màn cài đặt trước và sau ngày đổi
update public.app_settings set value = '2999-01-01' where key = 'einvoice_vat_next_from';
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000f02","role":"authenticated"}', true);
set local role authenticated;
select is(public.einvoice_list() -> 'settings' ->> 'einvoice_vat_percent', '8', 'Chưa tới ngày: màn hiện 8');
select is(public.einvoice_list() -> 'settings' ->> 'einvoice_vat_next', '10', 'Chưa tới ngày: báo mức sắp đổi');
select is(public.einvoice_list() -> 'settings' ->> 'einvoice_series', 'C26GPA', 'Chưa tới ngày: màn hiện C26GPA');
reset role;
select is(private.einvoice_prepare_core('TH-GAN', null, null, null, null, true, true) ->> 'series', 'C26GPA', 'Chưa tới ngày: gửi C26GPA');
update public.einvoices set status = 'loi_du_lieu' where group_key in ('TH-GAN', 'TH-CU');
reset role;
update public.app_settings set value = '2020-01-01' where key = 'einvoice_vat_next_from';
set local role authenticated;
select is(public.einvoice_list() -> 'settings' ->> 'einvoice_vat_percent', '10', 'Tới ngày: màn hiện 10');
select is(public.einvoice_list() -> 'settings' ->> 'einvoice_vat_next', null, 'Tới ngày: thôi báo sắp đổi');
select is(public.einvoice_list() -> 'settings' ->> 'einvoice_series', 'C27GPA', 'Tới ngày: màn hiện C27GPA');
reset role;
select is(private.einvoice_prepare_core('TH-GAN', null, null, null, null, true, true) ->> 'series', 'C27GPA', 'Tới ngày: gửi C27GPA');
update public.app_settings set value = '2027-01-01' where key = 'einvoice_vat_next_from';
select is((private.einvoice_prepare_core('TH-CU', null, null, null, null, true, true) ->> 'vat')::numeric, 8::numeric, 'Vé 2026 xuất lại vẫn thuế 8%');
update public.app_settings set value = '2020-01-01' where key = 'einvoice_vat_next_from';
set local role authenticated;
select lives_ok($$select public.einvoice_save_settings(9, '5/001', 'C27GPB', 'Công ty Hoàng Thành', 'Huế')$$, 'Kế toán lưu được');
reset role;
select is((select value from public.app_settings where key = 'einvoice_vat_next'), '9', 'Lưu sau ngày đổi: sửa mức mới');
select is((select value from public.app_settings where key = 'einvoice_vat_percent'), '8', 'Mức của năm 2026 giữ nguyên');
select is((select value from public.app_settings where key = 'einvoice_series_next'), 'C27GPB', 'Lưu sau ngày đổi: sửa ký hiệu mới');
select is((select value from public.app_settings where key = 'einvoice_series'), 'C26GPA', 'Ký hiệu 2026 giữ nguyên');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000f01","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select private.einvoice_vat('2027-01-01')$$, '42501', null, 'Không gọi thẳng hàm nội bộ');
reset role;
select * from finish();
rollback;
