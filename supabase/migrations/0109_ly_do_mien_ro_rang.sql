-- 0109: lý do xin miễn bù giờ phải rõ ràng (≥ 8 ký tự, ≥ 2 từ, không phải chữ cho có như "xác nhận", "ok"). Giữ đồng bộ với domain/waive-reason.ts.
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
  if length(trim(coalesce(p_reason, ''))) < 8
     or array_length(regexp_split_to_array(trim(regexp_replace(p_reason, '\s+', ' ', 'g')), ' '), 1) < 2
     or lower(trim(regexp_replace(p_reason, '[.,!?;:]+$', ''))) in (
          'xác nhận', 'xac nhan', 'xác nhận miễn', 'xac nhan mien', 'ok', 'oke', 'okay', 'đồng ý', 'dong y',
          'miễn', 'mien', 'xin miễn', 'xin mien', 'duyệt', 'duyet', 'không', 'khong', 'ko', 'k', 'có', 'co',
          'test', 'thử', 'thu', 'abc', 'giảm', 'giam', 'miễn giảm', 'mien giam', 'vâng', 'dạ', 'da') then
    raise exception 'Ghi rõ lý do miễn (ít nhất 2 từ), ví dụ: khách kẹt đường, xe chờ khách chụp ảnh';
  end if;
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

revoke execute on function public.overtime_waive_request(text, integer, text) from public, anon;
grant execute on function public.overtime_waive_request(text, integer, text) to authenticated;
