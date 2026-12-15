-- Chủ chốt 15/12/2026: đoàn nhiều xe vẫn MỖI XE MỘT VÉ, nhưng lái xe QUÉT ĐẦU TIÊN được chọn các lái xe đi cùng
-- (xe đang rảnh, đã vào ca). Lái xe được chọn phải BẤM ĐỒNG Ý thì vé còn lại mới gắn vào xe của họ.
--  * bảng group_invites: lời mời (chỉ đọc/ghi qua RPC, bật RLS không policy)
--  * driver_group_panel(): dữ liệu cho màn lái xe (danh sách chọn, lời mời gửi tới tôi, trả lời của người được mời)
--  * driver_group_invite(drivers[]): người đang chạy vé của đoàn mời tối đa số vé còn thiếu xe
--  * driver_group_answer(id, đồng ý?): người được mời trả lời; đồng ý thì nhận vé còn chờ của đoàn (không cần quét)
--  * giờ bắt đầu của người đồng ý = giờ người mời quét vé (cả đoàn cùng một giờ)
--  * private.start_trip thêm tham số p_op để ghi nhật ký GROUP_ACCEPT thay vì PICKUP_NO_SCAN

drop function if exists private.start_trip(text, text, boolean);

create or replace function private.start_trip(p_code text, p_driver text, p_scanned boolean, p_op text default null)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  d  date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  ds public.driver_status%rowtype;
  o  public.orders%rowtype;
  v  public.vehicles%rowtype;
begin
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));
  select * into ds from public.driver_status where day = d and staff_code = p_driver for update;
  if not found or ds.state = 'tan_ca' then raise exception 'Bạn chưa Vào ca hôm nay. Vào ca và nhận xe trước khi nhận chuyến'; end if;
  if ds.state in ('toi_luot', 'dang_chay') then raise exception 'Bạn đang chở khách, xong chuyến mới nhận chuyến mới'; end if;
  if ds.state = 'tam_nghi' then raise exception 'Bạn đang nghỉ. Bấm "Sẵn sàng" trước khi nhận chuyến'; end if;
  if ds.car_code is null then raise exception 'Chưa nhận xe. Nhận xe (kiểm xe) trước khi nhận chuyến'; end if;

  select * into o from public.orders where code = p_code for update;
  if not found then raise exception 'Không tìm thấy vé %', p_code; end if;
  if o.status <> 'Chờ điều xe' then raise exception 'Vé % đã %, không nhận được', o.code, lower(o.status); end if;
  if coalesce(o.driver_codes, '') <> '' then raise exception 'Vé % đã có xe khác nhận', o.code; end if;

  select * into v from public.vehicles where code = ds.car_code for update;
  if v.status in ('Bảo trì', 'Ngừng', 'Đang chạy', 'Đang sạc') then
    raise exception 'Xe % %, không nhận chuyến được', v.code,
      case v.status when 'Đang chạy' then 'đang chở khách' when 'Bảo trì' then 'đang bảo trì'
                    when 'Đang sạc' then 'đang sạc (nhận lại xe, kiểm xe trước)' else 'đã ngừng chạy' end;
  end if;

  perform set_config('app.queue_sys', '1', true);
  update public.orders
     set status = 'Đang chạy', driver_codes = p_driver, vehicle_codes = ds.car_code, started_at = now(),
         pickup_scanned_at = case when p_scanned then now() end
   where code = p_code;
  update public.driver_status set state = 'dang_chay', order_code = p_code, assigned_at = now() where day = d and staff_code = p_driver;
  update public.vehicles set status = 'Đang chạy', location = 'Đang chạy tuyến (' || p_code || ')', updated_at = now()
   where code = ds.car_code;
  perform set_config('app.queue_sys', '0', true);

  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'orders', p_code,
          coalesce(p_op, case when p_scanned then 'PICKUP_SCAN' else 'PICKUP_NO_SCAN' end),
          jsonb_build_object('car', ds.car_code, 'driver', p_driver));
  return jsonb_build_object('order_code', p_code, 'car', ds.car_code);
end $function$;
revoke all on function private.start_trip(text, text, boolean, text) from public, anon, authenticated;

-- ---------- bảng lời mời ----------
create table if not exists public.group_invites (
  id          bigint generated always as identity primary key,
  group_id    uuid        not null,
  from_code   text        not null,
  to_code     text        not null,
  status      text        not null default 'pending' check (status in ('pending', 'accepted', 'declined', 'expired')),
  order_code  text,
  created_at  timestamptz not null default now(),
  expires_at  timestamptz not null default now() + interval '5 minutes',
  answered_at timestamptz
);
alter table public.group_invites enable row level security;
revoke all on public.group_invites from anon, authenticated;
create index if not exists group_invites_to_idx on public.group_invites (to_code, status);
create index if not exists group_invites_group_idx on public.group_invites (group_id, status);

