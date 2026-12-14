-- 0072: lái xe xem chéo nhau (chủ chốt 14/12/2026): ai đang chở khách, đi lúc nào, bao lâu nữa trả, trả ở đâu,
-- và các chuyến đã chạy trong ngày. KHÔNG có SĐT / tên khách / tiền / toạ độ (AGENTS 9, 13).
-- Điểm trả và giờ về bãi tự cập nhật khi lái xe bấm "Đã trả khách" (không có nút báo riêng).

-- Số phút về bãi theo điểm trả (lấy điểm lâu nhất); null nếu không biết điểm
create or replace function private.return_min(p_places text) returns int
language plpgsql stable security definer set search_path = '' as $$
declare cfg text; part text; nm text; mins int; best int;
begin
  select value into cfg from public.app_settings where key = 'dropoff_return_min';
  if coalesce(p_places, '') = '' or coalesce(cfg, '') = '' then return null; end if;
  foreach part in array string_to_array(cfg, '|') loop
    nm := btrim(split_part(part, '=', 1));
    mins := nullif(regexp_replace(split_part(part, '=', 2), '\D', '', 'g'), '')::int;
    if nm <> '' and mins is not null and position(nm in p_places) > 0 then best := greatest(coalesce(best, 0), mins); end if;
  end loop;
  return best;
end $$;
revoke all on function private.return_min(text) from public, anon, authenticated;

create or replace function public.driver_board() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  d  date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  d0 timestamptz := ((now() at time zone 'Asia/Ho_Chi_Minh')::date)::timestamp at time zone 'Asia/Ho_Chi_Minh';
  run jsonb; trips jsonb;
begin
  if not (private.has_perm('queue.self') or private.has_perm('queue.reorder') or private.has_perm('queue.view')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
           'staff_code', x.staff_code, 'full_name', s.full_name, 'team', s.team, 'car_code', x.car_code,
           'route_name', r.name, 'duration_min', r.duration_min, 'guests', o.guests, 'started_at', o.started_at,
           'dropoff_place', nullif(o.dropoff_place, ''), 'return_min', private.return_min(o.dropoff_place)
         ) order by o.started_at), '[]'::jsonb)
    into run
    from public.driver_status x
    join public.staff s on s.code = x.staff_code
    join public.orders o on o.code = x.order_code
    left join public.routes r on r.code = o.route_code
   where x.day = d and x.state = 'dang_chay' and x.order_code is not null;

  select coalesce(jsonb_agg(t.j order by t.started_at desc), '[]'::jsonb) into trips from (
    select o.started_at, jsonb_build_object(
             'staff_code', dc.code, 'full_name', s.full_name, 'car_code', nullif(replace(coalesce(o.vehicle_codes, o.vehicle_code, ''), ' ', ''), ''),
             'route_name', r.name, 'guests', o.guests, 'started_at', o.started_at, 'dropoff_at', o.dropoff_at,
             'dropoff_place', nullif(o.dropoff_place, ''), 'status', o.status) as j
      from public.orders o
      cross join lateral unnest(string_to_array(replace(coalesce(o.driver_codes, ''), ' ', ''), ',')) as dc(code)
      join public.staff s on s.code = dc.code
      left join public.routes r on r.code = o.route_code
     where o.started_at >= d0 and o.started_at < d0 + interval '1 day' and o.status in ('Đang chạy', 'Hoàn tất') and dc.code <> ''
     order by o.started_at desc limit 400
  ) t;

  return jsonb_build_object('now', now(), 'me', public.my_code(), 'running', run, 'trips', trips);
end $$;
revoke all on function public.driver_board() from public, anon;
grant execute on function public.driver_board() to authenticated;
