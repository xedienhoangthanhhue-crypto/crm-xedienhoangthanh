-- Ảnh vé lúc đón khách (chủ đề xuất 04/12/2026): lái xe chụp VÉ của khách trước khi bấm ĐÃ ĐÓN KHÁCH,
-- sau đó chụp ảnh khách xuống xe → hai đầu đối chiếu được (giờ do máy chủ ghi, quầy không sửa).

alter table public.orders
  add column if not exists pickup_photos text,
  add column if not exists pickup_photo_at timestamptz;

-- Chuyến bắt đầu từ thời điểm này trở đi phải có ảnh vé; chuyến cũ không bị coi là thiếu.
insert into public.app_settings (key, value) values ('pickup_photo_since', now()::text) on conflict (key) do nothing;

-- ảnh đón + giờ ảnh: chỉ hàm hệ thống ghi được (cộng thêm vào hàm bảo vệ cũ)
create or replace function private.orders_dropoff_guard() returns trigger
language plpgsql as $$
begin
  if tg_op = 'UPDATE' then new.public_token := old.public_token; end if;
  if coalesce(current_setting('app.queue_sys', true), '') = '1' then return new; end if;
  if tg_op = 'INSERT' then
    new.dropoff_at := null; new.public_token := gen_random_uuid();
    new.pickup_photos := null; new.pickup_photo_at := null;
    new.ot_waive_status := null; new.ot_waive_amount := null; new.ot_waive_reason := null;
    new.ot_waive_by := null; new.ot_waive_decided_by := null; new.ot_waive_decided_at := null;
  else
    new.dropoff_at := old.dropoff_at;
    new.pickup_photos := old.pickup_photos; new.pickup_photo_at := old.pickup_photo_at;
    new.ot_waive_status := old.ot_waive_status; new.ot_waive_amount := old.ot_waive_amount;
    new.ot_waive_reason := old.ot_waive_reason; new.ot_waive_by := old.ot_waive_by;
    new.ot_waive_decided_by := old.ot_waive_decided_by; new.ot_waive_decided_at := old.ot_waive_decided_at;
  end if;
  return new;
end $$;

-- ---------- gắn ảnh vé lúc đón (chỉ lái xe đang tới lượt đơn này, đường dẫn có mã của chính mình) ----------
create or replace function public.order_add_pickup_photo(p_code text, p_path text) returns void
language plpgsql security definer set search_path = '' as $$
declare me text := public.my_code();
begin
  perform private.assert_perm('queue.self');
  if p_path !~ '^[A-Za-z0-9._/-]{5,200}$' then raise exception 'Đường dẫn ảnh không hợp lệ'; end if;
  if position('_' || me || '_' in p_path) = 0 then raise exception 'Ảnh không phải do bạn chụp'; end if;
  perform pg_advisory_xact_lock(hashtext('photo:' || p_code));
  -- đoàn nhiều xe: đơn đã Đang chạy khi xe đầu đón, nên kiểm theo lượt của CHÍNH lái xe (đang tới lượt đơn này)
  if not exists (select 1 from public.driver_status
                  where day = (now() at time zone 'Asia/Ho_Chi_Minh')::date and staff_code = me
                    and state = 'toi_luot' and order_code = p_code) then
    raise exception 'Đơn này không phải lượt đón của bạn';
  end if;
  perform set_config('app.queue_sys', '1', true);
  update public.orders set pickup_photos = concat_ws(',', nullif(pickup_photos, ''), p_path),
                           pickup_photo_at = coalesce(pickup_photo_at, now())
   where code = p_code;
  perform set_config('app.queue_sys', '0', true);
end $$;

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
  -- ảnh vé lúc đón: bắt buộc có ảnh của CHÍNH lái xe này (đối chiếu với ảnh trả khách)
  if not exists (select 1 from public.orders o where o.code = ds.order_code
                  and position('_' || me || '_' in coalesce(o.pickup_photos, '')) > 0) then
    raise exception 'Chụp ảnh vé của khách trước khi báo đã đón khách';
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
             o.guests, o.vehicles_needed as vehicles, o.status, o.started_at, o.dropoff_at, o.ended_at, o.pickup_photo_at,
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

