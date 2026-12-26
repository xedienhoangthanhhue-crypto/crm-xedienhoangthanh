-- 0130: quầy XIN hủy bù giờ, người có quyền miễn mới quyết; quầy không tự hủy được.
begin;
select no_plan();
insert into public.staff (code, full_name, phone, dept, role, activation_code) values
  ('XH-BV', 'XH Quầy', '0995000001', 'Bán vé', 'ban_ve', '1'),
  ('XH-LX', 'XH Lái xe', '0995000002', 'Lái xe', 'lai_xe', '1'),
  ('XH-DH', 'XH Điều hành', '0995000003', 'Điều hành', 'dieu_hanh', '1'),
  ('XH-KT', 'XH Kế toán', '0995000004', 'Kế toán', 'ke_toan', '1');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000a11', 'bv@xh.local', '{"phone":"0995000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000a12', 'lx@xh.local', '{"phone":"0995000002","code":"1"}'),
  ('00000000-0000-0000-0000-000000000a13', 'dh@xh.local', '{"phone":"0995000003","code":"1"}'),
  ('00000000-0000-0000-0000-000000000a14', 'kt@xh.local', '{"phone":"0995000004","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('XH1', 'Gói XH', 'Nhóm 1', 60, 400000);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, overtime_min, overtime_amount, status, paid, payment_method, counter, driver_codes, vehicle_codes, ended_at) values
  ('XH-0001', 'XH1', 7, 1, 430000, 6, 30000, 'Hoàn tất', true, 'Tiền mặt', 'Sau Điện Thái Hòa', 'XH-LX', '35', now()),
  ('XH-0002', 'XH1', 7, 1, 460000, 12, 60000, 'Hoàn tất', true, 'Tiền mặt', 'Sau Điện Thái Hòa', 'XH-LX', '42', now()),
  ('XH-0003', 'XH1', 7, 1, 460000, 12, 60000, 'Hoàn tất', true, 'Tiền mặt', 'Sau Điện Thái Hòa', 'XH-LX', '50', now()),
  ('XH-0004', 'XH1', 7, 1, 430000, 6, 30000, 'Hoàn tất', true, 'Tiền mặt', 'Sau Điện Thái Hòa', 'XH-LX', '51', now()),
  ('XH-0005', 'XH1', 7, 1, 400000, 2, 0, 'Hoàn tất', true, 'Tiền mặt', 'Sau Điện Thái Hòa', 'XH-LX', '52', now()),
  ('XH-0006', 'XH1', 7, 1, 430000, 6, 30000, 'Hoàn tất', true, 'Tiền mặt', 'Sau Điện Thái Hòa', 'XH-LX', '53', now() - interval '3 days');

-- ===== người không có quyền =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000a12","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.overtime_cancel_request('XH-0001', 'Mưa ngập đường')$$, '42501', null, 'Lái xe không xin hủy được');
select throws_ok($$select public.overtime_cancel_withdraw('XH-0001')$$, '42501', null, 'Lái xe không rút yêu cầu được');
select throws_ok($$select public.waive_history()$$, '42501', null, 'Lái xe không xem yêu cầu');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000a14","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.overtime_cancel_request('XH-0001', 'Mưa ngập đường')$$, '42501', null, 'Kế toán không xin hủy');
reset role;

