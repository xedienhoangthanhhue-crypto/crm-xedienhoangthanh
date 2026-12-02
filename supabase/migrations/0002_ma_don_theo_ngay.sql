-- 0002: mã đơn do máy chủ cấp, theo ngày giờ Việt Nam: HD-yymmdd-NNNN (AGENTS 20).
-- Tương thích ngược: legacy vẫn tự sinh mã ở client cho tới khi tắt; bảng mới không ảnh hưởng.

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table public.order_seq (
  day date primary key,
  last_n int not null default 0 check (last_n >= 0)
);
alter table public.order_seq enable row level security;
-- Không policy nào: chỉ hàm SECURITY DEFINER bên dưới đọc/ghi được.
revoke all on public.order_seq from anon, authenticated;

create or replace function public.next_order_code() returns text
language plpgsql security definer set search_path = '' as $$
declare
  d date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  n int;
begin
  if public.my_role() is null then
    raise exception 'Không có quyền' using errcode = '42501';
  end if;
  insert into public.order_seq as s (day, last_n) values (d, 1)
    on conflict (day) do update set last_n = s.last_n + 1
    returning s.last_n into n;
  return 'HD-' || to_char(d, 'YYMMDD') || '-' || lpad(n::text, 4, '0');
end $$;
revoke all on function public.next_order_code() from public, anon;
grant execute on function public.next_order_code() to authenticated;
