-- 0125: Quầy vé KHÔNG còn quyền miễn / giảm / xin miễn bù giờ (chủ chốt 25/12/2026). Chỉ điều hành, giám đốc
-- (dispatch.overtime_waive) hoặc người được cấp riêng. Trước đây quầy tự miễn tới 50.000đ/chuyến.

delete from public.role_permissions where role_key = 'ban_ve' and perm_key in ('dispatch.overtime_request', 'dispatch.overtime_waive');
update public.app_settings set value = '0' where key = 'waive_limit_counter';

-- Bỏ hạn mức tự miễn trong hàm (nội dung khác giữ nguyên)
CREATE OR REPLACE FUNCTION public.complete_trip(p_code text, p_overtime integer DEFAULT NULL::integer, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  pend boolean := false; wamt int := 0; saved int;
begin
  perform private.assert_perm('dispatch.complete');
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));
  select * into o from public.orders where code = p_code for update;
  if not found then raise exception 'Không tìm thấy đơn %', p_code; end if;
  if o.status <> 'Đang chạy' then raise exception 'Đơn % không còn ở trạng thái Đang chạy', p_code; end if;

  select * into r from public.routes where code = o.route_code;
  -- giờ trả = giờ lái xe gửi ảnh (máy chủ ghi); chưa có ảnh thì tính đến bây giờ
  endt := least(now(), greatest(coalesce(o.dropoff_at, now()), coalesce(o.started_at, now())));
  if r.duration_min is not null and r.duration_min > 0 and not r.no_overtime and o.started_at is not null then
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
    if private.has_perm('dispatch.overtime_waive') or (odd and chosen = 0) then
      null;                         -- điều hành / giám đốc, hoặc đơn quên bấm
    else
      pend := true;                 -- không có quyền miễn: tạm thu đủ, chờ NGƯỜI THỨ HAI duyệt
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
      update public.vehicles set status = 'Sẵn sàng', location = 'Đang về bãi · xe về ' || hhmm || private.return_eta_suffix(o.dropoff_place), updated_at = now()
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
end $function$;

CREATE OR REPLACE FUNCTION public.overtime_waive_request(p_code text, p_amount integer, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  o public.orders%rowtype;
  direct boolean;
begin
  if not (private.has_perm('dispatch.overtime_request') or private.has_perm('dispatch.overtime_waive')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  if length(trim(coalesce(p_reason, ''))) < 8
     or array_length(regexp_split_to_array(trim(regexp_replace(p_reason, '\s+', ' ', 'g')), ' '), 1) < 2
     or lower(trim(regexp_replace(p_reason, '[.,!?;:]+$', ''))) in (
          'xác nhận', 'xac nhan', 'xác nhận miễn', 'xac nhan mien', 'ok', 'oke', 'okay', 'đồng ý', 'dong y',
          'miễn', 'mien', 'xin miễn', 'xin mien', 'duyệt', 'duyet', 'không', 'khong', 'ko', 'k', 'có', 'co',
          'test', 'thử', 'thu', 'abc', 'giảm', 'giam', 'miễn giảm', 'mien giam', 'vâng', 'dạ', 'da') then
    raise exception 'Ghi rõ lý do miễn (ít nhất 2 từ), ví dụ: khách kẹt đường, xe chờ khách chụp ảnh';
  end if;
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));
  select * into o from public.orders where code = p_code for update;
  if not found then raise exception 'Không tìm thấy đơn %', p_code; end if;
  if o.status <> 'Hoàn tất' or o.overtime_amount <= 0 then raise exception 'Đơn % không có tiền bù giờ để miễn', p_code; end if;
  if o.ot_collected_at is not null or o.ot_received_at is not null then
    raise exception 'Lái xe đã thu tiền bù giờ đơn %, không miễn được nữa — báo điều hành', p_code;
  end if;
  if o.ot_waive_status is not null then raise exception 'Đơn % đã có đề nghị miễn bù giờ', p_code; end if;
  if (o.ended_at at time zone 'Asia/Ho_Chi_Minh')::date <> (now() at time zone 'Asia/Ho_Chi_Minh')::date then
    raise exception 'Chỉ miễn bù giờ trong ngày của chuyến — báo điều hành';
  end if;
  if p_amount is null or p_amount < 1000 or p_amount > o.overtime_amount then
    raise exception 'Số tiền miễn phải từ 1.000đ đến %đ', o.overtime_amount;
  end if;
  if exists (select 1 from public.shift_closings c
              where c.shift_date = (o.created_at at time zone 'Asia/Ho_Chi_Minh')::date and c.counter = o.counter and c.reopened_at is null) then
    raise exception 'Ca ngày % tại % đã chốt, không sửa đơn được — kế toán mở lại ca nếu cần',
      to_char(o.created_at at time zone 'Asia/Ho_Chi_Minh', 'DD/MM'), o.counter;
  end if;

  direct := private.has_perm('dispatch.overtime_waive');
  perform set_config('app.queue_sys', '1', true);
  if direct then
    -- ghi nhận như đã duyệt để mỗi đơn chỉ miễn MỘT lần (không chia nhỏ nhiều lần để vượt mức quầy)
    update public.orders set overtime_amount = overtime_amount - p_amount, amount = amount - p_amount,
           ot_waive_status = 'da_duyet', ot_waive_amount = p_amount, ot_waive_reason = trim(p_reason),
           ot_waive_by = public.my_code(), ot_waive_decided_by = public.my_code(), ot_waive_decided_at = now()
     where code = p_code;
  else
    update public.orders set ot_waive_status = 'cho_duyet', ot_waive_amount = p_amount, ot_waive_reason = trim(p_reason),
           ot_waive_by = public.my_code() where code = p_code;
  end if;
  perform set_config('app.queue_sys', '0', true);
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'orders', p_code, 'WAIVE_OT',
          jsonb_build_object('after_trip', true, 'waive', p_amount, 'overtime', o.overtime_amount,
                             'pending', not direct, 'reason', trim(p_reason)));
  return jsonb_build_object('code', p_code, 'applied', direct, 'pending_approval', not direct,
                            'remaining', case when direct then o.overtime_amount - p_amount else o.overtime_amount end);
end $function$;

CREATE OR REPLACE FUNCTION public.trip_preview(p_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  if r.duration_min is not null and r.duration_min > 0 and not r.no_overtime and o.started_at is not null then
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
                            'grace_min', private.ot_grace(), 'waive_limit', 0, 'allowance_min', least(private.ot_allowance(), otmin),
                            'counted_min', case when maxot > 0 then private.ot_billed(otmin) else 0 end, 'dropoff_at', o.dropoff_at,
                            'per_min', null,
                            'can_waive', private.has_perm('dispatch.overtime_waive'));
end $function$;