-- ---------- phát tín hiệu "có thay đổi" cho các máy lái xe tự tải lại ----------
create or replace function private.group_pulse() returns void
language plpgsql security definer set search_path = '' as $$
begin
  begin
    perform realtime.send('{}'::jsonb, 'changed', 'orders-pulse', false);
  exception when others then
    null;
  end;
end $$;
revoke all on function private.group_pulse() from public, anon, authenticated;

-- ---------- bảng điều khiển đoàn cho màn lái xe ----------
create or replace function public.driver_group_panel() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me  text := public.my_code();
  d   date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  ds  public.driver_status%rowtype;
  o   public.orders%rowtype;
  v_remaining int := 0;
  v_pending int := 0;
  v_pick jsonb := null;
  v_in jsonb;
  v_out jsonb := '[]'::jsonb;
begin
  perform private.assert_perm('queue.self');
  if me is null then raise exception 'Tài khoản chưa gắn với nhân sự'; end if;

  -- lời mời gửi tới tôi (còn hạn, vé của đoàn vẫn còn thiếu xe)
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', i.id, 'from_name', coalesce(s.full_name, i.from_code), 'expires_at', i.expires_at,
           'route_name', r.name, 'guests', g.guests) order by i.created_at), '[]'::jsonb)
    into v_in
    from public.group_invites i
    left join public.staff s on s.code = i.from_code
    left join lateral (select o2.route_code, o2.guests from public.orders o2
                        where o2.group_id = i.group_id and o2.status = 'Chờ điều xe' and coalesce(o2.driver_codes, '') = ''
                        order by o2.group_seq limit 1) g on true
    left join public.routes r on r.code = g.route_code
   where i.to_code = me and i.status = 'pending' and i.expires_at > now() and g.route_code is not null;

  select * into ds from public.driver_status where day = d and staff_code = me;
  if found and ds.state = 'dang_chay' and ds.order_code is not null then
    select * into o from public.orders where code = ds.order_code;
    if found and o.group_id is not null then
      select count(*)::int into v_remaining from public.orders x
       where x.group_id = o.group_id and x.status = 'Chờ điều xe' and coalesce(x.driver_codes, '') = '';
      select count(*)::int into v_pending from public.group_invites i
       where i.group_id = o.group_id and i.status = 'pending' and i.expires_at > now();
      select coalesce(jsonb_agg(jsonb_build_object(
               'id', i.id, 'to_name', coalesce(s.full_name, i.to_code), 'status',
               case when i.status = 'pending' and i.expires_at <= now() then 'expired' else i.status end)
             order by i.created_at), '[]'::jsonb)
        into v_out
        from public.group_invites i left join public.staff s on s.code = i.to_code
       where i.group_id = o.group_id and i.from_code = me and i.created_at > now() - interval '1 hour';
      if v_remaining > 0 then
        v_pick := jsonb_build_object(
          'order_code', o.code, 'remaining', v_remaining, 'pending', v_pending,
          'free', greatest(v_remaining - v_pending, 0),
          'candidates', case when v_remaining - v_pending > 0 then coalesce((
              select jsonb_agg(jsonb_build_object('code', t.code, 'name', t.full_name, 'car', t.car_code) order by t.full_name)
                from (
                  select s.code, s.full_name, st.car_code
                    from public.driver_status st
                    join public.staff s on s.code = st.staff_code and s.active and s.role = 'lai_xe'
                    join public.vehicles vh on vh.code = st.car_code
                   where st.day = d and st.state in ('nghi', 'cho') and st.car_code is not null
                     and st.staff_code <> me
                     and vh.status not in ('Bảo trì', 'Ngừng', 'Đang chạy', 'Đang sạc')
                     and not exists (select 1 from public.group_invites i
                                      where i.to_code = st.staff_code and i.status = 'pending' and i.expires_at > now())
                ) t), '[]'::jsonb) else '[]'::jsonb end);
      end if;
    end if;
  end if;
  return jsonb_build_object('pick', v_pick, 'incoming', v_in, 'outgoing', v_out);
end $$;

-- ---------- mời lái xe đi cùng ----------
create or replace function public.driver_group_invite(p_drivers text[]) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me  text := public.my_code();
  d   date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  ds  public.driver_status%rowtype;
  o   public.orders%rowtype;
  v_list text[];
  v_remaining int;
  v_pending int;
  c text;
