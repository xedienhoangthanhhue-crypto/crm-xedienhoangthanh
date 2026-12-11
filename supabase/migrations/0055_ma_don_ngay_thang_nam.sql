-- 0055: mã đơn đọc được ngày tháng năm: HD-ddmmyyyy-NNNN (vd HD-11122026-0001).
-- Số cuối chạy từ 0001 mỗi ngày giờ Việt Nam, nên số lớn nhất trong ngày = số vé đã bán hôm đó.
-- Đơn cũ giữ nguyên mã cũ (không sửa dữ liệu đã có).
create or replace function public.next_order_code() returns text
language plpgsql security definer set search_path = '' as $$
declare
  d date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  n int;
begin
  if public.my_role() is null then
    raise exception 'Không có quyền' using errcode = '42501';
  end if;
  insert into public.order_seq as s (day, last_n) values (d, 1)
    on conflict (day) do update set last_n = s.last_n + 1
    returning s.last_n into n;
  return 'HD-' || to_char(d, 'DDMMYYYY') || '-' || lpad(n::text, 4, '0');
end $$;
