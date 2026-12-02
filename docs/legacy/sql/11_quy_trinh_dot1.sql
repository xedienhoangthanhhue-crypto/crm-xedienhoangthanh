-- =====================================================================
-- ĐỢT 1 — CRM THEO QUY TRÌNH VẬN HÀNH (SOP quầy vé, SOP lái xe)
--  • Hóa đơn điện tử cho khách đoàn/HDV: tên công ty, MST, địa chỉ, SĐT
--  • Nhật ký lái xe: kiểm tra xe đầu ca, đổi xe, làm thay ca, khách dọc đường
-- Chạy 1 lần, sau file 09.
-- =====================================================================

-- ---------- Đơn: thông tin xuất hóa đơn + khách dọc đường ----------
alter table orders add column if not exists invoice_company text;
alter table orders add column if not exists invoice_tax_code text;
alter table orders add column if not exists invoice_address text;
alter table orders add column if not exists invoice_phone text;

-- ---------- Nhật ký lái xe trong ngày ----------
create table if not exists driver_events (
  id          bigint generated always as identity primary key,
  day         date not null default (now() at time zone 'Asia/Ho_Chi_Minh')::date,
  at          timestamptz not null default now(),
  staff_code  text not null,
  kind        text not null check (kind in ('kiem_xe','doi_xe','lam_thay','doc_duong')),
  car_code    text,
  ok          boolean,                 -- kiểm tra xe: true = xe ổn, false = báo hỏng
  data        jsonb not null default '{}'::jsonb,
  -- khách dọc đường: cho_duyet/da_duyet/tu_choi · đổi xe, làm thay ca: cho_xac_nhan/da_xac_nhan (Quy chế Điều 7.4)
  status      text check (status in ('cho_duyet','da_duyet','tu_choi','cho_xac_nhan','da_xac_nhan')),
  order_code  text,
  handled_by  text,
  handled_at  timestamptz
);
create index if not exists driver_events_day_idx on driver_events (day, staff_code);

-- Giờ và mã người gửi do MÁY CHỦ ghi; lái xe không sửa được của người khác
create or replace function driver_events_fill() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    new.at := now();
    new.day := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
    if not is_queue_admin() then new.staff_code := my_code(); end if;
    if new.kind = 'doc_duong' then new.status := 'cho_duyet';
    elsif new.kind in ('doi_xe','lam_thay') then new.status := 'cho_xac_nhan';
    else new.status := null; end if;
    new.handled_by := null; new.handled_at := null;
  else
    -- chỉ quầy/điều hành/leader được duyệt khách dọc đường
    if not is_queue_admin() then
      new.status := old.status; new.order_code := old.order_code;
      new.handled_by := old.handled_by; new.handled_at := old.handled_at;
    elsif new.status is distinct from old.status then
      new.handled_by := my_code(); new.handled_at := now();
    end if;
    new.at := old.at; new.day := old.day; new.staff_code := old.staff_code; new.kind := old.kind;
  end if;
  return new;
end $$;
drop trigger if exists driver_events_fill_trg on driver_events;
create trigger driver_events_fill_trg before insert or update on driver_events
  for each row execute function driver_events_fill();

alter table driver_events enable row level security;
drop policy if exists de_read on driver_events;
create policy de_read on driver_events for select to authenticated using (my_role() is not null);
drop policy if exists de_insert on driver_events;
create policy de_insert on driver_events for insert to authenticated
  with check (my_role() is not null and (is_queue_admin() or staff_code = my_code()));
drop policy if exists de_update on driver_events;
create policy de_update on driver_events for update to authenticated
  using (is_queue_admin() or staff_code = my_code())
  with check (is_queue_admin() or staff_code = my_code());
drop policy if exists de_delete on driver_events;
create policy de_delete on driver_events for delete to authenticated using (my_role() = 'giam_doc');
grant select, insert, update, delete on driver_events to authenticated;

do $$ begin
  alter publication supabase_realtime add table driver_events;
exception when duplicate_object then null; end $$;
