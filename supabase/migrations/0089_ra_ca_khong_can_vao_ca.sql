-- 0089: cho điểm danh RA CA dù hôm nay chưa VÀO CA (chủ chốt 15/12/2026: sáng chưa điểm danh nên chị lái xe không ra ca được).
-- Chỉ bỏ điều kiện "phải vào ca trước"; vẫn chặn bấm ra ca hai lần và vẫn kiểm vị trí như cũ.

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
begin
  if public.my_staff_id() is null then raise exception 'Tài khoản chưa gắn nhân viên' using errcode = '42501'; end if;
  if p_kind not in ('vao', 'ra') then raise exception 'Chọn vào ca hoặc ra ca'; end if;
  select kind into last_kind from public.attendance
   where staff_code = me and (at at time zone 'Asia/Ho_Chi_Minh')::date = d order by at desc limit 1;
  if last_kind = p_kind then
    raise exception '%', case p_kind when 'vao' then 'Bạn đã điểm danh vào ca rồi' else 'Bạn đã điểm danh ra ca rồi' end;
  end if;
  -- 15/12/2026: ai chưa vào ca (vd hôm điểm danh còn tắt) vẫn được ra ca; ca làm hiện giờ ra, thiếu giờ vào.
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
end $function$;
