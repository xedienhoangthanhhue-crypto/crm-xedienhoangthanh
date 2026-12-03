-- Công tắc kiểm tra vị trí điểm danh (app_settings.depot_check = 'on' | 'off').
-- Quyết định của chủ doanh nghiệp (03/12/2026): tạm TẮT để điểm danh không cần tới bãi. Bật lại: đổi giá trị thành 'on'.
insert into public.app_settings (key, value) values ('depot_check', 'off') on conflict (key) do update set value = 'off', updated_at = now();

-- ---------- driver_checkin: điểm danh lượt. MÁY CHỦ kiểm khoảng cách tới bãi ----------
create or replace function public.driver_checkin(
  p_lat double precision, p_lng double precision, p_accuracy double precision default null
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me   text := public.my_code();
  d    date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  ds   public.driver_status%rowtype;
  lat0 double precision; lng0 double precision; rad double precision;
  dist double precision; acc double precision := coalesce(p_accuracy, 0);
  v_check text;
begin
  perform private.assert_perm('queue.self');
  select value into v_check from public.app_settings where key = 'depot_check';
  if coalesce(v_check, 'on') = 'off' then
    null;                                   -- Giám đốc tắt kiểm tra vị trí: điểm danh ở đâu cũng được
  else
  if p_lat is null or p_lng is null or p_lat not between -90 and 90 or p_lng not between -180 and 180 then
    raise exception 'Không lấy được vị trí — bật GPS và cho phép dùng vị trí';
  end if;
  select value::double precision into lat0 from public.app_settings where key = 'depot_lat';
  select value::double precision into lng0 from public.app_settings where key = 'depot_lng';
  select coalesce(value::double precision, 250) into rad from public.app_settings where key = 'depot_radius_m';
  dist := private.distance_m(p_lat, p_lng, lat0, lng0);
  -- đủ gần, hoặc GPS kém nhưng vẫn có thể ở trong bán kính (sai số ≤ 100 m)
  if not (dist <= rad or (acc <= 100 and dist - acc <= rad)) then
    raise exception 'Bạn đang cách bãi Thái Hòa % m — về tới bãi rồi điểm danh lượt', round(dist);
  end if;
  end if;

  select * into ds from public.driver_status where day = d and staff_code = me for update;
  if not found or ds.car_code is null then raise exception 'Bạn chưa nhận xe hôm nay'; end if;
  if ds.state in ('toi_luot', 'dang_chay') then raise exception 'Bạn đang có khách, xong chuyến mới vào hàng'; end if;
  if ds.state = 'tan_ca' then raise exception 'Bạn đã tan ca, bấm Quay lại ca trước'; end if;
  if ds.state = 'cho' then return jsonb_build_object('already', true); end if;
  if exists (select 1 from public.vehicles where code = ds.car_code and status in ('Bảo trì', 'Ngừng')) then
    raise exception 'Xe % đang bảo trì / ngừng chạy', ds.car_code;
  end if;

  perform pg_advisory_xact_lock(hashtext('queue_dispatch'));
  perform set_config('app.queue_sys', '1', true);
  update public.driver_status set state = 'cho', order_code = null, assigned_at = null, queued_at = clock_timestamp()
   where day = d and staff_code = me;
  update public.vehicles set status = 'Sẵn sàng', location = 'Sau Điện Thái Hòa', updated_at = now()
   where code = ds.car_code and status <> 'Đang chạy';
  perform set_config('app.queue_sys', '0', true);
  perform public.queue_dispatch();
  return jsonb_build_object('already', false);
end $$;
