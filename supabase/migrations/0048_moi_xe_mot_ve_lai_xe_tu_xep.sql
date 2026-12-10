-- Chủ chốt 10/12/2026: lái xe TỰ xếp thứ tự đón và ca làm với nhau (nhóm Zalo riêng), hệ thống không xếp nữa.
--  * MỖI XE MỘT VÉ: bán đoàn N khách → ceil(N/7) vé, mỗi vé 1 xe, tiền = giá gói × 1, giờ tính riêng từng vé.
--  * Lái xe đã Vào ca + nhận xe QUÉT MÃ QR trên vé nào thì NHẬN chuyến đó (tên lái xe + số xe hiện ngay ở quầy).
--  * Danh sách khách chờ xếp theo giờ mua vé (chờ lâu nhất đón trước); lái xe xem được tên + SĐT (che, bấm xem đủ có ghi nhật ký).
--  * Số chuyến lái xe để tính lương: 1 chuyến = 1 xe chạy 1 vé đã Hoàn tất.
--  Giữ nguyên: Vào ca / Tan ca / Nghỉ, cảnh báo đơn chờ quá 10 phút, bù giờ, hoa hồng (số xe × mức CTV).

-- ---------- cột nhóm vé ----------
alter table public.orders
  add column if not exists group_id uuid,
  add column if not exists group_seq int,
  add column if not exists group_size int;
grant select (group_id, group_seq, group_size) on public.orders to authenticated;
create index if not exists orders_group_idx on public.orders (group_id) where group_id is not null;

-- ---------- bán vé: mỗi xe một vé ----------
create or replace function public.sell_order(p_request_id uuid, p_counter text, p_guests integer, p_route_code text, p_payment text, p_source text default 'Khách tự đến'::text, p_ctv_code text default null::text, p_customer_name text default null::text, p_phone text default null::text, p_invoice jsonb default null::jsonb, p_lead_id uuid default null::uuid)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  v_today   date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_route   record;
  v_lead    record;
  v_vehicles int;
  v_code    text;
  v_codes   text[] := '{}';
  v_group   uuid := gen_random_uuid();
  v_phone   text;
  v_inv_company text; v_inv_tax text; v_inv_addr text; v_inv_phone text;
  v_existing record;
  v_i       int;
  v_g       int;
  v_total   int;
begin
  perform private.assert_perm('ticket.sell');

  if p_request_id is null then raise exception 'Thiếu mã chống bấm đúp, tải lại trang rồi bán lại'; end if;
  select code, group_id into v_existing from public.orders where request_id = p_request_id;
  if found then
    select array_agg(o.code order by coalesce(o.group_seq, 1), o.code), sum(o.amount)::int, count(*)::int
      into v_codes, v_total, v_vehicles
      from public.orders o
     where o.code = v_existing.code or (v_existing.group_id is not null and o.group_id = v_existing.group_id);
    return jsonb_build_object('code', v_codes[1], 'codes', to_jsonb(v_codes), 'amount', v_total, 'vehicles', v_vehicles,
      'vehicle_codes', '', 'driver_codes', '', 'status', 'Chờ điều xe', 'duplicate', true);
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

  -- mỗi xe một vé: 7 khách đầy xe, xe cuối nhận phần còn lại. Chỉ vé đầu mang mã chống bấm đúp.
  for v_i in 1 .. v_vehicles loop
    v_g := least(7, p_guests - 7 * (v_i - 1));
    v_code := public.next_order_code();
    v_codes := v_codes || v_code;
    insert into public.orders (
      code, request_id, counter, route_code, guests, vehicles_needed, pickup, amount,
      payment_method, paid, status, source, ctv_code,
      customer_name, customer_phone, invoice_company, invoice_tax_code, invoice_address, invoice_phone,
      group_id, group_seq, group_size
    ) values (
      v_code, case when v_i = 1 then p_request_id end, p_counter, p_route_code, v_g, 1, p_counter, v_route.price,
      p_payment, true, 'Chờ điều xe', p_source, p_ctv_code,
      coalesce(nullif(btrim(p_customer_name), ''), 'Khách lẻ'), nullif(v_phone, ''),
      v_inv_company, nullif(v_inv_tax, ''), v_inv_addr, v_inv_phone,
      case when v_vehicles > 1 then v_group end, case when v_vehicles > 1 then v_i end, case when v_vehicles > 1 then v_vehicles end
    );
  end loop;

  if p_lead_id is not null then
    update public.ctv_leads set status = 'da_mua', order_code = v_codes[1], used_by = public.my_code(), used_at = now()
     where id = p_lead_id;
  end if;

  return jsonb_build_object('code', v_codes[1], 'codes', to_jsonb(v_codes), 'amount', v_route.price * v_vehicles,
    'vehicles', v_vehicles, 'vehicle_codes', '', 'driver_codes', '', 'status', 'Chờ điều xe', 'duplicate', false);
end $function$;

