-- Cấp quyền bảng tường minh. Project Supabase mới KHÔNG còn tự cấp quyền cho bảng trong schema public
-- (legacy dựa vào cấp mặc định đó), nên trang đọc đơn/gói/xe báo "permission denied for table ...".
-- Chỉ THÊM quyền đọc cho `authenticated`; hàng nào được đọc vẫn do RLS quyết (my_role() ...).
-- Ghi dữ liệu đi qua RPC SECURITY DEFINER (AGENTS 4), không cấp thêm quyền ghi trực tiếp ở đây.
-- Chạy lại trên production an toàn: cấp trùng quyền đã có thì không đổi gì.

grant select on public.orders, public.routes, public.vehicles, public.customers,
  public.shift_closings, public.fb_posts, public.audit_logs to authenticated;

-- TRUNCATE / TRIGGER / REFERENCES không bị RLS chặn và không có chỗ nào của app dùng → thu hồi.
revoke truncate, trigger, references on all tables in schema public from anon, authenticated;

-- Người chưa đăng nhập (anon) không cần đọc/ghi bảng nào: mọi màn đều sau đăng nhập. RLS vẫn chặn, đây là lớp thứ hai.
revoke all on all tables in schema public from anon;
