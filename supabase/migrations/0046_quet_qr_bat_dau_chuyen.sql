-- Chủ chốt 09/12/2026:
--  * Lái xe QUÉT MÃ QR trên vé để bắt đầu chuyến (thay ảnh vé lúc đón).
--  * Không quét được: quầy bấm "Cho xe chạy" + lý do; hiện ở bảng tin chuyến, ghi nhật ký.
--  * LÁI XE THU tiền bù giờ, kế toán / quầy xác nhận đã nhận; chưa nhận thì chưa đối soát được.
--  * Không còn đường ghi thẳng vào orders / driver_status: mọi thay đổi đi qua hàm máy chủ.

-- ---------- cột mới (0042: cột mới của orders phải cấp quyền đọc) ----------
alter table public.orders
  add column if not exists pickup_scanned_at timestamptz,
  add column if not exists ot_method text check (ot_method in ('Tiền mặt', 'Chuyển khoản QR')),
  add column if not exists ot_collected_at timestamptz,
  add column if not exists ot_collected_by text,
  add column if not exists ot_received_at timestamptz,
  add column if not exists ot_received_by text;
grant select (pickup_scanned_at, ot_method, ot_collected_at, ot_collected_by, ot_received_at, ot_received_by)
  on public.orders to authenticated;

-- bù giờ phát sinh trước ngày đổi quy trình coi như đã thu và đã nộp
update public.orders set ot_method = 'Tiền mặt', ot_collected_at = coalesce(ended_at, now()), ot_received_at = coalesce(ended_at, now())
 where overtime_amount > 0 and ot_received_at is null;

revoke insert, update, delete on public.orders, public.driver_status from authenticated, anon;

-- ---------- bắt đầu chuyến bằng mã trên vé ----------
drop function if exists public.driver_pickup(text);
create or replace function public.driver_pickup(p_token uuid default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me text := public.my_code();
  d  date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  ds public.driver_status%rowtype;
  o  public.orders%rowtype;
  other public.orders%rowtype;
begin
  perform private.assert_perm('queue.self');
  select * into ds from public.driver_status where day = d and staff_code = me;
  if not found or ds.state <> 'toi_luot' or ds.order_code is null then raise exception 'Chưa tới lượt của bạn'; end if;
  perform pg_advisory_xact_lock(hashtext('order:' || ds.order_code));
  select * into ds from public.driver_status where day = d and staff_code = me for update;
  if not found or ds.state <> 'toi_luot' or ds.order_code is null then raise exception 'Chưa tới lượt của bạn'; end if;
  select * into o from public.orders where code = ds.order_code for update;
  if o.status in ('Hủy', 'Hoàn tất') then raise exception 'Đơn % đã %, không chạy được', o.code, lower(o.status); end if;

  if p_token is not null then
    if p_token is distinct from o.public_token then
      select * into other from public.orders where public_token = p_token;
      if found then
        raise exception 'Vé này của đơn % (%), không phải chuyến của bạn (%)', other.code, lower(other.status), o.code;
      end if;
      raise exception 'Mã này không phải vé của công ty';
    end if;
  elsif o.pickup_skip_reason is null then
    raise exception 'Quét mã QR trên vé của khách. Không quét được thì báo quầy bấm "Cho xe chạy"';
  end if;

  perform set_config('app.queue_sys', '1', true);
  update public.orders
     set status = 'Đang chạy', started_at = coalesce(started_at, now()),
         pickup_scanned_at = case when p_token is null then pickup_scanned_at else coalesce(pickup_scanned_at, now()) end
   where code = o.code;
  update public.driver_status set state = 'dang_chay' where day = d and staff_code = me;
  update public.vehicles set status = 'Đang chạy', location = 'Đang chạy tuyến (' || o.code || ')', updated_at = now()
   where code = ds.car_code;
  perform set_config('app.queue_sys', '0', true);
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (me, public.my_role()::text, 'orders', o.code, case when p_token is null then 'PICKUP_NO_SCAN' else 'PICKUP_SCAN' end,
          jsonb_build_object('car', ds.car_code));
  return jsonb_build_object('order_code', o.code);
end $$;

create or replace function public.order_allow_start(p_code text, p_reason text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  o public.orders%rowtype;
  who text;
  why text := btrim(coalesce(p_reason, ''));
begin
  perform private.assert_perm('dispatch.assign');
  if length(why) < 3 or length(why) > 150 then raise exception 'Ghi lý do không quét được vé (3 đến 150 ký tự)'; end if;
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));
  select * into o from public.orders where code = p_code for update;
  if not found then raise exception 'Không tìm thấy đơn %', p_code; end if;
  if o.status <> 'Chờ điều xe' then raise exception 'Đơn % không còn chờ đón khách', p_code; end if;
  if coalesce(o.driver_codes, '') = '' then raise exception 'Đơn % chưa giao lái xe', p_code; end if;
  select full_name into who from public.staff where code = public.my_code();
  perform set_config('app.queue_sys', '1', true);
  update public.orders set pickup_skip_reason = left(why || ' (cho phép: ' || coalesce(who, public.my_code()) || ')', 200)
   where code = p_code;
  perform set_config('app.queue_sys', '0', true);
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'orders', p_code, 'START_NO_SCAN', jsonb_build_object('reason', why));
end $$;

