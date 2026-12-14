-- 0081: Báo cáo quầy vé chi tiết (tiền, số xe, từng gói, từng đơn) + xuất file.
-- Xem: quyền `ticket.view`. Xuất file: quyền mới `report.counter_export` (nhạy cảm → MFA khi bật, giới hạn dòng, ghi nhật ký).
-- SĐT khách chỉ ở dạng che (AGENTS 13).

-- permissions:begin
insert into public.permissions (key, module_key, name, sensitive) values
  ('report.counter_export', 'bao_cao', 'Xuất file báo cáo quầy vé (giới hạn dòng)', true)
on conflict (key) do nothing;
-- permissions:end
insert into public.role_permissions (role_key, perm_key) values
  ('giam_doc', 'report.counter_export'), ('ke_toan', 'report.counter_export'), ('ban_ve', 'report.counter_export')
on conflict do nothing;
select private.rebuild_all_permissions();

create or replace function public.counter_report(p_from date, p_to date, p_export boolean default false) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  a0 timestamptz; a1 timestamptz;
  v_sum jsonb; v_routes jsonb; v_pay jsonb; v_counters jsonb; v_src jsonb; v_rows jsonb;
  v_lim int := case when p_export then 3000 else 500 end;
  v_total int;
begin
  perform private.assert_perm('ticket.view');
  if p_export then perform private.assert_perm('report.counter_export'); end if;
  if p_from is null or p_to is null then raise exception 'Chọn kỳ báo cáo'; end if;
  if p_to < p_from then raise exception 'Ngày kết thúc phải sau hoặc bằng ngày bắt đầu'; end if;
  if p_to - p_from + 1 > 93 then raise exception 'Chỉ xem tối đa 3 tháng mỗi lần'; end if;
  a0 := p_from::timestamp at time zone 'Asia/Ho_Chi_Minh';
  a1 := (p_to + 1)::timestamp at time zone 'Asia/Ho_Chi_Minh';

  select jsonb_build_object(
      'orders', count(*) filter (where status <> 'Hủy'),
      'guests', coalesce(sum(guests) filter (where status <> 'Hủy'), 0),
      'cars', coalesce(sum(vehicles_needed) filter (where status <> 'Hủy'), 0),
      'amount', coalesce(sum(amount) filter (where status <> 'Hủy'), 0),
      'cash', coalesce(sum(amount) filter (where status <> 'Hủy' and payment_method like 'Tiền mặt%'), 0),
      'transfer', coalesce(sum(amount) filter (where status <> 'Hủy' and payment_method like 'Chuyển khoản%'), 0),
      'overtime_amount', coalesce(sum(overtime_amount) filter (where status <> 'Hủy'), 0),
      'done', count(*) filter (where status = 'Hoàn tất'),
      'running', count(*) filter (where status = 'Đang chạy'),
      'waiting', count(*) filter (where status = 'Chờ điều xe'),
      'cancelled', count(*) filter (where status = 'Hủy'),
      'cancelled_amount', coalesce(sum(amount) filter (where status = 'Hủy'), 0)) into v_sum
    from public.orders where created_at >= a0 and created_at < a1;
  v_total := (v_sum ->> 'orders')::int + (v_sum ->> 'cancelled')::int;

  select coalesce(jsonb_agg(x order by (x ->> 'amount')::bigint desc), '[]'::jsonb) into v_routes from (
    select jsonb_build_object('code', o.route_code, 'name', coalesce(r.name, o.route_code), 'orders', count(*),
           'guests', sum(o.guests), 'cars', sum(o.vehicles_needed), 'amount', sum(o.amount)) as x
      from public.orders o left join public.routes r on r.code = o.route_code
     where o.status <> 'Hủy' and o.created_at >= a0 and o.created_at < a1
     group by o.route_code, coalesce(r.name, o.route_code)) q;
  select coalesce(jsonb_agg(x order by (x ->> 'amount')::bigint desc), '[]'::jsonb) into v_pay from (
    select jsonb_build_object('name', coalesce(nullif(payment_method, ''), 'Không rõ'), 'orders', count(*), 'amount', sum(amount)) as x
      from public.orders where status <> 'Hủy' and created_at >= a0 and created_at < a1
     group by coalesce(nullif(payment_method, ''), 'Không rõ')) q;
  select coalesce(jsonb_agg(x order by (x ->> 'amount')::bigint desc), '[]'::jsonb) into v_counters from (
    select jsonb_build_object('name', coalesce(nullif(counter, ''), 'Không rõ'), 'orders', count(*), 'guests', sum(guests),
           'cars', sum(vehicles_needed), 'amount', sum(amount)) as x
      from public.orders where status <> 'Hủy' and created_at >= a0 and created_at < a1
     group by coalesce(nullif(counter, ''), 'Không rõ')) q;
  select coalesce(jsonb_agg(x order by (x ->> 'amount')::bigint desc), '[]'::jsonb) into v_src from (
    select jsonb_build_object('name', coalesce(nullif(source, ''), 'Khách tự đến'), 'orders', count(*), 'guests', sum(guests),
           'cars', sum(vehicles_needed), 'amount', sum(amount)) as x
      from public.orders where status <> 'Hủy' and created_at >= a0 and created_at < a1
     group by coalesce(nullif(source, ''), 'Khách tự đến')) q;

  select coalesce(jsonb_agg(x order by (x ->> 'created_at') desc), '[]'::jsonb) into v_rows from (
    select jsonb_build_object(
        'code', o.code, 'created_at', o.created_at, 'counter', o.counter, 'seller', s.full_name,
        'route', coalesce(r.name, o.route_code), 'guests', o.guests, 'cars', o.vehicles_needed, 'amount', o.amount,
        'payment', o.payment_method, 'status', o.status, 'source', coalesce(nullif(o.source, ''), 'Khách tự đến'),
        'ctv', case when coalesce(o.ctv_code, '') = '' then null else coalesce(c.full_name, o.ctv_code) end,
        'customer', o.customer_name, 'phone', private.mask_phone(o.customer_phone),
        'vehicles', o.vehicle_codes,
        'drivers', (select string_agg(coalesce(d.full_name, k), ', ' order by k)
                      from unnest(string_to_array(replace(coalesce(o.driver_codes, ''), ' ', ''), ',')) k
                      left join public.staff d on d.code = k where k <> ''),
        'started_at', o.started_at, 'ended_at', o.ended_at,
        'overtime_min', o.overtime_min, 'overtime_amount', o.overtime_amount,
        'reconciled', o.reconciled, 'note', o.note) as x
      from public.orders o
      left join public.routes r on r.code = o.route_code
      left join public.staff s on s.id = o.created_by
      left join public.staff c on c.code = o.ctv_code
     where o.created_at >= a0 and o.created_at < a1
     order by o.created_at desc
     limit v_lim) q;

  if p_export then
    insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
    values (public.my_code(), public.my_role()::text, 'orders', 'counter_report', 'EXPORT_REPORT',
            jsonb_build_object('kind', 'counter', 'from', p_from, 'to', p_to, 'rows', jsonb_array_length(v_rows)));
  end if;

  return jsonb_build_object('from', p_from, 'to', p_to, 'summary', v_sum, 'routes', v_routes, 'payments', v_pay,
    'counters', v_counters, 'sources', v_src, 'rows', v_rows, 'rows_total', v_total, 'rows_limit', v_lim);
end $$;
revoke all on function public.counter_report(date, date, boolean) from public, anon;
grant execute on function public.counter_report(date, date, boolean) to authenticated;