-- ===== quầy gửi yêu cầu: tiền CHƯA đổi =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000a11","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.overtime_cancel_request('XH-0001', '')$$, 'P0001', null, 'Không ghi lý do thì không gửi được');
select throws_ok($$select public.overtime_cancel_request('XH-0001', 'xin miễn')$$, 'P0001', null, 'Lý do cho có bị từ chối');
select throws_ok($$select public.overtime_cancel_request('XH-0005', 'Mưa ngập đường')$$, 'P0001', null, 'Chuyến không có bù giờ thì không xin');
select throws_ok($$select public.overtime_cancel_request('XH-0006', 'Mưa ngập đường')$$, 'P0001', null, 'Chuyến ngày trước thì không xin');
select throws_ok($$select public.overtime_cancel_request('XH-KHONG-CO', 'Mưa ngập đường')$$, 'P0001', null, 'Mã lạ bị từ chối');
select is((select public.overtime_cancel_request('XH-0001', 'Mưa ngập đường, xe quay đầu') ->> 'pending_approval'), 'true', 'Quầy gửi: chờ duyệt');
select lives_ok($$select public.overtime_cancel_request('XH-0002', 'Khách ngất, đưa đi cấp cứu')$$, 'Gửi yêu cầu thứ hai');
select lives_ok($$select public.overtime_cancel_request('XH-0003', 'Đường cấm xe đột xuất')$$, 'Gửi yêu cầu thứ ba');
select throws_ok($$select public.overtime_cancel_request('XH-0001', 'Mưa ngập đường lần nữa')$$, 'P0001', null, 'Không gửi trùng');
select throws_ok($$select public.ot_receive('XH-0001', 'Tiền mặt', 'Sau Điện Thái Hòa')$$, 'P0001', null, 'Đang chờ duyệt thì chưa thu');
select throws_ok($$select public.overtime_waive_decide('XH-0001', true)$$, '42501', null, 'Quầy KHÔNG tự duyệt được');
select throws_ok($$select public.waive_pending()$$, '42501', null, 'Quầy không vào được danh sách duyệt');
select is((select count(*)::int from jsonb_array_elements(public.waive_history(31)) x where x ->> 'code' like 'XH-%'), 3, 'Quầy thấy các yêu cầu đã gửi');
select ok((select bool_and(x ->> 'requested_at' is not null) from jsonb_array_elements(public.waive_history()) x where x ->> 'code' like 'XH-%'), 'Có giờ gửi (0132)');
select is((select jsonb_agg((x ->> 'code') || '/' || (x ->> 'cars')) from jsonb_array_elements(public.ot_waive_candidates()) x where x ->> 'code' like 'XH-%'), '["XH-0004/51"]'::jsonb, 'Chưa gửi: chỉ còn chuyến hôm nay chưa thu, chưa xin, có số xe (0132)');
reset role;
select is((select overtime_amount from public.orders where code = 'XH-0001'), 30000, 'Gửi yêu cầu không đổi tiền');
select is((select ot_waive_amount from public.orders where code = 'XH-0001'), 30000, 'Xin hủy đúng toàn bộ số bù giờ, máy chủ tự lấy');
select is((select ot_waive_by from public.orders where code = 'XH-0001'), 'XH-BV', 'Ghi người xin');

-- ===== rút yêu cầu: khách chịu trả =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000a11","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.overtime_cancel_withdraw('XH-0003')$$, 'Quầy rút yêu cầu');
select throws_ok($$select public.overtime_cancel_withdraw('XH-0003')$$, 'P0001', null, 'Không rút hai lần');
select lives_ok($$select public.ot_receive('XH-0003', 'Tiền mặt', 'Sau Điện Thái Hòa')$$, 'Rút xong thu được bình thường');
select throws_ok($$select public.overtime_cancel_request('XH-0003', 'Đường cấm xe đột xuất')$$, 'P0001', null, 'Đã thu tiền thì không xin hủy nữa');
reset role;
select is((select count(*)::int from public.change_log where row_key = 'XH-0003' and op = 'WAIVE_WITHDRAW' and actor = 'XH-BV'), 1, 'Rút yêu cầu có nhật ký');

