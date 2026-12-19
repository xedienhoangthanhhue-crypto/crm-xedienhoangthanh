-- Qua ngày là dọn hàng chờ (chủ chốt 19/12/2026): đơn "Chờ điều xe" của ngày TRƯỚC không còn hiện ở
-- hàng chờ Điều xe, hàng lượt lái xe, tivi, ô "Đang xử lý" của Bán vé. Đơn KHÔNG bị hủy, không đụng tiền,
-- vẫn tìm được ở mục "Tất cả" hoặc lọc theo ngày. "Hôm nay" tính theo giờ Việt Nam (AGENTS 28).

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
      'driver', coalesce(v.driver_name, ''),
      'driver_state', (select q.state from public.driver_status q where q.day = d and q.car_code = v.code limit 1)
    ) order by v.code), '[]'::jsonb)
    into fleet
    from public.vehicles v where v.status <> 'Ngừng';

  return jsonb_build_object('now', now(), 'waiting', waiting, 'active', active, 'ready', ready, 'fleet', fleet, 'ready_drivers', rdrivers);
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
             'group_seq', o.group_seq, 'group_size', o.group_size, 'group_id', o.group_id) order by o.created_at, o.code)
      from public.orders o join public.routes r on r.code = o.route_code
     where o.status = 'Chờ điều xe' and coalesce(o.driver_codes, '') = '' and (o.created_at at time zone 'Asia/Ho_Chi_Minh')::date = (now() at time zone 'Asia/Ho_Chi_Minh')::date
  ), '[]'::jsonb));
end $function$
;