begin
  perform private.assert_perm('queue.self');
  if me is null then raise exception 'Tài khoản chưa gắn với nhân sự'; end if;
  select array_agg(distinct x) into v_list from unnest(coalesce(p_drivers, '{}'::text[])) as x where nullif(btrim(x), '') is not null;
  if v_list is null or cardinality(v_list) = 0 then raise exception 'Chọn ít nhất một lái xe đi cùng'; end if;

  select * into ds from public.driver_status where day = d and staff_code = me;
  if not found or ds.state <> 'dang_chay' or ds.order_code is null then
    raise exception 'Bạn cần đang chạy một vé của đoàn mới mời được lái xe đi cùng';
  end if;
  select * into o from public.orders where code = ds.order_code;
  if o.group_id is null then raise exception 'Vé này không thuộc đoàn nhiều xe'; end if;

  perform pg_advisory_xact_lock(hashtext('group:' || o.group_id::text));
  select count(*)::int into v_remaining from public.orders x
   where x.group_id = o.group_id and x.status = 'Chờ điều xe' and coalesce(x.driver_codes, '') = '';
  select count(*)::int into v_pending from public.group_invites i
   where i.group_id = o.group_id and i.status = 'pending' and i.expires_at > now();
  if cardinality(v_list) > v_remaining - v_pending then
    raise exception 'Đoàn chỉ còn thiếu % xe, bạn đã chọn %', greatest(v_remaining - v_pending, 0), cardinality(v_list);
  end if;

  foreach c in array v_list loop
    if c = me then raise exception 'Không mời chính mình'; end if;
    if not exists (
         select 1 from public.driver_status st
           join public.staff s on s.code = st.staff_code and s.active and s.role = 'lai_xe'
           join public.vehicles vh on vh.code = st.car_code
          where st.day = d and st.staff_code = c and st.state in ('nghi', 'cho') and st.car_code is not null
            and vh.status not in ('Bảo trì', 'Ngừng', 'Đang chạy', 'Đang sạc')) then
      raise exception 'Lái xe % không rảnh (chưa vào ca, chưa có xe hoặc đang chở khách)', c;
    end if;
    if exists (select 1 from public.group_invites i where i.to_code = c and i.status = 'pending' and i.expires_at > now()) then
      raise exception 'Lái xe % đang có một lời mời khác chưa trả lời', c;
    end if;
    insert into public.group_invites (group_id, from_code, to_code) values (o.group_id, me, c);
    insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
    values (me, public.my_role()::text, 'orders', o.code, 'GROUP_INVITE', jsonb_build_object('to', c));
  end loop;
  perform private.group_pulse();
  return jsonb_build_object('invited', cardinality(v_list));
end $$;

-- ---------- trả lời lời mời ----------
create or replace function public.driver_group_answer(p_invite bigint, p_accept boolean) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me  text := public.my_code();
  i   public.group_invites%rowtype;
  v_code text;
  r   jsonb;
begin
  perform private.assert_perm('queue.self');
  if me is null then raise exception 'Tài khoản chưa gắn với nhân sự'; end if;
  select * into i from public.group_invites where id = p_invite and to_code = me for update;
  if not found then raise exception 'Không tìm thấy lời mời này'; end if;
  if i.status <> 'pending' then raise exception 'Lời mời này đã được trả lời'; end if;
  if i.expires_at <= now() then
    update public.group_invites set status = 'expired', answered_at = now() where id = i.id;
    return jsonb_build_object('result', 'expired');
  end if;

  if not coalesce(p_accept, false) then
    update public.group_invites set status = 'declined', answered_at = now() where id = i.id;
    insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
    values (me, public.my_role()::text, 'group_invites', i.id::text, 'GROUP_DECLINE', jsonb_build_object('from', i.from_code));
    perform private.group_pulse();
    return jsonb_build_object('result', 'declined');
  end if;

  perform pg_advisory_xact_lock(hashtext('group:' || i.group_id::text));
  select code into v_code from public.orders
   where group_id = i.group_id and status = 'Chờ điều xe' and coalesce(driver_codes, '') = ''
   order by group_seq limit 1;
  if v_code is null then
    update public.group_invites set status = 'expired', answered_at = now() where id = i.id;
    return jsonb_build_object('result', 'full');
  end if;
  r := private.start_trip(v_code, me, false, 'GROUP_ACCEPT');
  -- cả đoàn cùng một giờ bắt đầu: lấy giờ máy chủ ghi lúc người mời quét vé (chủ chốt 15/12/2026), người đồng ý chậm không được lợi
  perform set_config('app.queue_sys', '1', true);
  update public.orders o
     set started_at = least(o.started_at, coalesce((
           select min(l.started_at) from public.orders l
            where l.group_id = i.group_id and l.driver_codes = i.from_code and l.started_at is not null), o.started_at))
   where o.code = v_code;
  perform set_config('app.queue_sys', '0', true);
  update public.group_invites set status = 'accepted', answered_at = now(), order_code = v_code where id = i.id;
  perform private.group_pulse();
  return jsonb_build_object('result', 'accepted', 'order_code', v_code, 'car', r ->> 'car');
end $$;

revoke execute on function public.driver_group_panel(), public.driver_group_invite(text[]), public.driver_group_answer(bigint, boolean)
  from public, anon;
grant execute on function public.driver_group_panel(), public.driver_group_invite(text[]), public.driver_group_answer(bigint, boolean)
  to authenticated;
