-- Chủ chốt 26/12/2026 (sửa cho đúng quyết định 15/12/2026): xe nhận lời mời đi cùng đoàn tính giờ từ lúc xe mời quét vé.
--  * Lỗi cũ: driver_group_answer có kéo giờ về, nhưng orders_guard ghi đè lại (started_at chỉ ghi 1 lần) nên mỗi xe
--    chạy theo giờ bấm Đồng ý. pgTAP 58 không bắt được vì now() đứng yên trong một giao dịch (xem test 78).
--  * orders_guard: thêm đúng một ngoại lệ có cờ riêng app.group_start, chỉ kéo SỚM HƠN, không bao giờ muộn hơn.
--  * trip_feed: thêm group_accepted_at để bảng tin ghi "Đi cùng đoàn" thay cho "Chưa quét vé".
--  * Chỉ áp dụng cho chuyến mới, không sửa chuyến cũ. Tương thích ngược: chỉ thêm trường.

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
  -- (0133) riêng lái xe nhận lời mời đi cùng đoàn: driver_group_answer được kéo giờ VỀ SỚM HƠN, bằng giờ xe mời
  if old.started_at is not null then
    if not (sys and coalesce(current_setting('app.group_start', true), '') = '1'
            and coalesce(new.started_at < old.started_at, false)) then
      new.started_at := old.started_at;
    end if;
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
    select price, case when no_overtime then null else duration_min end into p, d from public.routes where code = old.route_code;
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

CREATE OR REPLACE FUNCTION public.driver_group_answer(p_invite bigint, p_accept boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  me  text := public.my_code();
  i   public.group_invites%rowtype;
  v_code text;
  r   jsonb;
begin
  perform private.assert_perm('queue.self');
  if me is null then raise exception 'Tài khoản chưa gắn với nhân sự'; end if;
  select * into i from public.group_invites where id = p_invite and to_code = me for update;
  if not found then raise exception 'Không tìm thấy lời mời này'; end if;
  if i.status <> 'pending' then raise exception 'Lời mời này đã được trả lời'; end if;
  if i.expires_at <= now() then
    update public.group_invites set status = 'expired', answered_at = now() where id = i.id;
    return jsonb_build_object('result', 'expired');
  end if;

  if not coalesce(p_accept, false) then
    update public.group_invites set status = 'declined', answered_at = now() where id = i.id;
    insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
    values (me, public.my_role()::text, 'group_invites', i.id::text, 'GROUP_DECLINE', jsonb_build_object('from', i.from_code));
    perform private.group_pulse();
    return jsonb_build_object('result', 'declined');
  end if;

  perform pg_advisory_xact_lock(hashtext('group:' || i.group_id::text));
  select code into v_code from public.orders
   where group_id = i.group_id and status = 'Chờ điều xe' and coalesce(driver_codes, '') = ''
   order by group_seq limit 1;
  if v_code is null then
    update public.group_invites set status = 'expired', answered_at = now() where id = i.id;
    return jsonb_build_object('result', 'full');
  end if;
  r := private.start_trip(v_code, me, false, 'GROUP_ACCEPT');
  -- cả đoàn cùng một giờ bắt đầu: lấy giờ máy chủ ghi lúc người mời quét vé (chủ chốt 15/12/2026), người đồng ý chậm không được lợi
  -- (0133) xe còn chở khách chuyến trước lúc xe đầu quét: tính từ lúc xong chuyến trước, không chồng giờ hai chuyến
  perform set_config('app.queue_sys', '1', true);
  perform set_config('app.group_start', '1', true);
  update public.orders o
     set started_at = least(o.started_at, greatest(
           (select min(l.started_at) from public.orders l
             where l.group_id = i.group_id and l.driver_codes = i.from_code and l.started_at is not null),
           (select max(p.ended_at) from public.orders p
             where p.code <> v_code and p.status = 'Hoàn tất' and p.ended_at > now() - interval '1 day'
               and (p.driver_codes = me or p.vehicle_codes = o.vehicle_codes))))
   where o.code = v_code;
  perform set_config('app.group_start', '0', true);
  perform set_config('app.queue_sys', '0', true);
  update public.group_invites set status = 'accepted', answered_at = now(), order_code = v_code where id = i.id;
  perform private.group_pulse();
  return jsonb_build_object('result', 'accepted', 'order_code', v_code, 'car', r ->> 'car');
end $function$;

CREATE OR REPLACE FUNCTION public.trip_feed(p_day date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare d date := coalesce(p_day, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
begin
  if not (private.has_perm('dispatch.assign') or private.has_perm('dispatch.view') or private.has_perm('dispatch.complete')
          or private.has_perm('ticket.view') or private.has_perm('finance.reconcile')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  return jsonb_build_object('day', d, 'now', now(), 'rows', coalesce((
    select jsonb_agg(row_to_json(t)::jsonb order by t.started_at desc, t.code) from (
      select o.code, r.name as route_name, (case when r.no_overtime then null else r.duration_min end) as planned, o.vehicle_codes as cars,
             (select string_agg(s.full_name, ', ' order by s.code) from public.staff s
               where s.code = any (string_to_array(replace(coalesce(o.driver_codes, ''), ' ', ''), ','))) as drivers,
             o.group_id, o.group_seq, o.group_size, o.guests, o.vehicles_needed as vehicles, o.status, o.started_at, o.dropoff_at, o.ended_at, o.pickup_photo_at, o.dropoff_place, o.pickup_skip_reason,
             o.pickup_scanned_at,
             (select max(l.at) from public.change_log l
               where l.tbl = 'orders' and l.row_key = o.code and l.op = 'GROUP_ACCEPT') as group_accepted_at,
             o.pickup_via_gallery,
             (o.started_at >= coalesce(nullif((select value from public.app_settings where key = 'pickup_photo_since'), '')::timestamptz, 'infinity'::timestamptz)) as pickup_required,
             o.overtime_min, o.overtime_amount as charged, o.ot_waive_status as waive_status, o.ot_waive_amount as waive_amount,
             (select s.full_name from public.staff s where s.code = o.ot_waive_by) as waive_by,
             (select s.full_name from public.staff s where s.code = o.ot_waive_decided_by) as waive_decided_by,
             private.ot_full(o) as max,
             (select s.full_name from public.change_log l join public.staff s on s.code = l.actor
               where l.tbl = 'orders' and l.row_key = o.code and l.op = 'TRIP_DONE' order by l.id desc limit 1) as by,
             (select l.new_data ->> 'reason' from public.change_log l
               where l.tbl = 'orders' and l.row_key = o.code and l.op = 'WAIVE_OT' order by l.id desc limit 1) as reason
        from public.orders o join public.routes r on r.code = o.route_code
       where o.status in ('Đang chạy', 'Hoàn tất') and o.started_at is not null
         and (o.started_at at time zone 'Asia/Ho_Chi_Minh')::date = d
    ) t), '[]'::jsonb));
end $function$;
