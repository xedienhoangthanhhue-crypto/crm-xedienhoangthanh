-- 0051: Sửa theo báo cáo test vòng 2 (1000 vé, 10/12/2026), đã kiểm chứng từng mục.
-- 1. Tín hiệu "orders-pulse" chỉ phát khi HÀNG CHỜ đổi (vé mới chờ xe / vé rời hàng chờ), không phát khi gắn ảnh,
--    trả khách, bù giờ → bớt 25 máy lái xe tải lại cùng lúc giờ cao điểm.
-- 2. Lái xe tan ca rồi quay lại: không bắt nhập "lý do đổi xe"; xe cũ đã có người khác giữ thì rời xe (cả khi tạm nghỉ);
--    giữ lại xe cũ thì xe về "Sẵn sàng".
-- 3. Xe "Đang sạc" không nhận chuyến được (phải nhận lại xe / kiểm xe trước).
-- 4. Chốt ca: số đơn chuyển khoản / tiền mặt đếm cả đơn trả thêm bằng cách đó khi đổi gói.
-- 5. Số chuyến Hoàn tất ở Tổng quan / Báo cáo kỳ đếm theo GIỜ TRẢ KHÁCH (khớp bảng lương, đội xe).

-- ---------- 1. Chỉ báo khi hàng chờ đổi ----------
create or replace function private.orders_pulse()
 returns trigger
 language plpgsql
 security definer
 set search_path to ''
as $function$
begin
  if tg_op = 'INSERT' then
    if not exists (select 1 from new_rows where status = 'Chờ điều xe') then return null; end if;
  elsif not exists (select 1 from new_rows n join old_rows o on o.code = n.code
                     where (o.status = 'Chờ điều xe') is distinct from (n.status = 'Chờ điều xe')) then
    return null;
  end if;
  begin
    perform realtime.send('{}'::jsonb, 'changed', 'orders-pulse', false);
  exception when others then
    null;                                  -- không bao giờ chặn bán vé vì kênh báo
  end;
  return null;
end $function$;
revoke all on function private.orders_pulse() from public, anon, authenticated;

drop trigger if exists orders_pulse_trg on public.orders;
drop trigger if exists orders_pulse_ins on public.orders;
drop trigger if exists orders_pulse_upd on public.orders;
create trigger orders_pulse_ins after insert on public.orders
  referencing new table as new_rows
  for each statement execute function private.orders_pulse();
create trigger orders_pulse_upd after update on public.orders
  referencing old table as old_rows new table as new_rows
  for each statement execute function private.orders_pulse();

