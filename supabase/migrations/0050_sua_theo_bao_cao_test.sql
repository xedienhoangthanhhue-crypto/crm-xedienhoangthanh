-- 0050: Sửa theo báo cáo test tải cao điểm 10/12/2026 (Gemini, đã kiểm chứng từng mục).
-- 1. Thu quyền ghi thẳng phiếu chi / nhật ký lái xe (chỉ qua RPC — AGENTS 4, 6).
-- 2. next_order_code chỉ hàm bán vé gọi được.
-- 3. Chốt ca: tiền thu thêm khi đổi gói cộng đúng cách khách trả thêm.
-- 4. Nhận xe đang sạc → Sẵn sàng; danh sách nhận xe bỏ xe đang chạy; câu "đang đang chạy".
-- 5. Báo hỏng xe: lái xe rời xe hỏng (phải nhận xe khác); quầy không thấy lái xe đó trong "Cho xe chạy".
-- 6. Số chuyến (báo cáo kỳ, đội xe) đếm chuyến Hoàn tất theo GIỜ TRẢ KHÁCH — khớp bảng lương.
-- 7. orders_guard: search_path '' + tên đầy đủ (AGENTS 11).
-- 8. Báo "có vé mới / vé đổi trạng thái" cho màn lái xe tức thì (broadcast KHÔNG kèm dữ liệu khách).

-- ---------- 1. Không ghi thẳng phiếu chi / nhật ký lái xe ----------
drop policy if exists exp_insert on public.expenses;
drop policy if exists exp_update on public.expenses;
drop policy if exists exp_delete on public.expenses;
drop policy if exists de_insert on public.driver_events;
drop policy if exists de_update on public.driver_events;
drop policy if exists de_delete on public.driver_events;
revoke insert, update, delete on public.expenses, public.driver_events from anon, authenticated;

-- ---------- 2. Mã đơn chỉ cấp trong hàm bán vé / khách dọc đường ----------
revoke execute on function public.next_order_code() from public, anon, authenticated;

