-- Rà soát độc lập (nhóm 1): làm tròn bù giờ, deadlock XE VỀ/ĐÃ TRẢ KHÁCH, xe không sẵn sàng, leo quyền.

create or replace function private.ot_max(p_price int, p_dur int, p_otmin int, p_veh int) returns int
language sql stable security definer set search_path = '' as $$
  select case when p_dur is null or p_dur <= 0 or greatest(0, p_otmin - private.ot_allowance()) <= private.ot_grace() then 0
              else (ceil((p_price::bigint * greatest(0, p_otmin - private.ot_allowance()) * p_veh)::numeric / (p_dur::numeric * 1000)) * 1000)::int end
$$;
revoke execute on function private.ot_max(int, int, int, int) from public, anon, authenticated;

create or replace function public.driver_dropoff(p_place text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me      text := public.my_code();
  d       date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  ds      public.driver_status%rowtype;
  o       public.orders%rowtype;
  busy    boolean;
  new_trips int;
  was     text;
  other   text;
  hhmm    text := to_char(now() at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI');
  finished boolean;
  place    text := nullif(left(trim(coalesce(p_place, '')), 60), '');
begin
  perform private.assert_perm('queue.self');
  -- cùng thứ tự khoá với complete_trip: khoá đơn trước, khoá dòng lái xe sau (tránh deadlock)
  select * into ds from public.driver_status where day = d and staff_code = me;
  if not found or ds.state <> 'dang_chay' or ds.order_code is null then
    raise exception 'Bạn chưa có chuyến đang chạy';
  end if;
  perform pg_advisory_xact_lock(hashtext('order:' || ds.order_code));
  select * into ds from public.driver_status where day = d and staff_code = me for update;
  if not found or ds.state <> 'dang_chay' or ds.order_code is null then
    raise exception 'Bạn chưa có chuyến đang chạy';
  end if;
  select * into o from public.orders where code = ds.order_code for update;
  if position('_' || me || '_' in coalesce(o.dropoff_photos, '')) = 0 then
    raise exception 'Chụp ảnh khách xuống xe trước khi báo đã trả khách';
  end if;
  -- điểm trả (khách đôi khi xin trả điểm riêng); đoàn nhiều xe: gộp các điểm khác nhau
  if place is not null then
    perform set_config('app.queue_sys', '1', true);
    update public.orders
       set dropoff_place = case when position(place in coalesce(dropoff_place, '')) > 0 then dropoff_place
                                else concat_ws(' · ', nullif(dropoff_place, ''), place) end
     where code = o.code;
    perform set_config('app.queue_sys', '0', true);
  end if;

  select exists (select 1 from public.orders
                  where status = 'Chờ điều xe' and driver_codes is null and created_at > now() - interval '1 day')
    into busy;                                              -- đông khách: về là đón, khỏi điểm danh lại
  new_trips := ds.trips + 1;
  was := o.status;

  perform set_config('app.queue_sys', '1', true);
  update public.driver_status
     set state = case when busy then 'cho' else 'nghi' end, order_code = null, assigned_at = null, trips = new_trips,
         queued_at = case when busy then clock_timestamp() else queued_at end
   where day = d and staff_code = me;
  update public.vehicles set status = 'Sẵn sàng', location = 'Đang về bãi · trả khách ' || hhmm, updated_at = now()
   where code = ds.car_code;
  -- xe ghi trên đơn mà lái xe khác không còn giữ → nhả
  foreach other in array coalesce(string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ','), '{}') loop
    continue when other = '' or other = ds.car_code;
    if not exists (select 1 from public.driver_status
                    where day = d and car_code = other and staff_code <> me and state in ('toi_luot', 'dang_chay')) then
      update public.vehicles set status = 'Sẵn sàng', location = 'Đang về bãi · trả khách ' || hhmm, updated_at = now()
       where code = other and status = 'Đang chạy';
    end if;
  end loop;
  perform set_config('app.queue_sys', '0', true);

  -- xe CUỐI CÙNG của đoàn trả khách → máy chủ hoàn tất đơn (bù giờ + hoa hồng do orders_guard tính)
  if not exists (select 1 from public.driver_status
                  where day = d and order_code = o.code and state in ('toi_luot', 'dang_chay') and staff_code <> me) then
    update public.orders set status = 'Hoàn tất' where code = o.code and status = 'Đang chạy';
  end if;
  if busy then perform public.queue_dispatch(); end if;
  select * into o from public.orders where code = o.code;
  finished := was = 'Đang chạy' and o.status = 'Hoàn tất';
  return jsonb_build_object('busy', busy, 'trips', new_trips, 'finished', finished,
                            'overtime_min', o.overtime_min, 'overtime_amount', o.overtime_amount);
end $$;

create or replace function public.order_assign_drivers(p_code text, p_staff text[]) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  d  date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  s  text[];
  st text;
  ds public.driver_status%rowtype;
  o  public.orders%rowtype;
  cars text[] := '{}';
  nm text;
begin
  perform private.assert_perm('dispatch.assign');
  s := coalesce(array(select x from unnest(coalesce(p_staff, '{}')) with ordinality t(x, n)
                       where btrim(x) <> '' group by x order by min(n)), '{}');
  if coalesce(array_length(s, 1), 0) = 0 then raise exception 'Chọn lái xe chạy chuyến này'; end if;

  perform pg_advisory_xact_lock(hashtext('queue_dispatch'));
  foreach st in array array(select unnest(s) order by 1) loop
    perform pg_advisory_xact_lock(hashtext('driver:' || st));
  end loop;
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));

  select * into o from public.orders where code = p_code for update;
  if not found then raise exception 'Không tìm thấy đơn %', p_code; end if;
  if o.status <> 'Chờ điều xe' then raise exception 'Đơn % không còn chờ điều xe', p_code; end if;
  if coalesce(o.driver_codes, '') <> '' then
    raise exception 'Đơn % đã giao cho lái xe %, gỡ ra trước nếu muốn đổi người', p_code, o.driver_codes;
  end if;
  if array_length(s, 1) <> coalesce(o.vehicles_needed, 1) then
    raise exception 'Đoàn này cần % xe, chọn đủ % lái xe khác nhau', o.vehicles_needed, o.vehicles_needed;
  end if;

  foreach st in array s loop
    select * into ds from public.driver_status where day = d and staff_code = st for update;
    select full_name into nm from public.staff where code = st;
    if not found or ds.state is null then raise exception 'Lái xe % chưa báo sẵn sàng', coalesce(nm, st); end if;
    if ds.state = 'toi_luot' then raise exception 'Lái xe % vừa được giao đơn khác, chọn người khác', coalesce(nm, st); end if;
    if ds.state = 'dang_chay' then raise exception 'Lái xe % đang chạy chuyến khác', coalesce(nm, st); end if;
    if ds.state <> 'cho' then raise exception 'Lái xe % chưa báo sẵn sàng', coalesce(nm, st); end if;
    if ds.car_code is null then raise exception 'Lái xe % chưa nhận xe', coalesce(nm, st); end if;
    if not exists (select 1 from public.vehicles where code = ds.car_code and status = 'Sẵn sàng') then
      raise exception 'Xe % của lái xe % đang không sẵn sàng (sạc, bảo trì hoặc đang chạy), chọn người khác', ds.car_code, coalesce(nm, st);
    end if;
    cars := cars || ds.car_code;
  end loop;

  perform set_config('app.queue_sys', '1', true);
  update public.driver_status set state = 'toi_luot', order_code = p_code, assigned_at = now(), notice = null, notice_at = null
   where day = d and staff_code = any (s);
  update public.orders set driver_codes = array_to_string(s, ', '), vehicle_codes = array_to_string(cars, ', ')
   where code = p_code;
  perform set_config('app.queue_sys', '0', true);

  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'orders', p_code, 'ASSIGN',
          jsonb_build_object('drivers', array_to_string(s, ', '), 'cars', array_to_string(cars, ', ')));
  return jsonb_build_object('code', p_code, 'drivers', array_to_string(s, ', '), 'cars', array_to_string(cars, ', '));
