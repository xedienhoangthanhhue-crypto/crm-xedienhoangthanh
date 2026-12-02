-- 16. GÓI VÁ KHẨN (27/11/2026) — theo bản đề xuất tái cấu trúc, mục 7
--  (1) Khóa tiền ở MÁY CHỦ: giá vé, bù giờ, hoa hồng CTV do CSDL tính; cột gốc của đơn không sửa được
--  (2) Nhật ký thay đổi do CSDL tự ghi (trước/sau), người dùng không ghi/sửa/xóa được
--  (3) Đóng kho ảnh Fanpage đang để công khai (kho trống, không dùng)
-- Giám đốc + Kế toán vẫn sửa được mọi thứ (mọi lần sửa đều vào nhật ký).
-- Chạy 1 lần trong Supabase → SQL Editor → Run. Chạy lại nhiều lần cũng không sao.

-- ============ (1) KHÓA TIỀN TRÊN BẢNG ĐƠN ============
create or replace function orders_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  r     text := my_role()::text;
  p     int;
  d     int;
  otmin int;
  maxot int;
begin
  if r is null then return new; end if;              -- chạy tay trong SQL Editor / hệ thống

  if tg_op = 'INSERT' then
    -- Giá vé = bảng giá × số xe. Trình duyệt gửi số tiền nào cũng bị thay.
    select price into p from routes where code = new.route_code;
    if p is null then raise exception 'Gói % không có trong bảng giá', new.route_code; end if;
    new.vehicles_needed := greatest(1, coalesce(new.vehicles_needed, 1));
    new.amount          := p * new.vehicles_needed;
    new.overtime_min    := 0;
    new.overtime_amount := 0;
    new.ctv_commission  := 0;
    new.reconciled      := false;
    new.created_at      := now();
    new.created_by      := my_staff_id();
    return new;
  end if;

  -- UPDATE
  if r in ('giam_doc', 'ke_toan') then return new; end if;

  -- Cột gốc: không ai khác được đổi
  new.code := old.code;  new.created_at := old.created_at;  new.created_by := old.created_by;
  new.route_code := old.route_code;  new.vehicles_needed := old.vehicles_needed;
  new.ctv_code := old.ctv_code;  new.source := old.source;
  if old.started_at is not null then new.started_at := old.started_at; end if;

  -- Đã thu tiền: chỉ được chuyển Chưa thu → Đã thu (quầy/điều hành), không được bỏ "đã thu"
  if old.paid then
    new.paid := true;  new.payment_method := old.payment_method;
  elsif new.paid and r = 'lai_xe' then
    new.paid := false; new.payment_method := old.payment_method;
  elsif not new.paid then
    new.payment_method := old.payment_method;
  end if;

  -- Đối soát: chỉ Giám đốc / Kế toán được đánh dấu "đã đối soát"
  if new.reconciled and not old.reconciled then new.reconciled := false; end if;

  -- Hoàn tất chuyến: máy chủ tính trần bù giờ + hoa hồng CTV
  if new.status = 'Hoàn tất' and old.status is distinct from 'Hoàn tất' then
    new.ended_at := now();
    select price, duration_min into p, d from routes where code = old.route_code;
    if d is not null and d > 0 and old.started_at is not null then
      otmin := greatest(0, ceil(extract(epoch from now() - old.started_at) / 60)::int - d);
      maxot := (ceil(p::numeric / d * otmin * old.vehicles_needed / 1000) * 1000)::int;
    else
      otmin := 0; maxot := 0;
    end if;
    -- quầy được miễn/giảm bù giờ, nhưng không được ghi quá mức máy chủ tính
    new.overtime_min    := least(greatest(coalesce(new.overtime_min, 0), 0), otmin);
    new.overtime_amount := least(greatest(coalesce(new.overtime_amount, 0), 0), maxot);
    new.ctv_commission  := case when coalesce(old.ctv_code, '') <> ''
      then old.vehicles_needed * coalesce((select commission_per_car from staff where code = old.ctv_code), 0)
      else 0 end;
  else
    new.overtime_min := old.overtime_min;  new.overtime_amount := old.overtime_amount;
    new.ended_at := old.ended_at;          new.ctv_commission := old.ctv_commission;
  end if;

  -- Tiền đơn = tiền vé gốc + bù giờ (không ai tự gõ số tiền được)
  new.amount := (old.amount - old.overtime_amount) + new.overtime_amount;
  return new;
end $$;

drop trigger if exists orders_guard_trg on orders;
create trigger orders_guard_trg before insert or update on orders
  for each row execute function orders_guard();


-- ============ (2) NHẬT KÝ THAY ĐỔI DO CSDL TỰ GHI ============
create table if not exists change_log (
  id        bigint generated always as identity primary key,
  at        timestamptz not null default now(),
  actor     text,                 -- mã NV (null = chạy tay trong SQL Editor)
  actor_role text,
  tbl       text not null,
  row_key   text,
  op        text not null,        -- INSERT / UPDATE / DELETE
  old_data  jsonb,                -- UPDATE: chỉ các cột bị đổi
  new_data  jsonb
);
create index if not exists change_log_at_idx on change_log (at);
create index if not exists change_log_key_idx on change_log (tbl, row_key);

alter table change_log enable row level security;
drop policy if exists cl_read on change_log;
create policy cl_read on change_log for select to authenticated using (my_role() in ('giam_doc', 'ke_toan'));
revoke insert, update, delete on change_log from authenticated, anon;
grant select on change_log to authenticated;

create or replace function log_change() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  o jsonb := case when tg_op <> 'INSERT' then to_jsonb(old) - 'activation_code' end;
  n jsonb := case when tg_op <> 'DELETE' then to_jsonb(new) - 'activation_code' end;
  k text  := coalesce(n ->> 'code', o ->> 'code', n ->> 'key', o ->> 'key', n ->> 'id', o ->> 'id');
  oc jsonb; nc jsonb;
begin
  if tg_op = 'UPDATE' then
    select jsonb_object_agg(e.key, o -> e.key), jsonb_object_agg(e.key, e.value)
      into oc, nc
      from jsonb_each(n) e where (o -> e.key) is distinct from e.value;
    if oc is null then return null; end if;        -- không đổi gì
    o := oc; n := nc;
  end if;
  insert into change_log (actor, actor_role, tbl, row_key, op, old_data, new_data)
  values (my_code(), my_role()::text, tg_table_name, k, tg_op, o, n);
  return null;
end $$;

drop trigger if exists log_orders on orders;
create trigger log_orders after insert or update or delete on orders for each row execute function log_change();
drop trigger if exists log_routes on routes;
create trigger log_routes after insert or update or delete on routes for each row execute function log_change();
drop trigger if exists log_staff on staff;
create trigger log_staff after insert or update or delete on staff for each row execute function log_change();
drop trigger if exists log_settings on app_settings;
create trigger log_settings after insert or update or delete on app_settings for each row execute function log_change();
drop trigger if exists log_expenses on expenses;
create trigger log_expenses after insert or update or delete on expenses for each row execute function log_change();

-- Nhật ký cũ (audit_logs, do giao diện ghi): không ai sửa/xóa được
revoke update, delete on audit_logs from authenticated, anon;


-- ============ (3) ĐÓNG KHO ẢNH FANPAGE (đang trống, không dùng) ============
update storage.buckets set public = false where id = 'fb-media';
