-- Chủ chốt 05/12/2026: BỎ tự động xếp lượt. Lái xe tự thỏa thuận thứ tự với nhau, báo SẴN SÀNG trên app (đã nhận xe),
-- quầy vé chọn lái xe / xe chạy từng chuyến. Phần còn lại (ảnh vé, ảnh trả, hủy, đổi, bù giờ) giữ nguyên.
--  * queue_dispatch() thành hàm rỗng (giữ tên để các hàm cũ gọi không lỗi).
--  * sell_order không tự chọn xe nữa: đơn mới luôn 'Chờ điều xe'.
--  * order_assign_drivers: quầy chọn lái xe (đã sẵn sàng) cho đơn; order_unassign: gỡ ra để chọn lại.
--  * dispatch_board trả thêm ready_drivers.

create or replace function public.queue_dispatch() returns int
language plpgsql security definer set search_path = public as $$
begin
  if my_role() is null then raise exception 'Không có quyền'; end if;
  return 0;     -- không tự giao khách theo hàng lượt nữa; quầy vé giao tay (order_assign_drivers)
end $$;
grant execute on function public.queue_dispatch() to authenticated;

create or replace function public.sell_order(
  p_request_id    uuid,
  p_counter       text,
  p_guests        int,
  p_route_code    text,
  p_payment       text,
  p_source        text default 'Khách tự đến',
  p_ctv_code      text default null,
  p_customer_name text default null,
  p_phone         text default null,
  p_invoice       jsonb default null,
  p_lead_id       uuid default null
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_today   date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_day0    timestamptz := ((now() at time zone 'Asia/Ho_Chi_Minh')::date)::timestamp at time zone 'Asia/Ho_Chi_Minh';
  v_route   record;
  v_lead    record;
  v_vehicles int;
  v_code    text;
  v_phone   text;
  v_inv_company text; v_inv_tax text; v_inv_addr text; v_inv_phone text;
  v_use_queue boolean;
  v_cars    text[];
  v_existing record;
  v_order   record;
begin
  perform private.assert_perm('ticket.sell');

  if p_request_id is null then raise exception 'Thiếu mã chống bấm đúp, tải lại trang rồi bán lại'; end if;
  select code, amount, vehicles_needed, vehicle_codes, status, created_at into v_existing
    from public.orders where request_id = p_request_id;
  if found then
    return jsonb_build_object('code', v_existing.code, 'amount', v_existing.amount, 'vehicles', v_existing.vehicles_needed,
      'vehicle_codes', coalesce(v_existing.vehicle_codes, ''), 'status', v_existing.status, 'duplicate', true);
  end if;

  if p_counter not in ('Sau Điện Thái Hòa', 'Cửa Hiển Nhơn') then raise exception 'Chọn quầy bán vé'; end if;
  if p_guests is null or p_guests < 1 or p_guests > 99 then raise exception 'Số khách phải từ 1 đến 99'; end if;
  if p_payment not in ('Tiền mặt', 'Chuyển khoản QR') then raise exception 'Chọn cách thanh toán'; end if;
  if p_source not in ('Khách tự đến', 'HDV đặt trước', 'Khách đoàn', 'CTV', 'TikTok', 'Facebook') then
    raise exception 'Nguồn khách không hợp lệ';
  end if;

  select code, name, price, active into v_route from public.routes where code = p_route_code;
  if not found or not v_route.active then raise exception 'Gói % không còn bán', p_route_code; end if;

  -- Khách CTV giữ chỗ: khoá lead trong CÙNG giao dịch, lấy SĐT + CTV từ lead (client không gửi SĐT đã che lên)
  if p_lead_id is not null then
    select id, ctv_code, phone, customer_name into v_lead from public.ctv_leads
     where id = p_lead_id and status = 'moi' and day = v_today for update;
    if not found then raise exception 'Khách này vừa được quầy khác bán hoặc đã hết hạn'; end if;
    p_source := 'CTV';
    p_ctv_code := v_lead.ctv_code;
    p_phone := v_lead.phone;
    p_customer_name := coalesce(nullif(btrim(p_customer_name), ''), v_lead.customer_name);
  end if;

  if p_source = 'CTV' then
    if coalesce(p_ctv_code, '') = '' then raise exception 'Chọn CTV đã giới thiệu khách'; end if;
    -- CTV của lead do máy chủ lấy từ lead (người tạo lead có quyền lead.create) nên không đối chiếu vai trò nữa
    if p_lead_id is null and not exists (select 1 from public.staff where code = p_ctv_code and active and role in ('ctv', 'kinh_doanh')) then
      raise exception 'Không tìm thấy CTV %', p_ctv_code;
    end if;
  else
    p_ctv_code := null;
  end if;

  v_phone := regexp_replace(coalesce(p_phone, ''), '\D', '', 'g');
  if v_phone like '84%' and length(v_phone) >= 11 then v_phone := '0' || substr(v_phone, 3); end if;

  if p_invoice is not null and jsonb_typeof(p_invoice) = 'object' then
    v_inv_company := nullif(btrim(p_invoice ->> 'company'), '');
    v_inv_tax     := regexp_replace(coalesce(p_invoice ->> 'tax', ''), '[^0-9-]', '', 'g');
    v_inv_addr    := nullif(btrim(p_invoice ->> 'address'), '');
    v_inv_phone   := nullif(regexp_replace(coalesce(p_invoice ->> 'phone', v_phone), '\D', '', 'g'), '');
    if v_inv_company is null or length(regexp_replace(v_inv_tax, '\D', '', 'g')) < 10 or v_inv_addr is null then
      raise exception 'Hoá đơn điện tử: nhập đủ tên công ty, mã số thuế (10 số trở lên) và địa chỉ';
    end if;
  end if;

  v_vehicles := ceil(p_guests / 7.0)::int;
  v_code := public.next_order_code();

  perform pg_advisory_xact_lock(hashtext('sell_order_assign'));

  v_use_queue := exists (select 1 from public.driver_status
                          where day = v_today and state in ('cho', 'toi_luot', 'dang_chay'));

  if false then   -- chủ chốt 05/12/2026: KHÔNG tự chọn xe khi bán; quầy chọn xe / lái xe ở màn Điều xe
    select array_agg(x.code order by x.trips, x.battery desc nulls last, x.code) into v_cars from (
      select v.code, v.battery,
             (select count(*) from public.orders o
               where o.created_at >= v_day0 and o.status <> 'Hủy'
                 and v.code = any (string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ','))) as trips
        from public.vehicles v
       where v.status = 'Sẵn sàng'
         and not exists (select 1 from public.orders o
                          where o.status = 'Đang chạy' and coalesce(o.started_at, o.created_at) > now() - interval '1 day'
                            and v.code = any (string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ',')))
       order by trips, v.battery desc nulls last, v.code
       limit v_vehicles
    ) x;
    if v_cars is null or array_length(v_cars, 1) < v_vehicles then v_cars := null; end if;
  end if;

  insert into public.orders (
    code, request_id, counter, route_code, guests, vehicles_needed, pickup, amount,
    payment_method, paid, status, vehicle_codes, source, ctv_code,
    customer_name, customer_phone, invoice_company, invoice_tax_code, invoice_address, invoice_phone
  ) values (
    v_code, p_request_id, p_counter, p_route_code, p_guests, v_vehicles, p_counter, v_route.price * v_vehicles,
    p_payment, true, case when v_cars is not null then 'Đang chạy' else 'Chờ điều xe' end,
    case when v_cars is not null then array_to_string(v_cars, ', ') else null end, p_source, p_ctv_code,
    coalesce(nullif(btrim(p_customer_name), ''), 'Khách lẻ'), nullif(v_phone, ''),
    v_inv_company, nullif(v_inv_tax, ''), v_inv_addr, v_inv_phone
  );

  if p_lead_id is not null then
    update public.ctv_leads set status = 'da_mua', order_code = v_code, used_by = public.my_code(), used_at = now()
     where id = p_lead_id;
  end if;

  if v_cars is not null then
    perform set_config('app.queue_sys', '1', true);
    update public.vehicles set status = 'Đang chạy', location = 'Đang chạy tuyến (' || v_code || ')', updated_at = now()
      where code = any (v_cars);
    perform set_config('app.queue_sys', '0', true);
  elsif v_use_queue then
    perform public.queue_dispatch();
  end if;

  select code, amount, vehicles_needed, vehicle_codes, driver_codes, status into v_order
    from public.orders where code = v_code;
  return jsonb_build_object('code', v_order.code, 'amount', v_order.amount, 'vehicles', v_order.vehicles_needed,
    'vehicle_codes', coalesce(v_order.vehicle_codes, ''), 'driver_codes', coalesce(v_order.driver_codes, ''),
    'status', v_order.status, 'duplicate', false);