-- giao xe không qua app lái xe: cũng là chạy không quét vé nên bắt buộc lý do
create or replace function public.assign_cars_manual(p_code text, p_cars text[], p_reason text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  r jsonb;
  who text;
  why text := btrim(coalesce(p_reason, ''));
begin
  perform private.assert_perm('dispatch.assign');
  if length(why) < 3 or length(why) > 150 then raise exception 'Ghi lý do không giao qua app lái xe (3 đến 150 ký tự)'; end if;
  r := public.assign_cars(p_code, p_cars);
  select full_name into who from public.staff where code = public.my_code();
  perform set_config('app.queue_sys', '1', true);
  update public.orders set pickup_skip_reason = left(why || ' (cho phép: ' || coalesce(who, public.my_code()) || ')', 200)
   where code = p_code;
  perform set_config('app.queue_sys', '0', true);
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'orders', p_code, 'START_NO_SCAN', jsonb_build_object('reason', why));
  return r;
end $$;
revoke execute on function public.assign_cars(text, text[]) from authenticated, anon, public;

-- ---------- tiền bù giờ: lái xe thu ----------
create or replace function public.driver_ot_due() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.assert_perm('queue.self');
  return jsonb_build_object(
    'rows', coalesce((select jsonb_agg(jsonb_build_object(
        'code', o.code, 'route_name', r.name, 'minutes', o.overtime_min, 'amount', o.overtime_amount,
        'pending_approval', coalesce(o.ot_waive_status = 'cho_duyet', false)) order by o.ended_at)
      from public.orders o join public.routes r on r.code = o.route_code
     where o.status = 'Hoàn tất' and o.overtime_amount > 0 and o.ot_collected_at is null and o.ot_received_at is null
       and public.my_in_codes(o.driver_codes)), '[]'::jsonb),
    -- tài khoản công ty để khách chuyển khoản (cùng thông tin in trên vé)
    'bank', (select jsonb_object_agg(key, value) from public.app_settings where key in ('bank_code', 'bank_acc', 'bank_name')));
end $$;

create or replace function public.driver_collect_overtime(p_code text, p_method text) returns void
language plpgsql security definer set search_path = '' as $$
declare o public.orders%rowtype;
begin
  perform private.assert_perm('queue.self');
  if p_method is null or p_method not in ('Tiền mặt', 'Chuyển khoản QR') then raise exception 'Chọn cách khách trả'; end if;
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));
  select * into o from public.orders where code = p_code for update;
  if not found or not public.my_in_codes(o.driver_codes) then raise exception 'Đây không phải chuyến của bạn'; end if;
  if o.status <> 'Hoàn tất' or o.overtime_amount <= 0 then raise exception 'Chuyến % không có tiền bù giờ', p_code; end if;
  if o.ot_collected_at is not null or o.ot_received_at is not null then raise exception 'Tiền bù giờ của % đã ghi thu rồi', p_code; end if;
  if o.ot_waive_status = 'cho_duyet' then raise exception 'Đơn % đang chờ duyệt miễn bù giờ', p_code; end if;
  perform set_config('app.queue_sys', '1', true);
  update public.orders set ot_method = p_method, ot_collected_at = now(), ot_collected_by = public.my_code() where code = p_code;
  perform set_config('app.queue_sys', '0', true);
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'orders', p_code, 'OT_COLLECT',
          jsonb_build_object('amount', o.overtime_amount, 'method', p_method));
