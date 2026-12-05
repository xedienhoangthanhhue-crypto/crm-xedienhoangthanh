-- M12 Tổng quan & báo cáo: tính ở MÁY CHỦ, không tải danh sách đơn về máy (AGENTS 25).
--  * Đơn Hủy không tính. Doanh thu = tiền đơn đã thu (paid). "Số chuyến hoàn thành" chỉ tính đơn Hoàn tất.
--  * Ngày theo giờ Việt Nam. Xuất file: report.export (MFA), tối đa 500 dòng mỗi bảng, ghi change_log EXPORT_REPORT.

create or replace function public.dashboard_day(p_day date default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  d date := coalesce(p_day, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
  d0 timestamptz := d::timestamp at time zone 'Asia/Ho_Chi_Minh';
  d1 timestamptz := (d + 1)::timestamp at time zone 'Asia/Ho_Chi_Minh';
  v_kpi jsonb;
  v_hour jsonb;
  v_src jsonb;
  v_route jsonb;
  v_ctv jsonb;
  v_days jsonb;
begin
  if not (private.has_perm('report.view') or private.has_perm('ticket.view')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;

  select jsonb_build_object(
    'revenue', coalesce(sum(amount) filter (where paid), 0),
    'orders', count(*), 'guests', coalesce(sum(guests), 0), 'done', count(*) filter (where status = 'Hoàn tất'),
    'cars', coalesce(sum(vehicles_needed), 0))
    into v_kpi from public.orders where status <> 'Hủy' and created_at >= d0 and created_at < d1;

  select coalesce(jsonb_agg(jsonb_build_object('hour', h, 'revenue', coalesce(r, 0), 'orders', coalesce(n, 0)) order by h), '[]'::jsonb)
    into v_hour from generate_series(0, 23) h
    left join (select extract(hour from created_at at time zone 'Asia/Ho_Chi_Minh')::int as hh,
                      sum(amount) filter (where paid) as r, count(*) as n
                 from public.orders where status <> 'Hủy' and created_at >= d0 and created_at < d1 group by 1) x on x.hh = h
    where h between 5 and 22 or coalesce(x.n, 0) > 0;

  select coalesce(jsonb_agg(x order by (x ->> 'revenue')::bigint desc), '[]'::jsonb) into v_src from (
    select jsonb_build_object('name', coalesce(nullif(source, ''), 'Khách tự đến'), 'orders', count(*),
           'revenue', coalesce(sum(amount) filter (where paid), 0)) as x
      from public.orders where status <> 'Hủy' and created_at >= d0 and created_at < d1 group by coalesce(nullif(source, ''), 'Khách tự đến')) q;

  select coalesce(jsonb_agg(x order by (x ->> 'revenue')::bigint desc), '[]'::jsonb) into v_route from (
    select jsonb_build_object('name', coalesce(r.name, o.route_code), 'orders', count(*),
           'revenue', coalesce(sum(o.amount) filter (where o.paid), 0)) as x
      from public.orders o left join public.routes r on r.code = o.route_code
     where o.status <> 'Hủy' and o.created_at >= d0 and o.created_at < d1 group by coalesce(r.name, o.route_code)) q;

  select coalesce(jsonb_agg(x order by (x ->> 'revenue')::bigint desc), '[]'::jsonb) into v_ctv from (
    select jsonb_build_object('name', coalesce(s.full_name, o.ctv_code), 'orders', count(*),
           'revenue', coalesce(sum(o.amount) filter (where o.paid), 0)) as x
      from public.orders o left join public.staff s on s.code = o.ctv_code
     where o.status <> 'Hủy' and coalesce(o.ctv_code, '') <> '' and o.created_at >= d0 and o.created_at < d1
     group by coalesce(s.full_name, o.ctv_code)) q;

  select coalesce(jsonb_agg(jsonb_build_object('day', g, 'orders', coalesce(n, 0), 'guests', coalesce(gs, 0),
           'revenue', coalesce(r, 0), 'done', coalesce(dn, 0)) order by g desc), '[]'::jsonb)
    into v_days from generate_series(d - 29, d, interval '1 day') gg(g)
    left join (select (created_at at time zone 'Asia/Ho_Chi_Minh')::date as dd, count(*) as n, sum(guests) as gs,
                      sum(amount) filter (where paid) as r, count(*) filter (where status = 'Hoàn tất') as dn
                 from public.orders where status <> 'Hủy'
                  and created_at >= ((d - 29)::timestamp at time zone 'Asia/Ho_Chi_Minh') and created_at < d1 group by 1) x on x.dd = gg.g::date;

  return jsonb_build_object(
    'day', d, 'kpi', v_kpi,
    'fleet', jsonb_build_object(
      'running', (select count(*) from public.vehicles where status = 'Đang chạy'),
      'ready', (select count(*) from public.vehicles where status = 'Sẵn sàng'),
      'charging', (select count(*) from public.vehicles where status = 'Đang sạc'),
      'maintenance', (select count(*) from public.vehicles where status = 'Bảo trì')),
    'waiting', (select count(*) from public.orders where status = 'Chờ điều xe'),
    'alerts', jsonb_build_object(
      'overtime', (select count(*) from public.orders o join public.routes r on r.code = o.route_code
                    where o.status = 'Đang chạy' and r.duration_min is not null and o.started_at is not null
                      and now() > o.started_at + make_interval(mins => r.duration_min)),
      'waiting_long', (select count(*) from public.orders where status = 'Chờ điều xe' and created_at < now() - interval '10 minutes'),
      'low_battery', (select count(*) from public.vehicles where status <> 'Ngừng' and battery is not null and battery <= 20)),
    'hours', v_hour, 'sources', v_src, 'routes', v_route, 'ctvs', v_ctv, 'days', v_days);
end $$;

-- Báo cáo kỳ bất kỳ, có so sánh với kỳ liền trước cùng độ dài
create or replace function public.report_period(p_from date, p_to date, p_export boolean default false) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  f date := p_from;
  t date := p_to;
  n int;
  pf date;
  pt date;
  a0 timestamptz; a1 timestamptz; b0 timestamptz; b1 timestamptz;
  v_cur jsonb; v_prev jsonb;
  v_src jsonb; v_route jsonb; v_counter jsonb; v_ctv jsonb; v_car jsonb; v_drv jsonb;
  lim int := 500;
begin
  perform private.assert_perm('report.view');
  if p_export then perform private.assert_perm('report.export'); end if;
  if f is null or t is null then raise exception 'Chọn kỳ báo cáo'; end if;
  if t < f then raise exception 'Ngày kết thúc phải sau hoặc bằng ngày bắt đầu'; end if;
  n := t - f + 1;
  if n > 366 then raise exception 'Chỉ xem tối đa 1 năm mỗi lần'; end if;
  pt := f - 1; pf := f - n;
  a0 := f::timestamp at time zone 'Asia/Ho_Chi_Minh'; a1 := (t + 1)::timestamp at time zone 'Asia/Ho_Chi_Minh';
  b0 := pf::timestamp at time zone 'Asia/Ho_Chi_Minh'; b1 := (pt + 1)::timestamp at time zone 'Asia/Ho_Chi_Minh';

  select jsonb_build_object('revenue', coalesce(sum(amount) filter (where paid), 0), 'orders', count(*),
         'guests', coalesce(sum(guests), 0), 'cars', coalesce(sum(vehicles_needed), 0),
         'done', count(*) filter (where status = 'Hoàn tất')) into v_cur
    from public.orders where status <> 'Hủy' and created_at >= a0 and created_at < a1;
  select jsonb_build_object('revenue', coalesce(sum(amount) filter (where paid), 0), 'orders', count(*),
         'guests', coalesce(sum(guests), 0), 'cars', coalesce(sum(vehicles_needed), 0),
         'done', count(*) filter (where status = 'Hoàn tất')) into v_prev
    from public.orders where status <> 'Hủy' and created_at >= b0 and created_at < b1;

  select coalesce(jsonb_agg(x), '[]'::jsonb) into v_src from (
    select jsonb_build_object('name', coalesce(nullif(source, ''), 'Khách tự đến'), 'orders', count(*), 'guests', sum(guests),
           'revenue', coalesce(sum(amount) filter (where paid), 0)) as x
      from public.orders where status <> 'Hủy' and created_at >= a0 and created_at < a1
     group by coalesce(nullif(source, ''), 'Khách tự đến') order by sum(amount) filter (where paid) desc nulls last limit lim) q;
  select coalesce(jsonb_agg(x), '[]'::jsonb) into v_route from (
    select jsonb_build_object('name', coalesce(r.name, o.route_code), 'orders', count(*), 'guests', sum(o.guests),
           'revenue', coalesce(sum(o.amount) filter (where o.paid), 0)) as x
      from public.orders o left join public.routes r on r.code = o.route_code
     where o.status <> 'Hủy' and o.created_at >= a0 and o.created_at < a1
     group by coalesce(r.name, o.route_code) order by sum(o.amount) filter (where o.paid) desc nulls last limit lim) q;
  select coalesce(jsonb_agg(x), '[]'::jsonb) into v_counter from (
    select jsonb_build_object('name', coalesce(nullif(counter, ''), 'Không rõ'), 'orders', count(*), 'guests', sum(guests),
           'revenue', coalesce(sum(amount) filter (where paid), 0)) as x
      from public.orders where status <> 'Hủy' and created_at >= a0 and created_at < a1
     group by coalesce(nullif(counter, ''), 'Không rõ') order by sum(amount) filter (where paid) desc nulls last limit lim) q;
  select coalesce(jsonb_agg(x), '[]'::jsonb) into v_ctv from (
    select jsonb_build_object('name', coalesce(s.full_name, o.ctv_code), 'orders', count(*), 'guests', sum(o.guests),
           'revenue', coalesce(sum(o.amount) filter (where o.paid), 0)) as x
      from public.orders o left join public.staff s on s.code = o.ctv_code
     where o.status <> 'Hủy' and coalesce(o.ctv_code, '') <> '' and o.created_at >= a0 and o.created_at < a1
     group by coalesce(s.full_name, o.ctv_code) order by sum(o.amount) filter (where o.paid) desc nulls last limit lim) q;
  -- số chuyến theo xe / lái xe: CHỈ đơn Hoàn tất
  select coalesce(jsonb_agg(x), '[]'::jsonb) into v_car from (
    select jsonb_build_object('name', c, 'trips', count(*)) as x
      from public.orders o, unnest(string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ',')) c
     where o.status = 'Hoàn tất' and c <> '' and o.created_at >= a0 and o.created_at < a1
     group by c order by count(*) desc, c limit lim) q;
  select coalesce(jsonb_agg(x), '[]'::jsonb) into v_drv from (
    select jsonb_build_object('name', coalesce(s.full_name, c), 'code', c, 'trips', count(*)) as x
      from public.orders o, unnest(string_to_array(replace(coalesce(o.driver_codes, ''), ' ', ''), ',')) c
      left join public.staff s on s.code = c
     where o.status = 'Hoàn tất' and c <> '' and o.created_at >= a0 and o.created_at < a1
     group by coalesce(s.full_name, c), c order by count(*) desc, c limit lim) q;

  if p_export then
    insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
    values (public.my_code(), public.my_role()::text, 'orders', 'report_period', 'EXPORT_REPORT',
            jsonb_build_object('from', f, 'to', t));
  end if;

  return jsonb_build_object('from', f, 'to', t, 'prev_from', pf, 'prev_to', pt, 'cur', v_cur, 'prev', v_prev,
    'sources', v_src, 'routes', v_route, 'counters', v_counter, 'ctvs', v_ctv, 'cars', v_car, 'drivers', v_drv);
end $$;

revoke execute on function public.dashboard_day(date), public.report_period(date, date, boolean) from public, anon;
grant execute on function public.dashboard_day(date), public.report_period(date, date, boolean) to authenticated;
