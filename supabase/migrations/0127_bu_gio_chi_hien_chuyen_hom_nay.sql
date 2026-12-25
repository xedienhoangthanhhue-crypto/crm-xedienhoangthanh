-- 0127: ô BÙ GIỜ hiện cả khoản của chuyến ngày cũ mà hôm nay mới bấm "đã nhận" (25/12/2026: 11 khoản của 17–22/12),
-- quầy tưởng là tiền thu hôm nay. Trả thêm giờ xe về để màn hình tách riêng; hóa đơn quầy chỉ xuất được trong 12 giờ (0126).
create or replace function public.ot_collected_today() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not (private.has_perm('finance.mark_paid') or private.has_perm('finance.reconcile')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
      'code', o.code, 'amount', o.overtime_amount, 'cars', coalesce(o.vehicle_codes, ''), 'at', o.ot_received_at,
      'today_trip', coalesce((o.ended_at at time zone 'Asia/Ho_Chi_Minh')::date = (now() at time zone 'Asia/Ho_Chi_Minh')::date, false),
      'can_invoice', coalesce(o.ended_at >= now() - interval '12 hours', false),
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
