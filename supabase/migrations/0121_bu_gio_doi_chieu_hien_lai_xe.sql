-- 0121: bảng "Bù giờ — đối chiếu 2 quầy" hiện thêm tên lái xe chạy chuyến (trước đây chỉ có số xe).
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
        'max', private.ot_max(r.price, r.duration_min, o.overtime_min, o.vehicles_needed),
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
end $function$
;