-- ---------- 2. Tan ca rồi quay lại ----------
CREATE OR REPLACE FUNCTION public.driver_set_state(p_state text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  me text := public.my_code();
  d  date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  ds public.driver_status%rowtype;
  new_car text;
begin
  perform private.assert_perm('queue.self');
  if p_state not in ('tam_nghi', 'tan_ca', 'nghi') then raise exception 'Trạng thái không hợp lệ'; end if;
  select * into ds from public.driver_status where day = d and staff_code = me for update;
  if not found then raise exception 'Bạn chưa vào ca hôm nay'; end if;
  if ds.state in ('toi_luot', 'dang_chay') then raise exception 'Bạn đang có khách, xong chuyến mới nghỉ'; end if;

  new_car := ds.car_code;
  perform set_config('app.queue_sys', '1', true);
  if p_state in ('nghi', 'tam_nghi') and ds.state = 'tan_ca' and new_car is not null and exists (
       select 1 from public.driver_status where day = d and car_code = new_car and staff_code <> me and state <> 'tan_ca') then
    new_car := null;                                        -- xe đã có người khác nhận → nhận xe lại
  end if;
  update public.driver_status set state = p_state, car_code = new_car, order_code = null, assigned_at = null
   where day = d and staff_code = me;
  -- quay lại ca với xe cũ (chưa ai nhận): xe đang sạc → sẵn sàng, gắn lại lái xe
  if ds.state = 'tan_ca' and p_state <> 'tan_ca' and new_car is not null then
    update public.vehicles
       set status = case when status = 'Đang sạc' then 'Sẵn sàng' else status end,
           driver_id = public.my_staff_id(), updated_at = now()
     where code = new_car;
  end if;
  if p_state = 'tan_ca' and ds.car_code is not null then
    update public.vehicles set status = 'Đang sạc', location = 'Bãi sạc (tan ca)', driver_id = null, updated_at = now()
     where code = ds.car_code and status <> 'Đang chạy';
  end if;
  perform set_config('app.queue_sys', '0', true);
  return jsonb_build_object('state', p_state, 'car_lost', ds.car_code is not null and new_car is null);
end $function$;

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
     set battery = p_battery, driver_id = public.my_staff_id(), updated_at = now(),
         status = case when status = 'Đang sạc' then 'Sẵn sàng' else status end
   where code = p_car;
  -- mỗi lái xe chỉ đứng tên một xe
  update public.vehicles set driver_id = null, updated_at = now()
   where driver_id = public.my_staff_id() and code <> p_car;
  perform set_config('app.queue_sys', '0', true);

  insert into public.driver_events (staff_code, kind, car_code, ok, data)
  values (me, 'kiem_xe', p_car, true, jsonb_build_object('battery', p_battery, 'checks', p_checks));
  if changed then
    insert into public.driver_events (staff_code, kind, car_code, data)
    values (me, 'doi_xe', p_car, jsonb_build_object('tu_xe', ds.car_code, 'ly_do', btrim(p_reason)));
  end if;
  return jsonb_build_object('car', p_car, 'battery', p_battery, 'changed', changed);
end $function$;

-- ---------- 3. Xe đang sạc không nhận chuyến ----------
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
  if v.status in ('Bảo trì', 'Ngừng', 'Đang chạy', 'Đang sạc') then
    raise exception 'Xe % %, không nhận chuyến được', v.code,
      case v.status when 'Đang chạy' then 'đang chở khách' when 'Bảo trì' then 'đang bảo trì'
                    when 'Đang sạc' then 'đang sạc (nhận lại xe, kiểm xe trước)' else 'đã ngừng chạy' end;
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

-- ---------- 4. Chốt ca: đếm đơn theo cách khách thực trả ----------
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
    select o.*, o.amount - o.overtime_amount - coalesce(tt.amt, 0) as base_amt,
           exists (select 1 from t where t.order_code = o.code and t.method like 'Tiền mặt%') as cash_extra,
           exists (select 1 from t where t.order_code = o.code and t.method = 'Chuyển khoản QR') as transfer_extra
      from o left join tt on tt.order_code = o.code
  ), s as (
    select coalesce(sum(base_amt) filter (where status <> 'Hủy' and paid and payment_method like 'Tiền mặt%'), 0) as cash_base,
           count(*) filter (where status <> 'Hủy' and paid and (payment_method like 'Tiền mặt%' or cash_extra)) as cash_orders,
           coalesce(sum(base_amt) filter (where status <> 'Hủy' and paid and payment_method = 'Chuyển khoản QR'), 0) as transfer_base,
           count(*) filter (where status <> 'Hủy' and paid and (payment_method = 'Chuyển khoản QR' or transfer_extra)) as transfer_orders,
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

-- ---------- 5. Số chuyến Hoàn tất theo giờ trả khách ----------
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
         'done', (select count(*) from public.orders x where x.status = 'Hoàn tất' and x.ended_at >= a0 and x.ended_at < a1)) into v_cur
    from public.orders where status <> 'Hủy' and created_at >= a0 and created_at < a1;
  select jsonb_build_object('revenue', coalesce(sum(amount) filter (where paid), 0), 'orders', count(*),
         'guests', coalesce(sum(guests), 0), 'cars', coalesce(sum(vehicles_needed), 0),
         'done', (select count(*) from public.orders x where x.status = 'Hoàn tất' and x.ended_at >= b0 and x.ended_at < b1)) into v_prev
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

