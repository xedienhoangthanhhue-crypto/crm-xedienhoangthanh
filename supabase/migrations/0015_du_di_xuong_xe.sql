-- M07: "du di xuống xe". Khách xuống xe thường còn chào hỏi, trò chuyện vài phút nên lái xe chụp ảnh trễ.
-- app_settings.overtime_allowance_min (mặc định 5, kẹp 0–5) được TRỪ vào số phút quá trước khi tính tiền.
-- Thứ tự: phút tính = quá − du di; nếu phút tính ≤ ngưỡng miễn (overtime_grace_min, 10) thì không thu; còn lại
-- thu theo ĐÚNG số phút tính. `orders.overtime_min` vẫn lưu số phút quá THẬT để minh bạch.

insert into public.app_settings (key, value) values ('overtime_allowance_min', '5') on conflict (key) do nothing;

create or replace function private.ot_allowance() returns int
language sql stable security definer set search_path = '' as $$
  select least(5, greatest(0, coalesce(nullif((select value from public.app_settings where key = 'overtime_allowance_min'), '')::int, 5)))
$$;
revoke execute on function private.ot_allowance() from public, anon, authenticated;

create or replace function private.ot_max(p_price int, p_dur int, p_otmin int, p_veh int) returns int
language sql stable security definer set search_path = '' as $$
  select case when p_dur is null or p_dur <= 0 or greatest(0, p_otmin - private.ot_allowance()) <= private.ot_grace() then 0
              else (ceil(p_price::numeric / p_dur * greatest(0, p_otmin - private.ot_allowance()) * p_veh / 1000) * 1000)::int end
$$;

create or replace function public.trip_preview(p_code text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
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
  if r.duration_min is not null and r.duration_min > 0 and o.started_at is not null then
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
                            'grace_min', private.ot_grace(), 'allowance_min', least(private.ot_allowance(), otmin),
                            'counted_min', greatest(0, otmin - private.ot_allowance()), 'dropoff_at', o.dropoff_at,
                            'per_min', case when r.duration_min > 0 then round(r.price::numeric / r.duration_min) else null end,
                            'can_waive', private.has_perm('dispatch.overtime_waive'));
end $$;

revoke execute on function public.trip_preview(text) from public, anon;
grant execute on function public.trip_preview(text) to authenticated;
