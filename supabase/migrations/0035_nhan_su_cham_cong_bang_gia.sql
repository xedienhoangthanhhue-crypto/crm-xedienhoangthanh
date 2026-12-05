-- M11 Nhân sự, chấm công định vị, bảng giá. Mọi ghi qua RPC có kiểm quyền (AGENTS 4, 6).
--  * Nhân sự: thêm/sửa/khoá (không xoá cứng); đổi vai trò = quyền nhạy cảm settings.roles (MFA);
--    mã kích hoạt 6 số: xem cần hr.activate_code + MFA, CHỈ XEM ĐƯỢC 1 LẦN, cấp lại tạo mã mới.
--  * Chấm công: khoảng cách tính ở MÁY CHỦ từ toạ độ (trigger chạy cả với bản legacy ghi thẳng bảng);
--    xa nơi cho phép → từ chối. distance_m / note do máy chủ ghi đè.
--  * Bảng giá: sửa gói cần pricing.edit (MFA) + lý do, ghi trước/sau.

alter table public.staff add column if not exists activation_shown boolean not null default false;

-- ---------- Tiện ích ----------
create or replace function private.att_setting(p_key text, p_default text) returns text
language sql stable security definer set search_path = '' as $$
  select coalesce((select nullif(btrim(value), '') from public.app_settings where key = p_key), p_default)
$$;

create or replace function private.att_haversine(lat1 double precision, lng1 double precision, lat2 double precision, lng2 double precision)
returns double precision language sql immutable set search_path = '' as $$
  select 2 * 6371000 * asin(sqrt(
    power(sin(radians(lat2 - lat1) / 2), 2) +
    cos(radians(lat1)) * cos(radians(lat2)) * power(sin(radians(lng2 - lng1) / 2), 2)))
$$;

-- Nơi được điểm danh (nhân viên thường: 2 bãi xe; quầy vé thêm trong Đại Nội)
create or replace function private.att_nearest(p_role text, p_lat double precision, p_lng double precision, out place text, out dist double precision, out radius double precision)
language plpgsql stable security definer set search_path = '' as $$
declare
  base double precision := coalesce(nullif(private.att_setting('att_radius', '150'), '')::double precision, 150);
begin
  select x.name, x.d, x.r into place, dist, radius from (
    select v.name, private.att_haversine(p_lat, p_lng, v.lat, v.lng) as d, v.r
      from (values
        ('Bãi xe Trần Văn Kỳ', 16.475690::double precision, 107.571145::double precision, base),
        ('Bãi xe Dịch vụ',     16.471338::double precision, 107.581577::double precision, base),
        ('Trong Đại Nội',      16.46877::double precision,  107.57833::double precision,  450::double precision)
      ) as v(name, lat, lng, r)
     where v.name <> 'Trong Đại Nội' or p_role = 'ban_ve'
  ) x order by x.d - x.r limit 1;
end $$;

-- ---------- Chấm công: máy chủ tự điền giờ, người, khoảng cách ----------
create or replace function public.attendance_fill() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_role text := public.my_role()::text;
  n record;
begin
  new.at := now();
  new.staff_code := (select code from public.staff where id = public.my_staff_id());
  if new.staff_code is null then raise exception 'Tài khoản chưa gắn nhân viên'; end if;
  if new.lat is null or new.lng is null then raise exception 'Cần bật định vị để điểm danh'; end if;
  if new.lat not between -90 and 90 or new.lng not between -180 and 180 then raise exception 'Toạ độ không hợp lệ'; end if;
  select * into n from private.att_nearest(v_role, new.lat, new.lng);
  if n.dist > n.radius then
    raise exception 'Bạn đang cách % khoảng % m, cần ở trong bán kính % m để điểm danh', n.place, round(n.dist), round(n.radius);
  end if;
  new.distance_m := round(n.dist);
  new.note := n.place;
  return new;
end $$;

