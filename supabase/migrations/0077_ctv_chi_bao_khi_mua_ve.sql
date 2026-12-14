-- 0077: CTV chỉ nhận thông báo khi khách ĐÃ MUA VÉ (chủ chốt 14/12/2026); bỏ thông báo "khách tới quầy".
-- Quầy gõ đủ SĐT vẫn thấy tên CTV (so khớp + nhật ký), nhưng không còn gửi thông báo cho CTV.
create or replace function public.lead_match_phone(p_phone text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_staff bigint := public.my_staff_id();
  v_phone text := regexp_replace(coalesce(p_phone, ''), '\D', '', 'g');
  v_hits int; l record;
begin
  if not (private.has_perm('lead.lookup') or private.has_perm('ticket.sell') or private.has_perm('waitlist.manage')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  if v_staff is null then raise exception 'Tài khoản chưa gắn nhân viên' using errcode = '42501'; end if;
  if v_phone like '84%' and length(v_phone) >= 11 then v_phone := '0' || substr(v_phone, 3); end if;
  if v_phone !~ '^0[0-9]{9}$' then return jsonb_build_object('match', null); end if;
  delete from private.lookup_hits where at < now() - interval '5 minutes';
  select count(*) into v_hits from private.lookup_hits where staff_id = v_staff and at > now() - interval '1 minute';
  if v_hits >= 60 then raise exception 'Tra quá nhanh, chờ một chút rồi tra lại'; end if;
  insert into private.lookup_hits (staff_id) values (v_staff);
  select x.id, x.ctv_code, x.customer_name, x.guests, x.route_code, r.name as route_name, s.full_name as ctv_name, x.created_at
    into l
    from public.ctv_leads x
    left join public.routes r on r.code = x.route_code
    left join public.staff s on s.code = x.ctv_code
   where x.day = (now() at time zone 'Asia/Ho_Chi_Minh')::date and x.status = 'moi' and x.phone = v_phone
   order by x.created_at limit 1;
  if not found then return jsonb_build_object('match', null); end if;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'ctv_leads', l.id::text, 'PHONE_LOOKUP', jsonb_build_object('kind', 'full', 'via', 'lead_match_phone'));
  return jsonb_build_object('match', jsonb_build_object(
    'id', l.id, 'created_at', l.created_at, 'customer_name', l.customer_name, 'phone_masked', left(v_phone, 3) || '****' || right(v_phone, 3),
    'guests', l.guests, 'route_code', l.route_code, 'route_name', l.route_name, 'ctv_code', l.ctv_code, 'ctv_name', l.ctv_name));
end $$;
revoke all on function public.lead_match_phone(text) from public, anon;
grant execute on function public.lead_match_phone(text) to authenticated;
