-- 10_bai_fanpage.sql — Bài đăng Fanpage: soạn → chờ duyệt → Giám đốc duyệt → tự đăng/đặt lịch lên Facebook
-- Chạy 1 lần trong Supabase SQL Editor. Chạy lại cũng không sao.

create table if not exists fb_posts (
  id bigint generated always as identity primary key,
  title text,
  message text not null default '',
  media_type text not null default 'none' check (media_type in ('none','photo','video')),
  media_url text,
  scheduled_at timestamptz,               -- trống = đăng ngay khi duyệt
  status text not null default 'nhap'
    check (status in ('nhap','cho_duyet','da_len_lich','da_dang','loi','huy')),
  fb_post_id text,
  error text,
  created_by text default my_code(),
  approved_by text,
  approved_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table fb_posts enable row level security;

drop policy if exists fbp_read on fb_posts;
drop policy if exists fbp_insert on fb_posts;
drop policy if exists fbp_update_gd on fb_posts;
drop policy if exists fbp_update_kd on fb_posts;
drop policy if exists fbp_delete on fb_posts;

-- Xem: Giám đốc, Kinh doanh, Điều hành
create policy fbp_read on fb_posts for select to authenticated
  using (my_role() in ('giam_doc','kinh_doanh','dieu_hanh'));

-- Soạn bài: Giám đốc, Kinh doanh (chỉ ở trạng thái nháp / chờ duyệt)
create policy fbp_insert on fb_posts for insert to authenticated
  with check (my_role() in ('giam_doc','kinh_doanh') and status in ('nhap','cho_duyet'));

-- Giám đốc sửa mọi thứ (duyệt = đổi sang da_len_lich/da_dang, do máy chủ /api/fb-publish làm)
create policy fbp_update_gd on fb_posts for update to authenticated
  using (my_role() = 'giam_doc') with check (my_role() = 'giam_doc');

-- Kinh doanh chỉ sửa bài chưa duyệt, và không tự duyệt được
create policy fbp_update_kd on fb_posts for update to authenticated
  using (my_role() = 'kinh_doanh' and status in ('nhap','cho_duyet','loi'))
  with check (my_role() = 'kinh_doanh' and status in ('nhap','cho_duyet'));

-- Xoá: Giám đốc; Kinh doanh chỉ xoá nháp của mình
create policy fbp_delete on fb_posts for delete to authenticated
  using (my_role() = 'giam_doc' or (my_role() = 'kinh_doanh' and status = 'nhap' and created_by = my_code()));

create or replace function fb_posts_touch() returns trigger language plpgsql as $$
begin new.updated_at := now(); return new; end $$;
drop trigger if exists trg_fb_posts_touch on fb_posts;
create trigger trg_fb_posts_touch before update on fb_posts for each row execute function fb_posts_touch();

-- Kho ảnh/video cho bài đăng (công khai để Facebook tải được)
insert into storage.buckets (id, name, public)
values ('fb-media', 'fb-media', true)
on conflict (id) do update set public = true;

drop policy if exists fbm_upload on storage.objects;
drop policy if exists fbm_delete on storage.objects;
create policy fbm_upload on storage.objects for insert to authenticated
  with check (bucket_id = 'fb-media' and my_role() in ('giam_doc','kinh_doanh'));
create policy fbm_delete on storage.objects for delete to authenticated
  using (bucket_id = 'fb-media' and my_role() = 'giam_doc');
