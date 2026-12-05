-- M10: báo cáo CTV & hoa hồng (cô lập CTV, snapshot hoa hồng, xuất file cần MFA).
begin;
select no_plan();

insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader, commission_per_car) values
  ('CR-A', 'CR CTV A', '0993000001', 'CTV', 'ctv', '1', false, 5000),
  ('CR-B', 'CR CTV B', '0993000002', 'CTV', 'ctv', '1', false, 5000),
  ('CR-KD', 'CR Kinh doanh', '0993000003', 'Kinh doanh', 'kinh_doanh', '1', false, 5000),
  ('CR-GD', 'CR Giám đốc', '0993000004', 'Ban giám đốc', 'giam_doc', '1', false, 5000),
  ('CR-L1', 'CR Lái', '0993000005', 'Lái xe', 'lai_xe', '1', false, 5000);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000701', 'a@cr.local', '{"phone":"0993000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000702', 'b@cr.local', '{"phone":"0993000002","code":"1"}'),
  ('00000000-0000-0000-0000-000000000703', 'kd@cr.local', '{"phone":"0993000003","code":"1"}'),
  ('00000000-0000-0000-0000-000000000704', 'gd@cr.local', '{"phone":"0993000004","code":"1"}'),
  ('00000000-0000-0000-0000-000000000705', 'l1@cr.local', '{"phone":"0993000005","code":"1"}');
insert into public.routes (code, name, route_group, duration_min, price) values ('CRR', 'Gói CR', 'Nhóm 1', 60, 300000);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, paid, payment_method, source, ctv_code, ctv_commission) values
  ('HD-990120-0001', 'CRR', 14, 2, 600000, 'Hoàn tất', 'A1', true, 'Tiền mặt', 'CTV', 'CR-A', 10000),
  ('HD-990120-0002', 'CRR', 2, 1, 300000, 'Chờ điều xe', 'A2', true, 'Tiền mặt', 'CTV', 'CR-A', 0),
  ('HD-990120-0003', 'CRR', 2, 1, 300000, 'Hủy', 'A3', true, 'Tiền mặt', 'CTV', 'CR-A', 0),
  ('HD-990120-0004', 'CRR', 2, 1, 300000, 'Hoàn tất', 'B1', true, 'Tiền mặt', 'CTV', 'CR-B', 5000);
update public.orders set created_at = now() where code like 'HD-990120-%';
insert into public.ctv_leads (ctv_code, phone, guests, status) values
  ('CR-A', '0905000111', 2, 'da_mua'), ('CR-A', '0905000222', 2, 'moi'), ('CR-B', '0905000333', 2, 'moi');

-- Kinh doanh thấy tất cả
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000703","role":"authenticated"}', true);
set local role authenticated;
create temp table _all as select public.ctv_report() as r;
reset role;
select is((select r ->> 'scope' from _all), 'all', 'Kinh doanh xem tất cả CTV');
select is((select (e ->> 'cars')::int from _all, jsonb_array_elements(r -> 'rows') e where e ->> 'code' = 'CR-A'), 3, 'Số xe CTV A = 2 + 1 (không tính đơn Hủy)');
select is((select (e ->> 'commission')::int from _all, jsonb_array_elements(r -> 'rows') e where e ->> 'code' = 'CR-A'), 10000, 'Hoa hồng đã chốt chỉ đơn Hoàn tất');
select is((select (e ->> 'pending_commission')::int from _all, jsonb_array_elements(r -> 'rows') e where e ->> 'code' = 'CR-A'), 5000, 'Hoa hồng dự kiến: 1 xe chưa hoàn tất × 5.000');
select is((select (e ->> 'leads')::int from _all, jsonb_array_elements(r -> 'rows') e where e ->> 'code' = 'CR-A'), 2, 'CTV A ghi 2 khách');
select is((select (e ->> 'bought')::int from _all, jsonb_array_elements(r -> 'rows') e where e ->> 'code' = 'CR-A'), 1, '1 khách đã mua');

-- Đổi mức sau khi chốt: số cũ không đổi
update public.staff set commission_per_car = 9000 where code = 'CR-A';
select is((select (e ->> 'commission')::int from (select public.ctv_report() as r) q, jsonb_array_elements(q.r -> 'rows') e where e ->> 'code' = 'CR-A'), 10000, 'Đổi mức hoa hồng không đổi số đã chốt');
select is((select (e ->> 'pending_commission')::int from (select public.ctv_report() as r) q, jsonb_array_elements(q.r -> 'rows') e where e ->> 'code' = 'CR-A'), 9000, 'Dự kiến dùng mức hiện tại');

-- CTV chỉ thấy số của mình
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000702","role":"authenticated"}', true);
set local role authenticated;
create temp table _own as select public.ctv_report() as r;
reset role;
select is((select r ->> 'scope' from _own), 'own', 'CTV xem phạm vi của mình');
select is((select jsonb_array_length(r -> 'rows') from _own), 1, 'CTV B chỉ thấy 1 dòng');
select is((select r -> 'rows' -> 0 ->> 'code' from _own), 'CR-B', 'Dòng đó là của CTV B');
set local role authenticated;
select throws_ok($$select public.ctv_report(null, null, true)$$, '42501', null, 'CTV không xuất file tất cả CTV');
select throws_ok($$select public.ctv_report(current_date, current_date - 1)$$, 'P0001', null, 'Kỳ ngược bị từ chối');
reset role;

-- Lái xe không xem
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000705","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.ctv_report()$$, '42501', null, 'Lái xe không xem báo cáo CTV');
reset role;
select set_config('request.jwt.claims', '{}', true);
set local role anon;
select throws_ok($$select public.ctv_report()$$, '42501', null, 'Chưa đăng nhập không gọi được');
reset role;

-- Giám đốc: xuất file cần MFA
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000704","role":"authenticated","aal":"aal1"}', true);
set local role authenticated;
select throws_ok($$select public.ctv_report(null, null, true)$$, '42501', null, 'Xuất file không có MFA bị từ chối');
reset role;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000704","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
select lives_ok($$select public.ctv_report(null, null, true)$$, 'Giám đốc có MFA xuất được');
reset role;
select is((select count(*)::int from public.change_log where op = 'EXPORT_CTV' and actor = 'CR-GD'), 1, 'Xuất file được ghi nhật ký');

select * from finish();
rollback;
