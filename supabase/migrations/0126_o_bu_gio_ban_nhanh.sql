-- 0126: Ô BÙ GIỜ ở màn bán vé (chủ chốt 25/12/2026): quầy thu tiền bù giờ, in vé bù giờ, xuất hóa đơn RIÊNG.
-- 1. ot_receive ghi quầy thu; tiền bù giờ quầy thu tính vào chốt ca của quầy đó.
-- 2. einvoices.kind = 'bu_gio': hóa đơn bù giờ riêng, dùng chung khóa tổng và công tắc với hóa đơn vé (không đổi công tắc).
-- 3. ot_collected_today(): bù giờ đã thu hôm nay kèm số hóa đơn, để in lại và thấy ngay khoản nào CHƯA có hóa đơn.

-- Tên dòng hóa đơn theo bảng giá (0124)
create or replace function private.ot_label(p_otmin int) returns text
language sql stable security definer set search_path = '' as $$
  select t.label from public.overtime_rates t where t.from_min <= p_otmin order by t.from_min desc limit 1
$$;
revoke execute on function private.ot_label(int) from public, anon, authenticated;

-- ===== Cột mới =====
alter table public.orders add column if not exists ot_counter text;
grant select (ot_counter) on public.orders to authenticated;

alter table public.einvoices add column if not exists kind text not null default 've';
alter table public.einvoices drop constraint if exists einvoices_kind_chk;
alter table public.einvoices add constraint einvoices_kind_chk check (kind in ('ve', 'bu_gio'));

-- Tổng tiền một hóa đơn phải bằng. Hóa đơn vé không gồm bù giờ khi bù giờ đã có hóa đơn riêng.
create or replace function private.einvoice_due(p_kind text, p_codes text[]) returns bigint
language sql stable security definer set search_path = '' as $$
  select coalesce(sum(case
           when p_kind = 'bu_gio' then o.overtime_amount
           when exists (select 1 from public.einvoices b where b.kind = 'bu_gio' and o.code = any (b.order_codes)) then o.amount - o.overtime_amount
           else o.amount end), 0)::bigint
    from public.orders o where o.code = any (p_codes)
$$;
revoke execute on function private.einvoice_due(text, text[]) from public, anon, authenticated;

-- Quầy nhận tiền bù giờ: thêm quầy thu (để tính vào chốt ca). Bản cũ gọi 2 tham số vẫn chạy.
drop function if exists public.ot_receive(text, text);
create or replace function public.ot_receive(p_code text, p_method text, p_counter text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare
  o public.orders%rowtype;
  today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  perform private.assert_perm('finance.mark_paid');
  if p_counter is not null and p_counter not in ('Sau Điện Thái Hòa', 'Cửa Hiển Nhơn') then raise exception 'Chọn quầy thu tiền'; end if;
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));
  select * into o from public.orders where code = p_code for update;
  if not found or o.status <> 'Hoàn tất' or o.overtime_amount <= 0 then raise exception 'Đơn % không có tiền bù giờ', p_code; end if;
  if o.ot_received_at is not null then raise exception 'Khoản bù giờ này đã nhận rồi'; end if;
  if o.ot_waive_status = 'cho_duyet' then raise exception 'Đơn % đang chờ duyệt miễn bù giờ', p_code; end if;
  if public.my_in_codes(o.driver_codes) then raise exception 'Người lái chuyến này không tự xác nhận đã nộp'; end if;
  if coalesce(o.ot_method, p_method) is null or coalesce(o.ot_method, p_method) not in ('Tiền mặt', 'Chuyển khoản QR') then
    raise exception 'Chọn cách khách trả';
  end if;
  if p_counter is not null then
    perform pg_advisory_xact_lock(hashtext('shift:' || today::text || ':' || p_counter));
    if exists (select 1 from public.shift_closings c where c.shift_date = today and c.counter = p_counter and c.reopened_at is null) then
      raise exception 'Ca hôm nay tại % đã chốt, không thu thêm được — kế toán mở lại ca nếu cần', p_counter;
    end if;
  end if;
  perform set_config('app.queue_sys', '1', true);
  update public.orders set ot_method = coalesce(ot_method, p_method), ot_received_at = now(), ot_received_by = public.my_code(),
         ot_counter = p_counter
   where code = p_code;
  perform set_config('app.queue_sys', '0', true);
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'orders', p_code, 'OT_RECEIVE',
          jsonb_build_object('amount', o.overtime_amount, 'method', coalesce(o.ot_method, p_method), 'counter', p_counter));
