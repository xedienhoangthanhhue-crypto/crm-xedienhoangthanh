-- 0073: hiện khoảng cách tới bãi điểm danh trước khi bấm Vào ca / Ra ca (chủ chốt 14/12/2026).
-- Máy chủ tính, chỉ trả TÊN nơi gần nhất + số mét + bán kính cho phép. KHÔNG trả toạ độ bãi (AGENTS 9). Không ghi gì.
create or replace function public.attendance_distance(p_lat double precision, p_lng double precision) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare n record;
begin
  if public.my_staff_id() is null then raise exception 'Tài khoản chưa gắn nhân viên' using errcode = '42501'; end if;
  if p_lat is null or p_lng is null or p_lat not between -90 and 90 or p_lng not between -180 and 180 then
    raise exception 'Toạ độ không hợp lệ';
  end if;
  select * into n from private.att_nearest(public.my_role()::text, p_lat, p_lng);
  return jsonb_build_object('place', n.place, 'distance_m', round(n.dist), 'radius_m', round(n.radius),
                            'ok', n.dist <= n.radius, 'need_m', greatest(0, round(n.dist - n.radius)));
end $$;
revoke all on function public.attendance_distance(double precision, double precision) from public, anon;
grant execute on function public.attendance_distance(double precision, double precision) to authenticated;
