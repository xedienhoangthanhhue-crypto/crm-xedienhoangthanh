-- 99. BỘ TỰ KIỂM TRA CÁC LUẬT TIỀN + QUYỀN (chạy được nhiều lần)
-- Cách dùng: Supabase → SQL Editor → dán toàn bộ → Run.
-- Kết quả hiện ở dòng "ERROR: KET QUA KIEM TRA ..." — đó KHÔNG phải lỗi: file cố tình dừng ở cuối
-- để HỦY mọi dữ liệu thử (không lưu gì vào hệ thống thật). Mỗi mục ghi ĐẠT hoặc LỖI.
-- Cần 2 tài khoản đã kích hoạt: NS-05 (điều hành) và NS-99 (lái xe thử).

do $$
declare
  d    date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  rep  text := '';
  ok   int := 0; bad int := 0;
  v    record; t text; n bigint; e text; c text;
  procedure_dummy int;
begin
  -- tiện ích ghi kết quả
  -- (không dùng hàm phụ để file tự chứa, chạy một lần là xong)

  ------------------------------------------------------------------ dữ liệu thử
  delete from driver_status where day = d and staff_code in ('NS-99', 'NS-14');
  insert into orders(code, route_code, guests, vehicles_needed, amount, payment_method, paid, status, started_at, vehicle_codes, driver_codes)
    values ('KT-2XE', 'T01', 10, 2, 0, 'Tiền mặt', true, 'Đang chạy', now() - interval '10 minutes', 'KT1, KT2', 'NS-99, NS-14');
  perform set_config('app.queue_sys', '1', true);
  insert into driver_status(day, staff_code, car_code, state, order_code)
    values (d, 'NS-99', 'KT1', 'dang_chay', 'KT-2XE'), (d, 'NS-14', 'KT2', 'dang_chay', 'KT-2XE');
  perform set_config('app.queue_sys', '0', true);

  ------------------------------------------------------------------ vai trò ĐIỀU HÀNH (NS-05)
  perform set_config('request.jwt.claims', json_build_object('sub', (select auth_user_id from staff where code = 'NS-05'), 'role', 'authenticated')::text, true);
  set local role authenticated;

  -- 1. Bán vé: gửi số tiền 1đ → máy chủ tính lại theo bảng giá
  insert into orders(code, route_code, guests, vehicles_needed, amount, payment_method, paid, status, started_at, ctv_code)
    values ('KT-1', 'T02', 2, 1, 1, 'Tiền mặt', true, 'Đang chạy', now() - interval '75 minutes', 'NS-08');
  select amount into n from orders where code = 'KT-1';
  if n = (select price from routes where code = 'T02') then ok := ok + 1; rep := rep || E'\n ĐẠT  1. Giá vé do máy chủ tính (' || n || 'đ)';
  else bad := bad + 1; rep := rep || E'\n LỖI  1. Giá vé = ' || n; end if;

  -- 2. Điều hành sửa tiền / gói / đối soát / bù giờ khống
  update orders set amount = 999, route_code = 'T05', reconciled = true, paid = false,
                    status = 'Hoàn tất', overtime_amount = 5000000, overtime_min = 500 where code = 'KT-1';
  select * into v from orders where code = 'KT-1';
  if v.route_code = 'T02' and v.paid and not v.reconciled and v.overtime_min <= 16
     and v.amount = (select price from routes where code = 'T02') + v.overtime_amount then
    ok := ok + 1; rep := rep || E'\n ĐẠT  2. Không sửa được tiền/gói/đã thu/đối soát; bù giờ bị kẹp (' || v.overtime_amount || 'đ)';
  else bad := bad + 1; rep := rep || E'\n LỖI  2. ' || row_to_json(v)::text; end if;

  -- 3. Hoa hồng CTV do máy chủ tính
  if v.ctv_commission = (select commission_per_car from staff where code = 'NS-08') then ok := ok + 1; rep := rep || E'\n ĐẠT  3. Hoa hồng CTV máy chủ tính';
  else bad := bad + 1; rep := rep || E'\n LỖI  3. Hoa hồng = ' || v.ctv_commission; end if;

  -- 4. Đơn đã Hoàn tất không mở lại / hủy được
  update orders set status = 'Hủy' where code = 'KT-1';
  select status into t from orders where code = 'KT-1';
  if t = 'Hoàn tất' then ok := ok + 1; rep := rep || E'\n ĐẠT  4. Không hủy được đơn đã hoàn tất';
  else bad := bad + 1; rep := rep || E'\n LỖI  4. Trạng thái = ' || t; end if;

  -- 5. Giao 1 xe cho 2 đơn đang chạy
  e := null;
  begin
    insert into orders(code, route_code, guests, vehicles_needed, amount, payment_method, paid, status, vehicle_codes)
      values ('KT-TRUNG', 'T01', 2, 1, 0, 'Tiền mặt', true, 'Đang chạy', 'KT1');
  exception when others then e := sqlerrm; end;
  if e is not null then ok := ok + 1; rep := rep || E'\n ĐẠT  5. Chặn giao trùng xe';
  else bad := bad + 1; rep := rep || E'\n LỖI  5. Giao trùng xe KHÔNG bị chặn'; end if;

  -- 6. Phiếu chi số âm
  insert into expenses(code, title, receiver, items) values ('KT-PC', 'kiem tra', 'A', '[{"name":"x","qty":-5,"unit":"cai","price":100000}]'::jsonb);
  select total into n from expenses where code = 'KT-PC';
  if n = 0 then ok := ok + 1; rep := rep || E'\n ĐẠT  6. Phiếu chi không âm';
  else bad := bad + 1; rep := rep || E'\n LỖI  6. Tổng phiếu chi = ' || n; end if;

  -- 7. Giả tên người ghi nhật ký
  insert into audit_logs(actor_id, action) values (1, 'KT gia mao');

  ------------------------------------------------------------------ vai trò LÁI XE (NS-99)
  perform set_config('request.jwt.claims', json_build_object('sub', (select auth_user_id from staff where code = 'NS-99'), 'role', 'authenticated')::text, true);

  -- 8. Lái xe tự sửa số chuyến / tự nhảy trạng thái
  update driver_status set trips = 80, state = 'toi_luot', order_code = 'HD-X' where day = d and staff_code = 'NS-99';
  select * into v from driver_status where day = d and staff_code = 'NS-99';
  if v.trips = 0 and v.state = 'dang_chay' and v.order_code = 'KT-2XE' then ok := ok + 1; rep := rep || E'\n ĐẠT  8. Lái xe không tự sửa số chuyến / trạng thái';
  else bad := bad + 1; rep := rep || E'\n LỖI  8. ' || row_to_json(v)::text; end if;

  -- 9. Lái xe đánh dấu "đã thu", hủy đơn, sửa SĐT
  update orders set paid = false where code = 'KT-2XE';   -- (lái xe không bỏ được "đã thu")
  update orders set status = 'Hủy', customer_phone = '0999' where code = 'KT-2XE';
  reset role;
  select * into v from orders where code = 'KT-2XE';
  if v.paid and v.status = 'Đang chạy' and v.customer_phone is distinct from '0999' then ok := ok + 1; rep := rep || E'\n ĐẠT  9. Lái xe không hủy đơn / bỏ "đã thu" / sửa SĐT';
  else bad := bad + 1; rep := rep || E'\n LỖI  9. ' || row_to_json(v)::text; end if;

  -- 10. Lái xe chỉ thấy đơn của mình
  set local role authenticated;
  select count(*) into n from orders where code = 'KT-1';
  reset role;
  if n = 0 then ok := ok + 1; rep := rep || E'\n ĐẠT 10. Lái xe không xem được đơn người khác';
  else bad := bad + 1; rep := rep || E'\n LỖI 10. Lái xe thấy đơn KT-1'; end if;

  -- 11. Đoàn 2 xe: xe đầu trả khách → đơn vẫn chạy; xe cuối trả khách → tự hoàn tất
  set local role authenticated;
  update driver_status set state = 'nghi' where day = d and staff_code = 'NS-99';
  reset role;
  select status into t from orders where code = 'KT-2XE';
  update driver_status set state = 'cho' where day = d and staff_code = 'NS-14';
  select status into c from orders where code = 'KT-2XE';
  if t = 'Đang chạy' and c = 'Hoàn tất' then ok := ok + 1; rep := rep || E'\n ĐẠT 11. Đoàn nhiều xe tự hoàn tất khi xe cuối về';
  else bad := bad + 1; rep := rep || E'\n LỖI 11. sau xe 1: ' || t || ', sau xe cuối: ' || c; end if;

  -- 12. Số chuyến +1 do máy chủ
  select trips into n from driver_status where day = d and staff_code = 'NS-99';
  if n = 1 then ok := ok + 1; rep := rep || E'\n ĐẠT 12. Số chuyến máy chủ tự +1';
  else bad := bad + 1; rep := rep || E'\n LỖI 12. Số chuyến = ' || n; end if;

  -- 7 (kết quả). Nhật ký ghi đúng người
  select actor_id into n from audit_logs where action = 'KT gia mao' order by id desc limit 1;
  if n = (select id from staff where code = 'NS-05') then ok := ok + 1; rep := rep || E'\n ĐẠT  7. Nhật ký ghi đúng người làm';
  else bad := bad + 1; rep := rep || E'\n LỖI  7. Nhật ký ghi actor_id = ' || coalesce(n::text, 'null'); end if;

  -- 13. Nhật ký thay đổi tự ghi trên đơn
  select count(*) into n from change_log where row_key = 'KT-1';
  if n >= 2 then ok := ok + 1; rep := rep || E'\n ĐẠT 13. change_log tự ghi (' || n || ' dòng cho đơn KT-1)';
  else bad := bad + 1; rep := rep || E'\n LỖI 13. change_log có ' || n || ' dòng'; end if;

  raise exception E'KET QUA KIEM TRA: % ĐẠT, % LỖI (dữ liệu thử đã được hủy)%', ok, bad, rep;
end $$;