create or replace function public.attendance_checkin(p_kind text, p_lat double precision, p_lng double precision, p_accuracy int default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  me text := public.my_code();
  d date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  last_kind text;
  r public.attendance;
  v_start time;
  v_grace int;
  v_first timestamptz;
  late int := 0;
begin
  if public.my_staff_id() is null then raise exception 'Tài khoản chưa gắn nhân viên' using errcode = '42501'; end if;
  if p_kind not in ('vao', 'ra') then raise exception 'Chọn vào ca hoặc ra ca'; end if;
  select kind into last_kind from public.attendance
   where staff_code = me and (at at time zone 'Asia/Ho_Chi_Minh')::date = d order by at desc limit 1;
  if last_kind = p_kind then
    raise exception '%', case p_kind when 'vao' then 'Bạn đã điểm danh vào ca rồi' else 'Bạn đã điểm danh ra ca rồi' end;
  end if;
  if p_kind = 'ra' and last_kind is null then raise exception 'Bạn chưa điểm danh vào ca hôm nay'; end if;
  insert into public.attendance (kind, lat, lng, accuracy_m) values (p_kind, p_lat, p_lng, p_accuracy) returning * into r;
  if p_kind = 'vao' then
    select min(at) into v_first from public.attendance
     where staff_code = me and kind = 'vao' and (at at time zone 'Asia/Ho_Chi_Minh')::date = d;
    v_start := coalesce(nullif(private.att_setting('att_start', '07:30'), '')::time, time '07:30');
    v_grace := coalesce(nullif(private.att_setting('att_grace', '5'), '')::int, 5);
    late := floor(extract(epoch from ((v_first at time zone 'Asia/Ho_Chi_Minh')::time - v_start)) / 60)::int;
    if late <= v_grace then late := 0; end if;
  end if;
  return jsonb_build_object('kind', r.kind, 'at', r.at, 'place', r.note, 'distance_m', r.distance_m, 'late_min', late);
end $$;

-- Trạng thái điểm danh hôm nay của chính mình
create or replace function public.attendance_me() returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'last_kind', (select kind from public.attendance where staff_code = public.my_code()
                   and (at at time zone 'Asia/Ho_Chi_Minh')::date = (now() at time zone 'Asia/Ho_Chi_Minh')::date order by at desc limit 1),
    'last_at', (select at from public.attendance where staff_code = public.my_code()
                 and (at at time zone 'Asia/Ho_Chi_Minh')::date = (now() at time zone 'Asia/Ho_Chi_Minh')::date order by at desc limit 1),
    'has_staff', public.my_staff_id() is not null)
$$;

