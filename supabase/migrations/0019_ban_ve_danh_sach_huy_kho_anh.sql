-- M07 đợt 2: danh sách đơn Bán vé (SĐT che), hủy đơn có lý do, kho ảnh trả khách.
--  * orders_list: lọc Đang xử lý / Hoàn tất / Hủy / Tất cả theo ngày, nguồn, CTV; tra 3 số cuối SĐT / tên / mã đơn.
--    SĐT chỉ trả dạng che (090****101), có giới hạn tần suất và ghi nhật ký (AGENTS 13).
--  * order_cancel: quyền ticket.cancel, bắt buộc lý do, không hủy đơn Hoàn tất / đã Hủy; trả xe, trả lái xe về nghỉ.
--  * dropoff_gallery: ảnh trả khách theo ngày, bỏ đơn Hủy.

-- ---------- danh sách đơn ----------
create or replace function public.orders_list(
  p_filter text default 'dang_xu_ly', p_day date default null,
  p_source text default null, p_ctv text default null, p_q text default null)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_staff bigint := public.my_staff_id();
  q text := nullif(trim(coalesce(p_q, '')), '');
  digits text := regexp_replace(coalesce(p_q, ''), '\D', '', 'g');
  by_phone boolean := false;
  v_hits int;
  d date := p_day;
begin
  perform private.assert_perm('ticket.view');
  if p_filter not in ('dang_xu_ly', 'hoan_tat', 'huy', 'tat_ca') then raise exception 'Bộ lọc không hợp lệ'; end if;
  if p_ctv is not null and p_ctv !~ '^[A-Za-z0-9_-]{1,20}$' then raise exception 'Mã CTV không hợp lệ'; end if;

  if q is not null then
    by_phone := q ~ '^[0-9 ]+$' and length(digits) = 3;
    delete from private.lookup_hits where at < now() - interval '5 minutes';
    select count(*) into v_hits from private.lookup_hits where staff_id = v_staff and at > now() - interval '1 minute';
    if v_hits >= 60 then raise exception 'Tra quá nhanh, chờ một chút rồi tra lại'; end if;
    insert into private.lookup_hits (staff_id) values (v_staff);
    if by_phone then
      insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
      values (public.my_code(), public.my_role()::text, 'orders', '*', 'PHONE_LOOKUP', jsonb_build_object('kind', 'last3'));
    end if;
  end if;
  -- đang xử lý: không giới hạn ngày (đơn chưa thu từ hôm trước vẫn phải hiện); còn lại mặc định hôm nay; tra cứu: 30 ngày
  if d is null and p_filter <> 'dang_xu_ly' and q is null then d := today; end if;

  return coalesce((
    select jsonb_agg(row_to_json(t)::jsonb order by t.created_at desc) from (
      select o.code, o.created_at, o.status, o.customer_name,
             case when coalesce(o.customer_phone, '') = '' then ''
                  else left(o.customer_phone, 3) || '****' || right(o.customer_phone, 3) end as phone_masked,
             o.guests, o.vehicles_needed as vehicles, o.vehicle_codes as cars, r.name as route_name,
             o.amount, o.paid, o.payment_method, o.source, o.ctv_code, o.counter,
             (coalesce(o.dropoff_photos, '') <> '') as has_photo, o.ot_waive_status as waive_status
        from public.orders o join public.routes r on r.code = o.route_code
       where (case p_filter
                when 'dang_xu_ly' then o.status in ('Chờ điều xe', 'Đang chạy') or (not o.paid and o.status <> 'Hủy')
                when 'hoan_tat' then o.status = 'Hoàn tất'
                when 'huy' then o.status = 'Hủy'
                else true end)
         and (d is null or (o.created_at at time zone 'Asia/Ho_Chi_Minh')::date = d)
         and (q is null or o.created_at > now() - interval '30 days')
         and (nullif(p_source, '') is null or o.source = p_source)
         and (nullif(p_ctv, '') is null or o.ctv_code = p_ctv)
         and (q is null
              or (by_phone and right(coalesce(o.customer_phone, ''), 3) = digits)
              or (not by_phone and (o.code ilike '%' || replace(replace(q, '%', ''), '_', '') || '%'
                                    or o.customer_name ilike '%' || replace(replace(q, '%', ''), '_', '') || '%')))
       order by o.created_at desc
       limit 300
    ) t), '[]'::jsonb);