end $$;

create or replace function public.dispatch_board() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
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
      'created_at', o.created_at, 'in_queue', o.driver_codes is not null,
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

  -- lái xe đã báo SẴN SÀNG (đã nhận xe, đang chờ quầy gọi) — quầy chọn người chạy chuyến từ danh sách này
  select coalesce(jsonb_agg(jsonb_build_object(
      'staff_code', x.staff_code, 'name', s.full_name, 'car', x.car_code, 'since', x.queued_at, 'trips', x.trips
    ) order by x.queued_at, x.staff_code), '[]'::jsonb)
    into rdrivers
    from public.driver_status x join public.staff s on s.code = x.staff_code
   where x.day = d and x.state = 'cho' and x.car_code is not null;

  select coalesce(jsonb_agg(jsonb_build_object(
      'code', v.code, 'status', v.status, 'battery', v.battery, 'location', v.location,
      'driver', coalesce(v.driver_name, '')
    ) order by v.code), '[]'::jsonb)
    into fleet
    from public.vehicles v where v.status <> 'Ngừng';

  return jsonb_build_object('now', now(), 'waiting', waiting, 'active', active, 'ready', ready, 'fleet', fleet, 'ready_drivers', rdrivers);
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

create or replace function public.order_unassign(p_code text, p_reason text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  d date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  o public.orders%rowtype;
begin
  perform private.assert_perm('dispatch.assign');
  if length(btrim(coalesce(p_reason, ''))) < 3 then raise exception 'Gỡ lái xe phải ghi lý do'; end if;
  perform pg_advisory_xact_lock(hashtext('queue_dispatch'));
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));
  select * into o from public.orders where code = p_code for update;
  if not found then raise exception 'Không tìm thấy đơn %', p_code; end if;
  if o.status <> 'Chờ điều xe' then raise exception 'Đơn % khách đã lên xe, không gỡ lái xe được', p_code; end if;
  if coalesce(o.driver_codes, '') = '' then raise exception 'Đơn % chưa giao lái xe', p_code; end if;
  if coalesce(o.pickup_photos, '') <> '' then raise exception 'Đơn % lái xe đã chụp vé lúc đón, không gỡ được', p_code; end if;

  perform set_config('app.queue_sys', '1', true);
  update public.driver_status
     set state = 'cho', order_code = null, assigned_at = null,
         notice = 'Quầy đã gỡ bạn khỏi đơn ' || p_code || ' — bạn vẫn ở trạng thái sẵn sàng.', notice_at = now()
   where day = d and order_code = p_code and state = 'toi_luot';
  update public.orders set driver_codes = null, vehicle_codes = null where code = p_code;
  perform set_config('app.queue_sys', '0', true);

  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'orders', p_code, 'UNASSIGN',
          jsonb_build_object('reason', btrim(p_reason), 'drivers', o.driver_codes));
  return jsonb_build_object('code', p_code);
