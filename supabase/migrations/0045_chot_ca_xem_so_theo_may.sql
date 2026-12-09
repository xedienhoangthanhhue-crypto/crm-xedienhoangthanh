-- Chốt ca dễ hiểu hơn (09/12/2026): quầy / kế toán xem trước "số theo máy" của từng quầy.
-- shift_close và shift_preview dùng CHUNG private.shift_expected, nên số xem trước = số chốt.
-- Công thức giữ nguyên 0031: đơn đã thu chưa hủy + tiền của đơn hủy / giảm giá còn chưa hoàn cho khách.

create or replace function private.shift_expected(p_day date, p_counter text) returns jsonb
language sql stable set search_path = '' as $$
  with o as (
    select * from public.orders
     where counter = p_counter
       and created_at >= p_day::timestamp at time zone 'Asia/Ho_Chi_Minh'
       and created_at < (p_day + 1)::timestamp at time zone 'Asia/Ho_Chi_Minh'
  ), s as (
    select coalesce(sum(amount) filter (where status <> 'Hủy' and paid and payment_method like 'Tiền mặt%'), 0) as cash_sales,
           count(*) filter (where status <> 'Hủy' and paid and payment_method like 'Tiền mặt%') as cash_orders,
           coalesce(sum(amount) filter (where status <> 'Hủy' and paid and payment_method = 'Chuyển khoản QR'), 0) as transfer_sales,
           count(*) filter (where status <> 'Hủy' and paid and payment_method = 'Chuyển khoản QR') as transfer_orders,
           count(*) filter (where status <> 'Hủy') as orders
      from o
  ), r as (
    select coalesce(sum(a.amount) filter (where o.payment_method like 'Tiền mặt%'), 0) as cash_refund,
           coalesce(sum(a.amount) filter (where o.payment_method = 'Chuyển khoản QR'), 0) as transfer_refund
      from public.order_adjustments a join o on o.code = a.order_code
     where a.kind = 'hoan' and not a.settled
  )
  select jsonb_build_object(
    'counter', p_counter, 'orders', s.orders,
    'cash_sales', s.cash_sales, 'cash_orders', s.cash_orders, 'cash_refund', r.cash_refund,
    'cash', s.cash_sales + r.cash_refund,
    'transfer_sales', s.transfer_sales, 'transfer_orders', s.transfer_orders, 'transfer_refund', r.transfer_refund,
    'transfer', s.transfer_sales + r.transfer_refund)
    from s, r
$$;
revoke execute on function private.shift_expected(date, text) from public, anon, authenticated;

create or replace function public.shift_preview(p_day date default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare d date := coalesce(p_day, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
begin
  if not (private.has_perm('finance.reconcile') or private.has_perm('finance.mark_paid') or private.has_perm('expense.create')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  return jsonb_build_object(
    'counters', jsonb_build_array(private.shift_expected(d, 'Sau Điện Thái Hòa'), private.shift_expected(d, 'Cửa Hiển Nhơn')),
    -- khách dọc đường do lái xe thu: không thuộc quầy nào, kế toán thu riêng
    'road_cash', (select coalesce(sum(amount), 0) from public.orders
                   where coalesce(counter, '') = '' and paid and status <> 'Hủy' and payment_method like 'Tiền mặt%'
                     and created_at >= d::timestamp at time zone 'Asia/Ho_Chi_Minh'
                     and created_at < (d + 1)::timestamp at time zone 'Asia/Ho_Chi_Minh'));
end $$;
revoke execute on function public.shift_preview(date) from public, anon;
grant execute on function public.shift_preview(date) to authenticated;

create or replace function public.shift_close(
  p_counter text, p_day date, p_counted_cash int, p_counted_transfer int, p_note text
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  d date := coalesce(p_day, today);
  d0 timestamptz := (coalesce(p_day, today))::timestamp at time zone 'Asia/Ho_Chi_Minh';
  e jsonb; exp_cash bigint; exp_tr bigint; n int; wp int; rc int; diff_c bigint; diff_t bigint; v_id bigint;
begin
  perform private.assert_perm('finance.mark_paid');
  if p_counter not in ('Sau Điện Thái Hòa', 'Cửa Hiển Nhơn') then raise exception 'Chọn quầy cần chốt ca'; end if;
  if d > today then raise exception 'Không chốt ca của ngày chưa tới'; end if;
  if p_counted_cash is null or p_counted_cash < 0 or p_counted_transfer is null or p_counted_transfer < 0 then
    raise exception 'Nhập số tiền đã đếm (không âm)';
  end if;
  perform pg_advisory_xact_lock(hashtext('shift:' || d::text || ':' || p_counter));
  if exists (select 1 from public.shift_closings where shift_date = d and counter = p_counter and reopened_at is null) then
    raise exception 'Ca ngày % tại % đã chốt rồi', to_char(d, 'DD/MM'), p_counter;
  end if;
  select count(*) into wp from public.orders where ot_waive_status = 'cho_duyet' and (ended_at at time zone 'Asia/Ho_Chi_Minh')::date <= d;
  if wp > 0 then raise exception 'Còn % chuyến chờ duyệt miễn bù giờ — duyệt xong mới chốt ca', wp; end if;
  select count(*) into rc from public.orders where payment_method = 'Tiền mặt (lái xe thu)' and not paid and status <> 'Hủy'
     and created_at >= d0 and created_at < d0 + interval '1 day';
  if rc > 0 then raise exception 'Còn % khách dọc đường lái xe chưa nộp tiền', rc; end if;

  e := private.shift_expected(d, p_counter);
  exp_cash := (e ->> 'cash')::bigint;  exp_tr := (e ->> 'transfer')::bigint;  n := (e ->> 'orders')::int;
  diff_c := p_counted_cash - exp_cash;  diff_t := p_counted_transfer - exp_tr;
  if (diff_c <> 0 or diff_t <> 0) and length(btrim(coalesce(p_note, ''))) < 3 then
    raise exception 'Chênh lệch tiền mặt % đ, chuyển khoản % đ — ghi lý do vào ô ghi chú', diff_c, diff_t;
  end if;
  insert into public.shift_closings (shift_date, counter, closed_by, expected_cash, counted_cash, expected_transfer, counted_transfer, order_count, note)
  values (d, p_counter, public.my_staff_id(), exp_cash, p_counted_cash, exp_tr, p_counted_transfer, n, nullif(btrim(p_note), ''))
  returning id into v_id;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'shift_closings', v_id::text, 'SHIFT_CLOSE',
          jsonb_build_object('day', d, 'counter', p_counter, 'diff_cash', diff_c, 'diff_transfer', diff_t));
  return jsonb_build_object('id', v_id, 'expected_cash', exp_cash, 'counted_cash', p_counted_cash, 'diff_cash', diff_c,
                            'expected_transfer', exp_tr, 'counted_transfer', p_counted_transfer, 'diff_transfer', diff_t, 'orders', n);
end $$;
