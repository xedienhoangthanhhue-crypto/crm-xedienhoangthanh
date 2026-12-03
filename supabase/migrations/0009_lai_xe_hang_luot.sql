-- M05 Lái xe & Hàng lượt: nhận xe, điểm danh lượt (máy chủ kiểm ≤ 250 m), đón khách, trả khách (bắt buộc ảnh),
-- tạm nghỉ / tan ca, sắp xếp hàng. Mọi bước là RPC, giờ + số chuyến + thứ tự hàng do MÁY CHỦ ghi.
-- Tương thích ngược (AGENTS 23): policy/trigger ghi trực tiếp driver_status của legacy GIỮ NGUYÊN; sẽ gỡ ở bước cắt chuyển.

-- ---------- Bãi xe Thái Hòa (cài đặt, đổi được ở M13) ----------
insert into public.app_settings (key, value) values
  ('depot_lat', '16.4693'), ('depot_lng', '107.5777'), ('depot_radius_m', '250')
on conflict (key) do nothing;

-- ---------- Khoảng cách 2 điểm (mét), Haversine ----------
create or replace function private.distance_m(lat1 double precision, lng1 double precision,
                                              lat2 double precision, lng2 double precision)
returns double precision language sql immutable set search_path = '' as $$
  select 2 * 6371000 * asin(sqrt(
    power(sin(radians(lat2 - lat1) / 2), 2)
    + cos(radians(lat1)) * cos(radians(lat2)) * power(sin(radians(lng2 - lng1) / 2), 2)))
$$;

-- ---------- Nhật ký thao tác hàng lượt (change_log, chỉ RPC ghi được) ----------
create or replace function private.queue_audit(p_staff text, p_op text, p_data jsonb)
returns void language sql security definer set search_path = '' as $$
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'driver_status', p_staff, p_op, p_data)
$$;
revoke execute on function private.queue_audit(text, text, jsonb) from public, anon, authenticated;

