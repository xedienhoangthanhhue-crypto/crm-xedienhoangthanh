-- 20. SỬA THEO BẢN RÀ SOÁT LẦN 2 (Antigravity, 28/11/2026)
--  (1) Luật chặn trùng xe chạy SAU luật khóa tiền (không lách được bằng cách đổi mã đơn); sắp xếp xe trước khi khóa
--      (không kẹt chéo), chặn 1 đơn ghi 2 lần cùng 1 xe, xét cả đơn đặt từ hôm trước đang chạy
--  (2) Quầy bấm XE VỀ không còn bị mất bù giờ: luật tự hoàn tất đoàn chỉ chạy khi LÁI XE trả khách
--  (3) Lái xe không né bù giờ (giờ bắt đầu luôn do máy chủ ghi; không nhảy thẳng "chờ" → "hoàn tất"),
--      không sửa mã xe / mã lái xe / điểm đón / ghi chú; ảnh trả khách chỉ được THÊM, không xóa
--  (6) Tan ca rồi quay lại: nếu xe đã có người khác nhận thì phải nhận xe lại
--  (7) Nhường lượt khi đoàn đã chạy: không đụng đơn đã xong; người cuối rời đơn thì đơn tự hoàn tất
--  (12) Tổ trưởng thao tác trên CHÍNH mình cũng theo luật như lái xe (số chuyến, xe, giờ xếp hàng)
--  (13) Khách dọc đường: chặn khi đã tan ca, xe bảo trì/ngừng, gói đã tắt
--  (+)  Hàm nối ảnh trả khách order_add_dropoff_photo
-- Chạy 1 lần trong Supabase → SQL Editor → Run. Chạy lại nhiều lần cũng không sao.

-- ---------- (1) ----------
create or replace function orders_car_check() returns trigger
language plpgsql security definer set search_path = public as $$
declare c text; cars text[];
begin
  if new.status is distinct from 'Đang chạy' or coalesce(new.vehicle_codes, '') = '' then return new; end if;
  if tg_op = 'UPDATE' and old.status = 'Đang chạy' and old.vehicle_codes is not distinct from new.vehicle_codes then return new; end if;
  cars := array(select x from unnest(string_to_array(replace(new.vehicle_codes, ' ', ''), ',')) x where x <> '');
  if array_length(cars, 1) <> (select count(distinct x) from unnest(cars) x) then
    raise exception 'Một đơn không được ghi 2 lần cùng một xe';
  end if;
  -- khóa theo thứ tự cố định → 2 quầy chọn ngược thứ tự cũng không kẹt chéo
  foreach c in array array(select x from unnest(cars) x order by x) loop
    perform pg_advisory_xact_lock(hashtext('car:' || c));
    if exists (select 1 from orders o
               where o.code <> (case when tg_op = 'UPDATE' then old.code else new.code end)
                 and o.status = 'Đang chạy'
                 and coalesce(o.started_at, o.created_at) > now() - interval '1 day'
                 and c = any(string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ','))) then
      raise exception 'Xe % đang chạy đơn khác (vừa được giao), chọn xe khác', c;
    end if;
  end loop;
  return new;
end $$;
drop trigger if exists orders_car_check_trg on orders;
drop trigger if exists orders_zz_car_check_trg on orders;
-- tên bắt đầu "orders_zz" → chạy SAU orders_guard_trg (Postgres chạy trigger theo thứ tự tên)
create trigger orders_zz_car_check_trg before insert or update on orders
  for each row execute function orders_car_check();

-- ---------- (3) + (2 phần đơn) ----------
create or replace function orders_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  r     text := my_role()::text;
  sys   boolean := coalesce(current_setting('app.queue_sys', true), '') = '1';
  p     int;
  d     int;
  otmin int;
  maxot int;
  done  boolean;
