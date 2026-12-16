-- 0095: einvoice_list lỗi trên Postgres thật ("subquery uses ungrouped column o.group_id") làm màn Hóa đơn điện tử không tải được danh sách chờ xuất.
-- Sửa: gom nhóm trước, rồi lọc đã hoàn tất + chưa có hóa đơn ở lớp ngoài. Kết quả giữ nguyên.

create or replace function public.einvoice_list(p_from date DEFAULT NULL::date, p_to date DEFAULT NULL::date)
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
                     sum(o.amount)::bigint as total, sum(o.guests)::int as guests,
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
      select jsonb_agg(jsonb_build_object('id', e.id, 'group_key', e.group_key, 'order_codes', e.order_codes, 'status', e.status,
               'buyer_company', e.buyer_company, 'buyer_tax_code', e.buyer_tax_code, 'buyer_address', e.buyer_address, 'buyer_email', e.buyer_email, 'total_with_tax', e.total_with_tax,
               'invoice_no', e.invoice_no, 'reservation_code', e.reservation_code, 'error_code', e.error_code,
               'error_text', e.error_text, 'created_at', e.created_at, 'last_sent_at', e.last_sent_at, 'attempts', e.attempts)
             order by e.created_at desc)
        from (select * from public.einvoices order by created_at desc limit 200) e
    ), '[]'::jsonb),
    'now', now()
  );
end $function$
;
