-- 08/12/2026 (CRM chưa triển khai, bản cũ dùng database khác nên siết được ngay):
--  * SĐT khách không còn đọc thẳng được: bỏ quyền đọc cột orders.customer_phone / invoice_phone,
--    bỏ quyền đọc bảng customers và change_log, bỏ orders khỏi realtime.
--    LƯU Ý: thêm cột mới vào orders thì migration đó phải `grant select (<cột>) on public.orders to authenticated`.
--  * Vé in lấy SĐT đã che qua order_receipt_phones().
--  * Cấp lại mật khẩu (hoặc mất điện thoại xác thực 2 lớp): hr_account_reset() kiểm quyền + ghi nhật ký,
--    máy chủ xoá tài khoản đăng nhập, nhân viên kích hoạt lại bằng mã mới và tự đặt mật khẩu.

-- ---------- Quyền đọc ----------
do $$
declare cols text;
begin
  select string_agg(quote_ident(column_name), ', ' order by ordinal_position) into cols
    from information_schema.columns
   where table_schema = 'public' and table_name = 'orders'
     and column_name not in ('customer_phone', 'invoice_phone');
  revoke select on public.orders from authenticated;
  execute format('grant select (%s) on public.orders to authenticated', cols);

  if exists (select 1 from pg_publication_tables
              where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'orders') then
    alter publication supabase_realtime drop table public.orders;
  end if;
end $$;

revoke select on public.customers, public.change_log from authenticated;

-- ---------- Che số ----------
create or replace function private.mask_phone(p text) returns text
language sql immutable set search_path = '' as $$
  select case
    when coalesce(p, '') = '' then ''
    when length(regexp_replace(p, '\D', '', 'g')) >= 8
      then left(regexp_replace(p, '\D', '', 'g'), 3) || '****' || right(regexp_replace(p, '\D', '', 'g'), 4)
    else '***'
  end
$$;

create or replace function private.mask_audit(p_tbl text, p_key text, p jsonb) returns jsonb
language plpgsql immutable set search_path = '' as $$
declare r jsonb := p; k text;
begin
  if p is null then return null; end if;
  if p_tbl = 'app_settings' and coalesce(p_key, '') like 'bank%' then return jsonb_build_object('masked', true); end if;
  for k in select jsonb_object_keys(p) loop
    if k in ('customer_phone', 'invoice_phone', 'phone') and jsonb_typeof(p -> k) = 'string' then
      r := jsonb_set(r, array[k], to_jsonb(private.mask_phone(p ->> k)));
    elsif k = 'activation_code' then
      r := r - k;
    end if;
  end loop;
  return r;
end $$;

create or replace function public.order_receipt_phones(p_code text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.assert_perm('ticket.view');
  return coalesce((
    select jsonb_build_object('phone', private.mask_phone(o.customer_phone),
                              'invoice_phone', private.mask_phone(o.invoice_phone))
      from public.orders o where o.code = p_code), '{}'::jsonb);
end $$;

-- ---------- Cấp lại mật khẩu ----------
create or replace function public.hr_account_reset(p_code text, p_reason text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare s public.staff;
begin
  perform private.assert_perm('hr.activate_code');
  if length(btrim(coalesce(p_reason, ''))) < 3 then raise exception 'Cấp lại mật khẩu phải ghi lý do'; end if;
  select * into s from public.staff where code = p_code;
  if not found then raise exception 'Không tìm thấy nhân viên %', p_code; end if;
  if p_code = public.my_code() then raise exception 'Không tự cấp lại mật khẩu cho chính mình'; end if;
  -- người giữ tiền / toàn quyền: chỉ người được đổi phân quyền mới cấp lại được (chống chiếm tài khoản)
  if s.role::text in ('giam_doc', 'ke_toan') then perform private.assert_perm('settings.roles'); end if;
  if not s.active then raise exception 'Nhân viên này đang bị khoá'; end if;
  if s.auth_user_id is null then raise exception 'Nhân viên chưa kích hoạt, dùng nút "Mã kích hoạt"'; end if;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'staff', p_code, 'ACCOUNT_RESET',
          jsonb_build_object('reason', btrim(p_reason)));
  return s.auth_user_id;
end $$;

revoke execute on function public.order_receipt_phones(text), public.hr_account_reset(text, text) from public, anon;
grant execute on function public.order_receipt_phones(text), public.hr_account_reset(text, text) to authenticated;
revoke execute on function private.mask_phone(text) from public, anon;
