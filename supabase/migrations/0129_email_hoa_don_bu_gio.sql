-- Ô email ở khung BÙ GIỜ (chủ yêu cầu 26/12/2026): khách cần hóa đơn thì quầy nhập email lúc thu, email đi kèm hóa đơn bù giờ sang Viettel.
-- Email không lưu vào đơn. Thêm tham số p_email (mặc định null): app cũ gọi 1 tham số vẫn chạy. Không đụng công tắc / khóa tổng hóa đơn.
drop function if exists public.einvoice_prepare_overtime(text);
create or replace function public.einvoice_prepare_overtime(p_order_code text, p_email text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare o public.orders%rowtype; v_retail boolean; v_email text := nullif(btrim(coalesce(p_email, '')), '');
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
  -- gửi lại (Viettel lỗi lần trước) mà không nhập email: giữ email đã nhập lúc thu
  if v_email is null then select e.buyer_email into v_email from public.einvoices e where e.group_key = o.code || ':BG'; end if;
  v_retail := coalesce(btrim(o.invoice_company), '') = '' or coalesce(btrim(o.invoice_tax_code), '') = '';
  if v_retail and coalesce((select value from public.app_settings where key = 'einvoice_retail_auto'), '0') <> '1' then
    return jsonb_build_object('skip', true);
  end if;
  if v_retail then
    return private.einvoice_prepare_core(o.code || ':BG', null, null, null, v_email, true, true, 'bu_gio');
  end if;
  return private.einvoice_prepare_core(o.code || ':BG', o.invoice_company, o.invoice_tax_code, coalesce(o.invoice_address, ''),
                                       v_email, true, false, 'bu_gio');
end $$;
revoke execute on function public.einvoice_prepare_overtime(text, text) from public, anon;
grant execute on function public.einvoice_prepare_overtime(text, text) to authenticated;

-- Nội dung giống 0126, chỉ khác: khách lẻ giữ email nếu nơi gọi truyền vào (vé bán lẻ vẫn truyền null).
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
revoke execute on function private.einvoice_prepare_core(text, text, text, text, text, boolean, boolean, text) from public, anon, authenticated;
