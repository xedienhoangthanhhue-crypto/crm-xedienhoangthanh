-- Khách nước ngoài vào hàng chờ: không bắt buộc SĐT Việt Nam. Vẫn có số thứ tự; tivi hiện "Khách nước ngoài".
alter table public.waitlist alter column phone drop not null;
alter table public.waitlist drop constraint if exists waitlist_phone_check;
alter table public.waitlist add column if not exists is_foreign boolean not null default false;
alter table public.waitlist add constraint waitlist_phone_ok check (
  (is_foreign and (phone is null or phone ~ '^[0-9]{6,15}$')) or (not is_foreign and phone ~ '^0[0-9]{9}$')
);

drop function if exists public.waitlist_add(text, int, text, text);
create or replace function public.waitlist_add(p_phone text, p_guests int, p_name text default null, p_note text default null, p_foreign boolean default false)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_day date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_phone text := regexp_replace(coalesce(p_phone, ''), '\D', '', 'g');
  v_seq int; v_id uuid;
begin
  perform private.assert_perm('waitlist.manage');
  if coalesce(p_foreign, false) then
    if v_phone <> '' and v_phone !~ '^[0-9]{6,15}$' then raise exception 'Số điện thoại / WhatsApp của khách chưa đúng (6 đến 15 số) — hoặc để trống'; end if;
    v_phone := nullif(v_phone, '');
  else
    if v_phone like '84%' and length(v_phone) >= 11 then v_phone := '0' || substr(v_phone, 3); end if;
    if v_phone !~ '^0[0-9]{9}$' then raise exception 'Số điện thoại khách chưa đúng (10 số, bắt đầu bằng 0)'; end if;
  end if;
  if p_guests is null or p_guests < 1 or p_guests > 99 then raise exception 'Số khách phải từ 1 đến 99'; end if;
  if v_phone is not null and exists (select 1 from public.waitlist where day = v_day and phone = v_phone and status in ('cho', 'da_goi')) then
    raise exception 'Khách này đã đăng ký chờ rồi';
  end if;
  perform pg_advisory_xact_lock(hashtext('waitlist:' || v_day::text));
  select coalesce(max(seq), 0) + 1 into v_seq from public.waitlist where day = v_day;
  insert into public.waitlist (day, seq, created_by, customer_name, phone, guests, note, is_foreign)
  values (v_day, v_seq, public.my_code(), nullif(btrim(p_name), ''), v_phone, p_guests, nullif(btrim(p_note), ''), coalesce(p_foreign, false))
  returning id into v_id;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'waitlist', v_id::text, 'WAITLIST_ADD',
          jsonb_build_object('seq', v_seq, 'guests', p_guests, 'foreign', coalesce(p_foreign, false)));
  return jsonb_build_object('id', v_id, 'seq', v_seq);
end $$;
revoke all on function public.waitlist_add(text, int, text, text, boolean) from public, anon;
grant execute on function public.waitlist_add(text, int, text, text, boolean) to authenticated;

-- danh sách: thêm tên + cờ nước ngoài, SĐT che (rỗng nếu không có)
create or replace function public.waitlist_list() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_day date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_ready int; v_waiting int; v_held int; v_free int;
begin
  perform private.assert_perm('waitlist.manage');
  update public.waitlist set status = 'het_han', closed_reason = 'Hết ngày'
   where day < v_day and status in ('cho', 'da_goi');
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
      'id', w.id, 'seq', w.seq, 'name', w.customer_name, 'phone', coalesce(private.mask_phone(w.phone), ''), 'guests', w.guests,
      'vehicles', ceil(w.guests / 7.0)::int, 'status', w.status, 'created_at', w.created_at, 'called_at', w.called_at,
      'hold_until', w.hold_until, 'note', w.note, 'is_foreign', w.is_foreign) order by w.seq)
      from public.waitlist w where w.day = v_day and w.status in ('cho', 'da_goi')
  ), '[]'::jsonb));
end $$;

-- gọi khách: không có SĐT thì trả chuỗi rỗng (quầy gọi tên / mời trực tiếp)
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
  values (public.my_code(), public.my_role()::text, 'waitlist', p_id::text, 'PHONE_VIEW',
          jsonb_build_object('seq', w.seq, 'call', true, 'has_phone', w.phone is not null));
  return coalesce(w.phone, '');
end $$;

create or replace function public.waitlist_get(p_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare w public.waitlist%rowtype;
begin
  perform private.assert_perm('waitlist.manage');
  select * into w from public.waitlist where id = p_id and status in ('cho', 'da_goi');
  if not found then raise exception 'Khách này không còn trong hàng chờ'; end if;
  return jsonb_build_object('id', w.id, 'seq', w.seq, 'name', w.customer_name, 'phone', coalesce(private.mask_phone(w.phone), ''),
                             'guests', w.guests, 'is_foreign', w.is_foreign);
end $$;

create or replace function public.tv_board() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_day date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  return jsonb_build_object(
    'now', now(),
    'ready', (select count(*)::int from public.driver_status where day = v_day and state = 'cho' and car_code is not null),
    'tickets', coalesce((
      select jsonb_agg(jsonb_build_object('last3', right(regexp_replace(coalesce(o.customer_phone, ''), '\D', '', 'g'), 3), 'mask', private.tv_mask(o.customer_phone),
               'created_at', o.created_at, 'guests', o.guests) order by o.created_at, o.code)
        from public.orders o
       where o.status = 'Chờ điều xe' and coalesce(o.driver_codes, '') = '' and o.created_at > now() - interval '1 day'
    ), '[]'::jsonb),
    'waitlist', coalesce((
      select jsonb_agg(jsonb_build_object('seq', w.seq, 'last3', right(w.phone, 3), 'mask', private.tv_mask(w.phone), 'created_at', w.created_at,
               'called', w.status = 'da_goi', 'guests', w.guests, 'foreign', w.is_foreign) order by w.seq)
        from public.waitlist w where w.day = v_day and w.status in ('cho', 'da_goi')
    ), '[]'::jsonb),
    'returning', coalesce((
      select jsonb_agg(jsonb_build_object('car', v.code, 'location', v.location) order by v.code)
        from public.vehicles v where v.status = 'Sẵn sàng' and v.location like 'Đang về bãi%'
    ), '[]'::jsonb),
    'running', coalesce((
      select jsonb_agg(jsonb_build_object('car', x.car, 'started_at', x.started_at) order by x.started_at)
        from (select v.code as car, min(o.started_at) as started_at
                from public.vehicles v
                left join public.orders o on o.status = 'Đang chạy' and o.vehicle_codes = v.code
               where v.status = 'Đang chạy' group by v.code) x
    ), '[]'::jsonb)
  );
end $$;
