-- 14. PHIẾU CHI VẬN HÀNH: lưu lên hệ thống, ghi rõ người nhận tiền và từng món
-- Chạy 1 lần trong Supabase → SQL Editor → Run. Chạy lại nhiều lần cũng không sao.

create table if not exists expenses (
  id            bigint generated always as identity primary key,
  code          text unique not null,                 -- PC-yymmdd-hhmmss
  at            timestamptz not null default now(),   -- giờ MÁY CHỦ
  day           date not null default (now() at time zone 'Asia/Ho_Chi_Minh')::date,
  created_by    text,                                 -- mã NV lập phiếu (máy chủ ghi)
  title         text not null,                        -- nội dung / lý do chi
  category      text,                                 -- Sửa chữa xe / Sạc điện / Văn phòng phẩm / Ăn uống / Khác
  receiver      text not null,                        -- người nhận tiền
  receiver_phone text,
  car_code      text,                                 -- chi cho xe nào (nếu có)
  payment_method text not null default 'Tiền mặt',
  items         jsonb not null default '[]'::jsonb,   -- [{name, qty, unit, price}]
  total         bigint not null default 0,            -- máy chủ tự cộng từ items
  note          text
);
create index if not exists expenses_day_idx on expenses (day);

create or replace function expenses_fill() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    new.at := now();
    new.day := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
    new.created_by := my_code();
  else
    new.at := old.at; new.day := old.day; new.created_by := old.created_by; new.code := old.code;
  end if;
  new.total := coalesce((select sum(round(coalesce((i->>'qty')::numeric, 0) * coalesce((i->>'price')::numeric, 0)))
                         from jsonb_array_elements(new.items) i), 0);
  return new;
end $$;
drop trigger if exists expenses_fill_trg on expenses;
create trigger expenses_fill_trg before insert or update on expenses
  for each row execute function expenses_fill();

alter table expenses enable row level security;
drop policy if exists exp_read on expenses;
create policy exp_read on expenses for select to authenticated
  using (my_role() in ('giam_doc','dieu_hanh','ke_toan','ban_ve','ky_thuat'));
drop policy if exists exp_insert on expenses;
create policy exp_insert on expenses for insert to authenticated
  with check (my_role() in ('giam_doc','dieu_hanh','ke_toan','ban_ve','ky_thuat'));
drop policy if exists exp_update on expenses;
create policy exp_update on expenses for update to authenticated
  using (my_role() in ('giam_doc','ke_toan')) with check (my_role() in ('giam_doc','ke_toan'));
drop policy if exists exp_delete on expenses;
create policy exp_delete on expenses for delete to authenticated using (my_role() = 'giam_doc');
grant select, insert, update, delete on expenses to authenticated;
