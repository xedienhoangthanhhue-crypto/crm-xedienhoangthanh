-- M02 Bán nhanh: RPC sell_order (một cửa ghi đơn bán ở quầy), tương thích ngược với legacy.
-- Máy chủ cấp mã, tính tiền (trigger orders_guard), giao xe hoặc đẩy vào hàng lượt, chống bấm đúp.

alter table public.orders add column if not exists request_id uuid;
create unique index if not exists orders_request_id_uq on public.orders (request_id) where request_id is not null;

create or replace function public.sell_order(
  p_request_id    uuid,
  p_counter       text,
  p_guests        int,
  p_route_code    text,
  p_payment       text,
  p_source        text default 'Khách tự đến',
  p_ctv_code      text default null,
  p_customer_name text default null,
  p_phone         text default null,
  p_invoice       jsonb default null
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_today   date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_day0    timestamptz := ((now() at time zone 'Asia/Ho_Chi_Minh')::date)::timestamp at time zone 'Asia/Ho_Chi_Minh';
  v_route   record;
  v_vehicles int;
  v_code    text;
  v_phone   text;
  v_inv_company text; v_inv_tax text; v_inv_addr text; v_inv_phone text;
  v_use_queue boolean;
  v_cars    text[];
  v_existing record;
  v_order   record;
begin
  perform private.assert_perm('ticket.sell');

  if p_request_id is null then raise exception 'Thiếu mã chống bấm đúp, tải lại trang rồi bán lại'; end if;
  -- Bấm BÁN 2 lần: trả lại đúng đơn đã lưu, không tạo đơn thứ hai
  select code, amount, vehicles_needed, vehicle_codes, status, created_at into v_existing
    from public.orders where request_id = p_request_id;
  if found then
    return jsonb_build_object('code', v_existing.code, 'amount', v_existing.amount, 'vehicles', v_existing.vehicles_needed,
      'vehicle_codes', coalesce(v_existing.vehicle_codes, ''), 'status', v_existing.status, 'duplicate', true);
  end if;

  if p_counter not in ('Sau Điện Thái Hòa', 'Cửa Hiển Nhơn') then raise exception 'Chọn quầy bán vé'; end if;
  if p_guests is null or p_guests < 1 or p_guests > 99 then raise exception 'Số khách phải từ 1 đến 99'; end if;
  if p_payment not in ('Tiền mặt', 'Chuyển khoản QR') then raise exception 'Chọn cách thanh toán'; end if;
  if p_source not in ('Khách tự đến', 'HDV đặt trước', 'Khách đoàn', 'CTV', 'TikTok', 'Facebook') then
    raise exception 'Nguồn khách không hợp lệ';
  end if;

  select code, name, price, active into v_route from public.routes where code = p_route_code;
  if not found or not v_route.active then raise exception 'Gói % không còn bán', p_route_code; end if;

  if p_source = 'CTV' then
    if coalesce(p_ctv_code, '') = '' then raise exception 'Chọn CTV đã giới thiệu khách'; end if;
    if not exists (select 1 from public.staff where code = p_ctv_code and active and role in ('ctv', 'kinh_doanh')) then
      raise exception 'Không tìm thấy CTV %', p_ctv_code;
    end if;
  else
    p_ctv_code := null;
  end if;

  -- SĐT chuẩn hoá một kiểu: bỏ ký tự không phải số, 84… → 0… (AGENTS 29)
  v_phone := regexp_replace(coalesce(p_phone, ''), '\D', '', 'g');
  if v_phone like '84%' and length(v_phone) >= 11 then v_phone := '0' || substr(v_phone, 3); end if;

  if p_invoice is not null and jsonb_typeof(p_invoice) = 'object' then
    v_inv_company := nullif(btrim(p_invoice ->> 'company'), '');
    v_inv_tax     := regexp_replace(coalesce(p_invoice ->> 'tax', ''), '[^0-9-]', '', 'g');
    v_inv_addr    := nullif(btrim(p_invoice ->> 'address'), '');
    v_inv_phone   := nullif(regexp_replace(coalesce(p_invoice ->> 'phone', v_phone), '\D', '', 'g'), '');
    if v_inv_company is null or length(regexp_replace(v_inv_tax, '\D', '', 'g')) < 10 or v_inv_addr is null then
      raise exception 'Hoá đơn điện tử: nhập đủ tên công ty, mã số thuế (10 số trở lên) và địa chỉ';
    end if;
  end if;

  v_vehicles := ceil(p_guests / 7.0)::int;
  v_code := public.next_order_code();

  -- Mỗi lúc chỉ 1 quầy chọn xe → 2 quầy bấm cùng giây chỉ có 1 đơn lấy được xe cuối cùng
  perform pg_advisory_xact_lock(hashtext('sell_order_assign'));

  v_use_queue := exists (select 1 from public.driver_status
                          where day = v_today and state in ('cho', 'toi_luot', 'dang_chay'));

  if not v_use_queue then
    select array_agg(x.code order by x.trips, x.battery desc nulls last, x.code) into v_cars from (
      select v.code, v.battery,
             (select count(*) from public.orders o
               where o.created_at >= v_day0 and o.status <> 'Hủy'
                 and v.code = any (string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ','))) as trips
        from public.vehicles v
       where v.status = 'Sẵn sàng'
         and not exists (select 1 from public.orders o
                          where o.status = 'Đang chạy' and coalesce(o.started_at, o.created_at) > now() - interval '1 day'
                            and v.code = any (string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ',')))
       order by trips, v.battery desc nulls last, v.code
       limit v_vehicles
    ) x;
    if v_cars is null or array_length(v_cars, 1) < v_vehicles then v_cars := null; end if;
  end if;

  insert into public.orders (
    code, request_id, counter, route_code, guests, vehicles_needed, pickup, amount,
    payment_method, paid, status, vehicle_codes, source, ctv_code,
    customer_name, customer_phone, invoice_company, invoice_tax_code, invoice_address, invoice_phone
  ) values (
    v_code, p_request_id, p_counter, p_route_code, p_guests, v_vehicles, p_counter, v_route.price * v_vehicles,
    p_payment, true, case when v_cars is not null then 'Đang chạy' else 'Chờ điều xe' end,
    case when v_cars is not null then array_to_string(v_cars, ', ') else null end, p_source, p_ctv_code,
    coalesce(nullif(btrim(p_customer_name), ''), 'Khách lẻ'), nullif(v_phone, ''),
    v_inv_company, nullif(v_inv_tax, ''), v_inv_addr, v_inv_phone
  );

  if v_cars is not null then
    perform set_config('app.queue_sys', '1', true);
    update public.vehicles set status = 'Đang chạy', location = 'Đang chạy tuyến (' || v_code || ')', updated_at = now()
      where code = any (v_cars);
    perform set_config('app.queue_sys', '0', true);
  elsif v_use_queue then
    perform public.queue_dispatch();   -- giao cho người đứng đầu hàng lượt (nếu đủ người)
  end if;

  select code, amount, vehicles_needed, vehicle_codes, driver_codes, status into v_order
    from public.orders where code = v_code;
  return jsonb_build_object('code', v_order.code, 'amount', v_order.amount, 'vehicles', v_order.vehicles_needed,
    'vehicle_codes', coalesce(v_order.vehicle_codes, ''), 'driver_codes', coalesce(v_order.driver_codes, ''),
    'status', v_order.status, 'duplicate', false);
end $$;

revoke execute on function public.sell_order(uuid, text, int, text, text, text, text, text, text, jsonb) from public, anon;
grant execute on function public.sell_order(uuid, text, int, text, text, text, text, text, text, jsonb) to authenticated;