-- ---------- driver_take_car: nhận xe (kiểm xe + % pin) ----------
create or replace function public.driver_take_car(
  p_car text, p_battery int, p_checks jsonb, p_reason text default null
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me    text := public.my_code();
  d     date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  ds    public.driver_status%rowtype;
  v     public.vehicles%rowtype;
  k     text;
  miss  text[] := '{}';
  labels constant jsonb := '{"tires":"lốp","lights":"đèn - xi nhan - còi","brakes":"phanh","mirrors":"gương","seats":"ghế và sàn"}';
  changed boolean; has_row boolean;
begin
  perform private.assert_perm('queue.self');
  if me is null then raise exception 'Tài khoản chưa gắn với nhân sự'; end if;
  if p_battery is null or p_battery < 0 or p_battery > 100 then raise exception 'Nhập %% pin còn lại của xe (0–100)'; end if;
  foreach k in array array['tires', 'lights', 'brakes', 'mirrors', 'seats'] loop
    if coalesce(p_checks ->> k, '') <> 'true' then miss := miss || (labels ->> k); end if;
  end loop;
  if array_length(miss, 1) > 0 then
    raise exception 'Chưa kiểm: %. Xe có lỗi thì báo hỏng.', array_to_string(miss, ', ');
  end if;

  select * into v from public.vehicles where code = p_car for update;
  if not found then raise exception 'Không có xe %', p_car; end if;
  if v.status in ('Bảo trì', 'Ngừng') then raise exception 'Xe % đang %, chọn xe khác', p_car, lower(v.status); end if;
  if exists (select 1 from public.driver_status
              where day = d and car_code = p_car and staff_code <> me and state <> 'tan_ca') then
    raise exception 'Xe % đang do lái xe khác giữ hôm nay, chọn xe khác', p_car;
  end if;

  select * into ds from public.driver_status where day = d and staff_code = me for update;
  has_row := found;
  changed := has_row and ds.car_code is not null and ds.car_code <> p_car;
  if has_row and ds.state in ('toi_luot', 'dang_chay') then
    raise exception 'Bạn đang có khách, xong chuyến mới đổi xe';
  end if;
  if changed and coalesce(btrim(p_reason), '') = '' then raise exception 'Chọn lý do đổi xe'; end if;

  perform set_config('app.queue_sys', '1', true);
  if not has_row then
    insert into public.driver_status (day, staff_code, car_code, state) values (d, me, p_car, 'nghi');
  else
    update public.driver_status
       set car_code = p_car,
           state = case when state in ('tan_ca', 'tam_nghi') then 'nghi' else state end,
           queued_at = case when state in ('tan_ca', 'tam_nghi') then null else queued_at end
     where day = d and staff_code = me;
  end if;
  update public.vehicles set battery = p_battery, driver_id = public.my_staff_id(), updated_at = now()
   where code = p_car;
  perform set_config('app.queue_sys', '0', true);

  insert into public.driver_events (staff_code, kind, car_code, ok, data)
  values (me, 'kiem_xe', p_car, true, jsonb_build_object('battery', p_battery, 'checks', p_checks));
  if changed then
    insert into public.driver_events (staff_code, kind, car_code, data)
    values (me, 'doi_xe', p_car, jsonb_build_object('tu_xe', ds.car_code, 'ly_do', btrim(p_reason)));
  end if;
  return jsonb_build_object('car', p_car, 'battery', p_battery, 'changed', changed);
end $$;

-- ---------- driver_checkin: điểm danh lượt. MÁY CHỦ kiểm khoảng cách tới bãi ----------
create or replace function public.driver_checkin(
  p_lat double precision, p_lng double precision, p_accuracy double precision default null
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me   text := public.my_code();
  d    date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  ds   public.driver_status%rowtype;
  lat0 double precision; lng0 double precision; rad double precision;
  dist double precision; acc double precision := coalesce(p_accuracy, 0);
begin
  perform private.assert_perm('queue.self');
  if p_lat is null or p_lng is null or p_lat not between -90 and 90 or p_lng not between -180 and 180 then
    raise exception 'Không lấy được vị trí — bật GPS và cho phép dùng vị trí';
  end if;
  select value::double precision into lat0 from public.app_settings where key = 'depot_lat';
  select value::double precision into lng0 from public.app_settings where key = 'depot_lng';
  select coalesce(value::double precision, 250) into rad from public.app_settings where key = 'depot_radius_m';
  dist := private.distance_m(p_lat, p_lng, lat0, lng0);
  -- đủ gần, hoặc GPS kém nhưng vẫn có thể ở trong bán kính (sai số ≤ 100 m)
  if not (dist <= rad or (acc <= 100 and dist - acc <= rad)) then
    raise exception 'Bạn đang cách bãi Thái Hòa % m — về tới bãi rồi điểm danh lượt', round(dist);
  end if;

  select * into ds from public.driver_status where day = d and staff_code = me for update;
  if not found or ds.car_code is null then raise exception 'Bạn chưa nhận xe hôm nay'; end if;
  if ds.state in ('toi_luot', 'dang_chay') then raise exception 'Bạn đang có khách, xong chuyến mới vào hàng'; end if;
  if ds.state = 'tan_ca' then raise exception 'Bạn đã tan ca, bấm Quay lại ca trước'; end if;
  if ds.state = 'cho' then return jsonb_build_object('already', true); end if;
  if exists (select 1 from public.vehicles where code = ds.car_code and status in ('Bảo trì', 'Ngừng')) then
    raise exception 'Xe % đang bảo trì / ngừng chạy', ds.car_code;
  end if;

  perform pg_advisory_xact_lock(hashtext('queue_dispatch'));
  perform set_config('app.queue_sys', '1', true);
  update public.driver_status set state = 'cho', order_code = null, assigned_at = null, queued_at = clock_timestamp()
   where day = d and staff_code = me;
  update public.vehicles set status = 'Sẵn sàng', location = 'Sau Điện Thái Hòa', updated_at = now()
   where code = ds.car_code and status <> 'Đang chạy';
  perform set_config('app.queue_sys', '0', true);
  perform public.queue_dispatch();
  return jsonb_build_object('already', false);
end $$;

-- ---------- driver_pickup: ĐÃ ĐÓN KHÁCH (giờ bắt đầu = giờ máy chủ) ----------
create or replace function public.driver_pickup() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me text := public.my_code();
  d  date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  ds public.driver_status%rowtype;
begin
  perform private.assert_perm('queue.self');
  select * into ds from public.driver_status where day = d and staff_code = me for update;
  if not found or ds.state <> 'toi_luot' or ds.order_code is null then
    raise exception 'Chưa tới lượt của bạn';
  end if;
  update public.orders set status = 'Đang chạy', started_at = coalesce(started_at, now())
   where code = ds.order_code and status = 'Chờ điều xe';
  perform set_config('app.queue_sys', '1', true);
  update public.driver_status set state = 'dang_chay' where day = d and staff_code = me;
  update public.vehicles set status = 'Đang chạy', location = 'Đang chạy tuyến (' || ds.order_code || ')', updated_at = now()
   where code = ds.car_code;
  perform set_config('app.queue_sys', '0', true);
  return jsonb_build_object('order_code', ds.order_code);
end $$;

-- ---------- driver_dropoff: ĐÃ TRẢ KHÁCH. Bắt buộc đã có ảnh của chính lái xe này ----------
create or replace function public.driver_dropoff() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me      text := public.my_code();
  d       date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  ds      public.driver_status%rowtype;
  o       public.orders%rowtype;
  busy    boolean;
  new_trips int;
  was     text;
  other   text;
  hhmm    text := to_char(now() at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI');
  finished boolean;
begin
  perform private.assert_perm('queue.self');
  select * into ds from public.driver_status where day = d and staff_code = me for update;
  if not found or ds.state <> 'dang_chay' or ds.order_code is null then
    raise exception 'Bạn chưa có chuyến đang chạy';
  end if;
  perform pg_advisory_xact_lock(hashtext('order:' || ds.order_code));
  select * into o from public.orders where code = ds.order_code for update;
  if position('_' || me || '_' in coalesce(o.dropoff_photos, '')) = 0 then
    raise exception 'Chụp ảnh khách xuống xe trước khi báo đã trả khách';
  end if;

  select exists (select 1 from public.orders
                  where status = 'Chờ điều xe' and driver_codes is null and created_at > now() - interval '1 day')
    into busy;                                              -- đông khách: về là đón, khỏi điểm danh lại
  new_trips := ds.trips + 1;
  was := o.status;

  perform set_config('app.queue_sys', '1', true);
  update public.driver_status
     set state = case when busy then 'cho' else 'nghi' end, order_code = null, assigned_at = null, trips = new_trips,
         queued_at = case when busy then clock_timestamp() else queued_at end
   where day = d and staff_code = me;
  update public.vehicles set status = 'Sẵn sàng', location = 'Đang về bãi · trả khách ' || hhmm, updated_at = now()
   where code = ds.car_code;
  -- xe ghi trên đơn mà lái xe khác không còn giữ → nhả
  foreach other in array coalesce(string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ','), '{}') loop
    continue when other = '' or other = ds.car_code;
    if not exists (select 1 from public.driver_status
                    where day = d and car_code = other and staff_code <> me and state in ('toi_luot', 'dang_chay')) then
      update public.vehicles set status = 'Sẵn sàng', location = 'Đang về bãi · trả khách ' || hhmm, updated_at = now()
       where code = other and status = 'Đang chạy';
    end if;
  end loop;
  perform set_config('app.queue_sys', '0', true);

  -- xe CUỐI CÙNG của đoàn trả khách → máy chủ hoàn tất đơn (bù giờ + hoa hồng do orders_guard tính)
  if not exists (select 1 from public.driver_status
                  where day = d and order_code = o.code and state in ('toi_luot', 'dang_chay') and staff_code <> me) then
    update public.orders set status = 'Hoàn tất' where code = o.code and status = 'Đang chạy';
  end if;
  if busy then perform public.queue_dispatch(); end if;
  select * into o from public.orders where code = o.code;
  finished := was = 'Đang chạy' and o.status = 'Hoàn tất';
  return jsonb_build_object('busy', busy, 'trips', new_trips, 'finished', finished,
                            'overtime_min', o.overtime_min, 'overtime_amount', o.overtime_amount);
end $$;

-- ---------- driver_set_state: tạm nghỉ / tan ca / quay lại ----------
create or replace function public.driver_set_state(p_state text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me text := public.my_code();
  d  date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  ds public.driver_status%rowtype;
  new_car text;
begin
  perform private.assert_perm('queue.self');
  if p_state not in ('tam_nghi', 'tan_ca', 'nghi') then raise exception 'Trạng thái không hợp lệ'; end if;
  select * into ds from public.driver_status where day = d and staff_code = me for update;
  if not found then raise exception 'Bạn chưa vào ca hôm nay'; end if;
  if ds.state in ('toi_luot', 'dang_chay') then raise exception 'Bạn đang có khách, xong chuyến mới nghỉ'; end if;

  new_car := ds.car_code;
  perform set_config('app.queue_sys', '1', true);
  if p_state = 'nghi' and ds.state = 'tan_ca' and new_car is not null and exists (
       select 1 from public.driver_status where day = d and car_code = new_car and staff_code <> me and state <> 'tan_ca') then
    new_car := null;                                        -- xe đã có người khác nhận → nhận xe lại
  end if;
  update public.driver_status set state = p_state, car_code = new_car, order_code = null, assigned_at = null
   where day = d and staff_code = me;
  if p_state = 'tan_ca' and ds.car_code is not null then
    update public.vehicles set status = 'Đang sạc', location = 'Bãi sạc (tan ca)', driver_id = null, updated_at = now()
     where code = ds.car_code and status <> 'Đang chạy';
  end if;
  perform set_config('app.queue_sys', '0', true);
  return jsonb_build_object('state', p_state, 'car_lost', ds.car_code is not null and new_car is null);
end $$;

-- ---------- queue_reorder: tổ trưởng / quầy / điều hành đẩy người lên hoặc xuống 1 bậc ----------
create or replace function public.queue_reorder(p_staff text, p_dir text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  d date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  a public.driver_status%rowtype; b public.driver_status%rowtype;
begin
  perform private.assert_perm('queue.reorder');
  if p_dir not in ('up', 'down') then raise exception 'Hướng sắp xếp không hợp lệ'; end if;
  perform pg_advisory_xact_lock(hashtext('queue_dispatch'));
  select * into a from public.driver_status where day = d and staff_code = p_staff and state = 'cho' for update;
  if not found then raise exception '% không còn trong hàng chờ', p_staff; end if;
  if p_dir = 'up' then
    select * into b from public.driver_status where day = d and state = 'cho' and queued_at < a.queued_at
     order by queued_at desc limit 1 for update;
  else
    select * into b from public.driver_status where day = d and state = 'cho' and queued_at > a.queued_at
     order by queued_at asc limit 1 for update;
  end if;
  if not found then return; end if;                         -- đã ở đầu / cuối hàng
  perform set_config('app.queue_sys', '1', true);
  update public.driver_status set queued_at = b.queued_at where day = d and staff_code = a.staff_code;
  update public.driver_status set queued_at = a.queued_at where day = d and staff_code = b.staff_code;
  perform set_config('app.queue_sys', '0', true);
  perform private.queue_audit(p_staff, 'REORDER', jsonb_build_object('dir', p_dir, 'swap_with', b.staff_code));
end $$;

-- ---------- driver_home: 1 lần gọi cho cả màn lái xe và bảng hàng (4G) ----------
-- Không trả SĐT khách. Đơn của tôi chỉ gồm gói, số khách, điểm đón, thời lượng.
create or replace function public.driver_home() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  me text := public.my_code();
  d  date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  mine public.driver_status%rowtype;
  rows jsonb; cars jsonb; ord jsonb; waiting int;
begin
  if not (private.has_perm('queue.self') or private.has_perm('queue.reorder')) then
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
   where v.status not in ('Bảo trì', 'Ngừng')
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

  select count(*)::int into waiting from public.orders
   where status = 'Chờ điều xe' and driver_codes is null and created_at > now() - interval '1 day';

  return jsonb_build_object(
    'me', case when mine.staff_code is null then null else to_jsonb(mine) end,
    'my_code', me, 'rows', rows, 'cars', cars, 'order', ord, 'waiting', waiting, 'now', now());
end $$;

revoke execute on function public.driver_take_car(text, int, jsonb, text), public.driver_checkin(double precision, double precision, double precision),
  public.driver_pickup(), public.driver_dropoff(), public.driver_set_state(text), public.queue_reorder(text, text),
  public.driver_home() from public, anon;
revoke execute on function private.distance_m(double precision, double precision, double precision, double precision)
  from public, anon, authenticated;
grant execute on function public.driver_take_car(text, int, jsonb, text), public.driver_checkin(double precision, double precision, double precision),
  public.driver_pickup(), public.driver_dropoff(), public.driver_set_state(text), public.queue_reorder(text, text),
  public.driver_home() to authenticated;

-- ---------- driver_pass: NHƯỜNG LƯỢT (tự mình) / CHUYỂN LƯỢT (người khác vắng). Bọc queue_pass có kiểm quyền ----------
create or replace function public.driver_pass(p_staff text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare me text := public.my_code(); target text := coalesce(p_staff, public.my_code());
begin
  if target = me then perform private.assert_perm('queue.self');
  else perform private.assert_perm('queue.pass_other');
  end if;
  perform public.queue_pass(target);
  perform private.queue_audit(target, 'PASS', jsonb_build_object('by', me));
end $$;
revoke execute on function public.driver_pass(text) from public, anon;
grant execute on function public.driver_pass(text) to authenticated;
