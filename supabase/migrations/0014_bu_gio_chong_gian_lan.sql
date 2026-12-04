-- M07 đợt A: chống gian lận bù giờ.
--  1) Giờ trả khách = giờ MÁY CHỦ ghi lúc lái xe gửi ảnh (orders.dropoff_at). Quầy bấm XE VỀ trễ không làm giảm tiền.
--  2) Ngưỡng miễn tự động (app_settings.overtime_grace_min, mặc định 10 phút): quá ≤ ngưỡng thì không tính tiền.
--  3) Bảng tin chuyến (trip_feed) cho cả điều hành, 2 quầy; thống kê miễn theo người (waive_stats).
-- Ngưỡng 10 phút là quyết định của chủ (04/12/2026) — nới so với legacy 16–20, ghi vào SO_GHI_THAY_DOI.

alter table public.orders add column if not exists dropoff_at timestamptz;

-- ---------- ngưỡng miễn + trần bù giờ (một nơi duy nhất, mọi hàm gọi chung) ----------
create or replace function private.ot_grace() returns int
language sql stable security definer set search_path = '' as $$
  select coalesce(nullif((select value from public.app_settings where key = 'overtime_grace_min'), '')::int, 10)
$$;

create or replace function private.ot_max(p_price int, p_dur int, p_otmin int, p_veh int) returns int
language sql stable security definer set search_path = '' as $$
  select case when p_dur is null or p_dur <= 0 or p_otmin <= private.ot_grace() then 0
              else (ceil(p_price::numeric / p_dur * p_otmin * p_veh / 1000) * 1000)::int end
$$;
revoke execute on function private.ot_grace(), private.ot_max(int, int, int, int) from public, anon, authenticated;

-- ---------- dropoff_at: chỉ máy chủ (hàm gắn ảnh) được ghi ----------
create or replace function private.orders_dropoff_guard() returns trigger
language plpgsql as $$
begin
  if coalesce(current_setting('app.queue_sys', true), '') = '1' then return new; end if;
  if tg_op = 'INSERT' then new.dropoff_at := null; else new.dropoff_at := old.dropoff_at; end if;
  return new;
end $$;
drop trigger if exists orders_zzz_dropoff_guard_trg on public.orders;
create trigger orders_zzz_dropoff_guard_trg before insert or update on public.orders
  for each row execute function private.orders_dropoff_guard();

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
  perform set_config('app.queue_sys', '1', true);        -- cho phép ghi dropoff_at (giờ máy chủ)
  update orders set dropoff_photos = concat_ws(',', nullif(dropoff_photos, ''), p_path),
                    dropoff_at = case when status = 'Đang chạy' then now() else dropoff_at end
   where code = p_code;
  perform set_config('app.queue_sys', '0', true);
end $$;

-- ---------- orders_guard: ngưỡng miễn + giờ trả do hàm hệ thống đặt ----------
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
    new.overtime_min := old.overtime_min;  new.overtime_amount := old.overtime_amount;
    new.ended_at := old.ended_at;          new.ctv_commission := old.ctv_commission;
  end if;

  new.amount := (old.amount - old.overtime_amount) + new.overtime_amount;

  if done and new.overtime_amount > 0 then new.reconciled := false;
  else new.reconciled := old.reconciled; end if;
  return new;
end $$;

-- ---------- trip_preview ----------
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
                            'grace_min', private.ot_grace(), 'dropoff_at', o.dropoff_at,
                            'per_min', case when r.duration_min > 0 then round(r.price::numeric / r.duration_min) else null end,
                            'can_waive', private.has_perm('dispatch.overtime_waive'));
end $$;

-- ---------- complete_trip: XE VỀ (tính giờ theo ảnh trả khách của lái xe) ----------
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
  if chosen < maxot then
    if length(trim(coalesce(p_reason, ''))) < 3 then raise exception 'Giảm hoặc miễn bù giờ phải ghi lý do'; end if;
    if not (odd and chosen = 0) then perform private.assert_perm('dispatch.overtime_waive'); end if;
  end if;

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
     set status = 'Hoàn tất', ended_at = endt, overtime_min = otmin, overtime_amount = chosen,
         amount = (amount - overtime_amount) + chosen,
         reconciled = case when chosen > 0 then false else reconciled end,
         ctv_commission = commission
   where code = p_code;
  perform set_config('app.queue_sys', '0', true);

  if chosen < maxot then
    insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
    values (public.my_code(), public.my_role()::text, 'orders', p_code, 'WAIVE_OT',
            jsonb_build_object('max', maxot, 'charged', chosen, 'reason', trim(p_reason)));
  end if;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'orders', p_code, 'TRIP_DONE',
          jsonb_build_object('overtime_min', otmin, 'max', maxot, 'charged', chosen,
                             'started_at', o.started_at, 'dropoff_at', o.dropoff_at, 'ended_at', endt));

  select * into res from public.orders where code = p_code;
  return jsonb_build_object('code', p_code, 'overtime_min', res.overtime_min, 'overtime_amount', res.overtime_amount,
                            'amount', res.amount, 'max_amount', maxot);
end $$;

