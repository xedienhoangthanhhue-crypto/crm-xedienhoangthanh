-- 0066: nhân viên Bán vé tự đối soát đơn do chính mình bán (chủ chốt 13/12/2026, tiền mặt lẫn chuyển khoản).
-- Quầy thu tiền trực tiếp, loa công ty báo tiền về nên biết khách nào đã trả.
-- Đổi / sửa tiền sau khi đã đối soát vẫn chỉ Giám đốc, Kế toán (có MFA + lý do).

-- Quyền RIÊNG (không cấp finance.reconcile vì quyền đó còn mở báo cáo lương / bù giờ của người khác)
-- permissions:begin
insert into public.permissions (key, module_key, name, sensitive) values
  ('finance.reconcile_own', 'tai_chinh', 'Đối soát đơn do mình bán', false)
on conflict (key) do nothing;
-- permissions:end
insert into public.role_permissions (role_key, perm_key) values ('ban_ve', 'finance.reconcile_own'), ('giam_doc', 'finance.reconcile_own')
on conflict do nothing;

-- Trigger orders_guard: bản 0050, chỉ đổi nhánh reconciled (cho phép khi reconcile_order đặt cờ app.reconcile)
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
  elsif coalesce(current_setting('app.reconcile', true), '') = '1' then null;   -- chỉ reconcile_order đặt cờ này: giữ reconciled mới
  else new.reconciled := old.reconciled; end if;
  return new;
end $function$;

create or replace function public.reconcile_order(p_code text) returns void
language plpgsql security definer set search_path = '' as $$
declare o public.orders%rowtype; r text := public.my_role()::text;
begin
  if not (private.has_perm('finance.reconcile') or private.has_perm('finance.reconcile_own')) then
    raise exception 'Không đủ quyền đối soát' using errcode = '42501';
  end if;
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));
  select * into o from public.orders where code = p_code for update;
  if not found then raise exception 'Không tìm thấy đơn %', p_code; end if;
  if r not in ('giam_doc', 'ke_toan') and o.created_by is distinct from public.my_staff_id() then
    raise exception 'Đơn % không phải do bạn bán, chỉ đối soát được đơn của mình', p_code;
  end if;
  if o.status = 'Hủy' then raise exception 'Đơn % đã hủy, không đối soát được', p_code; end if;
  if not o.paid then raise exception 'Đơn % chưa thu tiền, không đối soát được', p_code; end if;
  if o.ot_waive_status = 'cho_duyet' then raise exception 'Đơn % còn chờ duyệt miễn bù giờ', p_code; end if;
  if o.overtime_amount > 0 and o.ot_received_at is null then raise exception 'Đơn % lái xe chưa nộp tiền bù giờ', p_code; end if;
  if o.reconciled then raise exception 'Đơn % đã đối soát rồi', p_code; end if;
  perform set_config('app.reconcile', '1', true);
  update public.orders set reconciled = true where code = p_code;
  perform set_config('app.reconcile', '', true);
  if not (select reconciled from public.orders where code = p_code) then
    raise exception 'Không đối soát được đơn %', p_code using errcode = '42501';
  end if;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), r, 'orders', p_code, 'RECONCILE', jsonb_build_object('amount', o.amount));
end $$;

create or replace function public.reconcile_day(p_day date default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  d0 timestamptz := ((coalesce(p_day, (now() at time zone 'Asia/Ho_Chi_Minh')::date))::timestamp at time zone 'Asia/Ho_Chi_Minh');
  o record; done int := 0; skipped int := 0;
  r text := public.my_role()::text;
begin
  if not (private.has_perm('finance.reconcile') or private.has_perm('finance.reconcile_own')) then
    raise exception 'Không đủ quyền đối soát' using errcode = '42501';
  end if;
  for o in select code, paid, ot_waive_status, overtime_amount, ot_received_at, created_by from public.orders
            where created_at >= d0 and created_at < d0 + interval '1 day' and status <> 'Hủy' and not reconciled
            order by created_at loop
    if o.paid and o.ot_waive_status is distinct from 'cho_duyet' and (o.overtime_amount = 0 or o.ot_received_at is not null)
       and (r in ('giam_doc', 'ke_toan') or o.created_by is not distinct from public.my_staff_id()) then
      perform public.reconcile_order(o.code);
      done := done + 1;
    else
      skipped := skipped + 1;
    end if;
  end loop;
  return jsonb_build_object('done', done, 'skipped', skipped);
end $$;
