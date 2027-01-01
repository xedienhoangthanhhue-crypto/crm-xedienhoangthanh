-- 0126: ô BÙ GIỜ — quầy thu + tính vào chốt ca, hóa đơn riêng, khoản chưa có hóa đơn thấy ngay.
begin;
-- Bài này kiểm với cấu hình năm 2026 (8%, C26…); đổi thuế năm 2027 đã có bài 81
update public.app_settings set value = '2999-01-01' where key = 'einvoice_vat_next_from';
select no_plan();
insert into public.staff (code, full_name, phone, dept, role, activation_code) values
  ('BG-BV', 'BG Quầy', '0994000001', 'Bán vé', 'ban_ve', '1'),
  ('BG-LX', 'BG Lái xe', '0994000002', 'Lái xe', 'lai_xe', '1'),
  ('BG-KT', 'BG Kế toán', '0994000003', 'Kế toán', 'ke_toan', '1');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000f01', 'bv@bg.local', '{"phone":"0994000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000f02', 'lx@bg.local', '{"phone":"0994000002","code":"1"}'),
  ('00000000-0000-0000-0000-000000000f03', 'kt@bg.local', '{"phone":"0994000003","code":"1"}');

select is(private.ot_label(12), 'Phí phụ trội thời gian sử dụng xe điện (10 phút)', 'Tên dòng hóa đơn theo mức');
select is(private.ot_label(75), 'Tham quan Đại Nội 30 phút', 'Từ 30 phút: vé 30 phút');

-- ===== quầy thu =====
select set_config('request.jwt.claims', '', true);
insert into public.app_settings (key, value) values
  ('einvoice_vat_percent', '8'), ('einvoice_template_code', '5/001'), ('einvoice_series', 'C26GPA'),
  ('einvoice_seller_name', 'Công ty Hoàng Thành'), ('einvoice_seller_address', 'Huế'),
  ('einvoice_locked', '0'), ('einvoice_retail_auto', '1')
on conflict (key) do update set value = excluded.value;
insert into public.routes (code, name, route_group, duration_min, price) values ('BG1', 'Gói BG', 'Nhóm 1', 60, 400000);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, overtime_min, overtime_amount, status, paid, payment_method, counter, driver_codes, ended_at, invoice_company, invoice_tax_code, invoice_address) values
  ('BG-0001', 'BG1', 7, 1, 460000, 12, 60000, 'Hoàn tất', true, 'Tiền mặt', 'Sau Điện Thái Hòa', 'BG-LX', now(), null, null, null),
  ('BG-0002', 'BG1', 7, 1, 490000, 15, 90000, 'Hoàn tất', true, 'Tiền mặt', 'Sau Điện Thái Hòa', 'BG-LX', now(), 'Công ty ABC', '0100109106', 'Hà Nội'),
  ('BG-0003', 'BG1', 7, 1, 430000, 7, 30000, 'Hoàn tất', true, 'Tiền mặt', 'Sau Điện Thái Hòa', 'BG-LX', now(), null, null, null),
  ('BG-0004', 'BG1', 7, 1, 430000, 7, 30000, 'Hoàn tất', true, 'Tiền mặt', 'Sau Điện Thái Hòa', 'BG-LX', now() - interval '26 hours', null, null, null);
