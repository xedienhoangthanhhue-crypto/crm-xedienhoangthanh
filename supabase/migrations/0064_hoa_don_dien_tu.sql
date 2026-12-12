-- M14 Hóa đơn điện tử Viettel SInvoice.
--  * Một hóa đơn cho một đoàn (group_id) hoặc một đơn lẻ. Chỉ khi mọi đơn (trừ đơn Hủy) Hoàn tất + đã thu.
--  * Tiền do máy chủ gom từ orders.amount; app chỉ chia trước thuế / thuế, DB kiểm tổng khớp.
--  * transactionUuid sinh ở DB một lần; gửi lại phải tra cứu trước, cách lần gửi trước >= 90 giây.
--  * Đơn đã có hóa đơn: không đổi tiền, không hủy (trigger).
--  * Tài khoản / mật khẩu Viettel KHÔNG nằm trong DB (biến môi trường máy chủ).

-- permissions:begin
insert into public.permissions (key, module_key, name, sensitive) values
  ('finance.einvoice_view',  'tai_chinh', 'Xem hóa đơn điện tử', false),
  ('finance.einvoice_issue', 'tai_chinh', 'Xuất hóa đơn điện tử (Viettel)', false)
on conflict (key) do nothing;
-- permissions:end
insert into public.role_permissions (role_key, perm_key) values
  ('giam_doc', 'finance.einvoice_view'), ('giam_doc', 'finance.einvoice_issue'),
  ('ke_toan',  'finance.einvoice_view'), ('ke_toan',  'finance.einvoice_issue')
on conflict do nothing;

-- cấu hình KHÔNG bí mật
insert into public.app_settings (key, value) values
  ('einvoice_vat_percent', null),
  ('einvoice_template_code', null),
  ('einvoice_series', null),
  ('einvoice_invoice_type', '1'),
  ('einvoice_seller_name', null),
  ('einvoice_seller_address', null)
on conflict (key) do nothing;

create table if not exists public.einvoices (
  id               bigint generated always as identity primary key,
  group_key        text not null,
  order_codes      text[] not null,
  transaction_uuid text not null unique check (length(transaction_uuid) between 10 and 36),
  status           text not null default 'dang_gui'
                   check (status in ('dang_gui', 'da_phat_hanh', 'chua_co_so', 'khong_ro', 'loi_du_lieu')),
  buyer_company    text not null,
  buyer_tax_code   text not null check (buyer_tax_code ~ '^[0-9]{10}(-[0-9]{3})?$'),
  buyer_address    text not null,
  buyer_email      text,
  total_before_tax bigint not null default 0,
  total_tax        bigint not null default 0,
  total_with_tax   bigint not null default 0,
  vat_percent      numeric not null,
  payload          jsonb not null default '{}'::jsonb,
  invoice_no       text,
  reservation_code text,
  issued_at        timestamptz,
  error_code       text,
  error_text       text,
  attempts         int not null default 0,
  last_sent_at     timestamptz,
  created_at       timestamptz not null default now(),
  created_by       text not null
);
create unique index if not exists einvoices_group_uniq on public.einvoices (group_key);
create index if not exists einvoices_status_idx on public.einvoices (status) where status <> 'da_phat_hanh';

alter table public.einvoices enable row level security;
drop policy if exists einvoices_read on public.einvoices;
create policy einvoices_read on public.einvoices for select to authenticated
  using (private.has_perm('finance.einvoice_view'));
revoke all on public.einvoices from anon, authenticated;
grant select on public.einvoices to authenticated;
-- không có policy / quyền ghi: chỉ ghi qua RPC SECURITY DEFINER

