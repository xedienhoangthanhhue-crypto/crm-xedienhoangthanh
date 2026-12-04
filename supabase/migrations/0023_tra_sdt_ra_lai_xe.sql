-- Khách gọi điều hành báo quên đồ: gõ SĐT (3 số cuối hoặc cả số) → thấy đơn, xe và LÁI XE chở đoàn đó (chủ nêu 04/12/2026).
-- SĐT vẫn hiện dạng che; tra theo SĐT vẫn giới hạn tần suất + ghi nhật ký PHONE_LOOKUP (không ghi số).
create or replace function public.orders_list(
  p_filter text default 'dang_xu_ly', p_day date default null,
  p_source text default null, p_ctv text default null, p_q text default null)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  today date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_staff bigint := public.my_staff_id();
  q text := nullif(trim(coalesce(p_q, '')), '');
  digits text := regexp_replace(coalesce(p_q, ''), '\D', '', 'g');
  by_phone boolean := false;
  full_phone text;
  v_hits int;
  d date := p_day;
begin
  perform private.assert_perm('ticket.view');
  if p_filter not in ('dang_xu_ly', 'hoan_tat', 'huy', 'tat_ca') then raise exception 'Bộ lọc không hợp lệ'; end if;
  if p_ctv is not null and p_ctv !~ '^[A-Za-z0-9_-]{1,20}$' then raise exception 'Mã CTV không hợp lệ'; end if;

  if q is not null then
    -- tra SĐT: 3 số cuối, hoặc cả số (khách gọi điều hành báo quên đồ); 84… → 0… như mọi nơi khác
    by_phone := q ~ '^[0-9 +.-]+$' and (length(digits) = 3 or length(digits) between 9 and 11);
    if by_phone and length(digits) > 3 then
      full_phone := case when left(digits, 2) = '84' then '0' || substr(digits, 3) else digits end;
    end if;
    delete from private.lookup_hits where at < now() - interval '5 minutes';
    select count(*) into v_hits from private.lookup_hits where staff_id = v_staff and at > now() - interval '1 minute';
    if v_hits >= 60 then raise exception 'Tra quá nhanh, chờ một chút rồi tra lại'; end if;
    insert into private.lookup_hits (staff_id) values (v_staff);
    if by_phone then
      insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
      values (public.my_code(), public.my_role()::text, 'orders', '*', 'PHONE_LOOKUP', jsonb_build_object('kind', case when full_phone is null then 'last3' else 'full' end));
    end if;
  end if;
  -- đang xử lý: không giới hạn ngày (đơn chưa thu từ hôm trước vẫn phải hiện); còn lại mặc định hôm nay; tra cứu: 30 ngày
  if d is null and p_filter <> 'dang_xu_ly' and q is null then d := today; end if;

  return coalesce((
    select jsonb_agg(row_to_json(t)::jsonb order by t.created_at desc) from (
      select o.code, o.created_at, o.status, o.customer_name,
             case when coalesce(o.customer_phone, '') = '' then ''
                  else left(o.customer_phone, 3) || '****' || right(o.customer_phone, 3) end as phone_masked,
             o.guests, o.vehicles_needed as vehicles, o.vehicle_codes as cars,
             (select string_agg(s.full_name, ', ' order by s.code) from public.staff s
               where s.code = any (string_to_array(replace(coalesce(o.driver_codes, ''), ' ', ''), ','))) as drivers,
             o.started_at, o.dropoff_at, r.name as route_name,
             o.amount, o.paid, o.payment_method, o.source, o.ctv_code, o.counter,
             (coalesce(o.dropoff_photos, '') <> '' or coalesce(o.pickup_photos, '') <> '') as has_photo, o.ot_waive_status as waive_status
        from public.orders o join public.routes r on r.code = o.route_code
       where (case p_filter
                when 'dang_xu_ly' then o.status in ('Chờ điều xe', 'Đang chạy') or (not o.paid and o.status <> 'Hủy')
                when 'hoan_tat' then o.status = 'Hoàn tất'
                when 'huy' then o.status = 'Hủy'
                else true end)
         and (d is null or (o.created_at at time zone 'Asia/Ho_Chi_Minh')::date = d)
         and (q is null or o.created_at > now() - interval '30 days')
         and (nullif(p_source, '') is null or o.source = p_source)
         and (nullif(p_ctv, '') is null or o.ctv_code = p_ctv)
         and (q is null
              or (by_phone and full_phone is null and right(coalesce(o.customer_phone, ''), 3) = digits)
              or (by_phone and full_phone is not null and o.customer_phone = full_phone)
              or (not by_phone and (o.code ilike '%' || replace(replace(q, '%', ''), '_', '') || '%'
                                    or o.customer_name ilike '%' || replace(replace(q, '%', ''), '_', '') || '%')))
       order by o.created_at desc
       limit 300
    ) t), '[]'::jsonb);
end $$;

revoke execute on function public.orders_list(text, date, text, text, text) from public, anon;
grant execute on function public.orders_list(text, date, text, text, text) to authenticated;
