-- 0107: quầy không hoàn tất chuyến; 0125: quầy KHÔNG miễn bù giờ, chỉ điều hành, giám đốc miễn SAU chuyến; 0130: quầy chỉ được XIN.
begin;
select no_plan();
insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('QK-BV', 'QK Quầy', '0957000001', 'Bán vé', 'ban_ve', '1', false),
  ('QK-DH', 'QK Điều hành', '0957000002', 'Điều hành', 'dieu_hanh', '1', false),
  ('QK-LX', 'QK Lái xe', '0957000003', 'Lái xe', 'lai_xe', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000002b1', 'bv@qk.local', '{"phone":"0957000001","code":"1"}'),
  ('00000000-0000-0000-0000-0000000002b2', 'dh@qk.local', '{"phone":"0957000002","code":"1"}'),
  ('00000000-0000-0000-0000-0000000002b3', 'lx@qk.local', '{"phone":"0957000003","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('QK1', 'Gói thử 30 phút', 'Nhóm 1', 30, 250000);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, paid, started_at, ended_at, overtime_min, overtime_amount) values
  ('HD-990301-0001', 'QK1', 3, 1, 330000, 'Hoàn tất', 'Miễn nhỏ',  true, now() - interval '2 hours', now() - interval '1 hour', 10, 80000),
  ('HD-990301-0002', 'QK1', 3, 1, 330000, 'Hoàn tất', 'Miễn lớn',  true, now() - interval '2 hours', now() - interval '1 hour', 10, 80000),
  ('HD-990301-0003', 'QK1', 3, 1, 330000, 'Hoàn tất', 'Đã thu',    true, now() - interval '2 hours', now() - interval '1 hour', 10, 80000),
  ('HD-990301-0004', 'QK1', 3, 1, 250000, 'Đang chạy', 'Đang chạy', true, now() - interval '20 minutes', null, 0, 0);
update public.orders set ot_collected_at = now(), ot_method = 'Tiền mặt' where code = 'HD-990301-0003';

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000002b1","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.complete_trip('HD-990301-0004')$$, '42501', null, 'Quầy KHÔNG hoàn tất được chuyến đang chạy');
select is((public.overtime_waive_request('HD-990301-0001', 1000, 'Khách kẹt đường') ->> 'applied'), 'false', 'Quầy KHÔNG tự miễn được bù giờ, dù chỉ 1.000đ: chỉ là yêu cầu chờ duyệt (0130)');
reset role;
select is((select overtime_amount from public.orders where code = 'HD-990301-0001'), 80000, 'Quầy xin thì tiền chưa đổi');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000002b1","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.overtime_cancel_withdraw('HD-990301-0001')$$, 'Quầy rút yêu cầu');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000002b2","role":"authenticated"}', true);
set local role authenticated;
select is((select count(*)::int from jsonb_array_elements(public.ot_waive_candidates())), 2, 'Điều hành thấy 2 đơn còn miễn được (đơn đã thu thì không)');
select throws_ok($$select public.overtime_waive_request('HD-990301-0001', 30000, 'x')$$, 'P0001', null, 'Miễn phải có lý do');
select throws_ok($$select public.overtime_waive_request('HD-990301-0001', 30000, 'xác nhận')$$, 'P0001', null, 'Lý do "xác nhận" không hợp lệ (0109)');
select throws_ok($$select public.overtime_waive_request('HD-990301-0001', 30000, 'ok ok')$$, 'P0001', null, 'Lý do quá ngắn không hợp lệ (0109)');
select throws_ok($$select public.overtime_waive_request('HD-990301-0001', 90000, 'Khách kẹt đường')$$, 'P0001', null, 'Không miễn quá số bù giờ');
select throws_ok($$select public.overtime_waive_request('HD-990301-0003', 30000, 'Khách kẹt đường')$$, 'P0001', null, 'Lái xe đã thu thì không miễn được');
select lives_ok($$select public.overtime_waive_request('HD-990301-0001', 30000, 'Khách kẹt đường')$$, 'Điều hành miễn 30.000đ: áp luôn');
select lives_ok($$select public.overtime_waive_request('HD-990301-0002', 80000, 'Xe chờ khách chụp ảnh')$$, 'Điều hành miễn hết 80.000đ: áp luôn');
select throws_ok($$select public.overtime_waive_request('HD-990301-0001', 10000, 'Thêm lần nữa')$$, 'P0001', null, 'Đơn đã miễn rồi: không miễn thêm');

reset role;
select is((select overtime_amount from public.orders where code = 'HD-990301-0001'), 50000, 'Đơn nhỏ còn thu 50.000đ');
select is((select amount from public.orders where code = 'HD-990301-0001'), 300000, 'Tổng tiền đơn nhỏ giảm tương ứng');
select is((select ot_waive_status from public.orders where code = 'HD-990301-0002'), 'da_duyet', 'Đơn lớn đã miễn');
select is((select overtime_amount from public.orders where code = 'HD-990301-0002'), 0, 'Đơn lớn không còn thu bù giờ');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000002b3","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.overtime_waive_request('HD-990301-0002', 1000, 'Lái xe tự miễn')$$, '42501', null, 'Lái xe không xin miễn được');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000002b2","role":"authenticated"}', true);
select lives_ok($$select public.complete_trip('HD-990301-0004')$$, 'Điều hành vẫn hoàn tất được thay lái xe');
select * from finish();
rollback;