-- ---------- 3. Chốt ca: tách tiền thu thêm theo cách trả thực tế ----------
CREATE OR REPLACE FUNCTION private.shift_expected(p_day date, p_counter text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  with o as (
    select * from public.orders
     where counter = p_counter
       and created_at >= p_day::timestamp at time zone 'Asia/Ho_Chi_Minh'
       and created_at < (p_day + 1)::timestamp at time zone 'Asia/Ho_Chi_Minh'
  ), t as (                                   -- tiền thu thêm khi đổi gói, theo cách khách trả thêm
    select a.order_code, a.method, sum(a.amount) as amt
      from public.order_adjustments a join o on o.code = a.order_code
     where a.kind = 'thu_them'
     group by a.order_code, a.method
  ), tt as (
    select order_code, sum(amt) as amt from t group by order_code
  ), b as (                                   -- phần còn lại của đơn tính theo cách trả lúc bán
    select o.*, o.amount - o.overtime_amount - coalesce(tt.amt, 0) as base_amt
      from o left join tt on tt.order_code = o.code
  ), s as (
    select coalesce(sum(base_amt) filter (where status <> 'Hủy' and paid and payment_method like 'Tiền mặt%'), 0) as cash_base,
           count(*) filter (where status <> 'Hủy' and paid and payment_method like 'Tiền mặt%') as cash_orders,
           coalesce(sum(base_amt) filter (where status <> 'Hủy' and paid and payment_method = 'Chuyển khoản QR'), 0) as transfer_base,
           count(*) filter (where status <> 'Hủy' and paid and payment_method = 'Chuyển khoản QR') as transfer_orders,
           count(*) filter (where status <> 'Hủy') as orders
      from b
  ), x as (
    select coalesce(sum(t.amt) filter (where t.method like 'Tiền mặt%'), 0) as cash_extra,
           coalesce(sum(t.amt) filter (where t.method = 'Chuyển khoản QR'), 0) as transfer_extra
      from t join o on o.code = t.order_code
     where o.status <> 'Hủy' and o.paid
  ), r as (
    select coalesce(sum(a.amount) filter (where o.payment_method like 'Tiền mặt%'), 0) as cash_refund,
           coalesce(sum(a.amount) filter (where o.payment_method = 'Chuyển khoản QR'), 0) as transfer_refund
      from public.order_adjustments a join o on o.code = a.order_code
     where a.kind = 'hoan' and not a.settled
  )
  select jsonb_build_object(
    'counter', p_counter, 'orders', s.orders,
    'cash_sales', s.cash_base + x.cash_extra, 'cash_orders', s.cash_orders, 'cash_refund', r.cash_refund,
    'cash', s.cash_base + x.cash_extra + r.cash_refund,
    'transfer_sales', s.transfer_base + x.transfer_extra, 'transfer_orders', s.transfer_orders, 'transfer_refund', r.transfer_refund,
    'transfer', s.transfer_base + x.transfer_extra + r.transfer_refund)
    from s, x, r
$function$;

-- ---------- 4. Nhận xe ----------
CREATE OR REPLACE FUNCTION public.driver_take_car(p_car text, p_battery integer, p_checks jsonb, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  -- xe đang sạc (lái xe trước tan ca) mà có người nhận = xe sẵn sàng chạy
  update public.vehicles
     set battery = p_battery, driver_id = public.my_staff_id(), updated_at = now(),
         status = case when status = 'Đang sạc' then 'Sẵn sàng' else status end
   where code = p_car;
  if changed then
    update public.vehicles set driver_id = null, updated_at = now()
     where code = ds.car_code and driver_id = public.my_staff_id();
  end if;
  perform set_config('app.queue_sys', '0', true);

  insert into public.driver_events (staff_code, kind, car_code, ok, data)
  values (me, 'kiem_xe', p_car, true, jsonb_build_object('battery', p_battery, 'checks', p_checks));
  if changed then
    insert into public.driver_events (staff_code, kind, car_code, data)
    values (me, 'doi_xe', p_car, jsonb_build_object('tu_xe', ds.car_code, 'ly_do', btrim(p_reason)));
  end if;
  return jsonb_build_object('car', p_car, 'battery', p_battery, 'changed', changed);
end $function$;

CREATE OR REPLACE FUNCTION public.driver_home()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  me text := public.my_code();
  d  date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  mine public.driver_status%rowtype;
  rows jsonb; cars jsonb; ord jsonb; waiting int; places jsonb;
begin
  if not (private.has_perm('queue.self') or private.has_perm('queue.reorder')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  select * into mine from public.driver_status where day = d and staff_code = me;

  select coalesce(jsonb_agg(jsonb_build_object(
           'staff_code', x.staff_code, 'full_name', s.full_name, 'team', s.team, 'car_code', x.car_code,
           'state', x.state, 'queued_at', x.queued_at, 'assigned_at', x.assigned_at,
           'order_code', x.order_code, 'trips', x.trips
         ) order by (x.state = 'cho') desc, x.queued_at, s.full_name), '[]')
    into rows
    from public.driver_status x join public.staff s on s.code = x.staff_code
   where x.day = d;

  select coalesce(jsonb_agg(v.code order by v.code), '[]') into cars
    from public.vehicles v
   where v.status not in ('Bảo trì', 'Ngừng', 'Đang chạy')
     and not exists (select 1 from public.driver_status x
                      where x.day = d and x.car_code = v.code and x.staff_code <> me and x.state <> 'tan_ca');

  if mine.order_code is not null then
    select jsonb_build_object('code', o.code, 'status', o.status, 'guests', o.guests, 'vehicles', o.vehicles_needed,
                              'pickup', o.pickup, 'started_at', o.started_at, 'route_name', r.name,
                              'duration_min', r.duration_min, 'photos', o.dropoff_photos)
      into ord
      from public.orders o left join public.routes r on r.code = o.route_code
     where o.code = mine.order_code;
  end if;

  select coalesce(jsonb_agg(trim(t.p) order by t.n), '[]'::jsonb) into places
    from unnest(string_to_array(coalesce((select value from public.app_settings where key = 'dropoff_places'), ''), '|'))
         with ordinality as t(p, n)
   where trim(t.p) <> '';

  select count(*)::int into waiting from public.orders
   where status = 'Chờ điều xe' and driver_codes is null and created_at > now() - interval '1 day';

  return jsonb_build_object(
    'me', case when mine.staff_code is null then null else to_jsonb(mine) end,
    'my_code', me, 'rows', rows, 'cars', cars, 'order', ord, 'waiting', waiting, 'places', places, 'now', now());
end $function$;

CREATE OR REPLACE FUNCTION private.start_trip(p_code text, p_driver text, p_scanned boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  d  date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  ds public.driver_status%rowtype;
  o  public.orders%rowtype;
  v  public.vehicles%rowtype;
begin
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));
  select * into ds from public.driver_status where day = d and staff_code = p_driver for update;
  if not found or ds.state = 'tan_ca' then raise exception 'Bạn chưa Vào ca hôm nay. Vào ca và nhận xe trước khi nhận chuyến'; end if;
  if ds.state in ('toi_luot', 'dang_chay') then raise exception 'Bạn đang chở khách, xong chuyến mới nhận chuyến mới'; end if;
  if ds.state = 'tam_nghi' then raise exception 'Bạn đang nghỉ. Bấm "Sẵn sàng" trước khi nhận chuyến'; end if;
  if ds.car_code is null then raise exception 'Chưa nhận xe. Nhận xe (kiểm xe) trước khi nhận chuyến'; end if;

  select * into o from public.orders where code = p_code for update;
  if not found then raise exception 'Không tìm thấy vé %', p_code; end if;
  if o.status <> 'Chờ điều xe' then raise exception 'Vé % đã %, không nhận được', o.code, lower(o.status); end if;
  if coalesce(o.driver_codes, '') <> '' then raise exception 'Vé % đã có xe khác nhận', o.code; end if;

  select * into v from public.vehicles where code = ds.car_code for update;
  if v.status in ('Bảo trì', 'Ngừng', 'Đang chạy') then
    raise exception 'Xe % %, không nhận chuyến được', v.code,
      case v.status when 'Đang chạy' then 'đang chở khách' when 'Bảo trì' then 'đang bảo trì' else 'đã ngừng chạy' end;
  end if;

  perform set_config('app.queue_sys', '1', true);
  update public.orders
     set status = 'Đang chạy', driver_codes = p_driver, vehicle_codes = ds.car_code, started_at = now(),
         pickup_scanned_at = case when p_scanned then now() end
   where code = p_code;
  update public.driver_status set state = 'dang_chay', order_code = p_code, assigned_at = now() where day = d and staff_code = p_driver;
  update public.vehicles set status = 'Đang chạy', location = 'Đang chạy tuyến (' || p_code || ')', updated_at = now()
   where code = ds.car_code;
  perform set_config('app.queue_sys', '0', true);

  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'orders', p_code, case when p_scanned then 'PICKUP_SCAN' else 'PICKUP_NO_SCAN' end,
          jsonb_build_object('car', ds.car_code, 'driver', p_driver));
  return jsonb_build_object('order_code', p_code, 'car', ds.car_code);
end $function$;

-- ---------- 5. Báo hỏng xe: rời xe hỏng ----------
CREATE OR REPLACE FUNCTION public.driver_report_fault(p_description text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  me text := public.my_code();
  d  date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  ds public.driver_status%rowtype;
  v_desc text := btrim(coalesce(p_description, ''));
begin
  perform private.assert_perm('queue.self');
  if length(v_desc) < 3 then raise exception 'Mô tả lỗi của xe (ví dụ: lốp sau xẹp, đèn trái không sáng)'; end if;
  if length(v_desc) > 500 then raise exception 'Mô tả lỗi tối đa 500 ký tự'; end if;
  select * into ds from public.driver_status where day = d and staff_code = me for update;
  if not found or ds.car_code is null then raise exception 'Bạn chưa nhận xe hôm nay'; end if;
  if ds.state in ('toi_luot', 'dang_chay') then
    raise exception 'Bạn đang có khách (tới lượt / đang chạy), xong chuyến mới báo hỏng';
  end if;

  perform set_config('app.queue_sys', '1', true);
  update public.vehicles
     set status = 'Bảo trì', note = left(to_char(now() at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI') || ' ' || me || ': ' || v_desc, 300),
         location = 'Báo hỏng — chờ kỹ thuật', driver_id = null, updated_at = now()
   where code = ds.car_code;
  -- xe hỏng: lái xe rời xe này, nhận xe khác mới nhận khách được
  update public.driver_status
     set state = case when state = 'cho' then 'nghi' else state end, queued_at = null, car_code = null
   where day = d and staff_code = me;
  perform set_config('app.queue_sys', '0', true);

  insert into public.driver_events (staff_code, kind, car_code, ok, data)
  values (me, 'kiem_xe', ds.car_code, false, jsonb_build_object('loi', v_desc));
  return jsonb_build_object('car', ds.car_code);
end $function$;

CREATE OR REPLACE FUNCTION public.dispatch_board()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  d date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  waiting jsonb; active jsonb; ready jsonb; fleet jsonb; rdrivers jsonb;
begin
  if not (private.has_perm('dispatch.assign') or private.has_perm('dispatch.complete') or private.has_perm('ticket.view')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
      'code', o.code, 'customer', o.customer_name, 'guests', o.guests, 'vehicles', o.vehicles_needed,
      'route_code', o.route_code, 'route_name', r.name, 'pickup', o.pickup, 'source', o.source,
      'created_at', o.created_at, 'group_id', o.group_id, 'group_seq', o.group_seq, 'group_size', o.group_size, 'in_queue', o.driver_codes is not null,
      'drivers', (select string_agg(s.full_name, ', ' order by s.code) from public.staff s
                   where s.code = any (string_to_array(replace(coalesce(o.driver_codes, ''), ' ', ''), ','))),
      'cars', o.vehicle_codes
    ) order by o.created_at, o.code), '[]'::jsonb)
    into waiting
    from public.orders o join public.routes r on r.code = o.route_code
   where o.status = 'Chờ điều xe';

  select coalesce(jsonb_agg(jsonb_build_object(
      'code', o.code, 'customer', o.customer_name, 'guests', o.guests, 'vehicles', o.vehicles_needed,
      'route_code', o.route_code, 'route_name', r.name, 'duration_min', r.duration_min, 'price', r.price,
      'cars', o.vehicle_codes, 'started_at', o.started_at, 'created_at', o.created_at,
      'group_id', o.group_id, 'group_seq', o.group_seq, 'group_size', o.group_size,
      'drivers', (select string_agg(s.full_name, ', ' order by s.code) from public.staff s
                   where s.code = any (string_to_array(replace(coalesce(o.driver_codes, ''), ' ', ''), ','))),
      'has_photo', coalesce(o.dropoff_photos, '') <> ''
    ) order by o.started_at nulls last, o.code), '[]'::jsonb)
    into active
    from public.orders o join public.routes r on r.code = o.route_code
   where o.status = 'Đang chạy';

  -- xe sẵn sàng và không bị lái xe giữ trong hàng lượt (giao tay chỉ cho xe tự do)
  select coalesce(jsonb_agg(jsonb_build_object(
      'code', v.code, 'battery', v.battery, 'driver', coalesce(ds.full_name, v.driver_name, ''),
      'trips', coalesce(ds.trips, 0)
    ) order by coalesce(ds.trips, 0), v.battery desc nulls last, v.code), '[]'::jsonb)
    into ready
    from public.vehicles v
    left join lateral (
      select s.full_name, x.trips from public.driver_status x join public.staff s on s.code = x.staff_code
       where x.day = d and x.car_code = v.code and x.state <> 'tan_ca' limit 1
    ) ds on true
   where v.status = 'Sẵn sàng'
     and not exists (select 1 from public.driver_status q
                      where q.day = d and q.car_code = v.code and q.state in ('cho', 'toi_luot', 'dang_chay'));

  -- lái xe đã Vào ca + nhận xe (sẵn sàng nhận chuyến) — chỉ để quầy cho xe chạy khi lái xe không quét được vé
  select coalesce(jsonb_agg(jsonb_build_object(
      'staff_code', x.staff_code, 'name', s.full_name, 'car', x.car_code, 'since', x.queued_at, 'trips', x.trips
    ) order by x.queued_at, x.staff_code), '[]'::jsonb)
    into rdrivers
    from public.driver_status x join public.staff s on s.code = x.staff_code
    join public.vehicles v on v.code = x.car_code
   where x.day = d and x.state in ('nghi', 'cho') and v.status = 'Sẵn sàng';

  select coalesce(jsonb_agg(jsonb_build_object(
      'code', v.code, 'status', v.status, 'battery', v.battery, 'location', v.location,
      'driver', coalesce(v.driver_name, '')
    ) order by v.code), '[]'::jsonb)
    into fleet
    from public.vehicles v where v.status <> 'Ngừng';

  return jsonb_build_object('now', now(), 'waiting', waiting, 'active', active, 'ready', ready, 'fleet', fleet, 'ready_drivers', rdrivers);
end $function$;

-- ---------- 6. Số chuyến theo giờ trả khách ----------
CREATE OR REPLACE FUNCTION public.report_period(p_from date, p_to date, p_export boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  f date := p_from;
  t date := p_to;
  n int;
  pf date;
  pt date;
  a0 timestamptz; a1 timestamptz; b0 timestamptz; b1 timestamptz;
  v_cur jsonb; v_prev jsonb;
  v_src jsonb; v_route jsonb; v_counter jsonb; v_ctv jsonb; v_car jsonb; v_drv jsonb;
  lim int := 500;
begin
  perform private.assert_perm('report.view');
  if p_export then perform private.assert_perm('report.export'); end if;
  if f is null or t is null then raise exception 'Chọn kỳ báo cáo'; end if;
  if t < f then raise exception 'Ngày kết thúc phải sau hoặc bằng ngày bắt đầu'; end if;
  n := t - f + 1;
  if n > 366 then raise exception 'Chỉ xem tối đa 1 năm mỗi lần'; end if;
  pt := f - 1; pf := f - n;
  a0 := f::timestamp at time zone 'Asia/Ho_Chi_Minh'; a1 := (t + 1)::timestamp at time zone 'Asia/Ho_Chi_Minh';
  b0 := pf::timestamp at time zone 'Asia/Ho_Chi_Minh'; b1 := (pt + 1)::timestamp at time zone 'Asia/Ho_Chi_Minh';

  select jsonb_build_object('revenue', coalesce(sum(amount) filter (where paid), 0), 'orders', count(*),
         'guests', coalesce(sum(guests), 0), 'cars', coalesce(sum(vehicles_needed), 0),
         'done', count(*) filter (where status = 'Hoàn tất')) into v_cur
    from public.orders where status <> 'Hủy' and created_at >= a0 and created_at < a1;
  select jsonb_build_object('revenue', coalesce(sum(amount) filter (where paid), 0), 'orders', count(*),
         'guests', coalesce(sum(guests), 0), 'cars', coalesce(sum(vehicles_needed), 0),
         'done', count(*) filter (where status = 'Hoàn tất')) into v_prev
    from public.orders where status <> 'Hủy' and created_at >= b0 and created_at < b1;

  select coalesce(jsonb_agg(x), '[]'::jsonb) into v_src from (
    select jsonb_build_object('name', coalesce(nullif(source, ''), 'Khách tự đến'), 'orders', count(*), 'guests', sum(guests),
           'revenue', coalesce(sum(amount) filter (where paid), 0)) as x
      from public.orders where status <> 'Hủy' and created_at >= a0 and created_at < a1
     group by coalesce(nullif(source, ''), 'Khách tự đến') order by sum(amount) filter (where paid) desc nulls last limit lim) q;
  select coalesce(jsonb_agg(x), '[]'::jsonb) into v_route from (
    select jsonb_build_object('name', coalesce(r.name, o.route_code), 'orders', count(*), 'guests', sum(o.guests),
           'revenue', coalesce(sum(o.amount) filter (where o.paid), 0)) as x
      from public.orders o left join public.routes r on r.code = o.route_code
     where o.status <> 'Hủy' and o.created_at >= a0 and o.created_at < a1
     group by coalesce(r.name, o.route_code) order by sum(o.amount) filter (where o.paid) desc nulls last limit lim) q;
  select coalesce(jsonb_agg(x), '[]'::jsonb) into v_counter from (
    select jsonb_build_object('name', coalesce(nullif(counter, ''), 'Không rõ'), 'orders', count(*), 'guests', sum(guests),
           'revenue', coalesce(sum(amount) filter (where paid), 0)) as x
      from public.orders where status <> 'Hủy' and created_at >= a0 and created_at < a1
     group by coalesce(nullif(counter, ''), 'Không rõ') order by sum(amount) filter (where paid) desc nulls last limit lim) q;
  select coalesce(jsonb_agg(x), '[]'::jsonb) into v_ctv from (
    select jsonb_build_object('name', coalesce(s.full_name, o.ctv_code), 'orders', count(*), 'guests', sum(o.guests),
           'revenue', coalesce(sum(o.amount) filter (where o.paid), 0)) as x
      from public.orders o left join public.staff s on s.code = o.ctv_code
     where o.status <> 'Hủy' and coalesce(o.ctv_code, '') <> '' and o.created_at >= a0 and o.created_at < a1
     group by coalesce(s.full_name, o.ctv_code) order by sum(o.amount) filter (where o.paid) desc nulls last limit lim) q;
  -- số chuyến theo xe / lái xe: CHỈ đơn Hoàn tất, theo NGÀY TRẢ KHÁCH (khớp driver_trip_report / bảng lương)
  select coalesce(jsonb_agg(x), '[]'::jsonb) into v_car from (
    select jsonb_build_object('name', c, 'trips', count(*)) as x
      from public.orders o, unnest(string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ',')) c
     where o.status = 'Hoàn tất' and c <> '' and o.ended_at >= a0 and o.ended_at < a1
     group by c order by count(*) desc, c limit lim) q;
  select coalesce(jsonb_agg(x), '[]'::jsonb) into v_drv from (
    select jsonb_build_object('name', coalesce(s.full_name, c), 'code', c, 'trips', count(*)) as x
      from public.orders o, unnest(string_to_array(replace(coalesce(o.driver_codes, ''), ' ', ''), ',')) c
      left join public.staff s on s.code = c
     where o.status = 'Hoàn tất' and c <> '' and o.ended_at >= a0 and o.ended_at < a1
     group by coalesce(s.full_name, c), c order by count(*) desc, c limit lim) q;

  if p_export then
    insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
    values (public.my_code(), public.my_role()::text, 'orders', 'report_period', 'EXPORT_REPORT',
            jsonb_build_object('from', f, 'to', t));
  end if;

  return jsonb_build_object('from', f, 'to', t, 'prev_from', pf, 'prev_to', pt, 'cur', v_cur, 'prev', v_prev,
    'sources', v_src, 'routes', v_route, 'counters', v_counter, 'ctvs', v_ctv, 'cars', v_car, 'drivers', v_drv);
end $function$;

CREATE OR REPLACE FUNCTION public.fleet_list()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  d  date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  d0 timestamptz := ((now() at time zone 'Asia/Ho_Chi_Minh')::date)::timestamp at time zone 'Asia/Ho_Chi_Minh';
begin
  perform private.assert_perm('fleet.view');
  return jsonb_build_object('now', now(),
    'drivers', coalesce((select jsonb_agg(s.full_name order by s.full_name) from public.staff s where s.active and s.role = 'lai_xe'), '[]'::jsonb),
    'rows', coalesce((
    select jsonb_agg(row_to_json(t)::jsonb order by t.code) from (
      select v.code, v.plate, v.seats, v.status, v.battery, v.location, v.next_maint, v.note,
             coalesce(nullif(v.driver_name, ''), (select s.full_name from public.driver_status x join public.staff s on s.code = x.staff_code
                where x.day = d and x.car_code = v.code and x.state <> 'tan_ca' order by x.queued_at limit 1)) as driver,
             (select count(*)::int from public.orders o
               where o.status = 'Hoàn tất' and o.ended_at >= d0
                 and v.code = any (string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ','))) as trips_today,
             (select jsonb_build_object('code', o.code, 'route_name', r.name, 'guests', o.guests,
                                        'started_at', o.started_at, 'duration_min', r.duration_min)
                from public.orders o join public.routes r on r.code = o.route_code
               where o.status = 'Đang chạy'
                 and v.code = any (string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ','))
               order by o.started_at desc nulls last limit 1) as trip
        from public.vehicles v
    ) t), '[]'::jsonb));
