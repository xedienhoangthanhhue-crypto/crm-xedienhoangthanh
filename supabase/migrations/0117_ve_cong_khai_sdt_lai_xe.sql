-- 0117: trang vé công khai hiện thêm SĐT LÁI XE đang chạy vé (chủ chốt 21/12/2026) để khách gọi lái xe khi cần.
-- Đây là SĐT nhân viên (không phải SĐT khách). Chỉ hiện khi xe đã nhận chuyến; chỉ THÊM khóa 'driver_phones'.
create or replace function public.public_trip_status(p_token uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  o public.orders%rowtype; r public.routes%rowtype;
  v_live_min int := 0; v_live_est int := 0;
  v_pay int := 0; v_bank jsonb := null; v_drivers text := ''; v_phones text := ''; v_elapsed int := 0;
begin
  select * into o from public.orders where public_token = p_token;
  if not found then return null; end if;
  select * into r from public.routes where code = o.route_code;
  if o.status = 'Đang chạy' and o.started_at is not null and r.duration_min is not null and r.duration_min > 0 then
    v_live_min := greatest(0, ceil(extract(epoch from now() - o.started_at) / 60)::int - r.duration_min);
    v_live_est := private.ot_max(r.price, r.duration_min, v_live_min, o.vehicles_needed);
  end if;
  if o.status = 'Đang chạy' and o.started_at is not null then
    v_elapsed := greatest(0, floor(extract(epoch from now() - o.started_at) / 60)::int);
  end if;
  if o.status = 'Hoàn tất' and o.overtime_amount > 0 and o.ot_collected_at is null and o.ot_received_at is null
     and coalesce(o.ot_waive_status, '') <> 'cho_duyet' then
    v_pay := o.overtime_amount;
    select jsonb_build_object('code', c.value, 'acc', a.value, 'name', n.value) into v_bank
      from public.app_settings c, public.app_settings a, public.app_settings n
     where c.key = 'bank_code' and a.key = 'bank_acc' and n.key = 'bank_name' and c.value <> '' and a.value <> '';
  end if;
  if o.status in ('Đang chạy', 'Hoàn tất') and coalesce(o.driver_codes, '') <> '' then
    select coalesce(string_agg(s.full_name, ', ' order by s.full_name), '') into v_drivers
      from public.staff s
     where s.code in (select btrim(x) from regexp_split_to_table(o.driver_codes, ',') x);

    select coalesce(string_agg(s.phone, ', ' order by s.full_name), '') into v_phones
      from public.staff s
     where s.code in (select btrim(x) from regexp_split_to_table(o.driver_codes, ',') x);
  end if;
  return jsonb_build_object(
    'code', o.code, 'route_name', r.name, 'planned', r.duration_min, 'guests', o.guests, 'vehicles', o.vehicles_needed,
    'status', o.status, 'started_at', o.started_at, 'dropoff_at', o.dropoff_at, 'ended_at', o.ended_at,
    'overtime_min', o.overtime_min, 'overtime_charged', o.overtime_amount,
    'overtime_max', private.ot_max(r.price, r.duration_min, o.overtime_min, o.vehicles_needed),
    'live_overtime_min', v_live_min, 'live_overtime_est', v_live_est,
    'waive_status', o.ot_waive_status, 'ticket_amount', o.amount - o.overtime_amount,
    'pay_amount', v_pay, 'pay_bank', v_bank, 'allowance_min', private.ot_allowance(),
    'vehicle_codes', case when o.status in ('Đang chạy', 'Hoàn tất') then coalesce(o.vehicle_codes, '') else '' end,
    'driver_names', v_drivers, 'driver_phones', v_phones, 'elapsed_min', v_elapsed,
    'complaint_phone', coalesce((select value from public.app_settings where key = 'complaint_phone'), ''));
end $$;
