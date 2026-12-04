-- M07: đối chiếu bù giờ giữa 2 quầy. Tiền bù giờ thu ở một quầy (Hiển Nhơn) nhưng quầy kia (Thái Hòa)
-- cũng xem được: ai bấm XE VỀ, thu bao nhiêu, trần máy chủ là bao nhiêu, có miễn không và vì sao.
-- complete_trip ghi thêm change_log op 'TRIP_DONE' (người bấm XE VỀ) cho MỌI chuyến.

create or replace function public.complete_trip(p_code text, p_overtime int default null, p_reason text default null)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  hhmm  text := to_char(now() at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI');
  o     public.orders%rowtype;
  r     public.routes%rowtype;
  used  int := 0; otmin int := 0; maxot int := 0; chosen int; odd boolean := false;
  car   text;
  commission int := 0;
  res   public.orders%rowtype;
begin
  perform private.assert_perm('dispatch.complete');
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));
  select * into o from public.orders where code = p_code for update;
  if not found then raise exception 'Không tìm thấy đơn %', p_code; end if;
  if o.status <> 'Đang chạy' then raise exception 'Đơn % không còn ở trạng thái Đang chạy', p_code; end if;

  select * into r from public.routes where code = o.route_code;
  if r.duration_min is not null and r.duration_min > 0 and o.started_at is not null then
    used  := ceil(extract(epoch from now() - o.started_at) / 60)::int;
    otmin := greatest(0, used - r.duration_min);
    maxot := (ceil(r.price::numeric / r.duration_min * otmin * o.vehicles_needed / 1000) * 1000)::int;
    odd := otmin > 0 and ((o.started_at at time zone 'Asia/Ho_Chi_Minh')::date < today or otmin > 180);
  end if;

  chosen := least(greatest(coalesce(p_overtime, maxot), 0), maxot);   -- quầy nhập quá trần → máy chủ kẹp
  if chosen < maxot then
    if length(trim(coalesce(p_reason, ''))) < 3 then raise exception 'Giảm hoặc miễn bù giờ phải ghi lý do'; end if;
    if not (odd and chosen = 0) then perform private.assert_perm('dispatch.overtime_waive'); end if;
  end if;

  if coalesce(o.ctv_code, '') <> '' then
    select o.vehicles_needed * coalesce(commission_per_car, 0) into commission from public.staff where code = o.ctv_code;
  end if;

  perform set_config('app.queue_sys', '1', true);
  -- nhả xe của đơn này, trừ xe đang chạy đơn khác / đang được lái xe giữ cho chuyến khác
  foreach car in array coalesce(string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ','), '{}') loop
    continue when car = '';
    if not exists (select 1 from public.orders x
                    where x.code <> p_code and x.status = 'Đang chạy'
                      and car = any (string_to_array(replace(coalesce(x.vehicle_codes, ''), ' ', ''), ',')))
       and not exists (select 1 from public.driver_status q
                        where q.car_code = car and q.state in ('toi_luot', 'dang_chay') and q.order_code <> p_code) then
      update public.vehicles set status = 'Sẵn sàng', location = 'Đang về bãi · xe về ' || hhmm, updated_at = now()
       where code = car and status = 'Đang chạy';
    end if;
  end loop;
  -- lái xe vẫn đang ở đúng đơn này → về nghỉ (không đá mất lượt mới đã nhận)
  update public.driver_status
     set state = 'nghi', order_code = null, assigned_at = null,
         trips = trips + case when state = 'dang_chay' then 1 else 0 end
   where order_code = p_code and state in ('toi_luot', 'dang_chay');
  perform set_config('app.queue_sys', '0', true);

  update public.orders
     set status = 'Hoàn tất', ended_at = now(), overtime_min = otmin, overtime_amount = chosen,
         amount = (amount - overtime_amount) + chosen,
         reconciled = case when chosen > 0 then false else reconciled end,
         ctv_commission = commission
   where code = p_code;

  if chosen < maxot then
    insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
    values (public.my_code(), public.my_role()::text, 'orders', p_code, 'WAIVE_OT',
            jsonb_build_object('max', maxot, 'charged', chosen, 'reason', trim(p_reason)));
  end if;

  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'orders', p_code, 'TRIP_DONE',
          jsonb_build_object('overtime_min', otmin, 'max', maxot, 'charged', chosen));

  select * into res from public.orders where code = p_code;
  return jsonb_build_object('code', p_code, 'overtime_min', res.overtime_min, 'overtime_amount', res.overtime_amount,
                            'amount', res.amount, 'max_amount', maxot);
end $$;

create or replace function public.overtime_report(p_day date default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare d date := coalesce(p_day, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
begin
  if not (private.has_perm('dispatch.assign') or private.has_perm('dispatch.complete')
          or private.has_perm('ticket.view') or private.has_perm('finance.reconcile')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  return jsonb_build_object('day', d, 'rows', coalesce((
    select jsonb_agg(jsonb_build_object(
        'code', o.code, 'route_name', r.name, 'cars', o.vehicle_codes, 'guests', o.guests, 'vehicles', o.vehicles_needed,
        'counter', o.counter, 'ended_at', o.ended_at, 'overtime_min', o.overtime_min, 'charged', o.overtime_amount,
        'max', case when r.duration_min > 0
                    then (ceil(r.price::numeric / r.duration_min * o.overtime_min * o.vehicles_needed / 1000) * 1000)::int
                    else 0 end,
        'by', (select s.full_name from public.change_log l join public.staff s on s.code = l.actor
                where l.tbl = 'orders' and l.row_key = o.code and l.op = 'TRIP_DONE' order by l.id desc limit 1),
        'reason', (select l.new_data ->> 'reason' from public.change_log l
                    where l.tbl = 'orders' and l.row_key = o.code and l.op = 'WAIVE_OT' order by l.id desc limit 1),
        'reconciled', o.reconciled
      ) order by o.ended_at)
      from public.orders o join public.routes r on r.code = o.route_code
     where o.status = 'Hoàn tất' and o.overtime_min > 0
       and (o.ended_at at time zone 'Asia/Ho_Chi_Minh')::date = d), '[]'::jsonb));
end $$;

revoke execute on function public.overtime_report(date) from public, anon;
grant execute on function public.overtime_report(date) to authenticated;
