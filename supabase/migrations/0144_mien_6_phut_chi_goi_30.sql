-- 0144: miễn bù giờ tới 6 phút CHỈ cho gói 30 phút (chủ chốt lại 02/01/2027). Gói 60, 90 phút trở lại như cũ: tới 5 phút.
-- Bảng mức trả về 6–9 phút: 30.000đ; gói 30 phút trễ đúng 6 phút thì không thu. Đơn đã hoàn tất giữ nguyên số tiền.
update public.overtime_rates set from_min = 6 where from_min = 7;

-- Số phút trễ không thu của từng gói (màn lái xe tính giống ở src/shared/lib/overtime-rate.ts)
create or replace function private.ot_free(p_dur int) returns int
language sql stable security definer set search_path = '' as $$
  select case when p_dur = 30 then greatest(6, private.ot_grace()) else private.ot_grace() end
$$;
create or replace function private.ot_max(p_price int, p_dur int, p_otmin int, p_veh int) returns int
language sql stable security definer set search_path = '' as $$
  select case when p_dur is null or p_dur <= 0 or p_otmin <= private.ot_free(p_dur) then 0
              else coalesce((select t.amount from public.overtime_rates t where t.from_min <= p_otmin order by t.from_min desc limit 1), 0)
                   * greatest(1, coalesce(p_veh, 1)) end
$$;
revoke execute on function private.ot_free(int), private.ot_max(int, int, int, int) from public, anon, authenticated;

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
                            'grace_min', private.ot_free(r.duration_min), 'waive_limit', 0, 'allowance_min', least(private.ot_allowance(), otmin),
                            'counted_min', case when maxot > 0 then private.ot_billed(otmin) else 0 end, 'dropoff_at', o.dropoff_at,
                            'per_min', null,
                            'can_waive', private.has_perm('dispatch.overtime_waive'));
end $function$;
revoke execute on function public.trip_preview(text) from public, anon;
grant execute on function public.trip_preview(text) to authenticated;
