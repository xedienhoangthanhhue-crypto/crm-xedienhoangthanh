-- 98. MÔ PHỎNG BUỔI SÁNG ĐÔNG KHÁCH: ~100 lượt xe, 29 lái xe, 2 quầy
-- Chạy trên máy chủ thật nhưng TỰ HỦY ở cuối (dòng "ERROR: KET QUA MO PHONG" là báo cáo, không phải lỗi).
-- Mỗi "nhịp" ≈ 5 phút: quầy bán thêm đơn → máy chủ giao cho người đầu hàng → lái xe đón khách → một số xe về.
-- Dùng đúng các hàm thật: queue_dispatch, orders_guard, orders_zz_car_check, driver_status_fill...

do $$
declare
  d      date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  drv    text[];  cars text[];
  t0     timestamptz := clock_timestamp();
  tick   int; k int; i int := 0;
  sold_v int := 0; sold_o int := 0; err_sell int := 0; err_other int := 0;
  route  text; nv int; ocode text;
  r      record;
  disp_ms numeric := 0; disp_max numeric := 0; ts timestamptz; ms numeric;
  rep    text;
begin
  select array_agg(code order by code) into drv from (select code from staff where role = 'lai_xe' and active and code <> 'NS-99' order by code limit 29) s;
  -- xe rảnh thật (bỏ xe đang chạy đơn thật)
  select array_agg(code order by code) into cars from (select code from vehicles v
    where not exists (select 1 from orders o where o.status = 'Đang chạy'
                        and v.code = any(string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ',')))
    order by code limit 29) v;
  if array_length(cars, 1) < array_length(drv, 1) then drv := drv[1:array_length(cars, 1)]; end if;
  if array_length(drv, 1) < 5 then raise exception 'Không đủ lái xe để mô phỏng'; end if;

  create temp table sim (code text primary key, cars int, sold_tick int, start_tick int, end_tick int) on commit drop;
  grant all on sim to authenticated;

  -- Đầu ca: dọn hàng lượt hôm nay của các lái xe mô phỏng, cho tất cả nhận xe + vào hàng
  delete from driver_status where day = d and staff_code = any(drv);
  perform set_config('app.queue_sys', '1', true);
  for k in 1 .. array_length(drv, 1) loop
    insert into driver_status(day, staff_code, car_code, state, queued_at)
      values (d, drv[k], cars[k], 'cho', clock_timestamp());
  end loop;
  perform set_config('app.queue_sys', '0', true);

  -- Người bán: điều hành NS-05 (quyền như quầy)
  perform set_config('request.jwt.claims', json_build_object('sub', (select auth_user_id from staff where code = 'NS-05'), 'role', 'authenticated')::text, true);
  set local role authenticated;

  for tick in 1 .. 60 loop
    -- 1) QUẦY BÁN: 7h–9h đông nhất (nhịp 1–24 bán 4 đơn/nhịp), sau đó thưa dần; dừng khi đủ ~100 xe
    for k in 1 .. (case when tick <= 24 then 4 when tick <= 36 then 2 else 0 end) loop
      exit when sold_v >= 100;
      i := i + 1;
      route := (array['T01','T02','T03','T04','T05','T06','T07','T08'])[1 + (i % 8)];
      nv := case when i % 15 = 0 then 3 when i % 7 = 0 then 2 else 1 end;     -- có đoàn 2–3 xe
      ocode := 'SIM-' || lpad(i::text, 4, '0');
      begin
        insert into orders(code, route_code, guests, vehicles_needed, amount, payment_method, paid, status, source, customer_name, pickup)
          values (ocode, route, nv * 5, nv, 1, case when i % 3 = 0 then 'Chuyển khoản' else 'Tiền mặt' end, true,
                  'Chờ điều xe', 'Khách tự đến', 'Khách lẻ', case when i % 2 = 0 then 'Thái Hòa' else 'Hiển Nhơn' end);
        insert into sim values (ocode, nv, tick, null, null);
        sold_v := sold_v + nv; sold_o := sold_o + 1;
      exception when others then err_sell := err_sell + 1;
      end;
    end loop;

    -- 2) MÁY CHỦ GIAO KHÁCH cho người đầu hàng (đo thời gian)
    ts := clock_timestamp();
    perform queue_dispatch();
    ms := extract(epoch from clock_timestamp() - ts) * 1000;
    disp_ms := disp_ms + ms; disp_max := greatest(disp_max, ms);

    -- 3) LÁI XE TỚI LƯỢT → ĐÓN KHÁCH
    for r in select distinct order_code from driver_status where day = d and state = 'toi_luot' and staff_code = any(drv) loop
      begin
        update orders set status = 'Đang chạy' where code = r.order_code and status = 'Chờ điều xe';
        update driver_status set state = 'dang_chay' where day = d and order_code = r.order_code and state = 'toi_luot';
        update sim set start_tick = tick where sim.code = r.order_code and start_tick is null;
      exception when others then err_other := err_other + 1;
      end;
    end loop;

    -- 4) XE VỀ: gói ngắn về sau 2 nhịp, gói dài sau 4 nhịp → trả khách, vào hàng lại
    for r in select s.code from sim s join orders o on o.code = s.code
             where o.status = 'Đang chạy' and s.start_tick is not null
               and tick - s.start_tick >= case when o.route_code in ('T03','T05') then 4 when o.route_code in ('T02','T04') then 3 else 2 end loop
      begin
        update orders set status = 'Hoàn tất' where code = r.code;
        update driver_status set state = 'cho', order_code = null, trips = trips + 1
          where day = d and order_code = r.code and state = 'dang_chay';
        update sim set end_tick = tick where sim.code = r.code;
      exception when others then err_other := err_other + 1;
      end;
    end loop;
  end loop;

  reset role;

  -- ===== KIỂM TRA KẾT QUẢ =====
  rep := format(E'\n Đơn bán: %s đơn = %s lượt xe (lỗi khi bán: %s, lỗi thao tác khác: %s)', sold_o, sold_v, err_sell, err_other);
  rep := rep || format(E'\n Hoàn tất: %s đơn | Đang chạy: %s | Còn chờ xe: %s',
    (select count(*) from sim s join orders o using (code) where o.status = 'Hoàn tất'),
    (select count(*) from sim s join orders o using (code) where o.status = 'Đang chạy'),
    (select count(*) from sim s join orders o using (code) where o.status = 'Chờ điều xe'));
  rep := rep || format(E'\n Chờ xe trung bình: %s nhịp (~%s phút), lâu nhất: %s nhịp (~%s phút)',
    round(avg(start_tick - sold_tick)::numeric, 1), round(avg(start_tick - sold_tick)::numeric * 5),
    max(start_tick - sold_tick), max(start_tick - sold_tick) * 5) from sim where start_tick is not null;
  rep := rep || format(E'\n Doanh thu: %s đ (máy chủ) | tính theo bảng giá: %s đ → %s',
    (select sum(o.amount) from sim s join orders o using (code)),
    (select sum(rt.price * s.cars) from sim s join orders o using (code) join routes rt on rt.code = o.route_code),
    case when (select sum(o.amount) from sim s join orders o using (code)) =
              (select sum(rt.price * s.cars) from sim s join orders o using (code) join routes rt on rt.code = o.route_code)
         then 'KHỚP' else 'LỆCH' end);
  -- 1 xe có bị chạy 2 đơn cùng lúc không: đếm số đơn đang chạy chứa cùng 1 xe
  rep := rep || format(E'\n Xe trùng 2 đơn cùng lúc: %s',
    coalesce((select count(*) from (select c from orders o, unnest(string_to_array(replace(o.vehicle_codes, ' ', ''), ',')) c
              where o.code like 'SIM-%' and o.status = 'Đang chạy' group by c having count(*) > 1) z), 0));
  -- đơn nhiều xe có đủ xe không
  rep := rep || format(E'\n Đoàn nhiều xe được giao đủ xe: %s / %s',
    (select count(*) from sim s join orders o using (code) where s.cars > 1 and o.vehicle_codes is not null
       and array_length(string_to_array(replace(o.vehicle_codes, ' ', ''), ','), 1) = s.cars),
    (select count(*) from sim s2 where s2.cars > 1 and s2.start_tick is not null));
  rep := rep || format(E'\n Chia lượt cho lái xe: ít nhất %s chuyến, nhiều nhất %s chuyến (%s lái xe)',
    (select min(trips) from driver_status where day = d and staff_code = any(drv)),
    (select max(trips) from driver_status where day = d and staff_code = any(drv)), array_length(drv, 1));
  rep := rep || format(E'\n Máy chủ giao khách: trung bình %s ms/lần, chậm nhất %s ms | Tổng thời gian chạy: %s giây',
    round(disp_ms / 60, 1), round(disp_max, 1), round(extract(epoch from clock_timestamp() - t0)::numeric, 1));

  raise exception E'KET QUA MO PHONG (dữ liệu đã được hủy):%', rep;
end $$;
