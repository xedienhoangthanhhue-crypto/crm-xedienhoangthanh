-- M04 Khách CTV giữ chỗ: tạo, cô lập giữa CTV, tra 3 số cuối (SĐT che), bán gắn lead, hoa hồng.
begin;
-- 0102: quầy phải vào ca mới bán vé; test này không kiểm điều đó (xem test 65)
insert into public.app_settings (key, value) values ('counter_need_checkin', '0') on conflict (key) do update set value = '0';
select no_plan();
-- 0046 đã thu quyền ghi thẳng; cấp tạm trong bài này để vẫn kiểm được trigger bảo vệ (phòng thủ lớp hai)
grant insert, update, delete on public.orders, public.driver_status to authenticated;

insert into public.staff (code, full_name, phone, dept, role, activation_code, commission_per_car) values
  ('LD-CTVA', 'LD CTV A',  '0944000001', 'CTV',    'ctv',     '1', 20000),
  ('LD-CTVB', 'LD CTV B',  '0944000002', 'CTV',    'ctv',     '1', 20000),
  ('LD-BV',   'LD Quầy',   '0944000003', 'Bán vé', 'ban_ve',  '1', 0),
  ('LD-BV2',  'LD Quầy 2', '0944000004', 'Bán vé', 'ban_ve',  '1', 0),
  ('LD-LX',   'LD Lái xe', '0944000005', 'Lái xe', 'lai_xe',  '1', 0);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000d1', 'a@test.local',  '{"phone":"0944000001","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000d2', 'b@test.local',  '{"phone":"0944000002","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000d3', 'bv@test.local', '{"phone":"0944000003","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000d4', 'bv2@test.local','{"phone":"0944000004","code":"1"}'),
  ('00000000-0000-0000-0000-0000000000d5', 'lx@test.local', '{"phone":"0944000005","code":"1"}');

update public.vehicles set status = 'Bảo trì';
insert into public.vehicles (code, status, battery) values ('LD1', 'Sẵn sàng', 90), ('LD2', 'Sẵn sàng', 80);

-- ================= CTV A =================
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000d1","role":"authenticated"}', true);
set local role authenticated;
create temp table _l1 as select public.lead_create('0905 123 456', 'Anh Nam', 4, 'T02', 'đang đi bộ vào') as r;
select throws_ok($$select public.lead_create('0905123456', 'Trùng', 2, 'T02')$$, 'P0001', null, 'Cùng SĐT còn "mới" trong ngày không ghi trùng');
select throws_ok($$select public.lead_create('12345', 'X', 2, 'T02')$$, 'P0001', 'Số điện thoại khách chưa đúng (10 số, bắt đầu bằng 0)', 'SĐT sai bị từ chối');
select throws_ok($$select public.lead_create('0905000111', 'X', 0, 'T02')$$, 'P0001', 'Số khách phải từ 1 đến 99', 'Số khách 0 bị từ chối');
create temp table _mine as select * from public.my_leads_today();
reset role;
select is((select count(*)::int from _mine), 1, 'CTV A thấy 1 khách của mình');
select is((select phone from _mine), '0905123456', 'CTV A thấy SĐT đầy đủ (đã chuẩn hoá) của khách mình');

-- ================= CTV B không thấy lead của A =================
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000d2","role":"authenticated"}', true);
set local role authenticated;
select is((select count(*)::int from public.ctv_leads), 0, 'CTV B không đọc được lead của CTV A (RLS)');
select is((select count(*)::int from public.my_leads_today()), 0, 'my_leads_today của B rỗng');
select throws_ok($$select phone from public.ctv_leads$$, '42501', null, 'Không đọc trực tiếp cột SĐT (AGENTS 13)');
select throws_ok($$select public.lead_cancel((select id from public.ctv_leads limit 1))$$, 'P0001', null, 'B không huỷ được lead (không thấy / không phải của B)');
reset role;

-- ================= Quầy tra 3 số cuối =================
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000d3","role":"authenticated"}', true);
set local role authenticated;
create temp table _look as select * from public.lead_lookup('456');
select is((select count(*)::int from public.lead_lookup('999')), 0, 'Tra số không khớp → rỗng');
select throws_ok($$select * from public.lead_lookup('45')$$, 'P0001', 'Nhập đúng 3 số cuối điện thoại', 'Phải đủ 3 số');
reset role;
select is((select count(*)::int from _look), 1, 'Quầy tra 456 ra đúng 1 khách');
select is((select phone_masked from _look), '090****456', 'SĐT hiển thị đã che');
select is((select ctv_code from _look), 'LD-CTVA', 'Biết CTV nào giới thiệu');

-- Lead hôm qua không hiện
update public.ctv_leads set day = day - 1, status = 'moi' where phone = '0905123456';
set local role authenticated;
select is((select count(*)::int from public.lead_lookup('456')), 0, 'Lead hôm qua không hiện khi tra hôm nay');
reset role;
update public.ctv_leads set day = day + 1 where phone = '0905123456';

-- Giới hạn 60 lần/phút
insert into private.lookup_hits (staff_id) select (select id from public.staff where code = 'LD-BV2') from generate_series(1, 60);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000d4","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select * from public.lead_lookup('456')$$, 'P0001', 'Tra quá nhanh, chờ một chút rồi tra lại', 'Quá 60 lần/phút bị chặn');
reset role;

-- ================= Từ chối theo quyền =================
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000d5","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select * from public.lead_lookup('456')$$, '42501', null, 'Lái xe không tra được lead');
select throws_ok($$select public.lead_create('0905999888', 'X', 2, 'T02')$$, '42501', null, 'Lái xe không tạo được lead');
select is((select count(*)::int from public.ctv_leads), 0, 'Lái xe gọi thẳng bảng lead chỉ thấy 0 dòng (RLS)');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000d3","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.lead_create('0905999888', 'X', 2, 'T02')$$, '42501', null, 'Quầy không tạo được lead (chỉ CTV/kinh doanh)');
reset role;

