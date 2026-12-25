-- 0124: GIÁ BÙ GIỜ theo BẢNG MỨC (chủ chốt 25/12/2026), thay cho công thức giá gói ÷ phút gói × phút quá.
-- Trễ tới 5 phút không thu; 6–9: 30k; 10–14: 60k; 15–19: 90k; 20–24: 120k; 25–29: 150k; từ 30: 250k. Nhân số xe.
-- Chỉ đổi GIÁ. Quyền miễn, cách thu tiền, chốt ca, hóa đơn giữ nguyên.
-- Chỉ áp cho chuyến kết thúc từ nay; đơn đã hoàn tất giữ nguyên số tiền cũ.

-- ===== 1. Bảng mức =====
create table if not exists public.overtime_rates (
  from_min   int primary key check (from_min > 0),
  billed_min int not null check (billed_min > 0),
  amount     int not null check (amount > 0 and amount % 1000 = 0),
  label      text not null
);
comment on table public.overtime_rates is 'Bảng giá bù giờ: trễ từ from_min phút thì thu amount cho mỗi xe. Trễ ít hơn mức nhỏ nhất: không thu.';
alter table public.overtime_rates enable row level security;
drop policy if exists overtime_rates_read on public.overtime_rates;
create policy overtime_rates_read on public.overtime_rates for select to authenticated using (true);
revoke all on public.overtime_rates from anon, authenticated;
grant select on public.overtime_rates to authenticated;

insert into public.overtime_rates (from_min, billed_min, amount, label) values
  (6,   5,  30000, 'Phí phụ trội thời gian sử dụng xe điện (5 phút)'),
  (10, 10,  60000, 'Phí phụ trội thời gian sử dụng xe điện (10 phút)'),
  (15, 15,  90000, 'Phí phụ trội thời gian sử dụng xe điện (15 phút)'),
  (20, 20, 120000, 'Phí phụ trội thời gian sử dụng xe điện (20 phút)'),
  (25, 25, 150000, 'Phí phụ trội thời gian sử dụng xe điện (25 phút)'),
  -- từ 30 phút trở lên: thu bằng giá một vé 30 phút (đúng bảng chủ gửi, không có mức cao hơn)
  (30, 30, 250000, 'Tham quan Đại Nội 30 phút')
on conflict (from_min) do update set billed_min = excluded.billed_min, amount = excluded.amount, label = excluded.label;

create or replace function private.ot_billed(p_otmin int) returns int
language sql stable security definer set search_path = '' as $$
  select coalesce((select t.billed_min from public.overtime_rates t where t.from_min <= p_otmin order by t.from_min desc limit 1), 0)
$$;
-- p_price giữ lại cho khớp chữ ký cũ; tiền không còn phụ thuộc giá gói
create or replace function private.ot_max(p_price int, p_dur int, p_otmin int, p_veh int) returns int
language sql stable security definer set search_path = '' as $$
  select case when p_dur is null or p_dur <= 0 then 0
              else coalesce((select t.amount from public.overtime_rates t where t.from_min <= p_otmin order by t.from_min desc limit 1), 0)
                   * greatest(1, coalesce(p_veh, 1)) end
$$;
create or replace function private.ot_grace() returns int
language sql stable security definer set search_path = '' as $$
  select coalesce(min(from_min) - 1, 0) from public.overtime_rates
$$;
create or replace function private.ot_allowance() returns int
language sql stable security definer set search_path = '' as $$ select 0 $$;

-- Số bù giờ máy chủ đã tính LÚC HOÀN TẤT (trước khi miễn). Báo cáo ngày cũ phải theo giá cũ, không tính lại theo bảng mới.
create or replace function private.ot_full(o public.orders) returns int
language sql stable security definer set search_path = '' as $$
  select greatest(
    o.overtime_amount + case when o.ot_waive_status = 'da_duyet' then coalesce(o.ot_waive_amount, 0) else 0 end,
    coalesce((select max((l.new_data ->> 'max')::int) from public.change_log l
               where l.tbl = 'orders' and l.row_key = o.code and l.op = 'WAIVE_OT'), 0))
$$;
revoke execute on function private.ot_billed(int), private.ot_max(int, int, int, int), private.ot_grace(),
  private.ot_allowance(), private.ot_full(public.orders) from public, anon, authenticated;

