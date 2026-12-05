-- M09 Đối soát tiền & phiếu chi.
--  * finance_day: tổng + giao dịch + phiếu chi + hoàn tiền + biên bản chốt ca của MỘT NGÀY (giờ VN, máy chủ tính).
--  * reconcile_order / reconcile_day: chỉ đơn ĐÃ THU + HOÀN TẤT + không chờ duyệt miễn bù giờ (kiểm ở máy chủ).
--  * expense_create / expense_update / expense_delete (xoá mềm có lý do); mã PC-yymmdd-nnn do máy chủ cấp.
--  * refund_settle: chi trả khoản hoàn (hủy đơn / giảm tiền khi đổi gói).
--  * shift_close / shift_reopen: biên bản chốt ca; đơn của ca đã chốt không hủy / đổi được (kế toán mở lại, MFA + lý do).

alter table public.expenses add column if not exists deleted_at timestamptz,
  add column if not exists deleted_by text, add column if not exists delete_reason text;
alter table public.order_adjustments add column if not exists settled_method text
  check (settled_method in ('Tiền mặt', 'Chuyển khoản QR'));
alter table public.shift_closings add column if not exists reopened_at timestamptz,
  add column if not exists reopened_by text, add column if not exists reopen_reason text;
create unique index if not exists shift_closings_active_key on public.shift_closings (shift_date, counter) where reopened_at is null;

-- ---------- finance_day ----------
create or replace function public.finance_day(p_day date default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  d  date := coalesce(p_day, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
  d0 timestamptz := ((coalesce(p_day, (now() at time zone 'Asia/Ho_Chi_Minh')::date))::timestamp at time zone 'Asia/Ho_Chi_Minh');
  d1 timestamptz;
  revenue bigint; rec bigint; commission bigint; exp bigint;
begin
  if not (private.has_perm('finance.reconcile') or private.has_perm('finance.mark_paid') or private.has_perm('expense.create')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  d1 := d0 + interval '1 day';
  select coalesce(sum(amount) filter (where paid and status <> 'Hủy'), 0),
         coalesce(sum(amount) filter (where paid and status <> 'Hủy' and reconciled), 0),
         coalesce(sum(ctv_commission) filter (where status = 'Hoàn tất'), 0)
    into revenue, rec, commission
    from public.orders where created_at >= d0 and created_at < d1;
  select coalesce(sum(total), 0) into exp from public.expenses where day = d and deleted_at is null;
  return jsonb_build_object(
    'day', d, 'now', now(),
    'totals', jsonb_build_object('revenue', revenue, 'reconciled', rec, 'pending', revenue - rec,
       'expenses', exp, 'commission', commission, 'gross', revenue - exp - commission,
       'margin', case when revenue > 0 then round((revenue - exp - commission) * 100.0 / revenue, 1) end),
    'orders', coalesce((select jsonb_agg(jsonb_build_object(
        'code', o.code, 'created_at', o.created_at, 'route_name', r.name, 'amount', o.amount,
        'overtime', o.overtime_amount, 'method', o.payment_method, 'paid', o.paid, 'status', o.status,
        'reconciled', o.reconciled, 'source', o.source, 'ctv', o.ctv_code, 'counter', o.counter,
        'commission', o.ctv_commission, 'waive_pending', o.ot_waive_status = 'cho_duyet'
      ) order by o.created_at, o.code)
      from public.orders o join public.routes r on r.code = o.route_code
     where o.created_at >= d0 and o.created_at < d1), '[]'::jsonb),
    'expenses', coalesce((select jsonb_agg(jsonb_build_object(
        'code', e.code, 'at', e.at, 'title', e.title, 'category', e.category, 'receiver', e.receiver,
        'receiver_phone', e.receiver_phone, 'car', e.car_code, 'method', e.payment_method, 'items', e.items,
        'total', e.total, 'note', e.note, 'by', (select s.full_name from public.staff s where s.code = e.created_by)
      ) order by e.at)
      from public.expenses e where e.day = d and e.deleted_at is null), '[]'::jsonb),
    'refunds', coalesce((select jsonb_agg(jsonb_build_object(
        'id', a.id, 'order', a.order_code, 'at', a.at, 'amount', a.amount, 'reason', a.reason, 'settled', a.settled,
        'settled_method', a.settled_method, 'settled_at', a.settled_at,
        'order_method', o.payment_method, 'counter', o.counter
      ) order by a.settled, a.at)
      from public.order_adjustments a join public.orders o on o.code = a.order_code
     where a.kind = 'hoan' and (not a.settled or (a.settled_at >= d0 and a.settled_at < d1))), '[]'::jsonb),
    'closings', coalesce((select jsonb_agg(jsonb_build_object(
        'id', c.id, 'counter', c.counter, 'expected_cash', c.expected_cash, 'counted_cash', c.counted_cash,
        'expected_transfer', c.expected_transfer, 'counted_transfer', c.counted_transfer, 'orders', c.order_count,
        'note', c.note, 'at', c.created_at, 'by', (select s.full_name from public.staff s where s.id = c.closed_by),
        'reopened', c.reopened_at is not null, 'reopen_reason', c.reopen_reason
      ) order by c.created_at)
      from public.shift_closings c where c.shift_date = d), '[]'::jsonb),
    'blockers', jsonb_build_object(
      'waive_pending', (select count(*) from public.orders where ot_waive_status = 'cho_duyet'
                         and (ended_at at time zone 'Asia/Ho_Chi_Minh')::date <= d),
      'road_cash', (select count(*) from public.orders where payment_method = 'Tiền mặt (lái xe thu)' and not paid
                     and status <> 'Hủy' and created_at >= d0 and created_at < d1),
      'running', (select count(*) from public.orders where status = 'Đang chạy'))
  );
end $$;

-- ---------- đối soát ----------
create or replace function public.reconcile_order(p_code text) returns void
language plpgsql security definer set search_path = '' as $$
declare o public.orders%rowtype;
begin
  perform private.assert_perm('finance.reconcile');
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));
  select * into o from public.orders where code = p_code for update;
  if not found then raise exception 'Không tìm thấy đơn %', p_code; end if;
  if not o.paid then raise exception 'Đơn % chưa thu tiền, không đối soát được', p_code; end if;
  if o.status <> 'Hoàn tất' then raise exception 'Đơn % chưa hoàn tất (đang %), chưa đối soát được', p_code, lower(o.status); end if;
  if o.ot_waive_status = 'cho_duyet' then raise exception 'Đơn % còn chờ duyệt miễn bù giờ', p_code; end if;
  if o.reconciled then raise exception 'Đơn % đã đối soát rồi', p_code; end if;
  update public.orders set reconciled = true where code = p_code;
  if not (select reconciled from public.orders where code = p_code) then
    raise exception 'Chỉ Giám đốc / Kế toán đối soát được' using errcode = '42501';
  end if;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'orders', p_code, 'RECONCILE', jsonb_build_object('amount', o.amount));
