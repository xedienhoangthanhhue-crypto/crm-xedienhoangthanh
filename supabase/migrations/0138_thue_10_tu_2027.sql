-- THUẾ GTGT 10% TỪ 01/01/2027 (chủ yêu cầu 29/12/2026): Nghị quyết 204/2025/QH15 giảm còn 8% chỉ đến hết 31/12/2026.
-- Tự đổi đúng 0h ngày 01/01/2027 giờ Việt Nam. Vé bán trong năm 2026 vẫn 8% dù xuất hóa đơn muộn.
-- Ký hiệu hóa đơn theo NĂM LẬP HÓA ĐƠN: C26GPA → C27GPA cùng lúc (Viettel tự tạo ký hiệu mới), tính theo ngày bấm xuất.
-- Giá vé giữ nguyên (đã gồm thuế), chỉ đổi phần tách thuế. Không đụng công tắc / khóa tổng hóa đơn.
insert into public.app_settings (key, value) values
  ('einvoice_vat_next', '10'), ('einvoice_vat_next_from', '2027-01-01'), ('einvoice_series_next', 'C27GPA')
on conflict (key) do nothing;

create or replace function private.einvoice_vat_next_on(p_day date) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce(p_day >= (select nullif(value, '')::date from public.app_settings where key = 'einvoice_vat_next_from')
                  and (select nullif(value, '') from public.app_settings where key = 'einvoice_vat_next') is not null, false)
$$;
revoke execute on function private.einvoice_vat_next_on(date) from public, anon, authenticated;

create or replace function private.einvoice_vat(p_day date) returns numeric
language sql stable security definer set search_path = '' as $$
  select nullif(value, '')::numeric from public.app_settings
   where key = case when private.einvoice_vat_next_on(p_day) then 'einvoice_vat_next' else 'einvoice_vat_percent' end
$$;
revoke execute on function private.einvoice_vat(date) from public, anon, authenticated;

create or replace function private.einvoice_series(p_day date) returns text
language sql stable security definer set search_path = '' as $$
  select coalesce(
    (select nullif(btrim(value), '') from public.app_settings
      where key = 'einvoice_series_next'
        and p_day >= (select nullif(value, '')::date from public.app_settings where key = 'einvoice_vat_next_from')),
    (select nullif(btrim(value), '') from public.app_settings where key = 'einvoice_series'))
$$;
revoke execute on function private.einvoice_series(date) from public, anon, authenticated;

