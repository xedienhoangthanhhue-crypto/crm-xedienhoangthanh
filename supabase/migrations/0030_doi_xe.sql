-- M08 Đội xe: danh sách, thêm/sửa, đổi trạng thái, nhập nhiều (chỉ THÊM), ngừng xe (không xoá cứng — AGENTS 27).
-- Mọi ghi qua RPC kiểm quyền dòng đầu (AGENTS 6); nhật ký change_log.

create or replace function private.clean_vehicle_code(p text) returns text
language sql immutable set search_path = '' as $$
  select upper(regexp_replace(btrim(coalesce(p, '')), '\s+', '', 'g'));
$$;

-- ---------- fleet_list ----------
create or replace function public.fleet_list() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  d  date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  d0 timestamptz := ((now() at time zone 'Asia/Ho_Chi_Minh')::date)::timestamp at time zone 'Asia/Ho_Chi_Minh';
begin
  perform private.assert_perm('fleet.view');
  return jsonb_build_object('now', now(),
    'drivers', coalesce((select jsonb_agg(s.full_name order by s.full_name) from public.staff s where s.active and s.role = 'lai_xe'), '[]'::jsonb),
    'rows', coalesce((
    select jsonb_agg(row_to_json(t)::jsonb order by t.code) from (
      select v.code, v.plate, v.seats, v.status, v.battery, v.location, v.next_maint, v.note,
             coalesce(nullif(v.driver_name, ''), (select s.full_name from public.driver_status x join public.staff s on s.code = x.staff_code
                where x.day = d and x.car_code = v.code and x.state <> 'tan_ca' order by x.queued_at limit 1)) as driver,
             (select count(*)::int from public.orders o
               where o.created_at >= d0 and o.status <> 'Hủy' and o.status <> 'Chờ điều xe'
                 and v.code = any (string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ','))) as trips_today,
             (select jsonb_build_object('code', o.code, 'route_name', r.name, 'guests', o.guests,
                                        'started_at', o.started_at, 'duration_min', r.duration_min)
                from public.orders o join public.routes r on r.code = o.route_code
               where o.status = 'Đang chạy'
                 and v.code = any (string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ','))
               order by o.started_at desc nulls last limit 1) as trip
        from public.vehicles v
    ) t), '[]'::jsonb));
end $$;

-- ---------- fleet_save: thêm xe mới hoặc sửa xe có sẵn ----------
create or replace function public.fleet_save(
  p_code text, p_plate text, p_seats int, p_status text, p_driver text, p_note text, p_next_maint date, p_is_new boolean
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  c text := private.clean_vehicle_code(p_code);
  v public.vehicles%rowtype;
  st text := p_status;
  has boolean;
begin
  perform private.assert_perm('fleet.edit');
  if c = '' then raise exception 'Vui lòng nhập số hiệu xe'; end if;
  if c !~ '^[A-Z0-9._-]{1,20}$' then raise exception 'Số hiệu xe chỉ gồm chữ, số, dấu . _ - (tối đa 20 ký tự)'; end if;
  if p_seats is null or p_seats < 1 or p_seats > 60 then raise exception 'Số chỗ phải từ 1 đến 60'; end if;
  if st not in ('Sẵn sàng', 'Đang sạc', 'Bảo trì', 'Ngừng') then raise exception 'Trạng thái không hợp lệ'; end if;
  if length(coalesce(p_note, '')) > 300 then raise exception 'Ghi chú tối đa 300 ký tự'; end if;
  perform pg_advisory_xact_lock(hashtext('car:' || c));
  select * into v from public.vehicles where code = c for update;
  has := found;     -- PERFORM bên dưới ghi đè FOUND

  perform set_config('app.queue_sys', '1', true);
  if p_is_new then
    if has then raise exception 'Số hiệu % đã tồn tại', c; end if;
    insert into public.vehicles (code, plate, seats, status, battery, location, driver_name, next_maint, note)
    values (c, nullif(btrim(p_plate), ''), p_seats, case when st = 'Ngừng' then 'Sẵn sàng' else st end, 100, 'Bãi xe',
            nullif(btrim(p_driver), ''), p_next_maint, nullif(btrim(p_note), ''));
  else
    if not has then raise exception 'Không tìm thấy xe %', c; end if;
    if v.status = 'Đang chạy' then st := 'Đang chạy'; end if;       -- xe đang chạy: không đổi trạng thái ở đây
    if st = 'Ngừng' and v.status <> 'Ngừng' then raise exception 'Muốn ngừng xe, dùng nút Ngừng xe (có lý do)'; end if;
    update public.vehicles
       set plate = nullif(btrim(p_plate), ''), seats = p_seats, status = st, driver_name = nullif(btrim(p_driver), ''),
           next_maint = p_next_maint, note = nullif(btrim(p_note), ''), updated_at = now()
     where code = c;
  end if;
  perform set_config('app.queue_sys', '0', true);

  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'vehicles', c, case when p_is_new then 'FLEET_ADD' else 'FLEET_EDIT' end,
          jsonb_build_object('plate', p_plate, 'seats', p_seats, 'status', st, 'driver', p_driver));
  return jsonb_build_object('code', c);
end $$;

