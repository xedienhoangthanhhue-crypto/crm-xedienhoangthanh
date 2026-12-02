-- 19. ĐỢT 3 SỬA LỖI RÀ SOÁT (28/11/2026)
--  (#7)  queue_dispatch chạy TUẦN TỰ (khóa chung) → không nhảy cóc đơn khi 2 quầy bán cùng lúc
--  (#7)  queue_pass: đoàn nhiều xe đã có xe khác đón khách → người nhường rút khỏi đơn (đơn không kẹt tên)
--  (#8)  Máy chủ chặn 1 xe bị giao cho 2 đơn đang chạy (2 quầy bấm cùng lúc)
--  (#8)  Đoàn nhiều xe: xe CUỐI CÙNG trả khách thì máy chủ tự hoàn tất đơn (2 lái xe bấm cùng giây không kẹt)
--  (#12) Phiếu chi: số lượng / đơn giá âm bị đưa về 0
-- Chạy 1 lần trong Supabase → SQL Editor → Run. Chạy lại nhiều lần cũng không sao.

-- ---------- #7a ----------
create or replace function queue_dispatch() returns int
language plpgsql security definer set search_path = public as $$
declare
  o record; heads text[]; cars text[]; n int; assigned int := 0;
  d date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  if my_role() is null then raise exception 'Không có quyền'; end if;
  perform pg_advisory_xact_lock(hashtext('queue_dispatch'));   -- mỗi lúc chỉ 1 lần giao khách
  perform set_config('app.queue_sys', '1', true);
  for o in
    select code, vehicles_needed from orders
    where status = 'Chờ điều xe' and driver_codes is null and created_at > now() - interval '1 day'
    order by created_at
    for update
  loop
    n := greatest(1, coalesce(o.vehicles_needed, 1));
    select array_agg(q.staff_code order by q.queued_at), array_agg(q.car_code order by q.queued_at)
      into heads, cars
      from (select staff_code, car_code, queued_at from driver_status
            where day = d and state = 'cho' and car_code is not null
            order by queued_at limit n for update) q;
    if heads is null or array_length(heads, 1) < n then exit; end if;
    update driver_status set state = 'toi_luot', order_code = o.code, assigned_at = now()
      where day = d and staff_code = any(heads);
    update orders set driver_codes = array_to_string(heads, ', '), vehicle_codes = array_to_string(cars, ', ')
      where code = o.code;
    assigned := assigned + 1;
  end loop;
  perform set_config('app.queue_sys', '0', true);
  return assigned;
end $$;
grant execute on function queue_dispatch() to authenticated;

-- ---------- #7b ----------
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
    -- đoàn đã có xe khác đón khách: người nhường rút khỏi đơn, đơn chạy với các xe còn lại
    update orders set
      driver_codes  = nullif(array_to_string(array_remove(string_to_array(replace(coalesce(driver_codes, ''), ' ', ''), ','), p_staff), ', '), ''),
      vehicle_codes = nullif(array_to_string(array_remove(string_to_array(replace(coalesce(vehicle_codes, ''), ' ', ''), ','), mycar), ', '), '')
      where code = oc;
    update driver_status set state = 'cho', order_code = null, assigned_at = null, queued_at = clock_timestamp()
      where day = d and staff_code = p_staff;
    perform set_config('app.queue_sys', '0', true);
    return;
  end if;
  -- các xe khác cùng đoàn trở lại hàng, GIỮ NGUYÊN vị trí cũ
  update driver_status set state = 'cho', order_code = null, assigned_at = null
    where day = d and order_code = oc and state = 'toi_luot' and staff_code <> p_staff;
  update driver_status set state = 'cho', order_code = null, assigned_at = null, queued_at = clock_timestamp()
    where day = d and staff_code = p_staff;
  update orders set driver_codes = null, vehicle_codes = null where code = oc and status = 'Chờ điều xe';
  perform set_config('app.queue_sys', '0', true);
  perform queue_dispatch();
end $$;
grant execute on function queue_pass(text) to authenticated;

-- ---------- #8a: 1 xe không chạy 2 đơn cùng lúc ----------
create or replace function orders_car_check() returns trigger
language plpgsql security definer set search_path = public as $$
declare c text;
begin
  if new.status is distinct from 'Đang chạy' or coalesce(new.vehicle_codes, '') = '' then return new; end if;
  if tg_op = 'UPDATE' and old.status = 'Đang chạy' and old.vehicle_codes is not distinct from new.vehicle_codes then return new; end if;
  foreach c in array string_to_array(replace(new.vehicle_codes, ' ', ''), ',') loop
    continue when c = '';
    perform pg_advisory_xact_lock(hashtext('car:' || c));
    if exists (select 1 from orders o
               where o.code <> new.code and o.status = 'Đang chạy' and o.created_at > now() - interval '1 day'
                 and c = any(string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ','))) then
      raise exception 'Xe % đang chạy đơn khác (vừa được giao), chọn xe khác', c;
    end if;
  end loop;
  return new;
end $$;
drop trigger if exists orders_car_check_trg on orders;
create trigger orders_car_check_trg before insert or update on orders
  for each row execute function orders_car_check();

-- ---------- #8b: xe cuối cùng của đoàn trả khách → máy chủ tự hoàn tất đơn ----------
create or replace function driver_status_after() returns trigger
language plpgsql security definer set search_path = public as $$
declare oc text := old.order_code;
begin
  if old.state = 'dang_chay' and new.state is distinct from 'dang_chay' and oc is not null then
    perform pg_advisory_xact_lock(hashtext('order:' || oc));   -- 2 lái xe bấm cùng lúc: xếp hàng từng người
    if not exists (select 1 from driver_status
                   where day = old.day and order_code = oc and state in ('toi_luot', 'dang_chay')
                     and staff_code <> old.staff_code) then
      update orders set status = 'Hoàn tất' where code = oc and status = 'Đang chạy';
    end if;
  end if;
  return null;
end $$;
drop trigger if exists driver_status_after_trg on driver_status;
create trigger driver_status_after_trg after update on driver_status
  for each row execute function driver_status_after();

-- ---------- #12: phiếu chi không âm ----------
create or replace function expenses_fill() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    new.at := now();
    new.day := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
    new.created_by := my_code();
  else
    new.at := old.at; new.day := old.day; new.created_by := old.created_by; new.code := old.code;
  end if;
  -- số lượng / đơn giá âm → 0 (không tạo được phiếu chi âm làm đẹp lợi nhuận)
  new.items := coalesce((select jsonb_agg(i
      || jsonb_build_object('qty',   greatest(0, coalesce((i->>'qty')::numeric, 0)),
                            'price', greatest(0, coalesce((i->>'price')::numeric, 0))))
      from jsonb_array_elements(new.items) i), '[]'::jsonb);
  new.total := coalesce((select sum(round(coalesce((i->>'qty')::numeric, 0) * coalesce((i->>'price')::numeric, 0)))
                         from jsonb_array_elements(new.items) i), 0);
  return new;
end $$;
