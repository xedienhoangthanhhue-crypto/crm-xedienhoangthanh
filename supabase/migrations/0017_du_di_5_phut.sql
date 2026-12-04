-- M07: chủ chốt lần cuối (04/12/2026): "du di 5 phút". Quá ≤ 5 phút → không thu;
-- quá trên 5 phút → thu ĐỦ số phút thật (không trừ 5). Ví dụ gói 60 phút: quá 5 → 0đ; quá 6 → 6 phút; quá 25 → 25 phút.
-- Dùng cơ chế sẵn có: ngưỡng miễn (overtime_grace_min) = 5, mức trừ (overtime_allowance_min) = 0.
insert into public.app_settings (key, value) values ('overtime_grace_min', '5')
  on conflict (key) do update set value = excluded.value;
insert into public.app_settings (key, value) values ('overtime_allowance_min', '0')
  on conflict (key) do update set value = excluded.value;