CREATE OR REPLACE FUNCTION public.dashboard_day(p_day date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  d date := coalesce(p_day, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
  d0 timestamptz := d::timestamp at time zone 'Asia/Ho_Chi_Minh';
  d1 timestamptz := (d + 1)::timestamp at time zone 'Asia/Ho_Chi_Minh';
  v_kpi jsonb;
  v_hour jsonb;
  v_src jsonb;
  v_route jsonb;
  v_ctv jsonb;
  v_days jsonb;
begin
  if not (private.has_perm('report.view') or private.has_perm('ticket.view')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;

  select jsonb_build_object(
    'revenue', coalesce(sum(amount) filter (where paid), 0),
    'orders', count(*), 'guests', coalesce(sum(guests), 0), 'done', (select count(*) from public.orders x where x.status = 'Hoàn tất' and x.ended_at >= d0 and x.ended_at < d1),
    'cars', coalesce(sum(vehicles_needed), 0))
    into v_kpi from public.orders where status <> 'Hủy' and created_at >= d0 and created_at < d1;

  select coalesce(jsonb_agg(jsonb_build_object('hour', h, 'revenue', coalesce(r, 0), 'orders', coalesce(n, 0)) order by h), '[]'::jsonb)
    into v_hour from generate_series(0, 23) h
    left join (select extract(hour from created_at at time zone 'Asia/Ho_Chi_Minh')::int as hh,
                      sum(amount) filter (where paid) as r, count(*) as n
                 from public.orders where status <> 'Hủy' and created_at >= d0 and created_at < d1 group by 1) x on x.hh = h
    where h between 5 and 22 or coalesce(x.n, 0) > 0;

  select coalesce(jsonb_agg(x order by (x ->> 'revenue')::bigint desc), '[]'::jsonb) into v_src from (
    select jsonb_build_object('name', coalesce(nullif(source, ''), 'Khách tự đến'), 'orders', count(*),
           'revenue', coalesce(sum(amount) filter (where paid), 0)) as x
      from public.orders where status <> 'Hủy' and created_at >= d0 and created_at < d1 group by coalesce(nullif(source, ''), 'Khách tự đến')) q;

  select coalesce(jsonb_agg(x order by (x ->> 'revenue')::bigint desc), '[]'::jsonb) into v_route from (
    select jsonb_build_object('name', coalesce(r.name, o.route_code), 'orders', count(*),
           'revenue', coalesce(sum(o.amount) filter (where o.paid), 0)) as x
      from public.orders o left join public.routes r on r.code = o.route_code
     where o.status <> 'Hủy' and o.created_at >= d0 and o.created_at < d1 group by coalesce(r.name, o.route_code)) q;

  select coalesce(jsonb_agg(x order by (x ->> 'revenue')::bigint desc), '[]'::jsonb) into v_ctv from (
    select jsonb_build_object('name', coalesce(s.full_name, o.ctv_code), 'orders', count(*),
           'revenue', coalesce(sum(o.amount) filter (where o.paid), 0)) as x
      from public.orders o left join public.staff s on s.code = o.ctv_code
     where o.status <> 'Hủy' and coalesce(o.ctv_code, '') <> '' and o.created_at >= d0 and o.created_at < d1
     group by coalesce(s.full_name, o.ctv_code)) q;

  select coalesce(jsonb_agg(jsonb_build_object('day', g, 'orders', coalesce(n, 0), 'guests', coalesce(gs, 0),
           'revenue', coalesce(r, 0), 'done', coalesce(dn, 0)) order by g desc), '[]'::jsonb)
    into v_days from generate_series(d - 29, d, interval '1 day') gg(g)
    left join (select (created_at at time zone 'Asia/Ho_Chi_Minh')::date as dd, count(*) as n, sum(guests) as gs,
                      sum(amount) filter (where paid) as r
                 from public.orders where status <> 'Hủy'
                  and created_at >= ((d - 29)::timestamp at time zone 'Asia/Ho_Chi_Minh') and created_at < d1 group by 1) x on x.dd = gg.g::date
    left join (select (ended_at at time zone 'Asia/Ho_Chi_Minh')::date as dd, count(*) as dn
                 from public.orders where status = 'Hoàn tất'
                  and ended_at >= ((d - 29)::timestamp at time zone 'Asia/Ho_Chi_Minh') and ended_at < d1 group by 1) y on y.dd = gg.g::date;

  return jsonb_build_object(
    'day', d, 'kpi', v_kpi,
    'fleet', jsonb_build_object(
      'running', (select count(*) from public.vehicles where status = 'Đang chạy'),
      'ready', (select count(*) from public.vehicles where status = 'Sẵn sàng'),
      'charging', (select count(*) from public.vehicles where status = 'Đang sạc'),
      'maintenance', (select count(*) from public.vehicles where status = 'Bảo trì')),
    'waiting', (select count(*) from public.orders where status = 'Chờ điều xe'),
    'alerts', jsonb_build_object(
      'overtime', (select count(*) from public.orders o join public.routes r on r.code = o.route_code
                    where o.status = 'Đang chạy' and r.duration_min is not null and o.started_at is not null
                      and now() > o.started_at + make_interval(mins => r.duration_min)),
      'waiting_long', (select count(*) from public.orders where status = 'Chờ điều xe' and created_at < now() - interval '10 minutes'),
      'low_battery', (select count(*) from public.vehicles where status <> 'Ngừng' and battery is not null and battery <= 20)),
    'hours', v_hour, 'sources', v_src, 'routes', v_route, 'ctvs', v_ctv, 'days', v_days);
end $function$;
