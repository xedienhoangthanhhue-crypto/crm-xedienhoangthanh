-- Chủ chốt (04/12/2026): lái xe được xem SĐT khách để liên lạc, thay cho việc gõ SĐT dưới ảnh vé trên Zalo.
-- Giới hạn để vẫn an toàn (thay luật cũ "lái xe không bao giờ thấy SĐT"):
--  * chỉ SĐT của ĐƠN LÁI XE ĐANG GIỮ (tới lượt / đang chạy); xong chuyến là không xem được nữa;
--  * mỗi lần xem là một lần gọi riêng, có giới hạn tần suất và ghi change_log `PHONE_VIEW` (không ghi số);
--  * không có trong danh sách / bảng điều xe / realtime; không nằm trong URL, log hay cache (AGENTS 9).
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
  if oc is null then raise exception 'Bạn chưa có khách để xem số điện thoại'; end if;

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
