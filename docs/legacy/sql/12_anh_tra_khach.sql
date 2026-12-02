-- 12. Ảnh trả khách: lái xe chụp ảnh khách vừa xuống xe khi bấm "ĐÃ TRẢ KHÁCH"
-- Chạy 1 lần trong Supabase → SQL Editor → Run. Chạy lại nhiều lần cũng không sao.

-- Đơn lưu đường dẫn ảnh (đoàn nhiều xe: mỗi lái xe 1 ảnh, cách nhau bằng dấu phẩy)
alter table orders add column if not exists dropoff_photos text;

-- Kho ảnh riêng tư (không công khai), mỗi ảnh tối đa 3 MB
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('tra-khach', 'tra-khach', false, 3145728, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update set public = false, file_size_limit = 3145728,
  allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp'];

-- Nhân viên đã đăng nhập (lái xe, quầy, điều hành...) được tải ảnh lên
drop policy if exists tra_khach_upload on storage.objects;
create policy tra_khach_upload on storage.objects for insert to authenticated
  with check (bucket_id = 'tra-khach' and my_role() is not null);

-- Ban giám đốc, vận hành, kế toán, quầy vé, kinh doanh xem được mọi ảnh; lái xe xem ảnh mình chụp
drop policy if exists tra_khach_read on storage.objects;
create policy tra_khach_read on storage.objects for select to authenticated
  using (bucket_id = 'tra-khach' and (
    my_role() in ('giam_doc', 'dieu_hanh', 'ke_toan', 'ban_ve', 'kinh_doanh') or owner = auth.uid()
  ));