-- Bảng quản lý theo ngày + tổng hợp theo tháng chứa ngày đó
create or replace function public.attendance_report(p_day date default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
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
      'late_min', case when a.vao is null then 0 else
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
             case when floor(extract(epoch from (f.first_vao::time - v_start)) / 60) > v_grace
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
end $$;

create or replace function public.attendance_settings_save(p_start text, p_grace int, p_radius int) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform private.assert_perm('settings.general');
  if p_start !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' then raise exception 'Giờ vào ca phải dạng HH:MM'; end if;
  if p_grace not between 0 and 120 then raise exception 'Cho phép trễ từ 0 đến 120 phút'; end if;
  if p_radius not between 30 and 1000 then raise exception 'Bán kính từ 30 đến 1000 m'; end if;
  insert into public.app_settings (key, value) values ('att_start', p_start), ('att_grace', p_grace::text), ('att_radius', p_radius::text)
  on conflict (key) do update set value = excluded.value, updated_at = now();
end $$;

-- ---------- Nhân sự ----------
create or replace function private.norm_phone(p text) returns text
language sql immutable set search_path = '' as $$
  select case when d like '84%' and length(d) >= 11 then '0' || substr(d, 3) else d end
    from (select regexp_replace(coalesce(p, ''), '\D', '', 'g') as d) x
$$;

create or replace function public.hr_staff_list() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.assert_perm('hr.view');
  return coalesce((select jsonb_agg(jsonb_build_object(
      'code', s.code, 'name', s.full_name, 'phone', s.phone, 'dept', s.dept, 'title', s.job_title, 'role', s.role,
      'team', s.team, 'leader', s.is_leader, 'active', s.active, 'activated', s.auth_user_id is not null,
      'code_shown', s.activation_shown, 'rate', s.commission_per_car) order by s.code)
    from public.staff s), '[]'::jsonb);
end $$;

create or replace function public.hr_staff_save(p_code text, p_name text, p_phone text, p_dept text, p_title text,
  p_role text, p_team text, p_leader boolean, p_rate int, p_is_new boolean) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_code text := btrim(coalesce(p_code, ''));
  ph text := private.norm_phone(p_phone);
  old public.staff;
  v_has boolean;
begin
  perform private.assert_perm('hr.edit');
  if btrim(coalesce(p_name, '')) = '' or length(p_name) > 120 then raise exception 'Nhập họ tên (tối đa 120 ký tự)'; end if;
  if ph !~ '^0[0-9]{9,10}$' then raise exception 'Số điện thoại phải gồm 10–11 số, bắt đầu bằng 0'; end if;
  if btrim(coalesce(p_dept, '')) = '' then raise exception 'Nhập phòng ban'; end if;
  if p_role not in ('giam_doc', 'dieu_hanh', 'ke_toan', 'ban_ve', 'lai_xe', 'kinh_doanh', 'ctv', 'ky_thuat') then raise exception 'Vai trò không hợp lệ'; end if;
  if p_team is not null and p_team not in ('Tổ Thế Miếu', 'Tổ Thái Hòa') then raise exception 'Tổ không hợp lệ'; end if;
  if p_rate is null or p_rate not between 0 and 100000 then raise exception 'Hoa hồng mỗi xe từ 0 đến 100.000đ'; end if;
  if exists (select 1 from public.staff where private.norm_phone(phone) = ph and code <> v_code) then
    raise exception 'Số điện thoại này đã thuộc một nhân viên khác';
  end if;

  if p_is_new then
    perform pg_advisory_xact_lock(hashtext('hr_staff_new'));
    perform private.assert_perm('settings.roles');
    select 'NS-' || lpad((coalesce(max(substr(code, 4)::int) filter (where code ~ '^NS-[0-9]+$'), 0) + 1)::text, 2, '0')
      into v_code from public.staff;
    insert into public.staff (code, full_name, phone, dept, job_title, role, team, is_leader, commission_per_car, activation_code)
    values (v_code, btrim(p_name), ph, btrim(p_dept), nullif(btrim(coalesce(p_title, '')), ''), p_role::public.app_role,
            case when p_role = 'lai_xe' then p_team end, p_role = 'lai_xe' and coalesce(p_leader, false), p_rate,
            lpad((floor(random() * 1000000))::int::text, 6, '0'));
  else
    select * into old from public.staff where code = v_code;
    v_has := found;
    if not v_has then raise exception 'Không tìm thấy nhân viên %', v_code; end if;
    if old.role::text <> p_role then perform private.assert_perm('settings.roles'); end if;
    update public.staff set full_name = btrim(p_name), phone = ph, dept = btrim(p_dept),
           job_title = nullif(btrim(coalesce(p_title, '')), ''), role = p_role::public.app_role,
           team = case when p_role = 'lai_xe' then p_team end,
           is_leader = p_role = 'lai_xe' and coalesce(p_leader, false), commission_per_car = p_rate
     where code = v_code;
  end if;
  return jsonb_build_object('code', v_code);
end $$;

create or replace function public.hr_staff_set_active(p_code text, p_active boolean, p_reason text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform private.assert_perm('hr.edit');
  if length(btrim(coalesce(p_reason, ''))) < 3 then raise exception 'Khoá hoặc mở khoá nhân sự phải ghi lý do'; end if;
  if p_code = public.my_code() then raise exception 'Không tự khoá chính mình'; end if;
  update public.staff set active = p_active where code = p_code;
  if not found then raise exception 'Không tìm thấy nhân viên %', p_code; end if;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'staff', p_code, case when p_active then 'UNLOCK' else 'LOCK' end,
          jsonb_build_object('reason', btrim(p_reason)));
end $$;

create or replace function public.hr_activation_code(p_code text) returns text
language plpgsql security definer set search_path = '' as $$
declare s public.staff;
begin
  perform private.assert_perm('hr.activate_code');
  select * into s from public.staff where code = p_code for update;
  if not found then raise exception 'Không tìm thấy nhân viên %', p_code; end if;
  if s.auth_user_id is not null or s.activation_code is null then raise exception 'Nhân viên này đã kích hoạt tài khoản'; end if;
  if s.activation_shown then raise exception 'Mã này đã được xem một lần. Bấm "Cấp lại mã" để lấy mã mới'; end if;
  update public.staff set activation_shown = true where code = p_code;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'staff', p_code, 'ACTIVATION_VIEW', '{}'::jsonb);
  return s.activation_code;
end $$;