-- ===== điều hành trả lời =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000a13","role":"authenticated"}', true);
set local role authenticated;
select is((select count(*)::int from jsonb_array_elements(public.waive_pending()) x where x ->> 'code' like 'XH-%'), 2, 'Người duyệt thấy 2 yêu cầu đang chờ');
select lives_ok($$select public.overtime_waive_decide('XH-0001', true)$$, 'Đồng ý hủy');
select lives_ok($$select public.overtime_waive_decide('XH-0002', false, 'Khách đi thêm điểm, không phải sự cố')$$, 'Không đồng ý, có lý do');
select is((public.overtime_cancel_request('XH-0004', 'Xe hỏng giữa đường') ->> 'applied'), 'true', 'Người có quyền miễn bấm thì hủy luôn');
reset role;
select is((select overtime_amount from public.orders where code = 'XH-0001'), 0, 'Đồng ý: bù giờ về 0');
select is((select amount from public.orders where code = 'XH-0001'), 400000, 'Đồng ý: đơn chỉ còn tiền vé');
select is((select overtime_amount from public.orders where code = 'XH-0002'), 60000, 'Không đồng ý: giữ đủ 60.000đ');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000a11","role":"authenticated"}', true);
set local role authenticated;
select is((select x ->> 'note' from jsonb_array_elements(public.waive_history()) x where x ->> 'code' = 'XH-0002'), 'Khách đi thêm điểm, không phải sự cố', 'Quầy đọc được câu trả lời');
select throws_ok($$select public.overtime_cancel_withdraw('XH-0002')$$, 'P0001', null, 'Đã trả lời thì không rút được');
select throws_ok($$select public.overtime_cancel_request('XH-0002', 'Xin lại lần nữa nhé')$$, 'P0001', null, 'Bị từ chối rồi thì không xin lại');
select lives_ok($$select public.ot_receive('XH-0002', 'Tiền mặt', 'Sau Điện Thái Hòa')$$, 'Bị từ chối thì thu đủ');
reset role;

-- chuyến 3 ngày trước đã miễn: người duyệt thấy, quầy không thấy
select set_config('request.jwt.claims', '', true);
select set_config('app.queue_sys', '1', true);
update public.orders set ot_waive_status = 'da_duyet', ot_waive_amount = 30000, ot_waive_reason = 'Mưa to', ot_waive_by = 'XH-BV', ot_waive_decided_by = 'XH-DH', ot_waive_decided_at = now() - interval '3 days' where code = 'XH-0006';
select set_config('app.queue_sys', '0', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000a13","role":"authenticated"}', true);
set local role authenticated;
select ok(exists (select 1 from jsonb_array_elements(public.waive_history(7)) x where x ->> 'code' = 'XH-0006'), 'Người duyệt xem lại 7 ngày');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000a11","role":"authenticated"}', true);
set local role authenticated;
select ok(exists (select 1 from jsonb_array_elements(public.waive_history(7)) x where x ->> 'code' = 'XH-0006'), 'Quầy xem lại 7 ngày (0132)');
select ok(not exists (select 1 from jsonb_array_elements(public.waive_history(1)) x where x ->> 'code' = 'XH-0006'), 'Chỉ hỏi hôm nay thì không ra ngày cũ');
reset role;
-- quầy hỏi 31 ngày cũng chỉ được 7 ngày; nhưng yêu cầu còn chờ thì ngày nào cũng hiện
select set_config('request.jwt.claims', '', true);
select set_config('app.queue_sys', '1', true);
update public.orders set ended_at = now() - interval '20 days' where code = 'XH-0006';
select set_config('app.queue_sys', '0', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000a11","role":"authenticated"}', true);
set local role authenticated;
select ok(not exists (select 1 from jsonb_array_elements(public.waive_history(31)) x where x ->> 'code' = 'XH-0006'), 'Quầy không xem quá 7 ngày');
reset role;
select set_config('request.jwt.claims', '', true);
select set_config('app.queue_sys', '1', true);
update public.orders set ot_waive_status = 'cho_duyet', ot_waive_decided_by = null, ot_waive_decided_at = null where code = 'XH-0006';
select set_config('app.queue_sys', '0', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000a11","role":"authenticated"}', true);
set local role authenticated;
select ok(exists (select 1 from jsonb_array_elements(public.waive_history(1)) x where x ->> 'code' = 'XH-0006'), 'Còn chờ duyệt thì luôn hiện');
select * from finish();
rollback;