-- ---------- nhận chuyến: dùng chung cho lái xe tự quét và quầy cho chạy ----------
create or replace function private.start_trip(p_code text, p_driver text, p_scanned boolean) returns jsonb
language plpgsql security definer set search_path = '' as $$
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
  if v.status in ('Bảo trì', 'Ngừng', 'Đang chạy') then raise exception 'Xe % đang %, không nhận chuyến được', v.code, lower(v.status); end if;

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
end $$;

create or replace function public.driver_start(p_token uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me text := public.my_code(); c text;
begin
  perform private.assert_perm('queue.self');
  if me is null then raise exception 'Tài khoản chưa gắn với nhân sự'; end if;
  if p_token is null then raise exception 'Quét mã QR trên vé của khách'; end if;
  select code into c from public.orders where public_token = p_token;
  if c is null then raise exception 'Mã này không phải vé của công ty'; end if;
  return private.start_trip(c, me, true);
end $$;

create or replace function public.order_start_manual(p_code text, p_driver text, p_reason text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare why text := btrim(coalesce(p_reason, ''));
begin
  perform private.assert_perm('dispatch.assign');
  if length(why) < 3 or length(why) > 150 then raise exception 'Ghi lý do không quét được vé (3 đến 150 ký tự)'; end if;
  if not exists (select 1 from public.staff where code = p_driver and active and role = 'lai_xe') then
    raise exception 'Không tìm thấy lái xe %', p_driver;
  end if;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'orders', p_code, 'START_NO_SCAN',
          jsonb_build_object('reason', why, 'driver', p_driver));
  return private.start_trip(p_code, p_driver, false);
end $$;

-- ---------- khách đang chờ (lái xe xem để tự xếp với nhau) ----------
create or replace function public.driver_waiting() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not (private.has_perm('queue.self') or private.has_perm('queue.reorder')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  return jsonb_build_object('now', now(), 'rows', coalesce((
    select jsonb_agg(jsonb_build_object(
             'code', o.code, 'customer', o.customer_name, 'guests', o.guests, 'route_name', r.name,
             'pickup', o.pickup, 'created_at', o.created_at, 'phone', private.mask_phone(o.customer_phone),
             'group_seq', o.group_seq, 'group_size', o.group_size) order by o.created_at, o.code)
      from public.orders o join public.routes r on r.code = o.route_code
     where o.status = 'Chờ điều xe' and coalesce(o.driver_codes, '') = '' and o.created_at > now() - interval '1 day'
  ), '[]'::jsonb));
end $$;

-- xem SĐT đầy đủ của khách đang chờ: giới hạn tần suất + nhật ký (ngoại lệ chủ chốt 10/12/2026)
create or replace function public.driver_waiting_phone(p_code text) returns text
language plpgsql security definer set search_path = '' as $$
declare
  me text := public.my_code();
  v_staff bigint := public.my_staff_id();
  v_hits int;
  ph text;
begin
  perform private.assert_perm('queue.self');
  select coalesce(customer_phone, '') into ph from public.orders
   where code = p_code and status = 'Chờ điều xe' and coalesce(driver_codes, '') = '' and created_at > now() - interval '1 day';
  if not found then raise exception 'Vé % không còn chờ xe', p_code; end if;
  delete from private.lookup_hits where at < now() - interval '5 minutes';
  select count(*) into v_hits from private.lookup_hits where staff_id = v_staff and at > now() - interval '1 minute';
  if v_hits >= 20 then raise exception 'Xem quá nhanh, chờ một chút rồi xem lại'; end if;
  insert into private.lookup_hits (staff_id) values (v_staff);
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (me, public.my_role()::text, 'orders', p_code, 'PHONE_VIEW', jsonb_build_object('has_phone', ph <> '', 'waiting', true));
  return ph;
end $$;

-- ---------- số chuyến để tính lương: 1 chuyến = 1 xe chạy 1 vé đã Hoàn tất ----------
create or replace function public.driver_trip_report(p_from date, p_to date) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.assert_perm('finance.reconcile');
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 62 then
    raise exception 'Chọn khoảng ngày hợp lệ (tối đa 62 ngày)';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('day', t.day, 'staff_code', t.code, 'name', t.name, 'trips', t.trips) order by t.day, t.name)
      from (
        select (o.ended_at at time zone 'Asia/Ho_Chi_Minh')::date as day, s.code, s.full_name as name, count(*)::int as trips
          from public.orders o
          cross join lateral unnest(string_to_array(replace(coalesce(o.driver_codes, ''), ' ', ''), ',')) as dc(code)
          join public.staff s on s.code = dc.code
         where o.status = 'Hoàn tất' and o.ended_at is not null
           and (o.ended_at at time zone 'Asia/Ho_Chi_Minh')::date between p_from and p_to
         group by 1, s.code, s.full_name
      ) t
  ), '[]'::jsonb);
end $$;

