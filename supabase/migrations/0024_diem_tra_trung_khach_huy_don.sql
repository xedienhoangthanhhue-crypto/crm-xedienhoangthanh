-- Ba việc rút ra từ quy trình Zalo (04/12/2026):
--  1. Điểm trả khi lái xe báo ĐÃ TRẢ KHÁCH (thay tin "<tên> trả <điểm> @nhân viên bán vé").
--  2. Cảnh báo trùng khách khi bán vé (cùng SĐT còn đơn hôm nay) — chỉ nhắc, không chặn.
--  3. Đơn bị hủy lúc lái xe đang ra đón: lái xe được báo và về lại ĐÚNG vị trí cũ trong hàng.

alter table public.orders add column if not exists dropoff_place text;
alter table public.driver_status add column if not exists notice text, add column if not exists notice_at timestamptz;
insert into public.app_settings (key, value) values ('dropoff_places', 'Thái Hòa|Chương Đức|Hòa Bình|Kiến Trung') on conflict (key) do nothing;

create or replace function private.orders_dropoff_guard() returns trigger
language plpgsql as $$
begin
  if tg_op = 'UPDATE' then new.public_token := old.public_token; end if;
  if coalesce(current_setting('app.queue_sys', true), '') = '1' then return new; end if;
  if tg_op = 'INSERT' then
    new.dropoff_at := null; new.public_token := gen_random_uuid();
    new.pickup_photos := null; new.pickup_photo_at := null; new.dropoff_place := null;
    new.ot_waive_status := null; new.ot_waive_amount := null; new.ot_waive_reason := null;
    new.ot_waive_by := null; new.ot_waive_decided_by := null; new.ot_waive_decided_at := null;
  else
    new.dropoff_at := old.dropoff_at;
    new.pickup_photos := old.pickup_photos; new.pickup_photo_at := old.pickup_photo_at; new.dropoff_place := old.dropoff_place;
    new.ot_waive_status := old.ot_waive_status; new.ot_waive_amount := old.ot_waive_amount;
    new.ot_waive_reason := old.ot_waive_reason; new.ot_waive_by := old.ot_waive_by;
    new.ot_waive_decided_by := old.ot_waive_decided_by; new.ot_waive_decided_at := old.ot_waive_decided_at;
  end if;
  return new;
end $$;

create or replace function public.driver_home() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  me text := public.my_code();
  d  date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  mine public.driver_status%rowtype;
  rows jsonb; cars jsonb; ord jsonb; waiting int; places jsonb;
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

  select coalesce(jsonb_agg(trim(t.p) order by t.n), '[]'::jsonb) into places
    from unnest(string_to_array(coalesce((select value from public.app_settings where key = 'dropoff_places'), ''), '|'))
         with ordinality as t(p, n)
   where trim(t.p) <> '';

  select count(*)::int into waiting from public.orders
   where status = 'Chờ điều xe' and driver_codes is null and created_at > now() - interval '1 day';

  return jsonb_build_object(
    'me', case when mine.staff_code is null then null else to_jsonb(mine) end,
    'my_code', me, 'rows', rows, 'cars', cars, 'order', ord, 'waiting', waiting, 'places', places, 'now', now());
end $$;

create or replace function public.driver_dropoff(p_place text default null) returns jsonb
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
  place    text := nullif(left(trim(coalesce(p_place, '')), 60), '');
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
  -- điểm trả (khách đôi khi xin trả điểm riêng); đoàn nhiều xe: gộp các điểm khác nhau
  if place is not null then
    perform set_config('app.queue_sys', '1', true);
    update public.orders
       set dropoff_place = case when position(place in coalesce(dropoff_place, '')) > 0 then dropoff_place
                                else concat_ws(' · ', nullif(dropoff_place, ''), place) end
     where code = o.code;
    perform set_config('app.queue_sys', '0', true);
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

create or replace function public.order_cancel(p_code text, p_reason text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  o public.orders%rowtype;
  car text;
  hhmm text := to_char(now() at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI');
begin
  perform private.assert_perm('ticket.cancel');
  if length(trim(coalesce(p_reason, ''))) < 3 then raise exception 'Hủy đơn phải ghi lý do'; end if;
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));
  select * into o from public.orders where code = p_code for update;
  if not found then raise exception 'Không tìm thấy đơn %', p_code; end if;
  if o.status = 'Hủy' then raise exception 'Đơn % đã hủy rồi', p_code; end if;
  if o.status = 'Hoàn tất' then raise exception 'Đơn % đã hoàn tất, không hủy được', p_code; end if;
  if o.status <> 'Chờ điều xe' then
    raise exception 'Đơn % khách đã lên xe, xe đã chạy — không hủy chuyến được', p_code;
  end if;

  perform set_config('app.queue_sys', '1', true);
  -- xe đã giao cho đơn chờ (chưa chạy) được trả về Sẵn sàng
  if coalesce(o.vehicle_codes, '') <> '' then
    foreach car in array coalesce(string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ','), '{}') loop
      continue when car = '';
      if not exists (select 1 from public.orders x
                      where x.code <> p_code and x.status = 'Đang chạy'
                        and car = any (string_to_array(replace(coalesce(x.vehicle_codes, ''), ' ', ''), ',')))
         and not exists (select 1 from public.driver_status q
                          where q.car_code = car and q.state in ('toi_luot', 'dang_chay') and q.order_code <> p_code) then
        update public.vehicles set status = 'Sẵn sàng', location = 'Đang về bãi · hủy đơn ' || hhmm, updated_at = now()
         where code = car and status = 'Đang chạy';
      end if;
    end loop;
  end if;
  -- lái xe đang giữ đơn này về nghỉ, không tính chuyến
  -- lái xe đang ra đón: về lại hàng ở ĐÚNG vị trí cũ (queued_at giữ nguyên), kèm thông báo; không mất lượt
  update public.driver_status
     set state = case when car_code is not null then 'cho' else 'nghi' end, order_code = null, assigned_at = null,
         notice = 'Đơn ' || p_code || ' đã bị hủy — bạn quay lại đúng vị trí cũ trong hàng.', notice_at = now()
   where order_code = p_code and state in ('toi_luot', 'dang_chay');
  update public.orders set status = 'Hủy' where code = p_code;
  perform set_config('app.queue_sys', '0', true);

  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'orders', p_code, 'CANCEL',
          jsonb_build_object('reason', trim(p_reason), 'was', o.status, 'paid', o.paid, 'amount', o.amount));
  perform public.queue_dispatch();      -- lái xe vừa trả về hàng có thể nhận đơn đang chờ ngay
  return jsonb_build_object('code', p_code, 'paid', o.paid, 'amount', o.amount, 'was', o.status);
