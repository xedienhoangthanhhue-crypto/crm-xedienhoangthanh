-- 0098: ghi "làm thay ca" được ngay ở bước chọn xe (chưa nhận xe). Chủ chốt 16/12/2026.
-- Trước đây bắt phải nhận xe rồi mới ghi được. Nay xe có thì ghi kèm xe, chưa có thì để trống; tổ trưởng/vận hành vẫn xác nhận như cũ.
create or replace function public.driver_cover(p_for text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me text := public.my_code();
  d  date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_car text;
  v_name text;
begin
  perform private.assert_perm('queue.self');
  if p_for is null or p_for = me then raise exception 'Chọn người bạn làm thay'; end if;
  select full_name into v_name from public.staff where code = p_for and active and role = 'lai_xe';
  if not found then raise exception 'Không tìm thấy lái xe %', p_for; end if;
  select car_code into v_car from public.driver_status where day = d and staff_code = me;
  if exists (select 1 from public.driver_events
              where day = d and staff_code = me and kind = 'lam_thay' and data ->> 'thay_cho' = p_for) then
    raise exception 'Bạn đã ghi làm thay cho % hôm nay', v_name;
  end if;
  insert into public.driver_events (staff_code, kind, car_code, data)
  values (me, 'lam_thay', v_car, jsonb_build_object('thay_cho', p_for, 'ten', v_name));
end $$;
