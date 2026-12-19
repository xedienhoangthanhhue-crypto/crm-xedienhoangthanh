-- M11: nhân sự (mã kích hoạt 1 lần, MFA), chấm công (khoảng cách ở máy chủ), bảng giá (lý do, MFA).
begin;
select no_plan();

insert into public.staff (code, full_name, phone, dept, role, activation_code, is_leader) values
  ('HR-GD', 'HR Giám đốc', '0994000001', 'Ban giám đốc', 'giam_doc', '1', false),
  ('HR-BV', 'HR Quầy', '0994000002', 'Bán vé', 'ban_ve', '1', false),
  ('HR-L1', 'HR Lái', '0994000003', 'Lái xe', 'lai_xe', '1', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000801', 'gd@hr.local', '{"phone":"0994000001","code":"1"}'),
  ('00000000-0000-0000-0000-000000000802', 'bv@hr.local', '{"phone":"0994000002","code":"1"}'),
  ('00000000-0000-0000-0000-000000000803', 'l1@hr.local', '{"phone":"0994000003","code":"1"}');

-- ===== Nhân sự: giám đốc có MFA =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000801","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
create temp table _new as select public.hr_staff_save(null, 'Nguyễn Văn Thử', '+84 912 000 111', 'Lái xe điện', 'Lái xe', 'lai_xe', 'Tổ Thái Hòa', true, 5000, true, 'nam') as r;
select is((select r ->> 'code' ~ '^NS-[0-9]{2,}$' from _new), true, 'Thêm nhân sự: mã NS-xx do máy chủ cấp');
select is((select phone from public.staff where code = (select r ->> 'code' from _new)), '0912000111', 'SĐT chuẩn hoá 84… → 0…');
select throws_ok($$select public.hr_staff_save(null, 'Trùng SĐT', '0912000111', 'Lái xe điện', null, 'lai_xe', null, false, 5000, true, 'nam')$$, 'P0001', null, 'SĐT trùng bị từ chối');
select throws_ok($$select public.hr_staff_save(null, 'Thiếu giới tính', '0912000222', 'Lái xe điện', null, 'lai_xe', null, false, 5000, true)$$, 'P0001', 'Chọn giới tính (anh hoặc chị)', 'Thêm nhân sự không chọn giới tính bị từ chối');
select lives_ok($$select public.hr_staff_save('HR-L1', 'HR Lái', '0994000003', 'Lái xe', null, 'lai_xe', 'Tổ anh An', false, 5000, false, 'nu')$$, 'Sửa nhân sự sang Tổ anh An, giới tính chị được');
reset role;
select is((select gender from public.staff where code = 'HR-L1'), 'nu', 'Giới tính được lưu');
set local role authenticated;
select throws_ok($$select public.hr_staff_save(null, 'SĐT sai', '123', 'Lái xe điện', null, 'lai_xe', null, false, 5000, true, 'nam')$$, 'P0001', null, 'SĐT sai định dạng bị từ chối');
select throws_ok($$select public.hr_staff_save('HR-L1', 'HR Lái', '0994000003', 'Lái xe', null, 'lai_xe', 'Tổ lạ', false, 5000, false, 'nam')$$, 'P0001', null, 'Tổ không hợp lệ bị từ chối');
-- mã kích hoạt: xem 1 lần
create temp table _code as select public.hr_activation_code((select r ->> 'code' from _new)) as c;
select is((select length(c) from _code), 6, 'Mã kích hoạt 6 số');
select throws_ok(format($$select public.hr_activation_code(%L)$$, (select r ->> 'code' from _new)), 'P0001', null, 'Xem lần hai bị từ chối');
select lives_ok(format($$select public.hr_activation_reset(%L)$$, (select r ->> 'code' from _new)), 'Cấp lại mã');
select lives_ok(format($$select public.hr_activation_code(%L)$$, (select r ->> 'code' from _new)), 'Sau khi cấp lại xem được 1 lần nữa');
select throws_ok($$select public.hr_staff_set_active('HR-GD', false, 'thử')$$, 'P0001', null, 'Không tự khoá chính mình');
select throws_ok($$select public.hr_staff_set_active('HR-L1', false, '')$$, 'P0001', null, 'Khoá nhân sự phải có lý do');
select lives_ok($$select public.hr_staff_set_active('HR-L1', false, 'Nghỉ việc')$$, 'Khoá nhân sự có lý do');
reset role;
select is((select active from public.staff where code = 'HR-L1'), false, 'Nhân sự bị khoá (không xoá cứng)');
select is((select count(*)::int from public.change_log where op = 'ACTIVATION_VIEW' and new_data::text like '%' || (select c from _code) || '%'), 0, 'Nhật ký không chứa mã kích hoạt');
select is((select count(*)::int from public.staff where code = 'HR-L1'), 1, 'Nhân sự vẫn còn trong bảng');

-- không MFA: xem mã / đổi vai trò bị từ chối
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000801","role":"authenticated","aal":"aal1"}', true);
set local role authenticated;
select throws_ok(format($$select public.hr_activation_code(%L)$$, (select r ->> 'code' from _new)), '42501', null, 'Xem mã kích hoạt không MFA bị từ chối');
select throws_ok($$select public.hr_staff_save('HR-BV', 'HR Quầy', '0994000002', 'Bán vé', null, 'giam_doc', null, false, 5000, false, 'nam')$$, '42501', null, 'Đổi vai trò không MFA bị từ chối');
select throws_ok($$select public.pricing_save('T01', 'Gói', 'Nhóm 1', 60, 300000, 7, true, 'thử', false)$$, '42501', null, 'Sửa giá không MFA bị từ chối');
reset role;

-- ===== Quầy vé không đụng nhân sự / giá =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000802","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
select throws_ok($$select public.hr_staff_list()$$, '42501', null, 'Quầy vé không xem nhân sự');
select throws_ok($$select public.pricing_save('T01', 'Gói', 'Nhóm 1', 60, 300000, 7, true, 'thử', false)$$, '42501', null, 'Quầy vé không sửa giá');
select throws_ok($$select public.attendance_report()$$, '42501', null, 'Quầy vé không xem bảng chấm công');
reset role;

-- ===== Bảng giá =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000801","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
select throws_ok($$select public.pricing_save('T01', 'Gói', 'Nhóm 1', 60, 300500, 7, true, 'thử', false)$$, 'P0001', null, 'Giá không là bội số 1.000đ bị từ chối');
select throws_ok($$select public.pricing_save('T01', 'Gói', 'Nhóm 1', 60, 300000, 7, true, '', false)$$, 'P0001', null, 'Sửa giá thiếu lý do bị từ chối');
select lives_ok($$select public.pricing_save('T01', 'Gói đổi tên', 'Nhóm 1', 60, 320000, 7, true, 'Điều chỉnh giá', false)$$, 'Sửa giá có lý do + MFA');
reset role;
select is((select price from public.routes where code = 'T01'), 320000, 'Giá đã đổi');
select is((select count(*)::int from public.change_log where op = 'PRICING_EDIT' and row_key = 'T01' and old_data is not null), 1, 'Ghi trước/sau và lý do');

-- ===== Chấm công =====
-- Quầy vé tại Trần Văn Kỷ: được; xa: từ chối; giả distance_m: máy chủ ghi đè
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000802","role":"authenticated"}', true);
set local role authenticated;
select lives_ok($$select public.attendance_checkin('vao', 16.475690, 107.571145, 20)$$, 'Điểm danh vào ca đúng bãi xe');
select throws_ok($$select public.attendance_checkin('vao', 16.475690, 107.571145, 20)$$, 'P0001', null, 'Điểm danh vào ca lần hai bị từ chối');
select throws_ok($$select public.attendance_checkin('ra', 16.0, 108.0, 20)$$, 'P0001', null, 'Điểm danh ra ca ở xa bị từ chối');
select lives_ok($$select public.attendance_checkin('ra', 16.46877, 107.57833, 20)$$, 'Quầy vé ra ca trong Đại Nội được');
reset role;
select is((select distance_m from public.attendance where staff_code = 'HR-BV' and kind = 'vao'), 0, 'Khoảng cách do máy chủ tính');
select is((select note from public.attendance where staff_code = 'HR-BV' and kind = 'vao'), 'Bãi xe Trần Văn Kỷ', 'Nơi điểm danh do máy chủ ghi');
-- giả khoảng cách qua ghi thẳng bảng (bản legacy): trigger vẫn tính lại / từ chối
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000802","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$insert into public.attendance (kind, lat, lng, distance_m) values ('vao', 16.0, 108.0, 5)$$, '42501', null, 'Khai distance_m=5 nhưng ở xa → từ chối');
reset role;
-- lái xe không được dùng Đại Nội
update public.staff set active = true where code = 'HR-L1';
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000803","role":"authenticated"}', true);
set local role authenticated;
select throws_ok($$select public.attendance_checkin('vao', 16.4710, 107.5760, 20)$$, 'P0001', null, 'Lái xe không điểm danh trong Đại Nội (xa điểm Trường Thêm)');
reset role;

-- Báo cáo (giám đốc)
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000801","role":"authenticated","aal":"aal2"}', true);
set local role authenticated;
create temp table _rep as select public.attendance_report() as r;
select lives_ok($$select public.attendance_settings_save('08:00', 10, 200)$$, 'Giám đốc đổi cấu hình chấm công');
select throws_ok($$select public.attendance_settings_save('25:00', 10, 200)$$, 'P0001', null, 'Giờ vào ca sai bị từ chối');
reset role;
select is((select jsonb_array_length(r -> 'rows') >= 1 from _rep), true, 'Báo cáo ngày có dòng');
select is((select (e ->> 'days')::int from _rep, jsonb_array_elements(r -> 'month') e where e ->> 'code' = 'HR-BV'), 1, 'Tháng: quầy vé có 1 ngày công');

select * from finish();
rollback;
