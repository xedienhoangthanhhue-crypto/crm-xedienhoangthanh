-- 0005: phân quyền động (AGENTS 6, 7, 24). Giữ enum app_role + staff.role để legacy chạy song song.
-- Quyền hiệu lực = quyền của vai trò (staff.role) + vai trò phụ (user_roles) + 'to_truong' nếu is_leader
--                  + override 'allow' - override 'deny'. Không suy quyền từ email/SĐT/tên.

grant usage on schema private to authenticated;

create table public.modules (
  key  text primary key,
  name text not null
);

create table public.permissions (
  key        text primary key,
  module_key text not null references public.modules (key),
  name       text not null,
  sensitive  boolean not null default false   -- thao tác nhạy cảm: bắt buộc MFA (AAL2), AGENTS 15
);

create table public.roles (
  key       text primary key,                 -- trùng giá trị enum app_role, hoặc 'to_truong'
  name      text not null,
  is_system boolean not null default true
);

create table public.role_permissions (
  role_key text not null references public.roles (key) on delete cascade,
  perm_key text not null references public.permissions (key) on delete cascade,
  primary key (role_key, perm_key)
);

create table public.user_roles (
  staff_id bigint not null references public.staff (id) on delete cascade,
  role_key text not null references public.roles (key) on delete cascade,
  primary key (staff_id, role_key)
);

create table public.user_permission_overrides (
  staff_id   bigint not null references public.staff (id) on delete cascade,
  perm_key   text not null references public.permissions (key) on delete cascade,
  effect     text not null check (effect in ('allow', 'deny')),
  reason     text not null check (length(btrim(reason)) > 0),
  created_at timestamptz not null default now(),
  created_by text,
  primary key (staff_id, perm_key)
);

create table public.user_effective_permissions (
  staff_id bigint not null references public.staff (id) on delete cascade,
  perm_key text not null references public.permissions (key) on delete cascade,
  primary key (staff_id, perm_key)
);
create index user_effective_permissions_perm_idx on public.user_effective_permissions (perm_key);

-- ---------- Danh mục quyền (khớp src/shared/auth/permission-keys.ts — CI test) ----------
insert into public.modules (key, name) values
  ('ban_ve', 'Bán vé'), ('dieu_xe', 'Điều xe'), ('hang_luot', 'Hàng lượt'), ('doi_xe', 'Đội xe'),
  ('ctv', 'CTV & Hoa hồng'), ('tai_chinh', 'Tài chính'), ('nhan_su', 'Nhân sự'),
  ('bang_gia', 'Bảng giá'), ('bao_cao', 'Báo cáo'), ('cai_dat', 'Cài đặt');

-- permissions:begin
insert into public.permissions (key, module_key, name, sensitive) values
  ('ticket.sell',             'ban_ve',    'Bán vé', false),
  ('ticket.view',             'ban_ve',    'Xem đơn vé', false),
  ('ticket.cancel',           'ban_ve',    'Hủy đơn (cần lý do)', false),
  ('ticket.invoice',          'ban_ve',    'Xuất thông tin hóa đơn', false),
  ('dispatch.assign',         'dieu_xe',   'Giao xe cho đơn', false),
  ('dispatch.complete',       'dieu_xe',   'Hoàn tất chuyến / xe về', false),
  ('dispatch.overtime_waive', 'dieu_xe',   'Miễn / giảm bù giờ (cần lý do)', false),
  ('queue.self',              'hang_luot', 'Lái xe tự thao tác hàng lượt', false),
  ('queue.reorder',           'hang_luot', 'Sắp xếp hàng lượt', false),
  ('queue.pass_other',        'hang_luot', 'Chuyển lượt cho người khác', false),
  ('queue.confirm_swap',      'hang_luot', 'Xác nhận đổi xe / làm thay', false),
  ('fleet.view',              'doi_xe',    'Xem đội xe', false),
  ('fleet.edit',              'doi_xe',    'Sửa đội xe', false),
  ('fleet.gps',               'doi_xe',    'Xem định vị GPS', false),
  ('lead.create',             'ctv',       'CTV ghi khách giữ chỗ', false),
  ('lead.lookup',             'ctv',       'Quầy tra khách theo 3 số cuối', false),
  ('lead.report',             'ctv',       'Báo cáo khách CTV', false),
  ('commission.view_own',     'ctv',       'Xem hoa hồng của mình', false),
  ('commission.view_all',     'ctv',       'Xem hoa hồng tất cả', false),
  ('finance.mark_paid',       'tai_chinh', 'Đánh dấu đã thu', false),
  ('finance.reconcile',       'tai_chinh', 'Đối soát', false),
  ('finance.edit_money',      'tai_chinh', 'Sửa tiền sau khi chốt', true),
  ('expense.create',          'tai_chinh', 'Lập phiếu chi', false),
  ('expense.edit',            'tai_chinh', 'Sửa phiếu chi', false),
  ('expense.delete',          'tai_chinh', 'Xóa phiếu chi', false),
  ('hr.view',                 'nhan_su',   'Xem nhân sự', false),
  ('hr.edit',                 'nhan_su',   'Sửa nhân sự', false),
  ('hr.attendance_view',      'nhan_su',   'Xem chấm công', false),
  ('hr.activate_code',        'nhan_su',   'Xem / cấp mã kích hoạt', true),
  ('pricing.edit',            'bang_gia',  'Sửa bảng giá', true),
  ('report.view',             'bao_cao',   'Xem báo cáo', false),
  ('report.export',           'bao_cao',   'Xuất Excel (giới hạn dòng)', true),
  ('settings.roles',          'cai_dat',   'Đổi phân quyền', true),
  ('settings.bank_accounts',  'cai_dat',   'Sửa tài khoản ngân hàng', true),
  ('settings.general',        'cai_dat',   'Cấu hình chung', false),
  ('audit.view',              'cai_dat',   'Xem nhật ký thay đổi', false);
