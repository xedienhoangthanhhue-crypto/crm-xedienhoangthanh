-- Lái xe báo trả khách trong MỘT bước (27/12/2026).
-- Trước đây máy lái xe gọi hai lần: gắn ảnh (order_add_dropoff_photo) rồi mới đóng chuyến (driver_dropoff).
-- Vé HD-26122026-0045: ảnh tới máy chủ 15:47:24, mạng yếu nên lần gọi thứ hai không tới → chuyến vẫn "Đang chạy",
-- lái xe phải chụp lại lúc 16:14 và bị tính trễ 6 phút.
-- Giờ gắn ảnh và đóng chuyến nằm chung một giao dịch: máy chủ đã nhận ảnh là chuyến đã đóng.
-- Không đổi cách tính tiền: giờ trả vẫn là giờ máy chủ lúc đóng chuyến (QA-103b giữ nguyên).
-- Hai hàm cũ giữ lại cho màn hình cũ đang mở (AGENTS 23).
create or replace function public.driver_finish_trip(p_code text, p_path text, p_place text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me  text := public.my_code();
  d   date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  o   public.orders%rowtype;
  ds  public.driver_status%rowtype;
  had boolean;
begin
  perform private.assert_perm('queue.self');
  -- cùng thứ tự khoá với driver_dropoff: đơn, dòng lái xe, rồi mới ghi đơn
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));
  select * into ds from public.driver_status where day = d and staff_code = me for update;
  select * into o from public.orders where code = p_code;
  if o.code is null or not coalesce(public.my_in_codes(o.driver_codes), false) then
    raise exception 'Đơn này không phải của bạn';
  end if;
  had := p_path = any (string_to_array(coalesce(o.dropoff_photos, ''), ','));

  if ds.state is distinct from 'dang_chay' or ds.order_code is distinct from p_code then
    -- gửi lại vì mạng yếu mà lần trước đã xong: trả đúng kết quả cũ, không đóng hai lần
    if had then
      return jsonb_build_object('busy', false, 'trips', coalesce(ds.trips, 0), 'finished', o.status = 'Hoàn tất',
                                'overtime_min', o.overtime_min, 'overtime_amount', o.overtime_amount);
    end if;
    raise exception 'Chuyến % không còn là chuyến bạn đang chạy, tải lại trang', p_code;
  end if;

  if not had then perform public.order_add_dropoff_photo(p_code, p_path); end if;
  return public.driver_dropoff(p_place);
end $$;

revoke execute on function public.driver_finish_trip(text, text, text) from public, anon;
grant execute on function public.driver_finish_trip(text, text, text) to authenticated;
