-- 0107: QUẦY VÉ KHÔNG ĐƯỢC HOÀN TẤT CHUYẾN (chủ chốt 16/12/2026): sợ xe đang chạy mà quầy bấm trả khách nhầm.
-- Chỉ lái xe bấm "Đã trả khách" (có ảnh). Điều hành / giám đốc giữ quyền hoàn tất thay khi lái xe quên.
-- Quầy vẫn miễn / giảm bù giờ, nhưng SAU khi chuyến đã hoàn tất và TRƯỚC khi lái xe thu tiền khách:
-- quầy miễn tới waive_limit_counter (50.000đ) kèm lý do; trên mức đó chờ người thứ hai duyệt (overtime_waive_decide).

-- permissions:begin
insert into public.permissions (key, module_key, name, sensitive) values
  ('dispatch.overtime_request', 'dieu_xe', 'Xin miễn / giảm bù giờ sau chuyến (cần lý do)', false)
on conflict (key) do nothing;
-- permissions:end

insert into public.role_permissions (role_key, perm_key) values ('ban_ve', 'dispatch.overtime_request'), ('giam_doc', 'dispatch.overtime_request')
on conflict do nothing;
delete from public.role_permissions where role_key = 'ban_ve' and perm_key = 'dispatch.complete';

-- Danh sách bù giờ hôm nay còn miễn / giảm được (lái xe chưa thu, chưa nộp, chưa có đề nghị)
create or replace function public.ot_waive_candidates() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not (private.has_perm('dispatch.overtime_request') or private.has_perm('dispatch.overtime_waive')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
      'code', o.code, 'ended_at', o.ended_at, 'minutes', o.overtime_min, 'amount', o.overtime_amount,
      'route_name', (select r.name from public.routes r where r.code = o.route_code),
      'drivers', (select string_agg(s.full_name, ', ' order by s.code) from public.staff s
                   where s.code = any (string_to_array(replace(coalesce(o.driver_codes, ''), ' ', ''), ',')))) order by o.ended_at)
    from public.orders o
   where o.status = 'Hoàn tất' and o.overtime_amount > 0
     and o.ot_collected_at is null and o.ot_received_at is null and o.ot_waive_status is null
     and (o.ended_at at time zone 'Asia/Ho_Chi_Minh')::date = (now() at time zone 'Asia/Ho_Chi_Minh')::date), '[]'::jsonb);
end $$;

-- Xin miễn / giảm bù giờ sau chuyến: p_amount = số tiền MIỄN (không phải số còn thu)
create or replace function public.overtime_waive_request(p_code text, p_amount integer, p_reason text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  o public.orders%rowtype;
  lim int;
  direct boolean;
begin
  if not (private.has_perm('dispatch.overtime_request') or private.has_perm('dispatch.overtime_waive')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  if length(trim(coalesce(p_reason, ''))) < 3 then raise exception 'Miễn hoặc giảm bù giờ phải ghi lý do'; end if;
  perform pg_advisory_xact_lock(hashtext('order:' || p_code));
  select * into o from public.orders where code = p_code for update;
  if not found then raise exception 'Không tìm thấy đơn %', p_code; end if;
  if o.status <> 'Hoàn tất' or o.overtime_amount <= 0 then raise exception 'Đơn % không có tiền bù giờ để miễn', p_code; end if;
  if o.ot_collected_at is not null or o.ot_received_at is not null then
    raise exception 'Lái xe đã thu tiền bù giờ đơn %, không miễn được nữa — báo điều hành', p_code;
  end if;
  if o.ot_waive_status is not null then raise exception 'Đơn % đã có đề nghị miễn bù giờ', p_code; end if;
  if (o.ended_at at time zone 'Asia/Ho_Chi_Minh')::date <> (now() at time zone 'Asia/Ho_Chi_Minh')::date then
    raise exception 'Chỉ miễn bù giờ trong ngày của chuyến — báo điều hành';
  end if;
  if p_amount is null or p_amount < 1000 or p_amount > o.overtime_amount then
    raise exception 'Số tiền miễn phải từ 1.000đ đến %đ', o.overtime_amount;
  end if;
  if exists (select 1 from public.shift_closings c
              where c.shift_date = (o.created_at at time zone 'Asia/Ho_Chi_Minh')::date and c.counter = o.counter and c.reopened_at is null) then
    raise exception 'Ca ngày % tại % đã chốt, không sửa đơn được — kế toán mở lại ca nếu cần',
      to_char(o.created_at at time zone 'Asia/Ho_Chi_Minh', 'DD/MM'), o.counter;
  end if;

  lim := coalesce(nullif((select value from public.app_settings where key = 'waive_limit_counter'), '')::int, 50000);
  direct := private.has_perm('dispatch.overtime_waive') or p_amount <= lim;
  perform set_config('app.queue_sys', '1', true);
  if direct then
    -- ghi nhận như đã duyệt để mỗi đơn chỉ miễn MỘT lần (không chia nhỏ nhiều lần để vượt mức quầy)
    update public.orders set overtime_amount = overtime_amount - p_amount, amount = amount - p_amount,
           ot_waive_status = 'da_duyet', ot_waive_amount = p_amount, ot_waive_reason = trim(p_reason),
           ot_waive_by = public.my_code(), ot_waive_decided_by = public.my_code(), ot_waive_decided_at = now()
     where code = p_code;
  else
    update public.orders set ot_waive_status = 'cho_duyet', ot_waive_amount = p_amount, ot_waive_reason = trim(p_reason),
           ot_waive_by = public.my_code() where code = p_code;
  end if;
  perform set_config('app.queue_sys', '0', true);
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'orders', p_code, 'WAIVE_OT',
          jsonb_build_object('after_trip', true, 'waive', p_amount, 'overtime', o.overtime_amount,
                             'pending', not direct, 'reason', trim(p_reason)));
  return jsonb_build_object('code', p_code, 'applied', direct, 'pending_approval', not direct,
                            'remaining', case when direct then o.overtime_amount - p_amount else o.overtime_amount end);
end $$;

revoke execute on function public.ot_waive_candidates(), public.overtime_waive_request(text, integer, text) from public, anon;
grant execute on function public.ot_waive_candidates(), public.overtime_waive_request(text, integer, text) to authenticated;
