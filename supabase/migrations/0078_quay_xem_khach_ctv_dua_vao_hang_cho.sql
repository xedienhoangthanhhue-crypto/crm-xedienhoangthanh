-- 0078: Quầy xem danh sách khách CTV hôm nay (SĐT che), tra theo 3 số cuối / số đủ / tên, và đưa khách vào hàng chờ.
-- Không đụng bảng nào mới: chỉ 2 RPC. SĐT đủ không rời DB (AGENTS 13, 30).

create or replace function public.lead_board(p_q text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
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
  if v_q <> '' then
    delete from private.lookup_hits where at < now() - interval '5 minutes';
    select count(*) into v_hits from private.lookup_hits where staff_id = v_staff and at > now() - interval '1 minute';
    if v_hits >= 60 then raise exception 'Tra quá nhanh, chờ một chút rồi tra lại'; end if;
    insert into private.lookup_hits (staff_id) values (v_staff);
  end if;
  select coalesce(jsonb_agg(x order by x.created_at desc), '[]'::jsonb) into v_rows from (
    select l.id, l.created_at, l.customer_name,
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
end $$;
revoke all on function public.lead_board(text) from public, anon;
grant execute on function public.lead_board(text) to authenticated;

create or replace function public.lead_to_waitlist(p_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_day date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  l record; v_seq int; v_id uuid; v_ctv text;
begin
  perform private.assert_perm('waitlist.manage');
  select * into l from public.ctv_leads where id = p_id and day = v_day;
  if not found then raise exception 'Không tìm thấy khách CTV này hôm nay'; end if;
  if l.status <> 'moi' then raise exception 'Khách này đã mua vé hoặc đã bị hủy, không đưa vào hàng chờ được'; end if;
  if exists (select 1 from public.waitlist where day = v_day and phone = l.phone and status in ('cho', 'da_goi')) then
    raise exception 'Khách này đã đăng ký chờ rồi';
  end if;
  select full_name into v_ctv from public.staff where code = l.ctv_code;
  perform pg_advisory_xact_lock(hashtext('waitlist:' || v_day::text));
  select coalesce(max(seq), 0) + 1 into v_seq from public.waitlist where day = v_day;
  insert into public.waitlist (day, seq, created_by, customer_name, phone, guests, note, is_foreign)
  values (v_day, v_seq, public.my_code(), l.customer_name, l.phone, l.guests,
          left('Khách CTV ' || coalesce(v_ctv, l.ctv_code) || coalesce(' · ' || nullif(btrim(l.note), ''), ''), 300), false)
  returning id into v_id;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'waitlist', v_id::text, 'WAITLIST_ADD',
          jsonb_build_object('seq', v_seq, 'guests', l.guests, 'from_lead', l.id));
  return jsonb_build_object('id', v_id, 'seq', v_seq);
end $$;
revoke all on function public.lead_to_waitlist(uuid) from public, anon;
grant execute on function public.lead_to_waitlist(uuid) to authenticated;
