-- 0123: gói bến xe (no_overtime) không hiện đếm ngược / "Quá giờ" / "Sắp về bãi" trên màn Điều xe, Lái xe, Đội xe, bảng tin (chủ chốt 25/12/2026).
-- Các hàm hiển thị trả duration_min = null cho gói có cờ no_overtime (giống gói không có thời lượng). Tiền bù giờ đã tắt ở 0122.

CREATE OR REPLACE FUNCTION public.dispatch_board()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  d date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  waiting jsonb; active jsonb; ready jsonb; fleet jsonb; rdrivers jsonb;
begin
  if not (private.has_perm('dispatch.assign') or private.has_perm('dispatch.view') or private.has_perm('dispatch.complete') or private.has_perm('ticket.view')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
      'code', o.code, 'customer', o.customer_name, 'phone', private.mask_phone(o.customer_phone), 'guests', o.guests, 'vehicles', o.vehicles_needed,
      'route_code', o.route_code, 'route_name', r.name, 'pickup', o.pickup, 'source', o.source,
      'created_at', o.created_at, 'group_id', o.group_id, 'group_seq', o.group_seq, 'group_size', o.group_size, 'in_queue', o.driver_codes is not null,
      'drivers', (select string_agg(s.full_name, ', ' order by s.code) from public.staff s
                   where s.code = any (string_to_array(replace(coalesce(o.driver_codes, ''), ' ', ''), ','))),
      'cars', o.vehicle_codes
    ) order by o.created_at, o.code), '[]'::jsonb)
    into waiting
    from public.orders o join public.routes r on r.code = o.route_code
   where o.status = 'Chờ điều xe' and (o.created_at at time zone 'Asia/Ho_Chi_Minh')::date = (now() at time zone 'Asia/Ho_Chi_Minh')::date;

  select coalesce(jsonb_agg(jsonb_build_object(
      'code', o.code, 'customer', o.customer_name, 'guests', o.guests, 'vehicles', o.vehicles_needed,
      'route_code', o.route_code, 'route_name', r.name, 'duration_min', case when r.no_overtime then null else r.duration_min end, 'price', r.price,
      'cars', o.vehicle_codes, 'started_at', o.started_at, 'created_at', o.created_at,
      'group_id', o.group_id, 'group_seq', o.group_seq, 'group_size', o.group_size,
      'drivers', (select string_agg(s.full_name, ', ' order by s.code) from public.staff s
                   where s.code = any (string_to_array(replace(coalesce(o.driver_codes, ''), ' ', ''), ','))),
      'has_photo', coalesce(o.dropoff_photos, '') <> ''
    ) order by o.started_at nulls last, o.code), '[]'::jsonb)
    into active
    from public.orders o join public.routes r on r.code = o.route_code
   where o.status = 'Đang chạy';

  -- xe sẵn sàng và không bị lái xe giữ trong hàng lượt (giao tay chỉ cho xe tự do)
  select coalesce(jsonb_agg(jsonb_build_object(
      'code', v.code, 'battery', v.battery, 'driver', coalesce(ds.full_name, v.driver_name, ''),
      'trips', coalesce(ds.trips, 0)
    ) order by coalesce(ds.trips, 0), v.battery desc nulls last, v.code), '[]'::jsonb)
    into ready
    from public.vehicles v
    left join lateral (
      select s.full_name, x.trips from public.driver_status x join public.staff s on s.code = x.staff_code
       where x.day = d and x.car_code = v.code and x.state <> 'tan_ca' limit 1
    ) ds on true
   where v.status = 'Sẵn sàng'
     and not exists (select 1 from public.driver_status q
                      where q.day = d and q.car_code = v.code and q.state in ('cho', 'toi_luot', 'dang_chay'));

  -- lái xe đã Vào ca + nhận xe (sẵn sàng nhận chuyến) — chỉ để quầy cho xe chạy khi lái xe không quét được vé
  select coalesce(jsonb_agg(jsonb_build_object(
      'staff_code', x.staff_code, 'name', s.full_name, 'car', x.car_code, 'since', x.queued_at, 'trips', x.trips
    ) order by x.queued_at, x.staff_code), '[]'::jsonb)
    into rdrivers
    from public.driver_status x join public.staff s on s.code = x.staff_code
    join public.vehicles v on v.code = x.car_code
   where x.day = d and x.state in ('nghi', 'cho') and v.status = 'Sẵn sàng';

  select coalesce(jsonb_agg(jsonb_build_object(
      'code', v.code, 'status', v.status, 'battery', v.battery, 'location', v.location,
      'driver', coalesce(v.driver_name, ''),
      'driver_state', (select q.state from public.driver_status q where q.day = d and q.car_code = v.code limit 1)
    ) order by v.code), '[]'::jsonb)
    into fleet
    from public.vehicles v where v.status <> 'Ngừng';

  return jsonb_build_object('now', now(), 'waiting', waiting, 'active', active, 'ready', ready, 'fleet', fleet, 'ready_drivers', rdrivers);