-- ================= Bán gắn lead =================
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000d3","role":"authenticated"}', true);
set local role authenticated;
create temp table _s1 as select public.sell_order('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'Sau Điện Thái Hòa', 4, 'T02', 'Tiền mặt',
  'Khách tự đến', null, null, null, null, (select id from _l1 cross join lateral (select (r ->> 'id')::uuid as id) x)) as r;
reset role;
select is((select source from public.orders where code = (select r ->> 'code' from _s1)), 'CTV', 'Đơn từ lead có nguồn CTV (máy chủ ép)');
select is((select ctv_code from public.orders where code = (select r ->> 'code' from _s1)), 'LD-CTVA', 'Đơn gắn đúng CTV của lead');
select is((select customer_phone from public.orders where code = (select r ->> 'code' from _s1)), '0905123456', 'SĐT lấy từ lead, không từ client');
select is((select status from public.ctv_leads where phone = '0905123456'), 'da_mua', 'Lead chuyển da_mua');
select is((select order_code from public.ctv_leads where phone = '0905123456'), (select r ->> 'code' from _s1), 'Lead ghi mã đơn');

-- Quầy khác bán lại cùng lead → từ chối
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000d4","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.sell_order('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'Cửa Hiển Nhơn', 4, 'T02', 'Tiền mặt',
  'Khách tự đến', null, null, null, null, (select (r ->> 'id')::uuid from _l1))$$,
  'P0001', 'Khách này vừa được quầy khác bán hoặc đã hết hạn', 'Lead đã bán không bán lần 2');
reset role;
select is((select count(*)::int from public.orders where ctv_code = 'LD-CTVA'), 1, 'Chỉ 1 đơn gắn lead');

-- Hoa hồng khi Hoàn tất = số xe × mức CTV
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000d3","role":"authenticated"}', true);
update public.orders set status = 'Hoàn tất' where code = (select r ->> 'code' from _s1);
reset role;
select is((select ctv_commission from public.orders where code = (select r ->> 'code' from _s1)), 20000 * 1,
  'Hoa hồng CTV = số xe × mức CTV khi Hoàn tất');

-- CTV A thấy trạng thái đã mua
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000d1","role":"authenticated"}', true);
set local role authenticated;
select is((select status from public.my_leads_today() limit 1), 'da_mua', 'CTV A thấy khách đã mua vé');
select is((select order_code from public.my_leads_today() limit 1), (select r ->> 'code' from _s1), 'CTV A thấy mã đơn');
reset role;

select * from finish();
rollback;
