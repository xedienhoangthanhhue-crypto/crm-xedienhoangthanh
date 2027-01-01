-- Bảng "Đội xe sẵn sàng tại bến" (chủ yêu cầu 01/01/2027): số xe kèm tên lái xe, và cho biết xe hôm nay có hoạt động không.
-- Giống 0123, chỉ đổi phần fleet. Thêm khoá mới, không bỏ khoá cũ nên bản web đang chạy vẫn dùng được.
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
      -- xe đang chạy: lái xe của chuyến; còn lại: người nhận xe hôm nay (0139)
      'driver', coalesce(run.names, ds.full_name, v.driver_name, ''),
      'driver_state', ds.state,
      'worked_today', ds.state is not null or run.names is not null or v.status = 'Đang chạy' or exists (
        select 1 from public.orders o
         where o.started_at >= (d::timestamp at time zone 'Asia/Ho_Chi_Minh')
           and v.code = any (string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ',')))
    ) order by v.code), '[]'::jsonb)
    into fleet
    from public.vehicles v
    left join lateral (
      select s.full_name, q.state from public.driver_status q join public.staff s on s.code = q.staff_code
       where q.day = d and q.car_code = v.code
       order by (q.state = 'tan_ca'), q.updated_at desc limit 1
    ) ds on true
    left join lateral (
      select string_agg(s.full_name, ', ' order by s.code) as names
        from public.orders o join public.staff s
          on s.code = any (string_to_array(replace(coalesce(o.driver_codes, ''), ' ', ''), ','))
       where o.status = 'Đang chạy' and v.code = any (string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ','))
    ) run on true
   where v.status <> 'Ngừng';

  return jsonb_build_object('now', now(), 'waiting', waiting, 'active', active, 'ready', ready, 'fleet', fleet, 'ready_drivers', rdrivers);
end $function$;
revoke execute on function public.dispatch_board() from public, anon;
grant execute on function public.dispatch_board() to authenticated;