begin
  if r is null then return new; end if;              -- chạy tay trong SQL Editor / hệ thống

  if tg_op = 'INSERT' then
    select price into p from routes where code = new.route_code;
    if p is null then raise exception 'Gói % không có trong bảng giá', new.route_code; end if;
    new.vehicles_needed := greatest(1, coalesce(new.vehicles_needed, 1));
    new.amount          := p * new.vehicles_needed;
    new.overtime_min    := 0;
    new.overtime_amount := 0;
    new.ctv_commission  := 0;
    new.reconciled      := false;
    new.created_at      := now();
    new.created_by      := my_staff_id();
    if new.started_at is not null or new.status = 'Đang chạy' then new.started_at := now(); end if;
    return new;
  end if;

  if r in ('giam_doc', 'ke_toan') then return new; end if;

  -- Cột gốc
  new.code := old.code;  new.created_at := old.created_at;  new.created_by := old.created_by;
  new.route_code := old.route_code;  new.vehicles_needed := old.vehicles_needed;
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
    new.ended_at := now();
    select price, duration_min into p, d from routes where code = old.route_code;
    if d is not null and d > 0 and new.started_at is not null then
      otmin := greatest(0, ceil(extract(epoch from now() - new.started_at) / 60)::int - d);
      maxot := (ceil(p::numeric / d * otmin * old.vehicles_needed / 1000) * 1000)::int;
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
      then old.vehicles_needed * coalesce((select commission_per_car from staff where code = old.ctv_code), 0)
      else 0 end;
  else
    new.overtime_min := old.overtime_min;  new.overtime_amount := old.overtime_amount;
    new.ended_at := old.ended_at;          new.ctv_commission := old.ctv_commission;
  end if;

  new.amount := (old.amount - old.overtime_amount) + new.overtime_amount;

  if done and new.overtime_amount > 0 then new.reconciled := false;
  else new.reconciled := old.reconciled; end if;
  return new;
end $$;

-- ---------- (2) tự hoàn tất đoàn: CHỈ khi lái xe trả khách (quầy bấm XE VỀ tự lo phần đơn) ----------
create or replace function driver_status_after() returns trigger
language plpgsql security definer set search_path = public as $$
declare oc text := old.order_code;
begin
  if my_role() = 'lai_xe' and old.state = 'dang_chay' and new.state is distinct from 'dang_chay' and oc is not null then
    perform pg_advisory_xact_lock(hashtext('order:' || oc));
    if not exists (select 1 from driver_status
                   where day = old.day and order_code = oc and state in ('toi_luot', 'dang_chay')
                     and staff_code <> old.staff_code) then
      update orders set status = 'Hoàn tất' where code = oc and status = 'Đang chạy';
    end if;
  end if;
  return null;
end $$;

