-- 0054: sửa theo báo cáo kiểm thử tổng hợp (11/12/2026)
-- 1) Chấm công & khách hàng: chỉ ghi qua RPC (đóng lối ghi thẳng, giả toạ độ điểm danh).
-- 2) Chốt ca: tiền hoàn chia đúng kênh khách đã trả, trừ đúng kênh đã chi ra.
-- 3) Chốt ca: chưa nhận tiền bù giờ từ lái xe thì chưa chốt được.
drop policy if exists att_insert on public.attendance;
revoke insert, update, delete on public.attendance from authenticated, anon;
drop policy if exists ins_customers on public.customers;
drop policy if exists upd_customers on public.customers;
revoke insert, update, delete on public.customers from authenticated, anon;

CREATE OR REPLACE FUNCTION private.shift_expected(p_day date, p_counter text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  with o as (
    select * from public.orders
     where counter = p_counter
       and created_at >= p_day::timestamp at time zone 'Asia/Ho_Chi_Minh'
       and created_at < (p_day + 1)::timestamp at time zone 'Asia/Ho_Chi_Minh'
  ), t as (                                   -- tiền thu thêm khi đổi gói, theo cách khách trả thêm
    select a.order_code, a.method, sum(a.amount) as amt
      from public.order_adjustments a join o on o.code = a.order_code
     where a.kind = 'thu_them'
     group by a.order_code, a.method
  ), tt as (
    select order_code, sum(amt) as amt from t group by order_code
  ), b as (                                   -- phần còn lại của đơn tính theo cách trả lúc bán
    select o.*, o.amount - o.overtime_amount - coalesce(tt.amt, 0) as base_amt,
           exists (select 1 from t where t.order_code = o.code and t.method like 'Tiền mặt%') as cash_extra,
           exists (select 1 from t where t.order_code = o.code and t.method = 'Chuyển khoản QR') as transfer_extra
      from o left join tt on tt.order_code = o.code
  ), s as (
    select coalesce(sum(base_amt) filter (where status <> 'Hủy' and paid and payment_method like 'Tiền mặt%'), 0) as cash_base,
           count(*) filter (where status <> 'Hủy' and paid and (payment_method like 'Tiền mặt%' or cash_extra)) as cash_orders,
           coalesce(sum(base_amt) filter (where status <> 'Hủy' and paid and payment_method = 'Chuyển khoản QR'), 0) as transfer_base,
           count(*) filter (where status <> 'Hủy' and paid and (payment_method = 'Chuyển khoản QR' or transfer_extra)) as transfer_orders,
           count(*) filter (where status <> 'Hủy') as orders
      from b
  ), x as (
    select coalesce(sum(t.amt) filter (where t.method like 'Tiền mặt%'), 0) as cash_extra,
           coalesce(sum(t.amt) filter (where t.method = 'Chuyển khoản QR'), 0) as transfer_extra
      from t join o on o.code = t.order_code
     where o.status <> 'Hủy' and o.paid
  ), tc as (                                  -- tiền thu thêm của từng đơn, tách theo kênh
    select order_code,
           coalesce(sum(amt) filter (where method like 'Tiền mặt%'), 0) as c,
           coalesce(sum(amt) filter (where method = 'Chuyển khoản QR'), 0) as tr
      from t group by order_code
  ), h as (                                   -- mỗi khoản hoàn chia về kênh khách đã trả (gốc + thu thêm)
    select a.amount, a.settled, a.settled_method,
           case when (case when b.payment_method like 'Tiền mặt%' then greatest(b.base_amt, 0) else 0 end) + coalesce(tc.c, 0)
                     + (case when b.payment_method = 'Chuyển khoản QR' then greatest(b.base_amt, 0) else 0 end) + coalesce(tc.tr, 0) <= 0
                then case when b.payment_method like 'Tiền mặt%' then a.amount else 0 end
                else round(a.amount::numeric
                     * ((case when b.payment_method like 'Tiền mặt%' then greatest(b.base_amt, 0) else 0 end) + coalesce(tc.c, 0))
                     / ((case when b.payment_method like 'Tiền mặt%' then greatest(b.base_amt, 0) else 0 end) + coalesce(tc.c, 0)
                        + (case when b.payment_method = 'Chuyển khoản QR' then greatest(b.base_amt, 0) else 0 end) + coalesce(tc.tr, 0)))::int
           end as cash_part
      from public.order_adjustments a
      join b on b.code = a.order_code
      left join tc on tc.order_code = a.order_code
     where a.kind = 'hoan'
  ), r as (                                   -- tiền còn nằm trong két = đã nhận − đã chi ra đúng kênh
    select coalesce(sum(cash_part), 0) - coalesce(sum(amount) filter (where settled and settled_method like 'Tiền mặt%'), 0) as cash_refund,
           coalesce(sum(amount - cash_part), 0) - coalesce(sum(amount) filter (where settled and settled_method = 'Chuyển khoản QR'), 0) as transfer_refund
      from h
  )
  select jsonb_build_object(
    'counter', p_counter, 'orders', s.orders,
    'cash_sales', s.cash_base + x.cash_extra, 'cash_orders', s.cash_orders, 'cash_refund', r.cash_refund,
    'cash', s.cash_base + x.cash_extra + r.cash_refund,
    'transfer_sales', s.transfer_base + x.transfer_extra, 'transfer_orders', s.transfer_orders, 'transfer_refund', r.transfer_refund,
    'transfer', s.transfer_base + x.transfer_extra + r.transfer_refund)
    from s, x, r
$function$;


create or replace function public.shift_close(
  p_counter text, p_day date, p_counted_cash int, p_counted_transfer int, p_note text
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  d date := coalesce(p_day, today);
  d0 timestamptz := (coalesce(p_day, today))::timestamp at time zone 'Asia/Ho_Chi_Minh';
  ot int; e jsonb; exp_cash bigint; exp_tr bigint; n int; wp int; rc int; diff_c bigint; diff_t bigint; v_id bigint;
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
  select count(*) into ot from public.orders
   where status = 'Hoàn tất' and overtime_amount > 0 and ot_received_at is null
     and (ended_at at time zone 'Asia/Ho_Chi_Minh')::date <= d;
  if ot > 0 then raise exception 'Còn % chuyến lái xe chưa nộp tiền bù giờ — quầy nhận xong mới chốt ca', ot; end if;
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

