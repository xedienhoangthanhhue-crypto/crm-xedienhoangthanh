-- M09: đối soát, phiếu chi, chi hoàn tiền, chốt ca.
begin;
select no_plan();

insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('DS-KT', 'DS Kế toán', '0992000001', 'Kế toán', 'ke_toan', '1', false),
  ('DS-BV', 'DS Quầy', '0992000002', 'Bán vé', 'ban_ve', '1', false),
  ('DS-GD', 'DS Giám đốc', '0992000003', 'Ban giám đốc', 'giam_doc', '1', false),
  ('DS-L1', 'DS Lái 1', '0992000004', 'Lái xe', 'lai_xe', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000601', 'kt@ds.local', '{"phone":"0992000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000602', 'bv@ds.local', '{"phone":"0992000002","code":"1"}'),
  ('00000000-0000-0000-0000-000000000603', 'gd@ds.local', '{"phone":"0992000003","code":"1"}'),
  ('00000000-0000-0000-0000-000000000604', 'l1@ds.local', '{"phone":"0992000004","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('DR1', 'Gói A', 'Nhóm 1', 60, 300000);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, paid, payment_method, counter, ctv_commission) values
  ('HD-990110-0001', 'DR1', 2, 1, 300000, 'Hoàn tất', 'A', true, 'Tiền mặt', 'Sau Điện Thái Hòa', 0),
  ('HD-990110-0002', 'DR1', 2, 1, 300000, 'Hoàn tất', 'B', true, 'Chuyển khoản QR', 'Sau Điện Thái Hòa', 20000),
  ('HD-990110-0003', 'DR1', 2, 1, 300000, 'Chờ điều xe', 'C', true, 'Tiền mặt', 'Sau Điện Thái Hòa', 0),
  ('HD-990110-0004', 'DR1', 2, 1, 300000, 'Hoàn tất', 'D', false, 'Tiền mặt (lái xe thu)', null, 0),
  ('HD-990110-0005', 'DR1', 2, 1, 300000, 'Hủy', 'E', true, 'Tiền mặt', 'Sau Điện Thái Hòa', 0);
insert into public.order_adjustments (order_code, kind, amount, old_amount, new_amount, reason)
  values ('HD-990110-0005', 'hoan', 300000, 300000, 0, 'Hủy đơn: thử');
update public.orders set created_at = now() where code like 'HD-990110-%';

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000601","role":"authenticated"}', true);
set local role authenticated;
select is((select (public.finance_day() -> 'totals' ->> 'revenue')::bigint), 900000::bigint, 'Tổng thu = đơn đã thu, chưa hủy (3 đơn × 300.000)');
select is((select (public.finance_day() -> 'totals' ->> 'commission')::bigint), 20000::bigint, 'Hoa hồng CTV của đơn Hoàn tất');
select is((select (public.finance_day() -> 'totals' ->> 'pending')::bigint), 900000::bigint, 'Chưa đối soát: 900.000');
select lives_ok($$select public.reconcile_order('HD-990110-0001')$$, 'Kế toán xác nhận khớp đơn Hoàn tất đã thu');
select throws_ok($$select public.reconcile_order('HD-990110-0001')$$, 'P0001', null, 'Đối soát lần hai bị từ chối');
select throws_ok($$select public.reconcile_order('HD-990110-0005')$$, 'P0001', null, 'Đơn đã hủy không đối soát được');
select throws_ok($$select public.reconcile_order('HD-990110-0004')$$, 'P0001', null, 'Đơn chưa thu tiền không đối soát được (kiểm ở máy chủ)');
select is((select (public.reconcile_day() ->> 'done')::int), 2, 'Đối soát tất cả: 2 đơn khớp (0002 và 0003 đã thu, chưa chạy)');
select is((select (public.reconcile_day() ->> 'skipped')::int), 1, 'Bỏ qua đơn chưa thu tiền');
select is((select (public.finance_day() -> 'totals' ->> 'reconciled')::bigint), 900000::bigint, 'Đã đối soát 900.000');

-- phiếu chi
select throws_ok($$select public.expense_create('Sạc', 'Sạc điện', '', null, null, 'Tiền mặt', '[{"name":"x","qty":1,"price":1}]'::jsonb, null)$$, 'P0001', null, 'Phiếu chi thiếu người nhận bị từ chối');
select throws_ok($$select public.expense_create('Sạc', 'Sạc điện', 'Anh A', null, null, 'Tiền mặt', '[{"name":"x","qty":-1,"price":1}]'::jsonb, null)$$, 'P0001', null, 'Số lượng âm bị từ chối');
select is((select public.expense_create('Sạc điện', 'Sạc điện', 'Anh A', '0905 111 222', null, 'Tiền mặt', '[{"name":"Điện","qty":10,"unit":"kWh","price":3500},{"name":"Phí","qty":1,"price":5000}]'::jsonb, null) ->> 'total'), '40000', 'Máy chủ tự cộng tổng phiếu chi');
select ok((select (public.expense_create('Văn phòng', 'Văn phòng phẩm', 'Chị B', null, null, 'Tiền mặt', '[{"name":"Giấy","qty":1,"price":1000}]'::jsonb, null) ->> 'code') ~ '^PC-[0-9]{6}-002$'), 'Mã phiếu chi do máy chủ cấp theo ngày');
select is((select (public.finance_day() -> 'totals' ->> 'expenses')::bigint), 41000::bigint, 'Tổng chi trong ngày 41.000');
select throws_ok($$select public.expense_delete((select public.finance_day() -> 'expenses' -> 0 ->> 'code'), 'x')$$, 'P0001', null, 'Xoá phiếu phải ghi lý do');
reset role;

-- quầy: không đối soát, không lập quyền kế toán; chi hoàn; chốt ca
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000602","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.reconcile_order('HD-990110-0003')$$, 'P0001', null, 'Quầy không đối soát đơn của người khác');
select throws_ok($$select public.expense_delete('PC-000000-001', 'xoá thử')$$, '42501', null, 'Quầy không xoá phiếu chi');
select lives_ok($$select public.refund_settle((select id from public.order_adjustments where order_code = 'HD-990110-0005'), 'Tiền mặt')$$, 'Quầy chi trả khoản hoàn');
select throws_ok($$select public.refund_settle((select id from public.order_adjustments where order_code = 'HD-990110-0005'), 'Tiền mặt')$$, 'P0001', null, 'Hoàn hai lần bị từ chối');
select throws_ok($$select public.shift_close('Sau Điện Thái Hòa', null, 0, 0, null)$$, 'P0001', null, 'Còn khách dọc đường chưa nộp → không chốt ca');
reset role;
update public.orders set paid = true where code = 'HD-990110-0004';
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000602","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.shift_close('Sau Điện Thái Hòa', null, 100000, 300000, null)$$, 'P0001', null, 'Chênh lệch mà không ghi lý do → từ chối');
select is((select (public.shift_close('Sau Điện Thái Hòa', null, 600000, 300000, null) ->> 'diff_cash')::bigint), 0::bigint, 'Chốt ca khớp: tiền mặt 600.000 (đơn 0001 + 0003), CK 300.000');
select throws_ok($$select public.shift_close('Sau Điện Thái Hòa', null, 600000, 300000, null)$$, 'P0001', null, 'Chốt ca hai lần bị từ chối');
select throws_ok($$select public.order_cancel('HD-990110-0003', 'khách hủy')$$, '42501', null, 'Quầy không có quyền hủy đơn (vé đã bán thì không hủy)');
reset role;

-- giám đốc: mở lại ca cần MFA
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000603","role":"authenticated","aal":"aal1"}', true);
set local role authenticated;
select throws_ok($$select public.shift_reopen((select id from public.shift_closings limit 1), 'sai số')$$, '42501', null, 'Mở lại ca khi chưa MFA bị từ chối');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000603","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
select lives_ok($$select public.shift_reopen((select id from public.shift_closings limit 1), 'đếm sai tiền')$$, 'Có MFA + lý do: mở lại ca');
select lives_ok($$select public.order_cancel('HD-990110-0003', 'khách hủy')$$, 'Ca đã mở lại: hủy đơn được');
select lives_ok($$select public.expense_delete((select public.finance_day() -> 'expenses' -> 0 ->> 'code'), 'nhập nhầm')$$, 'Giám đốc xoá mềm phiếu chi có lý do');
select is((select jsonb_array_length(public.finance_day() -> 'expenses')), 1, 'Phiếu đã xoá không còn trong danh sách');
reset role;

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000604","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.finance_day()$$, '42501', null, 'Lái xe không xem đối soát');
reset role;
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000601","role":"authenticated"}', true);
update public.orders set amount = amount + 1000 where code = 'HD-990110-0001';
select is((select reconciled from public.orders where code = 'HD-990110-0001'), false, 'Tiền đơn đổi sau đối soát thì về chờ đối soát');

-- xem trước số theo máy = đúng số dùng để chốt
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000602","role":"authenticated"}', true);
set local role authenticated;
select is((select jsonb_array_length(public.shift_preview() -> 'counters')), 2, 'Xem trước đủ hai quầy');
reset role;
select ok((select (private.shift_expected(c.shift_date, c.counter) ->> 'cash') is not null from public.shift_closings c limit 1), 'Có số theo máy cho ca đã chốt');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000604","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.shift_preview()$$, '42501', null, 'Lái xe không xem được số của quầy');
reset role;

select * from finish();
rollback;
