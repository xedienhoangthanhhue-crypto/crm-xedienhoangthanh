-- 0003: Khách CTV giữ chỗ (M04). Ghi/đọc qua RPC ở migration của module; ở đây chỉ dựng bảng + RLS.
-- SĐT khách KHÔNG đọc được trực tiếp (AGENTS 13): thu hồi quyền select cột phone.

create table public.ctv_leads (
  id            uuid primary key default gen_random_uuid(),
  day           date not null default (now() at time zone 'Asia/Ho_Chi_Minh')::date,
  created_at    timestamptz not null default now(),
  ctv_code      text not null,
  customer_name text,
  phone         text not null,
  phone_last3   text generated always as (right(phone, 3)) stored,
  guests        int not null default 1 check (guests between 1 and 200),
  route_code    text references public.routes (code),
  note          text,
  status        text not null default 'moi' check (status in ('moi', 'da_mua', 'huy', 'het_han')),
  order_code    text,
  used_by       text,
  used_at       timestamptz,
  constraint ctv_leads_phone_digits check (phone ~ '^[0-9]{9,15}$')
);
create index ctv_leads_day_last3_idx on public.ctv_leads (day, phone_last3);
create index ctv_leads_ctv_idx on public.ctv_leads (ctv_code, day);
-- Một khách (SĐT) chỉ giữ chỗ 1 lần trong ngày khi còn "mới"
create unique index ctv_leads_day_phone_moi_uniq on public.ctv_leads (day, phone) where status = 'moi';

alter table public.ctv_leads enable row level security;

-- CTV thấy khách của mình; kinh doanh / quầy / điều hành / giám đốc / kế toán thấy tất cả (trừ cột SĐT)
create policy ctv_leads_read on public.ctv_leads for select to authenticated using (
  public.my_role() in ('giam_doc', 'ke_toan', 'dieu_hanh', 'ban_ve', 'kinh_doanh')
  or (public.my_role() = 'ctv' and ctv_code = public.my_code())
);

revoke all on public.ctv_leads from anon, authenticated;
grant select (id, day, created_at, ctv_code, customer_name, phone_last3, guests, route_code, note,
              status, order_code, used_by, used_at) on public.ctv_leads to authenticated;

create trigger log_ctv_leads after insert or update or delete on public.ctv_leads
  for each row execute function public.log_change();
