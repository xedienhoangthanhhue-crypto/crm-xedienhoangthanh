-- Chặn dò mã kích hoạt 6 số (rà soát độc lập 05/12/2026): đếm lần sai theo SĐT (đã chuẩn hoá).
-- 5 lần sai trong 30 phút → khoá 30 phút, trả cùng một câu để không lộ SĐT nào tồn tại.
-- Bảng nằm ở schema private; hai hàm gọi được từ Server Action (kể cả chưa đăng nhập) nhưng chỉ đọc/ghi bộ đếm.
create table if not exists private.activation_attempts (
  phone_norm text not null,
  at         timestamptz not null default now()
);
create index if not exists activation_attempts_idx on private.activation_attempts (phone_norm, at);
alter table private.activation_attempts enable row level security;

create or replace function public.activation_check(p_phone text) returns boolean
language plpgsql security definer set search_path = '' as $$
declare ph text := private.norm_phone(p_phone);
begin
  delete from private.activation_attempts where at < now() - interval '1 day';
  return (select count(*) from private.activation_attempts where phone_norm = ph and at > now() - interval '30 minutes') < 5;
end $$;

create or replace function public.activation_fail(p_phone text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  insert into private.activation_attempts (phone_norm) values (private.norm_phone(p_phone));
end $$;

revoke execute on function public.activation_check(text), public.activation_fail(text) from public;
grant execute on function public.activation_check(text), public.activation_fail(text) to anon, authenticated;
