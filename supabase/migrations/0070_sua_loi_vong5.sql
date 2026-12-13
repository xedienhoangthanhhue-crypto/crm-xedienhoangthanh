-- 0070: sửa lỗi vòng test 5 (sell_order chống bấm đúp song song, kiểm SĐT/MST; hóa đơn kiểm quyền trước;
-- đơn đổi >7 khách; finance_day trả cờ 'mine'; app_settings ẩn toạ độ bãi + khóa hóa đơn)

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

CREATE OR REPLACE FUNCTION public.order_change(p_code text, p_route_code text, p_guests integer, p_reason text, p_payment text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  o public.orders%rowtype;
  r public.routes%rowtype;
  new_route text;
  new_guests int;
  new_veh int;
  new_amount int;
  delta int;
  release boolean := false;
begin
  perform private.assert_perm('ticket.change');
  if length(trim(coalesce(p_reason, ''))) < 3 then raise exception 'Đổi đơn phải ghi lý do'; end if;
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));
  select * into o from public.orders where code = p_code for update;
  if not found then raise exception 'Không tìm thấy đơn %', p_code; end if;
  if o.status = 'Hủy' then raise exception 'Đơn % đã hủy, không đổi được', p_code; end if;
  if o.status = 'Hoàn tất' then raise exception 'Đơn % đã hoàn tất, không đổi được', p_code; end if;
  if o.status <> 'Chờ điều xe' then
    raise exception 'Đơn % khách đã lên xe, xe đã chạy — không đổi được', p_code;
  end if;
  if coalesce(o.pickup_photos, '') <> '' then
    raise exception 'Đơn % lái xe đã chụp vé lúc đón khách — không đổi được nữa', p_code;
  end if;

  new_route := coalesce(nullif(btrim(p_route_code), ''), o.route_code);
  new_guests := coalesce(p_guests, o.guests);
  if new_guests < 1 or new_guests > 99 then raise exception 'Số khách phải từ 1 đến 99'; end if;
  if new_route = o.route_code and new_guests = o.guests then raise exception 'Không có gì thay đổi so với đơn hiện tại'; end if;
  select * into r from public.routes where code = new_route;
  if not found or (new_route <> o.route_code and not r.active) then raise exception 'Gói % không còn bán', new_route; end if;

  new_veh := ceil(new_guests / 7.0)::int;
  new_amount := r.price * new_veh;
  if new_veh <> 1 and coalesce(o.vehicles_needed, 1) = 1 then
    raise exception 'Mỗi xe một vé: vé này không đổi thành hơn 7 khách được. Hãy bán thêm một vé cho số khách còn lại';
  end if;
  delta := new_amount - o.amount;
  if delta < 0 then
    perform private.assert_perm('ticket.cancel');          -- hoàn tiền cho khách: chỉ Giám đốc
  elsif delta > 0 and p_payment is null then
    raise exception 'Đơn tăng % đ — chọn cách khách trả thêm', delta;
  end if;
  if p_payment is not null and p_payment not in ('Tiền mặt', 'Chuyển khoản QR') then raise exception 'Chọn cách thanh toán'; end if;

  release := new_veh <> coalesce(o.vehicles_needed, 1) and coalesce(o.driver_codes, '') <> '';

  if exists (select 1 from public.shift_closings c
              where c.shift_date = (o.created_at at time zone 'Asia/Ho_Chi_Minh')::date and c.counter = o.counter and c.reopened_at is null) then
    raise exception 'Ca ngày % tại % đã chốt, không sửa đơn được — kế toán mở lại ca nếu cần',
      to_char(o.created_at at time zone 'Asia/Ho_Chi_Minh', 'DD/MM'), o.counter;
  end if;

  perform set_config('app.queue_sys', '1', true);
  perform set_config('app.order_change', '1', true);
  if release then
    -- đổi số xe: lái xe đang được giao về lại ĐÚNG vị trí cũ trong hàng, rồi máy chủ giao lại theo số xe mới
    update public.driver_status
       set state = case when car_code is not null then 'cho' else 'nghi' end, order_code = null, assigned_at = null,
           notice = 'Đơn ' || p_code || ' đổi số xe — bạn quay lại đúng vị trí cũ trong hàng, quầy sẽ chọn xe lại.', notice_at = now()
     where order_code = p_code and state in ('toi_luot', 'dang_chay');
  end if;
  update public.orders
     set route_code = new_route, guests = new_guests, vehicles_needed = new_veh, amount = new_amount,
         driver_codes = case when release then null else driver_codes end,
         vehicle_codes = case when release then null else vehicle_codes end
   where code = p_code;
  perform set_config('app.order_change', '0', true);
  perform set_config('app.queue_sys', '0', true);

  if delta <> 0 then
    insert into public.order_adjustments (order_code, by_code, kind, amount, old_amount, new_amount, method, reason, settled, settled_at, settled_by)
    values (p_code, public.my_code(), case when delta > 0 then 'thu_them' else 'hoan' end, abs(delta), o.amount, new_amount,
            p_payment, trim(p_reason), delta > 0, case when delta > 0 then now() end, case when delta > 0 then public.my_code() end);
  end if;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'orders', p_code, 'CHANGE',
          jsonb_build_object('reason', trim(p_reason), 'route', jsonb_build_array(o.route_code, new_route),
                             'guests', jsonb_build_array(o.guests, new_guests), 'vehicles', jsonb_build_array(o.vehicles_needed, new_veh),
                             'amount', jsonb_build_array(o.amount, new_amount), 'delta', delta));
  return jsonb_build_object('code', p_code, 'old_amount', o.amount, 'new_amount', new_amount, 'delta', delta,
                            'vehicles', new_veh, 'reassigned', release);
