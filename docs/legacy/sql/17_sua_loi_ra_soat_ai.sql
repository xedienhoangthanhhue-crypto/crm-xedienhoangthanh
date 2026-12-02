-- 17. SỬA LỖI THEO BẢN RÀ SOÁT (27/11/2026)
--  (#1)  Khách dọc đường tự tạo vé bị trigger ép về "chờ duyệt" → quầy thấy chuông, có thể duyệt ra đơn TRÙNG
--  (#11) road_order_create: chặn khi lái xe đang "tới lượt"; mã đơn thêm 3 số ngẫu nhiên
--  (#2)  orders_guard: vá thêm (không gỡ cờ đối soát, không hủy/mở lại đơn đã xong, lái xe không hủy đơn,
--        lái xe không được miễn bù giờ, giờ bắt đầu chạy do máy chủ ghi, lái xe không sửa thông tin khách)
-- Chạy 1 lần trong Supabase → SQL Editor → Run. Chạy lại nhiều lần cũng không sao.

-- ---------- #1 ----------
create or replace function driver_events_fill() returns trigger
language plpgsql security definer set search_path = public as $$
declare auto boolean := coalesce(current_setting('app.road_auto', true), '') = '1';
begin
  if tg_op = 'INSERT' then
    new.at := now();
    new.day := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
    if not is_queue_admin() then new.staff_code := my_code(); end if;
    if new.kind = 'doc_duong' then
      -- vé tự tạo bởi road_order_create (cờ chỉ máy chủ đặt được) → đã có đơn, không chờ duyệt
      if auto then new.status := 'da_duyet'; else new.status := 'cho_duyet'; new.order_code := null; end if;
    elsif new.kind in ('doi_xe','lam_thay') then new.status := 'cho_xac_nhan';
    else new.status := null; end if;
    new.handled_by := null; new.handled_at := null;
  else
    if not is_queue_admin() then
      new.status := old.status; new.order_code := old.order_code;
      new.handled_by := old.handled_by; new.handled_at := old.handled_at;
    elsif new.status is distinct from old.status then
      new.handled_by := my_code(); new.handled_at := now();
    end if;
    new.at := old.at; new.day := old.day; new.staff_code := old.staff_code; new.kind := old.kind;
  end if;
  return new;
end $$;

-- dọn bản ghi đã lỡ bị ép "chờ duyệt" dù đã có vé
update driver_events set status = 'da_duyet'
  where kind = 'doc_duong' and status = 'cho_duyet' and data ->> 'tu_dong' = 'true';

-- ---------- #11 ----------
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
  select price into v_price from routes where code = p_route;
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

  update driver_status set state = 'dang_chay', order_code = v_code where day = d and staff_code = me;
  update vehicles set status = 'Đang chạy', location = 'Đang chạy tuyến (' || v_code || ')', updated_at = now()
    where code = ds.car_code;
  return v_code;
end $$;
grant execute on function road_order_create(int, text, text) to authenticated;

-- ---------- #2 ----------
create or replace function orders_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  r     text := my_role()::text;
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
    if new.started_at is not null then new.started_at := now(); end if;
    return new;
  end if;

  if r in ('giam_doc', 'ke_toan') then return new; end if;

  -- Cột gốc
  new.code := old.code;  new.created_at := old.created_at;  new.created_by := old.created_by;
  new.route_code := old.route_code;  new.vehicles_needed := old.vehicles_needed;
  new.ctv_code := old.ctv_code;  new.source := old.source;
  -- Giờ bắt đầu chạy: máy chủ ghi, không sửa lại được
  if old.started_at is not null then new.started_at := old.started_at;
  elsif new.started_at is not null then new.started_at := now(); end if;
  -- Lái xe không sửa thông tin khách / hóa đơn
  if r = 'lai_xe' then
    new.customer_name := old.customer_name;  new.customer_phone := old.customer_phone;  new.guests := old.guests;
    new.invoice_company := old.invoice_company;  new.invoice_tax_code := old.invoice_tax_code;
    new.invoice_address := old.invoice_address;  new.invoice_phone := old.invoice_phone;
  end if;

  -- Trạng thái: đơn đã Hoàn tất / Hủy thì không mở lại, không đổi; lái xe không được hủy đơn
  if old.status in ('Hoàn tất', 'Hủy') then new.status := old.status; end if;
  if new.status = 'Hủy' and r = 'lai_xe' then new.status := old.status; end if;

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
    if d is not null and d > 0 and old.started_at is not null then
      otmin := greatest(0, ceil(extract(epoch from now() - old.started_at) / 60)::int - d);
      maxot := (ceil(p::numeric / d * otmin * old.vehicles_needed / 1000) * 1000)::int;
    else
      otmin := 0; maxot := 0;
    end if;
    if r = 'lai_xe' then
      -- lái xe báo trả khách: tính đủ bù giờ, lái xe không tự miễn được (quầy/Giám đốc miễn sau nếu cần)
      new.overtime_min := otmin;  new.overtime_amount := maxot;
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

  -- Đối soát: chỉ Giám đốc/Kế toán đổi được; tự bỏ "đã đối soát" khi phát sinh thêm bù giờ
  if done and new.overtime_amount > 0 then new.reconciled := false;
  else new.reconciled := old.reconciled; end if;
  return new;
end $$;
