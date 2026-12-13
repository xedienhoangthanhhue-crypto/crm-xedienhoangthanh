-- 0068: màn "Ca làm hôm nay" cho bên quản lý xe (bác Sử, anh Thạnh): ai đi làm, giờ vào / ra, ai chạy xe nào, bao nhiêu người trong ca.
-- Chỉ ĐỌC. Không có SĐT, toạ độ. Quyền riêng `shift.view`, không vai trò nào có sẵn (trừ Giám đốc), gán cho từng người.

-- permissions:begin
insert into public.permissions (key, module_key, name, sensitive) values
  ('shift.view', 'nhan_su', 'Xem ca làm hôm nay: ai đi làm, giờ vào ra, ai chạy xe nào', false)
on conflict (key) do nothing;
-- permissions:end
insert into public.role_permissions (role_key, perm_key) values ('giam_doc', 'shift.view')
on conflict do nothing;

create or replace function public.shift_board(p_day date default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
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
    where (s.active and s.role in ('lai_xe', 'ban_ve')) or a.vao is not null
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
end $$;

revoke execute on function public.shift_board(date) from public, anon;
grant execute on function public.shift_board(date) to authenticated;