-- permissions:end

insert into public.roles (key, name) values
  ('giam_doc', 'Giám đốc'), ('ke_toan', 'Kế toán'), ('dieu_hanh', 'Điều hành'), ('ban_ve', 'Bán vé (quầy)'),
  ('lai_xe', 'Lái xe'), ('kinh_doanh', 'Kinh doanh'), ('ctv', 'Cộng tác viên'), ('ky_thuat', 'Kỹ thuật'),
  ('to_truong', 'Tổ trưởng (cộng thêm cho lái xe)');

-- Vai trò mặc định → quyền (mẫu LIKE; 02_DATABASE_PHAN_QUYEN.md §5)
insert into public.role_permissions (role_key, perm_key)
select m.role_key, p.key
from (values
  ('giam_doc', '%'),
  ('ke_toan', 'ticket.view'), ('ke_toan', 'finance.%'), ('ke_toan', 'expense.%'), ('ke_toan', 'report.%'),
  ('ke_toan', 'commission.view_all'), ('ke_toan', 'audit.view'), ('ke_toan', 'settings.bank_accounts'),
  ('dieu_hanh', 'ticket.sell'), ('dieu_hanh', 'ticket.view'), ('dieu_hanh', 'dispatch.%'), ('dieu_hanh', 'queue.%'),
  ('dieu_hanh', 'fleet.%'), ('dieu_hanh', 'expense.create'), ('dieu_hanh', 'lead.lookup'),
  ('ban_ve', 'ticket.sell'), ('ban_ve', 'ticket.view'), ('ban_ve', 'ticket.invoice'),
  ('ban_ve', 'dispatch.assign'), ('ban_ve', 'dispatch.complete'), ('ban_ve', 'finance.mark_paid'),
  ('ban_ve', 'queue.reorder'), ('ban_ve', 'queue.pass_other'), ('ban_ve', 'lead.lookup'),
  ('ban_ve', 'fleet.view'), ('ban_ve', 'fleet.gps'),
  ('lai_xe', 'queue.self'),
  ('to_truong', 'queue.reorder'), ('to_truong', 'queue.pass_other'), ('to_truong', 'queue.confirm_swap'),
  ('kinh_doanh', 'lead.create'), ('kinh_doanh', 'lead.report'), ('kinh_doanh', 'commission.view_all'),
  ('kinh_doanh', 'ticket.view'),
  ('ctv', 'lead.create'), ('ctv', 'commission.view_own'),
  ('ky_thuat', 'fleet.view'), ('ky_thuat', 'fleet.edit'), ('ky_thuat', 'expense.create')
) as m (role_key, pattern)
join public.permissions p on p.key like m.pattern
on conflict do nothing;

-- ---------- Dựng lại quyền hiệu lực ----------
create or replace function private.rebuild_user_permissions(p_staff bigint) returns void
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.user_effective_permissions where staff_id = p_staff;
  insert into public.user_effective_permissions (staff_id, perm_key)
  select p_staff, k.perm_key
  from (
    select rp.perm_key
      from public.staff s
      join public.role_permissions rp on rp.role_key = s.role::text
     where s.id = p_staff and s.active
    union
    select rp.perm_key
      from public.staff s
      join public.role_permissions rp on rp.role_key = 'to_truong'
     where s.id = p_staff and s.active and s.is_leader and s.role = 'lai_xe'
    union
    select rp.perm_key
      from public.staff s
      join public.user_roles ur on ur.staff_id = s.id
      join public.role_permissions rp on rp.role_key = ur.role_key
     where s.id = p_staff and s.active
    union
    select o.perm_key
      from public.user_permission_overrides o
      join public.staff s on s.id = o.staff_id
     where o.staff_id = p_staff and o.effect = 'allow' and s.active
  ) k
  where not exists (
    select 1 from public.user_permission_overrides d
     where d.staff_id = p_staff and d.perm_key = k.perm_key and d.effect = 'deny'
  );
end $$;

create or replace function private.rebuild_all_permissions() returns void
language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  for r in select id from public.staff loop
    perform private.rebuild_user_permissions(r.id);
  end loop;
end $$;

-- Trigger AFTER thường (không dùng UPDATE OF — AGENTS 25)
create or replace function private.tg_rebuild_for_staff() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'DELETE' then return old; end if;
  perform private.rebuild_user_permissions(new.id);
  return new;