end $$;
revoke execute on function public.ot_receive(text, text, text) from public, anon;
grant execute on function public.ot_receive(text, text, text) to authenticated;

-- Chuẩn bị hóa đơn bù giờ NGAY sau khi quầy nhận tiền. Cùng khóa tổng và công tắc khách lẻ với hóa đơn vé.
drop function if exists private.einvoice_prepare_core(text, text, text, text, text, boolean, boolean);
create or replace function public.einvoice_prepare_overtime(p_order_code text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare o public.orders%rowtype; v_retail boolean;
begin
  if not (private.has_perm('ticket.invoice') or private.has_perm('finance.einvoice_issue')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  select * into o from public.orders where code = p_order_code for update;
  if not found then raise exception 'Không tìm thấy đơn'; end if;
  if coalesce((select value from public.app_settings where key = 'einvoice_locked'), '1') <> '0' then
    return jsonb_build_object('skip', true, 'locked', true);
  end if;
  if o.status <> 'Hoàn tất' or o.overtime_amount <= 0 or o.ot_received_at is null then
    raise exception 'Đơn % chưa thu tiền bù giờ, chưa xuất hóa đơn được', p_order_code;
  end if;
  -- hóa đơn vé lập sau chuyến (kế toán) có thể đã gồm bù giờ: không xuất trùng
  if exists (select 1 from public.einvoices e where e.kind = 've' and p_order_code = any (e.order_codes)
              and e.total_with_tax > (select sum(x.amount - x.overtime_amount) from public.orders x where x.code = any (e.order_codes))) then
    return jsonb_build_object('skip', true, 'included', true);
  end if;
  if o.ended_at < now() - interval '12 hours' then raise exception 'Chuyến đã quá 12 giờ, nhờ kế toán xuất hóa đơn bù giờ'; end if;
  v_retail := coalesce(btrim(o.invoice_company), '') = '' or coalesce(btrim(o.invoice_tax_code), '') = '';
  if v_retail and coalesce((select value from public.app_settings where key = 'einvoice_retail_auto'), '0') <> '1' then
    return jsonb_build_object('skip', true);
  end if;
  if v_retail then
    return private.einvoice_prepare_core(o.code || ':BG', null, null, null, null, true, true, 'bu_gio');
  end if;
  return private.einvoice_prepare_core(o.code || ':BG', o.invoice_company, o.invoice_tax_code, coalesce(o.invoice_address, ''),
                                       null, true, false, 'bu_gio');
end $$;
revoke execute on function public.einvoice_prepare_overtime(text) from public, anon;
grant execute on function public.einvoice_prepare_overtime(text) to authenticated;

-- Số hóa đơn in lên vé: tách hóa đơn vé và hóa đơn bù giờ. Bản cũ gọi 1 tham số = hóa đơn vé.
drop function if exists public.einvoice_for_order(text);
create or replace function public.einvoice_for_order(p_code text, p_kind text default 've') returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare e public.einvoices%rowtype;
begin
  perform private.assert_perm('ticket.view');
  select * into e from public.einvoices where p_code = any(order_codes) and kind = p_kind;
  if not found then return null; end if;
  return jsonb_build_object('status', e.status, 'invoice_no', e.invoice_no,
                            'series', e.payload -> 'generalInvoiceInfo' ->> 'invoiceSeries',
                            'template', e.payload -> 'generalInvoiceInfo' ->> 'templateCode',
                            'vat', e.vat_percent,
                            'reservation_code', e.reservation_code);
end $$;
revoke execute on function public.einvoice_for_order(text, text) from public, anon;
grant execute on function public.einvoice_for_order(text, text) to authenticated;

-- ===== Hàm sửa lại cho hóa đơn riêng / chốt ca (nội dung khác giữ nguyên) =====

CREATE OR REPLACE FUNCTION private.einvoice_prepare_core(p_group_key text, p_company text, p_tax_code text, p_address text, p_email text, p_sale boolean, p_retail boolean DEFAULT false, p_kind text DEFAULT 've'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  e public.einvoices%rowtype;
  v_tax text := regexp_replace(coalesce(p_tax_code, ''), '\s', '', 'g');
  v_company text := btrim(coalesce(p_company, ''));
  v_address text := btrim(coalesce(p_address, ''));
  v_email text := nullif(btrim(coalesce(p_email, '')), '');
  v_codes text[];
  v_bad int;
  v_total bigint;
  v_set jsonb;
  v_vat numeric;
begin
  -- CÔNG TẮC TỔNG: đang khóa thì KHÔNG tạo hóa đơn, dù khách lẻ hay công ty, dù quầy hay kế toán bấm (chủ chốt 18/12/2026)
  if coalesce((select value from public.app_settings where key = 'einvoice_locked'), '1') <> '0' then
    raise exception 'Hóa đơn điện tử đang bị KHÓA, chưa gửi Viettel. Vé vẫn bán và in bình thường';
  end if;
  if p_retail then
    -- khách lẻ: không có tên công ty / mã số thuế người mua
    v_company := 'Khách lẻ'; v_tax := null; v_address := ''; v_email := null;
  else
    if v_tax ~ '^[0-9]{13}$' then v_tax := left(v_tax, 10) || '-' || right(v_tax, 3); end if;
    if v_tax !~ '^[0-9]{10}(-[0-9]{3})?$' then raise exception 'Mã số thuế phải 10 số (hoặc 10 số - 3 số chi nhánh)'; end if;
    if length(v_company) < 3 then raise exception 'Nhập tên công ty người mua'; end if;
    if length(v_address) < 3 then raise exception 'Nhập địa chỉ người mua'; end if;
  end if;
  if v_email is not null and v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'Email nhận hóa đơn sai định dạng'; end if;
  perform pg_advisory_xact_lock(hashtext('einvoice:' || p_group_key));

  select * into e from public.einvoices where group_key = p_group_key;
  if found then
    if e.status = 'da_phat_hanh' then raise exception 'Đoàn này đã có hóa đơn số %', coalesce(e.invoice_no, '?'); end if;
    if e.status <> 'loi_du_lieu' then raise exception 'Đang chờ kết quả từ Viettel, bấm Kiểm tra lại'; end if;
    update public.einvoices set buyer_company = v_company, buyer_tax_code = v_tax, buyer_address = v_address,
           buyer_email = v_email, status = 'dang_gui', attempts = attempts + 1, last_sent_at = now(),
           error_code = null, error_text = null
     where id = e.id returning * into e;
    v_codes := e.order_codes;
  else
    -- khách lẻ: MỖI VÉ MỘT HÓA ĐƠN (khóa = mã đơn); khách công ty: cả đoàn một hóa đơn
    select array_agg(o.code order by o.code) into v_codes
      from public.orders o
     where o.status <> 'Hủy'
       and case when p_retail then o.code = p_group_key else coalesce(o.group_id::text, o.code) = p_group_key end;
    if p_kind = 'bu_gio' then v_codes := array[split_part(p_group_key, ':', 1)]; end if;
    if v_codes is null then raise exception 'Không tìm thấy đơn của đoàn này'; end if;
    perform 1 from public.orders o where o.code = any(v_codes) for update;
    select count(*) into v_bad from public.orders o
     where o.code = any(v_codes) and not (o.paid and (p_sale or o.status = 'Hoàn tất'));
    if v_bad > 0 then
      if p_sale then raise exception 'Đơn chưa thu tiền, chưa xuất hóa đơn được'; end if;
      raise exception 'Còn % đơn của đoàn chưa Hoàn tất hoặc chưa thu tiền, chưa xuất hóa đơn được', v_bad;
    end if;
  end if;

  select coalesce(jsonb_object_agg(s.key, s.value), '{}'::jsonb) into v_set from public.app_settings s where s.key like 'einvoice\_%';
  if coalesce(v_set ->> 'einvoice_vat_percent', '') = '' or coalesce(v_set ->> 'einvoice_template_code', '') = ''
     or coalesce(v_set ->> 'einvoice_series', '') = '' or coalesce(v_set ->> 'einvoice_seller_name', '') = ''
     or coalesce(v_set ->> 'einvoice_seller_address', '') = '' then
    raise exception 'Chưa cấu hình hóa đơn: điền thuế suất, mẫu số, ký hiệu, tên và địa chỉ bên bán ở phần Cài đặt hóa đơn';
  end if;
  v_vat := (v_set ->> 'einvoice_vat_percent')::numeric;
  v_total := private.einvoice_due(coalesce(e.kind, p_kind), v_codes);
  if v_total <= 0 then raise exception 'Đoàn này tổng tiền bằng 0, không xuất hóa đơn'; end if;

  if e.id is null then
    insert into public.einvoices (group_key, order_codes, transaction_uuid, buyer_company, buyer_tax_code, buyer_address,
                                  buyer_email, vat_percent, attempts, last_sent_at, created_by, kind)
    values (p_group_key, v_codes, gen_random_uuid()::text, v_company, v_tax, v_address, v_email, v_vat, 1, now(), public.my_code(), p_kind)
    returning * into e;
  end if;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'einvoices', e.id::text, 'EINVOICE_PREPARE',
          jsonb_build_object('group_key', p_group_key, 'orders', v_codes, 'at_sale', p_sale, 'kind', e.kind));

  return jsonb_build_object(
    'id', e.id, 'transaction_uuid', e.transaction_uuid, 'vat', v_vat,
    'template_code', v_set ->> 'einvoice_template_code', 'series', v_set ->> 'einvoice_series',
    'invoice_type', coalesce(v_set ->> 'einvoice_invoice_type', '1'),
    'seller_name', v_set ->> 'einvoice_seller_name', 'seller_address', v_set ->> 'einvoice_seller_address',
    'buyer', jsonb_build_object('retail', p_retail, 'company', e.buyer_company, 'tax_code', e.buyer_tax_code, 'address', e.buyer_address, 'email', e.buyer_email),
    'lines', (select jsonb_agg(jsonb_build_object('order_code', o.code, 'route_name', coalesce(r.name, o.route_code),
                'ticket', case when e.kind = 'bu_gio' then 0 else o.amount - o.overtime_amount end,
                'overtime', case when e.kind = 'bu_gio' then o.overtime_amount else private.einvoice_due('ve', array[o.code]) - (o.amount - o.overtime_amount) end,
                'overtime_min', o.overtime_min, 'overtime_name', private.ot_label(o.overtime_min), 'method', case when e.kind = 'bu_gio' then coalesce(o.ot_method, o.payment_method) else o.payment_method end) order by o.code)
                from public.orders o left join public.routes r on r.code = o.route_code where o.code = any(v_codes))
  );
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
  v_sum := private.einvoice_due(e.kind, e.order_codes);
  if p_with_tax <> v_sum then raise exception 'Tổng hóa đơn % khác tổng tiền đã thu % của các đơn', p_with_tax, v_sum; end if;
  if p_before_tax + p_tax <> p_with_tax then raise exception 'Tiền trước thuế + thuế khác tổng cộng'; end if;
  if (p_payload -> 'summarizeInfo' ->> 'totalAmountWithTax')::bigint is distinct from p_with_tax then
    raise exception 'Tổng trong nội dung hóa đơn không khớp';
  end if;
  if p_payload::text like '%buyerPhoneNumber%' then raise exception 'Hóa đơn không được chứa SĐT người mua'; end if;
  update public.einvoices set payload = p_payload, total_before_tax = p_before_tax, total_tax = p_tax, total_with_tax = p_with_tax
   where id = p_id;
end $function$;

CREATE OR REPLACE FUNCTION public.einvoice_list(p_from date DEFAULT NULL::date, p_to date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_to date := coalesce(p_to, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
  v_from date := coalesce(p_from, coalesce(p_to, (now() at time zone 'Asia/Ho_Chi_Minh')::date) - 31);
begin
  perform private.assert_perm('finance.einvoice_view');
  return jsonb_build_object(
    'settings', (select coalesce(jsonb_object_agg(s.key, s.value), '{}'::jsonb) from public.app_settings s where s.key like 'einvoice\_%'),
    'eligible', coalesce((
      select jsonb_agg(x order by x.day desc, x.group_key)
        from (
          select g.group_key, g.day, g.order_codes, g.company, g.tax_code, g.address, g.total, g.guests
            from (
              select coalesce(o.group_id::text, o.code) as group_key,
                     (min(o.created_at) at time zone 'Asia/Ho_Chi_Minh')::date as day,
                     array_agg(o.code order by o.code) as order_codes,
                     min(o.invoice_company) as company, min(o.invoice_tax_code) as tax_code, min(o.invoice_address) as address,
                     sum(private.einvoice_due('ve', array[o.code]))::bigint as total, sum(o.guests)::int as guests,
                     bool_and(o.status = 'Hoàn tất' and o.paid) as done
                from public.orders o
               where o.status <> 'Hủy'
                 and (o.created_at at time zone 'Asia/Ho_Chi_Minh')::date between v_from and v_to
                 and coalesce(btrim(o.invoice_company), '') <> '' and coalesce(btrim(o.invoice_tax_code), '') <> ''
               group by coalesce(o.group_id::text, o.code)
            ) g
           where g.done and not exists (select 1 from public.einvoices e where e.group_key = g.group_key)
        ) x
    ), '[]'::jsonb),
    'invoices', coalesce((
      select jsonb_agg(jsonb_build_object('id', e.id, 'kind', e.kind, 'group_key', e.group_key, 'order_codes', e.order_codes, 'status', e.status,
               'buyer_company', e.buyer_company, 'buyer_tax_code', e.buyer_tax_code, 'buyer_address', e.buyer_address, 'buyer_email', e.buyer_email, 'total_with_tax', e.total_with_tax,
               'invoice_no', e.invoice_no, 'reservation_code', e.reservation_code, 'error_code', e.error_code,
               'error_text', e.error_text, 'created_at', e.created_at, 'last_sent_at', e.last_sent_at, 'attempts', e.attempts)
             order by e.created_at desc)
        from (select * from public.einvoices order by created_at desc limit 200) e
    ), '[]'::jsonb),
    'now', now()
  );
end $function$;

CREATE OR REPLACE FUNCTION private.orders_einvoice_lock()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare inv public.einvoices%rowtype;
begin
  if (new.amount - new.overtime_amount) is distinct from (old.amount - old.overtime_amount)
     or (new.status = 'Hủy' and old.status <> 'Hủy') then
    select * into inv from public.einvoices where new.code = any(order_codes) limit 1;
    if found then
      raise exception 'Đơn % đã xuất hóa đơn điện tử%, không đổi tiền vé / hủy được. Cần lập hóa đơn điều chỉnh hoặc thay thế',
        new.code, coalesce(' số ' || inv.invoice_no, '');
    end if;
  end if;
  if new.overtime_amount is distinct from old.overtime_amount then
    select * into inv from public.einvoices where kind = 'bu_gio' and new.code = any(order_codes) limit 1;
    if found then
      raise exception 'Bù giờ của đơn % đã xuất hóa đơn điện tử%, không đổi tiền được. Cần lập hóa đơn điều chỉnh hoặc thay thế',
        new.code, coalesce(' số ' || inv.invoice_no, '');
    end if;
  end if;
  return null;
end $function$;

CREATE OR REPLACE FUNCTION public.ot_pending()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not (private.has_perm('finance.reconcile') or private.has_perm('finance.mark_paid') or private.has_perm('expense.create')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
      'code', o.code, 'ended_at', o.ended_at, 'minutes', o.overtime_min, 'amount', o.overtime_amount,
      'billed_min', private.ot_billed(o.overtime_min), 'cars', coalesce(o.vehicle_codes, ''),
      'route_name', (select r.name from public.routes r where r.code = o.route_code),
      'company', coalesce(o.invoice_company, ''),
      'today', (o.ended_at at time zone 'Asia/Ho_Chi_Minh')::date = (now() at time zone 'Asia/Ho_Chi_Minh')::date,
      'method', o.ot_method, 'collected_at', o.ot_collected_at,
      'drivers', (select string_agg(s.full_name, ', ' order by s.code) from public.staff s
                   where s.code = any (string_to_array(replace(coalesce(o.driver_codes, ''), ' ', ''), ','))),
      'collector', (select s.full_name from public.staff s where s.code = o.ot_collected_by),
      'pending_approval', coalesce(o.ot_waive_status = 'cho_duyet', false)) order by o.ended_at)
    from public.orders o
   where o.status = 'Hoàn tất' and o.overtime_amount > 0 and o.ot_received_at is null), '[]'::jsonb);
end $function$;

CREATE OR REPLACE FUNCTION private.shift_expected(p_day date, p_counter text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  with o as (
    select * from public.orders
     where counter = p_counter
       and created_at >= p_day::timestamp at time zone 'Asia/Ho_Chi_Minh'
       and created_at < (p_day + 1)::timestamp at time zone 'Asia/Ho_Chi_Minh'
  ), t as (                                   -- tiền thu thêm khi đổi gói, theo cách khách trả thêm
    select a.order_code, a.method, sum(a.amount) as amt
      from public.order_adjustments a join o on o.code = a.order_code
     where a.kind = 'thu_them'
     group by a.order_code, a.method
  ), tt as (
    select order_code, sum(amt) as amt from t group by order_code
  ), b as (                                   -- phần còn lại của đơn tính theo cách trả lúc bán
    select o.*, o.amount - o.overtime_amount - coalesce(tt.amt, 0) as base_amt,
           exists (select 1 from t where t.order_code = o.code and t.method like 'Tiền mặt%') as cash_extra,
           exists (select 1 from t where t.order_code = o.code and t.method = 'Chuyển khoản QR') as transfer_extra
      from o left join tt on tt.order_code = o.code
  ), s as (
    select coalesce(sum(base_amt) filter (where status <> 'Hủy' and paid and payment_method like 'Tiền mặt%'), 0) as cash_base,
           count(*) filter (where status <> 'Hủy' and paid and (payment_method like 'Tiền mặt%' or cash_extra)) as cash_orders,
           coalesce(sum(base_amt) filter (where status <> 'Hủy' and paid and payment_method = 'Chuyển khoản QR'), 0) as transfer_base,
           count(*) filter (where status <> 'Hủy' and paid and (payment_method = 'Chuyển khoản QR' or transfer_extra)) as transfer_orders,
           count(*) filter (where status <> 'Hủy') as orders
      from b
  ), x as (
    select coalesce(sum(t.amt) filter (where t.method like 'Tiền mặt%'), 0) as cash_extra,
           coalesce(sum(t.amt) filter (where t.method = 'Chuyển khoản QR'), 0) as transfer_extra
      from t join o on o.code = t.order_code
     where o.status <> 'Hủy' and o.paid
  ), tc as (                                  -- tiền thu thêm của từng đơn, tách theo kênh
    select order_code,
           coalesce(sum(amt) filter (where method like 'Tiền mặt%'), 0) as c,
           coalesce(sum(amt) filter (where method = 'Chuyển khoản QR'), 0) as tr
      from t group by order_code
  ), h as (                                   -- mỗi khoản hoàn chia về kênh khách đã trả (gốc + thu thêm)
    select a.amount, a.settled, a.settled_method,
           case when (case when b.payment_method like 'Tiền mặt%' then greatest(b.base_amt, 0) else 0 end) + coalesce(tc.c, 0)
                     + (case when b.payment_method = 'Chuyển khoản QR' then greatest(b.base_amt, 0) else 0 end) + coalesce(tc.tr, 0) <= 0
                then case when b.payment_method like 'Tiền mặt%' then a.amount else 0 end
                else round(a.amount::numeric
                     * ((case when b.payment_method like 'Tiền mặt%' then greatest(b.base_amt, 0) else 0 end) + coalesce(tc.c, 0))
                     / ((case when b.payment_method like 'Tiền mặt%' then greatest(b.base_amt, 0) else 0 end) + coalesce(tc.c, 0)
                        + (case when b.payment_method = 'Chuyển khoản QR' then greatest(b.base_amt, 0) else 0 end) + coalesce(tc.tr, 0)))::int
           end as cash_part
      from public.order_adjustments a
      join b on b.code = a.order_code
      left join tc on tc.order_code = a.order_code
     where a.kind = 'hoan'
  ), r as (                                   -- tiền còn nằm trong két = đã nhận − đã chi ra đúng kênh
    select coalesce(sum(cash_part), 0) - coalesce(sum(amount) filter (where settled and settled_method like 'Tiền mặt%'), 0) as cash_refund,
           coalesce(sum(amount - cash_part), 0) - coalesce(sum(amount) filter (where settled and settled_method = 'Chuyển khoản QR'), 0) as transfer_refund
      from h
  ), bg as (                                  -- bù giờ quầy này đã thu trong ngày (0124), theo cách khách trả
    select coalesce(sum(overtime_amount) filter (where ot_method like 'Tiền mặt%'), 0) as c,
           coalesce(sum(overtime_amount) filter (where ot_method = 'Chuyển khoản QR'), 0) as tr
      from public.orders
     where ot_counter = p_counter and overtime_amount > 0 and status <> 'Hủy'
       and ot_received_at >= p_day::timestamp at time zone 'Asia/Ho_Chi_Minh'
       and ot_received_at < (p_day + 1)::timestamp at time zone 'Asia/Ho_Chi_Minh'
  )
  select jsonb_build_object(
    'counter', p_counter, 'orders', s.orders,
    'cash_sales', s.cash_base + x.cash_extra, 'cash_orders', s.cash_orders, 'cash_refund', r.cash_refund,
    'cash', s.cash_base + x.cash_extra + r.cash_refund + bg.c, 'overtime_cash', bg.c,
    'transfer_sales', s.transfer_base + x.transfer_extra, 'transfer_orders', s.transfer_orders, 'transfer_refund', r.transfer_refund,
    'transfer', s.transfer_base + x.transfer_extra + r.transfer_refund + bg.tr, 'overtime_transfer', bg.tr)
    from s, x, r, bg
$function$;

revoke execute on function private.einvoice_prepare_core(text, text, text, text, text, boolean, boolean, text) from public, anon, authenticated;

-- Bù giờ đã thu hôm nay (giờ Việt Nam): in lại vé, xem khoản nào chưa có số hóa đơn
create or replace function public.ot_collected_today() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not (private.has_perm('finance.mark_paid') or private.has_perm('finance.reconcile')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
      'code', o.code, 'amount', o.overtime_amount, 'cars', coalesce(o.vehicle_codes, ''), 'at', o.ot_received_at,
      'invoice_no', coalesce(e.invoice_no, ''), 'invoice_status', coalesce(e.status, ''),
      'in_ticket_invoice', exists (select 1 from public.einvoices v where v.kind = 've' and o.code = any (v.order_codes)
         and v.total_with_tax > (select sum(x.amount - x.overtime_amount) from public.orders x where x.code = any (v.order_codes))))
      order by o.ot_received_at desc)
    from public.orders o
    left join public.einvoices e on e.group_key = o.code || ':BG'
   where o.overtime_amount > 0 and o.status <> 'Hủy'
     and o.ot_received_at >= ((now() at time zone 'Asia/Ho_Chi_Minh')::date)::timestamp at time zone 'Asia/Ho_Chi_Minh'), '[]'::jsonb);
end $$;
revoke execute on function public.ot_collected_today() from public, anon;
grant execute on function public.ot_collected_today() to authenticated;
