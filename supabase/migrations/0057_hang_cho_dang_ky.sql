-- Hàng chờ đăng ký: khách đăng ký trước, hết xe thì xếp hàng, xe về thì gọi khách mua vé.
-- Khác "Khách chờ xe" (khách đã mua vé). SĐT đầy đủ chỉ lộ khi quầy bấm "Gọi" (giới hạn tần suất + nhật ký).

-- permissions:begin
insert into public.permissions (key, module_key, name, sensitive) values
  ('waitlist.manage', 'ban_ve', 'Hàng chờ đăng ký: ghi, gọi, bỏ qua, hủy', false)
on conflict (key) do nothing;
-- permissions:end
insert into public.role_permissions (role_key, perm_key) values
  ('giam_doc', 'waitlist.manage'), ('dieu_hanh', 'waitlist.manage'), ('ban_ve', 'waitlist.manage')
on conflict do nothing;

create table if not exists public.waitlist (
  id            uuid primary key default gen_random_uuid(),
  day           date not null default (now() at time zone 'Asia/Ho_Chi_Minh')::date,
  seq           int  not null,
  created_at    timestamptz not null default now(),
  created_by    text,
  customer_name text,
  phone         text not null check (phone ~ '^0[0-9]{9}$'),
  guests        int  not null check (guests between 1 and 99),
  note          text,
  status        text not null default 'cho' check (status in ('cho', 'da_goi', 'da_mua', 'bo_qua', 'huy', 'het_han')),
  called_at     timestamptz,
  called_by     text,
  hold_until    timestamptz,
  closed_reason text,
  order_code    text,
  unique (day, seq)
);
create index if not exists waitlist_day_status_idx on public.waitlist (day, status, seq);
-- một SĐT chỉ đứng một chỗ trong hàng mỗi ngày
create unique index if not exists waitlist_day_phone_open_uniq on public.waitlist (day, phone) where status in ('cho', 'da_goi');

alter table public.waitlist enable row level security;
-- không cấp quyền đọc trực tiếp: mọi thứ qua RPC (RLS bật, không có policy cho authenticated)
revoke all on public.waitlist from anon, authenticated;

-- ---------- đăng ký ----------
create or replace function public.waitlist_add(p_phone text, p_guests int, p_name text default null, p_note text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_day date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_phone text := regexp_replace(coalesce(p_phone, ''), '\D', '', 'g');
  v_seq int; v_id uuid;
begin
  perform private.assert_perm('waitlist.manage');
  if v_phone like '84%' and length(v_phone) >= 11 then v_phone := '0' || substr(v_phone, 3); end if;
  if v_phone !~ '^0[0-9]{9}$' then raise exception 'Số điện thoại khách chưa đúng (10 số, bắt đầu bằng 0)'; end if;
  if p_guests is null or p_guests < 1 or p_guests > 99 then raise exception 'Số khách phải từ 1 đến 99'; end if;
  if exists (select 1 from public.waitlist where day = v_day and phone = v_phone and status in ('cho', 'da_goi')) then
    raise exception 'Khách này đã đăng ký chờ rồi';
  end if;
  perform pg_advisory_xact_lock(hashtext('waitlist:' || v_day::text));
  select coalesce(max(seq), 0) + 1 into v_seq from public.waitlist where day = v_day;
  insert into public.waitlist (day, seq, created_by, customer_name, phone, guests, note)
  values (v_day, v_seq, public.my_code(), nullif(btrim(p_name), ''), v_phone, p_guests, nullif(btrim(p_note), ''))
  returning id into v_id;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'waitlist', v_id::text, 'WAITLIST_ADD', jsonb_build_object('seq', v_seq, 'guests', p_guests));
  return jsonb_build_object('id', v_id, 'seq', v_seq);
end $$;

