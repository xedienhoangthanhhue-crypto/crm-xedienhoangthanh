-- =====================================================================
-- ĐĂNG NHẬP BẰNG SỐ ĐIỆN THOẠI + MẬT KHẨU (kích hoạt bằng mã 6 số)
-- Chạy SAU 01 và 02. Chạy 1 lần.
--
-- Cách hoạt động:
--  1. Mỗi nhân viên có 1 "mã kích hoạt" 6 số (cột activation_code trong bảng staff).
--  2. Lần đầu vào web, nhân viên chọn "Kích hoạt tài khoản", nhập SĐT + mã kích hoạt
--     + tự đặt mật khẩu. Hệ thống chỉ chấp nhận khi SĐT và mã khớp đúng 1 nhân viên.
--  3. Kích hoạt xong, mã tự xóa. Từ đó đăng nhập bằng SĐT + mật khẩu.
--  Quên mật khẩu: xem hướng dẫn ở cuối file.
-- =====================================================================

alter table staff add column if not exists activation_code text;

-- Mỗi SĐT chỉ thuộc 1 nhân viên
create unique index if not exists staff_phone_uniq
  on staff ((regexp_replace(phone, '\D', '', 'g')))
  where phone is not null and phone <> '';

-- Sinh mã kích hoạt cho mọi người chưa có tài khoản
update staff
   set activation_code = lpad((floor(random() * 1000000))::int::text, 6, '0')
 where auth_user_id is null;

-- Nhân viên đăng nhập KHÔNG được xem mã kích hoạt của người khác
revoke select on staff from anon, authenticated;
grant select (id, code, full_name, phone, dept, job_title, role, team, active, auth_user_id, created_at)
  on staff to authenticated;

-- Tự gắn tài khoản đăng nhập vào đúng nhân viên khi kích hoạt
create or replace function public.link_staff_on_signup()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_phone text := regexp_replace(coalesce(new.raw_user_meta_data->>'phone', ''), '\D', '', 'g');
  v_code  text := coalesce(new.raw_user_meta_data->>'code', '');
  v_id    bigint;
begin
  select id into v_id
    from staff
   where regexp_replace(coalesce(phone, ''), '\D', '', 'g') = v_phone
     and v_phone <> ''
     and activation_code = v_code
     and auth_user_id is null
     and active
   limit 1;

  if v_id is null then
    raise exception 'Sai so dien thoai hoac ma kich hoat';
  end if;

  update staff set auth_user_id = new.id, activation_code = null where id = v_id;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created_link_staff on auth.users;
create trigger on_auth_user_created_link_staff
  after insert on auth.users
  for each row execute function public.link_staff_on_signup();

-- =====================================================================
-- XEM MÃ KÍCH HOẠT ĐỂ PHÁT CHO NHÂN VIÊN (chạy riêng khi cần):
--   select code, full_name, phone, activation_code from staff
--   where auth_user_id is null order by code;
--
-- NHÂN VIÊN QUÊN MẬT KHẨU (chạy riêng, thay NS-11 bằng mã nhân viên):
--   1) Authentication > Users > tìm người đó > Delete user
--   2) update staff set activation_code = lpad((floor(random()*1000000))::int::text, 6, '0')
--      where code = 'NS-11';
--   3) Đưa mã mới cho nhân viên kích hoạt lại.
-- =====================================================================