end $$;

create or replace function public.ot_pending() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not (private.has_perm('finance.reconcile') or private.has_perm('finance.mark_paid') or private.has_perm('expense.create')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
      'code', o.code, 'ended_at', o.ended_at, 'minutes', o.overtime_min, 'amount', o.overtime_amount,
      'method', o.ot_method, 'collected_at', o.ot_collected_at,
      'drivers', (select string_agg(s.full_name, ', ' order by s.code) from public.staff s
                   where s.code = any (string_to_array(replace(coalesce(o.driver_codes, ''), ' ', ''), ','))),
      'collector', (select s.full_name from public.staff s where s.code = o.ot_collected_by),
      'pending_approval', coalesce(o.ot_waive_status = 'cho_duyet', false)) order by o.ended_at)
    from public.orders o
   where o.status = 'Hoàn tất' and o.overtime_amount > 0 and o.ot_received_at is null), '[]'::jsonb);
end $$;

create or replace function public.ot_receive(p_code text, p_method text) returns void
language plpgsql security definer set search_path = '' as $$
declare o public.orders%rowtype;
begin
  perform private.assert_perm('finance.mark_paid');
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));
  select * into o from public.orders where code = p_code for update;
  if not found or o.status <> 'Hoàn tất' or o.overtime_amount <= 0 then raise exception 'Đơn % không có tiền bù giờ', p_code; end if;
  if o.ot_received_at is not null then raise exception 'Khoản bù giờ này đã nhận rồi'; end if;
  if o.ot_waive_status = 'cho_duyet' then raise exception 'Đơn % đang chờ duyệt miễn bù giờ', p_code; end if;
  if public.my_in_codes(o.driver_codes) then raise exception 'Người lái chuyến này không tự xác nhận đã nộp'; end if;
  if coalesce(o.ot_method, p_method) is null or coalesce(o.ot_method, p_method) not in ('Tiền mặt', 'Chuyển khoản QR') then
    raise exception 'Chọn cách khách trả';
  end if;
  perform set_config('app.queue_sys', '1', true);
  update public.orders set ot_method = coalesce(ot_method, p_method), ot_received_at = now(), ot_received_by = public.my_code()
   where code = p_code;
  perform set_config('app.queue_sys', '0', true);
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'orders', p_code, 'OT_RECEIVE',
          jsonb_build_object('amount', o.overtime_amount, 'method', coalesce(o.ot_method, p_method)));
end $$;

revoke execute on function public.driver_pickup(uuid), public.order_allow_start(text, text),
  public.assign_cars_manual(text, text[], text), public.driver_ot_due(), public.driver_collect_overtime(text, text),
  public.ot_pending(), public.ot_receive(text, text) from public, anon;
grant execute on function public.driver_pickup(uuid), public.order_allow_start(text, text),
  public.assign_cars_manual(text, text[], text), public.driver_ot_due(), public.driver_collect_overtime(text, text),
  public.ot_pending(), public.ot_receive(text, text) to authenticated;

