-- Đổi gói / đổi số khách cho đơn CHƯA CHẠY (status 'Chờ điều xe').
--  * Tiền do máy chủ tính lại (giá gói × số xe). Tăng tiền: quầy thu thêm ngay. Giảm tiền (hoàn khách): chỉ người có ticket.cancel (Giám đốc).
--  * Mọi chênh lệch ghi vào order_adjustments để M09 đối soát / hoàn tiền; audit trong change_log.
--  * Đổi số xe khi đã giao lái xe: lái xe về lại ĐÚNG vị trí cũ trong hàng, máy chủ giao lại.

-- permissions:begin
insert into public.permissions (key, module_key, name, sensitive) values
  ('ticket.change', 'ban_ve', 'Đổi gói / số khách đơn chưa chạy (cần lý do)', false)
on conflict (key) do nothing;
-- permissions:end
insert into public.role_permissions (role_key, perm_key) values
  ('giam_doc', 'ticket.change'), ('ban_ve', 'ticket.change'), ('dieu_hanh', 'ticket.change')
on conflict do nothing;

create table if not exists public.order_adjustments (
  id          bigint generated always as identity primary key,
  order_code  text not null references public.orders (code),
  at          timestamptz not null default now(),
  by_code     text,
  kind        text not null check (kind in ('thu_them', 'hoan')),
  amount      int  not null check (amount > 0),
  old_amount  int  not null check (old_amount >= 0),
  new_amount  int  not null check (new_amount >= 0),
  method      text check (method in ('Tiền mặt', 'Chuyển khoản QR')),
  reason      text not null check (length(btrim(reason)) >= 3),
  settled     boolean not null default false,
  settled_at  timestamptz,
  settled_by  text
);
create index if not exists order_adjustments_order_idx on public.order_adjustments (order_code);
alter table public.order_adjustments enable row level security;
drop policy if exists order_adjustments_read on public.order_adjustments;
create policy order_adjustments_read on public.order_adjustments for select to authenticated
  using (private.has_perm('ticket.view') or private.has_perm('finance.reconcile'));
revoke all on public.order_adjustments from anon;
revoke insert, update, delete on public.order_adjustments from authenticated;
grant select on public.order_adjustments to authenticated;

-- orders_guard: cho phép đổi route/số xe/tiền CHỈ khi hàm order_change bật cờ app.order_change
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
  chg   boolean := coalesce(current_setting('app.order_change', true), '') = '1';
  v_end timestamptz;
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
    select price, duration_min into p, d from routes where code = old.route_code;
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
      then old.vehicles_needed * coalesce((select commission_per_car from staff where code = old.ctv_code), 0)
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
           notice = 'Đơn ' || p_code || ' đổi số xe — bạn quay lại đúng vị trí cũ trong hàng, hệ thống sẽ giao lại.', notice_at = now()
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
  if release then perform public.queue_dispatch(); end if;
  return jsonb_build_object('code', p_code, 'old_amount', o.amount, 'new_amount', new_amount, 'delta', delta,
                            'vehicles', new_veh, 'reassigned', release);
end $$;

revoke execute on function public.order_change(text, text, int, text, text) from public, anon;
grant execute on function public.order_change(text, text, int, text, text) to authenticated;