-- ---------- overtime_report: trần theo ngưỡng miễn ----------
create or replace function public.overtime_report(p_day date default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare d date := coalesce(p_day, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
begin
  if not (private.has_perm('dispatch.assign') or private.has_perm('dispatch.complete')
          or private.has_perm('ticket.view') or private.has_perm('finance.reconcile')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  return jsonb_build_object('day', d, 'rows', coalesce((
    select jsonb_agg(jsonb_build_object(
        'code', o.code, 'route_name', r.name, 'cars', o.vehicle_codes, 'guests', o.guests, 'vehicles', o.vehicles_needed,
        'counter', o.counter, 'ended_at', o.ended_at, 'overtime_min', o.overtime_min, 'charged', o.overtime_amount,
        'max', private.ot_max(r.price, r.duration_min, o.overtime_min, o.vehicles_needed),
        'by', (select s.full_name from public.change_log l join public.staff s on s.code = l.actor
                where l.tbl = 'orders' and l.row_key = o.code and l.op = 'TRIP_DONE' order by l.id desc limit 1),
        'reason', (select l.new_data ->> 'reason' from public.change_log l
                    where l.tbl = 'orders' and l.row_key = o.code and l.op = 'WAIVE_OT' order by l.id desc limit 1),
        'reconciled', o.reconciled
      ) order by o.ended_at)
      from public.orders o join public.routes r on r.code = o.route_code
     where o.status = 'Hoàn tất' and o.overtime_min > 0
       and (o.ended_at at time zone 'Asia/Ho_Chi_Minh')::date = d), '[]'::jsonb));
end $$;

-- ---------- trip_feed: bảng tin chuyến (thay nhóm Zalo): ai cũng thấy giờ đón, giờ trả, kết quả bù giờ ----------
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
             o.overtime_min, o.overtime_amount as charged,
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

-- ---------- waive_stats: thống kê miễn bù giờ theo người (giám đốc / điều hành / kế toán xem) ----------
create or replace function public.waive_stats(p_from date default null, p_to date default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  e date := coalesce(p_to, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
  f date;
begin
  if not private.has_perm('report.view') then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  f := coalesce(p_from, e - 6);
  return jsonb_build_object('from', f, 'to', e,
    'counters', coalesce((
      select jsonb_agg(jsonb_build_object('code', code, 'name', name, 'trips', trips, 'over', over_n,
                                          'waived', waived_n, 'waived_amount', waived_amt, 'charged', charged_sum)
                       order by waived_amt desc, trips desc)
        from (
          select s.code, s.full_name as name, count(*)::int as trips,
                 count(*) filter (where q.mx > 0)::int as over_n,
                 count(*) filter (where q.charged < q.mx)::int as waived_n,
                 coalesce(sum(q.mx - q.charged) filter (where q.charged < q.mx), 0)::int as waived_amt,
                 coalesce(sum(q.charged), 0)::int as charged_sum
            from (select l.actor, o.overtime_amount as charged,
                         private.ot_max(r.price, r.duration_min, o.overtime_min, o.vehicles_needed) as mx
                    from public.change_log l
                    join public.orders o on o.code = l.row_key
                    join public.routes r on r.code = o.route_code
                   where l.tbl = 'orders' and l.op = 'TRIP_DONE'
                     and (o.ended_at at time zone 'Asia/Ho_Chi_Minh')::date between f and e) q
            join public.staff s on s.code = q.actor
           group by s.code, s.full_name) c), '[]'::jsonb),
    'drivers', coalesce((
      select jsonb_agg(jsonb_build_object('code', code, 'name', name, 'trips', trips, 'over', over_n,
                                          'waived', waived_n, 'waived_amount', waived_amt, 'charged', charged_sum)
                       order by waived_amt desc, trips desc)
        from (
          select s.code, s.full_name as name, count(*)::int as trips,
                 count(*) filter (where q.mx > 0)::int as over_n,
                 count(*) filter (where q.charged < q.mx)::int as waived_n,
                 coalesce(sum(q.mx - q.charged) filter (where q.charged < q.mx), 0)::int as waived_amt,
                 coalesce(sum(q.charged), 0)::int as charged_sum
            from (select dc, o.overtime_amount as charged,
                         private.ot_max(r.price, r.duration_min, o.overtime_min, o.vehicles_needed) as mx
                    from public.orders o
                    join public.routes r on r.code = o.route_code
                    cross join lateral unnest(string_to_array(replace(coalesce(o.driver_codes, ''), ' ', ''), ',')) dc
                   where o.status = 'Hoàn tất' and dc <> ''
                     and (o.ended_at at time zone 'Asia/Ho_Chi_Minh')::date between f and e) q
            join public.staff s on s.code = q.dc
           group by s.code, s.full_name) d), '[]'::jsonb));
end $$;

revoke execute on function public.trip_preview(text), public.complete_trip(text, int, text), public.overtime_report(date),
  public.trip_feed(date), public.waive_stats(date, date) from public, anon;
grant execute on function public.trip_preview(text), public.complete_trip(text, int, text), public.overtime_report(date),
  public.trip_feed(date), public.waive_stats(date, date) to authenticated;