end $function$
;

CREATE OR REPLACE FUNCTION public.driver_board()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  d  date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  d0 timestamptz := ((now() at time zone 'Asia/Ho_Chi_Minh')::date)::timestamp at time zone 'Asia/Ho_Chi_Minh';
  run jsonb; trips jsonb;
begin
  if not (private.has_perm('queue.self') or private.has_perm('queue.reorder') or private.has_perm('queue.view')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
           'staff_code', x.staff_code, 'full_name', s.full_name, 'team', s.team, 'car_code', x.car_code,
           'route_name', r.name, 'duration_min', case when r.no_overtime then null else r.duration_min end, 'guests', o.guests, 'started_at', o.started_at,
           'dropoff_place', nullif(o.dropoff_place, ''), 'return_min', private.return_min(o.dropoff_place),
           'via_gallery', o.pickup_via_gallery
         ) order by o.started_at), '[]'::jsonb)
    into run
    from public.driver_status x
    join public.staff s on s.code = x.staff_code
    join public.orders o on o.code = x.order_code
    left join public.routes r on r.code = o.route_code
   where x.day = d and x.state = 'dang_chay' and x.order_code is not null;

  select coalesce(jsonb_agg(t.j order by t.started_at desc), '[]'::jsonb) into trips from (
    select o.started_at, jsonb_build_object(
             'staff_code', dc.code, 'full_name', s.full_name, 'car_code', nullif(replace(coalesce(o.vehicle_codes, o.vehicle_code, ''), ' ', ''), ''),
             'route_name', r.name, 'guests', o.guests, 'started_at', o.started_at, 'dropoff_at', o.dropoff_at,
             'dropoff_place', nullif(o.dropoff_place, ''), 'status', o.status, 'via_gallery', o.pickup_via_gallery) as j
      from public.orders o
      cross join lateral unnest(string_to_array(replace(coalesce(o.driver_codes, ''), ' ', ''), ',')) as dc(code)
      join public.staff s on s.code = dc.code
      left join public.routes r on r.code = o.route_code
     where o.started_at >= d0 and o.started_at < d0 + interval '1 day' and o.status in ('Đang chạy', 'Hoàn tất') and dc.code <> ''
     order by o.started_at desc limit 400
  ) t;

  return jsonb_build_object('now', now(), 'me', public.my_code(), 'running', run, 'trips', trips);
end $function$
;

CREATE OR REPLACE FUNCTION public.driver_home()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$

declare

  me text := public.my_code();

  d  date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;

  mine public.driver_status%rowtype;

  rows jsonb; cars jsonb; ord jsonb; waiting int; places jsonb;

begin

  if not (private.has_perm('queue.self') or private.has_perm('queue.reorder') or private.has_perm('queue.view')) then

    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';

  end if;

  select * into mine from public.driver_status where day = d and staff_code = me;



  select coalesce(jsonb_agg(jsonb_build_object(

           'staff_code', x.staff_code, 'full_name', s.full_name, 'team', s.team, 'car_code', x.car_code,

           'state', x.state, 'queued_at', x.queued_at, 'assigned_at', x.assigned_at,

           'order_code', x.order_code, 'trips', x.trips

         ) order by (x.state = 'cho') desc, x.queued_at, s.full_name), '[]')

    into rows

    from public.driver_status x join public.staff s on s.code = x.staff_code

   where x.day = d;



  select coalesce(jsonb_agg(v.code order by v.code), '[]') into cars

    from public.vehicles v

   where v.status not in ('Bảo trì', 'Ngừng', 'Đang chạy')

     and not exists (select 1 from public.driver_status x

                      where x.day = d and x.car_code = v.code and x.staff_code <> me and x.state <> 'tan_ca');



  if mine.order_code is not null then

    select jsonb_build_object('code', o.code, 'status', o.status, 'guests', o.guests, 'vehicles', o.vehicles_needed,

                              'pickup', o.pickup, 'started_at', o.started_at, 'route_name', r.name,

                              'duration_min', case when r.no_overtime then null else r.duration_min end, 'photos', o.dropoff_photos)

      into ord

      from public.orders o left join public.routes r on r.code = o.route_code

     where o.code = mine.order_code;

  end if;



  select coalesce(jsonb_agg(trim(t.p) order by t.n), '[]'::jsonb) into places

    from unnest(string_to_array(coalesce((select value from public.app_settings where key = 'dropoff_places'), ''), '|'))

         with ordinality as t(p, n)

   where trim(t.p) <> '';



  select count(*)::int into waiting from public.orders

   where status = 'Chờ điều xe' and driver_codes is null and (created_at at time zone 'Asia/Ho_Chi_Minh')::date = (now() at time zone 'Asia/Ho_Chi_Minh')::date;



  return jsonb_build_object(

    'me', case when mine.staff_code is null then null else to_jsonb(mine) end,

    'my_code', me, 'rows', rows, 'cars', cars, 'order', ord, 'waiting', waiting, 'places', places, 'now', now());

