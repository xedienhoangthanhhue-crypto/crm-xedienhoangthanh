-- 0088: tổ trưởng xem SĐT ĐỦ của từng chuyến trong tổ mình (chủ chốt 15/12/2026, ngoại lệ AGENTS 13).
-- Vẫn chỉ chuyến của người cùng tổ, tối đa 400 dòng / 31 ngày, giới hạn tần suất, ghi PHONE_VIEW (không ghi số).

create or replace function public.team_revenue(p_from date default null, p_to date default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_from date := coalesce(p_from, today);
  v_to date := coalesce(p_to, today);
  v_team text;
  v_members jsonb;
  v_trips jsonb;
  v_staff bigint := public.my_staff_id();
  v_hits int;
begin
  perform private.assert_perm('team.revenue');
  select s.team into v_team from public.staff s
   where s.id = public.my_staff_id() and s.active and s.is_leader and s.role = 'lai_xe';
  if v_team is null or btrim(v_team) = '' then
    raise exception 'Bạn chưa được xếp làm tổ trưởng của tổ nào' using errcode = '42501';
  end if;
  if v_from > v_to or v_to > today + 1 or v_from < date '2020-01-01' or v_to - v_from > 30 then
    raise exception 'Khoảng ngày không hợp lệ (tối đa 31 ngày)';
  end if;

  -- Chủ chốt 15/12/2026: tổ trưởng thấy SĐT ĐỦ của chuyến do người trong tổ chạy (ngoại lệ AGENTS 13).
  -- Giới hạn tần suất 30 lần / phút / người, ghi PHONE_VIEW (không ghi số), tối đa 1 dòng / 10 phút / người.
  delete from private.lookup_hits where at < now() - interval '5 minutes';
  select count(*) into v_hits from private.lookup_hits where staff_id = v_staff and at > now() - interval '1 minute';
  if v_hits >= 30 then raise exception 'Xem quá nhanh, chờ một chút rồi thử lại'; end if;
  insert into private.lookup_hits (staff_id) values (v_staff);
  if not exists (select 1 from public.change_log where actor = public.my_code() and op = 'PHONE_VIEW' and tbl = 'team_trips' and at > now() - interval '10 minutes') then
    insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
    values (public.my_code(), public.my_role()::text, 'team_trips', v_team, 'PHONE_VIEW', jsonb_build_object('from', v_from, 'to', v_to));
  end if;

  with o as (
    select x.* from public.orders x
     where x.status in ('Hoàn tất', 'Đang chạy')
       and x.driver_codes in (select st.code from public.staff st where st.team = v_team)
       and (coalesce(x.ended_at, x.started_at, x.created_at) at time zone 'Asia/Ho_Chi_Minh')::date between v_from and v_to
  ), mem as (
    select jsonb_build_object(
      'code', st.code, 'name', st.full_name, 'leader', st.is_leader,
      'trips', count(o.id) filter (where o.status = 'Hoàn tất'),
      'running', count(o.id) filter (where o.status = 'Đang chạy'),
      'guests', coalesce(sum(o.guests) filter (where o.status = 'Hoàn tất'), 0),
      'revenue', coalesce(sum(o.amount + coalesce(o.overtime_amount, 0)) filter (where o.status = 'Hoàn tất'), 0)
    ) as x
    from public.staff st
    left join o on o.driver_codes = st.code
    where st.team = v_team and (st.active or o.id is not null)
    group by st.code, st.full_name, st.is_leader
  ), trp as (
    select jsonb_build_object(
      'code', o.code, 'status', o.status, 'driver_code', o.driver_codes, 'driver', st.full_name,
      'route', o.route_code, 'car', coalesce(nullif(o.vehicle_codes, ''), o.vehicle_code), 'guests', o.guests,
      'amount', o.amount, 'overtime', coalesce(o.overtime_amount, 0), 'paid', o.paid,
      'phone', coalesce(o.customer_phone, ''),
      'at', coalesce(o.ended_at, o.started_at, o.created_at)
    ) as x
    from o
    left join public.staff st on st.code = o.driver_codes
    order by coalesce(o.ended_at, o.started_at, o.created_at) desc
    limit 400
  )
  select coalesce((select jsonb_agg(x order by (x ->> 'revenue')::bigint desc, x ->> 'name') from mem), '[]'::jsonb),
         coalesce((select jsonb_agg(x order by x ->> 'at' desc) from trp), '[]'::jsonb)
    into v_members, v_trips;

  return jsonb_build_object('from', v_from, 'to', v_to, 'team', v_team, 'members', v_members, 'trips', v_trips);
end $$;

revoke execute on function public.team_revenue(date, date) from public, anon;
grant execute on function public.team_revenue(date, date) to authenticated;