end $$;

create or replace function public.order_change(
  p_code text, p_route_code text, p_guests int, p_reason text, p_payment text default null
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  o public.orders%rowtype;
  r public.routes%rowtype;
  new_route text;
  new_guests int;
  new_veh int;
  new_amount int;
  delta int;
  release boolean := false;
begin
  perform private.assert_perm('ticket.change');
  if length(trim(coalesce(p_reason, ''))) < 3 then raise exception 'Đổi đơn phải ghi lý do'; end if;
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));
  select * into o from public.orders where code = p_code for update;
  if not found then raise exception 'Không tìm thấy đơn %', p_code; end if;
  if o.status = 'Hủy' then raise exception 'Đơn % đã hủy, không đổi được', p_code; end if;
  if o.status = 'Hoàn tất' then raise exception 'Đơn % đã hoàn tất, không đổi được', p_code; end if;
  if o.status <> 'Chờ điều xe' then
    raise exception 'Đơn % khách đã lên xe, xe đã chạy — không đổi được', p_code;
  end if;
  if coalesce(o.pickup_photos, '') <> '' then
    raise exception 'Đơn % lái xe đã chụp vé lúc đón khách — không đổi được nữa', p_code;
  end if;

  new_route := coalesce(nullif(btrim(p_route_code), ''), o.route_code);
  new_guests := coalesce(p_guests, o.guests);
  if new_guests < 1 or new_guests > 99 then raise exception 'Số khách phải từ 1 đến 99'; end if;
  if new_route = o.route_code and new_guests = o.guests then raise exception 'Không có gì thay đổi so với đơn hiện tại'; end if;
  select * into r from public.routes where code = new_route;
  if not found or (new_route <> o.route_code and not r.active) then raise exception 'Gói % không còn bán', new_route; end if;

  new_veh := ceil(new_guests / 7.0)::int;
  new_amount := r.price * new_veh;
  delta := new_amount - o.amount;
  if delta < 0 then
    perform private.assert_perm('ticket.cancel');          -- hoàn tiền cho khách: chỉ Giám đốc
  elsif delta > 0 and p_payment is null then
    raise exception 'Đơn tăng % đ — chọn cách khách trả thêm', delta;
  end if;
  if p_payment is not null and p_payment not in ('Tiền mặt', 'Chuyển khoản QR') then raise exception 'Chọn cách thanh toán'; end if;

  release := new_veh <> coalesce(o.vehicles_needed, 1) and coalesce(o.driver_codes, '') <> '';

  perform set_config('app.queue_sys', '1', true);
  perform set_config('app.order_change', '1', true);
  if release then
    -- đổi số xe: lái xe đang được giao về lại ĐÚNG vị trí cũ trong hàng, rồi máy chủ giao lại theo số xe mới
    update public.driver_status
       set state = case when car_code is not null then 'cho' else 'nghi' end, order_code = null, assigned_at = null,
           notice = 'Đơn ' || p_code || ' đổi số xe — bạn quay lại đúng vị trí cũ trong hàng, quầy sẽ chọn xe lại.', notice_at = now()
     where order_code = p_code and state in ('toi_luot', 'dang_chay');
  end if;
  update public.orders
     set route_code = new_route, guests = new_guests, vehicles_needed = new_veh, amount = new_amount,
         driver_codes = case when release then null else driver_codes end,
         vehicle_codes = case when release then null else vehicle_codes end
   where code = p_code;
  perform set_config('app.order_change', '0', true);
  perform set_config('app.queue_sys', '0', true);

  if delta <> 0 then
    insert into public.order_adjustments (order_code, by_code, kind, amount, old_amount, new_amount, method, reason, settled, settled_at, settled_by)
    values (p_code, public.my_code(), case when delta > 0 then 'thu_them' else 'hoan' end, abs(delta), o.amount, new_amount,
            p_payment, trim(p_reason), delta > 0, case when delta > 0 then now() end, case when delta > 0 then public.my_code() end);
  end if;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'orders', p_code, 'CHANGE',
          jsonb_build_object('reason', trim(p_reason), 'route', jsonb_build_array(o.route_code, new_route),
                             'guests', jsonb_build_array(o.guests, new_guests), 'vehicles', jsonb_build_array(o.vehicles_needed, new_veh),
                             'amount', jsonb_build_array(o.amount, new_amount), 'delta', delta));
  return jsonb_build_object('code', p_code, 'old_amount', o.amount, 'new_amount', new_amount, 'delta', delta,
                            'vehicles', new_veh, 'reassigned', release);
end $$;

revoke execute on function public.order_assign_drivers(text, text[]), public.order_unassign(text, text) from public, anon;
grant execute on function public.order_assign_drivers(text, text[]), public.order_unassign(text, text) to authenticated;