end $$;
create trigger staff_rebuild_permissions after insert or update on public.staff
  for each row execute function private.tg_rebuild_for_staff();

create or replace function private.tg_rebuild_for_user_row() returns trigger
language plpgsql security definer set search_path = '' as $$
declare sid bigint := coalesce(case when tg_op = 'DELETE' then old.staff_id else new.staff_id end, 0);
begin
  perform private.rebuild_user_permissions(sid);
  return null;
end $$;
create trigger user_roles_rebuild after insert or update or delete on public.user_roles
  for each row execute function private.tg_rebuild_for_user_row();
create trigger user_overrides_rebuild after insert or update or delete on public.user_permission_overrides
  for each row execute function private.tg_rebuild_for_user_row();

create or replace function private.tg_rebuild_all() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform private.rebuild_all_permissions();
  return null;
end $$;
create trigger role_permissions_rebuild after insert or update or delete on public.role_permissions
  for each statement execute function private.tg_rebuild_all();

-- Dựng cho nhân viên đang có
select private.rebuild_all_permissions();

-- ---------- Kiểm quyền ----------
create or replace function private.has_perm(p_key text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1
      from public.staff s
      join public.user_effective_permissions e on e.staff_id = s.id
     where s.auth_user_id = auth.uid() and s.active and e.perm_key = p_key
  )
$$;

-- Dòng đầu của mọi RPC ghi (AGENTS 6). Quyền nhạy cảm cần AAL2 (MFA).
create or replace function private.assert_perm(p_key text) returns void
language plpgsql stable security definer set search_path = '' as $$
declare sens boolean;
begin
  if not private.has_perm(p_key) then
    raise exception 'Bạn không có quyền thực hiện thao tác này (%)', p_key using errcode = '42501';
  end if;
  select sensitive into sens from public.permissions where key = p_key;
  if coalesce(sens, false) and coalesce(auth.jwt() ->> 'aal', '') <> 'aal2' then
    raise exception 'Thao tác này cần xác thực 2 lớp (MFA)' using errcode = '42501';
  end if;
end $$;

-- Giao diện/Server đọc quyền của chính mình. Không xác định được → null (TỪ CHỐI).
create or replace function public.my_access() returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'staff_id', s.id,
    'code', s.code,
    'full_name', s.full_name,
    'role', s.role,
    'is_leader', s.is_leader,
    'permissions', coalesce((
      select jsonb_agg(e.perm_key order by e.perm_key)
        from public.user_effective_permissions e where e.staff_id = s.id), '[]'::jsonb),
    'aal', coalesce(auth.jwt() ->> 'aal', 'aal1')
  )
  from public.staff s
  where s.auth_user_id = auth.uid() and s.active
$$;

-- ---------- RLS ----------
alter table public.modules enable row level security;
alter table public.permissions enable row level security;
alter table public.roles enable row level security;
alter table public.role_permissions enable row level security;
alter table public.user_roles enable row level security;
alter table public.user_permission_overrides enable row level security;
alter table public.user_effective_permissions enable row level security;

create policy modules_read on public.modules for select to authenticated using (public.my_role() is not null);
create policy permissions_read on public.permissions for select to authenticated using (public.my_role() is not null);
create policy roles_read on public.roles for select to authenticated using (public.my_role() is not null);
create policy role_permissions_read on public.role_permissions for select to authenticated
  using (public.my_role() in ('giam_doc', 'ke_toan'));
create policy user_roles_read on public.user_roles for select to authenticated
  using (public.my_role() = 'giam_doc');
create policy overrides_read on public.user_permission_overrides for select to authenticated
  using (public.my_role() = 'giam_doc');
create policy effective_read_own on public.user_effective_permissions for select to authenticated
  using (staff_id = public.my_staff_id() or public.my_role() = 'giam_doc');

-- Ghi chỉ qua RPC (M13), không cấp quyền ghi trực tiếp
revoke all on public.modules, public.permissions, public.roles, public.role_permissions,
  public.user_roles, public.user_permission_overrides, public.user_effective_permissions
  from anon, authenticated;
grant select on public.modules, public.permissions, public.roles, public.role_permissions,
  public.user_roles, public.user_permission_overrides, public.user_effective_permissions to authenticated;

-- Nhật ký thay đổi quyền
create trigger log_role_permissions after insert or update or delete on public.role_permissions
  for each row execute function public.log_change();
create trigger log_user_roles after insert or update or delete on public.user_roles
  for each row execute function public.log_change();
create trigger log_user_overrides after insert or update or delete on public.user_permission_overrides
  for each row execute function public.log_change();

revoke execute on function public.my_access() from public, anon;
grant execute on function public.my_access() to authenticated;
revoke execute on function private.assert_perm(text), private.has_perm(text) from public, anon;
grant execute on function private.assert_perm(text), private.has_perm(text) to authenticated;
revoke execute on function private.rebuild_user_permissions(bigint), private.rebuild_all_permissions()
  from public, anon, authenticated;
