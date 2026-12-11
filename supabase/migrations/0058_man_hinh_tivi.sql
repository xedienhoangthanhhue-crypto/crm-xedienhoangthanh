-- Màn hình tivi cho khách xem lượt: chỉ 3 số cuối SĐT, không tên, không mã đơn. Mở cho người chưa đăng nhập (như trang vé /ve/).
create or replace function public.tv_board() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_day date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  return jsonb_build_object(
    'now', now(),
    'ready', (select count(*)::int from public.driver_status where day = v_day and state = 'cho' and car_code is not null),
    'tickets', coalesce((
      select jsonb_agg(jsonb_build_object('last3', right(regexp_replace(coalesce(o.customer_phone, ''), '\D', '', 'g'), 3),
               'created_at', o.created_at, 'guests', o.guests) order by o.created_at, o.code)
        from public.orders o
       where o.status = 'Chờ điều xe' and coalesce(o.driver_codes, '') = '' and o.created_at > now() - interval '1 day'
    ), '[]'::jsonb),
    'waitlist', coalesce((
      select jsonb_agg(jsonb_build_object('seq', w.seq, 'last3', right(w.phone, 3), 'created_at', w.created_at,
               'called', w.status = 'da_goi') order by w.seq)
        from public.waitlist w where w.day = v_day and w.status in ('cho', 'da_goi')
    ), '[]'::jsonb),
    'returning', coalesce((
      select jsonb_agg(jsonb_build_object('car', v.code, 'location', v.location) order by v.code)
        from public.vehicles v where v.status = 'Sẵn sàng' and v.location like 'Đang về bãi%'
    ), '[]'::jsonb)
  );
end $$;
revoke all on function public.tv_board() from public;
grant execute on function public.tv_board() to anon, authenticated;
