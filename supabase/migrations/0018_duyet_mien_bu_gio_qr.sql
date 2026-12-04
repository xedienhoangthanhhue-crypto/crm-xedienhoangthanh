-- M07 đợt B: chống gian lận bù giờ (duyệt miễn bởi người thứ hai) + mã QR cho khách tự kiểm tra.
--  * Quầy tự miễn tối đa app_settings.waive_limit_counter (50.000đ, chủ chốt) kèm lý do; điều hành / giám đốc miễn thẳng.
--  * Quầy miễn trên mức đó: chuyến vẫn Hoàn tất, bù giờ TẠM THU ĐỦ (ot_waive_status='cho_duyet') cho tới khi người có
--    quyền dispatch.overtime_waive duyệt / từ chối. Người đề nghị không tự duyệt. Chuyến chờ duyệt hiện đỏ ở bảng tin và
--    được `unresolved_trips` đếm để M09 chặn chốt ca.
--  * orders.public_token: khách quét QR trên vé xem trang công khai (public_trip_status) — không có tên, SĐT, lái xe.

alter table public.orders
  add column if not exists public_token uuid not null default gen_random_uuid(),
  add column if not exists ot_waive_status text check (ot_waive_status in ('cho_duyet', 'da_duyet', 'tu_choi')),
  add column if not exists ot_waive_amount int,
  add column if not exists ot_waive_reason text,
  add column if not exists ot_waive_by text,
  add column if not exists ot_waive_decided_by text,
  add column if not exists ot_waive_decided_at timestamptz;
create unique index if not exists orders_public_token_key on public.orders (public_token);
create index if not exists orders_waive_pending_idx on public.orders (ot_waive_status) where ot_waive_status = 'cho_duyet';

insert into public.app_settings (key, value) values ('waive_limit_counter', '50000') on conflict (key) do nothing;
-- Số khiếu nại in trên vé: nhập qua màn Cài đặt (M13), KHÔNG viết cứng trong code (AGENTS 10).
insert into public.app_settings (key, value) values ('complaint_phone', '') on conflict (key) do nothing;

-- Các cột duyệt miễn + token: chỉ hàm hệ thống ghi được (lái xe / quầy ghi thẳng bị trả về giá trị cũ)
create or replace function private.orders_dropoff_guard() returns trigger
language plpgsql as $$
begin
  if tg_op = 'UPDATE' then new.public_token := old.public_token; end if;
  if coalesce(current_setting('app.queue_sys', true), '') = '1' then return new; end if;
  if tg_op = 'INSERT' then
    new.dropoff_at := null; new.public_token := gen_random_uuid();
    new.ot_waive_status := null; new.ot_waive_amount := null; new.ot_waive_reason := null;
    new.ot_waive_by := null; new.ot_waive_decided_by := null; new.ot_waive_decided_at := null;
  else
    new.dropoff_at := old.dropoff_at;
    new.ot_waive_status := old.ot_waive_status; new.ot_waive_amount := old.ot_waive_amount;
    new.ot_waive_reason := old.ot_waive_reason; new.ot_waive_by := old.ot_waive_by;
    new.ot_waive_decided_by := old.ot_waive_decided_by; new.ot_waive_decided_at := old.ot_waive_decided_at;
  end if;
  return new;
end $$;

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

  new.amount := (old.amount - old.overtime_amount) + new.overtime_amount;

  if (done and new.overtime_amount > 0) or (not done and sys and new.overtime_amount < old.overtime_amount) then new.reconciled := false;
  else new.reconciled := old.reconciled; end if;
  return new;
end $$;

