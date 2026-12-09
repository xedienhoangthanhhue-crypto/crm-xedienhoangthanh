-- Chủ chốt (09/12/2026): thu tiền xong là đối soát được ngay, không chờ chuyến Hoàn tất (thay điều kiện của 0031).
-- Còn giữ: đã thu, chưa Hủy, không chờ duyệt miễn bù giờ.
-- Kèm theo: đơn đã đối soát mà tiền đơn thay đổi (đổi gói, thêm bù giờ...) thì tự về "chờ đối soát".
create or replace function public.reconcile_order(p_code text) returns void
language plpgsql security definer set search_path = '' as $$
declare o public.orders%rowtype;
begin
  perform private.assert_perm('finance.reconcile');
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));
  select * into o from public.orders where code = p_code for update;
  if not found then raise exception 'Không tìm thấy đơn %', p_code; end if;
  if o.status = 'Hủy' then raise exception 'Đơn % đã hủy, không đối soát được', p_code; end if;
  if not o.paid then raise exception 'Đơn % chưa thu tiền, không đối soát được', p_code; end if;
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
  d0 timestamptz := ((coalesce(p_day, (now() at time zone 'Asia/Ho_Chi_Minh')::date))::timestamp at time zone 'Asia/Ho_Chi_Minh');
  o record; done int := 0; skipped int := 0;
begin
  perform private.assert_perm('finance.reconcile');
  for o in select code, paid, ot_waive_status from public.orders
            where created_at >= d0 and created_at < d0 + interval '1 day' and status <> 'Hủy' and not reconciled
            order by created_at loop
    if o.paid and o.ot_waive_status is distinct from 'cho_duyet' then
      perform public.reconcile_order(o.code);
      done := done + 1;
    else
      skipped := skipped + 1;
    end if;
  end loop;
  return jsonb_build_object('done', done, 'skipped', skipped);
end $$;

create or replace function private.orders_unreconcile() returns trigger
language plpgsql set search_path = '' as $$
begin
  if old.reconciled and new.amount is distinct from old.amount then new.reconciled := false; end if;
  return new;
end $$;
revoke execute on function private.orders_unreconcile() from public, anon;

-- tên "zzzz" để chạy sau các trigger tính tiền khác
drop trigger if exists orders_zzzz_unreconcile_trg on public.orders;
create trigger orders_zzzz_unreconcile_trg before update on public.orders
  for each row execute function private.orders_unreconcile();