end $function$
;

CREATE OR REPLACE FUNCTION public.fleet_list()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  d  date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  d0 timestamptz := ((now() at time zone 'Asia/Ho_Chi_Minh')::date)::timestamp at time zone 'Asia/Ho_Chi_Minh';
begin
  perform private.assert_perm('fleet.view');
  return jsonb_build_object('now', now(),
    'drivers', coalesce((select jsonb_agg(s.full_name order by s.full_name) from public.staff s where s.active and s.role = 'lai_xe'), '[]'::jsonb),
    'rows', coalesce((
    select jsonb_agg(row_to_json(t)::jsonb order by t.code) from (
      select v.code, v.plate, v.seats, v.status, v.battery, v.location, v.next_maint, v.note,
             coalesce(nullif(v.driver_name, ''), (select s.full_name from public.driver_status x join public.staff s on s.code = x.staff_code
                where x.day = d and x.car_code = v.code and x.state <> 'tan_ca' order by x.queued_at limit 1)) as driver,
             (select count(*)::int from public.orders o
               where o.status = 'Hoàn tất' and o.ended_at >= d0
                 and v.code = any (string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ','))) as trips_today,
             (select jsonb_build_object('code', o.code, 'route_name', r.name, 'guests', o.guests,
                                        'started_at', o.started_at, 'duration_min', case when r.no_overtime then null else r.duration_min end)
                from public.orders o join public.routes r on r.code = o.route_code
               where o.status = 'Đang chạy'
                 and v.code = any (string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ','))
               order by o.started_at desc nulls last limit 1) as trip
        from public.vehicles v
    ) t), '[]'::jsonb));
end $function$
;

CREATE OR REPLACE FUNCTION public.trip_feed(p_day date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare d date := coalesce(p_day, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
begin
  if not (private.has_perm('dispatch.assign') or private.has_perm('dispatch.view') or private.has_perm('dispatch.complete')
          or private.has_perm('ticket.view') or private.has_perm('finance.reconcile')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  return jsonb_build_object('day', d, 'now', now(), 'rows', coalesce((
    select jsonb_agg(row_to_json(t)::jsonb order by t.started_at desc, t.code) from (
      select o.code, r.name as route_name, (case when r.no_overtime then null else r.duration_min end) as planned, o.vehicle_codes as cars,
             (select string_agg(s.full_name, ', ' order by s.code) from public.staff s
               where s.code = any (string_to_array(replace(coalesce(o.driver_codes, ''), ' ', ''), ','))) as drivers,
             o.group_id, o.group_seq, o.group_size, o.guests, o.vehicles_needed as vehicles, o.status, o.started_at, o.dropoff_at, o.ended_at, o.pickup_photo_at, o.dropoff_place, o.pickup_skip_reason,
             o.pickup_scanned_at,
             o.pickup_via_gallery,
             (o.started_at >= coalesce(nullif((select value from public.app_settings where key = 'pickup_photo_since'), '')::timestamptz, 'infinity'::timestamptz)) as pickup_required,
             o.overtime_min, o.overtime_amount as charged, o.ot_waive_status as waive_status, o.ot_waive_amount as waive_amount,
             (select s.full_name from public.staff s where s.code = o.ot_waive_by) as waive_by,
             (select s.full_name from public.staff s where s.code = o.ot_waive_decided_by) as waive_decided_by,
             private.ot_max(r.price, r.duration_min, o.overtime_min, o.vehicles_needed) as max,
             (select s.full_name from public.change_log l join public.staff s on s.code = l.actor
               where l.tbl = 'orders' and l.row_key = o.code and l.op = 'TRIP_DONE' order by l.id desc limit 1) as by,
             (select l.new_data ->> 'reason' from public.change_log l
               where l.tbl = 'orders' and l.row_key = o.code and l.op = 'WAIVE_OT' order by l.id desc limit 1) as reason
        from public.orders o join public.routes r on r.code = o.route_code
       where o.status in ('Đang chạy', 'Hoàn tất') and o.started_at is not null
         and (o.started_at at time zone 'Asia/Ho_Chi_Minh')::date = d
    ) t), '[]'::jsonb));
end $function$
;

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
                    where o.status = 'Đang chạy' and r.duration_min is not null and not r.no_overtime and o.started_at is not null
                      and now() > o.started_at + make_interval(mins => r.duration_min)),
      'waiting_long', (select count(*) from public.orders where status = 'Chờ điều xe' and created_at < now() - interval '10 minutes'),
      'low_battery', (select count(*) from public.vehicles where status <> 'Ngừng' and battery is not null and battery <= 20)),
    'hours', v_hour, 'sources', v_src, 'routes', v_route, 'ctvs', v_ctv, 'days', v_days);
end $function$
;