update public.orders set created_at = now() where code like 'BG-000%';
-- vé BG-0001 đã có hóa đơn lúc bán (400.000đ)
insert into public.einvoices (group_key, order_codes, transaction_uuid, buyer_company, buyer_address, vat_percent, status, invoice_no, total_with_tax, created_by)
values ('BG-0001', array['BG-0001'], 'uuid-bg-0001-ve', 'Khách lẻ', '', 8, 'da_phat_hanh', '40001', 400000, 'BG-BV');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000f02","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.ot_receive('BG-0001', 'Tiền mặt', 'Cửa Hiển Nhơn')$$, '42501', null, 'Lái xe không thu bù giờ thay quầy');
select throws_ok($$select public.einvoice_prepare_overtime('BG-0001')$$, '42501', null, 'Lái xe không xuất hóa đơn bù giờ');
select throws_ok($$select public.ot_collected_today()$$, '42501', null, 'Lái xe không xem danh sách bù giờ đã thu');
reset role;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000f01","role":"authenticated"}', true);
set local role authenticated;
select is((select (x ->> 'billed_min')::int from jsonb_array_elements(public.ot_pending()) x where x ->> 'code' = 'BG-0001'), 10, 'Danh sách cần thu ghi số phút tính tiền');
select throws_ok($$select public.einvoice_prepare_overtime('BG-0001')$$, 'P0001', null, 'Chưa thu tiền thì chưa xuất hóa đơn');
select throws_ok($$select public.ot_receive('BG-0001', 'Tiền mặt', 'Quầy lạ')$$, 'P0001', 'Chọn quầy thu tiền', 'Quầy lạ bị từ chối');
select lives_ok($$select public.ot_receive('BG-0001', 'Tiền mặt', 'Cửa Hiển Nhơn')$$, 'Quầy Hiển Nhơn thu tiền mặt');
select throws_ok($$select public.ot_receive('BG-0001', 'Tiền mặt', 'Cửa Hiển Nhơn')$$, 'P0001', null, 'Không thu hai lần');
select lives_ok($$select public.ot_receive('BG-0002', 'Chuyển khoản QR', 'Cửa Hiển Nhơn')$$, 'Thu chuyển khoản');
select is((select (e ->> 'cash')::int from jsonb_array_elements(public.shift_preview() -> 'counters') e where e ->> 'counter' = 'Cửa Hiển Nhơn'), 60000, 'Chốt ca Hiển Nhơn có 60.000đ tiền mặt bù giờ');
select is((select (e ->> 'overtime_transfer')::int from jsonb_array_elements(public.shift_preview() -> 'counters') e where e ->> 'counter' = 'Cửa Hiển Nhơn'), 90000, 'và 90.000đ chuyển khoản');
select is((select (e ->> 'cash')::int from jsonb_array_elements(public.shift_preview() -> 'counters') e where e ->> 'counter' = 'Sau Điện Thái Hòa'), 1600000, 'Quầy bán vé chỉ tính tiền vé, không tính bù giờ quầy khác thu');

-- ===== hóa đơn bù giờ riêng =====
create temp table _i as select public.einvoice_prepare_overtime('BG-0001') as j;
select is((select j -> 'lines' -> 0 ->> 'ticket' from _i), '0', 'Hóa đơn bù giờ không có tiền vé');
select is((select j -> 'lines' -> 0 ->> 'overtime' from _i), '60000', 'Hóa đơn bù giờ 60.000đ');
select is((select j -> 'lines' -> 0 ->> 'overtime_name' from _i), 'Phí phụ trội thời gian sử dụng xe điện (10 phút)', 'Tên dòng giống máy POS');
select is((select j -> 'buyer' ->> 'company' from _i), 'Khách lẻ', 'Vé khách lẻ: người mua khách lẻ');
select throws_ok($$select public.einvoice_prepare_overtime('BG-0001')$$, 'P0001', null, 'Đang gửi thì không tạo thêm hóa đơn');
select throws_ok(format($$select public.einvoice_set_payload(%s, '{"summarizeInfo":{"totalAmountWithTax":460000}}'::jsonb, 425926, 34074, 460000)$$, (select j ->> 'id' from _i)),
  'P0001', null, 'Tổng tiền gồm cả vé bị từ chối');
