-- Hủy đơn chưa chạy: hoàn 100% (ghi order_adjustments loại 'hoan' cho M09 chi), xe đã gán về hàng cho khách kế tiếp.

create or replace function public.order_cancel(p_code text, p_reason text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  o public.orders%rowtype;
  car text;
  hhmm text := to_char(now() at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI');
begin
  perform private.assert_perm('ticket.cancel');
  if length(trim(coalesce(p_reason, ''))) < 3 then raise exception 'Hủy đơn phải ghi lý do'; end if;
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));
  select * into o from public.orders where code = p_code for update;
  if not found then raise exception 'Không tìm thấy đơn %', p_code; end if;
  if o.status = 'Hủy' then raise exception 'Đơn % đã hủy rồi', p_code; end if;
  if o.status = 'Hoàn tất' then raise exception 'Đơn % đã hoàn tất, không hủy được', p_code; end if;
  if o.status <> 'Chờ điều xe' then
    raise exception 'Đơn % khách đã lên xe, xe đã chạy — không hủy chuyến được', p_code;
  end if;

  perform set_config('app.queue_sys', '1', true);
  -- xe đã giao cho đơn chờ (chưa chạy) được trả về Sẵn sàng
  if coalesce(o.vehicle_codes, '') <> '' then
    foreach car in array coalesce(string_to_array(replace(coalesce(o.vehicle_codes, ''), ' ', ''), ','), '{}') loop
      continue when car = '';
      if not exists (select 1 from public.orders x
                      where x.code <> p_code and x.status = 'Đang chạy'
                        and car = any (string_to_array(replace(coalesce(x.vehicle_codes, ''), ' ', ''), ',')))
         and not exists (select 1 from public.driver_status q
                          where q.car_code = car and q.state in ('toi_luot', 'dang_chay') and q.order_code <> p_code) then
        update public.vehicles set status = 'Sẵn sàng', location = 'Đang về bãi · hủy đơn ' || hhmm, updated_at = now()
         where code = car and status = 'Đang chạy';
      end if;
    end loop;
  end if;
  -- lái xe đang giữ đơn này về nghỉ, không tính chuyến
  -- lái xe đang ra đón: về lại hàng ở ĐÚNG vị trí cũ (queued_at giữ nguyên), kèm thông báo; không mất lượt
  update public.driver_status
     set state = case when car_code is not null then 'cho' else 'nghi' end, order_code = null, assigned_at = null,
         notice = 'Đơn ' || p_code || ' đã bị hủy — bạn quay lại đúng vị trí cũ trong hàng.', notice_at = now()
   where order_code = p_code and state in ('toi_luot', 'dang_chay');
  update public.orders set status = 'Hủy' where code = p_code;
  perform set_config('app.queue_sys', '0', true);

  -- Chủ chốt 05/12/2026: hủy đơn (chưa chạy) hoàn 100%, kể cả đã gán xe; xe/lái xe về hàng cho khách kế tiếp.
  if o.paid and o.amount > 0 then
    insert into public.order_adjustments (order_code, by_code, kind, amount, old_amount, new_amount, reason)
    values (p_code, public.my_code(), 'hoan', o.amount, o.amount, 0, 'Hủy đơn: ' || trim(p_reason));
  end if;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'orders', p_code, 'CANCEL',
          jsonb_build_object('reason', trim(p_reason), 'was', o.status, 'paid', o.paid, 'amount', o.amount));
  perform public.queue_dispatch();      -- lái xe vừa trả về hàng có thể nhận đơn đang chờ ngay
  return jsonb_build_object('code', p_code, 'paid', o.paid, 'amount', o.amount, 'was', o.status, 'refund', case when o.paid then o.amount else 0 end);
end $$;
