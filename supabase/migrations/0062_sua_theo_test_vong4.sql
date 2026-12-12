-- Sửa theo báo cáo test vòng 4 (12/12/2026): khách nước ngoài gõ chữ vào ô SĐT bị từ chối; số quốc tế ngắn (6-7 số) vẫn che được, không rỗng.
create or replace function private.tv_mask(p text) returns text
language sql immutable set search_path = '' as $f$
  select case
    when length(regexp_replace(coalesce(p, ''), '\D', '', 'g')) >= 8
      then left(regexp_replace(p, '\D', '', 'g'), 4) || '***' || right(regexp_replace(p, '\D', '', 'g'), 3)
    when length(regexp_replace(coalesce(p, ''), '\D', '', 'g')) >= 6
      then left(regexp_replace(p, '\D', '', 'g'), 2) || '***' || right(regexp_replace(p, '\D', '', 'g'), 2)
    else ''
  end
$f$;

-- mask_phone (quầy) cũng không trả '***' trơ trụi cho số ngắn
create or replace function private.mask_phone(p text) returns text
language sql immutable set search_path = '' as $f$
  select case
    when coalesce(p, '') = '' then ''
    when length(regexp_replace(p, '\D', '', 'g')) >= 8
      then left(regexp_replace(p, '\D', '', 'g'), 3) || '****' || right(regexp_replace(p, '\D', '', 'g'), 4)
    when length(regexp_replace(p, '\D', '', 'g')) >= 6
      then left(regexp_replace(p, '\D', '', 'g'), 2) || '***' || right(regexp_replace(p, '\D', '', 'g'), 2)
    else '***'
  end
$f$;

create or replace function public.waitlist_add(p_phone text, p_guests int, p_name text default null, p_note text default null, p_foreign boolean default false)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_day date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_phone text := regexp_replace(coalesce(p_phone, ''), '\D', '', 'g');
  v_seq int; v_id uuid;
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
  perform pg_advisory_xact_lock(hashtext('waitlist:' || v_day::text));
  select coalesce(max(seq), 0) + 1 into v_seq from public.waitlist where day = v_day;
  insert into public.waitlist (day, seq, created_by, customer_name, phone, guests, note, is_foreign)
  values (v_day, v_seq, public.my_code(), nullif(btrim(p_name), ''), v_phone, p_guests, nullif(btrim(p_note), ''), coalesce(p_foreign, false))
  returning id into v_id;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'waitlist', v_id::text, 'WAITLIST_ADD',
          jsonb_build_object('seq', v_seq, 'guests', p_guests, 'foreign', coalesce(p_foreign, false)));
  return jsonb_build_object('id', v_id, 'seq', v_seq);
end $$;