create or replace function public.dropoff_gallery(p_day date default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare d date := coalesce(p_day, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
begin
  perform private.assert_perm('ticket.view');
  return jsonb_build_object('day', d, 'rows', coalesce((
    select jsonb_agg(jsonb_build_object(
        'code', o.code, 'route_name', r.name, 'cars', o.vehicle_codes, 'guests', o.guests, 'status', o.status,
        'started_at', o.started_at, 'dropoff_at', o.dropoff_at, 'photos', o.dropoff_photos,
        'pickup_photos', o.pickup_photos, 'pickup_photo_at', o.pickup_photo_at
      ) order by coalesce(o.dropoff_at, o.started_at) desc)
      from public.orders o join public.routes r on r.code = o.route_code
     where o.status <> 'Hủy' and coalesce(o.dropoff_photos, '') <> ''
       and (coalesce(o.dropoff_at, o.started_at) at time zone 'Asia/Ho_Chi_Minh')::date = d), '[]'::jsonb));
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
  v_hits int;
  d date := p_day;
begin
  perform private.assert_perm('ticket.view');
  if p_filter not in ('dang_xu_ly', 'hoan_tat', 'huy', 'tat_ca') then raise exception 'Bộ lọc không hợp lệ'; end if;
  if p_ctv is not null and p_ctv !~ '^[A-Za-z0-9_-]{1,20}$' then raise exception 'Mã CTV không hợp lệ'; end if;

  if q is not null then
    by_phone := q ~ '^[0-9 ]+$' and length(digits) = 3;
    delete from private.lookup_hits where at < now() - interval '5 minutes';
    select count(*) into v_hits from private.lookup_hits where staff_id = v_staff and at > now() - interval '1 minute';
    if v_hits >= 60 then raise exception 'Tra quá nhanh, chờ một chút rồi tra lại'; end if;
    insert into private.lookup_hits (staff_id) values (v_staff);
    if by_phone then
      insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
      values (public.my_code(), public.my_role()::text, 'orders', '*', 'PHONE_LOOKUP', jsonb_build_object('kind', 'last3'));
    end if;
  end if;
  -- đang xử lý: không giới hạn ngày (đơn chưa thu từ hôm trước vẫn phải hiện); còn lại mặc định hôm nay; tra cứu: 30 ngày
  if d is null and p_filter <> 'dang_xu_ly' and q is null then d := today; end if;

  return coalesce((
    select jsonb_agg(row_to_json(t)::jsonb order by t.created_at desc) from (
      select o.code, o.created_at, o.status, o.customer_name,
             case when coalesce(o.customer_phone, '') = '' then ''
                  else left(o.customer_phone, 3) || '****' || right(o.customer_phone, 3) end as phone_masked,
             o.guests, o.vehicles_needed as vehicles, o.vehicle_codes as cars, r.name as route_name,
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
              or (by_phone and right(coalesce(o.customer_phone, ''), 3) = digits)
              or (not by_phone and (o.code ilike '%' || replace(replace(q, '%', ''), '_', '') || '%'
                                    or o.customer_name ilike '%' || replace(replace(q, '%', ''), '_', '') || '%')))
       order by o.created_at desc
       limit 300
    ) t), '[]'::jsonb);
end $$;

revoke execute on function public.orders_list(text, date, text, text, text), public.order_add_pickup_photo(text, text), public.driver_pickup(), public.trip_feed(date),
  public.dropoff_gallery(date) from public, anon;
grant execute on function public.orders_list(text, date, text, text, text), public.order_add_pickup_photo(text, text), public.driver_pickup(), public.trip_feed(date),
  public.dropoff_gallery(date) to authenticated;
