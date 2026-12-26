-- 0131: Khung đỏ "KHÁCH ĐÃ TRỄ GIỜ" ở màn lái xe chỉ hiện chuyến trả khách HÔM NAY (chủ báo 26/12/2026).
-- Trước đây khoản nào quầy chưa bấm "đã thu" thì khung hiện mãi sang ngày sau. Khoản cũ KHÔNG mất, KHÔNG đổi tiền:
-- vẫn nằm ở Đối soát (ot_pending) cho kế toán xử lý, giống ô BÙ GIỜ của quầy (0127).
create or replace function public.driver_ot_due() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.assert_perm('queue.self');
  return jsonb_build_object(
    'rows', coalesce((select jsonb_agg(jsonb_build_object(
        'code', o.code, 'route_name', r.name, 'minutes', o.overtime_min, 'amount', o.overtime_amount,
        'pending_approval', coalesce(o.ot_waive_status = 'cho_duyet', false)) order by o.ended_at)
      from public.orders o join public.routes r on r.code = o.route_code
     where o.status = 'Hoàn tất' and o.overtime_amount > 0 and o.ot_collected_at is null and o.ot_received_at is null
       and (o.ended_at at time zone 'Asia/Ho_Chi_Minh')::date = (now() at time zone 'Asia/Ho_Chi_Minh')::date
       and public.my_in_codes(o.driver_codes)), '[]'::jsonb),
    -- tài khoản công ty để khách chuyển khoản (cùng thông tin in trên vé)
    'bank', (select jsonb_object_agg(key, value) from public.app_settings where key in ('bank_code', 'bank_acc', 'bank_name')));
end $$;
revoke all on function public.driver_ot_due() from public, anon;
grant execute on function public.driver_ot_due() to authenticated;
