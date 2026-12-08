-- Quyền bảng: người đăng nhập đọc được (RLS lọc hàng), người ẩn danh không đọc gì, không ai TRUNCATE được.
begin;
select no_plan();

select ok(has_table_privilege('authenticated', 'public.' || t, 'select'), 'authenticated đọc được ' || t)
  from unnest(array['routes', 'vehicles', 'shift_closings', 'fb_posts', 'audit_logs']) t;

-- 0042: orders chỉ cấp theo cột (trừ SĐT khách); customers không đọc thẳng
select ok(has_column_privilege('authenticated', 'public.orders', 'code', 'select'), 'authenticated đọc được cột của orders');
select ok(not has_column_privilege('authenticated', 'public.orders', 'customer_phone', 'select'), 'authenticated KHÔNG đọc được SĐT khách');
select ok(not has_table_privilege('authenticated', 'public.customers', 'select'), 'authenticated KHÔNG đọc thẳng customers');

select ok(not has_table_privilege('anon', 'public.' || t, 'select'), 'anon KHÔNG đọc được ' || t)
  from unnest(array['orders', 'routes', 'vehicles', 'customers', 'staff', 'driver_status']) t;

select ok(not has_table_privilege(r, 'public.orders', 'truncate'), r || ' không TRUNCATE được orders')
  from unnest(array['anon', 'authenticated']) r;


select * from finish();
rollback;
