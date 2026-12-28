-- KHÓA CHẶN HÓA ĐƠN GỘP (chủ chốt 28/12/2026): mỗi hóa đơn đúng một vé, bất kể loại vé hay loại khách.
-- 9 hóa đơn gộp cũ (17–27/12) giữ nguyên nên chỉ bắt buộc từ lúc 0136 lên máy chủ (09:53 ngày 28/12/2026 giờ VN).
-- Không đụng công tắc / khóa tổng hóa đơn.
alter table public.einvoices drop constraint if exists einvoices_mot_ve_chk;
alter table public.einvoices add constraint einvoices_mot_ve_chk
  check (cardinality(order_codes) = 1 or created_at < timestamptz '2026-12-28 09:53:00+07');