end $$;

-- ---------- hủy đơn ----------
create or replace function public.order_cancel(p_code text, p_reason text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  o public.orders%rowtype;
  car text;
  hhmm text := to_char(now() at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI');
begin
  perform private.assert_perm('ticket.cancel');
  if length(trim(coalesce(p_reason, ''))) < 3 then raise exception 'Hủy đơn phải ghi lý do'; end if;
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));
  select * into o from public.orders where code = p_code for update;
  if not found then raise exception 'Không tìm thấy đơn %', p_code; end if;
  if o.status = 'Hoàn tất' then raise exception 'Đơn % đã hoàn tất, không hủy được', p_code; end if;
  if o.status = 'Hủy' then raise exception 'Đơn % đã hủy rồi', p_code; end if;

  perform set_config('app.queue_sys', '1', true);
  if o.status = 'Đang chạy' then
    foreach car in array coalesce(string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ','), '{}') loop
      continue when car = '';
      if not exists (select 1 from public.orders x
                      where x.code <> p_code and x.status = 'Đang chạy'
                        and car = any (string_to_array(replace(coalesce(x.vehicle_codes, ''), ' ', ''), ',')))
         and not exists (select 1 from public.driver_status q
                          where q.car_code = car and q.state in ('toi_luot', 'dang_chay') and q.order_code <> p_code) then
        update public.vehicles set status = 'Sẵn sàng', location = 'Đang về bãi · hủy đơn ' || hhmm, updated_at = now()
         where code = car and status = 'Đang chạy';
      end if;
    end loop;
  end if;
  -- lái xe đang giữ đơn này về nghỉ, không tính chuyến
  update public.driver_status set state = 'nghi', order_code = null, assigned_at = null
   where order_code = p_code and state in ('toi_luot', 'dang_chay');
  update public.orders set status = 'Hủy' where code = p_code;
  perform set_config('app.queue_sys', '0', true);

  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'orders', p_code, 'CANCEL',
          jsonb_build_object('reason', trim(p_reason), 'was', o.status, 'paid', o.paid, 'amount', o.amount));
  return jsonb_build_object('code', p_code, 'paid', o.paid, 'amount', o.amount, 'was', o.status);
end $$;

-- ---------- kho ảnh trả khách ----------
create or replace function public.dropoff_gallery(p_day date default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare d date := coalesce(p_day, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
begin
  perform private.assert_perm('ticket.view');
  return jsonb_build_object('day', d, 'rows', coalesce((
    select jsonb_agg(jsonb_build_object(
        'code', o.code, 'route_name', r.name, 'cars', o.vehicle_codes, 'guests', o.guests, 'status', o.status,
        'started_at', o.started_at, 'dropoff_at', o.dropoff_at, 'photos', o.dropoff_photos
      ) order by coalesce(o.dropoff_at, o.started_at) desc)
      from public.orders o join public.routes r on r.code = o.route_code
     where o.status <> 'Hủy' and coalesce(o.dropoff_photos, '') <> ''
       and (coalesce(o.dropoff_at, o.started_at) at time zone 'Asia/Ho_Chi_Minh')::date = d), '[]'::jsonb));
end $$;

revoke execute on function public.orders_list(text, date, text, text, text), public.order_cancel(text, text),
  public.dropoff_gallery(date) from public, anon;
grant execute on function public.orders_list(text, date, text, text, text), public.order_cancel(text, text),
  public.dropoff_gallery(date) to authenticated;
