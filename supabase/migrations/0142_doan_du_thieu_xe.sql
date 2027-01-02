-- Lái xe đang chạy vé của đoàn nhiều xe thấy rõ đoàn đủ hay còn thiếu mấy xe (chủ duyệt 02/01/2027).
-- Chỉ thêm khoá "team" vào kết quả driver_group_panel(); phần cũ giữ nguyên. Không có SĐT, tên khách.
CREATE OR REPLACE FUNCTION public.driver_group_panel()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  v_team jsonb := null;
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
      -- đoàn có mấy xe, còn thiếu mấy, xe nào đã nhận vé
      select jsonb_build_object('size', count(*)::int, 'remaining', v_remaining,
               'cars', coalesce(jsonb_agg(x.vehicle_codes order by x.group_seq)
                                filter (where coalesce(x.vehicle_codes, '') <> ''), '[]'::jsonb))
        into v_team
        from public.orders x where x.group_id = o.group_id and x.status <> 'Hủy';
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
  return jsonb_build_object('pick', v_pick, 'incoming', v_in, 'outgoing', v_out, 'team', v_team);
end $function$;
 
revoke execute on function public.driver_group_panel() from public, anon;
grant execute on function public.driver_group_panel() to authenticated;
