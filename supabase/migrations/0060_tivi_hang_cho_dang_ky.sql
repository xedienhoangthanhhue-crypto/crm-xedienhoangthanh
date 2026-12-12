-- tv_board: thêm số khách (mỗi người cần mấy xe) và SĐT che kiểu 0352***727 (4 số đầu + 3 số cuối, chủ chốt 12/12/2026).
-- Không có tên, mã đơn, SĐT đầy đủ.
create or replace function private.tv_mask(p text) returns text
language sql immutable set search_path = '' as $f$
  select case when length(regexp_replace(coalesce(p, ''), '\D', '', 'g')) >= 8
    then left(regexp_replace(p, '\D', '', 'g'), 4) || '***' || right(regexp_replace(p, '\D', '', 'g'), 3) else '' end
$f$;
revoke execute on function private.tv_mask(text) from public, anon;

create or replace function public.tv_board() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_day date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  return jsonb_build_object(
    'now', now(),
    'ready', (select count(*)::int from public.driver_status where day = v_day and state = 'cho' and car_code is not null),
    'tickets', coalesce((
      select jsonb_agg(jsonb_build_object('last3', right(regexp_replace(coalesce(o.customer_phone, ''), '\D', '', 'g'), 3), 'mask', private.tv_mask(o.customer_phone),
               'created_at', o.created_at, 'guests', o.guests) order by o.created_at, o.code)
        from public.orders o
       where o.status = 'Chờ điều xe' and coalesce(o.driver_codes, '') = '' and o.created_at > now() - interval '1 day'
    ), '[]'::jsonb),
    'waitlist', coalesce((
      select jsonb_agg(jsonb_build_object('seq', w.seq, 'last3', right(w.phone, 3), 'mask', private.tv_mask(w.phone), 'created_at', w.created_at,
               'called', w.status = 'da_goi', 'guests', w.guests) order by w.seq)
        from public.waitlist w where w.day = v_day and w.status in ('cho', 'da_goi')
    ), '[]'::jsonb),
    'returning', coalesce((
      select jsonb_agg(jsonb_build_object('car', v.code, 'location', v.location) order by v.code)
        from public.vehicles v where v.status = 'Sẵn sàng' and v.location like 'Đang về bãi%'
    ), '[]'::jsonb),
    'running', coalesce((
      select jsonb_agg(jsonb_build_object('car', x.car, 'started_at', x.started_at) order by x.started_at)
        from (select v.code as car, min(o.started_at) as started_at
                from public.vehicles v
                left join public.orders o on o.status = 'Đang chạy' and o.vehicle_codes = v.code
               where v.status = 'Đang chạy' group by v.code) x
    ), '[]'::jsonb)
  );
end $$;
