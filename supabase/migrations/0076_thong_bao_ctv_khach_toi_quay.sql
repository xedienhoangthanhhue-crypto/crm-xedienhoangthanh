-- 0076: khách CTV tới quầy → hiện tên CTV + thông báo cho CTV; khách mua vé → thông báo cho CTV (chủ chốt 14/12/2026, cách A: thông báo trong ứng dụng).
-- Quầy gõ ĐỦ SĐT ở Bán nhanh / Hàng chờ: nếu trùng khách CTV giữ chỗ hôm nay thì hiện tên CTV và báo CTV "khách đã tới quầy" (một lần / khách).
-- Bán vé cho khách trùng SĐT với khách CTV giữ chỗ: máy chủ tự gắn CTV (hoa hồng) dù quầy không bấm chọn, rồi báo CTV "khách đã mua vé".

create table if not exists public.ctv_notifications (
  id         uuid primary key default gen_random_uuid(),
  ctv_code   text not null,
  lead_id    uuid not null references public.ctv_leads (id),
  kind       text not null check (kind in ('toi_quay', 'da_mua')),
  message    text not null,
  order_code text,
  created_at timestamptz not null default now(),
  read_at    timestamptz,
  unique (lead_id, kind)
);
create index if not exists ctv_notifications_idx on public.ctv_notifications (ctv_code, created_at desc);
alter table public.ctv_notifications enable row level security;
create policy ctv_notifications_read on public.ctv_notifications for select to authenticated
  using (ctv_code = public.my_code() or public.my_role() = 'giam_doc');
revoke all on public.ctv_notifications from anon, authenticated;
grant select on public.ctv_notifications to authenticated;

-- Khách mua vé → báo CTV
create or replace function private.lead_bought_notify() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.status = 'da_mua' and old.status is distinct from 'da_mua' then
    insert into public.ctv_notifications (ctv_code, lead_id, kind, message, order_code)
    values (new.ctv_code, new.id, 'da_mua',
            'Khách ' || coalesce(nullif(new.customer_name, ''), 'của bạn') || ' (' || left(new.phone, 3) || '****' || right(new.phone, 3)
              || ') đã mua vé' || coalesce(' ' || new.order_code, ''), new.order_code)
    on conflict (lead_id, kind) do nothing;
  end if;
  return null;
end $$;
drop trigger if exists ctv_leads_bought_notify on public.ctv_leads;
create trigger ctv_leads_bought_notify after update on public.ctv_leads
  for each row execute function private.lead_bought_notify();

-- Quầy gõ đủ SĐT: có trùng khách CTV giữ chỗ hôm nay không? Trùng thì báo CTV (một lần / khách). Chỉ trả SĐT che.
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
  insert into public.ctv_notifications (ctv_code, lead_id, kind, message)
  values (l.ctv_code, l.id, 'toi_quay',
          'Khách ' || coalesce(nullif(l.customer_name, ''), 'của bạn') || ' (' || left(v_phone, 3) || '****' || right(v_phone, 3)
            || ') đã tới quầy')
  on conflict (lead_id, kind) do nothing;
  return jsonb_build_object('match', jsonb_build_object(
    'id', l.id, 'created_at', l.created_at, 'customer_name', l.customer_name, 'phone_masked', left(v_phone, 3) || '****' || right(v_phone, 3),
    'guests', l.guests, 'route_code', l.route_code, 'route_name', l.route_name, 'ctv_code', l.ctv_code, 'ctv_name', l.ctv_name));
end $$;
revoke all on function public.lead_match_phone(text) from public, anon;
grant execute on function public.lead_match_phone(text) to authenticated;

-- CTV đọc thông báo của mình / đánh dấu đã đọc
create or replace function public.my_notifications() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.assert_perm('lead.create');
  return jsonb_build_object('unread', (select count(*)::int from public.ctv_notifications where ctv_code = public.my_code() and read_at is null),
    'rows', coalesce((select jsonb_agg(jsonb_build_object('id', n.id, 'kind', n.kind, 'message', n.message, 'order_code', n.order_code,
                                                          'created_at', n.created_at, 'read', n.read_at is not null) order by n.created_at desc)
                        from (select * from public.ctv_notifications where ctv_code = public.my_code() order by created_at desc limit 30) n), '[]'::jsonb));
end $$;
revoke all on function public.my_notifications() from public, anon;
grant execute on function public.my_notifications() to authenticated;

create or replace function public.notifications_mark_read() returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform private.assert_perm('lead.create');
  update public.ctv_notifications set read_at = now() where ctv_code = public.my_code() and read_at is null;
end $$;
revoke all on function public.notifications_mark_read() from public, anon;
grant execute on function public.notifications_mark_read() to authenticated;