end $$;

create or replace function public.reconcile_day(p_day date default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  d  date := coalesce(p_day, (now() at time zone 'Asia/Ho_Chi_Minh')::date);
  d0 timestamptz := ((coalesce(p_day, (now() at time zone 'Asia/Ho_Chi_Minh')::date))::timestamp at time zone 'Asia/Ho_Chi_Minh');
  o record; done int := 0; skipped int := 0;
begin
  perform private.assert_perm('finance.reconcile');
  for o in select code, paid, status, ot_waive_status, reconciled from public.orders
            where created_at >= d0 and created_at < d0 + interval '1 day' and status <> 'Hủy' and not reconciled
            order by created_at loop
    if o.paid and o.status = 'Hoàn tất' and o.ot_waive_status is distinct from 'cho_duyet' then
      perform public.reconcile_order(o.code);
      done := done + 1;
    else
      skipped := skipped + 1;
    end if;
  end loop;
  return jsonb_build_object('done', done, 'skipped', skipped);
end $$;

-- ---------- phiếu chi ----------
create or replace function private.expense_items(p_items jsonb) returns jsonb
language plpgsql immutable set search_path = '' as $$
declare i jsonb; out jsonb := '[]'::jsonb; q numeric; pr numeric;
begin
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'Phiếu chi cần ít nhất một món';
  end if;
  if jsonb_array_length(p_items) > 50 then raise exception 'Mỗi phiếu tối đa 50 món'; end if;
  for i in select * from jsonb_array_elements(p_items) loop
    if length(btrim(coalesce(i ->> 'name', ''))) < 1 then raise exception 'Mỗi món cần có tên'; end if;
    begin q := coalesce(nullif(i ->> 'qty', '')::numeric, 0); pr := coalesce(nullif(i ->> 'price', '')::numeric, 0);
    exception when others then raise exception 'Số lượng / đơn giá phải là số'; end;
    if q < 0 or pr < 0 then raise exception 'Số lượng và đơn giá không được âm'; end if;
    if q > 100000 or pr > 1000000000 then raise exception 'Số lượng hoặc đơn giá quá lớn'; end if;
    out := out || jsonb_build_array(jsonb_build_object('name', left(btrim(i ->> 'name'), 120), 'qty', q,
                                                         'unit', left(btrim(coalesce(i ->> 'unit', '')), 20), 'price', pr));
  end loop;
  return out;
end $$;

create or replace function private.expense_check(p_title text, p_category text, p_receiver text, p_car text, p_method text) returns void
language plpgsql set search_path = '' as $$
begin
  if length(btrim(coalesce(p_title, ''))) < 2 then raise exception 'Nhập nội dung chi'; end if;
  if p_category not in ('Sửa chữa xe', 'Sạc điện', 'Văn phòng phẩm', 'Ăn uống', 'Khác') then raise exception 'Chọn loại chi'; end if;
  if length(btrim(coalesce(p_receiver, ''))) < 2 then raise exception 'Phải ghi người nhận tiền'; end if;
  if p_method not in ('Tiền mặt', 'Chuyển khoản') then raise exception 'Chọn cách chi'; end if;
  if coalesce(p_car, '') <> '' and not exists (select 1 from public.vehicles where code = p_car) then
    raise exception 'Không có xe %', p_car;
  end if;
end $$;

create or replace function public.expense_create(
  p_title text, p_category text, p_receiver text, p_phone text, p_car text, p_method text, p_items jsonb, p_note text
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  seq int; v_code text; v_items jsonb; v_total bigint;
begin
  perform private.assert_perm('expense.create');
  perform private.expense_check(p_title, p_category, p_receiver, p_car, p_method);
  v_items := private.expense_items(p_items);
  perform pg_advisory_xact_lock(hashtext('expense_code'));
  select count(*) + 1 into seq from public.expenses where day = today;
  v_code := 'PC-' || to_char(now() at time zone 'Asia/Ho_Chi_Minh', 'YYMMDD') || '-' || lpad(seq::text, 3, '0');
  insert into public.expenses (code, title, category, receiver, receiver_phone, car_code, payment_method, items, note)
  values (v_code, btrim(p_title), p_category, btrim(p_receiver), nullif(regexp_replace(coalesce(p_phone, ''), '\D', '', 'g'), ''),
          nullif(p_car, ''), p_method, v_items, nullif(btrim(p_note), ''))
  returning total into v_total;
  return jsonb_build_object('code', v_code, 'total', v_total);
end $$;

create or replace function public.expense_update(
  p_code text, p_title text, p_category text, p_receiver text, p_phone text, p_car text, p_method text, p_items jsonb, p_note text
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_items jsonb; e public.expenses%rowtype; v_total bigint;
begin
  perform private.assert_perm('expense.edit');
  perform private.expense_check(p_title, p_category, p_receiver, p_car, p_method);
  v_items := private.expense_items(p_items);
  select * into e from public.expenses where code = p_code for update;
  if not found or e.deleted_at is not null then raise exception 'Không tìm thấy phiếu chi %', p_code; end if;
  update public.expenses
     set title = btrim(p_title), category = p_category, receiver = btrim(p_receiver),
         receiver_phone = nullif(regexp_replace(coalesce(p_phone, ''), '\D', '', 'g'), ''), car_code = nullif(p_car, ''),
         payment_method = p_method, items = v_items, note = nullif(btrim(p_note), '')
   where code = p_code returning total into v_total;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'expenses', p_code, 'EXPENSE_EDIT',
          jsonb_build_object('old_total', e.total, 'new_total', v_total));
  return jsonb_build_object('code', p_code, 'total', v_total);
end $$;

create or replace function public.expense_delete(p_code text, p_reason text) returns void
language plpgsql security definer set search_path = '' as $$
declare e public.expenses%rowtype;
begin
  perform private.assert_perm('expense.delete');
  if length(btrim(coalesce(p_reason, ''))) < 3 then raise exception 'Xoá phiếu chi phải ghi lý do'; end if;
  select * into e from public.expenses where code = p_code for update;
  if not found or e.deleted_at is not null then raise exception 'Không tìm thấy phiếu chi %', p_code; end if;
  update public.expenses set deleted_at = now(), deleted_by = public.my_code(), delete_reason = btrim(p_reason) where code = p_code;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'expenses', p_code, 'EXPENSE_DELETE',
          jsonb_build_object('reason', btrim(p_reason), 'total', e.total));
end $$;

-- ---------- chi trả khoản hoàn ----------
create or replace function public.refund_settle(p_id bigint, p_method text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare a public.order_adjustments%rowtype;
begin
  perform private.assert_perm('finance.mark_paid');
  if p_method not in ('Tiền mặt', 'Chuyển khoản QR') then raise exception 'Chọn cách hoàn tiền'; end if;
  select * into a from public.order_adjustments where id = p_id for update;
  if not found or a.kind <> 'hoan' then raise exception 'Không tìm thấy khoản hoàn'; end if;
  if a.settled then raise exception 'Khoản hoàn này đã chi rồi'; end if;
  update public.order_adjustments set settled = true, settled_at = now(), settled_by = public.my_code(), settled_method = p_method
   where id = p_id;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'orders', a.order_code, 'REFUND_PAID',
          jsonb_build_object('amount', a.amount, 'method', p_method));
  return jsonb_build_object('order', a.order_code, 'amount', a.amount);
end $$;

-- ---------- chốt ca ----------
create or replace function public.shift_close(
  p_counter text, p_day date, p_counted_cash int, p_counted_transfer int, p_note text
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  d date := coalesce(p_day, today);
  d0 timestamptz := (coalesce(p_day, today))::timestamp at time zone 'Asia/Ho_Chi_Minh';
  exp_cash bigint; exp_tr bigint; n int; wp int; rc int; diff_c bigint; diff_t bigint; v_id bigint;
begin
  perform private.assert_perm('finance.mark_paid');
  if p_counter not in ('Sau Điện Thái Hòa', 'Cửa Hiển Nhơn') then raise exception 'Chọn quầy cần chốt ca'; end if;
  if d > today then raise exception 'Không chốt ca của ngày chưa tới'; end if;
  if p_counted_cash is null or p_counted_cash < 0 or p_counted_transfer is null or p_counted_transfer < 0 then
    raise exception 'Nhập số tiền đã đếm (không âm)';
  end if;
  perform pg_advisory_xact_lock(hashtext('shift:' || d::text || ':' || p_counter));
  if exists (select 1 from public.shift_closings where shift_date = d and counter = p_counter and reopened_at is null) then
    raise exception 'Ca ngày % tại % đã chốt rồi', to_char(d, 'DD/MM'), p_counter;
  end if;
  select count(*) into wp from public.orders where ot_waive_status = 'cho_duyet' and (ended_at at time zone 'Asia/Ho_Chi_Minh')::date <= d;
  if wp > 0 then raise exception 'Còn % chuyến chờ duyệt miễn bù giờ — duyệt xong mới chốt ca', wp; end if;
  select count(*) into rc from public.orders where payment_method = 'Tiền mặt (lái xe thu)' and not paid and status <> 'Hủy'
     and created_at >= d0 and created_at < d0 + interval '1 day';
  if rc > 0 then raise exception 'Còn % khách dọc đường lái xe chưa nộp tiền', rc; end if;

  -- tiền mặt hệ thống = đơn trả tiền mặt (kể cả lái xe đã nộp) chưa hủy + tiền khách đã đưa nhưng chưa hoàn
  select coalesce(sum(o.amount) filter (where o.status <> 'Hủy' and o.paid and o.payment_method like 'Tiền mặt%'), 0)
         + coalesce((select sum(a.amount) from public.order_adjustments a join public.orders x on x.code = a.order_code
                      where a.kind = 'hoan' and not a.settled and x.counter = p_counter and x.payment_method like 'Tiền mặt%'
                        and x.created_at >= d0 and x.created_at < d0 + interval '1 day'), 0),
         coalesce(sum(o.amount) filter (where o.status <> 'Hủy' and o.paid and o.payment_method = 'Chuyển khoản QR'), 0)
         + coalesce((select sum(a.amount) from public.order_adjustments a join public.orders x on x.code = a.order_code
                      where a.kind = 'hoan' and not a.settled and x.counter = p_counter and x.payment_method = 'Chuyển khoản QR'
                        and x.created_at >= d0 and x.created_at < d0 + interval '1 day'), 0),
         count(*) filter (where o.status <> 'Hủy')
    into exp_cash, exp_tr, n
    from public.orders o
   where o.counter = p_counter and o.created_at >= d0 and o.created_at < d0 + interval '1 day';
  diff_c := p_counted_cash - exp_cash;  diff_t := p_counted_transfer - exp_tr;
  if (diff_c <> 0 or diff_t <> 0) and length(btrim(coalesce(p_note, ''))) < 3 then
    raise exception 'Chênh lệch tiền mặt % đ, chuyển khoản % đ — ghi lý do vào ô ghi chú', diff_c, diff_t;
  end if;
  insert into public.shift_closings (shift_date, counter, closed_by, expected_cash, counted_cash, expected_transfer, counted_transfer, order_count, note)
  values (d, p_counter, public.my_staff_id(), exp_cash, p_counted_cash, exp_tr, p_counted_transfer, n, nullif(btrim(p_note), ''))
  returning id into v_id;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'shift_closings', v_id::text, 'SHIFT_CLOSE',
          jsonb_build_object('day', d, 'counter', p_counter, 'diff_cash', diff_c, 'diff_transfer', diff_t));
  return jsonb_build_object('id', v_id, 'expected_cash', exp_cash, 'counted_cash', p_counted_cash, 'diff_cash', diff_c,
                            'expected_transfer', exp_tr, 'counted_transfer', p_counted_transfer, 'diff_transfer', diff_t, 'orders', n);
end $$;

create or replace function public.shift_reopen(p_id bigint, p_reason text) returns void
language plpgsql security definer set search_path = '' as $$
declare c public.shift_closings%rowtype;
begin
  perform private.assert_perm('finance.edit_money');       -- quyền nhạy cảm: bắt buộc MFA (AAL2)
  if length(btrim(coalesce(p_reason, ''))) < 3 then raise exception 'Mở lại ca phải ghi lý do'; end if;
  select * into c from public.shift_closings where id = p_id for update;
  if not found then raise exception 'Không tìm thấy biên bản chốt ca'; end if;
  if c.reopened_at is not null then raise exception 'Ca này đã được mở lại rồi'; end if;
  update public.shift_closings set reopened_at = now(), reopened_by = public.my_code(), reopen_reason = btrim(p_reason) where id = p_id;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'shift_closings', p_id::text, 'SHIFT_REOPEN',
          jsonb_build_object('reason', btrim(p_reason), 'day', c.shift_date, 'counter', c.counter));
