-- M10 CTV & hoa hồng: báo cáo theo CTV và kỳ. Mọi số do máy chủ tính (AGENTS 16–18, 25).
--  * Người xem tất cả (commission.view_all / lead.report): mọi CTV. CTV (commission.view_own): chỉ số của mình.
--  * Xuất file (p_export = true): cần report.export (nhạy cảm → MFA), tối đa 200 CTV, ghi change_log EXPORT_CTV.
--  * Hoa hồng đã chốt = tổng orders.ctv_commission của đơn Hoàn tất (snapshot, đổi mức sau không đổi số cũ);
--    hoa hồng dự kiến = số xe của đơn chưa Hoàn tất/chưa Hủy × mức hiện tại.
create or replace function public.ctv_report(p_from date default null, p_to date default null, p_export boolean default false)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  f date := coalesce(p_from, date_trunc('month', now() at time zone 'Asia/Ho_Chi_Minh')::date);
  t date := coalesce(p_to, today);
  v_all boolean;
  v_own boolean;
  t0 timestamptz;
  t1 timestamptz;
  v_rows jsonb;
begin
  v_all := private.has_perm('commission.view_all') or private.has_perm('lead.report');
  v_own := private.has_perm('commission.view_own');
  if not (v_all or v_own) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  if p_export then
    if not v_all then raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501'; end if;
    perform private.assert_perm('report.export');
  end if;
  if t < f then raise exception 'Ngày kết thúc phải sau hoặc bằng ngày bắt đầu'; end if;
  if t - f > 366 then raise exception 'Chỉ xem tối đa 1 năm mỗi lần'; end if;
  t0 := f::timestamp at time zone 'Asia/Ho_Chi_Minh';
  t1 := (t + 1)::timestamp at time zone 'Asia/Ho_Chi_Minh';

  select coalesce(jsonb_agg(x order by (x ->> 'commission')::bigint desc, x ->> 'code'), '[]'::jsonb) into v_rows from (
    select jsonb_build_object(
      'code', s.code, 'name', s.full_name, 'active', s.active, 'rate', s.commission_per_car,
      'leads', (select count(*) from public.ctv_leads l where l.ctv_code = s.code and l.day between f and t),
      'bought', (select count(*) from public.ctv_leads l where l.ctv_code = s.code and l.day between f and t and l.status = 'da_mua'),
      'orders', coalesce(o.n, 0), 'cars', coalesce(o.cars, 0), 'revenue', coalesce(o.revenue, 0),
      'done', coalesce(o.done, 0),
      'commission', coalesce(o.commission, 0),
      'pending_commission', coalesce(o.pending_cars, 0) * s.commission_per_car
    ) as x
    from public.staff s
    left join lateral (
      select count(*) as n, sum(vehicles_needed) as cars,
             sum(amount) filter (where paid) as revenue,
             count(*) filter (where status = 'Hoàn tất') as done,
             sum(ctv_commission) filter (where status = 'Hoàn tất') as commission,
             sum(vehicles_needed) filter (where status not in ('Hoàn tất', 'Hủy')) as pending_cars
        from public.orders
       where ctv_code = s.code and status <> 'Hủy' and created_at >= t0 and created_at < t1
    ) o on true
    where s.role = 'ctv' and (v_all or s.code = public.my_code())
      and (s.active or coalesce(o.n, 0) > 0)
    limit case when p_export then 200 else 500 end
  ) q;

  if p_export then
    insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
    values (public.my_code(), public.my_role()::text, 'orders', 'ctv_report', 'EXPORT_CTV',
            jsonb_build_object('from', f, 'to', t, 'rows', jsonb_array_length(v_rows)));
  end if;

  return jsonb_build_object('from', f, 'to', t, 'scope', case when v_all then 'all' else 'own' end, 'rows', v_rows);
end $$;

revoke execute on function public.ctv_report(date, date, boolean) from public, anon;
grant execute on function public.ctv_report(date, date, boolean) to authenticated;
