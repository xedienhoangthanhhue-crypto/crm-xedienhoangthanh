-- 0141: lái xe thấy đủ xe và đổi được xe (chủ chốt 02/01/2027).
-- 1) driver_cars(): mọi xe đang dùng, ai giữ, xe nào đang chở khách. driver_home giữ nguyên cho bản cũ.
-- 2) Xe người khác giữ mà đang rảnh: đổi chéo, người kia nhận xe cũ của mình (xe hỏng / hết pin thì không đưa).
-- 3) Đang chở khách vẫn đổi được: chuyến sang xe mới, giờ chạy / tiền / hóa đơn không đổi. Xe đang chở khách thì không lấy được.

create or replace function public.driver_take_car(p_car text, p_battery integer default null, p_checks jsonb default null, p_reason text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  me     text := public.my_code();
  d      date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  hhmm   text := to_char(now() at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI');
  why    text := btrim(coalesce(p_reason, ''));
  ds     public.driver_status%rowtype;
  h      public.driver_status%rowtype;      -- người đang giữ xe muốn lấy
  v      public.vehicles%rowtype;
  o      public.orders%rowtype;
  v_last text;
  my_name text; h_name text;
  changed boolean; has_row boolean; running boolean := false; swapped boolean := false;
  give   text;                              -- xe cũ đưa cho người kia; rỗng = người kia chọn xe khác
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

  -- Hai người đổi ngược nhau cùng lúc: xếp hàng. Vé khóa trước, lái xe / xe khóa sau (cùng thứ tự với start_trip)
  perform pg_advisory_xact_lock(hashtext('doi_xe'));
  select * into ds from public.driver_status where day = d and staff_code = me;
  if ds.order_code is not null then perform pg_advisory_xact_lock(hashtext('order:' || ds.order_code)); end if;
  select * into ds from public.driver_status where day = d and staff_code = me for update;
  has_row := found;
  -- đã tan ca = đã trả xe: nhận xe khác lúc quay lại không phải đổi xe
  changed := has_row and ds.state <> 'tan_ca' and ds.car_code is not null and ds.car_code <> p_car;
  if has_row and ds.state = 'toi_luot' then raise exception 'Bạn đang có khách, xong chuyến mới đổi xe'; end if;
  if has_row and ds.state = 'dang_chay' then
    if not changed then raise exception 'Bạn đang chạy xe này rồi, chọn xe khác để đổi'; end if;
    running := true;
  end if;

  select * into h from public.driver_status
   where day = d and car_code = p_car and staff_code <> me and state <> 'tan_ca' limit 1 for update;
  swapped := found;

  select * into v from public.vehicles where code = p_car for update;
  if not found then raise exception 'Không có xe %', p_car; end if;
  if v.status in ('Bảo trì', 'Ngừng', 'Đang chạy') or h.state in ('toi_luot', 'dang_chay') then
    raise exception 'Xe % %, chọn xe khác', p_car,
      case v.status when 'Bảo trì' then 'đang bảo trì' when 'Ngừng' then 'đã ngừng chạy' else 'đang chở khách' end;
  end if;
  -- chưa giữ xe nào thì không có gì để đổi: không được lấy xe của người khác
  if swapped and not changed then
    raise exception 'Xe % đang do lái xe khác giữ hôm nay, chọn xe khác', p_car;
  end if;
  if changed and why = '' then raise exception 'Chọn lý do đổi xe'; end if;

  if running then
    select * into o from public.orders where code = ds.order_code for update;
    if not found or o.status <> 'Đang chạy' then raise exception 'Chuyến này đã xong, tải lại trang rồi đổi xe'; end if;
  end if;
  select full_name into my_name from public.staff where code = me;
  if swapped then
    select full_name into h_name from public.staff where code = h.staff_code;
    if why not in ('Xe hỏng', 'Hết pin')
       and exists (select 1 from public.vehicles where code = ds.car_code and status not in ('Bảo trì', 'Ngừng')) then
      give := ds.car_code;
    end if;
  end if;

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
  if swapped then
    update public.driver_status
       set car_code = give,
           state = case when give is null and state = 'cho' then 'nghi' else state end,
           notice = coalesce(my_name, me) || ' đã lấy xe ' || p_car || ' của bạn lúc ' || hhmm || ' (' || left(why, 60) || '). '
                    || case when give is null then 'Bạn chọn xe khác trước khi nhận khách.' else 'Bạn giữ xe ' || give || '.' end,
           notice_at = now()
     where day = d and staff_code = h.staff_code;
  end if;
  -- xe đang sạc (lái xe trước tan ca) mà có người nhận = xe sẵn sàng chạy
  update public.vehicles
     set battery = coalesce(p_battery, battery), driver_id = public.my_staff_id(), updated_at = now(),
         status = case when running then 'Đang chạy' when status = 'Đang sạc' then 'Sẵn sàng' else status end,
         location = case when running then 'Đang chạy tuyến (' || o.code || ')' else location end
   where code = p_car;
  -- mỗi lái xe chỉ đứng tên một xe
  update public.vehicles set driver_id = null, updated_at = now()
   where driver_id = public.my_staff_id() and code <> p_car;
  if give is not null then
    update public.vehicles set driver_id = (select id from public.staff where code = h.staff_code), updated_at = now() where code = give;
  end if;
  if running then
    -- xe cũ rời chuyến: hỏng thì chờ kỹ thuật, hết pin thì đi sạc, còn lại đang về bãi
    update public.vehicles
       set status = case why when 'Xe hỏng' then 'Bảo trì' when 'Hết pin' then 'Đang sạc' else 'Sẵn sàng' end,
           location = case why when 'Xe hỏng' then 'Báo hỏng giữa chuyến — chờ kỹ thuật' when 'Hết pin' then 'Hết pin giữa chuyến'
                               else 'Đang về bãi · đổi xe ' || hhmm end,
           note = case when why = 'Xe hỏng' then left(hhmm || ' ' || me || ': hỏng giữa chuyến ' || o.code, 300) else note end,
           updated_at = now()
     where code = ds.car_code;
    update public.orders
       set vehicle_codes = (select string_agg(case when x.c = ds.car_code then p_car else x.c end, ', ' order by x.n)
                              from unnest(string_to_array(replace(coalesce(o.vehicle_codes, ds.car_code), ' ', ''), ',')) with ordinality x(c, n))
     where code = o.code;
  end if;
  perform set_config('app.queue_sys', '0', true);

  insert into public.driver_events (staff_code, kind, car_code, ok, data)
  values (me, 'kiem_xe', p_car, true, jsonb_build_object('battery', p_battery));
  if changed then
    insert into public.driver_events (staff_code, kind, car_code, data)
    values (me, 'doi_xe', p_car, jsonb_build_object('tu_xe', ds.car_code, 'ly_do', why)
            || case when swapped then jsonb_build_object('doi_voi', coalesce(h_name, h.staff_code)) else '{}'::jsonb end
            || case when running then jsonb_build_object('giua_chuyen', o.code) else '{}'::jsonb end);
  end if;
  if swapped or running then
    insert into public.change_log (actor, actor_role, tbl, row_key, op, old_data, new_data)
    values (me, public.my_role()::text, case when running then 'orders' else 'vehicles' end, coalesce(o.code, p_car), 'CAR_SWAP',
            jsonb_build_object('car', ds.car_code),
            jsonb_build_object('car', p_car, 'reason', why, 'with', h.staff_code, 'with_car', give, 'running', running));
  end if;
  return jsonb_build_object('car', p_car, 'battery', p_battery, 'changed', changed, 'running', running,
                            'with', case when swapped then coalesce(h_name, h.staff_code) end, 'with_car', give);
end $$;
revoke execute on function public.driver_take_car(text, integer, jsonb, text) from public, anon;
grant execute on function public.driver_take_car(text, integer, jsonb, text) to authenticated;

-- Danh sách đủ xe cho ô Đổi xe. Hàm riêng: driver_home giữ nguyên, bản web cũ không bị ảnh hưởng.
create or replace function public.driver_cars() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare me text := public.my_code(); d date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  perform private.assert_perm('queue.self');
  return coalesce((select jsonb_agg(jsonb_build_object(
      'code', v.code, 'mine', h.staff_code is not null and h.staff_code = me,
      'holder', case when h.staff_code <> me then coalesce(s.full_name, h.staff_code) end,
      'busy', v.status = 'Đang chạy' or coalesce(h.state in ('toi_luot', 'dang_chay'), false),
      'repair', v.status = 'Bảo trì') order by v.code)
    from public.vehicles v
    left join lateral (select x.staff_code, x.state from public.driver_status x
                        where x.day = d and x.car_code = v.code and x.state <> 'tan_ca' order by x.staff_code = me desc limit 1) h on true
    left join public.staff s on s.code = h.staff_code
   where v.status <> 'Ngừng'), '[]'::jsonb);
end $$;
revoke execute on function public.driver_cars() from public, anon;
grant execute on function public.driver_cars() to authenticated;