-- ---------- (6) + (12) hàng lượt ----------
create or replace function driver_status_fill() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  adm  boolean;
  self boolean;
  d    date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  new.updated_at := now();
  if coalesce(current_setting('app.queue_sys', true), '') = '1' then return new; end if;
  adm := is_queue_admin();

  if tg_op = 'INSERT' then
    self := new.staff_code = my_code() or new.staff_code is null;
    if not adm or self then
      new.staff_code := coalesce(case when adm then new.staff_code end, my_code());
      new.day := d;
      if new.state not in ('nghi', 'cho', 'tam_nghi', 'tan_ca') then new.state := 'nghi'; end if;
      new.order_code := null;  new.assigned_at := null;  new.trips := 0;
      if new.car_code is not null and exists (select 1 from driver_status
           where day = d and car_code = new.car_code and staff_code <> new.staff_code and state <> 'tan_ca') then
        raise exception 'Xe % đang do lái xe khác giữ hôm nay', new.car_code;
      end if;
    end if;
    if new.state = 'cho' then new.queued_at := clock_timestamp(); end if;
    return new;
  end if;

  self := old.staff_code = my_code();
  if not adm or self then      -- lái xe, hoặc tổ trưởng sửa CHÍNH dòng của mình
    new.day := old.day;  new.staff_code := old.staff_code;  new.assigned_at := old.assigned_at;
    if old.state = 'toi_luot' and new.state not in ('toi_luot', 'dang_chay') then new.state := old.state; end if;
    if new.state = 'toi_luot' and old.state <> 'toi_luot' then new.state := old.state; end if;
    if new.state = 'dang_chay' and old.state not in ('toi_luot', 'dang_chay') then new.state := old.state; end if;
    if old.state = 'dang_chay' and new.state not in ('dang_chay', 'nghi', 'cho') then new.state := old.state; end if;
    if new.state in ('toi_luot', 'dang_chay') then new.order_code := old.order_code; else new.order_code := null; end if;
    new.trips := old.trips + case when old.state = 'dang_chay' and new.state in ('nghi', 'cho') then 1 else 0 end;
    if new.car_code is distinct from old.car_code then
      if old.state in ('toi_luot', 'dang_chay') then
        new.car_code := old.car_code;
      elsif new.car_code is not null and exists (select 1 from driver_status
           where day = old.day and car_code = new.car_code and staff_code <> old.staff_code and state <> 'tan_ca') then
        raise exception 'Xe % đang do lái xe khác giữ hôm nay', new.car_code;
      end if;
    end if;
    -- tan ca rồi quay lại: xe đã có người khác nhận → phải nhận xe lại
    if old.state = 'tan_ca' and new.state <> 'tan_ca' and new.car_code is not null and exists (
         select 1 from driver_status where day = old.day and car_code = new.car_code
           and staff_code <> old.staff_code and state <> 'tan_ca') then
      new.car_code := null;
      if new.state = 'cho' then new.state := 'nghi'; end if;
    end if;
    -- giờ xếp hàng luôn là giờ máy chủ
    if new.state = 'cho' and old.state is distinct from 'cho' then new.queued_at := clock_timestamp();
    elsif new.queued_at is distinct from old.queued_at then new.queued_at := clock_timestamp(); end if;
    return new;
  end if;

  -- quầy / điều hành / tổ trưởng sắp xếp người khác
  if new.state = 'cho' and old.state is distinct from 'cho' then new.queued_at := clock_timestamp(); end if;
  return new;
end $$;

-- ---------- (7) nhường lượt ----------
create or replace function queue_pass(p_staff text) returns void
language plpgsql security definer set search_path = public as $$
declare d date := (now() at time zone 'Asia/Ho_Chi_Minh')::date; oc text; mycar text; st text;
begin
  if not (is_queue_admin() or p_staff = my_code()) then raise exception 'Không có quyền'; end if;
  perform pg_advisory_xact_lock(hashtext('queue_dispatch'));
  select order_code, car_code into oc, mycar from driver_status where day = d and staff_code = p_staff and state = 'toi_luot';
  if oc is null then return; end if;
  select status into st from orders where code = oc;
  perform set_config('app.queue_sys', '1', true);
  if st is distinct from 'Chờ điều xe' then
    if st = 'Đang chạy' then
      -- đoàn đã có xe khác đón khách: người nhường rút khỏi đơn
      update orders set
        driver_codes  = nullif(array_to_string(array_remove(string_to_array(replace(coalesce(driver_codes, ''), ' ', ''), ','), p_staff), ', '), ''),
        vehicle_codes = nullif(array_to_string(array_remove(string_to_array(replace(coalesce(vehicle_codes, ''), ' ', ''), ','), mycar), ', '), '')
        where code = oc;
    end if;
    update driver_status set state = 'cho', order_code = null, assigned_at = null, queued_at = clock_timestamp()
      where day = d and staff_code = p_staff;
    -- không còn xe nào của đoàn đang chạy → đơn tự hoàn tất
    if st = 'Đang chạy' and not exists (select 1 from driver_status where day = d and order_code = oc and state in ('toi_luot', 'dang_chay')) then
      perform set_config('app.queue_sys', '0', true);
      update orders set status = 'Hoàn tất' where code = oc and status = 'Đang chạy';
    end if;
    perform set_config('app.queue_sys', '0', true);
    perform queue_dispatch();
    return;
  end if;
  update driver_status set state = 'cho', order_code = null, assigned_at = null
    where day = d and order_code = oc and state = 'toi_luot' and staff_code <> p_staff;
  update driver_status set state = 'cho', order_code = null, assigned_at = null, queued_at = clock_timestamp()
    where day = d and staff_code = p_staff;
  update orders set driver_codes = null, vehicle_codes = null where code = oc and status = 'Chờ điều xe';
  perform set_config('app.queue_sys', '0', true);
  perform queue_dispatch();
