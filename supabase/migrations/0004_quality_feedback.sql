-- 0004: phản hồi khách / sự cố (đang chỉ lưu trên máy ở legacy). Ghi qua RPC ở M13.

create table public.quality_feedback (
  id          uuid primary key default gen_random_uuid(),
  created_at  timestamptz not null default now(),
  created_by  text,
  kind        text not null check (kind in ('khen', 'gop_y', 'khieu_nai', 'su_co')),
  order_code  text,
  car_code    text,
  content     text not null check (length(btrim(content)) > 0),
  status      text not null default 'moi' check (status in ('moi', 'dang_xu_ly', 'da_xu_ly')),
  handled_by  text,
  handled_at  timestamptz
);
create index quality_feedback_created_idx on public.quality_feedback (created_at);

alter table public.quality_feedback enable row level security;
create policy quality_feedback_read on public.quality_feedback for select to authenticated
  using (public.my_role() in ('giam_doc', 'ke_toan', 'dieu_hanh'));
revoke all on public.quality_feedback from anon, authenticated;
grant select on public.quality_feedback to authenticated;

create trigger log_quality_feedback after insert or update or delete on public.quality_feedback
  for each row execute function public.log_change();
