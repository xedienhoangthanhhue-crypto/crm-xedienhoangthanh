-- 18. ĐỢT 2 SỬA LỖI RÀ SOÁT (27/11/2026): siết quyền lái xe / quầy
--  (#5) Lái xe chỉ đọc đơn CỦA MÌNH (so khớp đúng mã, không còn LIKE); không đọc SĐT khách đơn đang chờ
--       → số đơn đang chờ lấy qua hàm queue_waiting_count()
--       Bảng khách hàng chỉ văn phòng/quầy đọc; nhật ký cũ (audit_logs) máy chủ tự ghi người làm
--       Lái xe / quầy chỉ đổi trạng thái, pin, vị trí, tài xế của xe; lái xe không đụng xe người khác đang giữ
--  (#3) Hàng lượt: lái xe không tự sửa số chuyến, không tự nhảy "tới lượt / đang chạy", không tự gán đơn,
--       không chiếm xe người khác đang giữ trong ngày
-- Chạy 1 lần trong Supabase → SQL Editor → Run. Chạy lại nhiều lần cũng không sao.

-- ---------- #5a: đơn ----------
create or replace function my_in_codes(p text) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(my_code() = any(string_to_array(replace(coalesce(p, ''), ' ', ''), ',')), false)
$$;

drop policy if exists read_orders on orders;
create policy read_orders on orders for select using (
  my_role() in ('giam_doc','dieu_hanh','ke_toan','ban_ve','kinh_doanh')
  or driver_id = my_staff_id()
  or (my_role() = 'lai_xe' and my_in_codes(driver_codes))
  or (my_role() = 'ctv' and ctv_code = my_code())
);
drop policy if exists upd_orders on orders;
create policy upd_orders on orders for update using (
  my_role() in ('giam_doc','dieu_hanh','ban_ve','ke_toan')
  or driver_id = my_staff_id()
  or (my_role() = 'lai_xe' and my_in_codes(driver_codes))
);

-- Lái xe cần biết "có khách đang chờ không" (chế độ đông khách) mà không cần xem đơn
create or replace function queue_waiting_count() returns int
language sql stable security definer set search_path = public as $$
  select case when my_role() is null then 0 else
    (select count(*)::int from orders
      where status = 'Chờ điều xe' and driver_codes is null and created_at > now() - interval '1 day') end
$$;
grant execute on function queue_waiting_count() to authenticated;

-- ---------- #5b: bảng khách hàng ----------
drop policy if exists read_customers on customers;
create policy read_customers on customers for select
  using (my_role() in ('giam_doc','dieu_hanh','ke_toan','ban_ve','kinh_doanh'));

-- ---------- #5c: nhật ký cũ: máy chủ tự ghi người làm + giờ ----------
create or replace function audit_fill() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if my_role() is not null then
    new.actor_id := my_staff_id();
    new.at := now();
  end if;
  return new;
end $$;
drop trigger if exists audit_fill_trg on audit_logs;
create trigger audit_fill_trg before insert on audit_logs for each row execute function audit_fill();

-- ---------- #5d: xe ----------
create or replace function vehicles_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare r text := my_role()::text; d date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  if r is null or r in ('giam_doc', 'dieu_hanh', 'ky_thuat') then return new; end if;
  if coalesce(current_setting('app.queue_sys', true), '') = '1' then return new; end if;
  -- lái xe / quầy: chỉ đổi trạng thái, pin, vị trí, tài xế
  new.code := old.code;  new.plate := old.plate;  new.seats := old.seats;
  new.note := old.note;  new.next_maint := old.next_maint;  new.driver_id := old.driver_id;
  new.updated_at := now();
  -- lái xe không được đụng xe người khác đang giữ hôm nay (bỏ qua lặng lẽ, không báo lỗi)
  if r = 'lai_xe' and exists (select 1 from driver_status
       where day = d and car_code = old.code and staff_code <> my_code() and state <> 'tan_ca') then
    return null;
  end if;
  return new;
end $$;
drop trigger if exists vehicles_guard_trg on vehicles;
create trigger vehicles_guard_trg before update on vehicles for each row execute function vehicles_guard();

-- ---------- #3: hàng lượt ----------
create or replace function driver_status_fill() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  adm boolean;
  d   date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  new.updated_at := now();
  -- Các hàm hệ thống (giao khách / chuyển lượt / khách dọc đường) tự đặt, không can thiệp
  if coalesce(current_setting('app.queue_sys', true), '') = '1' then return new; end if;
  adm := is_queue_admin();

  if tg_op = 'INSERT' then
    if not adm then
      new.staff_code := my_code();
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

  if not adm then
    new.day := old.day;  new.staff_code := old.staff_code;  new.assigned_at := old.assigned_at;
    -- chỉ cho các bước hợp lệ: tới lượt → đón khách; đang chạy → trả khách (nghỉ / vào hàng)
    if old.state = 'toi_luot' and new.state not in ('toi_luot', 'dang_chay') then new.state := old.state; end if;
    if new.state = 'toi_luot' and old.state <> 'toi_luot' then new.state := old.state; end if;
    if new.state = 'dang_chay' and old.state not in ('toi_luot', 'dang_chay') then new.state := old.state; end if;
    if old.state = 'dang_chay' and new.state not in ('dang_chay', 'nghi', 'cho') then new.state := old.state; end if;
    -- đơn đang làm: không tự gán
    if new.state in ('toi_luot', 'dang_chay') then new.order_code := old.order_code; else new.order_code := null; end if;
    -- số chuyến: máy chủ tự +1 khi vừa trả khách
    new.trips := old.trips + case when old.state = 'dang_chay' and new.state in ('nghi', 'cho') then 1 else 0 end;
    -- xe: không đổi khi đang có khách; không lấy xe người khác đang giữ
    if new.car_code is distinct from old.car_code then
      if old.state in ('toi_luot', 'dang_chay') then
        new.car_code := old.car_code;
      elsif new.car_code is not null and exists (select 1 from driver_status
           where day = old.day and car_code = new.car_code and staff_code <> old.staff_code and state <> 'tan_ca') then
        raise exception 'Xe % đang do lái xe khác giữ hôm nay', new.car_code;
      end if;
    end if;
  end if;

  if new.state = 'cho' and old.state is distinct from 'cho' then
    new.queued_at := clock_timestamp();           -- vào hàng = xếp cuối
  elsif new.queued_at is distinct from old.queued_at and not adm then
    new.queued_at := clock_timestamp();           -- lái xe tự "nhường lượt" = xuống cuối
  end if;
  return new;
end $$;

-- road_order_create: bật cờ hệ thống khi cập nhật hàng lượt + xe (sau khi siết quyền ở trên)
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

  perform set_config('app.queue_sys', '1', true);
  update driver_status set state = 'dang_chay', order_code = v_code where day = d and staff_code = me;
  update vehicles set status = 'Đang chạy', location = 'Đang chạy tuyến (' || v_code || ')', updated_at = now()
    where code = ds.car_code;
  perform set_config('app.queue_sys', '0', true);
  return v_code;
end $$;
grant execute on function road_order_create(int, text, text) to authenticated;
