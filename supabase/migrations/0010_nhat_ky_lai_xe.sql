-- M06 Nhật ký lái xe: báo hỏng, xe sửa xong, làm thay ca, xác nhận đổi xe/làm thay, khách dọc đường.
-- Mọi thao tác là RPC có assert_perm; giờ + người gửi do máy chủ ghi (trigger driver_events_fill).

-- ---------- driver_report_fault: báo hỏng CHÍNH xe đang giữ → xe "Bảo trì" ----------
create or replace function public.driver_report_fault(p_description text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me text := public.my_code();
  d  date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  ds public.driver_status%rowtype;
  v_desc text := btrim(coalesce(p_description, ''));
begin
  perform private.assert_perm('queue.self');
  if length(v_desc) < 3 then raise exception 'Mô tả lỗi của xe (ví dụ: lốp sau xẹp, đèn trái không sáng)'; end if;
  if length(v_desc) > 500 then raise exception 'Mô tả lỗi tối đa 500 ký tự'; end if;
  select * into ds from public.driver_status where day = d and staff_code = me for update;
  if not found or ds.car_code is null then raise exception 'Bạn chưa nhận xe hôm nay'; end if;
  if ds.state in ('toi_luot', 'dang_chay') then
    raise exception 'Bạn đang có khách (tới lượt / đang chạy), xong chuyến mới báo hỏng';
  end if;

  perform set_config('app.queue_sys', '1', true);
  update public.vehicles
     set status = 'Bảo trì', note = left(to_char(now() at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI') || ' ' || me || ': ' || v_desc, 300),
         location = 'Báo hỏng — chờ kỹ thuật', updated_at = now()
   where code = ds.car_code;
  -- đang chờ lượt mà xe hỏng thì rời hàng, quay lại nhận xe khác
  update public.driver_status set state = 'nghi', queued_at = null where day = d and staff_code = me and state = 'cho';
  perform set_config('app.queue_sys', '0', true);

  insert into public.driver_events (staff_code, kind, car_code, ok, data)
  values (me, 'kiem_xe', ds.car_code, false, jsonb_build_object('loi', v_desc));
  return jsonb_build_object('car', ds.car_code);
end $$;

-- ---------- vehicle_mark_ready: kỹ thuật / điều hành báo xe sửa xong ----------
create or replace function public.vehicle_mark_ready(p_car text) returns void
language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  perform private.assert_perm('fleet.edit');
  perform set_config('app.queue_sys', '1', true);
  update public.vehicles set status = 'Sẵn sàng', location = 'Đã sửa xong', updated_at = now()
   where code = p_car and status = 'Bảo trì';
  get diagnostics n = row_count;
  perform set_config('app.queue_sys', '0', true);
  if n = 0 then raise exception 'Xe % không ở trạng thái Bảo trì', p_car; end if;
  perform private.queue_audit(p_car, 'XE_SUA_XONG', '{}'::jsonb);
end $$;

-- ---------- driver_cover: ghi "làm thay ca cho <người>" ----------
create or replace function public.driver_cover(p_for text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me text := public.my_code();
  d  date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  ds public.driver_status%rowtype;
  v_name text;
begin
  perform private.assert_perm('queue.self');
  if p_for is null or p_for = me then raise exception 'Chọn người bạn làm thay'; end if;
  select full_name into v_name from public.staff where code = p_for and active and role = 'lai_xe';
  if not found then raise exception 'Không tìm thấy lái xe %', p_for; end if;
  select * into ds from public.driver_status where day = d and staff_code = me;
  if not found or ds.car_code is null then raise exception 'Bạn chưa nhận xe hôm nay'; end if;
  if exists (select 1 from public.driver_events
              where day = d and staff_code = me and kind = 'lam_thay' and data ->> 'thay_cho' = p_for) then
    raise exception 'Bạn đã ghi làm thay cho % hôm nay', v_name;
  end if;
  insert into public.driver_events (staff_code, kind, car_code, data)
  values (me, 'lam_thay', ds.car_code, jsonb_build_object('thay_cho', p_for, 'ten', v_name));
end $$;

-- ---------- event_confirm: tổ trưởng / vận hành xác nhận đổi xe, làm thay ca (Quy chế Điều 7.4) ----------
create or replace function public.event_confirm(p_id bigint) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform private.assert_perm('queue.confirm_swap');
  update public.driver_events set status = 'da_xac_nhan'
   where id = p_id and kind in ('doi_xe', 'lam_thay') and status = 'cho_xac_nhan';
  if not found then raise exception 'Không còn mục nào chờ xác nhận'; end if;
end $$;

-- ---------- driver_events_today: nhật ký hôm nay (lái xe chỉ thấy của mình; có quyền xác nhận thấy tất cả) ----------
create or replace function public.driver_events_today()
returns table (id bigint, at timestamptz, staff_code text, full_name text, kind text, car_code text, ok boolean,
               data jsonb, status text, order_code text, handled_by text, handled_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
declare all_rows boolean;
begin
  if not (private.has_perm('queue.self') or private.has_perm('queue.confirm_swap') or private.has_perm('queue.reorder')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  all_rows := private.has_perm('queue.confirm_swap') or private.has_perm('queue.reorder');
  return query
    select e.id, e.at, e.staff_code, s.full_name, e.kind, e.car_code, e.ok, e.data, e.status, e.order_code,
           e.handled_by, e.handled_at
      from public.driver_events e left join public.staff s on s.code = e.staff_code
     where e.day = (now() at time zone 'Asia/Ho_Chi_Minh')::date
       and (all_rows or e.staff_code = public.my_code())
     order by e.at desc;
end $$;

-- ---------- driver_road_order: khách dọc đường, KHÔNG cần quầy duyệt. Mã đơn do máy chủ cấp ----------
create or replace function public.driver_road_order(p_guests int, p_route text, p_note text default null)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  d      date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  me     text := public.my_code();
  ds     public.driver_status%rowtype;
  v_price int;
  v_code text;
  v_guests int := greatest(1, least(7, coalesce(p_guests, 1)));
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
begin
  perform private.assert_perm('queue.self');
  select * into ds from public.driver_status where day = d and staff_code = me for update;
  if not found or ds.car_code is null then raise exception 'Bạn chưa nhận xe hôm nay'; end if;
  if ds.state in ('dang_chay', 'toi_luot') then
    raise exception 'Bạn đang có khách (tới lượt / đang chạy), xong chuyến mới nhận khách dọc đường';
  end if;
  if ds.state = 'tan_ca' then raise exception 'Bạn đã tan ca'; end if;
  if exists (select 1 from public.vehicles where code = ds.car_code and status in ('Bảo trì', 'Ngừng')) then
    raise exception 'Xe % đang bảo trì / ngừng chạy', ds.car_code;
  end if;
  select price into v_price from public.routes where code = p_route and active;
  if v_price is null then raise exception 'Gói không có trong bảng giá'; end if;

  v_code := public.next_order_code();
  insert into public.orders (code, created_by, customer_name, customer_phone, source, route_code, guests,
                             vehicles_needed, pickup, amount, payment_method, paid, status, reconciled,
                             vehicle_codes, started_at, driver_codes, driver_id)
  values (v_code, public.my_staff_id(), 'Khách dọc đường', '', 'Khách dọc đường', p_route, v_guests, 1,
          'Dọc đường' || case when v_note is not null then ': ' || v_note else '' end,
          v_price, 'Tiền mặt (lái xe thu)', false, 'Đang chạy', false,
          ds.car_code, now(), me, public.my_staff_id());

  perform set_config('app.road_auto', '1', true);
  insert into public.driver_events (staff_code, kind, car_code, data, status, order_code)
  values (me, 'doc_duong', ds.car_code,
          jsonb_build_object('guests', v_guests, 'route', p_route, 'note', v_note, 'tu_dong', true), 'da_duyet', v_code);
  perform set_config('app.road_auto', '', true);

  perform set_config('app.queue_sys', '1', true);
  update public.driver_status set state = 'dang_chay', order_code = v_code, queued_at = null where day = d and staff_code = me;
  update public.vehicles set status = 'Đang chạy', location = 'Đang chạy tuyến (' || v_code || ')', updated_at = now()
   where code = ds.car_code;
  perform set_config('app.queue_sys', '0', true);
  return jsonb_build_object('code', v_code, 'amount', v_price);
end $$;

revoke execute on function public.driver_report_fault(text), public.vehicle_mark_ready(text), public.driver_cover(text),
  public.event_confirm(bigint), public.driver_events_today(), public.driver_road_order(int, text, text) from public, anon;
grant execute on function public.driver_report_fault(text), public.vehicle_mark_ready(text), public.driver_cover(text),
  public.event_confirm(bigint), public.driver_events_today(), public.driver_road_order(int, text, text) to authenticated;

-- ---------- driver_roster: danh sách lái xe đang làm việc (chọn người làm thay) ----------
create or replace function public.driver_roster() returns table (code text, full_name text)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.assert_perm('queue.self');
  return query select s.code, s.full_name from public.staff s
   where s.active and s.role = 'lai_xe' and s.code <> public.my_code() order by s.full_name;
end $$;
revoke execute on function public.driver_roster() from public, anon;
grant execute on function public.driver_roster() to authenticated;
