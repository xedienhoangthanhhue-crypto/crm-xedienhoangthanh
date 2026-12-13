-- 0067: ba quyền CHỈ XEM (chủ chốt 13/12/2026): bác Sử xem Điều xe, Hàng lượt, Hàng chờ, Đội xe mà không thao tác được.
-- Quyền xem tách khỏi quyền thao tác. Không vai trò nào có sẵn, chỉ Giám đốc; gán cho từng người bằng quyền riêng.
-- Mọi RPC GHI vẫn kiểm quyền thao tác như cũ (dispatch.assign, waitlist.manage, queue.self ...), nên người chỉ có quyền xem không ghi được.

-- permissions:begin
insert into public.permissions (key, module_key, name, sensitive) values
  ('dispatch.view',  'dieu_xe',  'Chỉ xem màn Điều xe (không thao tác)', false),
  ('waitlist.view',  'ban_ve',   'Chỉ xem Hàng chờ đăng ký (không thao tác)', false),
  ('queue.view',     'hang_luot','Chỉ xem Hàng lượt của lái xe (không thao tác)', false)
on conflict (key) do nothing;
-- permissions:end
insert into public.role_permissions (role_key, perm_key) values
  ('giam_doc', 'dispatch.view'), ('giam_doc', 'waitlist.view'), ('giam_doc', 'queue.view')
on conflict do nothing;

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
   where o.status = 'Chờ điều xe';

  select coalesce(jsonb_agg(jsonb_build_object(
      'code', o.code, 'customer', o.customer_name, 'guests', o.guests, 'vehicles', o.vehicles_needed,
      'route_code', o.route_code, 'route_name', r.name, 'duration_min', r.duration_min, 'price', r.price,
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
      'driver', coalesce(v.driver_name, '')
    ) order by v.code), '[]'::jsonb)
    into fleet
    from public.vehicles v where v.status <> 'Ngừng';

  return jsonb_build_object('now', now(), 'waiting', waiting, 'active', active, 'ready', ready, 'fleet', fleet, 'ready_drivers', rdrivers);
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
      select o.code, r.name as route_name, r.duration_min as planned, o.vehicle_codes as cars,
             (select string_agg(s.full_name, ', ' order by s.code) from public.staff s
               where s.code = any (string_to_array(replace(coalesce(o.driver_codes, ''), ' ', ''), ','))) as drivers,
             o.group_id, o.group_seq, o.group_size, o.guests, o.vehicles_needed as vehicles, o.status, o.started_at, o.dropoff_at, o.ended_at, o.pickup_photo_at, o.dropoff_place, o.pickup_skip_reason,
             o.pickup_scanned_at,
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

CREATE OR REPLACE FUNCTION public.overtime_report(p_day date DEFAULT NULL::date)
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
  return jsonb_build_object('day', d, 'rows', coalesce((
    select jsonb_agg(jsonb_build_object(
        'code', o.code, 'route_name', r.name, 'cars', o.vehicle_codes, 'guests', o.guests, 'vehicles', o.vehicles_needed,
        'counter', o.counter, 'ended_at', o.ended_at, 'overtime_min', o.overtime_min, 'charged', o.overtime_amount,
        'max', private.ot_max(r.price, r.duration_min, o.overtime_min, o.vehicles_needed),
        'by', (select s.full_name from public.change_log l join public.staff s on s.code = l.actor
                where l.tbl = 'orders' and l.row_key = o.code and l.op = 'TRIP_DONE' order by l.id desc limit 1),
        'reason', (select l.new_data ->> 'reason' from public.change_log l
                    where l.tbl = 'orders' and l.row_key = o.code and l.op = 'WAIVE_OT' order by l.id desc limit 1),
        'reconciled', o.reconciled
      ) order by o.ended_at)
      from public.orders o join public.routes r on r.code = o.route_code
     where o.status = 'Hoàn tất' and o.overtime_min > 0
       and (o.ended_at at time zone 'Asia/Ho_Chi_Minh')::date = d), '[]'::jsonb));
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
                              'duration_min', r.duration_min, 'photos', o.dropoff_photos)
      into ord
      from public.orders o left join public.routes r on r.code = o.route_code
     where o.code = mine.order_code;
  end if;

  select coalesce(jsonb_agg(trim(t.p) order by t.n), '[]'::jsonb) into places
    from unnest(string_to_array(coalesce((select value from public.app_settings where key = 'dropoff_places'), ''), '|'))
         with ordinality as t(p, n)
   where trim(t.p) <> '';

  select count(*)::int into waiting from public.orders
   where status = 'Chờ điều xe' and driver_codes is null and created_at > now() - interval '1 day';

  return jsonb_build_object(
    'me', case when mine.staff_code is null then null else to_jsonb(mine) end,
    'my_code', me, 'rows', rows, 'cars', cars, 'order', ord, 'waiting', waiting, 'places', places, 'now', now());
