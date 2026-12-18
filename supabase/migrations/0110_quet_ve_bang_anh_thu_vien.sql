-- 0110: quét vé bằng ẢNH THƯ VIỆN (chủ chốt 18/12/2026).
--  * orders.pickup_via_gallery: chuyến nhận bằng ảnh thư viện (ghi cả change_log PICKUP_SCAN_GALLERY)
--  * driver_start(token, gallery): thêm tham số, mặc định false (bản app cũ vẫn chạy)
--  * trip_feed và driver_board trả thêm cờ để bảng tin chuyến (quầy, điều hành) và bảng giám sát chéo (lái xe) tô màu khác
-- Máy chủ không phân biệt được ảnh thật hay ảnh cũ; cờ do app gửi, dùng để đối soát, không phải bảo mật tuyệt đối.

alter table public.orders add column if not exists pickup_via_gallery boolean not null default false;
grant select (pickup_via_gallery) on public.orders to authenticated;

drop function if exists private.start_trip(text, text, boolean, text);
CREATE OR REPLACE FUNCTION private.start_trip(p_code text, p_driver text, p_scanned boolean, p_op text DEFAULT NULL::text, p_gallery boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  d  date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  ds public.driver_status%rowtype;
  o  public.orders%rowtype;
  v  public.vehicles%rowtype;
begin
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));
  select * into ds from public.driver_status where day = d and staff_code = p_driver for update;
  if not found or ds.state = 'tan_ca' then raise exception 'Bạn chưa Vào ca hôm nay. Vào ca và nhận xe trước khi nhận chuyến'; end if;
  if ds.state in ('toi_luot', 'dang_chay') then raise exception 'Bạn đang chở khách, xong chuyến mới nhận chuyến mới'; end if;
  if ds.state = 'tam_nghi' then raise exception 'Bạn đang nghỉ. Bấm "Sẵn sàng" trước khi nhận chuyến'; end if;
  if ds.car_code is null then raise exception 'Chưa nhận xe. Nhận xe (kiểm xe) trước khi nhận chuyến'; end if;

  select * into o from public.orders where code = p_code for update;
  if not found then raise exception 'Không tìm thấy vé %', p_code; end if;
  if o.status <> 'Chờ điều xe' then raise exception 'Vé % đã %, không nhận được', o.code, lower(o.status); end if;
  if coalesce(o.driver_codes, '') <> '' then raise exception 'Vé % đã có xe khác nhận', o.code; end if;

  select * into v from public.vehicles where code = ds.car_code for update;
  if v.status in ('Bảo trì', 'Ngừng', 'Đang chạy', 'Đang sạc') then
    raise exception 'Xe % %, không nhận chuyến được', v.code,
      case v.status when 'Đang chạy' then 'đang chở khách' when 'Bảo trì' then 'đang bảo trì'
                    when 'Đang sạc' then 'đang sạc (nhận lại xe, kiểm xe trước)' else 'đã ngừng chạy' end;
  end if;

  perform set_config('app.queue_sys', '1', true);
  update public.orders
     set status = 'Đang chạy', driver_codes = p_driver, vehicle_codes = ds.car_code, started_at = now(),
         pickup_scanned_at = case when p_scanned then now() end,
         pickup_via_gallery = (p_scanned and coalesce(p_gallery, false))
   where code = p_code;
  update public.driver_status set state = 'dang_chay', order_code = p_code, assigned_at = now() where day = d and staff_code = p_driver;
  update public.vehicles set status = 'Đang chạy', location = 'Đang chạy tuyến (' || p_code || ')', updated_at = now()
   where code = ds.car_code;
  perform set_config('app.queue_sys', '0', true);

  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'orders', p_code,
          coalesce(p_op, case when p_scanned then (case when coalesce(p_gallery, false) then 'PICKUP_SCAN_GALLERY' else 'PICKUP_SCAN' end) else 'PICKUP_NO_SCAN' end),
          jsonb_build_object('car', ds.car_code, 'driver', p_driver));
  return jsonb_build_object('order_code', p_code, 'car', ds.car_code);
end $function$
;
revoke all on function private.start_trip(text, text, boolean, text, boolean) from public, anon, authenticated;

drop function if exists public.driver_start(uuid);
create or replace function public.driver_start(p_token uuid, p_gallery boolean default false) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me text := public.my_code(); c text;
begin
  perform private.assert_perm('queue.self');
  if me is null then raise exception 'Tài khoản chưa gắn với nhân sự'; end if;
  if p_token is null then raise exception 'Quét mã QR trên vé của khách'; end if;
  select code into c from public.orders where public_token = p_token;
  if c is null then raise exception 'Mã này không phải vé của công ty'; end if;
  return private.start_trip(c, me, true, null, coalesce(p_gallery, false));
end $$;
revoke execute on function public.driver_start(uuid, boolean) from public, anon;
grant execute on function public.driver_start(uuid, boolean) to authenticated;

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
           'route_name', r.name, 'duration_min', r.duration_min, 'guests', o.guests, 'started_at', o.started_at,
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
