-- 0084: màn Ca làm hôm nay đếm thêm nhân viên Kỹ thuật (chủ chốt 15/12/2026). Chỉ đổi danh sách người được đếm, không đổi quyền.
CREATE OR REPLACE FUNCTION public.shift_board(p_day date DEFAULT NULL::date)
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
      'late_min', case when a.vao is null then 0 else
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
end $function$;
