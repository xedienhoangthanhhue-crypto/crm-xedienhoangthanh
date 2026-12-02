-- =====================================================================
-- HÀNG LƯỢT LÁI XE (thay cho điểm danh lượt trên nhóm Zalo)
-- 1 hàng chung tại Điện Thái Hòa cho 2 tổ (Thái Hòa / Thế Miếu).
-- Leader: NS-23 Hồ Hữu Lâm, NS-18 Mai Xuân An. Chạy 1 lần, sau file 08.
-- =====================================================================

-- ---------- Leader + mã nhân viên của người đang đăng nhập ----------
alter table staff add column if not exists is_leader boolean not null default false;
update staff set is_leader = true where code in ('NS-23', 'NS-18');
grant select (is_leader) on staff to authenticated;

create or replace function my_code() returns text
language sql stable security definer set search_path = public as $$
  select code from staff where id = my_staff_id()
$$;
create or replace function is_leader() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select is_leader from staff where id = my_staff_id()), false)
$$;
-- Người được sắp xếp hàng lượt: giám đốc, điều hành, quầy vé, leader
create or replace function is_queue_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(my_role() in ('giam_doc','dieu_hanh','ban_ve'), false) or is_leader()
$$;

-- Leader / điều hành được chia tổ cho lái xe (chỉ cột team)
create or replace function set_staff_team(p_code text, p_team text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not (is_queue_admin()) then raise exception 'Không có quyền chia tổ'; end if;
  update staff set team = nullif(p_team, '') where code = p_code and role = 'lai_xe';
end $$;
grant execute on function set_staff_team(text, text) to authenticated;

-- ---------- Trạng thái lái xe trong ngày ----------
create table if not exists driver_status (
  day          date not null default (now() at time zone 'Asia/Ho_Chi_Minh')::date,
  staff_code   text not null,
  car_code     text,                     -- xe nhận hôm nay
  state        text not null default 'nghi'
               check (state in ('nghi','cho','toi_luot','dang_chay','tam_nghi','tan_ca')),
  queued_at    timestamptz,              -- giờ điểm danh lượt (MÁY CHỦ) → thứ tự hàng
  order_code   text,                     -- đơn đang giao cho người này
  assigned_at  timestamptz,              -- lúc tới lượt
  trips        int not null default 0,   -- số chuyến trong ngày
  updated_at   timestamptz not null default now(),
  primary key (day, staff_code)
);

-- Thứ tự hàng luôn theo giờ máy chủ; lái xe không tự chen lên được
create or replace function driver_status_fill() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.updated_at := now();
  -- Các hàm hệ thống (giao khách / chuyển lượt) tự đặt thứ tự, không can thiệp
  if current_setting('app.queue_sys', true) = '1' then return new; end if;
  if tg_op = 'INSERT' then
    if not is_queue_admin() then
      new.staff_code := my_code();
      new.day := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
    end if;
    if new.state = 'cho' then new.queued_at := clock_timestamp(); end if;
    return new;
  end if;
  if new.state = 'cho' and old.state is distinct from 'cho' then
    new.queued_at := clock_timestamp();           -- vào hàng = xếp cuối
  elsif new.queued_at is distinct from old.queued_at and not is_queue_admin() then
    new.queued_at := clock_timestamp();           -- lái xe tự "nhường lượt" = xuống cuối
  end if;
  if not is_queue_admin() then new.trips := greatest(new.trips, old.trips); end if;
  return new;
end $$;
drop trigger if exists driver_status_fill_trg on driver_status;
create trigger driver_status_fill_trg before insert or update on driver_status
  for each row execute function driver_status_fill();

alter table driver_status enable row level security;
drop policy if exists ds_read on driver_status;
create policy ds_read on driver_status for select to authenticated using (my_role() is not null);
drop policy if exists ds_insert on driver_status;
create policy ds_insert on driver_status for insert to authenticated
  with check (is_queue_admin() or staff_code = my_code());
drop policy if exists ds_update on driver_status;
create policy ds_update on driver_status for update to authenticated
  using (is_queue_admin() or staff_code = my_code())
  with check (is_queue_admin() or staff_code = my_code());
drop policy if exists ds_delete on driver_status;
create policy ds_delete on driver_status for delete to authenticated using (my_role() = 'giam_doc');
grant select, insert, update, delete on driver_status to authenticated;

do $$ begin
  alter publication supabase_realtime add table driver_status;
exception when duplicate_object then null; end $$;

-- ---------- Đơn: ghi lái xe phụ trách; lái xe xem/cập nhật chuyến của mình ----------
alter table orders add column if not exists driver_codes text;   -- "NS-23, NS-18"

drop policy if exists read_orders on orders;
create policy read_orders on orders for select using (
  my_role() in ('giam_doc','dieu_hanh','ke_toan','ban_ve','kinh_doanh')
  or driver_id = my_staff_id()
  or (my_role() = 'lai_xe' and (driver_codes like '%' || my_code() || '%' or status = 'Chờ điều xe'))
  or (my_role() = 'ctv' and ctv_code = (select code from staff where id = my_staff_id()))
);
drop policy if exists upd_orders on orders;
create policy upd_orders on orders for update using (
  my_role() in ('giam_doc','dieu_hanh','ban_ve','ke_toan')
  or driver_id = my_staff_id()
  or (my_role() = 'lai_xe' and driver_codes like '%' || my_code() || '%')
);

-- ---------- Siết quyền xe: lái xe chỉ được SỬA trạng thái, không thêm/xóa xe ----------
drop policy if exists write_vehicles on vehicles;
create policy write_vehicles on vehicles for all
  using (my_role() in ('giam_doc','dieu_hanh','ky_thuat'))
  with check (my_role() in ('giam_doc','dieu_hanh','ky_thuat'));
drop policy if exists upd_vehicles_lai_xe on vehicles;
create policy upd_vehicles_lai_xe on vehicles for update
  using (my_role() = 'lai_xe') with check (my_role() = 'lai_xe');

-- ---------- Tự giao khách cho người đứng đầu hàng ----------
-- Gọi sau mỗi lần bán vé và mỗi lần có người vào hàng. Đơn nhiều xe lấy nhiều người đầu hàng.
create or replace function queue_dispatch() returns int
language plpgsql security definer set search_path = public as $$
declare
  o record; heads text[]; cars text[]; n int; assigned int := 0;
  d date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  if my_role() is null then raise exception 'Không có quyền'; end if;
  perform set_config('app.queue_sys', '1', true);
  for o in
    select code, vehicles_needed from orders
    where status = 'Chờ điều xe' and driver_codes is null and created_at > now() - interval '1 day'
    order by created_at
    for update skip locked
  loop
    n := greatest(1, coalesce(o.vehicles_needed, 1));
    select array_agg(q.staff_code order by q.queued_at), array_agg(q.car_code order by q.queued_at)
      into heads, cars
      from (select staff_code, car_code, queued_at from driver_status
            where day = d and state = 'cho' and car_code is not null
            order by queued_at limit n for update skip locked) q;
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

-- Chuyển lượt (người tới lượt vắng mặt / tự nhường): đưa đơn cho người kế tiếp, người này xuống cuối hàng
create or replace function queue_pass(p_staff text) returns void
language plpgsql security definer set search_path = public as $$
declare d date := (now() at time zone 'Asia/Ho_Chi_Minh')::date; oc text;
begin
  if not (is_queue_admin() or p_staff = my_code()) then raise exception 'Không có quyền'; end if;
  select order_code into oc from driver_status where day = d and staff_code = p_staff and state = 'toi_luot';
  if oc is null then return; end if;
  perform set_config('app.queue_sys', '1', true);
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