-- ---------- danh sách (SĐT che) + số xe sẵn sàng ----------
create or replace function public.waitlist_list() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_day date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_ready int; v_waiting int; v_held int; v_free int;
begin
  perform private.assert_perm('waitlist.manage');
  update public.waitlist set status = 'het_han', closed_reason = 'Hết ngày'
   where day < v_day and status in ('cho', 'da_goi');
  -- khách đã gọi quá hạn giữ chỗ thì trả về hàng (giữ nguyên thứ tự)
  update public.waitlist set status = 'cho', hold_until = null
   where day = v_day and status = 'da_goi' and hold_until < now() - interval '30 minutes';
  select count(*)::int into v_ready from public.driver_status where day = v_day and state = 'cho' and car_code is not null;
  select count(*)::int into v_waiting from public.orders
   where status = 'Chờ điều xe' and coalesce(driver_codes, '') = '' and created_at > now() - interval '1 day';
  select coalesce(sum(ceil(guests / 7.0)), 0)::int into v_held from public.waitlist
   where day = v_day and status = 'da_goi' and hold_until > now();
  v_free := greatest(0, v_ready - v_waiting - v_held);
  return jsonb_build_object('now', now(), 'free_cars', v_free, 'ready', v_ready, 'rows', coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', w.id, 'seq', w.seq, 'name', w.customer_name, 'phone', private.mask_phone(w.phone), 'guests', w.guests,
      'vehicles', ceil(w.guests / 7.0)::int, 'status', w.status, 'created_at', w.created_at, 'called_at', w.called_at,
      'hold_until', w.hold_until, 'note', w.note) order by w.seq)
      from public.waitlist w where w.day = v_day and w.status in ('cho', 'da_goi')
  ), '[]'::jsonb));
end $$;

-- ---------- gọi khách: lộ SĐT đầy đủ, giữ chỗ 10 phút ----------
create or replace function public.waitlist_call(p_id uuid) returns text
language plpgsql security definer set search_path = '' as $$
declare
  v_staff bigint := public.my_staff_id();
  v_hits int; w public.waitlist%rowtype;
begin
  perform private.assert_perm('waitlist.manage');
  select * into w from public.waitlist where id = p_id for update;
  if not found or w.status not in ('cho', 'da_goi') then raise exception 'Khách này không còn trong hàng chờ'; end if;
  delete from private.lookup_hits where at < now() - interval '5 minutes';
  select count(*) into v_hits from private.lookup_hits where staff_id = v_staff and at > now() - interval '1 minute';
  if v_hits >= 20 then raise exception 'Xem quá nhanh, chờ một chút rồi xem lại'; end if;
  insert into private.lookup_hits (staff_id) values (v_staff);
  update public.waitlist set status = 'da_goi', called_at = now(), called_by = public.my_code(), hold_until = now() + interval '10 minutes'
   where id = p_id;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'waitlist', p_id::text, 'PHONE_VIEW', jsonb_build_object('seq', w.seq, 'call', true));
  return w.phone;
end $$;

-- ---------- bỏ qua / hủy (có lý do) ----------
create or replace function public.waitlist_close(p_id uuid, p_kind text, p_reason text) returns void
language plpgsql security definer set search_path = '' as $$
declare why text := btrim(coalesce(p_reason, ''));
begin
  perform private.assert_perm('waitlist.manage');
  if p_kind not in ('bo_qua', 'huy') then raise exception 'Thao tác không hợp lệ'; end if;
  if length(why) < 3 or length(why) > 150 then raise exception 'Ghi lý do (3 đến 150 ký tự)'; end if;
  update public.waitlist set status = p_kind, closed_reason = why where id = p_id and status in ('cho', 'da_goi');
  if not found then raise exception 'Khách này không còn trong hàng chờ'; end if;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'waitlist', p_id::text, 'WAITLIST_' || upper(p_kind), jsonb_build_object('reason', why));
end $$;