-- ---------- fleet_set_status: Sẵn sàng / Đang sạc / Bảo trì ----------
create or replace function public.fleet_set_status(p_code text, p_status text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v public.vehicles%rowtype;
  loc text;
begin
  if not (private.has_perm('fleet.edit') or private.has_perm('dispatch.assign')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  if p_status not in ('Sẵn sàng', 'Đang sạc', 'Bảo trì') then raise exception 'Trạng thái không hợp lệ'; end if;
  perform pg_advisory_xact_lock(hashtext('car:' || p_code));
  select * into v from public.vehicles where code = p_code for update;
  if not found then raise exception 'Không tìm thấy xe %', p_code; end if;
  if v.status = 'Đang chạy' then raise exception 'Xe % đang chạy chuyến, hãy bấm XE VỀ trước', p_code; end if;
  if v.status = 'Ngừng' then raise exception 'Xe % đã ngừng hoạt động', p_code; end if;
  if p_status <> 'Sẵn sàng' and exists (select 1 from public.driver_status q
        where q.car_code = p_code and q.state in ('toi_luot', 'dang_chay')) then
    raise exception 'Xe % đang được giao đón khách, không chuyển % được', p_code, lower(p_status);
  end if;
  loc := case p_status when 'Sẵn sàng' then 'Sau Điện Thái Hòa' when 'Đang sạc' then 'Trạm sạc Bến Nguyễn Hoàng'
              else 'Xưởng kỹ thuật Trần Văn Kỳ' end;
  perform set_config('app.queue_sys', '1', true);
  update public.vehicles set status = p_status, location = loc, updated_at = now() where code = p_code;
  perform set_config('app.queue_sys', '0', true);
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'vehicles', p_code, 'FLEET_STATUS',
          jsonb_build_object('from', v.status, 'to', p_status));
  return jsonb_build_object('code', p_code, 'status', p_status, 'location', loc);
end $$;

-- ---------- fleet_retire: ngừng xe (không xoá cứng) ----------
create or replace function public.fleet_retire(p_code text, p_reason text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v public.vehicles%rowtype;
begin
  perform private.assert_perm('fleet.edit');
  if length(btrim(coalesce(p_reason, ''))) < 3 then raise exception 'Ngừng xe phải ghi lý do'; end if;
  perform pg_advisory_xact_lock(hashtext('car:' || p_code));
  select * into v from public.vehicles where code = p_code for update;
  if not found then raise exception 'Không tìm thấy xe %', p_code; end if;
  if v.status = 'Ngừng' then raise exception 'Xe % đã ngừng rồi', p_code; end if;
  if v.status = 'Đang chạy' then raise exception 'Xe % đang chạy, không ngừng được', p_code; end if;
  if exists (select 1 from public.driver_status q where q.car_code = p_code and q.state in ('cho', 'toi_luot', 'dang_chay')) then
    raise exception 'Xe % đang có lái xe giữ, chờ lái xe trả xe rồi hãy ngừng', p_code;
  end if;
  perform set_config('app.queue_sys', '1', true);
  update public.vehicles set status = 'Ngừng', updated_at = now() where code = p_code;
  perform set_config('app.queue_sys', '0', true);
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'vehicles', p_code, 'FLEET_RETIRE',
          jsonb_build_object('reason', btrim(p_reason), 'was', v.status));
  return jsonb_build_object('code', p_code);
end $$;

-- ---------- fleet_import: nhập nhiều xe — CHỈ THÊM, bỏ qua xe trùng ----------
create or replace function public.fleet_import(p_rows jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  r jsonb; c text; added int := 0; skipped int := 0; seats int;
begin
  perform private.assert_perm('fleet.edit');
  if jsonb_typeof(p_rows) <> 'array' or jsonb_array_length(p_rows) = 0 then raise exception 'Chưa có dòng nào để nhập'; end if;
  if jsonb_array_length(p_rows) > 200 then raise exception 'Mỗi lần nhập tối đa 200 xe'; end if;
  perform pg_advisory_xact_lock(hashtext('fleet_import'));
  perform set_config('app.queue_sys', '1', true);
  for r in select * from jsonb_array_elements(p_rows) loop
    c := private.clean_vehicle_code(r ->> 'code');
    continue when c = '';
    if c !~ '^[A-Z0-9._-]{1,20}$' then skipped := skipped + 1; continue; end if;
    if exists (select 1 from public.vehicles where code = c) then skipped := skipped + 1; continue; end if;
    seats := coalesce(nullif(r ->> 'seats', '')::int, 7);
    if seats < 1 or seats > 60 then seats := 7; end if;
    insert into public.vehicles (code, plate, seats, status, battery, location)
    values (c, nullif(btrim(r ->> 'plate'), ''), seats, 'Sẵn sàng', 100, 'Bãi xe');
    added := added + 1;
  end loop;
  perform set_config('app.queue_sys', '0', true);
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'vehicles', '*', 'FLEET_IMPORT',
          jsonb_build_object('added', added, 'skipped', skipped));
  return jsonb_build_object('added', added, 'skipped', skipped);
end $$;

revoke execute on function public.fleet_list(), public.fleet_save(text, text, int, text, text, text, date, boolean),
  public.fleet_set_status(text, text), public.fleet_retire(text, text), public.fleet_import(jsonb) from public, anon;
grant execute on function public.fleet_list(), public.fleet_save(text, text, int, text, text, text, date, boolean),
  public.fleet_set_status(text, text), public.fleet_retire(text, text), public.fleet_import(jsonb) to authenticated;
revoke all on function private.clean_vehicle_code(text) from public, anon;
