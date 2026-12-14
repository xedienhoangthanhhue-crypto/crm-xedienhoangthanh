-- 0080: nhận xe — bỏ kiểm lốp/gương/pin; phải ĐIỂM DANH vào ca trước (chủ chốt 14/12/2026).
-- Cài đặt `driver_need_checkin` = '0' để tắt điều kiện điểm danh (mặc định bật).
-- Giữ nguyên chữ ký hàm: p_battery, p_checks nay là tuỳ chọn (app mới không gửi).
create or replace function public.driver_take_car(p_car text, p_battery integer default null, p_checks jsonb default null, p_reason text default null)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  me    text := public.my_code();
  d     date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  ds    public.driver_status%rowtype;
  v     public.vehicles%rowtype;
  v_last text;
  changed boolean; has_row boolean;
begin
  perform private.assert_perm('queue.self');
  if me is null then raise exception 'Tài khoản chưa gắn với nhân sự'; end if;
  if p_battery is not null and (p_battery < 0 or p_battery > 100) then raise exception 'Pin phải từ 0 đến 100'; end if;

  -- Phải điểm danh vào ca hôm nay (lần điểm danh gần nhất là "vào ca") mới chọn được xe
  if private.att_setting('driver_need_checkin', '1') <> '0' then
    select kind into v_last from public.attendance
     where staff_code = me and (at at time zone 'Asia/Ho_Chi_Minh')::date = d order by at desc limit 1;
    if v_last is distinct from 'vao' then
      raise exception 'Bạn cần điểm danh vào ca trước khi chọn xe. Bấm nút 📍 Điểm danh rồi chọn Vào ca';
    end if;
  end if;

  select * into v from public.vehicles where code = p_car for update;
  if not found then raise exception 'Không có xe %', p_car; end if;
  if v.status in ('Bảo trì', 'Ngừng', 'Đang chạy') then
    raise exception 'Xe % %, chọn xe khác', p_car,
      case v.status when 'Đang chạy' then 'đang chở khách' when 'Bảo trì' then 'đang bảo trì' else 'đã ngừng chạy' end;
  end if;
  if exists (select 1 from public.driver_status
              where day = d and car_code = p_car and staff_code <> me and state <> 'tan_ca') then
    raise exception 'Xe % đang do lái xe khác giữ hôm nay, chọn xe khác', p_car;
  end if;

  select * into ds from public.driver_status where day = d and staff_code = me for update;
  has_row := found;
  -- đã tan ca = đã trả xe: nhận xe khác lúc quay lại không phải đổi xe
  changed := has_row and ds.state <> 'tan_ca' and ds.car_code is not null and ds.car_code <> p_car;
  if has_row and ds.state in ('toi_luot', 'dang_chay') then
    raise exception 'Bạn đang có khách, xong chuyến mới đổi xe';
  end if;
  if changed and coalesce(btrim(p_reason), '') = '' then raise exception 'Chọn lý do đổi xe'; end if;

  perform set_config('app.queue_sys', '1', true);
  if not has_row then
    insert into public.driver_status (day, staff_code, car_code, state) values (d, me, p_car, 'nghi');
  else
    update public.driver_status
       set car_code = p_car,
           state = case when state in ('tan_ca', 'tam_nghi') then 'nghi' else state end,
           queued_at = case when state in ('tan_ca', 'tam_nghi') then null else queued_at end
     where day = d and staff_code = me;
  end if;
  -- xe đang sạc (lái xe trước tan ca) mà có người nhận = xe sẵn sàng chạy
  update public.vehicles
     set battery = coalesce(p_battery, battery), driver_id = public.my_staff_id(), updated_at = now(),
         status = case when status = 'Đang sạc' then 'Sẵn sàng' else status end
   where code = p_car;
  -- mỗi lái xe chỉ đứng tên một xe
  update public.vehicles set driver_id = null, updated_at = now()
   where driver_id = public.my_staff_id() and code <> p_car;
  perform set_config('app.queue_sys', '0', true);

  insert into public.driver_events (staff_code, kind, car_code, ok, data)
  values (me, 'kiem_xe', p_car, true, jsonb_build_object('battery', p_battery));
  if changed then
    insert into public.driver_events (staff_code, kind, car_code, data)
    values (me, 'doi_xe', p_car, jsonb_build_object('tu_xe', ds.car_code, 'ly_do', btrim(p_reason)));
  end if;
  return jsonb_build_object('car', p_car, 'battery', p_battery, 'changed', changed);
end $function$;
