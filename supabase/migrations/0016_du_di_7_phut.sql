-- M07: chủ chốt "du di 7 phút thôi" (04/12/2026). Gộp thành MỘT mức du di duy nhất:
--   phút tính tiền = quá − 7 (không âm); ngưỡng miễn riêng bỏ (= 0).
-- Quá ≤ 7 phút → không thu; quá 25 phút → tính 18 phút. orders.overtime_min vẫn lưu số phút quá thật.
-- Hai khoá vẫn nằm trong app_settings để M13 (Cài đặt) chỉnh sau; máy chủ kẹp du di trong 0–10 phút.

insert into public.app_settings (key, value) values ('overtime_allowance_min', '7')
  on conflict (key) do update set value = excluded.value;
insert into public.app_settings (key, value) values ('overtime_grace_min', '0')
  on conflict (key) do update set value = excluded.value;

create or replace function private.ot_allowance() returns int
language sql stable security definer set search_path = '' as $$
  select least(10, greatest(0, coalesce(nullif((select value from public.app_settings where key = 'overtime_allowance_min'), '')::int, 7)))
$$;
revoke execute on function private.ot_allowance() from public, anon, authenticated;