select lives_ok(format($$select public.einvoice_set_payload(%s, '{"summarizeInfo":{"totalAmountWithTax":60000},"generalInvoiceInfo":{"templateCode":"5/001","invoiceSeries":"C26GPA"}}'::jsonb, 55556, 4444, 60000)$$, (select j ->> 'id' from _i)), 'Tổng tiền đúng bằng bù giờ');
select lives_ok(format($$select public.einvoice_record(%s, '{"kind":"ok","invoice_no":"40002","reservation_code":"BG"}'::jsonb)$$, (select j ->> 'id' from _i)), 'Ghi số hóa đơn bù giờ');
select is(public.einvoice_for_order('BG-0001') ->> 'invoice_no', '40001', 'Vé vẫn in số hóa đơn vé');
select is(public.einvoice_for_order('BG-0001', 'bu_gio') ->> 'invoice_no', '40002', 'Vé bù giờ in số hóa đơn bù giờ');
select is(public.einvoice_prepare_overtime('BG-0002') -> 'buyer' ->> 'tax_code', '0100109106', 'Vé công ty: hóa đơn bù giờ ghi công ty đó');
select is(public.overtime_cancel_request('BG-0003', 'Khách kẹt đường') ->> 'applied', 'false', 'Quầy không tự miễn được bù giờ, chỉ gửi yêu cầu (0130)');
select is((select (x ->> 'amount') || '/' || (x ->> 'pending_approval') from jsonb_array_elements(public.ot_pending()) x where x ->> 'code' = 'BG-0003'), '30000/true', 'Đang chờ duyệt: vẫn nằm trong danh sách cần thu, đủ tiền');
select lives_ok($$select public.overtime_cancel_withdraw('BG-0003')$$, 'Quầy rút yêu cầu');
select is((select x ->> 'invoice_no' from jsonb_array_elements(public.ot_collected_today()) x where x ->> 'code' = 'BG-0001'), '40002', 'Đã thu hôm nay: có số hóa đơn bù giờ');
select is((select x ->> 'invoice_no' from jsonb_array_elements(public.ot_collected_today()) x where x ->> 'code' = 'BG-0002'), '', 'Đã thu nhưng chưa có số hóa đơn: báo trống');
select is((select jsonb_array_length(public.ot_collected_today())), 2, 'Chỉ liệt kê khoản đã thu');
reset role;

-- đã xuất hóa đơn bù giờ thì không đổi tiền bù giờ
select set_config('request.jwt.claims', '', true);
select throws_ok($$update public.orders set overtime_amount = 0, amount = 400000 where code = 'BG-0001'$$, 'P0001', null, 'Đã có hóa đơn: không sửa tiền bù giờ');

-- kế toán lập hóa đơn vé sau chuyến: không cộng bù giờ đã có hóa đơn riêng
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000f03","role":"authenticated"}', true);
set local role authenticated;
select is((public.einvoice_prepare('BG-0002', 'Công ty ABC', '0100109106', 'Hà Nội') -> 'lines' -> 0 ->> 'overtime')::int, 0, 'Hóa đơn vé không gồm bù giờ đã xuất riêng');
reset role;

-- hóa đơn vé đã gồm bù giờ thì không xuất riêng nữa
insert into public.einvoices (group_key, order_codes, transaction_uuid, buyer_company, buyer_address, vat_percent, status, total_with_tax, created_by)
values ('BG-0003', array['BG-0003'], 'uuid-bg-0003-ve', 'Khách lẻ', '', 8, 'da_phat_hanh', 430000, 'BG-KT');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000f01","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.ot_receive('BG-0003', 'Tiền mặt', 'Cửa Hiển Nhơn')$$, 'Thu bù giờ BG-0003');
select is(public.einvoice_prepare_overtime('BG-0003') ->> 'included', 'true', 'Hóa đơn vé đã gồm bù giờ: bỏ qua');
select lives_ok($$select public.ot_receive('BG-0004', 'Tiền mặt')$$, 'Bản cũ gọi 2 tham số vẫn chạy');
select throws_ok($$select public.einvoice_prepare_overtime('BG-0004')$$, 'P0001', null, 'Chuyến quá 12 giờ: kế toán xử lý');
select is((select (x ->> 'today_trip') || '/' || (x ->> 'can_invoice') from jsonb_array_elements(public.ot_collected_today()) x where x ->> 'code' = 'BG-0004'), 'false/false', 'Chuyến ngày cũ hôm nay mới ghi nhận: tách riêng, quầy không xuất hóa đơn');
select is((select (x ->> 'today_trip') || '/' || (x ->> 'can_invoice') from jsonb_array_elements(public.ot_collected_today()) x where x ->> 'code' = 'BG-0001'), 'true/true', 'Chuyến hôm nay: hiện ở mục Đã thu');
reset role;

