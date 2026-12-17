-- 0104: hóa đơn vé cho KHÁCH LẺ, số hóa đơn in lên mọi vé (chủ chốt 17/12/2026).
--  * Đơn không có thông tin công ty vẫn xuất được hóa đơn: người mua ghi "Khách lẻ", không có mã số thuế.
--  * Công tắc app_settings.einvoice_retail_auto: '0' (mặc định, TẮT) thì bán xong KHÔNG tự xuất; '1' thì tự xuất cho mọi vé.
--    Đưa code lên trước, bật công tắc sau khi đã thử vài vé thật.
--  * Chỉ THÊM: khóa mới trong kết quả JSON, cột buyer_tax_code cho phép rỗng. Bản app cũ chạy song song vẫn đúng.
--  * Lưu ý đã biết: đơn có hóa đơn thì trigger orders_einvoice_lock chặn hủy / đổi tiền vé (cần hóa đơn điều chỉnh).

alter table public.einvoices alter column buyer_tax_code drop not null;
alter table public.einvoices drop constraint if exists einvoices_buyer_tax_code_check;
alter table public.einvoices add constraint einvoices_buyer_tax_code_chk
  check (buyer_tax_code is null or buyer_tax_code ~ '^[0-9]{10}(-[0-9]{3})?$');

insert into public.app_settings (key, value) values ('einvoice_retail_auto', '0') on conflict (key) do nothing;

drop function if exists private.einvoice_prepare_core(text, text, text, text, text, boolean);
create or replace function private.einvoice_prepare_core(p_group_key text, p_company text, p_tax_code text,
  p_address text, p_email text, p_sale boolean, p_retail boolean default false) returns jsonb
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
    'buyer', jsonb_build_object('retail', p_retail, 'company', e.buyer_company, 'tax_code', e.buyer_tax_code, 'address', e.buyer_address, 'email', e.buyer_email),
    'lines', (select jsonb_agg(jsonb_build_object('order_code', o.code, 'route_name', coalesce(r.name, o.route_code),
                'ticket', o.amount - o.overtime_amount, 'overtime', o.overtime_amount, 'method', o.payment_method) order by o.code)
                from public.orders o left join public.routes r on r.code = o.route_code where o.code = any(v_codes))
  );
end $$;

revoke execute on function private.einvoice_prepare_core(text, text, text, text, text, boolean, boolean) from public, anon, authenticated;

create or replace function public.einvoice_prepare(p_group_key text, p_company text, p_tax_code text,
  p_address text, p_email text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  perform private.assert_perm('finance.einvoice_issue');
  return private.einvoice_prepare_core(p_group_key, p_company, p_tax_code, p_address, p_email, false, false);
end $$;

create or replace function public.einvoice_prepare_sale(p_order_code text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare o public.orders%rowtype; v_retail boolean;
begin
  perform private.assert_perm('ticket.invoice');
  select * into o from public.orders where code = p_order_code;
  if not found then raise exception 'Không tìm thấy đơn'; end if;
  if o.created_at < now() - interval '12 hours' then raise exception 'Đơn đã quá cũ, nhờ kế toán xuất hóa đơn'; end if;
  v_retail := coalesce(btrim(o.invoice_company), '') = '' or coalesce(btrim(o.invoice_tax_code), '') = '';
  if v_retail then
    -- khách lẻ: chỉ xuất khi chủ bật công tắc; tắt thì bỏ qua êm, không báo lỗi
    if coalesce((select value from public.app_settings where key = 'einvoice_retail_auto'), '0') <> '1' then
      return jsonb_build_object('skip', true);
    end if;
    -- đơn chưa thu (khách dọc đường lái xe thu sau) hoặc 0 đồng: chưa xuất, không báo lỗi
    if not o.paid or o.amount <= 0 then return jsonb_build_object('skip', true); end if;
    return private.einvoice_prepare_core(coalesce(o.group_id::text, o.code), null, null, null, null, true, true);
  end if;
  return private.einvoice_prepare_core(coalesce(o.group_id::text, o.code), o.invoice_company, o.invoice_tax_code,
                                       coalesce(o.invoice_address, ''), null, true, false);
end $$;

-- số hóa đơn để in lên vé: thêm mẫu số (lấy từ nội dung đã gửi)
create or replace function public.einvoice_for_order(p_code text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare e public.einvoices%rowtype;
begin
  perform private.assert_perm('ticket.view');
  select * into e from public.einvoices where p_code = any(order_codes);
  if not found then return null; end if;
  return jsonb_build_object('status', e.status, 'invoice_no', e.invoice_no,
                            'series', e.payload -> 'generalInvoiceInfo' ->> 'invoiceSeries',
                            'template', e.payload -> 'generalInvoiceInfo' ->> 'templateCode',
                            'reservation_code', e.reservation_code);
end $$;

revoke execute on function public.einvoice_prepare(text, text, text, text, text), public.einvoice_prepare_sale(text), public.einvoice_for_order(text) from public, anon;
grant execute on function public.einvoice_prepare(text, text, text, text, text), public.einvoice_prepare_sale(text), public.einvoice_for_order(text) to authenticated;
