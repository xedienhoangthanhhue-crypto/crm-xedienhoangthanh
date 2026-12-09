-- Công tắc xác thực 2 lớp (chủ chốt 09/12/2026: tạm tắt vì chưa cần).
-- Công tắc nằm ở schema private, KHÔNG đọc/ghi được qua API; mặc định là BẬT (không có dòng nào).
-- Tắt:  insert into private.switches (key, value) values ('mfa', 'off') on conflict (key) do update set value = 'off';
-- Bật lại:  delete from private.switches where key = 'mfa';
create table if not exists private.switches (key text primary key, value text not null);
alter table private.switches enable row level security;
revoke all on private.switches from public, anon, authenticated;

create or replace function private.assert_perm(p_key text) returns void
language plpgsql stable security definer set search_path = '' as $$
declare sens boolean;
begin
  if not private.has_perm(p_key) then
    raise exception 'Bạn không có quyền thực hiện thao tác này (%)', p_key using errcode = '42501';
  end if;
  select sensitive into sens from public.permissions where key = p_key;
  if coalesce(sens, false) and coalesce(auth.jwt() ->> 'aal', '') <> 'aal2'
     and not exists (select 1 from private.switches where key = 'mfa' and value = 'off') then
    raise exception 'Thao tác này cần xác thực 2 lớp (MFA)' using errcode = '42501';
  end if;
end $$;
