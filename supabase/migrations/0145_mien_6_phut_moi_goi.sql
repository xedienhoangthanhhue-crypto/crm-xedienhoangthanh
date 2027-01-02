-- 0145: miễn bù giờ tới 6 phút cho MỌI gói có bù giờ (chủ chốt lại 02/01/2027, thay 0144 chỉ cho gói 30 phút).
-- Mức đầu thành 7–9 phút: 30.000đ; các mức khác giữ nguyên. Đơn đã hoàn tất giữ nguyên số tiền.
update public.overtime_rates set from_min = 7 where from_min = 6;

-- Không còn gói riêng: số phút không thu lấy thẳng từ bảng mức
create or replace function private.ot_free(p_dur int) returns int
language sql stable security definer set search_path = '' as $$ select private.ot_grace() $$;
revoke execute on function private.ot_free(int) from public, anon, authenticated;