create or replace function public.hr_activation_reset(p_code text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform private.assert_perm('hr.activate_code');
  update public.staff set activation_code = lpad((floor(random() * 1000000))::int::text, 6, '0'), activation_shown = false
   where code = p_code and auth_user_id is null and active;
  if not found then raise exception 'Chỉ cấp lại mã cho nhân viên đang hoạt động và chưa kích hoạt'; end if;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'staff', p_code, 'ACTIVATION_RESET', '{}'::jsonb);
end $$;

-- ---------- Bảng giá ----------
create or replace function public.pricing_list() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not (private.has_perm('hr.view') or private.has_perm('pricing.edit')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  return coalesce((select jsonb_agg(jsonb_build_object('code', r.code, 'name', r.name, 'group', r.route_group,
      'minutes', r.duration_min, 'price', r.price, 'max_guests', r.max_guests, 'active', r.active) order by r.code)
    from public.routes r), '[]'::jsonb);
end $$;

create or replace function public.pricing_save(p_code text, p_name text, p_group text, p_minutes int, p_price int,
  p_max_guests int, p_active boolean, p_reason text, p_is_new boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare old public.routes;
begin
  perform private.assert_perm('pricing.edit');
  if p_code !~ '^T[0-9]{2}$' then raise exception 'Mã gói dạng T01…T99'; end if;
  if btrim(coalesce(p_name, '')) = '' or length(p_name) > 200 then raise exception 'Nhập tên gói (tối đa 200 ký tự)'; end if;
  if btrim(coalesce(p_group, '')) = '' then raise exception 'Nhập nhóm gói'; end if;
  if p_minutes is not null and p_minutes not between 5 and 600 then raise exception 'Số phút từ 5 đến 600 (để trống nếu gói theo tuyến)'; end if;
  if p_price is null or p_price < 0 or p_price > 100000000 or p_price % 1000 <> 0 then raise exception 'Giá mỗi xe phải là bội số của 1.000đ'; end if;
  if p_max_guests is null or p_max_guests not between 1 and 99 then raise exception 'Số khách tối đa từ 1 đến 99'; end if;
  if length(btrim(coalesce(p_reason, ''))) < 3 then raise exception 'Sửa bảng giá phải ghi lý do'; end if;
  select * into old from public.routes where code = p_code;
  if p_is_new then
    if found then raise exception 'Mã gói % đã có', p_code; end if;
    insert into public.routes (code, name, route_group, duration_min, price, max_guests, active)
    values (p_code, btrim(p_name), btrim(p_group), p_minutes, p_price, p_max_guests, coalesce(p_active, true));
  else
    if not found then raise exception 'Không tìm thấy gói %', p_code; end if;
    update public.routes set name = btrim(p_name), route_group = btrim(p_group), duration_min = p_minutes, price = p_price,
           max_guests = p_max_guests, active = coalesce(p_active, true) where code = p_code;
  end if;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, old_data, new_data)
  values (public.my_code(), public.my_role()::text, 'routes', p_code, 'PRICING_EDIT',
          case when old.code is null then null else to_jsonb(old) end,
          jsonb_build_object('reason', btrim(p_reason), 'price', p_price, 'minutes', p_minutes, 'active', coalesce(p_active, true)));
end $$;

-- ---------- Quyền thực thi ----------
revoke execute on function public.attendance_checkin(text, double precision, double precision, int), public.attendance_me(),
  public.attendance_report(date), public.attendance_settings_save(text, int, int), public.hr_staff_list(),
  public.hr_staff_save(text, text, text, text, text, text, text, boolean, int, boolean),
  public.hr_staff_set_active(text, boolean, text), public.hr_activation_code(text), public.hr_activation_reset(text),
  public.pricing_list(), public.pricing_save(text, text, text, int, int, int, boolean, text, boolean) from public, anon;
grant execute on function public.attendance_checkin(text, double precision, double precision, int), public.attendance_me(),
  public.attendance_report(date), public.attendance_settings_save(text, int, int), public.hr_staff_list(),
  public.hr_staff_save(text, text, text, text, text, text, text, boolean, int, boolean),
  public.hr_staff_set_active(text, boolean, text), public.hr_activation_code(text), public.hr_activation_reset(text),
  public.pricing_list(), public.pricing_save(text, text, text, int, int, int, boolean, text, boolean) to authenticated;