end $$;

-- ---------- đơn của ca đã chốt: không hủy / đổi ----------
create or replace function public.order_cancel(p_code text, p_reason text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  o public.orders%rowtype;
  car text;
  hhmm text := to_char(now() at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI');
begin
  perform private.assert_perm('ticket.cancel');
  if length(trim(coalesce(p_reason, ''))) < 3 then raise exception 'Hủy đơn phải ghi lý do'; end if;
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));
  select * into o from public.orders where code = p_code for update;
  if not found then raise exception 'Không tìm thấy đơn %', p_code; end if;
  if o.status = 'Hủy' then raise exception 'Đơn % đã hủy rồi', p_code; end if;
  if o.status = 'Hoàn tất' then raise exception 'Đơn % đã hoàn tất, không hủy được', p_code; end if;
  if o.status <> 'Chờ điều xe' then
    raise exception 'Đơn % khách đã lên xe, xe đã chạy — không hủy chuyến được', p_code;
  end if;

  if exists (select 1 from public.shift_closings c
              where c.shift_date = (o.created_at at time zone 'Asia/Ho_Chi_Minh')::date and c.counter = o.counter and c.reopened_at is null) then
    raise exception 'Ca ngày % tại % đã chốt, không sửa đơn được — kế toán mở lại ca nếu cần',
      to_char(o.created_at at time zone 'Asia/Ho_Chi_Minh', 'DD/MM'), o.counter;
  end if;

  perform set_config('app.queue_sys', '1', true);
  -- xe đã giao cho đơn chờ (chưa chạy) được trả về Sẵn sàng
  if coalesce(o.vehicle_codes, '') <> '' then
    foreach car in array coalesce(string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ','), '{}') loop
      continue when car = '';
      if not exists (select 1 from public.orders x
                      where x.code <> p_code and x.status = 'Đang chạy'
                        and car = any (string_to_array(replace(coalesce(x.vehicle_codes, ''), ' ', ''), ',')))
         and not exists (select 1 from public.driver_status q
                          where q.car_code = car and q.state in ('toi_luot', 'dang_chay') and q.order_code <> p_code) then
        update public.vehicles set status = 'Sẵn sàng', location = 'Đang về bãi · hủy đơn ' || hhmm, updated_at = now()
         where code = car and status = 'Đang chạy';
      end if;
    end loop;
  end if;
  -- lái xe đang giữ đơn này về nghỉ, không tính chuyến
  -- lái xe đang ra đón: về lại hàng ở ĐÚNG vị trí cũ (queued_at giữ nguyên), kèm thông báo; không mất lượt
  update public.driver_status
     set state = case when car_code is not null then 'cho' else 'nghi' end, order_code = null, assigned_at = null,
         notice = 'Đơn ' || p_code || ' đã bị hủy — bạn quay lại đúng vị trí cũ trong hàng.', notice_at = now()
   where order_code = p_code and state in ('toi_luot', 'dang_chay');
  update public.orders set status = 'Hủy' where code = p_code;
  perform set_config('app.queue_sys', '0', true);

  -- Chủ chốt 05/12/2026: hủy đơn (chưa chạy) hoàn 100%, kể cả đã gán xe; xe/lái xe về hàng cho khách kế tiếp.
  if o.paid and o.amount > 0 then
    insert into public.order_adjustments (order_code, by_code, kind, amount, old_amount, new_amount, reason)
    values (p_code, public.my_code(), 'hoan', o.amount, o.amount, 0, 'Hủy đơn: ' || trim(p_reason));
  end if;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'orders', p_code, 'CANCEL',
          jsonb_build_object('reason', trim(p_reason), 'was', o.status, 'paid', o.paid, 'amount', o.amount));
  perform public.queue_dispatch();      -- lái xe vừa trả về hàng có thể nhận đơn đang chờ ngay
  return jsonb_build_object('code', p_code, 'paid', o.paid, 'amount', o.amount, 'was', o.status, 'refund', case when o.paid then o.amount else 0 end);