CREATE OR REPLACE FUNCTION public.sell_order(p_request_id uuid, p_counter text, p_guests integer, p_route_code text, p_payment text, p_source text DEFAULT 'Khách tự đến'::text, p_ctv_code text DEFAULT NULL::text, p_customer_name text DEFAULT NULL::text, p_phone text DEFAULT NULL::text, p_invoice jsonb DEFAULT NULL::jsonb, p_lead_id uuid DEFAULT NULL::uuid, p_waitlist_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_today   date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_route   record;
  v_lead    record;
  v_pn      text;
  v_wl      record;
  v_vehicles int;
  v_code    text;
  v_codes   text[] := '{}';
  v_group   uuid := gen_random_uuid();
  v_phone   text;
  v_inv_company text; v_inv_tax text; v_inv_addr text; v_inv_phone text;
  v_existing record;
  v_i       int;
  v_g       int;
  v_total   int;
begin
  perform private.assert_perm('ticket.sell');

  if p_request_id is null then raise exception 'Thiếu mã chống bấm đúp, tải lại trang rồi bán lại'; end if;
  perform pg_advisory_xact_lock(hashtextextended('sell:' || p_request_id::text, 0));
  select code, group_id into v_existing from public.orders where request_id = p_request_id;
  if found then
    select array_agg(o.code order by coalesce(o.group_seq, 1), o.code), sum(o.amount)::int, count(*)::int
      into v_codes, v_total, v_vehicles
      from public.orders o
     where o.code = v_existing.code or (v_existing.group_id is not null and o.group_id = v_existing.group_id);
    return jsonb_build_object('code', v_codes[1], 'codes', to_jsonb(v_codes), 'amount', v_total, 'vehicles', v_vehicles,
      'vehicle_codes', '', 'driver_codes', '', 'status', 'Chờ điều xe', 'duplicate', true);
  end if;

  if p_counter not in ('Sau Điện Thái Hòa', 'Cửa Hiển Nhơn') then raise exception 'Chọn quầy bán vé'; end if;
  if p_guests is null or p_guests < 1 or p_guests > 99 then raise exception 'Số khách phải từ 1 đến 99'; end if;
  if p_payment not in ('Tiền mặt', 'Chuyển khoản QR') then raise exception 'Chọn cách thanh toán'; end if;
  if p_source not in ('Khách tự đến', 'HDV đặt trước', 'Khách đoàn', 'CTV', 'TikTok', 'Facebook') then
    raise exception 'Nguồn khách không hợp lệ';
  end if;

  select code, name, price, active into v_route from public.routes where code = p_route_code;
  if not found or not v_route.active then raise exception 'Gói % không còn bán', p_route_code; end if;

  -- Khách CTV giữ chỗ: khoá lead trong CÙNG giao dịch, lấy SĐT + CTV từ lead (client không gửi SĐT đã che lên)
  if p_lead_id is not null then
    select id, ctv_code, phone, customer_name into v_lead from public.ctv_leads
     where id = p_lead_id and status = 'moi' and day = v_today for update;
    if not found then raise exception 'Khách này vừa được quầy khác bán hoặc đã hết hạn'; end if;
    p_source := 'CTV';
    p_ctv_code := v_lead.ctv_code;
    p_phone := v_lead.phone;
    p_customer_name := coalesce(nullif(btrim(p_customer_name), ''), v_lead.customer_name);
  end if;

  -- Hàng chờ đăng ký: khoá dòng, lấy SĐT + tên từ đó (client không gửi SĐT)
  if p_waitlist_id is not null then
    if p_lead_id is not null then raise exception 'Chọn một trong hai: khách CTV hoặc khách hàng chờ'; end if;
    select id, phone, customer_name into v_wl from public.waitlist
     where id = p_waitlist_id and status in ('cho', 'da_goi') for update;
    if not found then raise exception 'Khách này vừa được bán hoặc đã rời hàng chờ'; end if;
    p_phone := v_wl.phone;
    p_customer_name := coalesce(nullif(btrim(p_customer_name), ''), v_wl.customer_name);
  end if;

  -- Khách trùng SĐT với khách CTV giữ chỗ hôm nay: tự gắn CTV (hoa hồng) dù quầy không bấm chọn
  if p_lead_id is null then
    v_pn := regexp_replace(coalesce(p_phone, ''), '\D', '', 'g');
    if v_pn like '84%' and length(v_pn) >= 11 then v_pn := '0' || substr(v_pn, 3); end if;
    if v_pn ~ '^0[0-9]{9}$' then
      select id, ctv_code, phone, customer_name into v_lead from public.ctv_leads
       where day = v_today and status = 'moi' and phone = v_pn order by created_at limit 1 for update;
      if found then
        p_lead_id := v_lead.id;
        p_source := 'CTV';
        p_ctv_code := v_lead.ctv_code;
        p_customer_name := coalesce(nullif(btrim(p_customer_name), ''), v_lead.customer_name);
      end if;
    end if;
  end if;

  if p_source = 'CTV' then
    if coalesce(p_ctv_code, '') = '' then raise exception 'Chọn CTV đã giới thiệu khách'; end if;
    if p_lead_id is null and not exists (select 1 from public.staff where code = p_ctv_code and active and role in ('ctv', 'kinh_doanh')) then
      raise exception 'Không tìm thấy CTV %', p_ctv_code;
    end if;
  else
    p_ctv_code := null;
  end if;

  v_phone := regexp_replace(coalesce(p_phone, ''), '\D', '', 'g');
  if v_phone like '84%' and length(v_phone) >= 11 then v_phone := '0' || substr(v_phone, 3); end if;
  if p_waitlist_id is null and nullif(btrim(coalesce(p_phone, '')), '') is not null
     and (p_phone ~ '[[:alpha:]]' or v_phone !~ '^0[0-9]{9,10}$') then
    raise exception 'Số điện thoại không đúng (10–11 số, bắt đầu bằng 0). Khách nước ngoài thì để trống ô SĐT';
  end if;

  if p_invoice is not null and jsonb_typeof(p_invoice) = 'object' then
    v_inv_company := nullif(btrim(p_invoice ->> 'company'), '');
    if coalesce(p_invoice ->> 'tax', '') ~ '[[:alpha:]]' then
      raise exception 'Mã số thuế chỉ gồm chữ số (10 hoặc 13 số)';
    end if;
    v_inv_tax     := regexp_replace(coalesce(p_invoice ->> 'tax', ''), '\D', '', 'g');
    if length(v_inv_tax) not in (10, 13) then
      raise exception 'Mã số thuế phải đủ 10 số (hoặc 13 số cho chi nhánh)';
    end if;
    if length(v_inv_tax) = 13 then v_inv_tax := substr(v_inv_tax, 1, 10) || '-' || substr(v_inv_tax, 11, 3); end if;
    v_inv_addr    := nullif(btrim(p_invoice ->> 'address'), '');
    v_inv_phone   := nullif(regexp_replace(coalesce(p_invoice ->> 'phone', v_phone), '\D', '', 'g'), '');
    if v_inv_company is null or v_inv_addr is null then
      raise exception 'Hoá đơn điện tử: nhập đủ tên công ty, mã số thuế (10 số trở lên) và địa chỉ';
    end if;
  end if;

  v_vehicles := ceil(p_guests / 7.0)::int;

  -- mỗi xe một vé: 7 khách đầy xe, xe cuối nhận phần còn lại. Chỉ vé đầu mang mã chống bấm đúp.
  for v_i in 1 .. v_vehicles loop
    v_g := least(7, p_guests - 7 * (v_i - 1));
    v_code := public.next_order_code();
    v_codes := v_codes || v_code;
    insert into public.orders (
      code, request_id, counter, route_code, guests, vehicles_needed, pickup, amount,
      payment_method, paid, status, source, ctv_code,
      customer_name, customer_phone, invoice_company, invoice_tax_code, invoice_address, invoice_phone,
      group_id, group_seq, group_size
    ) values (
      v_code, case when v_i = 1 then p_request_id end, p_counter, p_route_code, v_g, 1, p_counter, v_route.price,
      p_payment, true, 'Chờ điều xe', p_source, p_ctv_code,
      coalesce(nullif(btrim(p_customer_name), ''), 'Khách lẻ'), nullif(v_phone, ''),
      v_inv_company, nullif(v_inv_tax, ''), v_inv_addr, v_inv_phone,
      case when v_vehicles > 1 then v_group end, case when v_vehicles > 1 then v_i end, case when v_vehicles > 1 then v_vehicles end
    );
  end loop;

  if p_lead_id is not null then
    update public.ctv_leads set status = 'da_mua', order_code = v_codes[1], used_by = public.my_code(), used_at = now()
     where id = p_lead_id;
  end if;

  if p_waitlist_id is not null then
    update public.waitlist set status = 'da_mua', order_code = v_codes[1] where id = p_waitlist_id;
  end if;

  return jsonb_build_object('code', v_codes[1], 'codes', to_jsonb(v_codes), 'amount', v_route.price * v_vehicles,
    'vehicles', v_vehicles, 'vehicle_codes', '', 'driver_codes', '', 'status', 'Chờ điều xe', 'duplicate', false);
end $function$;