-- Lưu cài đặt: từ ngày đổi thuế thì ô thuế suất ghi vào mức mới, mức của năm 2026 giữ nguyên.
create or replace function public.einvoice_save_settings(p_vat numeric, p_template text, p_series text,
  p_seller_name text, p_seller_address text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform private.assert_perm('finance.einvoice_issue');
  if p_vat is null or p_vat < 0 or p_vat > 10 then raise exception 'Thuế suất phải từ 0 đến 10 (%%)'; end if;
  if length(btrim(coalesce(p_template, ''))) < 1 or length(btrim(coalesce(p_series, ''))) < 1 then
    raise exception 'Nhập mẫu số và ký hiệu hóa đơn (lấy trên web SInvoice)';
  end if;
  if length(btrim(coalesce(p_seller_name, ''))) < 3 or length(btrim(coalesce(p_seller_address, ''))) < 3 then
    raise exception 'Nhập tên và địa chỉ bên bán';
  end if;
  insert into public.app_settings (key, value, updated_at) values
    (case when private.einvoice_vat_next_on((now() at time zone 'Asia/Ho_Chi_Minh')::date)
          then 'einvoice_vat_next' else 'einvoice_vat_percent' end, p_vat::text, now()),
    ('einvoice_template_code', btrim(p_template), now()),
    (case when private.einvoice_vat_next_on((now() at time zone 'Asia/Ho_Chi_Minh')::date)
          then 'einvoice_series_next' else 'einvoice_series' end, btrim(p_series), now()),
    ('einvoice_seller_name', btrim(p_seller_name), now()),
    ('einvoice_seller_address', btrim(p_seller_address), now())
  on conflict (key) do update set value = excluded.value, updated_at = excluded.updated_at;
end $$;
revoke execute on function public.einvoice_save_settings(numeric, text, text, text, text) from public, anon;
grant execute on function public.einvoice_save_settings(numeric, text, text, text, text) to authenticated;

-- Giống 0136, khác: thuế suất lấy theo ngày.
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
    -- khách lẻ: không có tên công ty / mã số thuế người mua; email chỉ có khi quầy nhập (0129)
    v_company := 'Khách lẻ'; v_tax := null; v_address := '';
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
    if e.status = 'da_phat_hanh' then raise exception 'Vé này đã có hóa đơn số %', coalesce(e.invoice_no, '?'); end if;
    if e.status <> 'loi_du_lieu' then raise exception 'Đang chờ kết quả từ Viettel, bấm Kiểm tra lại'; end if;
    update public.einvoices set buyer_company = v_company, buyer_tax_code = v_tax, buyer_address = v_address,
           buyer_email = v_email, status = 'dang_gui', attempts = attempts + 1, last_sent_at = now(),
           error_code = null, error_text = null
     where id = e.id returning * into e;
    v_codes := e.order_codes;
  else
    -- MỖI VÉ MỘT HÓA ĐƠN, khách lẻ lẫn khách công ty (khóa = mã đơn)
    select array_agg(o.code order by o.code) into v_codes
      from public.orders o
     where o.status <> 'Hủy' and o.code = p_group_key;
    if p_kind = 'bu_gio' then v_codes := array[split_part(p_group_key, ':', 1)]; end if;
    if v_codes is null then raise exception 'Không tìm thấy vé này'; end if;
    perform 1 from public.orders o where o.code = any(v_codes) for update;
    -- đoàn cũ đã có hóa đơn GỘP (trước 0136): không xuất thêm lần nữa cho từng vé
    if p_kind = 've' then
      select * into e from public.einvoices x where x.kind = 've' and x.order_codes && v_codes limit 1;
      if found then raise exception 'Vé % đã nằm trong hóa đơn số %', p_group_key, coalesce(e.invoice_no, '(đang chờ số)'); end if;
    end if;
    select count(*) into v_bad from public.orders o
     where o.code = any(v_codes) and not (o.paid and (p_sale or o.status = 'Hoàn tất'));
    if v_bad > 0 then
      if p_sale then raise exception 'Đơn chưa thu tiền, chưa xuất hóa đơn được'; end if;
      raise exception 'Vé % chưa Hoàn tất hoặc chưa thu tiền, chưa xuất hóa đơn được', p_group_key;
    end if;
  end if;

  select coalesce(jsonb_object_agg(s.key, s.value), '{}'::jsonb) into v_set from public.app_settings s where s.key like 'einvoice\_%';
  if coalesce(v_set ->> 'einvoice_vat_percent', '') = '' or coalesce(v_set ->> 'einvoice_template_code', '') = ''
     or coalesce(v_set ->> 'einvoice_series', '') = '' or coalesce(v_set ->> 'einvoice_seller_name', '') = ''
     or coalesce(v_set ->> 'einvoice_seller_address', '') = '' then
    raise exception 'Chưa cấu hình hóa đơn: điền thuế suất, mẫu số, ký hiệu, tên và địa chỉ bên bán ở phần Cài đặt hóa đơn';
  end if;
  -- thuế suất theo NGÀY BÁN VÉ (bù giờ: ngày thu), không theo ngày bấm xuất
  v_vat := private.einvoice_vat(((case when coalesce(e.kind, p_kind) = 'bu_gio' then coalesce(e.created_at, now())
                                       else (select min(o.created_at) from public.orders o where o.code = any(v_codes)) end)
                                 at time zone 'Asia/Ho_Chi_Minh')::date);
  v_total := private.einvoice_due(coalesce(e.kind, p_kind), v_codes);
  if v_total <= 0 then raise exception 'Vé này tiền bằng 0, không xuất hóa đơn'; end if;

  if e.id is null then
    insert into public.einvoices (group_key, order_codes, transaction_uuid, buyer_company, buyer_tax_code, buyer_address,
                                  buyer_email, vat_percent, attempts, last_sent_at, created_by, kind)
    values (p_group_key, v_codes, gen_random_uuid()::text, v_company, v_tax, v_address, v_email, v_vat, 1, now(), public.my_code(), p_kind)
    returning * into e;
  else
    -- xuất lại sau khi Viettel từ chối: ghi đúng thuế suất đã gửi, vé in theo số này
    update public.einvoices set vat_percent = v_vat where id = e.id and vat_percent is distinct from v_vat;
  end if;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'einvoices', e.id::text, 'EINVOICE_PREPARE',
          jsonb_build_object('group_key', p_group_key, 'orders', v_codes, 'at_sale', p_sale, 'kind', e.kind));

  return jsonb_build_object(
    'id', e.id, 'transaction_uuid', e.transaction_uuid, 'vat', v_vat,
    'template_code', v_set ->> 'einvoice_template_code', 'series', private.einvoice_series((now() at time zone 'Asia/Ho_Chi_Minh')::date),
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
revoke execute on function private.einvoice_prepare_core(text, text, text, text, text, boolean, boolean, text) from public, anon, authenticated;

-- Giống 0136, khác: trả thuế suất đang áp dụng hôm nay và mức sắp đổi (nếu chưa tới ngày).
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
    'settings', (select coalesce(jsonb_object_agg(s.key, s.value), '{}'::jsonb) from public.app_settings s where s.key like 'einvoice\_%')
      || case when private.einvoice_vat((now() at time zone 'Asia/Ho_Chi_Minh')::date) is null then '{}'::jsonb
              else jsonb_build_object('einvoice_vat_percent', private.einvoice_vat((now() at time zone 'Asia/Ho_Chi_Minh')::date)::text) end
      || jsonb_build_object('einvoice_series', private.einvoice_series((now() at time zone 'Asia/Ho_Chi_Minh')::date))
      || case when private.einvoice_vat_next_on((now() at time zone 'Asia/Ho_Chi_Minh')::date)
              then '{"einvoice_vat_next": null, "einvoice_vat_next_from": null, "einvoice_series_next": null}'::jsonb else '{}'::jsonb end,
    'eligible', coalesce((
      select jsonb_agg(x order by x.day desc, x.group_key)
        from (
          select o.code as group_key, (o.created_at at time zone 'Asia/Ho_Chi_Minh')::date as day,
                 array[o.code] as order_codes, o.invoice_company as company, o.invoice_tax_code as tax_code, o.invoice_address as address,
                 private.einvoice_due('ve', array[o.code]) as total, o.guests
            from public.orders o
           where o.status = 'Hoàn tất' and o.paid
             and (o.created_at at time zone 'Asia/Ho_Chi_Minh')::date between v_from and v_to
             and coalesce(btrim(o.invoice_company), '') <> '' and coalesce(btrim(o.invoice_tax_code), '') <> ''
             and not exists (select 1 from public.einvoices e where e.kind = 've' and o.code = any (e.order_codes))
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
revoke execute on function public.einvoice_list(date, date) from public, anon;
grant execute on function public.einvoice_list(date, date) to authenticated;