create or replace function public.trip_preview(p_code text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  o public.orders%rowtype; r public.routes%rowtype; endt timestamptz;
  used int := 0; otmin int := 0; maxot int := 0; odd boolean := false; why text := '';
  today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  if not (private.has_perm('dispatch.complete') or private.has_perm('ticket.view')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  select * into o from public.orders where code = p_code;
  if not found then raise exception 'Không tìm thấy đơn %', p_code; end if;
  select * into r from public.routes where code = o.route_code;
  endt := least(now(), greatest(coalesce(o.dropoff_at, now()), coalesce(o.started_at, now())));
  if r.duration_min is not null and r.duration_min > 0 and o.started_at is not null then
    used  := ceil(extract(epoch from endt - o.started_at) / 60)::int;
    otmin := greatest(0, used - r.duration_min);
    maxot := private.ot_max(r.price, r.duration_min, otmin, o.vehicles_needed);
  end if;
  if maxot > 0 and o.dropoff_at is null then
    if (o.started_at at time zone 'Asia/Ho_Chi_Minh')::date < today then
      odd := true; why := 'Đơn từ ngày ' || to_char(o.started_at at time zone 'Asia/Ho_Chi_Minh', 'DD/MM/YYYY');
    elsif otmin > 180 then
      odd := true; why := 'Quá giờ bất thường (hơn 3 tiếng)';
    end if;
  end if;
  return jsonb_build_object('status', o.status, 'planned', r.duration_min, 'used', used, 'overtime_min', otmin,
                            'max_amount', maxot, 'suggest', case when odd then 0 else maxot end,
                            'odd', odd, 'warn', why, 'vehicles', o.vehicles_needed,
                            'grace_min', private.ot_grace(), 'waive_limit', coalesce(nullif((select value from public.app_settings where key = 'waive_limit_counter'), '')::int, 50000), 'allowance_min', least(private.ot_allowance(), otmin),
                            'counted_min', greatest(0, otmin - private.ot_allowance()), 'dropoff_at', o.dropoff_at,
                            'per_min', case when r.duration_min > 0 then round(r.price::numeric / r.duration_min) else null end,
                            'can_waive', private.has_perm('dispatch.overtime_waive'));
end $$;

create or replace function public.complete_trip(p_code text, p_overtime int default null, p_reason text default null)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  hhmm  text := to_char(now() at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI');
  o     public.orders%rowtype;
  r     public.routes%rowtype;
  endt  timestamptz;
  used  int := 0; otmin int := 0; maxot int := 0; chosen int; odd boolean := false;
  car   text;
  commission int := 0;
  res   public.orders%rowtype;
  lim int; pend boolean := false; wamt int := 0; saved int;
begin
  perform private.assert_perm('dispatch.complete');
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));
  select * into o from public.orders where code = p_code for update;
  if not found then raise exception 'Không tìm thấy đơn %', p_code; end if;
  if o.status <> 'Đang chạy' then raise exception 'Đơn % không còn ở trạng thái Đang chạy', p_code; end if;

  select * into r from public.routes where code = o.route_code;
  -- giờ trả = giờ lái xe gửi ảnh (máy chủ ghi); chưa có ảnh thì tính đến bây giờ
  endt := least(now(), greatest(coalesce(o.dropoff_at, now()), coalesce(o.started_at, now())));
  if r.duration_min is not null and r.duration_min > 0 and o.started_at is not null then
    used  := ceil(extract(epoch from endt - o.started_at) / 60)::int;
    otmin := greatest(0, used - r.duration_min);
    maxot := private.ot_max(r.price, r.duration_min, otmin, o.vehicles_needed);
    odd := maxot > 0 and o.dropoff_at is null
           and ((o.started_at at time zone 'Asia/Ho_Chi_Minh')::date < today or otmin > 180);
  end if;

  chosen := least(greatest(coalesce(p_overtime, maxot), 0), maxot);   -- quầy nhập quá trần → máy chủ kẹp
  wamt := maxot - chosen;
  if chosen < maxot then
    if length(trim(coalesce(p_reason, ''))) < 3 then raise exception 'Giảm hoặc miễn bù giờ phải ghi lý do'; end if;
    lim := coalesce(nullif((select value from public.app_settings where key = 'waive_limit_counter'), '')::int, 50000);
    if private.has_perm('dispatch.overtime_waive') or (odd and chosen = 0) or wamt <= lim then
      null;                         -- điều hành / giám đốc, đơn quên bấm, hoặc quầy miễn nhỏ trong mức cho phép
    else
      pend := true;                 -- vượt mức quầy tự miễn: tạm thu đủ, chờ NGƯỜI THỨ HAI duyệt
    end if;
  end if;
  saved := case when pend then maxot else chosen end;

  if coalesce(o.ctv_code, '') <> '' then
    select o.vehicles_needed * coalesce(commission_per_car, 0) into commission from public.staff where code = o.ctv_code;
  end if;

  perform set_config('app.queue_sys', '1', true);
  foreach car in array coalesce(string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ','), '{}') loop
    continue when car = '';
    if not exists (select 1 from public.orders x
                    where x.code <> p_code and x.status = 'Đang chạy'
                      and car = any (string_to_array(replace(coalesce(x.vehicle_codes, ''), ' ', ''), ',')))
       and not exists (select 1 from public.driver_status q
                        where q.car_code = car and q.state in ('toi_luot', 'dang_chay') and q.order_code <> p_code) then
      update public.vehicles set status = 'Sẵn sàng', location = 'Đang về bãi · xe về ' || hhmm, updated_at = now()
       where code = car and status = 'Đang chạy';
    end if;
  end loop;
  update public.driver_status
     set state = 'nghi', order_code = null, assigned_at = null,
         trips = trips + case when state = 'dang_chay' then 1 else 0 end
   where order_code = p_code and state in ('toi_luot', 'dang_chay');

  update public.orders
     set status = 'Hoàn tất', ended_at = endt, overtime_min = otmin, overtime_amount = saved,
         amount = (amount - overtime_amount) + saved,
         reconciled = case when saved > 0 then false else reconciled end,
         ctv_commission = commission,
         ot_waive_status = case when pend then 'cho_duyet' end,
         ot_waive_amount = case when pend then wamt end,
         ot_waive_reason = case when pend then trim(p_reason) end,
         ot_waive_by = case when pend then public.my_code() end
   where code = p_code;
  perform set_config('app.queue_sys', '0', true);

  if chosen < maxot then
    insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
    values (public.my_code(), public.my_role()::text, 'orders', p_code, 'WAIVE_OT',
            jsonb_build_object('max', maxot, 'charged', saved, 'requested_charge', chosen, 'pending', pend, 'reason', trim(p_reason)));
  end if;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'orders', p_code, 'TRIP_DONE',
          jsonb_build_object('overtime_min', otmin, 'max', maxot, 'charged', saved, 'pending', pend,
                             'started_at', o.started_at, 'dropoff_at', o.dropoff_at, 'ended_at', endt));

  select * into res from public.orders where code = p_code;
  return jsonb_build_object('code', p_code, 'overtime_min', res.overtime_min, 'overtime_amount', res.overtime_amount,
                            'amount', res.amount, 'max_amount', maxot, 'pending_approval', pend, 'waive_amount', case when pend then wamt else 0 end);
