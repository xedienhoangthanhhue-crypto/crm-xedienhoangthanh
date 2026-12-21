-- 0119: RA CA ở đâu cũng được (chủ chốt 21/12/2026). Ngoài phạm vi bãi điểm danh vẫn cho ra ca nhưng GHI CHÚ lại
-- ("Ra ca ngoài phạm vi: cách <bãi> N m") để quản lý xem. VÀO CA vẫn phải ở trong phạm vi.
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
  -- Ra ca không lấy được vị trí (tắt GPS...) vẫn cho ra, ghi chú rõ
  if new.kind = 'ra' and (new.lat is null or new.lng is null) then
    new.lat := coalesce(new.lat, 0);
    new.lng := coalesce(new.lng, 0);
    new.distance_m := null;
    new.note := 'Ra ca không lấy được vị trí';
    return new;
  end if;
  if new.lat is null or new.lng is null then raise exception 'Cần bật định vị để điểm danh'; end if;
  if new.lat not between -90 and 90 or new.lng not between -180 and 180 then raise exception 'Toạ độ không hợp lệ'; end if;
  select * into n from private.att_nearest(v_role, new.lat, new.lng);
  new.distance_m := round(n.dist);
  if n.dist > n.radius then
    if new.kind = 'ra' then
      new.note := 'Ra ca ngoài phạm vi: cách ' || n.place || ' ' || round(n.dist) || ' m';
      return new;
    end if;
    raise exception 'Bạn đang cách % khoảng % m, cần ở trong bán kính % m để điểm danh', n.place, round(n.dist), round(n.radius);
  end if;
  new.note := n.place;
  return new;
end $$;