CREATE OR REPLACE FUNCTION public.orders_list(p_filter text DEFAULT 'dang_xu_ly'::text, p_day date DEFAULT NULL::date, p_source text DEFAULT NULL::text, p_ctv text DEFAULT NULL::text, p_q text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_staff bigint := public.my_staff_id();
  q text := nullif(trim(coalesce(p_q, '')), '');
  digits text := regexp_replace(coalesce(p_q, ''), '\D', '', 'g');
  by_phone boolean := false;
  full_phone text;
  v_hits int;
  d date := p_day;
begin
  perform private.assert_perm('ticket.view');
  if p_filter not in ('dang_xu_ly', 'hoan_tat', 'huy', 'tat_ca') then raise exception 'Bộ lọc không hợp lệ'; end if;
  if p_ctv is not null and p_ctv !~ '^[A-Za-z0-9_-]{1,20}$' then raise exception 'Mã CTV không hợp lệ'; end if;

  if q is not null then
    -- tra SĐT: 3 số cuối, hoặc cả số (khách gọi điều hành báo quên đồ); 84… → 0… như mọi nơi khác
    by_phone := q ~ '^[0-9 +.-]+$' and (length(digits) = 3 or length(digits) between 9 and 11);
    if by_phone and length(digits) > 3 then
      full_phone := case when left(digits, 2) = '84' then '0' || substr(digits, 3) else digits end;
    end if;
    delete from private.lookup_hits where at < now() - interval '5 minutes';
    select count(*) into v_hits from private.lookup_hits where staff_id = v_staff and at > now() - interval '1 minute';
    if v_hits >= 60 then raise exception 'Tra quá nhanh, chờ một chút rồi tra lại'; end if;
    insert into private.lookup_hits (staff_id) values (v_staff);
    if by_phone then
      insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
      values (public.my_code(), public.my_role()::text, 'orders', '*', 'PHONE_LOOKUP', jsonb_build_object('kind', case when full_phone is null then 'last3' else 'full' end));
    end if;
  end if;
  -- đang xử lý: không giới hạn ngày (đơn chưa thu từ hôm trước vẫn phải hiện); còn lại mặc định hôm nay; tra cứu: 30 ngày
  if d is null and p_filter <> 'dang_xu_ly' and q is null then d := today; end if;

  return coalesce((
    select jsonb_agg(row_to_json(t)::jsonb order by t.created_at desc) from (
      select o.code, o.created_at, o.status, o.customer_name,
             case when coalesce(o.customer_phone, '') = '' then ''
                  else left(o.customer_phone, 3) || '****' || right(o.customer_phone, 3) end as phone_masked,
             o.guests, o.vehicles_needed as vehicles, o.vehicle_codes as cars,
             (select string_agg(s.full_name, ', ' order by s.code) from public.staff s
               where s.code = any (string_to_array(replace(coalesce(o.driver_codes, ''), ' ', ''), ','))) as drivers,
             o.started_at, o.dropoff_at, o.dropoff_place, r.name as route_name,
             o.amount, o.paid, o.payment_method, o.source, o.ctv_code, o.counter,
             (coalesce(o.dropoff_photos, '') <> '' or coalesce(o.pickup_photos, '') <> '') as has_photo, o.ot_waive_status as waive_status
        from public.orders o join public.routes r on r.code = o.route_code
       where (case p_filter
                when 'dang_xu_ly' then (o.status = 'Chờ điều xe' and (o.created_at at time zone 'Asia/Ho_Chi_Minh')::date = (now() at time zone 'Asia/Ho_Chi_Minh')::date) or o.status = 'Đang chạy' or (not o.paid and o.status <> 'Hủy')
                when 'hoan_tat' then o.status = 'Hoàn tất'
                when 'huy' then o.status = 'Hủy'
                else true end)
         and (d is null or (o.created_at at time zone 'Asia/Ho_Chi_Minh')::date = d)
         and (q is null or o.created_at > now() - interval '30 days')
         and (nullif(p_source, '') is null or o.source = p_source)
         and (nullif(p_ctv, '') is null or o.ctv_code = p_ctv)
         and (q is null
              or (by_phone and full_phone is null and right(coalesce(o.customer_phone, ''), 3) = digits)
              or (by_phone and full_phone is not null and o.customer_phone = full_phone)
              or (not by_phone and (o.code ilike '%' || replace(replace(q, '%', ''), '_', '') || '%'
                                    or o.customer_name ilike '%' || replace(replace(q, '%', ''), '_', '') || '%')))
       order by o.created_at desc
       limit 300
    ) t), '[]'::jsonb);
end $function$
;


CREATE OR REPLACE FUNCTION public.tv_board()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_day date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  return jsonb_build_object(
    'now', now(),
    'ready', (select count(*)::int from public.driver_status where day = v_day and state = 'cho' and car_code is not null),
    'tickets', coalesce((
      select jsonb_agg(jsonb_build_object('last3', right(regexp_replace(coalesce(o.customer_phone, ''), '\D', '', 'g'), 3), 'mask', private.tv_mask(o.customer_phone),
               'created_at', o.created_at, 'guests', o.guests) order by o.created_at, o.code)
        from public.orders o
       where o.status = 'Chờ điều xe' and coalesce(o.driver_codes, '') = '' and (o.created_at at time zone 'Asia/Ho_Chi_Minh')::date = (now() at time zone 'Asia/Ho_Chi_Minh')::date
    ), '[]'::jsonb),
    'waitlist', coalesce((
      select jsonb_agg(jsonb_build_object('seq', w.seq, 'last3', right(w.phone, 3), 'mask', private.tv_mask(w.phone), 'created_at', w.created_at,
               'called', w.status = 'da_goi', 'guests', w.guests, 'foreign', w.is_foreign, 'name', left(coalesce(w.customer_name, ''), 40)) order by w.seq)
        from public.waitlist w where w.day = v_day and w.status in ('cho', 'da_goi')
    ), '[]'::jsonb),
    'returning', coalesce((
      select jsonb_agg(jsonb_build_object('car', v.code, 'location', v.location) order by v.code)
        from public.vehicles v where v.status = 'Sẵn sàng' and v.location like 'Đang về bãi%'
    ), '[]'::jsonb),
    'running', coalesce((
      select jsonb_agg(jsonb_build_object('car', x.car, 'started_at', x.started_at) order by x.started_at)
        from (select v.code as car, min(o.started_at) as started_at
                from public.vehicles v
                left join public.orders o on o.status = 'Đang chạy' and o.vehicle_codes = v.code
               where v.status = 'Đang chạy' group by v.code) x
    ), '[]'::jsonb)
  );
end $function$
;


CREATE OR REPLACE FUNCTION public.queue_waiting_count()
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when my_role() is null then 0 else
    (select count(*)::int from orders
      where status = 'Chờ điều xe' and driver_codes is null and (created_at at time zone 'Asia/Ho_Chi_Minh')::date = (now() at time zone 'Asia/Ho_Chi_Minh')::date) end
$function$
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

   where status = 'Chờ điều xe' and driver_codes is null and (created_at at time zone 'Asia/Ho_Chi_Minh')::date = (now() at time zone 'Asia/Ho_Chi_Minh')::date;



  return jsonb_build_object(

    'me', case when mine.staff_code is null then null else to_jsonb(mine) end,

    'my_code', me, 'rows', rows, 'cars', cars, 'order', ord, 'waiting', waiting, 'places', places, 'now', now());

end $function$
;