end $function$
;

CREATE OR REPLACE FUNCTION public.driver_waiting()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not (private.has_perm('queue.self') or private.has_perm('queue.reorder') or private.has_perm('queue.view')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  return jsonb_build_object('now', now(), 'rows', coalesce((
    select jsonb_agg(jsonb_build_object(
             'code', o.code, 'customer', o.customer_name, 'guests', o.guests, 'route_name', r.name,
             'pickup', o.pickup, 'created_at', o.created_at, 'phone', private.mask_phone(o.customer_phone),
             'group_seq', o.group_seq, 'group_size', o.group_size) order by o.created_at, o.code)
      from public.orders o join public.routes r on r.code = o.route_code
     where o.status = 'Chờ điều xe' and coalesce(o.driver_codes, '') = '' and o.created_at > now() - interval '1 day'
  ), '[]'::jsonb));
end $function$
;

CREATE OR REPLACE FUNCTION public.driver_events_today()
 RETURNS TABLE(id bigint, at timestamp with time zone, staff_code text, full_name text, kind text, car_code text, ok boolean, data jsonb, status text, order_code text, handled_by text, handled_at timestamp with time zone)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare all_rows boolean;
begin
  if not (private.has_perm('queue.self') or private.has_perm('queue.confirm_swap') or private.has_perm('queue.reorder') or private.has_perm('queue.view')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  all_rows := private.has_perm('queue.confirm_swap') or private.has_perm('queue.reorder') or private.has_perm('queue.view');
  return query
    select e.id, e.at, e.staff_code, s.full_name, e.kind, e.car_code, e.ok, e.data, e.status, e.order_code,
           e.handled_by, e.handled_at
      from public.driver_events e left join public.staff s on s.code = e.staff_code
     where e.day = (now() at time zone 'Asia/Ho_Chi_Minh')::date
       and (all_rows or e.staff_code = public.my_code())
     order by e.at desc;
end $function$
;

CREATE OR REPLACE FUNCTION public.waitlist_list()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_day date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_ready int; v_waiting int; v_held int; v_free int;
begin
  if not (private.has_perm('waitlist.manage') or private.has_perm('waitlist.view')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  update public.waitlist set status = 'het_han', closed_reason = 'Hết ngày'
   where day < v_day and status in ('cho', 'da_goi');
  update public.waitlist set status = 'cho', hold_until = null
   where day = v_day and status = 'da_goi' and hold_until < now() - interval '30 minutes';
  select count(*)::int into v_ready from public.driver_status where day = v_day and state = 'cho' and car_code is not null;
  select count(*)::int into v_waiting from public.orders
   where status = 'Chờ điều xe' and coalesce(driver_codes, '') = '' and created_at > now() - interval '1 day';
  select coalesce(sum(ceil(guests / 7.0)), 0)::int into v_held from public.waitlist
   where day = v_day and status = 'da_goi' and hold_until > now();
  v_free := greatest(0, v_ready - v_waiting - v_held);
  return jsonb_build_object('now', now(), 'free_cars', v_free, 'ready', v_ready, 'rows', coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', w.id, 'seq', w.seq, 'name', w.customer_name, 'phone', coalesce(private.mask_phone(w.phone), ''), 'guests', w.guests,
      'vehicles', ceil(w.guests / 7.0)::int, 'status', w.status, 'created_at', w.created_at, 'called_at', w.called_at,
      'hold_until', w.hold_until, 'note', w.note, 'is_foreign', w.is_foreign) order by w.seq)
      from public.waitlist w where w.day = v_day and w.status in ('cho', 'da_goi')
  ), '[]'::jsonb));
end $function$
;
