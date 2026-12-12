-- M14b: khách đề nghị hóa đơn thì xuất NGAY lúc bán, số hóa đơn in lên vé (chủ chốt 12/12/2026).
--  * Một hóa đơn cho cả đoàn (group_id); mọi vé của đoàn in cùng số.
--  * Hóa đơn lúc bán chỉ có tiền vé. Bù giờ thu thêm sau KHÔNG nằm trong hóa đơn (trigger chỉ khóa phần tiền vé).
--  * Khách không đề nghị thì không có hóa đơn.
--  * Quầy (ticket.invoice) chỉ được ghi hóa đơn của chính mình vừa tạo trong 15 phút; kế toán (finance.einvoice_issue) như cũ.

-- ---------- lõi chuẩn bị (dùng cho cả kế toán và quầy) ----------
create or replace function private.einvoice_prepare_core(p_group_key text, p_company text, p_tax_code text,
  p_address text, p_email text, p_sale boolean) returns jsonb
language plpgsql security definer set search_path = '' as $$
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
  if v_tax ~ '^[0-9]{13}$' then v_tax := left(v_tax, 10) || '-' || right(v_tax, 3); end if;
  if v_tax !~ '^[0-9]{10}(-[0-9]{3})?$' then raise exception 'Mã số thuế phải 10 số (hoặc 10 số - 3 số chi nhánh)'; end if;
  if length(v_company) < 3 then raise exception 'Nhập tên công ty người mua'; end if;
  if length(v_address) < 3 then raise exception 'Nhập địa chỉ người mua'; end if;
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
    select array_agg(o.code order by o.code) into v_codes
      from public.orders o where coalesce(o.group_id::text, o.code) = p_group_key and o.status <> 'Hủy';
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
  select coalesce(sum(amount), 0) into v_total from public.orders where code = any(v_codes);
  if v_total <= 0 then raise exception 'Đoàn này tổng tiền bằng 0, không xuất hóa đơn'; end if;

  if e.id is null then
    insert into public.einvoices (group_key, order_codes, transaction_uuid, buyer_company, buyer_tax_code, buyer_address,
                                  buyer_email, vat_percent, attempts, last_sent_at, created_by)
    values (p_group_key, v_codes, gen_random_uuid()::text, v_company, v_tax, v_address, v_email, v_vat, 1, now(), public.my_code())
    returning * into e;
  end if;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'einvoices', e.id::text, 'EINVOICE_PREPARE',
          jsonb_build_object('group_key', p_group_key, 'orders', v_codes, 'at_sale', p_sale));

  return jsonb_build_object(
    'id', e.id, 'transaction_uuid', e.transaction_uuid, 'vat', v_vat,
    'template_code', v_set ->> 'einvoice_template_code', 'series', v_set ->> 'einvoice_series',
    'invoice_type', coalesce(v_set ->> 'einvoice_invoice_type', '1'),
    'seller_name', v_set ->> 'einvoice_seller_name', 'seller_address', v_set ->> 'einvoice_seller_address',
    'buyer', jsonb_build_object('company', e.buyer_company, 'tax_code', e.buyer_tax_code, 'address', e.buyer_address, 'email', e.buyer_email),
    'lines', (select jsonb_agg(jsonb_build_object('order_code', o.code, 'route_name', coalesce(r.name, o.route_code),
                'ticket', o.amount - o.overtime_amount, 'overtime', o.overtime_amount, 'method', o.payment_method) order by o.code)
                from public.orders o left join public.routes r on r.code = o.route_code where o.code = any(v_codes))
  );
end $$;

create or replace function public.einvoice_prepare(p_group_key text, p_company text, p_tax_code text,
  p_address text, p_email text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  perform private.assert_perm('finance.einvoice_issue');
  return private.einvoice_prepare_core(p_group_key, p_company, p_tax_code, p_address, p_email, false);
end $$;

-- Quầy: xuất hóa đơn cho đơn VỪA bán (thông tin công ty lấy từ chính đơn, không nhận từ client)
create or replace function public.einvoice_prepare_sale(p_order_code text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare o public.orders%rowtype;
begin
  perform private.assert_perm('ticket.invoice');
  select * into o from public.orders where code = p_order_code;
  if not found then raise exception 'Không tìm thấy đơn'; end if;
  if o.created_at < now() - interval '12 hours' then raise exception 'Đơn đã quá cũ, nhờ kế toán xuất hóa đơn'; end if;
  if coalesce(btrim(o.invoice_company), '') = '' or coalesce(btrim(o.invoice_tax_code), '') = '' then
    raise exception 'Đơn này không có thông tin công ty để xuất hóa đơn';
  end if;
  return private.einvoice_prepare_core(coalesce(o.group_id::text, o.code), o.invoice_company, o.invoice_tax_code,
                                       coalesce(o.invoice_address, ''), null, true);
end $$;

-- ---------- quầy được ghi hóa đơn của chính mình vừa tạo ----------
create or replace function public.einvoice_set_payload(p_id bigint, p_payload jsonb, p_before_tax bigint, p_tax bigint, p_with_tax bigint) returns void
language plpgsql security definer set search_path = '' as $$
declare e public.einvoices%rowtype; v_sum bigint;
begin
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
end $$;

create or replace function public.einvoice_record(p_id bigint, p_result jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare e public.einvoices%rowtype; v_kind text := p_result ->> 'kind';
begin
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
end $$;

-- ---------- số hóa đơn để in lên vé ----------
create or replace function public.einvoice_for_order(p_code text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare e public.einvoices%rowtype;
begin
  perform private.assert_perm('ticket.view');
  select * into e from public.einvoices where p_code = any(order_codes);
  if not found then return null; end if;
  return jsonb_build_object('status', e.status, 'invoice_no', e.invoice_no,
                            'series', e.payload -> 'generalInvoiceInfo' ->> 'invoiceSeries', 'reservation_code', e.reservation_code);
end $$;

-- ---------- khóa: chỉ phần TIỀN VÉ không đổi; bù giờ thu thêm sau vẫn được ----------
create or replace function private.orders_einvoice_lock() returns trigger
language plpgsql security definer set search_path = '' as $$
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
  return null;
end $$;

revoke execute on function public.einvoice_prepare_sale(text), public.einvoice_for_order(text) from public, anon;
grant execute on function public.einvoice_prepare_sale(text), public.einvoice_for_order(text) to authenticated;
revoke execute on function private.einvoice_prepare_core(text, text, text, text, text, boolean) from public, anon, authenticated;