-- 0129: email khách nhập lúc thu đi kèm hóa đơn bù giờ
select set_config('request.jwt.claims', '', true);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, overtime_min, overtime_amount, status, paid, payment_method, counter, driver_codes, ended_at, ot_received_at, ot_method, invoice_company, invoice_tax_code, invoice_address) values
  ('BG-0005', 'BG1', 7, 1, 430000, 7, 30000, 'Hoàn tất', true, 'Tiền mặt', 'Sau Điện Thái Hòa', 'BG-LX', now(), now(), 'Tiền mặt', null, null, null),
  ('BG-0006', 'BG1', 7, 1, 430000, 7, 30000, 'Hoàn tất', true, 'Tiền mặt', 'Sau Điện Thái Hòa', 'BG-LX', now(), now(), 'Tiền mặt', 'Công ty ABC', '0100109106', 'Hà Nội'),
  ('BG-0007', 'BG1', 7, 1, 430000, 7, 30000, 'Hoàn tất', true, 'Tiền mặt', 'Sau Điện Thái Hòa', 'BG-LX', now(), now(), 'Tiền mặt', null, null, null);
update public.orders set created_at = now() where code in ('BG-0005', 'BG-0006', 'BG-0007');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000f02","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.einvoice_prepare_overtime('BG-0005', 'khach@vidu.vn')$$, '42501', null, 'Lái xe không xuất hóa đơn bù giờ kèm email');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000f01","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.einvoice_prepare_overtime('BG-0005', 'khach-vidu')$$, 'P0001', 'Email nhận hóa đơn sai định dạng', 'Email sai định dạng bị từ chối');
create temp table _m as select public.einvoice_prepare_overtime('BG-0005', ' khach@vidu.vn ') as j;
select is((select (j -> 'buyer' ->> 'company') || '/' || (j -> 'buyer' ->> 'email') from _m), 'Khách lẻ/khach@vidu.vn', 'Khách lẻ có email: email đi kèm hóa đơn');
select is(public.einvoice_prepare_overtime('BG-0006', 'ketoan@vidu.vn') -> 'buyer' ->> 'email', 'ketoan@vidu.vn', 'Khách công ty: email đi kèm hóa đơn');
select ok((public.einvoice_prepare_overtime('BG-0007') -> 'buyer' ->> 'email') is null, 'Không nhập email: để trống, bản cũ gọi 1 tham số vẫn chạy');
select lives_ok(format($$select public.einvoice_record(%s, '{"kind":"rejected","error_code":"X","error_text":"thử"}'::jsonb)$$, (select j ->> 'id' from _m)), 'Viettel từ chối lần đầu');
select is(public.einvoice_prepare_overtime('BG-0005') -> 'buyer' ->> 'email', 'khach@vidu.vn', 'Gửi lại không cần nhập email lần nữa');
reset role;

-- công tắc tắt / khóa tổng: không gửi Viettel
delete from public.einvoices where group_key = 'BG-0003';
update public.app_settings set value = '0' where key = 'einvoice_retail_auto';
set local role authenticated;
select is(public.einvoice_prepare_overtime('BG-0003') ->> 'skip', 'true', 'Công tắc khách lẻ tắt: bỏ qua êm');
reset role;
update public.app_settings set value = '1' where key = 'einvoice_locked';
set local role authenticated;
select is(public.einvoice_prepare_overtime('BG-0003') ->> 'locked', 'true', 'Khóa tổng: không tạo hóa đơn bù giờ');
reset role;
select is((select count(*)::int from public.einvoices where group_key = 'BG-0003:BG'), 0, 'Không có dòng hóa đơn nào sinh ra khi khóa');

-- báo cáo ngày cũ: giữ số tiền máy chủ đã tính lúc đó, không tính lại theo bảng mới
select set_config('request.jwt.claims', '', true);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, overtime_min, overtime_amount, status, paid, started_at, ended_at) values
  ('BG-0009', 'BG1', 7, 1, 500000, 20, 100000, 'Hoàn tất', true, now() - interval '80 minutes', now());
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000f01","role":"authenticated"}', true);
set local role authenticated;
select is((select (x ->> 'max')::int from jsonb_array_elements(public.overtime_report() -> 'rows') x where x ->> 'code' = 'BG-0009'), 100000, 'Đơn giá cũ không bị báo nhầm là miễn giảm');
reset role;

select * from finish();
rollback;
