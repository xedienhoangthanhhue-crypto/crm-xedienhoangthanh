-- 0130: Quầy XIN hủy tiền bù giờ khi bất khả kháng (chủ chốt 26/12/2026). Quầy vẫn KHÔNG tự miễn (0125 giữ nguyên):
-- quầy chỉ gửi yêu cầu kèm lý do, anh Thạnh / điều hành / giám đốc (dispatch.overtime_waive) đồng ý thì tiền mới về 0.
-- Trong lúc chờ: chưa thu được, chưa chốt ca được. Khách chịu trả thì quầy rút yêu cầu rồi thu bình thường.
-- App cũ chạy bình thường với bản này (chỉ thêm hàm, thêm trường).

-- Quyền XIN (không phải quyền miễn): overtime_waive_request của người không có overtime_waive luôn ra 'cho_duyet'
insert into public.role_permissions (role_key, perm_key) values ('ban_ve', 'dispatch.overtime_request') on conflict do nothing;

-- Xin hủy TOÀN BỘ tiền bù giờ của chuyến: quầy chỉ gửi mã vé + lý do, số tiền do máy chủ lấy
create or replace function public.overtime_cancel_request(p_code text, p_reason text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare amt int;
begin
  if not (private.has_perm('dispatch.overtime_request') or private.has_perm('dispatch.overtime_waive')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));
  select overtime_amount into amt from public.orders where code = p_code;
  return public.overtime_waive_request(p_code, amt, p_reason);
end $$;
revoke all on function public.overtime_cancel_request(text, text) from public, anon;
grant execute on function public.overtime_cancel_request(text, text) to authenticated;

-- Rút yêu cầu đang chờ (khách chịu trả tiền): đơn trở lại "cần thu", có nhật ký
create or replace function public.overtime_cancel_withdraw(p_code text) returns void
language plpgsql security definer set search_path = '' as $$
declare o public.orders%rowtype;
begin
  if not (private.has_perm('dispatch.overtime_request') or private.has_perm('dispatch.overtime_waive')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));
  select * into o from public.orders where code = p_code for update;
  if not found then raise exception 'Không tìm thấy đơn %', p_code; end if;
  if o.ot_waive_status is distinct from 'cho_duyet' then
    raise exception 'Yêu cầu hủy bù giờ đơn % đã được trả lời, tải lại trang để xem', p_code;
  end if;
  perform set_config('app.queue_sys', '1', true);
  update public.orders set ot_waive_status = null, ot_waive_amount = null, ot_waive_reason = null, ot_waive_by = null
   where code = p_code;
  perform set_config('app.queue_sys', '0', true);
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'orders', p_code, 'WAIVE_WITHDRAW',
          jsonb_build_object('amount', o.ot_waive_amount, 'requested_by', o.ot_waive_by, 'reason', o.ot_waive_reason));
end $$;
revoke all on function public.overtime_cancel_withdraw(text) from public, anon;
grant execute on function public.overtime_cancel_withdraw(text) to authenticated;

-- Các yêu cầu đã gửi và câu trả lời. Người duyệt xem tối đa 31 ngày; quầy chỉ xem của chuyến HÔM NAY.
create or replace function public.waive_history(p_days integer default 7) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  boss boolean := private.has_perm('dispatch.overtime_waive');
  since date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  if not (boss or private.has_perm('dispatch.overtime_request')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  if boss then since := since - (least(greatest(coalesce(p_days, 7), 1), 31) - 1); end if;
  return coalesce((select jsonb_agg(x.j order by x.at desc) from (
    select coalesce(o.ot_waive_decided_at, o.ended_at) as at, jsonb_build_object(
        'code', o.code, 'cars', coalesce(o.vehicle_codes, ''), 'minutes', o.overtime_min,
        'drivers', (select string_agg(s.full_name, ', ' order by s.code) from public.staff s
                     where s.code = any (string_to_array(replace(coalesce(o.driver_codes, ''), ' ', ''), ','))),
        'amount', coalesce(o.ot_waive_amount, 0), 'reason', coalesce(o.ot_waive_reason, ''), 'status', o.ot_waive_status,
        'by', (select s.full_name from public.staff s where s.code = o.ot_waive_by),
        'decided_by', (select s.full_name from public.staff s where s.code = o.ot_waive_decided_by),
        'decided_at', o.ot_waive_decided_at,
        'note', (select l.new_data ->> 'note' from public.change_log l
                  where l.tbl = 'orders' and l.row_key = o.code and l.op = 'WAIVE_DECIDE' order by l.id desc limit 1)) as j
      from public.orders o
     where o.ot_waive_status is not null and o.ended_at >= (since::timestamp at time zone 'Asia/Ho_Chi_Minh')
     order by 1 desc limit 100) x), '[]'::jsonb);
end $$;
revoke all on function public.waive_history(integer) from public, anon;
grant execute on function public.waive_history(integer) to authenticated;
