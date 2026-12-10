-- Chủ chốt 10/12/2026: lái xe KHÔNG xem được số đủ của khách đang chờ xe (tránh gọi khách bỏ mua vé ra đón riêng).
-- Danh sách chờ (driver_waiting) vẫn chỉ có SĐT che. Giữ tên hàm để bản app cũ không vỡ, nhưng luôn từ chối.
create or replace function public.driver_waiting_phone(p_code text) returns text
language plpgsql security definer set search_path = '' as $$
begin
  perform private.assert_perm('queue.self');
  raise exception 'Lái xe không xem được số điện thoại đủ của khách đang chờ';
end $$;
revoke execute on function public.driver_waiting_phone(text) from public, anon;
grant execute on function public.driver_waiting_phone(text) to authenticated;
