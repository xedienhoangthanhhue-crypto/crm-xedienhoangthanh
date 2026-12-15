-- 0090: tài khoản THỬ (mã bắt đầu "TEST-") được liệt kê trong app_settings.att_skip_location thì điểm danh không cần định vị
-- (chủ chốt 15/12/2026: để chủ thử vào ca / ra ca). Tài khoản thật KHÔNG bao giờ được bỏ qua, dù có ghi trong danh sách.
insert into public.app_settings (key, value) values ('att_skip_location', 'TEST-LX01')
on conflict (key) do nothing;

create or replace function private.att_skip(p_code text) returns boolean
language sql stable security definer set search_path = '' as $$
  select p_code like 'TEST-%'
     and p_code = any (string_to_array(replace(coalesce((select value from public.app_settings where key = 'att_skip_location'), ''), ' ', ''), ','))
$$;

create or replace function public.attendance_fill() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_role text := public.my_role()::text;
  n record;
begin
  new.at := now();
  new.staff_code := (select code from public.staff where id = public.my_staff_id());
  if new.staff_code is null then raise exception 'Tài khoản chưa gắn nhân viên'; end if;
  if private.att_skip(new.staff_code) then
    new.lat := coalesce(new.lat, 0);
    new.lng := coalesce(new.lng, 0);
    new.distance_m := 0;
    new.note := 'Tài khoản thử (bỏ qua vị trí)';
    return new;
  end if;
  if new.lat is null or new.lng is null then raise exception 'Cần bật định vị để điểm danh'; end if;
  if new.lat not between -90 and 90 or new.lng not between -180 and 180 then raise exception 'Toạ độ không hợp lệ'; end if;
  select * into n from private.att_nearest(v_role, new.lat, new.lng);
  if n.dist > n.radius then
    raise exception 'Bạn đang cách % khoảng % m, cần ở trong bán kính % m để điểm danh', n.place, round(n.dist), round(n.radius);
  end if;
  new.distance_m := round(n.dist);
  new.note := n.place;
  return new;
end $$;

create or replace function public.attendance_me() returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'last_kind', (select kind from public.attendance where staff_code = public.my_code()
                   and (at at time zone 'Asia/Ho_Chi_Minh')::date = (now() at time zone 'Asia/Ho_Chi_Minh')::date order by at desc limit 1),
    'last_at', (select at from public.attendance where staff_code = public.my_code()
                 and (at at time zone 'Asia/Ho_Chi_Minh')::date = (now() at time zone 'Asia/Ho_Chi_Minh')::date order by at desc limit 1),
    'has_staff', public.my_staff_id() is not null,
    'skip_location', coalesce(private.att_skip(public.my_code()), false))
$$;