-- ===== 2. Hàm hiển thị theo bảng mức (nội dung khác giữ nguyên) =====
CREATE OR REPLACE FUNCTION public.trip_preview(p_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  o public.orders%rowtype; r public.routes%rowtype; endt timestamptz;
  used int := 0; otmin int := 0; maxot int := 0; odd boolean := false; why text := '';
  today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  if not (private.has_perm('dispatch.complete') or private.has_perm('ticket.view')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  select * into o from public.orders where code = p_code;
  if not found then raise exception 'Không tìm thấy đơn %', p_code; end if;
  select * into r from public.routes where code = o.route_code;
  endt := least(now(), greatest(coalesce(o.dropoff_at, now()), coalesce(o.started_at, now())));
  if r.duration_min is not null and r.duration_min > 0 and not r.no_overtime and o.started_at is not null then
    used  := ceil(extract(epoch from endt - o.started_at) / 60)::int;
    otmin := greatest(0, used - r.duration_min);
    maxot := private.ot_max(r.price, r.duration_min, otmin, o.vehicles_needed);
  end if;
  if maxot > 0 and o.dropoff_at is null then
    if (o.started_at at time zone 'Asia/Ho_Chi_Minh')::date < today then
      odd := true; why := 'Đơn từ ngày ' || to_char(o.started_at at time zone 'Asia/Ho_Chi_Minh', 'DD/MM/YYYY');
    elsif otmin > 180 then
      odd := true; why := 'Quá giờ bất thường (hơn 3 tiếng)';
    end if;
  end if;
  return jsonb_build_object('status', o.status, 'planned', r.duration_min, 'used', used, 'overtime_min', otmin,
                            'max_amount', maxot, 'suggest', case when odd then 0 else maxot end,
                            'odd', odd, 'warn', why, 'vehicles', o.vehicles_needed,
                            'grace_min', private.ot_grace(), 'waive_limit', coalesce(nullif((select value from public.app_settings where key = 'waive_limit_counter'), '')::int, 50000), 'allowance_min', least(private.ot_allowance(), otmin),
                            'counted_min', case when maxot > 0 then private.ot_billed(otmin) else 0 end, 'dropoff_at', o.dropoff_at,
                            'per_min', null,
                            'can_waive', private.has_perm('dispatch.overtime_waive'));
end $function$;

CREATE OR REPLACE FUNCTION public.overtime_report(p_day date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare d date := coalesce(p_day, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
begin
  if not (private.has_perm('dispatch.assign') or private.has_perm('dispatch.view') or private.has_perm('dispatch.complete')
          or private.has_perm('ticket.view') or private.has_perm('finance.reconcile')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  return jsonb_build_object('day', d, 'rows', coalesce((
    select jsonb_agg(jsonb_build_object(
        'code', o.code, 'route_name', r.name, 'cars', o.vehicle_codes, 'guests', o.guests, 'vehicles', o.vehicles_needed,
        'counter', o.counter, 'ended_at', o.ended_at, 'overtime_min', o.overtime_min, 'charged', o.overtime_amount,
        'max', private.ot_full(o),
        'by', (select s.full_name from public.change_log l join public.staff s on s.code = l.actor
                where l.tbl = 'orders' and l.row_key = o.code and l.op = 'TRIP_DONE' order by l.id desc limit 1),
        'reason', (select l.new_data ->> 'reason' from public.change_log l
                    where l.tbl = 'orders' and l.row_key = o.code and l.op = 'WAIVE_OT' order by l.id desc limit 1),
        'reconciled', o.reconciled,
        'drivers', (select string_agg(s.full_name, ', ' order by s.code) from public.staff s
                     where s.code = any (string_to_array(replace(coalesce(o.driver_codes, ''), ' ', ''), ',')))
      ) order by o.ended_at)
      from public.orders o join public.routes r on r.code = o.route_code
     where o.status = 'Hoàn tất' and o.overtime_min > 0
       and (o.ended_at at time zone 'Asia/Ho_Chi_Minh')::date = d), '[]'::jsonb));
end $function$;

CREATE OR REPLACE FUNCTION public.trip_feed(p_day date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare d date := coalesce(p_day, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
begin
  if not (private.has_perm('dispatch.assign') or private.has_perm('dispatch.view') or private.has_perm('dispatch.complete')
          or private.has_perm('ticket.view') or private.has_perm('finance.reconcile')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  return jsonb_build_object('day', d, 'now', now(), 'rows', coalesce((
    select jsonb_agg(row_to_json(t)::jsonb order by t.started_at desc, t.code) from (
      select o.code, r.name as route_name, (case when r.no_overtime then null else r.duration_min end) as planned, o.vehicle_codes as cars,
             (select string_agg(s.full_name, ', ' order by s.code) from public.staff s
               where s.code = any (string_to_array(replace(coalesce(o.driver_codes, ''), ' ', ''), ','))) as drivers,
             o.group_id, o.group_seq, o.group_size, o.guests, o.vehicles_needed as vehicles, o.status, o.started_at, o.dropoff_at, o.ended_at, o.pickup_photo_at, o.dropoff_place, o.pickup_skip_reason,
             o.pickup_scanned_at,
             o.pickup_via_gallery,
             (o.started_at >= coalesce(nullif((select value from public.app_settings where key = 'pickup_photo_since'), '')::timestamptz, 'infinity'::timestamptz)) as pickup_required,
             o.overtime_min, o.overtime_amount as charged, o.ot_waive_status as waive_status, o.ot_waive_amount as waive_amount,
             (select s.full_name from public.staff s where s.code = o.ot_waive_by) as waive_by,
             (select s.full_name from public.staff s where s.code = o.ot_waive_decided_by) as waive_decided_by,
             private.ot_full(o) as max,
             (select s.full_name from public.change_log l join public.staff s on s.code = l.actor
               where l.tbl = 'orders' and l.row_key = o.code and l.op = 'TRIP_DONE' order by l.id desc limit 1) as by,
             (select l.new_data ->> 'reason' from public.change_log l
               where l.tbl = 'orders' and l.row_key = o.code and l.op = 'WAIVE_OT' order by l.id desc limit 1) as reason
        from public.orders o join public.routes r on r.code = o.route_code
       where o.status in ('Đang chạy', 'Hoàn tất') and o.started_at is not null
         and (o.started_at at time zone 'Asia/Ho_Chi_Minh')::date = d
    ) t), '[]'::jsonb));
end $function$;

CREATE OR REPLACE FUNCTION public.waive_stats(p_from date DEFAULT NULL::date, p_to date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  e date := coalesce(p_to, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
  f date;
begin
  if not private.has_perm('report.view') then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  f := coalesce(p_from, e - 6);
  return jsonb_build_object('from', f, 'to', e,
    'counters', coalesce((
      select jsonb_agg(jsonb_build_object('code', code, 'name', name, 'trips', trips, 'over', over_n,
                                          'waived', waived_n, 'waived_amount', waived_amt, 'charged', charged_sum)
                       order by waived_amt desc, trips desc)
        from (
          select s.code, s.full_name as name, count(*)::int as trips,
                 count(*) filter (where q.mx > 0)::int as over_n,
                 count(*) filter (where q.charged < q.mx)::int as waived_n,
                 coalesce(sum(q.mx - q.charged) filter (where q.charged < q.mx), 0)::int as waived_amt,
                 coalesce(sum(q.charged), 0)::int as charged_sum
            from (select l.actor, o.overtime_amount as charged,
                         private.ot_full(o) as mx
                    from public.change_log l
                    join public.orders o on o.code = l.row_key
                    join public.routes r on r.code = o.route_code
                   where l.tbl = 'orders' and l.op = 'TRIP_DONE'
                     and (o.ended_at at time zone 'Asia/Ho_Chi_Minh')::date between f and e) q
            join public.staff s on s.code = q.actor
           group by s.code, s.full_name) c), '[]'::jsonb),
    'drivers', coalesce((
      select jsonb_agg(jsonb_build_object('code', code, 'name', name, 'trips', trips, 'over', over_n,
                                          'waived', waived_n, 'waived_amount', waived_amt, 'charged', charged_sum)
                       order by waived_amt desc, trips desc)
        from (
          select s.code, s.full_name as name, count(*)::int as trips,
                 count(*) filter (where q.mx > 0)::int as over_n,
                 count(*) filter (where q.charged < q.mx)::int as waived_n,
                 coalesce(sum(q.mx - q.charged) filter (where q.charged < q.mx), 0)::int as waived_amt,
                 coalesce(sum(q.charged), 0)::int as charged_sum
            from (select dc, o.overtime_amount as charged,
                         private.ot_full(o) as mx
                    from public.orders o
                    join public.routes r on r.code = o.route_code
                    cross join lateral unnest(string_to_array(replace(coalesce(o.driver_codes, ''), ' ', ''), ',')) dc
                   where o.status = 'Hoàn tất' and dc <> ''
                     and (o.ended_at at time zone 'Asia/Ho_Chi_Minh')::date between f and e) q
            join public.staff s on s.code = q.dc
           group by s.code, s.full_name) d), '[]'::jsonb));
end $function$;