end $function$;

CREATE OR REPLACE FUNCTION public.einvoice_set_payload(p_id bigint, p_payload jsonb, p_before_tax bigint, p_tax bigint, p_with_tax bigint)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare e public.einvoices%rowtype; v_sum bigint;
begin
  if not (private.has_perm('finance.einvoice_issue') or private.has_perm('ticket.invoice')) then
    raise exception 'Không có quyền' using errcode = '42501';
  end if;
  select * into e from public.einvoices where id = p_id for update;
  if not found then raise exception 'Không tìm thấy hóa đơn'; end if;
  if not private.has_perm('finance.einvoice_issue') then
    perform private.assert_perm('ticket.invoice');
    if e.created_by is distinct from public.my_code() or e.created_at < now() - interval '15 minutes' then
      raise exception 'Không có quyền' using errcode = '42501';
    end if;
  end if;
  if e.status <> 'dang_gui' then raise exception 'Hóa đơn này không ở trạng thái đang gửi'; end if;
  select coalesce(sum(amount), 0) into v_sum from public.orders where code = any(e.order_codes);
  if p_with_tax <> v_sum then raise exception 'Tổng hóa đơn % khác tổng tiền đã thu % của các đơn', p_with_tax, v_sum; end if;
  if p_before_tax + p_tax <> p_with_tax then raise exception 'Tiền trước thuế + thuế khác tổng cộng'; end if;
  if (p_payload -> 'summarizeInfo' ->> 'totalAmountWithTax')::bigint is distinct from p_with_tax then
    raise exception 'Tổng trong nội dung hóa đơn không khớp';
  end if;
  if p_payload::text like '%buyerPhoneNumber%' then raise exception 'Hóa đơn không được chứa SĐT người mua'; end if;
  update public.einvoices set payload = p_payload, total_before_tax = p_before_tax, total_tax = p_tax, total_with_tax = p_with_tax
   where id = p_id;
end $function$;

CREATE OR REPLACE FUNCTION public.einvoice_record(p_id bigint, p_result jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare e public.einvoices%rowtype; v_kind text := p_result ->> 'kind';
begin
  if not (private.has_perm('finance.einvoice_issue') or private.has_perm('ticket.invoice')) then
    raise exception 'Không có quyền' using errcode = '42501';
  end if;
  select * into e from public.einvoices where id = p_id for update;
  if not found then raise exception 'Không tìm thấy hóa đơn'; end if;
  if not private.has_perm('finance.einvoice_issue') then
    perform private.assert_perm('ticket.invoice');
    if e.created_by is distinct from public.my_code() or e.created_at < now() - interval '15 minutes' then
      raise exception 'Không có quyền' using errcode = '42501';
    end if;
  end if;
  if e.status = 'da_phat_hanh' then return; end if;
  if v_kind = 'ok' then
    update public.einvoices set status = 'da_phat_hanh', invoice_no = left(p_result ->> 'invoice_no', 40),
           reservation_code = left(p_result ->> 'reservation_code', 80), issued_at = now(), error_code = null, error_text = null
     where id = p_id;
  elsif v_kind = 'no_number' then
    update public.einvoices set status = 'chua_co_so', reservation_code = left(p_result ->> 'reservation_code', 80) where id = p_id;
  elsif v_kind = 'unknown' then
    update public.einvoices set status = 'khong_ro', error_code = left(p_result ->> 'error_code', 60), error_text = left(p_result ->> 'error_text', 300) where id = p_id;
  elsif v_kind = 'rejected' then
    update public.einvoices set status = 'loi_du_lieu', error_code = left(p_result ->> 'error_code', 60), error_text = left(p_result ->> 'error_text', 300) where id = p_id;
  else
    raise exception 'Kết quả không hợp lệ';
  end if;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'einvoices', p_id::text, 'EINVOICE',
          jsonb_build_object('kind', v_kind, 'invoice_no', p_result ->> 'invoice_no'));
