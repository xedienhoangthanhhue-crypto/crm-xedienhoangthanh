-- Hàng chờ đăng ký: quầy gõ SĐT trùng khách CTV đã giữ chỗ hôm nay thì dòng chờ hiện luôn tên CTV và gói (chủ yêu cầu 01/01/2027).
-- Chữ ký hàm giữ nguyên nên bản app cũ vẫn chạy.
CREATE OR REPLACE FUNCTION public.waitlist_add(p_phone text, p_guests integer, p_name text DEFAULT NULL::text, p_note text DEFAULT NULL::text, p_foreign boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_day date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_phone text := regexp_replace(coalesce(p_phone, ''), '\D', '', 'g');
  v_seq int; v_id uuid; v_first_id uuid; v_first_seq int; v_gid uuid := gen_random_uuid(); v_n int; v_i int; v_g int;
  v_ctv text; v_route text; v_lead_name text;
begin
  perform private.assert_perm('waitlist.manage');
  if coalesce(p_foreign, false) then
    if coalesce(p_phone, '') ~ '[[:alpha:]]' then raise exception 'Số điện thoại / WhatsApp chỉ gồm chữ số, dấu + và khoảng trắng — ghi chú đặc điểm khách vào ô Tên'; end if;
    if v_phone <> '' and v_phone !~ '^[0-9]{6,15}$' then raise exception 'Số điện thoại / WhatsApp của khách chưa đúng (6 đến 15 số) — hoặc để trống'; end if;
    v_phone := nullif(v_phone, '');
  else
    if v_phone like '84%' and length(v_phone) >= 11 then v_phone := '0' || substr(v_phone, 3); end if;
    if v_phone !~ '^0[0-9]{9}$' then raise exception 'Số điện thoại khách chưa đúng (10 số, bắt đầu bằng 0)'; end if;
  end if;
  if p_guests is null or p_guests < 1 or p_guests > 99 then raise exception 'Số khách phải từ 1 đến 99'; end if;
  if v_phone is not null and exists (select 1 from public.waitlist where day = v_day and phone = v_phone and status in ('cho', 'da_goi')) then
    raise exception 'Khách này đã đăng ký chờ rồi';
  end if;
  -- Trùng SĐT khách CTV giữ chỗ hôm nay: ghi luôn CTV + gói vào dòng chờ (lúc bán sell_order vẫn tự dò lại theo SĐT)
  if v_phone is not null then
    select l.ctv_code, l.route_code, l.customer_name into v_ctv, v_route, v_lead_name
      from public.ctv_leads l where l.day = v_day and l.phone = v_phone and l.status = 'moi' order by l.created_at limit 1;
  end if;
  perform pg_advisory_xact_lock(hashtext('waitlist:' || v_day::text));
  v_n := ceil(p_guests / 7.0)::int;
  for v_i in 1..v_n loop
    select coalesce(max(seq), 0) + 1 into v_seq from public.waitlist where day = v_day;
    v_g := least(7, p_guests - (v_i - 1) * 7);
    insert into public.waitlist (day, seq, created_by, customer_name, phone, guests, note, is_foreign, route_code, ctv_code, group_id, group_seq, group_size)
    values (v_day, v_seq, public.my_code(), coalesce(nullif(btrim(p_name), ''), v_lead_name), v_phone, v_g, nullif(btrim(p_note), ''), coalesce(p_foreign, false), v_route, v_ctv, v_gid, v_i, v_n)
    returning id into v_id;
    if v_i = 1 then v_first_id := v_id; v_first_seq := v_seq; end if;
    insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
    values (public.my_code(), public.my_role()::text, 'waitlist', v_id::text, 'WAITLIST_ADD',
            jsonb_build_object('seq', v_seq, 'guests', v_g, 'foreign', coalesce(p_foreign, false), 'group_seq', v_i, 'group_size', v_n));
  end loop;
  return jsonb_build_object('id', v_first_id, 'seq', v_first_seq);
end $function$;
revoke execute on function public.waitlist_add(text, integer, text, text, boolean) from public, anon;
grant execute on function public.waitlist_add(text, integer, text, text, boolean) to authenticated;
