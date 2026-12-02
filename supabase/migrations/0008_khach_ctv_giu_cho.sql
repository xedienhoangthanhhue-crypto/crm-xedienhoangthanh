-- M04 Khách CTV giữ chỗ: lead_create / my_leads_today / lead_cancel / lead_lookup + sell_order gắn lead.
-- SĐT đầy đủ chỉ CTV chủ lead đọc được (qua my_leads_today). Quầy chỉ thấy SĐT che (AGENTS 13).

-- ---------- Giới hạn tần suất tra 3 số cuối (60 lần / phút / người) ----------
create table if not exists private.lookup_hits (
  staff_id bigint not null,
  at       timestamptz not null default now()
);
create index if not exists lookup_hits_idx on private.lookup_hits (staff_id, at);

-- ---------- lead_create ----------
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

  select l.ctv_code, l.created_at into v_dup from public.ctv_leads l
   where l.day = (now() at time zone 'Asia/Ho_Chi_Minh')::date and l.phone = v_phone and l.status = 'moi';
  if found then
    raise exception 'Khách này đã được CTV % ghi lúc %', v_dup.ctv_code,
      to_char(v_dup.created_at at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI');
  end if;

  insert into public.ctv_leads (ctv_code, customer_name, phone, guests, route_code, note)
  values (v_ctv, nullif(btrim(p_name), ''), v_phone, p_guests, p_route_code, nullif(btrim(p_note), ''))
  returning id into v_id;
  return jsonb_build_object('id', v_id);
exception when unique_violation then
  raise exception 'Khách này vừa được CTV khác ghi, kiểm tra lại số điện thoại';
end $$;

-- ---------- my_leads_today: CTV xem khách của mình (thấy SĐT đầy đủ) ----------
create or replace function public.my_leads_today()
returns table (id uuid, created_at timestamptz, customer_name text, phone text, guests int, route_code text,
               route_name text, note text, status text, order_code text, vehicles int)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.assert_perm('lead.create');
  return query
    select l.id, l.created_at, l.customer_name, l.phone, l.guests, l.route_code, r.name, l.note, l.status,
           l.order_code, o.vehicles_needed
      from public.ctv_leads l
      left join public.routes r on r.code = l.route_code
      left join public.orders o on o.code = l.order_code
     where l.ctv_code = public.my_code() and l.day = (now() at time zone 'Asia/Ho_Chi_Minh')::date
     order by l.created_at desc;
end $$;

-- ---------- lead_cancel: CTV huỷ khách của mình khi còn 'moi' ----------
create or replace function public.lead_cancel(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform private.assert_perm('lead.create');
  update public.ctv_leads set status = 'huy'
   where id = p_id and ctv_code = public.my_code() and status = 'moi';
  if not found then raise exception 'Không huỷ được: khách đã mua vé hoặc không phải khách của bạn'; end if;
end $$;

-- ---------- lead_lookup: quầy tra 3 số cuối, SĐT che ----------
create or replace function public.lead_lookup(p_last3 text)
returns table (id uuid, created_at timestamptz, customer_name text, phone_masked text, guests int,
               route_code text, route_name text, ctv_code text, ctv_name text)
language plpgsql security definer set search_path = '' as $$
declare
  v_staff bigint := public.my_staff_id();
  v_hits  int;
begin
  perform private.assert_perm('lead.lookup');
  if p_last3 is null or p_last3 !~ '^[0-9]{3}$' then raise exception 'Nhập đúng 3 số cuối điện thoại'; end if;
  delete from private.lookup_hits where at < now() - interval '5 minutes';
  select count(*) into v_hits from private.lookup_hits where staff_id = v_staff and at > now() - interval '1 minute';
  if v_hits >= 60 then raise exception 'Tra quá nhanh, chờ một chút rồi tra lại'; end if;
  insert into private.lookup_hits (staff_id) values (v_staff);
  return query
    select l.id, l.created_at, l.customer_name, left(l.phone, 3) || '****' || right(l.phone, 3), l.guests,
           l.route_code, r.name, l.ctv_code, s.full_name
      from public.ctv_leads l
      left join public.routes r on r.code = l.route_code
      left join public.staff s on s.code = l.ctv_code
     where l.day = (now() at time zone 'Asia/Ho_Chi_Minh')::date and l.status = 'moi' and l.phone_last3 = p_last3
     order by l.created_at;
end $$;

-- ---------- Hết hạn cuối ngày ----------
create or replace function private.expire_leads() returns void
language sql security definer set search_path = '' as $$
  update public.ctv_leads set status = 'het_han'
   where status = 'moi' and day < (now() at time zone 'Asia/Ho_Chi_Minh')::date;
$$;

-- pg_cron (nếu bật): 23:59 giờ VN = 16:59 UTC. Không có pg_cron thì bỏ qua: tra cứu luôn lọc theo ngày hôm nay nên lead cũ không hiện.
do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('expire-ctv-leads', '59 16 * * *', 'select private.expire_leads()');
  end if;
exception when others then null;
end $$;

-- ---------- sell_order có thêm lead_id ----------
drop function if exists public.sell_order(uuid, text, int, text, text, text, text, text, text, jsonb);

create or replace function public.sell_order(
  p_request_id    uuid,
  p_counter       text,
  p_guests        int,
  p_route_code    text,
  p_payment       text,
  p_source        text default 'Khách tự đến',
  p_ctv_code      text default null,
  p_customer_name text default null,
  p_phone         text default null,
  p_invoice       jsonb default null,
  p_lead_id       uuid default null
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_today   date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_day0    timestamptz := ((now() at time zone 'Asia/Ho_Chi_Minh')::date)::timestamp at time zone 'Asia/Ho_Chi_Minh';
  v_route   record;
  v_lead    record;
  v_vehicles int;
  v_code    text;
  v_phone   text;
  v_inv_company text; v_inv_tax text; v_inv_addr text; v_inv_phone text;
  v_use_queue boolean;
  v_cars    text[];
  v_existing record;
  v_order   record;
begin
  perform private.assert_perm('ticket.sell');

  if p_request_id is null then raise exception 'Thiếu mã chống bấm đúp, tải lại trang rồi bán lại'; end if;
  select code, amount, vehicles_needed, vehicle_codes, status, created_at into v_existing
    from public.orders where request_id = p_request_id;
  if found then
    return jsonb_build_object('code', v_existing.code, 'amount', v_existing.amount, 'vehicles', v_existing.vehicles_needed,
      'vehicle_codes', coalesce(v_existing.vehicle_codes, ''), 'status', v_existing.status, 'duplicate', true);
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

  if p_source = 'CTV' then
    if coalesce(p_ctv_code, '') = '' then raise exception 'Chọn CTV đã giới thiệu khách'; end if;
    -- CTV của lead do máy chủ lấy từ lead (người tạo lead có quyền lead.create) nên không đối chiếu vai trò nữa
    if p_lead_id is null and not exists (select 1 from public.staff where code = p_ctv_code and active and role in ('ctv', 'kinh_doanh')) then
      raise exception 'Không tìm thấy CTV %', p_ctv_code;
    end if;
  else
    p_ctv_code := null;
  end if;

  v_phone := regexp_replace(coalesce(p_phone, ''), '\D', '', 'g');
  if v_phone like '84%' and length(v_phone) >= 11 then v_phone := '0' || substr(v_phone, 3); end if;

  if p_invoice is not null and jsonb_typeof(p_invoice) = 'object' then
    v_inv_company := nullif(btrim(p_invoice ->> 'company'), '');
    v_inv_tax     := regexp_replace(coalesce(p_invoice ->> 'tax', ''), '[^0-9-]', '', 'g');
    v_inv_addr    := nullif(btrim(p_invoice ->> 'address'), '');
    v_inv_phone   := nullif(regexp_replace(coalesce(p_invoice ->> 'phone', v_phone), '\D', '', 'g'), '');
    if v_inv_company is null or length(regexp_replace(v_inv_tax, '\D', '', 'g')) < 10 or v_inv_addr is null then
      raise exception 'Hoá đơn điện tử: nhập đủ tên công ty, mã số thuế (10 số trở lên) và địa chỉ';
    end if;
  end if;

  v_vehicles := ceil(p_guests / 7.0)::int;
  v_code := public.next_order_code();

  perform pg_advisory_xact_lock(hashtext('sell_order_assign'));

  v_use_queue := exists (select 1 from public.driver_status
                          where day = v_today and state in ('cho', 'toi_luot', 'dang_chay'));

  if not v_use_queue then
    select array_agg(x.code order by x.trips, x.battery desc nulls last, x.code) into v_cars from (
      select v.code, v.battery,
             (select count(*) from public.orders o
               where o.created_at >= v_day0 and o.status <> 'Hủy'
                 and v.code = any (string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ','))) as trips
        from public.vehicles v
       where v.status = 'Sẵn sàng'
         and not exists (select 1 from public.orders o
                          where o.status = 'Đang chạy' and coalesce(o.started_at, o.created_at) > now() - interval '1 day'
                            and v.code = any (string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ',')))
       order by trips, v.battery desc nulls last, v.code
       limit v_vehicles
    ) x;
    if v_cars is null or array_length(v_cars, 1) < v_vehicles then v_cars := null; end if;
  end if;

  insert into public.orders (
    code, request_id, counter, route_code, guests, vehicles_needed, pickup, amount,
    payment_method, paid, status, vehicle_codes, source, ctv_code,
    customer_name, customer_phone, invoice_company, invoice_tax_code, invoice_address, invoice_phone
  ) values (
    v_code, p_request_id, p_counter, p_route_code, p_guests, v_vehicles, p_counter, v_route.price * v_vehicles,
    p_payment, true, case when v_cars is not null then 'Đang chạy' else 'Chờ điều xe' end,
    case when v_cars is not null then array_to_string(v_cars, ', ') else null end, p_source, p_ctv_code,
    coalesce(nullif(btrim(p_customer_name), ''), 'Khách lẻ'), nullif(v_phone, ''),
    v_inv_company, nullif(v_inv_tax, ''), v_inv_addr, v_inv_phone
  );

  if p_lead_id is not null then
    update public.ctv_leads set status = 'da_mua', order_code = v_code, used_by = public.my_code(), used_at = now()
     where id = p_lead_id;
  end if;

  if v_cars is not null then
    perform set_config('app.queue_sys', '1', true);
    update public.vehicles set status = 'Đang chạy', location = 'Đang chạy tuyến (' || v_code || ')', updated_at = now()
      where code = any (v_cars);
    perform set_config('app.queue_sys', '0', true);
  elsif v_use_queue then
    perform public.queue_dispatch();
  end if;

  select code, amount, vehicles_needed, vehicle_codes, driver_codes, status into v_order
    from public.orders where code = v_code;
  return jsonb_build_object('code', v_order.code, 'amount', v_order.amount, 'vehicles', v_order.vehicles_needed,
    'vehicle_codes', coalesce(v_order.vehicle_codes, ''), 'driver_codes', coalesce(v_order.driver_codes, ''),
    'status', v_order.status, 'duplicate', false);
end $$;

-- ---------- Cấp quyền gọi hàm ----------
revoke execute on function public.lead_create(text, text, int, text, text) from public, anon;
revoke execute on function public.my_leads_today() from public, anon;
revoke execute on function public.lead_cancel(uuid) from public, anon;
revoke execute on function public.lead_lookup(text) from public, anon;
revoke execute on function public.sell_order(uuid, text, int, text, text, text, text, text, text, jsonb, uuid) from public, anon;
grant execute on function public.lead_create(text, text, int, text, text) to authenticated;
grant execute on function public.my_leads_today() to authenticated;
grant execute on function public.lead_cancel(uuid) to authenticated;
grant execute on function public.lead_lookup(text) to authenticated;
grant execute on function public.sell_order(uuid, text, int, text, text, text, text, text, text, jsonb, uuid) to authenticated;
revoke all on function private.expire_leads() from public, anon, authenticated;