-- ---------- đổi đơn / bảng tin: thêm nhóm vé ----------
CREATE OR REPLACE FUNCTION public.order_change(p_code text, p_route_code text, p_guests integer, p_reason text, p_payment text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  if new_veh <> 1 and coalesce(o.vehicles_needed, 1) = 1 then
    raise exception 'Mỗi xe một vé: vé này không đổi thành hơn 7 khách được. Hủy vé và bán lại theo số khách mới';
  end if;
  delta := new_amount - o.amount;
  if delta < 0 then
    perform private.assert_perm('ticket.cancel');          -- hoàn tiền cho khách: chỉ Giám đốc
  elsif delta > 0 and p_payment is null then
    raise exception 'Đơn tăng % đ — chọn cách khách trả thêm', delta;
  end if;
  if p_payment is not null and p_payment not in ('Tiền mặt', 'Chuyển khoản QR') then raise exception 'Chọn cách thanh toán'; end if;

  release := new_veh <> coalesce(o.vehicles_needed, 1) and coalesce(o.driver_codes, '') <> '';

  if exists (select 1 from public.shift_closings c
              where c.shift_date = (o.created_at at time zone 'Asia/Ho_Chi_Minh')::date and c.counter = o.counter and c.reopened_at is null) then
    raise exception 'Ca ngày % tại % đã chốt, không sửa đơn được — kế toán mở lại ca nếu cần',
      to_char(o.created_at at time zone 'Asia/Ho_Chi_Minh', 'DD/MM'), o.counter;
  end if;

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
   where x.day = d and x.state in ('nghi', 'cho') and x.car_code is not null;

  select coalesce(jsonb_agg(jsonb_build_object(
      'code', v.code, 'status', v.status, 'battery', v.battery, 'location', v.location,
      'driver', coalesce(v.driver_name, '')
    ) order by v.code), '[]'::jsonb)
    into fleet
    from public.vehicles v where v.status <> 'Ngừng';

  return jsonb_build_object('now', now(), 'waiting', waiting, 'active', active, 'ready', ready, 'fleet', fleet, 'ready_drivers', rdrivers);
end $function$;

CREATE OR REPLACE FUNCTION public.trip_feed(p_day date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare d date := coalesce(p_day, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
begin
  if not (private.has_perm('dispatch.assign') or private.has_perm('dispatch.complete')
          or private.has_perm('ticket.view') or private.has_perm('finance.reconcile')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  return jsonb_build_object('day', d, 'now', now(), 'rows', coalesce((
    select jsonb_agg(row_to_json(t)::jsonb order by t.started_at desc, t.code) from (
      select o.code, r.name as route_name, r.duration_min as planned, o.vehicle_codes as cars,
             (select string_agg(s.full_name, ', ' order by s.code) from public.staff s
               where s.code = any (string_to_array(replace(coalesce(o.driver_codes, ''), ' ', ''), ','))) as drivers,
             o.group_id, o.group_seq, o.group_size, o.guests, o.vehicles_needed as vehicles, o.status, o.started_at, o.dropoff_at, o.ended_at, o.pickup_photo_at, o.dropoff_place, o.pickup_skip_reason,
             o.pickup_scanned_at,
             (o.started_at >= coalesce(nullif((select value from public.app_settings where key = 'pickup_photo_since'), '')::timestamptz, 'infinity'::timestamptz)) as pickup_required,
             o.overtime_min, o.overtime_amount as charged, o.ot_waive_status as waive_status, o.ot_waive_amount as waive_amount,
             (select s.full_name from public.staff s where s.code = o.ot_waive_by) as waive_by,
             (select s.full_name from public.staff s where s.code = o.ot_waive_decided_by) as waive_decided_by,
             private.ot_max(r.price, r.duration_min, o.overtime_min, o.vehicles_needed) as max,
             (select s.full_name from public.change_log l join public.staff s on s.code = l.actor
               where l.tbl = 'orders' and l.row_key = o.code and l.op = 'TRIP_DONE' order by l.id desc limit 1) as by,
             (select l.new_data ->> 'reason' from public.change_log l
               where l.tbl = 'orders' and l.row_key = o.code and l.op = 'WAIVE_OT' order by l.id desc limit 1) as reason
        from public.orders o join public.routes r on r.code = o.route_code
       where o.status in ('Đang chạy', 'Hoàn tất') and o.started_at is not null
         and (o.started_at at time zone 'Asia/Ho_Chi_Minh')::date = d
    ) t), '[]'::jsonb));
end $function$;

revoke execute on function public.driver_start(uuid), public.order_start_manual(text, text, text),
  public.driver_waiting(), public.driver_waiting_phone(text), public.driver_trip_report(date, date) from public, anon;
grant execute on function public.driver_start(uuid), public.order_start_manual(text, text, text),
  public.driver_waiting(), public.driver_waiting_phone(text), public.driver_trip_report(date, date) to authenticated;
revoke execute on function private.start_trip(text, text, boolean) from public, anon, authenticated;