end $$;

create or replace function public.driver_take_car(
  p_car text, p_battery int, p_checks jsonb, p_reason text default null
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me    text := public.my_code();
  d     date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  ds    public.driver_status%rowtype;
  v     public.vehicles%rowtype;
  k     text;
  miss  text[] := '{}';
  labels constant jsonb := '{"tires":"lốp","lights":"đèn - xi nhan - còi","brakes":"phanh","mirrors":"gương","seats":"ghế và sàn"}';
  changed boolean; has_row boolean;
begin
  perform private.assert_perm('queue.self');
  if me is null then raise exception 'Tài khoản chưa gắn với nhân sự'; end if;
  if p_battery is null or p_battery < 0 or p_battery > 100 then raise exception 'Nhập %% pin còn lại của xe (0–100)'; end if;
  foreach k in array array['tires', 'lights', 'brakes', 'mirrors', 'seats'] loop
    if coalesce(p_checks ->> k, '') <> 'true' then miss := miss || (labels ->> k); end if;
  end loop;
  if array_length(miss, 1) > 0 then
    raise exception 'Chưa kiểm: %. Xe có lỗi thì báo hỏng.', array_to_string(miss, ', ');
  end if;

  select * into v from public.vehicles where code = p_car for update;
  if not found then raise exception 'Không có xe %', p_car; end if;
  if v.status in ('Bảo trì', 'Ngừng', 'Đang chạy') then raise exception 'Xe % đang %, chọn xe khác', p_car, lower(v.status); end if;
  if exists (select 1 from public.driver_status
              where day = d and car_code = p_car and staff_code <> me and state <> 'tan_ca') then
    raise exception 'Xe % đang do lái xe khác giữ hôm nay, chọn xe khác', p_car;
  end if;

  select * into ds from public.driver_status where day = d and staff_code = me for update;
  has_row := found;
  changed := has_row and ds.car_code is not null and ds.car_code <> p_car;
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
  update public.vehicles set battery = p_battery, driver_id = public.my_staff_id(), updated_at = now()
   where code = p_car;
  perform set_config('app.queue_sys', '0', true);

  insert into public.driver_events (staff_code, kind, car_code, ok, data)
  values (me, 'kiem_xe', p_car, true, jsonb_build_object('battery', p_battery, 'checks', p_checks));
  if changed then
    insert into public.driver_events (staff_code, kind, car_code, data)
    values (me, 'doi_xe', p_car, jsonb_build_object('tu_xe', ds.car_code, 'ly_do', btrim(p_reason)));
  end if;
  return jsonb_build_object('car', p_car, 'battery', p_battery, 'changed', changed);
end $$;

create or replace function public.staff_override_set(p_code text, p_perm text, p_effect text, p_reason text) returns void
language plpgsql security definer set search_path = '' as $$
declare t public.staff;
begin
  perform private.assert_perm('settings.roles');
  if p_effect not in ('allow', 'deny', 'inherit') then raise exception 'Chọn Cho phép, Cấm hoặc Kế thừa'; end if;
  if length(btrim(coalesce(p_reason, ''))) < 3 then raise exception 'Đổi phân quyền phải ghi lý do'; end if;
  select * into t from public.staff where code = p_code;
  if not found then raise exception 'Không tìm thấy nhân viên %', p_code; end if;
  if p_effect = 'deny' and t.role = 'giam_doc' then raise exception 'Không cấm quyền của Giám đốc'; end if;
  if t.id = public.my_staff_id() then raise exception 'Không tự sửa quyền của chính mình'; end if;
  if not exists (select 1 from public.permissions where key = p_perm) then raise exception 'Không có quyền %', p_perm; end if;
  if p_effect = 'allow' and not private.has_perm(p_perm) then raise exception 'Bạn không thể cấp quyền mà chính mình không có (%)', p_perm; end if;
  if p_effect = 'inherit' then
    delete from public.user_permission_overrides where staff_id = t.id and perm_key = p_perm;
  else
    insert into public.user_permission_overrides (staff_id, perm_key, effect, reason, created_by)
    values (t.id, p_perm, p_effect, btrim(p_reason), public.my_code())
    on conflict (staff_id, perm_key) do update set effect = excluded.effect, reason = excluded.reason, created_by = excluded.created_by, created_at = now();
  end if;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'user_permission_overrides', p_code || ':' || p_perm, upper(p_effect),
          jsonb_build_object('reason', btrim(p_reason)));