end $$;

create or replace function public.trip_feed(p_day date default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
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
             o.guests, o.vehicles_needed as vehicles, o.status, o.started_at, o.dropoff_at, o.ended_at,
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
end $$;

-- ---------- duyệt / từ chối đề nghị miễn ----------
create or replace function public.overtime_waive_decide(p_code text, p_approve boolean, p_note text default null)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare o public.orders%rowtype; me text := public.my_code(); newamt int;
begin
  perform private.assert_perm('dispatch.overtime_waive');
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));
  select * into o from public.orders where code = p_code for update;
  if not found then raise exception 'Không tìm thấy đơn %', p_code; end if;
  if o.ot_waive_status is distinct from 'cho_duyet' then raise exception 'Đơn % không có đề nghị miễn đang chờ duyệt', p_code; end if;
  if o.ot_waive_by = me then raise exception 'Người đề nghị không tự duyệt cho chính mình'; end if;
  if o.reconciled then raise exception 'Đơn % đã đối soát, báo kế toán xử lý', p_code; end if;
  if not p_approve and length(trim(coalesce(p_note, ''))) < 3 then raise exception 'Từ chối phải ghi lý do'; end if;

  perform set_config('app.queue_sys', '1', true);
  if p_approve then
    newamt := greatest(0, o.overtime_amount - coalesce(o.ot_waive_amount, 0));
    update public.orders set overtime_amount = newamt, amount = (amount - overtime_amount) + newamt,
           ot_waive_status = 'da_duyet', ot_waive_decided_by = me, ot_waive_decided_at = now()
     where code = p_code;
  else
    update public.orders set ot_waive_status = 'tu_choi', ot_waive_decided_by = me, ot_waive_decided_at = now()
     where code = p_code;
  end if;
  perform set_config('app.queue_sys', '0', true);
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (me, public.my_role()::text, 'orders', p_code, 'WAIVE_DECIDE',
          jsonb_build_object('approve', p_approve, 'amount', o.ot_waive_amount, 'requested_by', o.ot_waive_by,
                             'note', nullif(trim(coalesce(p_note, '')), '')));
  return jsonb_build_object('code', p_code, 'approved', p_approve);
