-- 0092: lưu giới tính nhân viên để màn VÀO CA xưng "anh" / "chị" đúng người (chủ chốt 15/12/2026).
-- Chỉ dùng để xưng hô trên màn hình, không phải bí mật. NULL = chưa biết (màn chỉ gọi tên).
alter table public.staff add column if not exists gender text;
alter table public.staff drop constraint if exists staff_gender_check;
alter table public.staff add constraint staff_gender_check check (gender is null or gender in ('nam', 'nu'));

create or replace function public.attendance_me() returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'last_kind', (select kind from public.attendance where staff_code = public.my_code()
                   and (at at time zone 'Asia/Ho_Chi_Minh')::date = (now() at time zone 'Asia/Ho_Chi_Minh')::date order by at desc limit 1),
    'last_at', (select at from public.attendance where staff_code = public.my_code()
                 and (at at time zone 'Asia/Ho_Chi_Minh')::date = (now() at time zone 'Asia/Ho_Chi_Minh')::date order by at desc limit 1),
    'has_staff', public.my_staff_id() is not null,
    'skip_location', coalesce(private.att_skip(public.my_code()), false),
    'gender', (select s.gender from public.staff s where s.id = public.my_staff_id()))
$$;
