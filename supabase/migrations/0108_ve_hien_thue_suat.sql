-- 0108: einvoice_for_order trả thêm thuế suất (in dòng "Giá trên đã bao gồm N% thuế GTGT" trên vé). Chỉ thêm khóa JSON.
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
                            'vat', e.vat_percent,
                            'reservation_code', e.reservation_code);
end $$;
revoke execute on function public.einvoice_for_order(text) from public, anon;
grant execute on function public.einvoice_for_order(text) to authenticated;