-- ---------- thông tin để Bán nhanh điền sẵn (số khách + tên, SĐT che) ----------
create or replace function public.waitlist_get(p_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare w public.waitlist%rowtype;
begin
  perform private.assert_perm('waitlist.manage');
  select * into w from public.waitlist where id = p_id and status in ('cho', 'da_goi');
  if not found then raise exception 'Khách này không còn trong hàng chờ'; end if;
  return jsonb_build_object('id', w.id, 'seq', w.seq, 'name', w.customer_name, 'phone', private.mask_phone(w.phone), 'guests', w.guests);
end $$;

-- ---------- sell_order nhận thêm p_waitlist_id ----------
drop function if exists public.sell_order(uuid, text, int, text, text, text, text, text, text, jsonb, uuid);

create or replace function public.sell_order(p_request_id uuid, p_counter text, p_guests integer, p_route_code text, p_payment text, p_source text default 'Khách tự đến'::text, p_ctv_code text default null::text, p_customer_name text default null::text, p_phone text default null::text, p_invoice jsonb default null::jsonb, p_lead_id uuid default null::uuid, p_waitlist_id uuid default null::uuid)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  v_today   date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_route   record;
  v_lead    record;
  v_wl      record;
  v_vehicles int;
  v_code    text;
  v_codes   text[] := '{}';
  v_group   uuid := gen_random_uuid();
  v_phone   text;
  v_inv_company text; v_inv_tax text; v_inv_addr text; v_inv_phone text;
  v_existing record;
  v_i       int;
  v_g       int;
  v_total   int;
begin
  perform private.assert_perm('ticket.sell');

  if p_request_id is null then raise exception 'Thiếu mã chống bấm đúp, tải lại trang rồi bán lại'; end if;
  select code, group_id into v_existing from public.orders where request_id = p_request_id;
  if found then
    select array_agg(o.code order by coalesce(o.group_seq, 1), o.code), sum(o.amount)::int, count(*)::int
      into v_codes, v_total, v_vehicles
      from public.orders o
     where o.code = v_existing.code or (v_existing.group_id is not null and o.group_id = v_existing.group_id);
    return jsonb_build_object('code', v_codes[1], 'codes', to_jsonb(v_codes), 'amount', v_total, 'vehicles', v_vehicles,
      'vehicle_codes', '', 'driver_codes', '', 'status', 'Chờ điều xe', 'duplicate', true);
  end if;

  if p_counter not in ('Sau Điện Thái Hòa', 'Cửa Hiển Nhơn') then raise exception 'Chọn quầy bán vé'; end if;
  if p_guests is null or p_guests < 1 or p_guests > 99 then raise exception 'Số khách phải từ 1 đến 99'; end if;
  if p_payment not in ('Tiền mặt', 'Chuyển khoản QR') then raise exception 'Chọn cách thanh toán'; end if;
  if p_source not in ('Khách tự đến', 'HDV đặt trước', 'Khách đoàn', 'CTV', 'TikTok', 'Facebook') then
    raise exception 'Nguồn khách không hợp lệ';
  end if;

  select code, name, price, active into v_route from public.routes where code = p_route_code;
  if not found or not v_route.active then raise exception 'Gói % không còn bán', p_route_code; end if;

  -- Khách CTV giữ chỗ: khoá lead trong CÙNG giao dịch, lấy SĐT + CTV từ lead (client không gửi SĐT đã che lên)
  if p_lead_id is not null then
    select id, ctv_code, phone, customer_name into v_lead from public.ctv_leads
     where id = p_lead_id and status = 'moi' and day = v_today for update;
    if not found then raise exception 'Khách này vừa được quầy khác bán hoặc đã hết hạn'; end if;
    p_source := 'CTV';
    p_ctv_code := v_lead.ctv_code;
    p_phone := v_lead.phone;
    p_customer_name := coalesce(nullif(btrim(p_customer_name), ''), v_lead.customer_name);
  end if;

  -- Hàng chờ đăng ký: khoá dòng, lấy SĐT + tên từ đó (client không gửi SĐT)
  if p_waitlist_id is not null then
    if p_lead_id is not null then raise exception 'Chọn một trong hai: khách CTV hoặc khách hàng chờ'; end if;
    select id, phone, customer_name into v_wl from public.waitlist
     where id = p_waitlist_id and status in ('cho', 'da_goi') for update;
    if not found then raise exception 'Khách này vừa được bán hoặc đã rời hàng chờ'; end if;
    p_phone := v_wl.phone;
    p_customer_name := coalesce(nullif(btrim(p_customer_name), ''), v_wl.customer_name);
  end if;

  if p_source = 'CTV' then
    if coalesce(p_ctv_code, '') = '' then raise exception 'Chọn CTV đã giới thiệu khách'; end if;
    if p_lead_id is null and not exists (select 1 from public.staff where code = p_ctv_code and active and role in ('ctv', 'kinh_doanh')) then
      raise exception 'Không tìm thấy CTV %', p_ctv_code;
    end if;
  else
    p_ctv_code := null;
  end if;

  v_phone := regexp_replace(coalesce(p_phone, ''), '\D', '', 'g');
  if v_phone like '84%' and length(v_phone) >= 11 then v_phone := '0' || substr(v_phone, 3); end if;

  if p_invoice is not null and jsonb_typeof(p_invoice) = 'object' then
    v_inv_company := nullif(btrim(p_invoice ->> 'company'), '');
    v_inv_tax     := regexp_replace(coalesce(p_invoice ->> 'tax', ''), '[^0-9-]', '', 'g');
    v_inv_addr    := nullif(btrim(p_invoice ->> 'address'), '');
    v_inv_phone   := nullif(regexp_replace(coalesce(p_invoice ->> 'phone', v_phone), '\D', '', 'g'), '');
    if v_inv_company is null or length(regexp_replace(v_inv_tax, '\D', '', 'g')) < 10 or v_inv_addr is null then
      raise exception 'Hoá đơn điện tử: nhập đủ tên công ty, mã số thuế (10 số trở lên) và địa chỉ';
    end if;
  end if;

  v_vehicles := ceil(p_guests / 7.0)::int;

  -- mỗi xe một vé: 7 khách đầy xe, xe cuối nhận phần còn lại. Chỉ vé đầu mang mã chống bấm đúp.
  for v_i in 1 .. v_vehicles loop
    v_g := least(7, p_guests - 7 * (v_i - 1));
    v_code := public.next_order_code();
    v_codes := v_codes || v_code;
    insert into public.orders (
      code, request_id, counter, route_code, guests, vehicles_needed, pickup, amount,
      payment_method, paid, status, source, ctv_code,
      customer_name, customer_phone, invoice_company, invoice_tax_code, invoice_address, invoice_phone,
      group_id, group_seq, group_size
    ) values (
      v_code, case when v_i = 1 then p_request_id end, p_counter, p_route_code, v_g, 1, p_counter, v_route.price,
      p_payment, true, 'Chờ điều xe', p_source, p_ctv_code,
      coalesce(nullif(btrim(p_customer_name), ''), 'Khách lẻ'), nullif(v_phone, ''),
      v_inv_company, nullif(v_inv_tax, ''), v_inv_addr, v_inv_phone,
      case when v_vehicles > 1 then v_group end, case when v_vehicles > 1 then v_i end, case when v_vehicles > 1 then v_vehicles end
    );
  end loop;

  if p_lead_id is not null then
    update public.ctv_leads set status = 'da_mua', order_code = v_codes[1], used_by = public.my_code(), used_at = now()
     where id = p_lead_id;
  end if;

  if p_waitlist_id is not null then
    update public.waitlist set status = 'da_mua', order_code = v_codes[1] where id = p_waitlist_id;
  end if;

  return jsonb_build_object('code', v_codes[1], 'codes', to_jsonb(v_codes), 'amount', v_route.price * v_vehicles,
    'vehicles', v_vehicles, 'vehicle_codes', '', 'driver_codes', '', 'status', 'Chờ điều xe', 'duplicate', false);
end $function$;

revoke all on function public.sell_order(uuid, text, int, text, text, text, text, text, text, jsonb, uuid, uuid) from public, anon;
grant execute on function public.sell_order(uuid, text, int, text, text, text, text, text, text, jsonb, uuid, uuid) to authenticated;

revoke all on function public.waitlist_add(text, int, text, text), public.waitlist_list(), public.waitlist_call(uuid),
  public.waitlist_close(uuid, text, text), public.waitlist_get(uuid) from public, anon;
grant execute on function public.waitlist_add(text, int, text, text), public.waitlist_list(), public.waitlist_call(uuid),
  public.waitlist_close(uuid, text, text), public.waitlist_get(uuid) to authenticated;