end $$;

create or replace function public.hr_staff_save(p_code text, p_name text, p_phone text, p_dept text, p_title text,
  p_role text, p_team text, p_leader boolean, p_rate int, p_is_new boolean) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_code text := btrim(coalesce(p_code, ''));
  ph text := private.norm_phone(p_phone);
  old public.staff;
  v_has boolean;
begin
  perform private.assert_perm('hr.edit');
  if btrim(coalesce(p_name, '')) = '' or length(p_name) > 120 then raise exception 'Nhập họ tên (tối đa 120 ký tự)'; end if;
  if ph !~ '^0[0-9]{9,10}$' then raise exception 'Số điện thoại phải gồm 10–11 số, bắt đầu bằng 0'; end if;
  if btrim(coalesce(p_dept, '')) = '' then raise exception 'Nhập phòng ban'; end if;
  if p_role not in ('giam_doc', 'dieu_hanh', 'ke_toan', 'ban_ve', 'lai_xe', 'kinh_doanh', 'ctv', 'ky_thuat') then raise exception 'Vai trò không hợp lệ'; end if;
  if p_team is not null and p_team not in ('Tổ Thế Miếu', 'Tổ Thái Hòa') then raise exception 'Tổ không hợp lệ'; end if;
  if p_rate is null or p_rate not between 0 and 100000 then raise exception 'Hoa hồng mỗi xe từ 0 đến 100.000đ'; end if;
  if exists (select 1 from public.staff where private.norm_phone(phone) = ph and code <> v_code) then
    raise exception 'Số điện thoại này đã thuộc một nhân viên khác';
  end if;

  if p_is_new then
    perform pg_advisory_xact_lock(hashtext('hr_staff_new'));
    perform private.assert_perm('settings.roles');
    select 'NS-' || lpad((coalesce(max(substr(code, 4)::int) filter (where code ~ '^NS-[0-9]+$'), 0) + 1)::text, 2, '0')
      into v_code from public.staff;
    insert into public.staff (code, full_name, phone, dept, job_title, role, team, is_leader, commission_per_car, activation_code)
    values (v_code, btrim(p_name), ph, btrim(p_dept), nullif(btrim(coalesce(p_title, '')), ''), p_role::public.app_role,
            case when p_role = 'lai_xe' then p_team end, p_role = 'lai_xe' and coalesce(p_leader, false), p_rate,
            lpad((floor(random() * 1000000))::int::text, 6, '0'));
  else
    select * into old from public.staff where code = v_code;
    v_has := found;
    if not v_has then raise exception 'Không tìm thấy nhân viên %', v_code; end if;
    if old.role::text <> p_role then perform private.assert_perm('settings.roles'); end if;
    -- tổ trưởng có quyền ghi hàng lượt: đổi cờ này cần quyền phân quyền (MFA)
    if old.is_leader is distinct from (p_role = 'lai_xe' and coalesce(p_leader, false)) then
      perform private.assert_perm('settings.roles');
    end if;
    update public.staff set full_name = btrim(p_name), phone = ph, dept = btrim(p_dept),
           job_title = nullif(btrim(coalesce(p_title, '')), ''), role = p_role::public.app_role,
           team = case when p_role = 'lai_xe' then p_team end,
           is_leader = p_role = 'lai_xe' and coalesce(p_leader, false), commission_per_car = p_rate
     where code = v_code;
  end if;
  return jsonb_build_object('code', v_code);
end $$;
