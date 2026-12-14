-- 0083: quầy vé xem SĐT ĐỦ của khách CTV ở bảng "Khách CTV hôm nay" (chủ chốt 14/12/2026, ngoại lệ AGENTS 13).
-- Vẫn kiểm quyền, giới hạn 60 lần / phút / người, ghi change_log PHONE_VIEW (không ghi số). Các màn khác vẫn che.
CREATE OR REPLACE FUNCTION public.lead_board(p_q text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_day date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_staff bigint := public.my_staff_id();
  v_q text := btrim(coalesce(p_q, ''));
  v_digits text := regexp_replace(coalesce(p_q, ''), '\D', '', 'g');
  v_hits int; v_rows jsonb;
begin
  if not (private.has_perm('lead.lookup') or private.has_perm('ticket.sell') or private.has_perm('waitlist.manage')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  if v_staff is null then raise exception 'Tài khoản chưa gắn nhân viên' using errcode = '42501'; end if;
  if v_digits like '84%' and length(v_digits) >= 11 then v_digits := '0' || substr(v_digits, 3); end if;
  begin
    delete from private.lookup_hits where at < now() - interval '5 minutes';
    select count(*) into v_hits from private.lookup_hits where staff_id = v_staff and at > now() - interval '1 minute';
    if v_hits >= 60 then raise exception 'Tra quá nhanh, chờ một chút rồi tra lại'; end if;
    insert into private.lookup_hits (staff_id) values (v_staff);
  end;
  -- Chủ chốt 14/12/2026: quầy thấy SĐT đủ của khách CTV ở bảng này. Ghi nhật ký PHONE_VIEW (không ghi số), tối đa 1 dòng / 10 phút / người.
  if not exists (select 1 from public.change_log where actor = public.my_code() and op = 'PHONE_VIEW' and tbl = 'ctv_leads' and at > now() - interval '10 minutes') then
    insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
    values (public.my_code(), public.my_role()::text, 'ctv_leads', v_day::text, 'PHONE_VIEW', jsonb_build_object('search', v_q <> ''));
  end if;
  select coalesce(jsonb_agg(x order by x.created_at desc), '[]'::jsonb) into v_rows from (
    select l.id, l.created_at, l.customer_name, l.phone,
           left(l.phone, 3) || '****' || right(l.phone, 3) as phone_masked,
           l.guests, l.route_code, r.name as route_name, l.ctv_code, s.full_name as ctv_name,
           l.status, l.order_code, l.note,
           exists (select 1 from public.waitlist w where w.day = v_day and w.phone = l.phone and w.status in ('cho', 'da_goi')) as in_waitlist
      from public.ctv_leads l
      left join public.routes r on r.code = l.route_code
      left join public.staff s on s.code = l.ctv_code
     where l.day = v_day
       and l.status in ('moi', 'da_mua')
       and (
         v_q = ''
         or (length(v_digits) >= 3 and right(l.phone, length(v_digits)) = v_digits)
         or (v_digits = '' and (position(lower(v_q) in lower(coalesce(l.customer_name, ''))) > 0
                                or position(lower(v_q) in lower(coalesce(s.full_name, ''))) > 0))
       )
     order by l.created_at desc
     limit 200
  ) x;
  return jsonb_build_object('rows', v_rows);
end $function$;
