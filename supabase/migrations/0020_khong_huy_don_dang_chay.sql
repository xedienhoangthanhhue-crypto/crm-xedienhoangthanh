-- Chủ chốt (04/12/2026): khách đã ngồi trên xe và xe đã chạy thì KHÔNG cho hủy chuyến. Chỉ hủy được đơn Chờ điều xe.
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
  update public.driver_status set state = 'nghi', order_code = null, assigned_at = null
   where order_code = p_code and state in ('toi_luot', 'dang_chay');
  update public.orders set status = 'Hủy' where code = p_code;
  perform set_config('app.queue_sys', '0', true);

  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'orders', p_code, 'CANCEL',
          jsonb_build_object('reason', trim(p_reason), 'was', o.status, 'paid', o.paid, 'amount', o.amount));
  return jsonb_build_object('code', p_code, 'paid', o.paid, 'amount', o.amount, 'was', o.status);
end $$;

revoke execute on function public.order_cancel(text, text) from public, anon;
grant execute on function public.order_cancel(text, text) to authenticated;