end $function$;

-- ---------- 7. orders_guard: search_path rỗng, tên đầy đủ ----------
CREATE OR REPLACE FUNCTION public.orders_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  r     text := public.my_role()::text;
  sys   boolean := coalesce(current_setting('app.queue_sys', true), '') = '1';
  p     int;
  d     int;
  otmin int;
  maxot int;
  done  boolean;
  chg   boolean := coalesce(current_setting('app.order_change', true), '') = '1';
  v_end timestamptz;
begin
  if r is null then return new; end if;              -- chạy tay trong SQL Editor / hệ thống

  if tg_op = 'INSERT' then
    select price into p from public.routes where code = new.route_code;
    if p is null then raise exception 'Gói % không có trong bảng giá', new.route_code; end if;
    new.vehicles_needed := greatest(1, coalesce(new.vehicles_needed, 1));
    new.amount          := p * new.vehicles_needed;
    new.overtime_min    := 0;
    new.overtime_amount := 0;
    new.ctv_commission  := 0;
    new.reconciled      := false;
    new.created_at      := now();
    new.created_by      := public.my_staff_id();
    if new.started_at is not null or new.status = 'Đang chạy' then new.started_at := now(); end if;
    return new;
  end if;

  if r in ('giam_doc', 'ke_toan') then return new; end if;

  -- Cột gốc
  new.code := old.code;  new.created_at := old.created_at;  new.created_by := old.created_by;
  if not chg then new.route_code := old.route_code;  new.vehicles_needed := old.vehicles_needed; end if;
  new.ctv_code := old.ctv_code;  new.source := old.source;

  -- Lái xe: không sửa thông tin khách / hóa đơn / xe / lái xe / điểm đón / ghi chú
  if r = 'lai_xe' then
    new.customer_name := old.customer_name;  new.customer_phone := old.customer_phone;  new.guests := old.guests;
    new.invoice_company := old.invoice_company;  new.invoice_tax_code := old.invoice_tax_code;
    new.invoice_address := old.invoice_address;  new.invoice_phone := old.invoice_phone;
    new.pickup := old.pickup;  new.counter := old.counter;  new.note := old.note;
    if not sys then
      new.driver_codes := old.driver_codes;  new.vehicle_codes := old.vehicle_codes;  new.driver_id := old.driver_id;
    end if;
    -- ảnh trả khách: chỉ được nối thêm khi đơn đang chạy
    if new.dropoff_photos is distinct from old.dropoff_photos then
      if old.status <> 'Đang chạy' or (coalesce(old.dropoff_photos, '') <> ''
           and left(coalesce(new.dropoff_photos, ''), length(old.dropoff_photos)) <> old.dropoff_photos) then
        new.dropoff_photos := old.dropoff_photos;
      end if;
    end if;
    -- không nhảy thẳng từ "Chờ điều xe" sang "Hoàn tất"
    if old.status = 'Chờ điều xe' and new.status = 'Hoàn tất' then new.status := old.status; end if;
  end if;

  -- Trạng thái: đơn đã Hoàn tất / Hủy thì không mở lại; lái xe không được hủy đơn
  if old.status in ('Hoàn tất', 'Hủy') then new.status := old.status; end if;
  if new.status = 'Hủy' and r = 'lai_xe' then new.status := old.status; end if;

  -- Giờ bắt đầu chạy: luôn do máy chủ ghi, ghi 1 lần
  if old.started_at is not null then new.started_at := old.started_at;
  elsif new.started_at is not null or (new.status = 'Đang chạy' and old.status is distinct from 'Đang chạy') then
    new.started_at := now();
  end if;

  -- Đã thu tiền
  if old.paid then
    new.paid := true;  new.payment_method := old.payment_method;
  elsif new.paid and r = 'lai_xe' then
    new.paid := false; new.payment_method := old.payment_method;
  elsif not new.paid then
    new.payment_method := old.payment_method;
  end if;

  -- Hoàn tất chuyến: máy chủ tính bù giờ + hoa hồng
  done := new.status = 'Hoàn tất' and old.status is distinct from 'Hoàn tất';
  if done then
    -- giờ trả: mặc định là bây giờ; chỉ hàm hệ thống (complete_trip) được đặt giờ ảnh trả khách
    v_end := now();
    if sys and new.ended_at is not null and new.ended_at <= now()
       and (new.started_at is null or new.ended_at >= new.started_at) then
      v_end := new.ended_at;
    end if;
    new.ended_at := v_end;
    select price, duration_min into p, d from public.routes where code = old.route_code;
    if d is not null and d > 0 and new.started_at is not null then
      otmin := greatest(0, ceil(extract(epoch from v_end - new.started_at) / 60)::int - d);
      maxot := private.ot_max(p, d, otmin, old.vehicles_needed);
    else
      otmin := 0; maxot := 0;
    end if;
    if r = 'lai_xe' then
      new.overtime_min := otmin;  new.overtime_amount := maxot;     -- lái xe không tự miễn bù giờ
    else
      new.overtime_min    := least(greatest(coalesce(new.overtime_min, 0), 0), otmin);
      new.overtime_amount := least(greatest(coalesce(new.overtime_amount, 0), 0), maxot);
    end if;
    new.ctv_commission := case when coalesce(old.ctv_code, '') <> ''
      then old.vehicles_needed * coalesce((select commission_per_car from public.staff where code = old.ctv_code), 0)
      else 0 end;
  else
    new.overtime_min := old.overtime_min;
    -- chỉ hàm hệ thống (duyệt miễn bù giờ) được GIẢM tiền bù giờ sau khi đã hoàn tất
    if not (sys and new.overtime_amount between 0 and old.overtime_amount) then new.overtime_amount := old.overtime_amount; end if;
    new.ended_at := old.ended_at;          new.ctv_commission := old.ctv_commission;
  end if;

  if not chg then new.amount := (old.amount - old.overtime_amount) + new.overtime_amount; end if;

  if (done and new.overtime_amount > 0) or (not done and sys and new.overtime_amount < old.overtime_amount) then new.reconciled := false;
  else new.reconciled := old.reconciled; end if;
  return new;
end $function$;

-- ---------- 8. Báo màn lái xe có vé mới / vé đổi trạng thái ----------
-- Chỉ phát một tín hiệu rỗng (không mã vé, không tên, không SĐT — AGENTS 9, 13). Màn lái xe nhận được thì tự tải lại.
create or replace function private.orders_pulse()
 returns trigger
 language plpgsql
 security definer
 set search_path to ''
as $function$
begin
  begin
    perform realtime.send('{}'::jsonb, 'changed', 'orders-pulse', false);
  exception when others then
    null;                                  -- không bao giờ chặn bán vé vì kênh báo
  end;
  return null;
end $function$;
revoke all on function private.orders_pulse() from public, anon, authenticated;

drop trigger if exists orders_pulse_trg on public.orders;
create trigger orders_pulse_trg after insert or update on public.orders
  for each statement execute function private.orders_pulse();
