-- 0071: thời gian xe về bãi theo điểm trả khách (chủ chốt 14/12/2026): Chương Đức 5 phút, Hòa Bình / Kiến Trung 10 phút, Nguyễn Hoàng 15 phút.
-- Máy chủ ghi giờ dự kiến về bãi vào vị trí xe ("Đang về bãi · trả khách 09:05 · về bãi 09:15"), quầy / lái xe / tivi đều thấy.

insert into public.app_settings (key, value) values ('dropoff_return_min', 'Chương Đức=5|Hòa Bình=10|Kiến Trung=10|Nguyễn Hoàng=15')
  on conflict (key) do nothing;
update public.app_settings set value = value || '|Nguyễn Hoàng'
 where key = 'dropoff_places' and position('Nguyễn Hoàng' in value) = 0;

-- Từ chuỗi điểm trả (có thể nhiều điểm, ngăn bằng " · "): lấy thời gian về lâu nhất → " · về bãi HH:MM" (giờ Việt Nam); không biết điểm → rỗng
create or replace function private.return_eta_suffix(p_places text) returns text
language plpgsql stable security definer set search_path = '' as $$
declare cfg text; part text; nm text; mins int; best int;
begin
  select value into cfg from public.app_settings where key = 'dropoff_return_min';
  if coalesce(p_places, '') = '' or coalesce(cfg, '') = '' then return ''; end if;
  foreach part in array string_to_array(cfg, '|') loop
    nm := btrim(split_part(part, '=', 1));
    mins := nullif(regexp_replace(split_part(part, '=', 2), '\D', '', 'g'), '')::int;
    if nm <> '' and mins is not null and position(nm in p_places) > 0 then best := greatest(coalesce(best, 0), mins); end if;
  end loop;
  if best is null then return ''; end if;
  return ' · về bãi ' || to_char((now() + best * interval '1 minute') at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI');
end $$;
revoke all on function private.return_eta_suffix(text) from public, anon, authenticated;

CREATE OR REPLACE FUNCTION public.driver_dropoff(p_place text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  -- cùng thứ tự khoá với complete_trip: khoá đơn trước, khoá dòng lái xe sau (tránh deadlock)
  select * into ds from public.driver_status where day = d and staff_code = me;
  if not found or ds.state <> 'dang_chay' or ds.order_code is null then
    raise exception 'Bạn chưa có chuyến đang chạy';
  end if;
  perform pg_advisory_xact_lock(hashtext('order:' || ds.order_code));
  select * into ds from public.driver_status where day = d and staff_code = me for update;
  if not found or ds.state <> 'dang_chay' or ds.order_code is null then
    raise exception 'Bạn chưa có chuyến đang chạy';
  end if;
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
  update public.vehicles set status = 'Sẵn sàng', location = 'Đang về bãi · trả khách ' || hhmm || private.return_eta_suffix((select x.dropoff_place from public.orders x where x.code = o.code)), updated_at = now()
   where code = ds.car_code;
  -- xe ghi trên đơn mà lái xe khác không còn giữ → nhả
  foreach other in array coalesce(string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ','), '{}') loop
    continue when other = '' or other = ds.car_code;
    if not exists (select 1 from public.driver_status
                    where day = d and car_code = other and staff_code <> me and state in ('toi_luot', 'dang_chay')) then
      update public.vehicles set status = 'Sẵn sàng', location = 'Đang về bãi · trả khách ' || hhmm || private.return_eta_suffix((select x.dropoff_place from public.orders x where x.code = o.code)), updated_at = now()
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
end $function$;

CREATE OR REPLACE FUNCTION public.complete_trip(p_code text, p_overtime integer DEFAULT NULL::integer, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  hhmm  text := to_char(now() at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI');
  o     public.orders%rowtype;
  r     public.routes%rowtype;
  endt  timestamptz;
  used  int := 0; otmin int := 0; maxot int := 0; chosen int; odd boolean := false;
  car   text;
  commission int := 0;
  res   public.orders%rowtype;
  lim int; pend boolean := false; wamt int := 0; saved int;
begin
  perform private.assert_perm('dispatch.complete');
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));
  select * into o from public.orders where code = p_code for update;
  if not found then raise exception 'Không tìm thấy đơn %', p_code; end if;
  if o.status <> 'Đang chạy' then raise exception 'Đơn % không còn ở trạng thái Đang chạy', p_code; end if;

  select * into r from public.routes where code = o.route_code;
  -- giờ trả = giờ lái xe gửi ảnh (máy chủ ghi); chưa có ảnh thì tính đến bây giờ
  endt := least(now(), greatest(coalesce(o.dropoff_at, now()), coalesce(o.started_at, now())));
  if r.duration_min is not null and r.duration_min > 0 and o.started_at is not null then
    used  := ceil(extract(epoch from endt - o.started_at) / 60)::int;
    otmin := greatest(0, used - r.duration_min);
    maxot := private.ot_max(r.price, r.duration_min, otmin, o.vehicles_needed);
    odd := maxot > 0 and o.dropoff_at is null
           and ((o.started_at at time zone 'Asia/Ho_Chi_Minh')::date < today or otmin > 180);
  end if;

  chosen := least(greatest(coalesce(p_overtime, maxot), 0), maxot);   -- quầy nhập quá trần → máy chủ kẹp
  wamt := maxot - chosen;
  if chosen < maxot then
    if length(trim(coalesce(p_reason, ''))) < 3 then raise exception 'Giảm hoặc miễn bù giờ phải ghi lý do'; end if;
    lim := coalesce(nullif((select value from public.app_settings where key = 'waive_limit_counter'), '')::int, 50000);
    if private.has_perm('dispatch.overtime_waive') or (odd and chosen = 0) or wamt <= lim then
      null;                         -- điều hành / giám đốc, đơn quên bấm, hoặc quầy miễn nhỏ trong mức cho phép
    else
      pend := true;                 -- vượt mức quầy tự miễn: tạm thu đủ, chờ NGƯỜI THỨ HAI duyệt
    end if;
  end if;
  saved := case when pend then maxot else chosen end;

  if coalesce(o.ctv_code, '') <> '' then
    select o.vehicles_needed * coalesce(commission_per_car, 0) into commission from public.staff where code = o.ctv_code;
  end if;

  perform set_config('app.queue_sys', '1', true);
  foreach car in array coalesce(string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ','), '{}') loop
    continue when car = '';
    if not exists (select 1 from public.orders x
                    where x.code <> p_code and x.status = 'Đang chạy'
                      and car = any (string_to_array(replace(coalesce(x.vehicle_codes, ''), ' ', ''), ',')))
       and not exists (select 1 from public.driver_status q
                        where q.car_code = car and q.state in ('toi_luot', 'dang_chay') and q.order_code <> p_code) then
      update public.vehicles set status = 'Sẵn sàng', location = 'Đang về bãi · xe về ' || hhmm || private.return_eta_suffix(o.dropoff_place), updated_at = now()
       where code = car and status = 'Đang chạy';
    end if;
  end loop;
  update public.driver_status
     set state = 'nghi', order_code = null, assigned_at = null,
         trips = trips + case when state = 'dang_chay' then 1 else 0 end
   where order_code = p_code and state in ('toi_luot', 'dang_chay');

  update public.orders
     set status = 'Hoàn tất', ended_at = endt, overtime_min = otmin, overtime_amount = saved,
         amount = (amount - overtime_amount) + saved,
         reconciled = case when saved > 0 then false else reconciled end,
         ctv_commission = commission,
         ot_waive_status = case when pend then 'cho_duyet' end,
         ot_waive_amount = case when pend then wamt end,
         ot_waive_reason = case when pend then trim(p_reason) end,
         ot_waive_by = case when pend then public.my_code() end
   where code = p_code;
  perform set_config('app.queue_sys', '0', true);

  if chosen < maxot then
    insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
    values (public.my_code(), public.my_role()::text, 'orders', p_code, 'WAIVE_OT',
            jsonb_build_object('max', maxot, 'charged', saved, 'requested_charge', chosen, 'pending', pend, 'reason', trim(p_reason)));
  end if;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'orders', p_code, 'TRIP_DONE',
          jsonb_build_object('overtime_min', otmin, 'max', maxot, 'charged', saved, 'pending', pend,
                             'started_at', o.started_at, 'dropoff_at', o.dropoff_at, 'ended_at', endt));

  select * into res from public.orders where code = p_code;
  return jsonb_build_object('code', p_code, 'overtime_min', res.overtime_min, 'overtime_amount', res.overtime_amount,
                            'amount', res.amount, 'max_amount', maxot, 'pending_approval', pend, 'waive_amount', case when pend then wamt else 0 end);
end $function$;
