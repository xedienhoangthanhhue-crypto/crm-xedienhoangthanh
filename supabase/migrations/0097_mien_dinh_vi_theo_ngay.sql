-- 0097: chủ cho miễn định vị CHO MỘT NGƯỜI THẬT trong MỘT NGÀY (chủ chốt 16/12/2026).
-- app_settings.att_skip_today = 'NS-127:2026-12-16' (nhiều người cách nhau dấu phẩy). Ngày tính theo giờ Việt Nam; qua ngày tự hết.
insert into public.app_settings (key, value) values ('att_skip_today', '')
on conflict (key) do nothing;

create or replace function private.att_skip(p_code text) returns boolean
language sql stable security definer set search_path = '' as $$
  select (p_code like 'TEST-%'
     and p_code = any (string_to_array(replace(coalesce((select value from public.app_settings where key = 'att_skip_location'), ''), ' ', ''), ',')))
  or (p_code || ':' || ((now() at time zone 'Asia/Ho_Chi_Minh')::date)::text)
     = any (string_to_array(replace(coalesce((select value from public.app_settings where key = 'att_skip_today'), ''), ' ', ''), ','))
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
    new.note := case when new.staff_code like 'TEST-%' then 'Tài khoản thử (bỏ qua vị trí)' else 'Chủ cho miễn định vị hôm nay' end;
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
