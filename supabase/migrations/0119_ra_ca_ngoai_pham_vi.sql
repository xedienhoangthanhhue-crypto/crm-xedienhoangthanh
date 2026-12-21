-- 0119: RA CA ở đâu cũng được (chủ chốt 21/12/2026), NHƯNG ngoài phạm vi bãi điểm danh (hoặc không lấy được vị trí)
-- thì phải nhập LÝ DO; hệ thống ghi chú "Ra ca ngoài phạm vi: cách <bãi> N m. Lý do: ..." để quản lý xem.
-- VÀO CA vẫn phải ở trong phạm vi. Lý do đi từ attendance_checkin (p_reason) sang trigger qua cấu hình phiên app.att_reason.
create or replace function public.attendance_fill() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_role text := public.my_role()::text;
  n record;
  v_reason text := btrim(coalesce(nullif(current_setting('app.att_reason', true), ''), ''));
begin
  new.at := now();
  new.staff_code := (select code from public.staff where id = public.my_staff_id());
  if new.staff_code is null then raise exception 'Tài khoản chưa gắn nhân viên'; end if;
  if private.att_skip(new.staff_code) then
    new.lat := coalesce(new.lat, 0);
    new.lng := coalesce(new.lng, 0);
    new.distance_m := 0;
    new.note := case when new.staff_code like 'TEST-%' then 'Tài khoản thử (bỏ qua vị trí)' else 'Chủ cho miễn định vị hôm nay' end;
    return new;
  end if;
  -- Ra ca không lấy được vị trí (tắt GPS...) vẫn cho ra, ghi chú rõ
  if new.kind = 'ra' and (new.lat is null or new.lng is null) then
    if length(v_reason) < 3 then raise exception 'Ra ca không có vị trí phải ghi lý do'; end if;
    new.lat := coalesce(new.lat, 0);
    new.lng := coalesce(new.lng, 0);
    new.distance_m := null;
    new.note := 'Ra ca không lấy được vị trí. Lý do: ' || left(v_reason, 200);
    return new;
  end if;
  if new.lat is null or new.lng is null then raise exception 'Cần bật định vị để điểm danh'; end if;
  if new.lat not between -90 and 90 or new.lng not between -180 and 180 then raise exception 'Toạ độ không hợp lệ'; end if;
  select * into n from private.att_nearest(v_role, new.lat, new.lng);
  new.distance_m := round(n.dist);
  if n.dist > n.radius then
    if new.kind = 'ra' then
      if length(v_reason) < 3 then raise exception 'Ra ca ngoài phạm vi phải ghi lý do'; end if;
      new.note := 'Ra ca ngoài phạm vi: cách ' || n.place || ' ' || round(n.dist) || ' m. Lý do: ' || left(v_reason, 200);
      return new;
    end if;
    raise exception 'Bạn đang cách % khoảng % m, cần ở trong bán kính % m để điểm danh', n.place, round(n.dist), round(n.radius);
  end if;
  new.note := n.place;
  return new;
end $$;

-- thêm tham số lý do: bỏ bản 4 tham số để khỏi trùng chữ ký
drop function if exists public.attendance_checkin(text, double precision, double precision, integer);
create or replace function public.attendance_checkin(p_kind text, p_lat double precision, p_lng double precision, p_accuracy integer default null, p_reason text default null)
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
  perform set_config('app.att_reason', left(btrim(coalesce(p_reason, '')), 200), true);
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
    if late <= v_grace then late := 0; end if;
  end if;
  return jsonb_build_object('kind', r.kind, 'at', r.at, 'place', r.note, 'distance_m', r.distance_m, 'late_min', late);
end $function$;

revoke execute on function public.attendance_checkin(text, double precision, double precision, integer, text) from public, anon;
grant execute on function public.attendance_checkin(text, double precision, double precision, integer, text) to authenticated;