end $$;

create or replace function public.order_change(
  p_code text, p_route_code text, p_guests int, p_reason text, p_payment text default null
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  o public.orders%rowtype;
  r public.routes%rowtype;
  new_route text;
  new_guests int;
  new_veh int;
  new_amount int;
  delta int;
  release boolean := false;
begin
  perform private.assert_perm('ticket.change');
  if length(trim(coalesce(p_reason, ''))) < 3 then raise exception 'Đổi đơn phải ghi lý do'; end if;
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));
  select * into o from public.orders where code = p_code for update;
  if not found then raise exception 'Không tìm thấy đơn %', p_code; end if;
  if o.status = 'Hủy' then raise exception 'Đơn % đã hủy, không đổi được', p_code; end if;
  if o.status = 'Hoàn tất' then raise exception 'Đơn % đã hoàn tất, không đổi được', p_code; end if;
  if o.status <> 'Chờ điều xe' then
    raise exception 'Đơn % khách đã lên xe, xe đã chạy — không đổi được', p_code;
  end if;
  if coalesce(o.pickup_photos, '') <> '' then
    raise exception 'Đơn % lái xe đã chụp vé lúc đón khách — không đổi được nữa', p_code;
  end if;

  new_route := coalesce(nullif(btrim(p_route_code), ''), o.route_code);
  new_guests := coalesce(p_guests, o.guests);
  if new_guests < 1 or new_guests > 99 then raise exception 'Số khách phải từ 1 đến 99'; end if;
  if new_route = o.route_code and new_guests = o.guests then raise exception 'Không có gì thay đổi so với đơn hiện tại'; end if;
  select * into r from public.routes where code = new_route;
  if not found or (new_route <> o.route_code and not r.active) then raise exception 'Gói % không còn bán', new_route; end if;

  new_veh := ceil(new_guests / 7.0)::int;
  new_amount := r.price * new_veh;
  delta := new_amount - o.amount;
  if delta < 0 then
    perform private.assert_perm('ticket.cancel');          -- hoàn tiền cho khách: chỉ Giám đốc
  elsif delta > 0 and p_payment is null then
    raise exception 'Đơn tăng % đ — chọn cách khách trả thêm', delta;
  end if;
  if p_payment is not null and p_payment not in ('Tiền mặt', 'Chuyển khoản QR') then raise exception 'Chọn cách thanh toán'; end if;

  release := new_veh <> coalesce(o.vehicles_needed, 1) and coalesce(o.driver_codes, '') <> '';

  if exists (select 1 from public.shift_closings c
              where c.shift_date = (o.created_at at time zone 'Asia/Ho_Chi_Minh')::date and c.counter = o.counter and c.reopened_at is null) then
    raise exception 'Ca ngày % tại % đã chốt, không sửa đơn được — kế toán mở lại ca nếu cần',
      to_char(o.created_at at time zone 'Asia/Ho_Chi_Minh', 'DD/MM'), o.counter;
  end if;

  perform set_config('app.queue_sys', '1', true);
  perform set_config('app.order_change', '1', true);
  if release then
    -- đổi số xe: lái xe đang được giao về lại ĐÚNG vị trí cũ trong hàng, rồi máy chủ giao lại theo số xe mới
    update public.driver_status
       set state = case when car_code is not null then 'cho' else 'nghi' end, order_code = null, assigned_at = null,
           notice = 'Đơn ' || p_code || ' đổi số xe — bạn quay lại đúng vị trí cũ trong hàng, quầy sẽ chọn xe lại.', notice_at = now()
     where order_code = p_code and state in ('toi_luot', 'dang_chay');
  end if;
  update public.orders
     set route_code = new_route, guests = new_guests, vehicles_needed = new_veh, amount = new_amount,
         driver_codes = case when release then null else driver_codes end,
         vehicle_codes = case when release then null else vehicle_codes end
   where code = p_code;
  perform set_config('app.order_change', '0', true);
  perform set_config('app.queue_sys', '0', true);

  if delta <> 0 then
    insert into public.order_adjustments (order_code, by_code, kind, amount, old_amount, new_amount, method, reason, settled, settled_at, settled_by)
    values (p_code, public.my_code(), case when delta > 0 then 'thu_them' else 'hoan' end, abs(delta), o.amount, new_amount,
            p_payment, trim(p_reason), delta > 0, case when delta > 0 then now() end, case when delta > 0 then public.my_code() end);
  end if;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'orders', p_code, 'CHANGE',
          jsonb_build_object('reason', trim(p_reason), 'route', jsonb_build_array(o.route_code, new_route),
                             'guests', jsonb_build_array(o.guests, new_guests), 'vehicles', jsonb_build_array(o.vehicles_needed, new_veh),
                             'amount', jsonb_build_array(o.amount, new_amount), 'delta', delta));
  return jsonb_build_object('code', p_code, 'old_amount', o.amount, 'new_amount', new_amount, 'delta', delta,
                            'vehicles', new_veh, 'reassigned', release);
end $$;

revoke execute on function public.finance_day(date), public.reconcile_order(text), public.reconcile_day(date),
  public.expense_create(text, text, text, text, text, text, jsonb, text),
  public.expense_update(text, text, text, text, text, text, text, jsonb, text), public.expense_delete(text, text),
  public.refund_settle(bigint, text), public.shift_close(text, date, int, int, text), public.shift_reopen(bigint, text)
  from public, anon;
grant execute on function public.finance_day(date), public.reconcile_order(text), public.reconcile_day(date),
  public.expense_create(text, text, text, text, text, text, jsonb, text),
  public.expense_update(text, text, text, text, text, text, text, jsonb, text), public.expense_delete(text, text),
  public.refund_settle(bigint, text), public.shift_close(text, date, int, int, text), public.shift_reopen(bigint, text)
  to authenticated;
revoke all on function private.expense_items(jsonb), private.expense_check(text, text, text, text, text) from public, anon;
