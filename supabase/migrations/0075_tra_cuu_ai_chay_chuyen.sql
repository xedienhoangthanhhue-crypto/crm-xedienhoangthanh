-- 0075: tra cứu "ai chạy chuyến này" khi khách phàn nàn (chủ chốt 14/12/2026).
-- Quầy vé, lái xe, điều hành gõ 3 số cuối hoặc cả số SĐT khách (hoặc mã vé) → thấy xe nào, lái xe nào, đón / trả lúc mấy giờ, trả ở đâu.
-- Gõ cả số vẫn tra được, nhưng kết quả LUÔN chỉ hiện SĐT dạng che (090****111), không bao giờ trả số đủ. Giới hạn tần suất + nhật ký PHONE_LOOKUP như orders_list.
create or replace function public.trip_lookup(p_q text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_staff bigint := public.my_staff_id();
  q text := nullif(btrim(coalesce(p_q, '')), '');
  digits text := regexp_replace(coalesce(p_q, ''), '\D', '', 'g');
  by_phone boolean;
  full_phone text;
  v_hits int;
begin
  if not (private.has_perm('queue.self') or private.has_perm('queue.reorder') or private.has_perm('queue.view')
          or private.has_perm('ticket.view')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  if v_staff is null then raise exception 'Tài khoản chưa gắn nhân viên' using errcode = '42501'; end if;
  if q is null then raise exception 'Gõ 3 số cuối SĐT khách hoặc mã vé'; end if;
  by_phone := q ~ '^[0-9 +.-]+$';
  if by_phone and length(digits) <> 3 and length(digits) not between 9 and 11 then
    raise exception 'Gõ 3 số cuối hoặc cả số SĐT của khách';
  end if;
  if by_phone and length(digits) > 3 then
    full_phone := case when left(digits, 2) = '84' then '0' || substr(digits, 3) else digits end;
  end if;
  if not by_phone and length(q) < 4 then raise exception 'Mã vé gõ từ 4 ký tự trở lên'; end if;

  delete from private.lookup_hits where at < now() - interval '5 minutes';
  select count(*) into v_hits from private.lookup_hits where staff_id = v_staff and at > now() - interval '1 minute';
  if v_hits >= 30 then raise exception 'Tra quá nhanh, chờ một chút rồi tra lại'; end if;
  insert into private.lookup_hits (staff_id) values (v_staff);
  if by_phone then
    insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
    values (public.my_code(), public.my_role()::text, 'orders', '*', 'PHONE_LOOKUP', jsonb_build_object('kind', case when full_phone is null then 'last3' else 'full' end, 'via', 'trip_lookup'));
  end if;

  return jsonb_build_object('now', now(), 'rows', coalesce((
    select jsonb_agg(row_to_json(t)::jsonb order by t.created_at desc) from (
      select o.code, o.created_at, o.status,
             case when coalesce(o.customer_phone, '') = '' then ''
                  else left(o.customer_phone, 3) || '****' || right(o.customer_phone, 3) end as phone_masked,
             r.name as route_name, o.guests, o.vehicle_codes as cars,
             (select string_agg(s.full_name, ', ' order by s.code) from public.staff s
               where s.code = any (string_to_array(replace(coalesce(o.driver_codes, ''), ' ', ''), ','))) as drivers,
             o.started_at, o.dropoff_at, o.dropoff_place, o.counter
        from public.orders o join public.routes r on r.code = o.route_code
       where o.created_at > now() - interval '30 days' and o.status <> 'Hủy'
         and ((by_phone and full_phone is null and right(coalesce(o.customer_phone, ''), 3) = digits)
              or (by_phone and full_phone is not null and o.customer_phone = full_phone)
              or (not by_phone and o.code ilike '%' || replace(replace(q, '%', ''), '_', '') || '%'))
       order by o.created_at desc
       limit 30
    ) t), '[]'::jsonb));
end $$;
revoke all on function public.trip_lookup(text) from public, anon;
grant execute on function public.trip_lookup(text) to authenticated;
