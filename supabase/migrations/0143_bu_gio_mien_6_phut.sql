-- 0143: miễn bù giờ tới 6 phút (trước là 5), chủ chốt 02/01/2027. Mức đầu thành 7–9 phút: 30.000đ; các mức khác giữ nguyên.
-- Áp cho mọi gói có bù giờ, với chuyến trả khách từ lúc chạy migration. Đơn đã hoàn tất giữ nguyên số tiền.
update public.overtime_rates set from_min = 7 where from_min = 6;

-- Đơn cũ trễ 6 phút đã chốt 30.000đ vẫn phải ra đúng tên dòng hóa đơn và số phút tính: dưới mức đầu thì lấy mức đầu.
-- Hai hàm này chỉ để GHI TÊN khoản đã có tiền; có thu hay không do private.ot_max quyết định.
create or replace function private.ot_billed(p_otmin int) returns int
language sql stable security definer set search_path = '' as $$
  select coalesce((select t.billed_min from public.overtime_rates t
                    where p_otmin > 0 and t.from_min <= greatest(p_otmin, (select min(m.from_min) from public.overtime_rates m))
                    order by t.from_min desc limit 1), 0)
$$;
create or replace function private.ot_label(p_otmin int) returns text
language sql stable security definer set search_path = '' as $$
  select t.label from public.overtime_rates t
   where p_otmin > 0 and t.from_min <= greatest(p_otmin, (select min(m.from_min) from public.overtime_rates m))
   order by t.from_min desc limit 1
$$;
revoke execute on function private.ot_billed(int), private.ot_label(int) from public, anon, authenticated;
