-- 15. KHÁCH DỌC ĐƯỜNG: BỎ BƯỚC QUẦY VÉ DUYỆT (anh Huy yêu cầu 27/11/2026)
-- Lái xe báo khách dọc đường → máy chủ tạo vé ngay cho đúng lái xe + xe đó, xe chạy luôn.
-- Tiền: lái xe thu tiền mặt, về nộp quầy (paid = false cho tới khi quầy bấm "Lái xe đã nộp").
-- Giá vé máy chủ tự lấy từ bảng giá (lái xe không sửa được giá).
-- Chạy 1 lần trong Supabase → SQL Editor → Run. Chạy lại nhiều lần cũng không sao.

create or replace function road_order_create(p_guests int, p_route text, p_note text)
returns text
language plpgsql security definer set search_path = public as $$
declare
  d      date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  me     text := my_code();
  ds     driver_status%rowtype;
  v_price int;
  v_code text;
begin
  if me is null or my_role() <> 'lai_xe' then
    raise exception 'Chỉ lái xe mới báo được khách dọc đường';
  end if;
  select * into ds from driver_status where day = d and staff_code = me;
  if not found or ds.car_code is null then
    raise exception 'Bạn chưa nhận xe hôm nay';
  end if;
  if ds.state = 'dang_chay' then
    raise exception 'Bạn đang có chuyến, trả khách xong mới nhận khách dọc đường';
  end if;
  select price into v_price from routes where code = p_route;
  if v_price is null then raise exception 'Gói không có trong bảng giá'; end if;

  v_code := 'HD-' || to_char(now() at time zone 'Asia/Ho_Chi_Minh', 'YYMMDD-HH24MISS') || floor(random() * 10)::int;

  insert into orders (code, created_by, customer_name, customer_phone, source, route_code, guests,
                      vehicles_needed, pickup, amount, payment_method, paid, status, reconciled,
                      vehicle_codes, started_at, driver_codes, driver_id)
  values (v_code, my_staff_id(), 'Khách dọc đường', '', 'Khách dọc đường', p_route,
          greatest(1, least(7, coalesce(p_guests, 1))), 1,
          'Dọc đường' || case when coalesce(trim(p_note), '') <> '' then ': ' || trim(p_note) else '' end,
          v_price, 'Tiền mặt (lái xe thu)', false, 'Đang chạy', false,
          ds.car_code, now(), me, my_staff_id());

  insert into driver_events (staff_code, kind, car_code, data, status, order_code)
  values (me, 'doc_duong', ds.car_code,
          jsonb_build_object('guests', p_guests, 'route', p_route, 'note', p_note, 'tu_dong', true),
          'da_duyet', v_code);

  update driver_status set state = 'dang_chay', order_code = v_code where day = d and staff_code = me;
  update vehicles set status = 'Đang chạy', location = 'Đang chạy tuyến (' || v_code || ')', updated_at = now()
    where code = ds.car_code;
  return v_code;
end $$;

grant execute on function road_order_create(int, text, text) to authenticated;
