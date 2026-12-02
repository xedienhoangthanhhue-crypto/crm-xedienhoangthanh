-- =====================================================================
-- PHIẾU THU TỰ ĐỘNG: lưu thông tin tài khoản ngân hàng nhận chuyển khoản
-- (in mã VietQR trên phiếu thu). Chạy 1 lần, sau các file 01–07.
-- =====================================================================
create table if not exists app_settings (
  key        text primary key,
  value      text,
  updated_at timestamptz not null default now()
);
alter table app_settings enable row level security;

drop policy if exists read_settings on app_settings;
create policy read_settings on app_settings for select to authenticated using (true);

drop policy if exists write_settings on app_settings;
create policy write_settings on app_settings for all to authenticated
  using (my_role() in ('giam_doc','ke_toan'))
  with check (my_role() in ('giam_doc','ke_toan'));

grant select, insert, update on app_settings to authenticated;

-- ---------- ĐIỂM DANH BẰNG ĐỊNH VỊ (bãi xe Trần Văn Kỳ) ----------
create table if not exists attendance (
  id          bigint generated always as identity primary key,
  staff_code  text,                                  -- tự điền theo người đăng nhập
  kind        text not null check (kind in ('vao','ra')),   -- vào ca / tan ca
  at          timestamptz not null default now(),    -- giờ MÁY CHỦ, nhân viên không sửa được
  lat         double precision,
  lng         double precision,
  accuracy_m  int,
  distance_m  int,                                   -- cách bãi xe bao nhiêu mét
  note        text
);
create index if not exists attendance_at_idx on attendance (at);

-- Giờ và người điểm danh luôn do hệ thống điền (chống sửa giờ trên điện thoại)
create or replace function attendance_fill() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.at := now();
  new.staff_code := (select code from staff where id = my_staff_id());
  if new.staff_code is null then raise exception 'Tài khoản chưa gắn nhân viên'; end if;
  return new;
end $$;
drop trigger if exists attendance_fill_trg on attendance;
create trigger attendance_fill_trg before insert on attendance for each row execute function attendance_fill();

alter table attendance enable row level security;
drop policy if exists att_insert on attendance;
create policy att_insert on attendance for insert to authenticated with check (my_role() is not null);
drop policy if exists att_read on attendance;
create policy att_read on attendance for select to authenticated using (
  my_role() in ('giam_doc','ke_toan','dieu_hanh')
  or staff_code = (select code from staff where id = my_staff_id())
);
drop policy if exists att_delete on attendance;
create policy att_delete on attendance for delete to authenticated using (my_role() = 'giam_doc');
grant select, insert, delete on attendance to authenticated;

-- ---------- BÁN NHANH: quầy vé tự giao xe ----------
-- Nhân viên bán vé được cập nhật trạng thái xe (giao xe / xe về), không được xóa xe
drop policy if exists upd_vehicles_ban_ve on vehicles;
create policy upd_vehicles_ban_ve on vehicles for update
  using (my_role() = 'ban_ve') with check (my_role() = 'ban_ve');
