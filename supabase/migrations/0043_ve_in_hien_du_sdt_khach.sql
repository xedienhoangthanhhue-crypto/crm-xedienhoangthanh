-- Chủ chốt (09/12/2026): vé / phiếu thu in ĐỦ số điện thoại khách (thay số che của 0042).
-- Chỉ áp cho vé in: người gọi phải có ticket.view, mỗi lần mở vé ghi change_log PHONE_VIEW (không ghi số).
-- Quá 200 vé / giờ một người (không phải nhịp bán bình thường) thì trả số che, vé vẫn in được.
create or replace function public.order_receipt_phones(p_code text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me text := public.my_code();
  ph text;
  inv text;
begin
  perform private.assert_perm('ticket.view');
  select coalesce(customer_phone, ''), coalesce(invoice_phone, '') into ph, inv
    from public.orders where code = p_code;
  if not found then return '{}'::jsonb; end if;
  if ph = '' and inv = '' then return jsonb_build_object('phone', '', 'invoice_phone', ''); end if;

  if (select count(*) from public.change_log
       where at > now() - interval '1 hour' and actor = me and op = 'PHONE_VIEW') >= 200 then
    return jsonb_build_object('phone', private.mask_phone(ph), 'invoice_phone', private.mask_phone(inv));
  end if;

  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (me, public.my_role()::text, 'orders', p_code, 'PHONE_VIEW', jsonb_build_object('at', 've_in'));
  return jsonb_build_object('phone', ph, 'invoice_phone', inv);
end $$;

revoke execute on function public.order_receipt_phones(text) from public, anon;
grant execute on function public.order_receipt_phones(text) to authenticated;
