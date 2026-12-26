-- 0132: Trang "Yêu cầu anh Thạnh duyệt" của quầy (chủ chốt 26/12/2026): thấy chuyến nào chưa gửi, đã gửi chờ duyệt, đã trả lời.
-- waive_history: thêm giờ gửi; quầy xem tối đa 7 ngày (trước đây chỉ hôm nay); yêu cầu còn chờ thì luôn hiện dù của ngày nào,
-- vì còn chờ là chưa chốt ca được. ot_waive_candidates: thêm số xe. Không đổi quyền, không đổi tiền; app cũ chạy bình thường.

create or replace function public.waive_history(p_days integer default 7) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  boss boolean := private.has_perm('dispatch.overtime_waive');
  since date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  if not (boss or private.has_perm('dispatch.overtime_request')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  since := since - (least(greatest(coalesce(p_days, 7), 1), case when boss then 31 else 7 end) - 1);
  return coalesce((select jsonb_agg(x.j order by x.at desc) from (
    select coalesce(o.ot_waive_decided_at, o.ended_at) as at, jsonb_build_object(
        'code', o.code, 'cars', coalesce(o.vehicle_codes, ''), 'minutes', o.overtime_min,
        'drivers', (select string_agg(s.full_name, ', ' order by s.code) from public.staff s
                     where s.code = any (string_to_array(replace(coalesce(o.driver_codes, ''), ' ', ''), ','))),
        'amount', coalesce(o.ot_waive_amount, 0), 'reason', coalesce(o.ot_waive_reason, ''), 'status', o.ot_waive_status,
        'by', (select s.full_name from public.staff s where s.code = o.ot_waive_by),
        'requested_at', (select l.at from public.change_log l
                          where l.tbl = 'orders' and l.row_key = o.code and l.op = 'WAIVE_OT' order by l.id desc limit 1),
        'decided_by', (select s.full_name from public.staff s where s.code = o.ot_waive_decided_by),
        'decided_at', o.ot_waive_decided_at,
        'note', (select l.new_data ->> 'note' from public.change_log l
                  where l.tbl = 'orders' and l.row_key = o.code and l.op = 'WAIVE_DECIDE' order by l.id desc limit 1)) as j
      from public.orders o
     where o.ot_waive_status = 'cho_duyet'
        or (o.ot_waive_status is not null and o.ended_at >= (since::timestamp at time zone 'Asia/Ho_Chi_Minh'))
     order by (o.ot_waive_status = 'cho_duyet') desc, 1 desc limit 100) x), '[]'::jsonb);
end $$;

create or replace function public.ot_waive_candidates() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not (private.has_perm('dispatch.overtime_request') or private.has_perm('dispatch.overtime_waive')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
      'code', o.code, 'ended_at', o.ended_at, 'minutes', o.overtime_min, 'amount', o.overtime_amount,
      'cars', coalesce(o.vehicle_codes, ''),
      'route_name', (select r.name from public.routes r where r.code = o.route_code),
      'drivers', (select string_agg(s.full_name, ', ' order by s.code) from public.staff s
                   where s.code = any (string_to_array(replace(coalesce(o.driver_codes, ''), ' ', ''), ',')))) order by o.ended_at)
    from public.orders o
   where o.status = 'Hoàn tất' and o.overtime_amount > 0
     and o.ot_collected_at is null and o.ot_received_at is null and o.ot_waive_status is null
     and (o.ended_at at time zone 'Asia/Ho_Chi_Minh')::date = (now() at time zone 'Asia/Ho_Chi_Minh')::date), '[]'::jsonb);
end $$;
