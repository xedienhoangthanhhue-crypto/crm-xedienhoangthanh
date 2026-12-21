-- 0118: quầy xác nhận ĐÃ IN vé (chủ chốt 21/12/2026).
-- Trình duyệt không biết giấy đã ra thật chưa, nên quầy bấm "Đã in rồi"; vé chưa bấm nằm trong danh sách "Chưa in".
-- Đơn cũ (trước migration) = false (không đòi in lại); đơn mới tạo ra mặc định = true.
alter table public.orders add column if not exists print_pending boolean not null default false;
alter table public.orders add column if not exists printed_at timestamptz;
alter table public.orders add column if not exists printed_by text;
alter table public.orders alter column print_pending set default true;

create index if not exists orders_print_pending_idx on public.orders (created_at) where print_pending;

-- Xác nhận đã in (một hoặc nhiều vé). Nhật ký tự ghi bởi trigger log_orders (trước/sau, người bấm).
create or replace function public.ticket_mark_printed(p_codes text[]) returns int
language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  perform private.assert_perm('ticket.view');
  if coalesce(array_length(p_codes, 1), 0) = 0 then return 0; end if;
  if array_length(p_codes, 1) > 50 then raise exception 'Xác nhận tối đa 50 vé một lần'; end if;
  update public.orders
     set print_pending = false, printed_at = now(), printed_by = public.my_code()
   where code = any (p_codes) and print_pending;
  get diagnostics n = row_count;
  return n;
end $$;

-- Danh sách vé chưa xác nhận đã in (đơn hủy không tính), mới nhất trước.
create or replace function public.tickets_unprinted() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.assert_perm('ticket.view');
  return coalesce((
    select jsonb_agg(jsonb_build_object('code', t.code, 'created_at', t.created_at, 'route_name', t.route_name,
                                         'guests', t.guests, 'status', t.status) order by t.created_at desc)
      from (select o.code, o.created_at, r.name as route_name, o.guests, o.status
              from public.orders o join public.routes r on r.code = o.route_code
             where o.print_pending and o.status <> 'Hủy'
             order by o.created_at desc limit 50) t
  ), '[]'::jsonb);
end $$;

revoke execute on function public.ticket_mark_printed(text[]), public.tickets_unprinted() from public, anon;
grant execute on function public.ticket_mark_printed(text[]), public.tickets_unprinted() to authenticated;

-- bảng orders cấp quyền đọc theo từng cột (0042): cột mới phải được cấp lại
grant select (print_pending, printed_at, printed_by) on public.orders to authenticated;
