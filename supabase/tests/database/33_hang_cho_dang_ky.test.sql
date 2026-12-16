-- Hàng chờ đăng ký: quầy đăng ký/gọi/bán; lái xe và CTV bị từ chối; SĐT chỉ lộ khi gọi; bán xong đóng dòng.
begin;
-- 0102: quầy phải vào ca mới bán vé; test này không kiểm điều đó (xem test 65)
insert into public.app_settings (key, value) values ('counter_need_checkin', '0') on conflict (key) do update set value = '0';
select no_plan();

insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('HC-BV', 'HC Quầy', '0994000001', 'Bán vé', 'ban_ve', '1', false),
  ('HC-LX', 'HC Lái xe', '0994000002', 'Lái xe', 'lai_xe', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000a01', 'bv@hc.local', '{"phone":"0994000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000a02', 'lx@hc.local', '{"phone":"0994000002","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('HC1', 'Gói HC', 'Nhóm 1', 60, 300000);

-- Lái xe bị từ chối
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000a02","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.waitlist_add('0905123456', 3, 'A')$$, '42501', null, 'Lái xe KHÔNG đăng ký hàng chờ');
select throws_ok($$select public.waitlist_list()$$, '42501', null, 'Lái xe KHÔNG xem hàng chờ');
reset role;

-- Quầy
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000a01","role":"authenticated"}', true);
set local role authenticated;
select is((public.waitlist_add('0905 123 456', 7, 'Khách A') ->> 'seq')::int, 1, 'Đăng ký đầu tiên là số 1');
select is((public.waitlist_add('+84906111222', 2) ->> 'seq')::int, 2, 'Đăng ký tiếp là số 2, 84… chuẩn hoá về 0…');
select throws_ok($$select public.waitlist_add('0905123456', 1)$$, 'P0001', null, 'Một SĐT không đứng hai chỗ');
select throws_ok($$select public.waitlist_add('123', 1)$$, 'P0001', null, 'SĐT sai bị từ chối');
select throws_ok($$select public.waitlist_add('0907000111', 0)$$, 'P0001', null, 'Số khách 0 bị từ chối');

select is((public.waitlist_list() -> 'rows' -> 0 ->> 'phone'), '090****3456', 'Danh sách chỉ có SĐT che');
select is((public.waitlist_list() -> 'rows' -> 0 ->> 'vehicles')::int, 1, '7 khách cần 1 xe');
select is(jsonb_array_length(public.waitlist_list() -> 'rows'), 2, 'Có 2 dòng chờ');

reset role;
select set_config('hc.id1', (select id::text from public.waitlist where seq = 1), false), set_config('hc.id2', (select id::text from public.waitlist where seq = 2), false);
set local role authenticated;
-- Gọi: lộ SĐT đủ, giữ chỗ, ghi nhật ký
select is(public.waitlist_call(current_setting('hc.id1')::uuid), '0905123456', 'Gọi trả SĐT đủ');
reset role;
select is((select status from public.waitlist where seq = 1), 'da_goi', 'Gọi xong: trạng thái đã gọi');
select ok((select hold_until > now() from public.waitlist where seq = 1), 'Giữ chỗ 10 phút');
select is((select count(*)::int from public.change_log where tbl = 'waitlist' and op = 'PHONE_VIEW'), 1, 'Gọi ghi nhật ký PHONE_VIEW');

-- Bán vé từ hàng chờ: lấy SĐT từ dòng chờ, đóng dòng
set local role authenticated;
select lives_ok($$select public.sell_order(gen_random_uuid(), 'Cửa Hiển Nhơn', 8, 'HC1', 'Tiền mặt', 'Khách tự đến', null, null, null, null, null,
  current_setting('hc.id1')::uuid)$$, 'Bán vé từ hàng chờ được');
reset role;
select is((select status from public.waitlist where seq = 1), 'da_mua', 'Bán xong: dòng chờ đóng');
select ok((select order_code is not null from public.waitlist where seq = 1), 'Dòng chờ ghi mã đơn');
select is((select customer_phone from public.orders where code = (select order_code from public.waitlist where seq = 1)), '0905123456', 'Đơn lấy SĐT từ hàng chờ');
set local role authenticated;
select throws_ok($$select public.sell_order(gen_random_uuid(), 'Cửa Hiển Nhơn', 8, 'HC1', 'Tiền mặt', 'Khách tự đến', null, null, null, null, null,
  current_setting('hc.id1')::uuid)$$, 'P0001', null, 'Bán lần hai cùng dòng chờ bị từ chối');

-- Bỏ qua cần lý do
select throws_ok($$select public.waitlist_close(current_setting('hc.id2')::uuid, 'bo_qua', '')$$, 'P0001', null, 'Bỏ qua không lý do bị từ chối');
select lives_ok($$select public.waitlist_close(current_setting('hc.id2')::uuid, 'bo_qua', 'Khách không đến')$$, 'Bỏ qua có lý do được');
select is(jsonb_array_length(public.waitlist_list() -> 'rows'), 0, 'Hàng chờ trống sau khi bán và bỏ qua');
reset role;

-- Khách nước ngoài: không cần SĐT Việt Nam
set local role authenticated;
select is((public.waitlist_add(null, 2, 'John', null, true) ->> 'seq')::int, 3, 'Khách nước ngoài đăng ký không cần SĐT');
select lives_ok($$select public.waitlist_add('447911123456', 1, null, null, true)$$, 'Khách nước ngoài có số quốc tế được');
select throws_ok($$select public.waitlist_add('abcdef', 2, 'X', null, true)$$, 'P0001', null, 'Khách nước ngoài: SĐT có chữ bị từ chối');
select throws_ok($$select public.waitlist_add('4479abc456', 2, 'X', null, true)$$, 'P0001', null, 'Khách nước ngoài: số lẫn chữ bị từ chối');
select lives_ok($$select public.waitlist_add('123456', 1, null, null, true)$$, 'Số quốc tế 6 số được');
select throws_ok($$select public.waitlist_add(null, 2, 'X')$$, 'P0001', null, 'Khách thường vẫn bắt buộc SĐT');
select ok((public.waitlist_list() -> 'rows') @> '[{"seq": 3, "is_foreign": true, "phone": ""}]', 'Danh sách ghi đúng cờ nước ngoài');
reset role;
select ok((public.tv_board() -> 'waitlist') @> '[{"seq": 3, "foreign": true}]', 'Tivi nhận cờ khách nước ngoài');

select ok((public.tv_board() -> 'waitlist') @> '[{"mask": "12***56"}]', 'Số quốc tế ngắn vẫn có SĐT che, không rỗng');

-- Không ghi/đọc thẳng bảng
set local role authenticated;
select throws_ok($$select * from public.waitlist$$, '42501', null, 'Không đọc thẳng bảng waitlist');
reset role;
select * from finish();
rollback;