end $function$;

CREATE OR REPLACE FUNCTION public.finance_day(p_day date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  d  date := coalesce(p_day, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
  d0 timestamptz := ((coalesce(p_day, (now() at time zone 'Asia/Ho_Chi_Minh')::date))::timestamp at time zone 'Asia/Ho_Chi_Minh');
  d1 timestamptz;
  revenue bigint; rec bigint; commission bigint; exp bigint;
begin
  if not (private.has_perm('finance.reconcile') or private.has_perm('finance.mark_paid') or private.has_perm('expense.create')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  d1 := d0 + interval '1 day';
  select coalesce(sum(amount) filter (where paid and status <> 'Hủy'), 0),
         coalesce(sum(amount) filter (where paid and status <> 'Hủy' and reconciled), 0),
         coalesce(sum(ctv_commission) filter (where status = 'Hoàn tất'), 0)
    into revenue, rec, commission
    from public.orders where created_at >= d0 and created_at < d1;
  select coalesce(sum(total), 0) into exp from public.expenses where day = d and deleted_at is null;
  return jsonb_build_object(
    'day', d, 'now', now(),
    'totals', jsonb_build_object('revenue', revenue, 'reconciled', rec, 'pending', revenue - rec,
       'expenses', exp, 'commission', commission, 'gross', revenue - exp - commission,
       'margin', case when revenue > 0 then round((revenue - exp - commission) * 100.0 / revenue, 1) end),
    'orders', coalesce((select jsonb_agg(jsonb_build_object(
        'code', o.code, 'created_at', o.created_at, 'route_name', r.name, 'amount', o.amount,
        'overtime', o.overtime_amount, 'method', o.payment_method, 'paid', o.paid, 'status', o.status,
        'reconciled', o.reconciled, 'source', o.source, 'ctv', o.ctv_code, 'counter', o.counter,
        'commission', o.ctv_commission, 'waive_pending', o.ot_waive_status = 'cho_duyet',
        'mine', o.created_by is not distinct from public.my_staff_id()
      ) order by o.created_at, o.code)
      from public.orders o join public.routes r on r.code = o.route_code
     where o.created_at >= d0 and o.created_at < d1), '[]'::jsonb),
    'expenses', coalesce((select jsonb_agg(jsonb_build_object(
        'code', e.code, 'at', e.at, 'title', e.title, 'category', e.category, 'receiver', e.receiver,
        'receiver_phone', e.receiver_phone, 'car', e.car_code, 'method', e.payment_method, 'items', e.items,
        'total', e.total, 'note', e.note, 'by', (select s.full_name from public.staff s where s.code = e.created_by)
      ) order by e.at)
      from public.expenses e where e.day = d and e.deleted_at is null), '[]'::jsonb),
    'refunds', coalesce((select jsonb_agg(jsonb_build_object(
        'id', a.id, 'order', a.order_code, 'at', a.at, 'amount', a.amount, 'reason', a.reason, 'settled', a.settled,
        'settled_method', a.settled_method, 'settled_at', a.settled_at,
        'order_method', o.payment_method, 'counter', o.counter
      ) order by a.settled, a.at)
      from public.order_adjustments a join public.orders o on o.code = a.order_code
     where a.kind = 'hoan' and (not a.settled or (a.settled_at >= d0 and a.settled_at < d1))), '[]'::jsonb),
    'closings', coalesce((select jsonb_agg(jsonb_build_object(
        'id', c.id, 'counter', c.counter, 'expected_cash', c.expected_cash, 'counted_cash', c.counted_cash,
        'expected_transfer', c.expected_transfer, 'counted_transfer', c.counted_transfer, 'orders', c.order_count,
        'note', c.note, 'at', c.created_at, 'by', (select s.full_name from public.staff s where s.id = c.closed_by),
        'reopened', c.reopened_at is not null, 'reopen_reason', c.reopen_reason
      ) order by c.created_at)
      from public.shift_closings c where c.shift_date = d), '[]'::jsonb),
    'blockers', jsonb_build_object(
      'waive_pending', (select count(*) from public.orders where ot_waive_status = 'cho_duyet'
                         and (ended_at at time zone 'Asia/Ho_Chi_Minh')::date <= d),
      'road_cash', (select count(*) from public.orders where payment_method = 'Tiền mặt (lái xe thu)' and not paid
                     and status <> 'Hủy' and created_at >= d0 and created_at < d1),
      'running', (select count(*) from public.orders where status = 'Đang chạy'))
  );
end $function$;

-- app_settings: không cho mọi người đăng nhập đọc toạ độ bãi và cấu hình hóa đơn
drop policy if exists read_settings on public.app_settings;
create policy read_settings on public.app_settings for select to authenticated
  using (key not in ('depot_lat', 'depot_lng', 'depot_radius_m') and key not like 'einvoice\_%');
