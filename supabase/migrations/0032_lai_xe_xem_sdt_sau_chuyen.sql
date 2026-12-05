-- Chủ chốt (05/12/2026): xong chuyến lái xe vẫn xem được SĐT khách thêm 3 giờ (khách để quên đồ, hẹn trả khách...).
-- Đơn đang giữ vẫn ưu tiên; không có thì lấy chuyến Hoàn tất gần nhất của chính lái xe trong 3 giờ.
-- Giữ nguyên giới hạn: từng lần gọi riêng, giới hạn tần suất, change_log PHONE_VIEW (không ghi số), không vào danh sách/URL/cache.
create or replace function public.driver_customer_phone() returns text
language plpgsql security definer set search_path = '' as $$
declare
  me text := public.my_code();
  v_staff bigint := public.my_staff_id();
  d date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  oc text;
  ph text;
  v_hits int;
begin
  perform private.assert_perm('queue.self');
  select order_code into oc from public.driver_status
   where day = d and staff_code = me and state in ('toi_luot', 'dang_chay') and order_code is not null;
  if oc is null then
    select o.code into oc from public.orders o
     where o.status = 'Hoàn tất' and o.ended_at > now() - interval '3 hours'
       and public.my_in_codes(o.driver_codes)
     order by o.ended_at desc limit 1;
  end if;
  if oc is null then raise exception 'Bạn chưa có khách để xem số điện thoại (chỉ xem được đơn đang giữ và 3 giờ sau khi xong chuyến)'; end if;

  delete from private.lookup_hits where at < now() - interval '5 minutes';
  select count(*) into v_hits from private.lookup_hits where staff_id = v_staff and at > now() - interval '1 minute';
  if v_hits >= 20 then raise exception 'Xem quá nhanh, chờ một chút rồi xem lại'; end if;
  insert into private.lookup_hits (staff_id) values (v_staff);

  select coalesce(customer_phone, '') into ph from public.orders where code = oc;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (me, public.my_role()::text, 'orders', oc, 'PHONE_VIEW', jsonb_build_object('has_phone', ph <> ''));
  return ph;
end $$;

revoke execute on function public.driver_customer_phone() from public, anon;
grant execute on function public.driver_customer_phone() to authenticated;
