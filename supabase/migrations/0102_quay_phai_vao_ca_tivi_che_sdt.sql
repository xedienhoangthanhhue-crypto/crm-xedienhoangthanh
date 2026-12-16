-- 0102: (1) quầy vé phải điểm danh VÀO CA mới bán được vé (chủ chốt 16/12/2026, báo cáo test vòng 6 BUG-01/Q8).
-- (2) tivi che SĐT giống các màn khác: 3 số đầu + **** + 4 số cuối (che đúng 3 số giữa), để ghép nhiều màn không lộ thêm số (BUG-07).

create or replace function private.tv_mask(p text) returns text
language sql immutable set search_path = '' as $$
  select private.mask_phone(p)
$$;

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

  -- Quầy vé phải ĐIỂM DANH vào ca hôm nay (lần điểm danh gần nhất là 'vào') mới bán được vé (chủ chốt 16/12/2026).
  -- Cài đặt counter_need_checkin = '0' để tắt. Điều hành / giám đốc không bị ràng buộc này.
  if public.my_role()::text = 'ban_ve' and private.att_setting('counter_need_checkin', '1') <> '0' then
    if (select kind from public.attendance
         where staff_code = public.my_code() and (at at time zone 'Asia/Ho_Chi_Minh')::date = v_today
         order by at desc limit 1) is distinct from 'vao' then
      raise exception 'Bạn cần điểm danh vào ca trước khi bán vé. Bấm nút 📍 Điểm danh rồi chọn Vào ca';
    end if;
  end if;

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
