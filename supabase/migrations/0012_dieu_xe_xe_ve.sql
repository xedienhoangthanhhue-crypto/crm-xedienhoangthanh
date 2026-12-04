-- M07 (đợt 1): Điều xe — bảng điều xe, giao xe tay, XE VỀ (hoàn tất chuyến), tiền lái xe thu dọc đường.
-- Mọi số tiền do máy chủ tính (AGENTS 16-19); khoá advisory theo đơn / xe (AGENTS 21).
-- Tương thích ngược: chỉ thêm hàm; bản legacy vẫn ghi thẳng bảng như cũ.

-- ---------- dispatch_board: 1 lần gọi cho cả màn Điều xe (không trả SĐT khách — AGENTS 13) ----------
create or replace function public.dispatch_board() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  d date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  waiting jsonb; active jsonb; ready jsonb; fleet jsonb;
begin
  if not (private.has_perm('dispatch.assign') or private.has_perm('dispatch.complete') or private.has_perm('ticket.view')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
      'code', o.code, 'customer', o.customer_name, 'guests', o.guests, 'vehicles', o.vehicles_needed,
      'route_code', o.route_code, 'route_name', r.name, 'pickup', o.pickup, 'source', o.source,
      'created_at', o.created_at, 'in_queue', o.driver_codes is not null
    ) order by o.created_at, o.code), '[]'::jsonb)
    into waiting
    from public.orders o join public.routes r on r.code = o.route_code
   where o.status = 'Chờ điều xe';

  select coalesce(jsonb_agg(jsonb_build_object(
      'code', o.code, 'customer', o.customer_name, 'guests', o.guests, 'vehicles', o.vehicles_needed,
      'route_code', o.route_code, 'route_name', r.name, 'duration_min', r.duration_min, 'price', r.price,
      'cars', o.vehicle_codes, 'started_at', o.started_at, 'created_at', o.created_at,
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

  select coalesce(jsonb_agg(jsonb_build_object(
      'code', v.code, 'status', v.status, 'battery', v.battery, 'location', v.location,
      'driver', coalesce(v.driver_name, '')
    ) order by v.code), '[]'::jsonb)
    into fleet
    from public.vehicles v where v.status <> 'Ngừng';

  return jsonb_build_object('now', now(), 'waiting', waiting, 'active', active, 'ready', ready, 'fleet', fleet);
end $$;

-- ---------- assign_cars: giao xe tay cho đơn đang chờ ----------
create or replace function public.assign_cars(p_code text, p_cars text[]) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  d    date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  cars text[];
  car  text;
  o    public.orders%rowtype;
  v    public.vehicles%rowtype;
  holder text;
begin
  perform private.assert_perm('dispatch.assign');
  cars := coalesce(array(select distinct trim(c) from unnest(coalesce(p_cars, '{}')) c where trim(c) <> '' order by 1), '{}');
  if coalesce(array_length(cars, 1), 0) = 0 then raise exception 'Chọn xe để giao'; end if;

  perform pg_advisory_xact_lock(hashtext('queue_dispatch'));
  foreach car in array cars loop                         -- khoá theo thứ tự mã xe: tránh khoá chéo giữa 2 quầy
    perform pg_advisory_xact_lock(hashtext('car:' || car));
  end loop;
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));

  select * into o from public.orders where code = p_code for update;
  if not found then raise exception 'Không tìm thấy đơn %', p_code; end if;
  if o.status <> 'Chờ điều xe' then raise exception 'Đơn % không còn chờ điều xe', p_code; end if;
  if o.driver_codes is not null then
    raise exception 'Đơn % đã giao cho hàng lượt lái xe, không giao tay được', p_code;
  end if;
  if array_length(cars, 1) <> o.vehicles_needed then
    raise exception 'Đoàn này cần % xe, chọn đủ % xe khác nhau', o.vehicles_needed, o.vehicles_needed;
  end if;

  foreach car in array cars loop
    select * into v from public.vehicles where code = car for update;
    if not found then raise exception 'Không có xe %', car; end if;
    if v.status = 'Đang chạy' then raise exception 'Xe % vừa được giao cho đơn khác, chọn xe khác', car; end if;
    if v.status <> 'Sẵn sàng' then raise exception 'Xe % đang % — không giao được', car, lower(v.status); end if;
    select s.full_name into holder from public.driver_status x join public.staff s on s.code = x.staff_code
     where x.day = d and x.car_code = car and x.state in ('cho', 'toi_luot', 'dang_chay') limit 1;
    if holder is not null then raise exception 'Xe % đang do % giữ trong hàng lượt', car, holder; end if;
  end loop;

  perform set_config('app.queue_sys', '1', true);
  update public.vehicles set status = 'Đang chạy', location = 'Đang chạy tuyến (' || p_code || ')', updated_at = now()
   where code = any (cars);
  perform set_config('app.queue_sys', '0', true);
  update public.orders set status = 'Đang chạy', vehicle_codes = array_to_string(cars, ', '), started_at = now()
   where code = p_code;
  return jsonb_build_object('code', p_code, 'cars', array_to_string(cars, ', '));
end $$;

-- ---------- trip_preview: số liệu cho hộp "khách đi quá giờ" (máy chủ tính, client chỉ hiển thị) ----------
create or replace function public.trip_preview(p_code text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  o public.orders%rowtype; r public.routes%rowtype;
  used int := 0; otmin int := 0; maxot int := 0; odd boolean := false; why text := '';
  today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  if not (private.has_perm('dispatch.complete') or private.has_perm('ticket.view')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  select * into o from public.orders where code = p_code;
  if not found then raise exception 'Không tìm thấy đơn %', p_code; end if;
  select * into r from public.routes where code = o.route_code;
  if r.duration_min is not null and r.duration_min > 0 and o.started_at is not null then
    used  := ceil(extract(epoch from now() - o.started_at) / 60)::int;
    otmin := greatest(0, used - r.duration_min);
    maxot := (ceil(r.price::numeric / r.duration_min * otmin * o.vehicles_needed / 1000) * 1000)::int;
  end if;
  if otmin > 0 then
    if o.started_at is not null and (o.started_at at time zone 'Asia/Ho_Chi_Minh')::date < today then
      odd := true; why := 'Đơn từ ngày ' || to_char(o.started_at at time zone 'Asia/Ho_Chi_Minh', 'DD/MM/YYYY');
    elsif otmin > 180 then
      odd := true; why := 'Quá giờ bất thường (hơn 3 tiếng)';
    end if;
  end if;
  return jsonb_build_object('status', o.status, 'planned', r.duration_min, 'used', used, 'overtime_min', otmin,
                            'max_amount', maxot, 'suggest', case when odd then 0 else maxot end,
                            'odd', odd, 'warn', why, 'vehicles', o.vehicles_needed,
                            'per_min', case when r.duration_min > 0 then round(r.price::numeric / r.duration_min) else null end,
                            'can_waive', private.has_perm('dispatch.overtime_waive'));
end $$;

-- ---------- complete_trip: XE VỀ ----------
-- Bù giờ: máy chủ tính trần; quầy chỉ giảm/miễn (cần quyền dispatch.overtime_waive + lý do),
-- trừ đơn "quên bấm" (ngày trước / quá 3 giờ) được ghi 0đ kèm lý do.
-- Chỉ trả lái xe về nghỉ khi họ vẫn đang ở ĐÚNG đơn này; chỉ nhả xe không còn chạy đơn khác.
create or replace function public.complete_trip(p_code text, p_overtime int default null, p_reason text default null)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  hhmm  text := to_char(now() at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI');
  o     public.orders%rowtype;
  r     public.routes%rowtype;
  used  int := 0; otmin int := 0; maxot int := 0; chosen int; odd boolean := false;
  car   text;
  commission int := 0;
  res   public.orders%rowtype;
begin
  perform private.assert_perm('dispatch.complete');
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));
  select * into o from public.orders where code = p_code for update;
  if not found then raise exception 'Không tìm thấy đơn %', p_code; end if;
  if o.status <> 'Đang chạy' then raise exception 'Đơn % không còn ở trạng thái Đang chạy', p_code; end if;

  select * into r from public.routes where code = o.route_code;
  if r.duration_min is not null and r.duration_min > 0 and o.started_at is not null then
    used  := ceil(extract(epoch from now() - o.started_at) / 60)::int;
    otmin := greatest(0, used - r.duration_min);
    maxot := (ceil(r.price::numeric / r.duration_min * otmin * o.vehicles_needed / 1000) * 1000)::int;
    odd := otmin > 0 and ((o.started_at at time zone 'Asia/Ho_Chi_Minh')::date < today or otmin > 180);
  end if;

  chosen := least(greatest(coalesce(p_overtime, maxot), 0), maxot);   -- quầy nhập quá trần → máy chủ kẹp
  if chosen < maxot then
    if length(trim(coalesce(p_reason, ''))) < 3 then raise exception 'Giảm hoặc miễn bù giờ phải ghi lý do'; end if;
    if not (odd and chosen = 0) then perform private.assert_perm('dispatch.overtime_waive'); end if;
  end if;

  if coalesce(o.ctv_code, '') <> '' then
    select o.vehicles_needed * coalesce(commission_per_car, 0) into commission from public.staff where code = o.ctv_code;
  end if;

  perform set_config('app.queue_sys', '1', true);
  -- nhả xe của đơn này, trừ xe đang chạy đơn khác / đang được lái xe giữ cho chuyến khác
  foreach car in array coalesce(string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ','), '{}') loop
    continue when car = '';
    if not exists (select 1 from public.orders x
                    where x.code <> p_code and x.status = 'Đang chạy'
                      and car = any (string_to_array(replace(coalesce(x.vehicle_codes, ''), ' ', ''), ',')))
       and not exists (select 1 from public.driver_status q
                        where q.car_code = car and q.state in ('toi_luot', 'dang_chay') and q.order_code <> p_code) then
      update public.vehicles set status = 'Sẵn sàng', location = 'Đang về bãi · xe về ' || hhmm, updated_at = now()
       where code = car and status = 'Đang chạy';
    end if;
  end loop;
  -- lái xe vẫn đang ở đúng đơn này → về nghỉ (không đá mất lượt mới đã nhận)
  update public.driver_status
     set state = 'nghi', order_code = null, assigned_at = null,
         trips = trips + case when state = 'dang_chay' then 1 else 0 end
   where order_code = p_code and state in ('toi_luot', 'dang_chay');
  perform set_config('app.queue_sys', '0', true);

  update public.orders
     set status = 'Hoàn tất', ended_at = now(), overtime_min = otmin, overtime_amount = chosen,
         amount = (amount - overtime_amount) + chosen,
         reconciled = case when chosen > 0 then false else reconciled end,
         ctv_commission = commission
   where code = p_code;

  if chosen < maxot then
    insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
    values (public.my_code(), public.my_role()::text, 'orders', p_code, 'WAIVE_OT',
            jsonb_build_object('max', maxot, 'charged', chosen, 'reason', trim(p_reason)));
  end if;

  select * into res from public.orders where code = p_code;
  return jsonb_build_object('code', p_code, 'overtime_min', res.overtime_min, 'overtime_amount', res.overtime_amount,
                            'amount', res.amount, 'max_amount', maxot);
end $$;

-- ---------- Tiền lái xe thu dọc đường, quầy chưa nhận ----------
create or replace function public.road_cash_pending() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not (private.has_perm('finance.mark_paid') or private.has_perm('ticket.view')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
        'code', o.code, 'amount', o.amount, 'guests', o.guests, 'route_name', r.name, 'status', o.status,
        'created_at', o.created_at, 'driver', (select string_agg(s.full_name, ', ') from public.staff s
          where s.code = any (string_to_array(replace(coalesce(o.driver_codes, ''), ' ', ''), ',')))
      ) order by o.created_at)
      from public.orders o join public.routes r on r.code = o.route_code
     where o.payment_method = 'Tiền mặt (lái xe thu)' and not o.paid and o.status <> 'Hủy'), '[]'::jsonb);
end $$;

create or replace function public.road_cash_received(p_code text) returns void
language plpgsql security definer set search_path = '' as $$
declare o public.orders%rowtype;
begin
  perform private.assert_perm('finance.mark_paid');
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));
  select * into o from public.orders where code = p_code for update;
  if not found then raise exception 'Không tìm thấy đơn %', p_code; end if;
  if o.payment_method is distinct from 'Tiền mặt (lái xe thu)' then
    raise exception 'Đơn % không phải khách dọc đường lái xe thu tiền', p_code;
  end if;
  if o.paid then raise exception 'Đơn % đã nhận tiền rồi', p_code; end if;
  if o.status = 'Hủy' then raise exception 'Đơn % đã hủy', p_code; end if;
  update public.orders set paid = true where code = p_code;
end $$;

revoke execute on function public.dispatch_board(), public.assign_cars(text, text[]), public.trip_preview(text),
  public.complete_trip(text, int, text), public.road_cash_pending(), public.road_cash_received(text)
  from public, anon;
grant execute on function public.dispatch_board(), public.assign_cars(text, text[]), public.trip_preview(text),
  public.complete_trip(text, int, text), public.road_cash_pending(), public.road_cash_received(text)
  to authenticated;
