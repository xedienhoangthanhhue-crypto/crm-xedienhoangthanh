-- 0106: thêm điểm điểm danh thứ 3 cho LÁI XE: 46 Đinh Công Tráng (Trường Thêm) — chủ chốt 17/12/2026.
-- Dành cho lái xe quên điểm danh ở bãi. Các vai khác không dùng điểm này. Bán kính = bán kính chung (att_radius, mặc định 150 m).
create or replace function private.att_nearest(p_role text, p_lat double precision, p_lng double precision, out place text, out dist double precision, out radius double precision)
language plpgsql stable security definer set search_path = '' as $$
declare
  base double precision := coalesce(nullif(private.att_setting('att_radius', '150'), '')::double precision, 150);
begin
  select x.name, x.d, x.r into place, dist, radius from (
    select v.name, private.att_haversine(p_lat, p_lng, v.lat, v.lng) as d, v.r
      from (values
        ('Bãi xe Trần Văn Kỳ',            16.475690::double precision,         107.571145::double precision,        base),
        ('Bãi xe Dịch vụ',                16.471338::double precision,         107.581577::double precision,        base),
        ('46 Đinh Công Tráng (Trường Thêm)', 16.468540831625685::double precision, 107.57777040968138::double precision, base),
        ('Trong Đại Nội',                 16.46877::double precision,          107.57833::double precision,         450::double precision)
      ) as v(name, lat, lng, r)
     where (v.name <> 'Trong Đại Nội' or p_role = 'ban_ve')
       and (v.name not like '46 Đinh Công Tráng%' or p_role = 'lai_xe')
  ) x order by x.d - x.r limit 1;
end $$;