-- ---------- đối soát: bù giờ lái xe chưa nộp thì chưa khớp ----------
create or replace function public.reconcile_order(p_code text) returns void
language plpgsql security definer set search_path = '' as $$
declare o public.orders%rowtype;
begin
  perform private.assert_perm('finance.reconcile');
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));
  select * into o from public.orders where code = p_code for update;
  if not found then raise exception 'Không tìm thấy đơn %', p_code; end if;
  if o.status = 'Hủy' then raise exception 'Đơn % đã hủy, không đối soát được', p_code; end if;
  if not o.paid then raise exception 'Đơn % chưa thu tiền, không đối soát được', p_code; end if;
  if o.ot_waive_status = 'cho_duyet' then raise exception 'Đơn % còn chờ duyệt miễn bù giờ', p_code; end if;
  if o.overtime_amount > 0 and o.ot_received_at is null then raise exception 'Đơn % lái xe chưa nộp tiền bù giờ', p_code; end if;
  if o.reconciled then raise exception 'Đơn % đã đối soát rồi', p_code; end if;
  update public.orders set reconciled = true where code = p_code;
  if not (select reconciled from public.orders where code = p_code) then
    raise exception 'Chỉ Giám đốc / Kế toán đối soát được' using errcode = '42501';
  end if;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'orders', p_code, 'RECONCILE', jsonb_build_object('amount', o.amount));
end $$;

create or replace function public.reconcile_day(p_day date default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  d0 timestamptz := ((coalesce(p_day, (now() at time zone 'Asia/Ho_Chi_Minh')::date))::timestamp at time zone 'Asia/Ho_Chi_Minh');
  o record; done int := 0; skipped int := 0;
begin
  perform private.assert_perm('finance.reconcile');
  for o in select code, paid, ot_waive_status, overtime_amount, ot_received_at from public.orders
            where created_at >= d0 and created_at < d0 + interval '1 day' and status <> 'Hủy' and not reconciled
            order by created_at loop
    if o.paid and o.ot_waive_status is distinct from 'cho_duyet' and (o.overtime_amount = 0 or o.ot_received_at is not null) then
      perform public.reconcile_order(o.code);
      done := done + 1;
    else
      skipped := skipped + 1;
    end if;
  end loop;
  return jsonb_build_object('done', done, 'skipped', skipped);
end $$;

-- ---------- chốt ca quầy: không tính tiền bù giờ (lái xe giữ, kế toán nhận riêng) ----------
create or replace function private.shift_expected(p_day date, p_counter text) returns jsonb
language sql stable set search_path = '' as $$
  with o as (
    select * from public.orders
     where counter = p_counter
       and created_at >= p_day::timestamp at time zone 'Asia/Ho_Chi_Minh'
       and created_at < (p_day + 1)::timestamp at time zone 'Asia/Ho_Chi_Minh'
  ), s as (
    select coalesce(sum(amount - overtime_amount) filter (where status <> 'Hủy' and paid and payment_method like 'Tiền mặt%'), 0) as cash_sales,
           count(*) filter (where status <> 'Hủy' and paid and payment_method like 'Tiền mặt%') as cash_orders,
           coalesce(sum(amount - overtime_amount) filter (where status <> 'Hủy' and paid and payment_method = 'Chuyển khoản QR'), 0) as transfer_sales,
           count(*) filter (where status <> 'Hủy' and paid and payment_method = 'Chuyển khoản QR') as transfer_orders,
           count(*) filter (where status <> 'Hủy') as orders
      from o
  ), r as (
    select coalesce(sum(a.amount) filter (where o.payment_method like 'Tiền mặt%'), 0) as cash_refund,
           coalesce(sum(a.amount) filter (where o.payment_method = 'Chuyển khoản QR'), 0) as transfer_refund
      from public.order_adjustments a join o on o.code = a.order_code
     where a.kind = 'hoan' and not a.settled
  )
  select jsonb_build_object(
    'counter', p_counter, 'orders', s.orders,
    'cash_sales', s.cash_sales, 'cash_orders', s.cash_orders, 'cash_refund', r.cash_refund,
    'cash', s.cash_sales + r.cash_refund,
    'transfer_sales', s.transfer_sales, 'transfer_orders', s.transfer_orders, 'transfer_refund', r.transfer_refund,
    'transfer', s.transfer_sales + r.transfer_refund)
    from s, r
$$;

-- ---------- bảng tin chuyến: thêm giờ quét vé ----------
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
             o.guests, o.vehicles_needed as vehicles, o.status, o.started_at, o.dropoff_at, o.ended_at, o.pickup_photo_at, o.dropoff_place, o.pickup_skip_reason,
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
end $$;
