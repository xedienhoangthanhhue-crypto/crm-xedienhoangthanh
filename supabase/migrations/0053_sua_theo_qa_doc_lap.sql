-- Sửa theo báo cáo kiểm thử độc lập 11/12/2026 (qa/bugs.md): QA-101…QA-110, QA-112.
-- Gốc chung: nhiều bảng cho người dùng ghi THẲNG qua API (bỏ qua hàm đã kiểm quyền). Thu hẹp: mọi ghi đi qua hàm RPC.

-- QA-101: bảng cài đặt chỉ ghi qua hàm (settings_general_save, ...) có kiểm quyền
drop policy if exists write_settings on public.app_settings;
revoke insert, update, delete on public.app_settings from authenticated;

-- QA-102: chốt ca chỉ qua shift_close
drop policy if exists ins_closings on public.shift_closings;
revoke insert, update, delete on public.shift_closings from authenticated;

-- QA-104: trạng thái xe đổi qua hàm có kiểm quyền (fleet_set_status, vehicle_mark_ready, nhận xe, ...), không PATCH thẳng
drop policy if exists upd_vehicles_ban_ve on public.vehicles;
drop policy if exists upd_vehicles_lai_xe on public.vehicles;
revoke update on public.vehicles from authenticated;

-- QA-109: nhật ký chỉ do trigger/hàm ghi, không cho người dùng chèn dòng tuỳ ý
drop policy if exists ins_audit on public.audit_logs;
revoke insert on public.audit_logs from authenticated;

-- QA-106: CTV và lái xe không đọc danh bạ nhân viên (SĐT, hoa hồng); chỉ đọc dòng của chính mình
drop policy if exists read_staff on public.staff;
create policy read_staff on public.staff for select
  using (public.my_role() is not null and (public.my_role() not in ('ctv', 'lai_xe') or code = public.my_code()));

-- QA-110: kho ảnh trả khách chỉ lái xe và quầy/điều hành/giám đốc được tải lên (CTV, kinh doanh, kế toán thì không)
drop policy if exists tra_khach_upload on storage.objects;
create policy tra_khach_upload on storage.objects for insert to authenticated
  with check (bucket_id = 'tra-khach' and public.my_role() in ('lai_xe', 'giam_doc', 'dieu_hanh', 'ban_ve'));

-- QA-105 / QA-108: hàm cũ không còn mở cho người chưa đăng nhập; road_order_create (đã thay bằng driver_road_order) bỏ hẳn
revoke execute on function public.road_order_create(integer, text, text) from public, anon, authenticated;
revoke execute on function public.queue_dispatch()                    from public, anon;
revoke execute on function public.queue_pass(text)                    from public, anon;
revoke execute on function public.queue_waiting_count()               from public, anon;
revoke execute on function public.set_staff_team(text, text)          from public, anon;
revoke execute on function public.order_add_dropoff_photo(text, text) from public, anon;
grant  execute on function public.queue_dispatch()                    to authenticated;
grant  execute on function public.queue_pass(text)                    to authenticated;
grant  execute on function public.queue_waiting_count()               to authenticated;
grant  execute on function public.set_staff_team(text, text)          to authenticated;
grant  execute on function public.order_add_dropoff_photo(text, text) to authenticated;

-- QA-107: người không phải nhân viên (my_code() NULL) không được lọt qua dòng kiểm quyền
CREATE OR REPLACE FUNCTION public.queue_pass(p_staff text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare d date := (now() at time zone 'Asia/Ho_Chi_Minh')::date; oc text; mycar text; st text;
begin
  if not (coalesce(is_queue_admin(), false) or coalesce(p_staff = my_code(), false)) then raise exception 'Không có quyền'; end if;
  perform pg_advisory_xact_lock(hashtext('queue_dispatch'));
  select order_code, car_code into oc, mycar from driver_status where day = d and staff_code = p_staff and state = 'toi_luot';
  if oc is null then return; end if;
  select status into st from orders where code = oc;
  perform set_config('app.queue_sys', '1', true);
  if st is distinct from 'Chờ điều xe' then
    if st = 'Đang chạy' then
      -- đoàn đã có xe khác đón khách: người nhường rút khỏi đơn
      update orders set
        driver_codes  = nullif(array_to_string(array_remove(string_to_array(replace(coalesce(driver_codes, ''), ' ', ''), ','), p_staff), ', '), ''),
        vehicle_codes = nullif(array_to_string(array_remove(string_to_array(replace(coalesce(vehicle_codes, ''), ' ', ''), ','), mycar), ', '), '')
        where code = oc;
    end if;
    update driver_status set state = 'cho', order_code = null, assigned_at = null, queued_at = clock_timestamp()
      where day = d and staff_code = p_staff;
    -- không còn xe nào của đoàn đang chạy → đơn tự hoàn tất
    if st = 'Đang chạy' and not exists (select 1 from driver_status where day = d and order_code = oc and state in ('toi_luot', 'dang_chay')) then
      perform set_config('app.queue_sys', '0', true);
      update orders set status = 'Hoàn tất' where code = oc and status = 'Đang chạy';
    end if;
    perform set_config('app.queue_sys', '0', true);
    perform queue_dispatch();
    return;
  end if;
  update driver_status set state = 'cho', order_code = null, assigned_at = null
    where day = d and order_code = oc and state = 'toi_luot' and staff_code <> p_staff;
  update driver_status set state = 'cho', order_code = null, assigned_at = null, queued_at = clock_timestamp()
    where day = d and staff_code = p_staff;
  update orders set driver_codes = null, vehicle_codes = null where code = oc and status = 'Chờ điều xe';
  perform set_config('app.queue_sys', '0', true);
  perform queue_dispatch();
end $function$;

-- QA-103 + QA-112: ảnh trả khách phải CÓ THẬT trong kho, do chính người gắn tải lên, tên chứa mã đơn + mã lái xe.
-- Trước đây chỉ kiểm tên → lái xe gắn "ảnh" bịa để chốt giờ trả sớm, né tiền bù giờ.
create or replace function public.order_add_dropoff_photo(p_code text, p_path text) returns void
language plpgsql security definer set search_path = '' as $$
declare me text := public.my_code();
begin
  if public.my_role() is null then raise exception 'Cần đăng nhập'; end if;
  if p_path !~ '^[A-Za-z0-9._/-]{5,200}$' then raise exception 'Đường dẫn ảnh không hợp lệ'; end if;
  if not exists (select 1 from public.orders where code = p_code
                   and (public.my_in_codes(driver_codes) or driver_id = public.my_staff_id() or public.is_queue_admin())) then
    raise exception 'Đơn này không phải của bạn';
  end if;
  if not exists (select 1 from storage.objects o
                  where o.bucket_id = 'tra-khach' and o.name = p_path
                    and (o.owner = auth.uid() or public.is_queue_admin())) then
    raise exception 'Chưa thấy ảnh trong kho. Chụp và gửi lại ảnh trả khách';
  end if;
  if not public.is_queue_admin() and position('/' || p_code || '_' || coalesce(me, '') || '_' in '/' || p_path) = 0 then
    raise exception 'Tên ảnh không khớp đơn và lái xe';
  end if;
  perform pg_advisory_xact_lock(hashtext('photo:' || p_code));
  perform set_config('app.queue_sys', '1', true);        -- cho phép ghi dropoff_at (giờ máy chủ)
  update public.orders set dropoff_photos = concat_ws(',', nullif(dropoff_photos, ''), p_path),
                           dropoff_at = case when status = 'Đang chạy' then now() else dropoff_at end
   where code = p_code;
  perform set_config('app.queue_sys', '0', true);
end $$;
