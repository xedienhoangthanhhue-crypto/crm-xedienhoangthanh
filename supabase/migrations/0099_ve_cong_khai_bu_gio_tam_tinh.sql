-- 0099: quét QR trên vé khi chuyến ĐANG CHẠY cũng thấy số phút quá giờ và tiền bù giờ TẠM TÍNH (chủ chốt 16/12/2026).
-- Số do máy chủ tính theo giờ máy chủ, cùng công thức với complete_trip (phút quá = ceil(now - started_at) - duration_min; tiền = private.ot_max).
-- Số cuối cùng vẫn chốt khi lái xe báo trả khách. Chỉ THÊM 2 khóa vào kết quả; bản app cũ bỏ qua khóa lạ.
create or replace function public.public_trip_status(p_token uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  o public.orders%rowtype; r public.routes%rowtype;
  v_live_min int := 0; v_live_est int := 0;
begin
  select * into o from public.orders where public_token = p_token;
  if not found then return null; end if;
  select * into r from public.routes where code = o.route_code;
  if o.status = 'Đang chạy' and o.started_at is not null and r.duration_min is not null and r.duration_min > 0 then
    v_live_min := greatest(0, ceil(extract(epoch from now() - o.started_at) / 60)::int - r.duration_min);
    v_live_est := private.ot_max(r.price, r.duration_min, v_live_min, o.vehicles_needed);
  end if;
  return jsonb_build_object(
    'code', o.code, 'route_name', r.name, 'planned', r.duration_min, 'guests', o.guests, 'vehicles', o.vehicles_needed,
    'status', o.status, 'started_at', o.started_at, 'dropoff_at', o.dropoff_at, 'ended_at', o.ended_at,
    'overtime_min', o.overtime_min, 'overtime_charged', o.overtime_amount,
    'overtime_max', private.ot_max(r.price, r.duration_min, o.overtime_min, o.vehicles_needed),
    'live_overtime_min', v_live_min, 'live_overtime_est', v_live_est,
    'waive_status', o.ot_waive_status, 'ticket_amount', o.amount - o.overtime_amount,
    'complaint_phone', coalesce((select value from public.app_settings where key = 'complaint_phone'), ''));
end $$;
