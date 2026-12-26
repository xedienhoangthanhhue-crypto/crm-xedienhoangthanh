-- 0134: GPS thấy xe đứng ở bãi Thái Hòa thì tự ghi xe đã về bãi, lái xe không phải bấm (chủ chốt 26/12/2026).
-- Nút "ĐÃ VỀ BÃI" (0120) giữ nguyên để dùng khi GPS mất tín hiệu.
-- App gửi số xe + lúc GPS báo; máy chủ chỉ đổi xe còn nhãn "Đang về bãi", tín hiệu phải có SAU lúc trả khách ít nhất 1 phút.
-- Quyền: có fleet.gps (quầy, điều hành, giám đốc) thì ghi cho mọi xe; lái xe chỉ ghi được xe mình đang giữ hôm nay.
create or replace function public.cars_arrived_by_gps(p_cars jsonb) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  every_car boolean := private.has_perm('fleet.gps');
  own       text;
  changed   text[];
begin
  if not every_car then
    perform private.assert_perm('queue.self');
    select ds.car_code into own from public.driver_status ds
     where ds.day = (now() at time zone 'Asia/Ho_Chi_Minh')::date and ds.staff_code = public.my_code();
  end if;
  if jsonb_typeof(p_cars) is distinct from 'array' then raise exception 'Danh sách xe chưa đúng'; end if;
  if jsonb_array_length(p_cars) > 200 then raise exception 'Danh sách xe quá dài'; end if;

  perform set_config('app.queue_sys', '1', true);
  with seen as (
    select x.code, max(x.at) as at from jsonb_to_recordset(p_cars) as x(code text, at timestamptz) group by x.code
  ), upd as (
    update public.vehicles v
       set location = 'Bãi xe · GPS báo lúc ' || to_char(s.at at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI DD/MM'), updated_at = now()
      from seen s
     where v.code = s.code and v.status = 'Sẵn sàng' and v.location like 'Đang về bãi%'
       and s.at >= v.updated_at + interval '1 minute' and s.at <= now() + interval '1 minute'
       and (every_car or v.code = own)
    returning v.code
  )
  select coalesce(array_agg(upd.code order by upd.code), '{}') into changed from upd;
  perform set_config('app.queue_sys', '0', true);
  return jsonb_build_object('cars', to_jsonb(changed));
end $$;

revoke execute on function public.cars_arrived_by_gps(jsonb) from public, anon;
grant execute on function public.cars_arrived_by_gps(jsonb) to authenticated;