end $$;

create or replace function public.trip_feed(p_day date default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare d date := coalesce(p_day, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
begin
  if not (private.has_perm('dispatch.assign') or private.has_perm('dispatch.complete')
          or private.has_perm('ticket.view') or private.has_perm('finance.reconcile')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  return jsonb_build_object('day', d, 'now', now(), 'rows', coalesce((
    select jsonb_agg(row_to_json(t)::jsonb order by t.started_at desc, t.code) from (
      select o.code, r.name as route_name, r.duration_min as planned, o.vehicle_codes as cars,
             (select string_agg(s.full_name, ', ' order by s.code) from public.staff s
               where s.code = any (string_to_array(replace(coalesce(o.driver_codes, ''), ' ', ''), ','))) as drivers,
             o.guests, o.vehicles_needed as vehicles, o.status, o.started_at, o.dropoff_at, o.ended_at, o.pickup_photo_at, o.dropoff_place,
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
end $$;

create or replace function public.orders_list(
  p_filter text default 'dang_xu_ly', p_day date default null,
  p_source text default null, p_ctv text default null, p_q text default null)
returns jsonb
language plpgsql security definer set search_path = '' as $$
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
                when 'dang_xu_ly' then o.status in ('Chờ điều xe', 'Đang chạy') or (not o.paid and o.status <> 'Hủy')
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
end $$;

-- lái xe đã đọc thông báo
create or replace function public.driver_ack_notice() returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform private.assert_perm('queue.self');
  perform set_config('app.queue_sys', '1', true);
  update public.driver_status set notice = null, notice_at = null
   where day = (now() at time zone 'Asia/Ho_Chi_Minh')::date and staff_code = public.my_code();
  perform set_config('app.queue_sys', '0', true);
end $$;

-- cảnh báo trùng: cùng SĐT còn đơn (không Hủy) tạo hôm nay. Không trả SĐT; giới hạn tần suất như tra cứu.
create or replace function public.duplicate_check(p_phone text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_staff bigint := public.my_staff_id();
  digits text := regexp_replace(coalesce(p_phone, ''), '\D', '', 'g');
  ph text;
  v_hits int;
begin
  perform private.assert_perm('ticket.sell');
  if length(digits) not between 9 and 11 then return '[]'::jsonb; end if;
  ph := case when left(digits, 2) = '84' then '0' || substr(digits, 3) else digits end;
  delete from private.lookup_hits where at < now() - interval '5 minutes';
  select count(*) into v_hits from private.lookup_hits where staff_id = v_staff and at > now() - interval '1 minute';
  if v_hits >= 60 then raise exception 'Kiểm tra quá nhanh, chờ một chút'; end if;
  insert into private.lookup_hits (staff_id) values (v_staff);
  return coalesce((
    select jsonb_agg(jsonb_build_object('code', o.code, 'status', o.status, 'guests', o.guests, 'vehicles', o.vehicles_needed,
                                        'route_name', r.name, 'created_at', o.created_at) order by o.created_at desc)
      from public.orders o join public.routes r on r.code = o.route_code
     where o.customer_phone = ph and o.status <> 'Hủy'
       and (o.created_at at time zone 'Asia/Ho_Chi_Minh')::date = (now() at time zone 'Asia/Ho_Chi_Minh')::date), '[]'::jsonb);
end $$;

drop function if exists public.driver_dropoff();
revoke execute on function public.driver_dropoff(text), public.driver_home(), public.driver_ack_notice(), public.duplicate_check(text),
  public.order_cancel(text, text), public.trip_feed(date), public.orders_list(text, date, text, text, text) from public, anon;
grant execute on function public.driver_dropoff(text), public.driver_home(), public.driver_ack_notice(), public.duplicate_check(text),
  public.order_cancel(text, text), public.trip_feed(date), public.orders_list(text, date, text, text, text) to authenticated;