end $$;
grant execute on function queue_pass(text) to authenticated;

-- ---------- (13) khách dọc đường ----------
create or replace function road_order_create(p_guests int, p_route text, p_note text)
returns text
language plpgsql security definer set search_path = public as $$
declare
  d      date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  me     text := my_code();
  ds     driver_status%rowtype;
  v_price int;
  v_code text;
begin
  if me is null or my_role() <> 'lai_xe' then
    raise exception 'Chỉ lái xe mới báo được khách dọc đường';
  end if;
  select * into ds from driver_status where day = d and staff_code = me for update;
  if not found or ds.car_code is null then
    raise exception 'Bạn chưa nhận xe hôm nay';
  end if;
  if ds.state in ('dang_chay', 'toi_luot') then
    raise exception 'Bạn đang có khách (tới lượt / đang chạy), xong chuyến mới nhận khách dọc đường';
  end if;
  if ds.state = 'tan_ca' then raise exception 'Bạn đã tan ca'; end if;
  if exists (select 1 from vehicles where code = ds.car_code and status in ('Bảo trì', 'Ngừng')) then
    raise exception 'Xe % đang bảo trì / ngừng chạy', ds.car_code;
  end if;
  select price into v_price from routes where code = p_route and active;
  if v_price is null then raise exception 'Gói không có trong bảng giá'; end if;

  v_code := 'HD-' || to_char(now() at time zone 'Asia/Ho_Chi_Minh', 'YYMMDD-HH24MISS')
            || lpad(floor(random() * 1000)::int::text, 3, '0');

  insert into orders (code, created_by, customer_name, customer_phone, source, route_code, guests,
                      vehicles_needed, pickup, amount, payment_method, paid, status, reconciled,
                      vehicle_codes, started_at, driver_codes, driver_id)
  values (v_code, my_staff_id(), 'Khách dọc đường', '', 'Khách dọc đường', p_route,
          greatest(1, least(7, coalesce(p_guests, 1))), 1,
          'Dọc đường' || case when coalesce(trim(p_note), '') <> '' then ': ' || trim(p_note) else '' end,
          v_price, 'Tiền mặt (lái xe thu)', false, 'Đang chạy', false,
          ds.car_code, now(), me, my_staff_id());

  perform set_config('app.road_auto', '1', true);
  insert into driver_events (staff_code, kind, car_code, data, status, order_code)
  values (me, 'doc_duong', ds.car_code,
          jsonb_build_object('guests', p_guests, 'route', p_route, 'note', p_note, 'tu_dong', true),
          'da_duyet', v_code);
  perform set_config('app.road_auto', '', true);

  perform set_config('app.queue_sys', '1', true);
  update driver_status set state = 'dang_chay', order_code = v_code where day = d and staff_code = me;
  update vehicles set status = 'Đang chạy', location = 'Đang chạy tuyến (' || v_code || ')', updated_at = now()
    where code = ds.car_code;
  perform set_config('app.queue_sys', '0', true);
  return v_code;
end $$;
grant execute on function road_order_create(int, text, text) to authenticated;

-- ---------- (+) nối ảnh trả khách ----------
create or replace function order_add_dropoff_photo(p_code text, p_path text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if my_role() is null then raise exception 'Cần đăng nhập'; end if;
  if p_path !~ '^[A-Za-z0-9._/-]{5,200}$' then raise exception 'Đường dẫn ảnh không hợp lệ'; end if;
  if not exists (select 1 from orders where code = p_code
                   and (my_in_codes(driver_codes) or driver_id = my_staff_id() or is_queue_admin())) then
    raise exception 'Đơn này không phải của bạn';
  end if;
  perform pg_advisory_xact_lock(hashtext('photo:' || p_code));
  update orders set dropoff_photos = concat_ws(',', nullif(dropoff_photos, ''), p_path) where code = p_code;
end $$;
grant execute on function order_add_dropoff_photo(text, text) to authenticated;
