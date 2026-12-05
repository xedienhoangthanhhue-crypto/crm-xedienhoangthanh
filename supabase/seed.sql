-- Dữ liệu GIẢ cho local/staging. KHÔNG chứa SĐT, mã kích hoạt hay mật khẩu thật (AGENTS 10).
-- Giá + thời lượng 8 gói lấy từ bảng giá TB 0511/HT-TB (legacy/index.html OFFICIAL_ROUTES).

insert into public.routes (code, name, route_group, duration_min, price, max_guests) values
  ('T01', 'Gói 30 phút (Gói mới)', 'Nhóm 1: Đón tại Điện Thái Hòa', 30, 250000, 7),
  ('T02', 'Gói 60 phút (Gói chủ lực)', 'Nhóm 1: Đón tại Điện Thái Hòa', 60, 400000, 7),
  ('T03', 'Gói 90 phút (Gói chuyên sâu)', 'Nhóm 1: Đón tại Điện Thái Hòa', 90, 600000, 7),
  ('T04', 'Gói 60 phút khứ hồi BX Nguyễn Hoàng', 'Nhóm 2: Khứ hồi BX Nguyễn Hoàng', 60, 600000, 7),
  ('T05', 'Gói 90 phút khứ hồi BX Nguyễn Hoàng', 'Nhóm 2: Khứ hồi BX Nguyễn Hoàng', 90, 800000, 7),
  ('T06', 'Vòng quanh Hoàng Thành không dừng', 'Nhóm 3: Tuyến điểm cố định', null, 200000, 7),
  ('T07', 'Thái Hòa - Thế Miếu - Diên Thọ ra BX Nguyễn Hoàng', 'Nhóm 3: Tuyến điểm cố định', null, 250000, 7),
  ('T08', 'Kiến Trung - Hiển Nhơn ra BX Nguyễn Hoàng & Bảo tàng', 'Nhóm 3: Tuyến điểm cố định', null, 200000, 7)
on conflict (code) do nothing;

-- 30 xe: mã giả "01".."30" (mã thật = tên xe trên GPS, nạp ở bước chuyển dữ liệu)
insert into public.vehicles (code, plate, seats, status)
select lpad(g::text, 2, '0'), '75H-' || lpad((1000 + g)::text, 5, '0'), 7, 'Sẵn sàng'
from generate_series(1, 30) g
on conflict (code) do nothing;

-- Nhân viên GIẢ (mỗi vai trò 1 người + vài lái xe). Mã kích hoạt giả chỉ để thử local.
insert into public.staff (code, full_name, phone, dept, job_title, role, team, is_leader, commission_per_car, activation_code) values
  ('NS-01', 'Giám đốc Thử', '0900000001', 'Ban giám đốc', 'Giám đốc', 'giam_doc', null, false, 0, '100001'),
  ('NS-02', 'Kế toán Thử', '0900000002', 'Kế toán', 'Kế toán', 'ke_toan', null, false, 0, '100002'),
  ('NS-05', 'Điều hành Thử', '0900000005', 'Điều hành', 'Điều hành', 'dieu_hanh', null, false, 0, '100005'),
  ('NS-08', 'CTV Thử', '0900000008', 'Cộng tác viên', 'CTV', 'ctv', null, false, 20000, '100008'),
  ('NS-11', 'Quầy Thử', '0900000011', 'Bán vé & Chốt trực', 'Bán vé', 'ban_ve', null, false, 0, lpad((floor(random() * 900000) + 100000)::int::text, 6, '0')),
  ('NS-14', 'Lái xe Thử 14', '0900000014', 'Lái xe điện', 'Lái xe', 'lai_xe', 'Tổ Thái Hòa', false, 0, lpad((floor(random() * 900000) + 100000)::int::text, 6, '0')),
  ('NS-18', 'Tổ trưởng Thử', '0900000018', 'Lái xe điện', 'Lái xe', 'lai_xe', 'Tổ Thế Miếu', true, 0, lpad((floor(random() * 900000) + 100000)::int::text, 6, '0')),
  ('NS-99', 'Lái xe Thử 99', '0900000099', 'Lái xe điện', 'Lái xe', 'lai_xe', 'Tổ Thái Hòa', false, 0, lpad((floor(random() * 900000) + 100000)::int::text, 6, '0'))
on conflict (code) do nothing;
