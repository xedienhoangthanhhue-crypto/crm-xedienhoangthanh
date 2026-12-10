-- 0052: Tổng quan — bảng "Tổng kết theo ngày (30 ngày)" in ngày dạng "10T00:00:00+00:00/12/2026".
-- Nguyên nhân (có từ 0036): generate_series(date, date, interval) trả timestamptz, jsonb ghi cả giờ và múi giờ,
-- màn hình chỉ tách theo dấu "-". Sửa: trả đúng kiểu date ("2026-12-10"). Phát hiện khi chụp ảnh cho trang Hướng dẫn.

CREATE OR REPLACE FUNCTION public.dashboard_day(p_day date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
    'orders', count(*), 'guests', coalesce(sum(guests), 0), 'done', (select count(*) from public.orders x where x.status = 'Hoàn tất' and x.ended_at >= d0 and x.ended_at < d1),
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

  select coalesce(jsonb_agg(jsonb_build_object('day', gg.g::date, 'orders', coalesce(n, 0), 'guests', coalesce(gs, 0),
           'revenue', coalesce(r, 0), 'done', coalesce(dn, 0)) order by g desc), '[]'::jsonb)
    into v_days from generate_series(d - 29, d, interval '1 day') gg(g)
    left join (select (created_at at time zone 'Asia/Ho_Chi_Minh')::date as dd, count(*) as n, sum(guests) as gs,
                      sum(amount) filter (where paid) as r
                 from public.orders where status <> 'Hủy'
                  and created_at >= ((d - 29)::timestamp at time zone 'Asia/Ho_Chi_Minh') and created_at < d1 group by 1) x on x.dd = gg.g::date
    left join (select (ended_at at time zone 'Asia/Ho_Chi_Minh')::date as dd, count(*) as dn
                 from public.orders where status = 'Hoàn tất'
                  and ended_at >= ((d - 29)::timestamp at time zone 'Asia/Ho_Chi_Minh') and ended_at < d1 group by 1) y on y.dd = gg.g::date;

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
end $function$;
