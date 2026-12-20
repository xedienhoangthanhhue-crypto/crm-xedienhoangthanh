-- Email khách nhận hóa đơn nhập lúc bán vé công ty (không lưu vào đơn, chỉ chuyển qua Viettel).
-- Thêm tham số p_email (mặc định null): app cũ gọi 1 tham số vẫn chạy.
drop function if exists public.einvoice_prepare_sale(text);

create or replace function public.einvoice_prepare_sale(p_order_code text, p_email text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare o public.orders%rowtype; v_retail boolean;
begin
  perform private.assert_perm('ticket.invoice');
  select * into o from public.orders where code = p_order_code;
  if not found then raise exception 'Không tìm thấy đơn'; end if;
  -- khóa tổng: bỏ qua êm (không báo lỗi làm vướng việc bán vé)
  if coalesce((select value from public.app_settings where key = 'einvoice_locked'), '1') <> '0' then
    return jsonb_build_object('skip', true, 'locked', true);
  end if;
  if o.created_at < now() - interval '12 hours' then raise exception 'Đơn đã quá cũ, nhờ kế toán xuất hóa đơn'; end if;
  v_retail := coalesce(btrim(o.invoice_company), '') = '' or coalesce(btrim(o.invoice_tax_code), '') = '';
  if v_retail then
    if coalesce((select value from public.app_settings where key = 'einvoice_retail_auto'), '0') <> '1' then
      return jsonb_build_object('skip', true);
    end if;
    if not o.paid or o.amount <= 0 then return jsonb_build_object('skip', true); end if;
    return private.einvoice_prepare_core(o.code, null, null, null, null, true, true);
  end if;
  return private.einvoice_prepare_core(coalesce(o.group_id::text, o.code), o.invoice_company, o.invoice_tax_code,
                                       coalesce(o.invoice_address, ''), p_email, true, false);
end $$;

revoke execute on function public.einvoice_prepare_sale(text, text) from public, anon;
grant execute on function public.einvoice_prepare_sale(text, text) to authenticated;
