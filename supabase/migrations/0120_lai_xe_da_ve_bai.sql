-- 0120: lái xe bấm "ĐÃ VỀ BÃI" khi xe về tới bãi Thái Hòa đón khách.
-- Trước đây nhãn "Đang về bãi" chỉ tự hết sau 30 phút; điều hành không biết xe đã tới thật chưa.
create or replace function public.driver_arrived() returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  me text := public.my_code();
  d  date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  ds public.driver_status%rowtype;
  n  integer;
begin
  perform private.assert_perm('queue.self');
  select * into ds from public.driver_status where day = d and staff_code = me;
  if not found or ds.car_code is null then raise exception 'Bạn chưa nhận xe hôm nay'; end if;
  if ds.state in ('toi_luot', 'dang_chay') then raise exception 'Xe đang chạy khách, trả khách xong mới báo về bãi'; end if;
  perform set_config('app.queue_sys', '1', true);
  update public.vehicles set location = 'Bãi xe', updated_at = now()
   where code = ds.car_code and status = 'Sẵn sàng' and location like 'Đang về bãi%';
  get diagnostics n = row_count;
  perform set_config('app.queue_sys', '0', true);
  return jsonb_build_object('car', ds.car_code, 'changed', n > 0);
end $$;

revoke execute on function public.driver_arrived() from public, anon;
grant execute on function public.driver_arrived() to authenticated;
