-- 0096: Bác Sử và anh Thạnh (điều hành) chỉ điểm danh, KHÔNG tính giờ đi trễ (chủ chốt 16/12/2026).
-- Danh sách mã ở app_settings.att_no_late (cách nhau dấu phẩy); thêm / bớt người chỉ cần sửa cài đặt, không đụng code.
insert into public.app_settings (key, value) values ('att_no_late', 'NS-100,NS-101')
on conflict (key) do update set value = excluded.value;

create or replace function private.att_no_late(p_code text) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce(p_code, '') <> ''
     and p_code = any (string_to_array(replace(coalesce((select value from public.app_settings where key = 'att_no_late'), ''), ' ', ''), ','))
$$;
revoke all on function private.att_no_late(text) from public, anon, authenticated;

create or replace function public.attendance_checkin(p_kind text, p_lat double precision, p_lng double precision, p_accuracy integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  me text := public.my_code();
  d date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  last_kind text;
  r public.attendance;
  v_start time;
  v_grace int;
  v_first timestamptz;
  late int := 0;
  ds public.driver_status;
  has_ds boolean := false;
begin
  if public.my_staff_id() is null then raise exception 'Tài khoản chưa gắn nhân viên' using errcode = '42501'; end if;
  if p_kind not in ('vao', 'ra') then raise exception 'Chọn vào ca hoặc ra ca'; end if;
  select kind into last_kind from public.attendance
   where staff_code = me and (at at time zone 'Asia/Ho_Chi_Minh')::date = d order by at desc limit 1;
  if last_kind = p_kind then
    raise exception '%', case p_kind when 'vao' then 'Bạn đã điểm danh vào ca rồi' else 'Bạn đã điểm danh ra ca rồi' end;
  end if;
  -- 15/12/2026: ai chưa vào ca (vd hôm điểm danh còn tắt) vẫn được ra ca; ca làm hiện giờ ra, thiếu giờ vào.
  -- Ra ca của lái xe = tan ca: đang có khách thì chưa ra được; xong thì trả xe về bãi sạc, thôi nhận khách hôm nay
  if p_kind = 'ra' then
    select * into ds from public.driver_status where day = d and staff_code = me for update;
    has_ds := found;
    if has_ds and ds.state in ('toi_luot', 'dang_chay') then
      raise exception 'Bạn đang có khách, xong chuyến mới ra ca';
    end if;
  end if;
  insert into public.attendance (kind, lat, lng, accuracy_m) values (p_kind, p_lat, p_lng, p_accuracy) returning * into r;
  if p_kind = 'ra' and has_ds and ds.state <> 'tan_ca' then
    perform set_config('app.queue_sys', '1', true);
    update public.driver_status set state = 'tan_ca', order_code = null, assigned_at = null
     where day = d and staff_code = me;
    if ds.car_code is not null then
      update public.vehicles set status = 'Đang sạc', location = 'Bãi sạc (tan ca)', driver_id = null, updated_at = now()
       where code = ds.car_code and status <> 'Đang chạy';
    end if;
    perform set_config('app.queue_sys', '0', true);
  end if;
  if p_kind = 'vao' then
    select min(at) into v_first from public.attendance
     where staff_code = me and kind = 'vao' and (at at time zone 'Asia/Ho_Chi_Minh')::date = d;
    v_start := coalesce(nullif(private.att_setting('att_start', '07:30'), '')::time, time '07:30');
    v_grace := coalesce(nullif(private.att_setting('att_grace', '5'), '')::int, 5);
    late := floor(extract(epoch from ((v_first at time zone 'Asia/Ho_Chi_Minh')::time - v_start)) / 60)::int;
    if late <= v_grace or private.att_no_late(me) then late := 0; end if;
  end if;
  return jsonb_build_object('kind', r.kind, 'at', r.at, 'place', r.note, 'distance_m', r.distance_m, 'late_min', late);
end $function$
;

create or replace function public.shift_board(p_day date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  d date := coalesce(p_day, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
  v_start time := coalesce(nullif(private.att_setting('att_start', '07:30'), '')::time, time '07:30');
  v_grace int := coalesce(nullif(private.att_setting('att_grace', '5'), '')::int, 5);
  v_people jsonb;
  v_cars jsonb;
begin
  perform private.assert_perm('shift.view');
  if d > (now() at time zone 'Asia/Ho_Chi_Minh')::date + 1 or d < date '2020-01-01' then
    raise exception 'Ngày không hợp lệ';
  end if;

  select coalesce(jsonb_agg(x order by x ->> 'role', x ->> 'name'), '[]'::jsonb) into v_people from (
    select jsonb_build_object(
      'code', s.code, 'name', s.full_name, 'role', s.role, 'team', s.team,
      'vao', a.vao, 'ra', a.ra, 'last_kind', a.last_kind, 'place', a.place,
      'late_min', case when a.vao is null or private.att_no_late(s.code) then 0 else
         case when floor(extract(epoch from ((a.vao at time zone 'Asia/Ho_Chi_Minh')::time - v_start)) / 60) > v_grace
              then floor(extract(epoch from ((a.vao at time zone 'Asia/Ho_Chi_Minh')::time - v_start)) / 60)::int else 0 end end,
      'car', ds.car_code, 'state', ds.state, 'trips', coalesce(ds.trips, 0)
    ) as x
    from public.staff s
    left join lateral (
      select min(at) filter (where kind = 'vao') as vao, max(at) filter (where kind = 'ra') as ra,
             (array_agg(kind order by at desc))[1] as last_kind,
             (array_agg(note order by at) filter (where kind = 'vao'))[1] as place
        from public.attendance where staff_code = s.code and (at at time zone 'Asia/Ho_Chi_Minh')::date = d
    ) a on true
    left join public.driver_status ds on ds.day = d and ds.staff_code = s.code
    where (s.active and s.role in ('lai_xe', 'ban_ve', 'ky_thuat')) or a.vao is not null
  ) q;

  select coalesce(jsonb_agg(x order by x ->> 'code'), '[]'::jsonb) into v_cars from (
    select jsonb_build_object(
      'code', v.code, 'status', v.status,
      'driver', (select st.full_name from public.driver_status ds join public.staff st on st.code = ds.staff_code
                  where ds.day = d and ds.car_code = v.code and ds.state <> 'tan_ca'
                  order by ds.updated_at desc limit 1),
      'state', (select ds.state from public.driver_status ds
                 where ds.day = d and ds.car_code = v.code and ds.state <> 'tan_ca'
                 order by ds.updated_at desc limit 1)
    ) as x
    from public.vehicles v where v.status <> 'Ngừng'
  ) q;

  return jsonb_build_object('day', d, 'now', now(), 'start', to_char(v_start, 'HH24:MI'), 'people', v_people, 'cars', v_cars);
end $function$
;

create or replace function public.team_board(p_day date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  d date := coalesce(p_day, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
  v_start time := coalesce(nullif(private.att_setting('att_start', '07:30'), '')::time, time '07:30');
  v_grace int := coalesce(nullif(private.att_setting('att_grace', '5'), '')::int, 5);
  v_team text;
  v_people jsonb;
begin
  perform private.assert_perm('team.view');
  select s.team into v_team from public.staff s
   where s.id = public.my_staff_id() and s.active and s.is_leader and s.role = 'lai_xe';
  if v_team is null or btrim(v_team) = '' then
    raise exception 'Bạn chưa được xếp làm tổ trưởng của tổ nào' using errcode = '42501';
  end if;
  if d > (now() at time zone 'Asia/Ho_Chi_Minh')::date + 1 or d < date '2020-01-01' then
    raise exception 'Ngày không hợp lệ';
  end if;

  select coalesce(jsonb_agg(x order by x ->> 'name'), '[]'::jsonb) into v_people from (
    select jsonb_build_object(
      'code', s.code, 'name', s.full_name, 'role', s.role, 'team', s.team,
      'vao', a.vao, 'ra', a.ra, 'last_kind', a.last_kind, 'place', a.place,
      'late_min', case when a.vao is null or private.att_no_late(s.code) then 0 else
         case when floor(extract(epoch from ((a.vao at time zone 'Asia/Ho_Chi_Minh')::time - v_start)) / 60) > v_grace
              then floor(extract(epoch from ((a.vao at time zone 'Asia/Ho_Chi_Minh')::time - v_start)) / 60)::int else 0 end end,
      'car', ds.car_code, 'state', ds.state, 'trips', coalesce(ds.trips, 0)
    ) as x
    from public.staff s
    left join lateral (
      select min(at) filter (where kind = 'vao') as vao, max(at) filter (where kind = 'ra') as ra,
             (array_agg(kind order by at desc))[1] as last_kind,
             (array_agg(note order by at) filter (where kind = 'vao'))[1] as place
        from public.attendance where staff_code = s.code and (at at time zone 'Asia/Ho_Chi_Minh')::date = d
    ) a on true
    left join public.driver_status ds on ds.day = d and ds.staff_code = s.code
    where s.team = v_team and (s.active or a.vao is not null)
  ) q;

  return jsonb_build_object('day', d, 'now', now(), 'start', to_char(v_start, 'HH24:MI'),
                            'team', v_team, 'people', v_people, 'cars', '[]'::jsonb);
end $function$
;

create or replace function public.attendance_report(p_day date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  d date := coalesce(p_day, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
  m0 date := date_trunc('month', coalesce(p_day, (now() at time zone 'Asia/Ho_Chi_Minh')::date))::date;
  v_start time := coalesce(nullif(private.att_setting('att_start', '07:30'), '')::time, time '07:30');
  v_grace int := coalesce(nullif(private.att_setting('att_grace', '5'), '')::int, 5);
  v_day jsonb;
  v_month jsonb;
begin
  perform private.assert_perm('hr.attendance_view');
  select coalesce(jsonb_agg(x order by x ->> 'code'), '[]'::jsonb) into v_day from (
    select jsonb_build_object('code', s.code, 'name', s.full_name, 'role', s.role, 'team', s.team,
      'vao', a.vao, 'ra', a.ra, 'place', a.place, 'distance_m', a.dist,
      'late_min', case when a.vao is null or private.att_no_late(s.code) then 0 else
         case when floor(extract(epoch from ((a.vao at time zone 'Asia/Ho_Chi_Minh')::time - v_start)) / 60) > v_grace
              then floor(extract(epoch from ((a.vao at time zone 'Asia/Ho_Chi_Minh')::time - v_start)) / 60)::int else 0 end end
    ) as x
    from public.staff s
    left join lateral (
      select min(at) filter (where kind = 'vao') as vao, max(at) filter (where kind = 'ra') as ra,
             (array_agg(note order by at) filter (where kind = 'vao'))[1] as place,
             (array_agg(distance_m order by at) filter (where kind = 'vao'))[1] as dist
        from public.attendance where staff_code = s.code and (at at time zone 'Asia/Ho_Chi_Minh')::date = d
    ) a on true
    where (s.active and s.role in ('lai_xe', 'ban_ve')) or a.vao is not null
  ) q;

  select coalesce(jsonb_agg(x order by x ->> 'code'), '[]'::jsonb) into v_month from (
    select jsonb_build_object('code', t.code, 'name', t.full_name, 'days', count(*),
      'late_days', count(*) filter (where t.late > 0), 'late_min', coalesce(sum(t.late), 0)) as x
    from (
      select s.code, s.full_name, f.day,
             case when not private.att_no_late(s.code) and floor(extract(epoch from (f.first_vao::time - v_start)) / 60) > v_grace
                  then floor(extract(epoch from (f.first_vao::time - v_start)) / 60)::int else 0 end as late
        from public.staff s
        join lateral (
          select (at at time zone 'Asia/Ho_Chi_Minh')::date as day, min(at at time zone 'Asia/Ho_Chi_Minh') as first_vao
            from public.attendance
           where staff_code = s.code and kind = 'vao'
             and (at at time zone 'Asia/Ho_Chi_Minh')::date >= m0 and (at at time zone 'Asia/Ho_Chi_Minh')::date < (m0 + interval '1 month')::date
           group by 1
        ) f on true
    ) t group by t.code, t.full_name
  ) q;

  return jsonb_build_object('day', d, 'start', to_char(v_start, 'HH24:MI'), 'grace', v_grace,
    'radius', coalesce(nullif(private.att_setting('att_radius', '150'), '')::int, 150), 'rows', v_day, 'month', v_month);
end $function$
;
