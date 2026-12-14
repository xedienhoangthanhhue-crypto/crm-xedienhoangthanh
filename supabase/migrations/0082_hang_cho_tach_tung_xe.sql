-- 0082: đoàn nhiều xe ở hàng chờ đăng ký được tách thành từng ô, mỗi ô một xe (7 khách), cùng mã đoàn để tô màu (chủ chốt 14/12/2026).
-- Thêm cột trước, không đổi quyền, không lộ SĐT. Dòng cũ giữ nguyên (group_size = 1).
alter table public.waitlist add column if not exists group_id uuid;
alter table public.waitlist add column if not exists group_seq int not null default 1;
alter table public.waitlist add column if not exists group_size int not null default 1;
drop index if exists public.waitlist_day_phone_open_uniq;
create unique index if not exists waitlist_day_phone_open_uniq on public.waitlist (day, phone, group_seq) where status in ('cho', 'da_goi');

CREATE OR REPLACE FUNCTION public.waitlist_add(p_phone text, p_guests integer, p_name text DEFAULT NULL::text, p_note text DEFAULT NULL::text, p_foreign boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_day date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_phone text := regexp_replace(coalesce(p_phone, ''), '\D', '', 'g');
  v_seq int; v_id uuid; v_first_id uuid; v_first_seq int; v_gid uuid := gen_random_uuid(); v_n int; v_i int; v_g int;
begin
  perform private.assert_perm('waitlist.manage');
  if coalesce(p_foreign, false) then
    if coalesce(p_phone, '') ~ '[[:alpha:]]' then raise exception 'Số điện thoại / WhatsApp chỉ gồm chữ số, dấu + và khoảng trắng — ghi chú đặc điểm khách vào ô Tên'; end if;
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
  v_n := ceil(p_guests / 7.0)::int;
  for v_i in 1..v_n loop
    select coalesce(max(seq), 0) + 1 into v_seq from public.waitlist where day = v_day;
    v_g := least(7, p_guests - (v_i - 1) * 7);
    insert into public.waitlist (day, seq, created_by, customer_name, phone, guests, note, is_foreign, group_id, group_seq, group_size)
    values (v_day, v_seq, public.my_code(), nullif(btrim(p_name), ''), v_phone, v_g, nullif(btrim(p_note), ''), coalesce(p_foreign, false), v_gid, v_i, v_n)
    returning id into v_id;
    if v_i = 1 then v_first_id := v_id; v_first_seq := v_seq; end if;
    insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
    values (public.my_code(), public.my_role()::text, 'waitlist', v_id::text, 'WAITLIST_ADD',
            jsonb_build_object('seq', v_seq, 'guests', v_g, 'foreign', coalesce(p_foreign, false), 'group_seq', v_i, 'group_size', v_n));
  end loop;
  return jsonb_build_object('id', v_first_id, 'seq', v_first_seq);
end $function$;

CREATE OR REPLACE FUNCTION public.lead_to_waitlist(p_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_day date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  l record; v_seq int; v_id uuid; v_ctv text; v_first_id uuid; v_first_seq int; v_gid uuid := gen_random_uuid(); v_n int; v_i int; v_g int;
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
  v_n := greatest(1, ceil(l.guests / 7.0)::int);
  for v_i in 1..v_n loop
    select coalesce(max(seq), 0) + 1 into v_seq from public.waitlist where day = v_day;
    v_g := least(7, l.guests - (v_i - 1) * 7);
    insert into public.waitlist (day, seq, created_by, customer_name, phone, guests, note, is_foreign, route_code, ctv_code, group_id, group_seq, group_size)
    values (v_day, v_seq, public.my_code(), l.customer_name, l.phone, v_g,
            left('Khách CTV ' || coalesce(v_ctv, l.ctv_code) || coalesce(' · ' || nullif(btrim(l.note), ''), ''), 300), false,
            l.route_code, l.ctv_code, v_gid, v_i, v_n)
    returning id into v_id;
    if v_i = 1 then v_first_id := v_id; v_first_seq := v_seq; end if;
    insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
    values (public.my_code(), public.my_role()::text, 'waitlist', v_id::text, 'WAITLIST_ADD',
            jsonb_build_object('seq', v_seq, 'guests', v_g, 'from_lead', l.id, 'group_seq', v_i, 'group_size', v_n));
  end loop;
  return jsonb_build_object('id', v_first_id, 'seq', v_first_seq);
end $function$;

CREATE OR REPLACE FUNCTION public.waitlist_list()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
      'route_name', r.name, 'ctv_name', coalesce(s.full_name, w.ctv_code),
      'group_id', w.group_id, 'group_seq', w.group_seq, 'group_size', w.group_size) order by w.seq)
      from public.waitlist w
      left join public.routes r on r.code = w.route_code
      left join public.staff s on s.code = w.ctv_code
     where w.day = v_day and w.status in ('cho', 'da_goi')
  ), '[]'::jsonb));
end $function$;
