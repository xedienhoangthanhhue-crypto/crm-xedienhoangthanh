-- 0091: điểm danh RA CA của lái xe cũng là TAN CA (chủ chốt 15/12/2026: bỏ nút Tan ca riêng, chỉ còn một nút Ra ca).
-- Đang có khách thì chưa ra ca được. Ra ca xong: trả xe về bãi sạc, thôi nhận khách hôm nay (giống driver_set_state('tan_ca')).

CREATE OR REPLACE FUNCTION public.attendance_checkin(p_kind text, p_lat double precision, p_lng double precision, p_accuracy integer DEFAULT NULL::integer)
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
    if late <= v_grace then late := 0; end if;
  end if;
  return jsonb_build_object('kind', r.kind, 'at', r.at, 'place', r.note, 'distance_m', r.distance_m, 'late_min', late);
end $function$;
