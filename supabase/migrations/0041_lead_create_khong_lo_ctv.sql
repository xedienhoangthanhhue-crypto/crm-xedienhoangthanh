-- Rà soát: lead_create không tiết lộ CTV đang giữ khách, có giới hạn tần suất.

create or replace function public.lead_create(
  p_phone text, p_name text, p_guests int, p_route_code text, p_note text default null
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_phone text;
  v_ctv   text := public.my_code();
  v_dup   record;
  v_id    uuid;
begin
  perform private.assert_perm('lead.create');
  v_phone := regexp_replace(coalesce(p_phone, ''), '\D', '', 'g');
  if v_phone like '84%' and length(v_phone) >= 11 then v_phone := '0' || substr(v_phone, 3); end if;
  if v_phone !~ '^0[0-9]{9}$' then raise exception 'Số điện thoại khách chưa đúng (10 số, bắt đầu bằng 0)'; end if;
  if p_guests is null or p_guests < 1 or p_guests > 99 then raise exception 'Số khách phải từ 1 đến 99'; end if;
  if p_route_code is not null and not exists (select 1 from public.routes where code = p_route_code and active) then
    raise exception 'Gói % không còn bán', p_route_code;
  end if;

  -- giới hạn tần suất: không dùng làm công cụ dò SĐT khách của CTV khác
  delete from private.lookup_hits where at < now() - interval '5 minutes';
  if (select count(*) from private.lookup_hits where staff_id = public.my_staff_id() and at > now() - interval '1 minute') >= 30 then
    raise exception 'Ghi quá nhanh, chờ một chút rồi thử lại';
  end if;
  insert into private.lookup_hits (staff_id) values (public.my_staff_id());

  select l.ctv_code, l.created_at into v_dup from public.ctv_leads l
   where l.day = (now() at time zone 'Asia/Ho_Chi_Minh')::date and l.phone = v_phone and l.status = 'moi';
  if found then
    raise exception 'Khách này đã được ghi hôm nay, liên hệ quầy vé nếu cần xác nhận';
  end if;

  insert into public.ctv_leads (ctv_code, customer_name, phone, guests, route_code, note)
  values (v_ctv, nullif(btrim(p_name), ''), v_phone, p_guests, p_route_code, nullif(btrim(p_note), ''))
  returning id into v_id;
  return jsonb_build_object('id', v_id);
exception when unique_violation then
  raise exception 'Khách này vừa được CTV khác ghi, kiểm tra lại số điện thoại';
end $$;
