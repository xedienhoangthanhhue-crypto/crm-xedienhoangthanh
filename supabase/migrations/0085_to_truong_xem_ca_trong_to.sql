-- 0085: Tổ trưởng xem giờ vào / ra ca của từng người TRONG TỔ MÌNH (chỉ đọc, không SĐT, không toạ độ).
-- Quyền riêng `team.view` gán cho vai trò phụ `to_truong` (cộng thêm cho lái xe có is_leader).
-- Máy chủ chỉ trả người cùng `staff.team` với người gọi; người không phải tổ trưởng hoặc chưa có tổ thì bị từ chối.

-- permissions:begin
insert into public.permissions (key, module_key, name, sensitive) values
  ('team.view', 'nhan_su', 'Tổ trưởng xem giờ vào / ra ca của người trong tổ mình', false)
on conflict (key) do nothing;
-- permissions:end
insert into public.role_permissions (role_key, perm_key) values ('to_truong', 'team.view')
on conflict do nothing;

create or replace function public.team_board(p_day date default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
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
    where s.team = v_team and (s.active or a.vao is not null)
  ) q;

  return jsonb_build_object('day', d, 'now', now(), 'start', to_char(v_start, 'HH24:MI'),
                            'team', v_team, 'people', v_people, 'cars', '[]'::jsonb);
end $$;

revoke execute on function public.team_board(date) from public, anon;
grant execute on function public.team_board(date) to authenticated;