end $$;

-- ---------- danh sách chờ duyệt (người có quyền duyệt) ----------
create or replace function public.waive_pending() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.has_perm('dispatch.overtime_waive') then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
        'code', o.code, 'route_name', r.name, 'cars', o.vehicle_codes, 'guests', o.guests,
        'started_at', o.started_at, 'dropoff_at', o.dropoff_at, 'ended_at', o.ended_at,
        'overtime_min', o.overtime_min, 'owed', o.overtime_amount, 'waive_amount', o.ot_waive_amount,
        'reason', o.ot_waive_reason, 'by', (select s.full_name from public.staff s where s.code = o.ot_waive_by),
        'mine', o.ot_waive_by = public.my_code(),
        'drivers', (select string_agg(s.full_name, ', ' order by s.code) from public.staff s
                     where s.code = any (string_to_array(replace(coalesce(o.driver_codes, ''), ' ', ''), ',')))
      ) order by o.ended_at)
      from public.orders o join public.routes r on r.code = o.route_code
     where o.ot_waive_status = 'cho_duyet'), '[]'::jsonb);
end $$;

-- ---------- M09 gọi trước khi chốt ca: còn chuyến chờ duyệt thì không chốt ----------
create or replace function public.unresolved_trips(p_day date default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare d date := coalesce(p_day, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
begin
  if not (private.has_perm('finance.reconcile') or private.has_perm('dispatch.overtime_waive')
          or private.has_perm('finance.mark_paid')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  return jsonb_build_object('day', d,
    'waive_pending', (select count(*) from public.orders
                       where ot_waive_status = 'cho_duyet' and (ended_at at time zone 'Asia/Ho_Chi_Minh')::date <= d),
    'running', (select count(*) from public.orders where status = 'Đang chạy'));
end $$;

-- ---------- trang công khai cho khách quét QR: không có tên, SĐT, lái xe ----------
create or replace function public.public_trip_status(p_token uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare o public.orders%rowtype; r public.routes%rowtype;
begin
  select * into o from public.orders where public_token = p_token;
  if not found then return null; end if;
  select * into r from public.routes where code = o.route_code;
  return jsonb_build_object(
    'code', o.code, 'route_name', r.name, 'planned', r.duration_min, 'guests', o.guests, 'vehicles', o.vehicles_needed,
    'status', o.status, 'started_at', o.started_at, 'dropoff_at', o.dropoff_at, 'ended_at', o.ended_at,
    'overtime_min', o.overtime_min, 'overtime_charged', o.overtime_amount,
    'overtime_max', private.ot_max(r.price, r.duration_min, o.overtime_min, o.vehicles_needed),
    'waive_status', o.ot_waive_status, 'ticket_amount', o.amount - o.overtime_amount,
    'complaint_phone', coalesce((select value from public.app_settings where key = 'complaint_phone'), ''));
end $$;

revoke execute on function public.overtime_waive_decide(text, boolean, text), public.waive_pending(),
  public.unresolved_trips(date), public.complete_trip(text, int, text), public.trip_preview(text),
  public.trip_feed(date), public.public_trip_status(uuid) from public, anon;
grant execute on function public.overtime_waive_decide(text, boolean, text), public.waive_pending(),
  public.unresolved_trips(date), public.complete_trip(text, int, text), public.trip_preview(text),
  public.trip_feed(date) to authenticated;
grant execute on function public.public_trip_status(uuid) to anon, authenticated;
