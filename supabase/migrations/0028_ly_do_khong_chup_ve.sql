-- Lái xe không chụp được ảnh vé lúc đón: phải ghi LÝ DO (chủ chốt 05/12/2026).
-- Lý do hiện ở bảng tin chuyến để điều hành / quầy đối chiếu; ghi change_log PICKUP_NO_PHOTO.
alter table public.orders add column if not exists pickup_skip_reason text check (length(pickup_skip_reason) <= 200);

create or replace function private.orders_dropoff_guard() returns trigger
language plpgsql as $$
begin
  if tg_op = 'UPDATE' then new.public_token := old.public_token; end if;
  if coalesce(current_setting('app.queue_sys', true), '') = '1' then return new; end if;
  if tg_op = 'INSERT' then
    new.dropoff_at := null; new.public_token := gen_random_uuid();
    new.pickup_photos := null; new.pickup_photo_at := null; new.dropoff_place := null; new.pickup_skip_reason := null;
    new.ot_waive_status := null; new.ot_waive_amount := null; new.ot_waive_reason := null;
    new.ot_waive_by := null; new.ot_waive_decided_by := null; new.ot_waive_decided_at := null;
  else
    new.dropoff_at := old.dropoff_at;
    new.pickup_photos := old.pickup_photos; new.pickup_photo_at := old.pickup_photo_at; new.dropoff_place := old.dropoff_place; new.pickup_skip_reason := old.pickup_skip_reason;
    new.ot_waive_status := old.ot_waive_status; new.ot_waive_amount := old.ot_waive_amount;
    new.ot_waive_reason := old.ot_waive_reason; new.ot_waive_by := old.ot_waive_by;
    new.ot_waive_decided_by := old.ot_waive_decided_by; new.ot_waive_decided_at := old.ot_waive_decided_at;
  end if;
  return new;
end $$;

drop function if exists public.driver_pickup();
create or replace function public.driver_pickup(p_skip_reason text default null) returns jsonb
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
    -- Chủ chốt 05/12/2026: không chụp được thì phải ghi LÝ DO (hiện cho điều hành / quầy, ghi nhật ký)
    if length(btrim(coalesce(p_skip_reason, ''))) < 3 then
      raise exception 'Chụp ảnh vé của khách, hoặc ghi lý do không chụp được';
    end if;
    if length(btrim(p_skip_reason)) > 200 then raise exception 'Lý do tối đa 200 ký tự'; end if;
    perform set_config('app.queue_sys', '1', true);
    update public.orders set pickup_skip_reason = btrim(p_skip_reason) where code = ds.order_code;
    perform set_config('app.queue_sys', '0', true);
    insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
    values (me, public.my_role()::text, 'orders', ds.order_code, 'PICKUP_NO_PHOTO',
            jsonb_build_object('reason', btrim(p_skip_reason), 'car', ds.car_code));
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

revoke execute on function public.driver_pickup(text) from public, anon;
grant execute on function public.driver_pickup(text) to authenticated;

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
             o.guests, o.vehicles_needed as vehicles, o.status, o.started_at, o.dropoff_at, o.ended_at, o.pickup_photo_at, o.dropoff_place, o.pickup_skip_reason,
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
