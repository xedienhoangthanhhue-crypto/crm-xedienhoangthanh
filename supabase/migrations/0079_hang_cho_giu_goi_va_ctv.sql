-- 0079: khách CTV đưa vào hàng chờ mang theo GÓI khách muốn đi và CTV giới thiệu;
-- bấm "Bán" từ hàng chờ thì Bán nhanh điền sẵn gói, tên, SĐT (che), số khách.
alter table public.waitlist add column if not exists route_code text references public.routes (code);
alter table public.waitlist add column if not exists ctv_code text;

create or replace function public.lead_to_waitlist(p_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_day date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  l record; v_seq int; v_id uuid; v_ctv text;
begin
  perform private.assert_perm('waitlist.manage');
  select * into l from public.ctv_leads where id = p_id and day = v_day;
  if not found then raise exception 'Không tìm thấy khách CTV này hôm nay'; end if;
  if l.status <> 'moi' then raise exception 'Khách này đã mua vé hoặc đã bị hủy, không đưa vào hàng chờ được'; end if;
  if exists (select 1 from public.waitlist where day = v_day and phone = l.phone and status in ('cho', 'da_goi')) then
    raise exception 'Khách này đã đăng ký chờ rồi';
  end if;
  select full_name into v_ctv from public.staff where code = l.ctv_code;
  perform pg_advisory_xact_lock(hashtext('waitlist:' || v_day::text));
  select coalesce(max(seq), 0) + 1 into v_seq from public.waitlist where day = v_day;
  insert into public.waitlist (day, seq, created_by, customer_name, phone, guests, note, is_foreign, route_code, ctv_code)
  values (v_day, v_seq, public.my_code(), l.customer_name, l.phone, l.guests,
          left('Khách CTV ' || coalesce(v_ctv, l.ctv_code) || coalesce(' · ' || nullif(btrim(l.note), ''), ''), 300), false,
          l.route_code, l.ctv_code)
  returning id into v_id;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'waitlist', v_id::text, 'WAITLIST_ADD',
          jsonb_build_object('seq', v_seq, 'guests', l.guests, 'from_lead', l.id));
  return jsonb_build_object('id', v_id, 'seq', v_seq);
end $$;

create or replace function public.waitlist_get(p_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare w public.waitlist%rowtype; v_ctv text;
begin
  perform private.assert_perm('waitlist.manage');
  select * into w from public.waitlist where id = p_id and status in ('cho', 'da_goi');
  if not found then raise exception 'Khách này không còn trong hàng chờ'; end if;
  select full_name into v_ctv from public.staff where code = w.ctv_code;
  return jsonb_build_object('id', w.id, 'seq', w.seq, 'name', w.customer_name, 'phone', coalesce(private.mask_phone(w.phone), ''),
                             'guests', w.guests, 'is_foreign', w.is_foreign, 'route_code', w.route_code,
                             'ctv_name', coalesce(v_ctv, w.ctv_code));
end $$;

create or replace function public.waitlist_list() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_day date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_ready int; v_waiting int; v_held int; v_free int;
begin
  if not (private.has_perm('waitlist.manage') or private.has_perm('waitlist.view')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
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
      'hold_until', w.hold_until, 'note', w.note, 'is_foreign', w.is_foreign,
      'route_name', r.name, 'ctv_name', coalesce(s.full_name, w.ctv_code)) order by w.seq)
      from public.waitlist w
      left join public.routes r on r.code = w.route_code
      left join public.staff s on s.code = w.ctv_code
     where w.day = v_day and w.status in ('cho', 'da_goi')
  ), '[]'::jsonb));
end $$;