-- ---------- lưu cấu hình ----------
create or replace function public.einvoice_save_settings(p_vat numeric, p_template text, p_series text,
  p_seller_name text, p_seller_address text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform private.assert_perm('finance.einvoice_issue');
  if p_vat is null or p_vat < 0 or p_vat > 10 then raise exception 'Thuế suất phải từ 0 đến 10 (%%)'; end if;
  if length(btrim(coalesce(p_template, ''))) < 1 or length(btrim(coalesce(p_series, ''))) < 1 then
    raise exception 'Nhập mẫu số và ký hiệu hóa đơn (lấy trên web SInvoice)';
  end if;
  if length(btrim(coalesce(p_seller_name, ''))) < 3 or length(btrim(coalesce(p_seller_address, ''))) < 3 then
    raise exception 'Nhập tên và địa chỉ bên bán';
  end if;
  insert into public.app_settings (key, value, updated_at) values
    ('einvoice_vat_percent', p_vat::text, now()),
    ('einvoice_template_code', btrim(p_template), now()),
    ('einvoice_series', btrim(p_series), now()),
    ('einvoice_seller_name', btrim(p_seller_name), now()),
    ('einvoice_seller_address', btrim(p_seller_address), now())
  on conflict (key) do update set value = excluded.value, updated_at = excluded.updated_at;
end $$;

-- ---------- danh sách: đoàn đủ điều kiện + hóa đơn đã có + cấu hình ----------
create or replace function public.einvoice_list(p_from date default null, p_to date default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_to date := coalesce(p_to, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
  v_from date := coalesce(p_from, coalesce(p_to, (now() at time zone 'Asia/Ho_Chi_Minh')::date) - 31);
begin
  perform private.assert_perm('finance.einvoice_view');
  return jsonb_build_object(
    'settings', (select coalesce(jsonb_object_agg(s.key, s.value), '{}'::jsonb) from public.app_settings s where s.key like 'einvoice\_%'),
    'eligible', coalesce((
      select jsonb_agg(x order by x.day desc, x.group_key)
        from (
          select coalesce(o.group_id::text, o.code) as group_key,
                 (min(o.created_at) at time zone 'Asia/Ho_Chi_Minh')::date as day,
                 array_agg(o.code order by o.code) as order_codes,
                 min(o.invoice_company) as company, min(o.invoice_tax_code) as tax_code, min(o.invoice_address) as address,
                 sum(o.amount)::bigint as total, sum(o.guests)::int as guests
            from public.orders o
           where o.status <> 'Hủy'
             and (o.created_at at time zone 'Asia/Ho_Chi_Minh')::date between v_from and v_to
             and coalesce(btrim(o.invoice_company), '') <> '' and coalesce(btrim(o.invoice_tax_code), '') <> ''
           group by coalesce(o.group_id::text, o.code)
          having bool_and(o.status = 'Hoàn tất' and o.paid)
             and not exists (select 1 from public.einvoices e where e.group_key = coalesce(o.group_id::text, o.code))
        ) x
    ), '[]'::jsonb),
    'invoices', coalesce((
      select jsonb_agg(jsonb_build_object('id', e.id, 'group_key', e.group_key, 'order_codes', e.order_codes, 'status', e.status,
               'buyer_company', e.buyer_company, 'buyer_tax_code', e.buyer_tax_code, 'buyer_address', e.buyer_address, 'buyer_email', e.buyer_email, 'total_with_tax', e.total_with_tax,
               'invoice_no', e.invoice_no, 'reservation_code', e.reservation_code, 'error_code', e.error_code,
               'error_text', e.error_text, 'created_at', e.created_at, 'last_sent_at', e.last_sent_at, 'attempts', e.attempts)
             order by e.created_at desc)
        from (select * from public.einvoices order by created_at desc limit 200) e
    ), '[]'::jsonb),
    'now', now()
  );
end $$;

-- ---------- bước 1: khóa đoàn, gom dữ liệu ----------
create or replace function public.einvoice_prepare(p_group_key text, p_company text, p_tax_code text,
  p_address text, p_email text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  e public.einvoices%rowtype;
  v_tax text := regexp_replace(coalesce(p_tax_code, ''), '\s', '', 'g');
  v_company text := btrim(coalesce(p_company, ''));
  v_address text := btrim(coalesce(p_address, ''));
  v_email text := nullif(btrim(coalesce(p_email, '')), '');
  v_codes text[];
  v_bad int;
  v_total bigint;
  v_set jsonb;
  v_vat numeric;
begin
  perform private.assert_perm('finance.einvoice_issue');
  if v_tax !~ '^[0-9]{10}(-[0-9]{3})?$' then raise exception 'Mã số thuế phải 10 số (hoặc 10 số - 3 số chi nhánh)'; end if;
  if length(v_company) < 3 then raise exception 'Nhập tên công ty người mua'; end if;
  if length(v_address) < 3 then raise exception 'Nhập địa chỉ người mua'; end if;
  if v_email is not null and v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'Email nhận hóa đơn sai định dạng'; end if;
  perform pg_advisory_xact_lock(hashtext('einvoice:' || p_group_key));

  select * into e from public.einvoices where group_key = p_group_key;
  if found then
    if e.status = 'da_phat_hanh' then raise exception 'Đoàn này đã có hóa đơn số %', coalesce(e.invoice_no, '?'); end if;
    if e.status <> 'loi_du_lieu' then raise exception 'Đang chờ kết quả từ Viettel, bấm Kiểm tra lại'; end if;
    -- Viettel đã từ chối (chắc chắn chưa tạo hóa đơn): cho gửi lại với ĐÚNG uuid cũ
    update public.einvoices set buyer_company = v_company, buyer_tax_code = v_tax, buyer_address = v_address,
           buyer_email = v_email, status = 'dang_gui', attempts = attempts + 1, last_sent_at = now(),
           error_code = null, error_text = null
     where id = e.id returning * into e;
    v_codes := e.order_codes;
  else
    select array_agg(o.code order by o.code) into v_codes
      from public.orders o where coalesce(o.group_id::text, o.code) = p_group_key and o.status <> 'Hủy';
    if v_codes is null then raise exception 'Không tìm thấy đơn của đoàn này'; end if;
    perform 1 from public.orders o where o.code = any(v_codes) for update;
    select count(*) into v_bad from public.orders o where o.code = any(v_codes) and not (o.status = 'Hoàn tất' and o.paid);
    if v_bad > 0 then raise exception 'Còn % đơn của đoàn chưa Hoàn tất hoặc chưa thu tiền, chưa xuất hóa đơn được', v_bad; end if;
  end if;

  select coalesce(jsonb_object_agg(s.key, s.value), '{}'::jsonb) into v_set from public.app_settings s where s.key like 'einvoice\_%';
  if coalesce(v_set ->> 'einvoice_vat_percent', '') = '' or coalesce(v_set ->> 'einvoice_template_code', '') = ''
     or coalesce(v_set ->> 'einvoice_series', '') = '' or coalesce(v_set ->> 'einvoice_seller_name', '') = ''
     or coalesce(v_set ->> 'einvoice_seller_address', '') = '' then
    raise exception 'Chưa cấu hình hóa đơn: điền thuế suất, mẫu số, ký hiệu, tên và địa chỉ bên bán ở phần Cài đặt hóa đơn';
  end if;
  v_vat := (v_set ->> 'einvoice_vat_percent')::numeric;
  select coalesce(sum(amount), 0) into v_total from public.orders where code = any(v_codes);
  if v_total <= 0 then raise exception 'Đoàn này tổng tiền bằng 0, không xuất hóa đơn'; end if;

  if e.id is null then
    insert into public.einvoices (group_key, order_codes, transaction_uuid, buyer_company, buyer_tax_code, buyer_address,
                                  buyer_email, vat_percent, attempts, last_sent_at, created_by)
    values (p_group_key, v_codes, gen_random_uuid()::text, v_company, v_tax, v_address, v_email, v_vat, 1, now(), public.my_code())
    returning * into e;
  end if;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'einvoices', e.id::text, 'EINVOICE_PREPARE',
          jsonb_build_object('group_key', p_group_key, 'orders', v_codes));

  return jsonb_build_object(
    'id', e.id, 'transaction_uuid', e.transaction_uuid, 'vat', v_vat,
    'template_code', v_set ->> 'einvoice_template_code', 'series', v_set ->> 'einvoice_series',
    'invoice_type', coalesce(v_set ->> 'einvoice_invoice_type', '1'),
    'seller_name', v_set ->> 'einvoice_seller_name', 'seller_address', v_set ->> 'einvoice_seller_address',
    'buyer', jsonb_build_object('company', e.buyer_company, 'tax_code', e.buyer_tax_code, 'address', e.buyer_address, 'email', e.buyer_email),
    'lines', (select jsonb_agg(jsonb_build_object('order_code', o.code, 'route_name', coalesce(r.name, o.route_code),
                'ticket', o.amount - o.overtime_amount, 'overtime', o.overtime_amount, 'method', o.payment_method) order by o.code)
                from public.orders o left join public.routes r on r.code = o.route_code where o.code = any(v_codes))
  );
end $$;

-- ---------- bước 1b: lưu payload; DB kiểm tổng khớp tiền đã thu ----------
create or replace function public.einvoice_set_payload(p_id bigint, p_payload jsonb, p_before_tax bigint, p_tax bigint, p_with_tax bigint) returns void
language plpgsql security definer set search_path = '' as $$
declare e public.einvoices%rowtype; v_sum bigint;
begin
  perform private.assert_perm('finance.einvoice_issue');
  select * into e from public.einvoices where id = p_id for update;
  if not found then raise exception 'Không tìm thấy hóa đơn'; end if;
  if e.status <> 'dang_gui' then raise exception 'Hóa đơn này không ở trạng thái đang gửi'; end if;
  select coalesce(sum(amount), 0) into v_sum from public.orders where code = any(e.order_codes);
  if p_with_tax <> v_sum then raise exception 'Tổng hóa đơn % khác tổng tiền đã thu % của các đơn', p_with_tax, v_sum; end if;
  if p_before_tax + p_tax <> p_with_tax then raise exception 'Tiền trước thuế + thuế khác tổng cộng'; end if;
  if (p_payload -> 'summarizeInfo' ->> 'totalAmountWithTax')::bigint is distinct from p_with_tax then
    raise exception 'Tổng trong nội dung hóa đơn không khớp';
  end if;
  if p_payload::text like '%buyerPhoneNumber%' then raise exception 'Hóa đơn không được chứa SĐT người mua'; end if;
  update public.einvoices set payload = p_payload, total_before_tax = p_before_tax, total_tax = p_tax, total_with_tax = p_with_tax
   where id = p_id;
end $$;

-- ---------- bước 3: ghi kết quả Viettel ----------
create or replace function public.einvoice_record(p_id bigint, p_result jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare e public.einvoices%rowtype; v_kind text := p_result ->> 'kind';
begin
  perform private.assert_perm('finance.einvoice_issue');
  select * into e from public.einvoices where id = p_id for update;
  if not found then raise exception 'Không tìm thấy hóa đơn'; end if;
  if e.status = 'da_phat_hanh' then return; end if;  -- không lùi trạng thái
  if v_kind = 'ok' then
    update public.einvoices set status = 'da_phat_hanh', invoice_no = left(p_result ->> 'invoice_no', 40),
           reservation_code = left(p_result ->> 'reservation_code', 80), issued_at = now(), error_code = null, error_text = null
     where id = p_id;
  elsif v_kind = 'no_number' then
    update public.einvoices set status = 'chua_co_so', reservation_code = left(p_result ->> 'reservation_code', 80) where id = p_id;
  elsif v_kind = 'unknown' then
    update public.einvoices set status = 'khong_ro', error_code = left(p_result ->> 'error_code', 60), error_text = left(p_result ->> 'error_text', 300) where id = p_id;
  elsif v_kind = 'rejected' then
    update public.einvoices set status = 'loi_du_lieu', error_code = left(p_result ->> 'error_code', 60), error_text = left(p_result ->> 'error_text', 300) where id = p_id;
  else
    raise exception 'Kết quả không hợp lệ';
  end if;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'einvoices', p_id::text, 'EINVOICE',
          jsonb_build_object('kind', v_kind, 'invoice_no', p_result ->> 'invoice_no'));
end $$;

-- ---------- Kiểm tra lại: chỉ khi đã qua 90 giây kể từ lần gửi cuối ----------
create or replace function public.einvoice_recheck_ticket(p_id bigint) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare e public.einvoices%rowtype; v_wait int;
begin
  perform private.assert_perm('finance.einvoice_issue');
  select * into e from public.einvoices where id = p_id for update;
  if not found then raise exception 'Không tìm thấy hóa đơn'; end if;
  if e.status not in ('dang_gui', 'chua_co_so', 'khong_ro') then raise exception 'Hóa đơn này không cần kiểm tra lại'; end if;
  v_wait := ceil(90 - extract(epoch from (now() - coalesce(e.last_sent_at, e.created_at))))::int;
  if v_wait > 0 then raise exception 'Chờ thêm % giây rồi bấm Kiểm tra lại', v_wait; end if;
  update public.einvoices set last_sent_at = now(), attempts = attempts + 1 where id = p_id;
  return jsonb_build_object('id', e.id, 'status', e.status, 'transaction_uuid', e.transaction_uuid, 'payload', e.payload,
                            'has_payload', e.payload <> '{}'::jsonb, 'invoice_no', e.invoice_no);
end $$;

-- ---------- đọc một hóa đơn để tải PDF ----------
create or replace function public.einvoice_get(p_id bigint) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare e public.einvoices%rowtype;
begin
  perform private.assert_perm('finance.einvoice_view');
  select * into e from public.einvoices where id = p_id;
  if not found then raise exception 'Không tìm thấy hóa đơn'; end if;
  return jsonb_build_object('id', e.id, 'status', e.status, 'invoice_no', e.invoice_no, 'transaction_uuid', e.transaction_uuid,
                            'template_code', e.payload -> 'generalInvoiceInfo' ->> 'templateCode');
end $$;

-- ---------- khóa tiền / hủy đơn đã có hóa đơn (AFTER UPDATE, không đụng trigger BEFORE tính tiền) ----------
create or replace function private.orders_einvoice_lock() returns trigger
language plpgsql security definer set search_path = '' as $$
declare inv public.einvoices%rowtype;
begin
  if new.amount is distinct from old.amount or (new.status = 'Hủy' and old.status <> 'Hủy') then
    select * into inv from public.einvoices where new.code = any(order_codes) limit 1;
    if found then
      raise exception 'Đơn % đã xuất hóa đơn điện tử%, không đổi tiền / hủy được. Cần lập hóa đơn điều chỉnh hoặc thay thế',
        new.code, coalesce(' số ' || inv.invoice_no, '');
    end if;
  end if;
  return null;
end $$;
drop trigger if exists orders_zzz_einvoice_lock on public.orders;
create trigger orders_zzz_einvoice_lock after update on public.orders
  for each row execute function private.orders_einvoice_lock();

revoke execute on function public.einvoice_save_settings(numeric, text, text, text, text), public.einvoice_list(date, date),
  public.einvoice_prepare(text, text, text, text, text), public.einvoice_set_payload(bigint, jsonb, bigint, bigint, bigint),
  public.einvoice_record(bigint, jsonb), public.einvoice_recheck_ticket(bigint), public.einvoice_get(bigint) from public, anon;
grant execute on function public.einvoice_save_settings(numeric, text, text, text, text), public.einvoice_list(date, date),
  public.einvoice_prepare(text, text, text, text, text), public.einvoice_set_payload(bigint, jsonb, bigint, bigint, bigint),
  public.einvoice_record(bigint, jsonb), public.einvoice_recheck_ticket(bigint), public.einvoice_get(bigint) to authenticated;
