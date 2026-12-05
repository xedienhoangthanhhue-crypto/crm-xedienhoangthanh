-- M13 Cài đặt: phân quyền (ma trận + theo người), tài khoản ngân hàng, cấu hình chung, nhật ký, chất lượng dịch vụ.
--  * Đổi quyền / ngân hàng là quyền nhạy cảm (MFA). Chống leo quyền: chỉ cấp quyền mình đang có; không sửa quyền của
--    chính mình hay vai trò của mình; vai trò Giám đốc cố định. Audit ghi người thực hiện thật.
--  * Tài khoản ngân hàng lưu danh sách ở app_settings.bank_accounts; tài khoản mặc định được sao sang
--    bank_code / bank_acc / bank_name để vé, phiếu thu và legacy chạy song song không đổi.
--  * Nhật ký che SĐT và số tài khoản khi hiển thị (AGENTS 9).

-- permissions:begin
insert into public.permissions (key, module_key, name, sensitive) values
  ('quality.create', 'cai_dat', 'Ghi phản hồi / sự cố / đồ thất lạc', false),
  ('quality.manage', 'cai_dat', 'Xử lý phản hồi chất lượng dịch vụ', false)
on conflict (key) do nothing;
-- permissions:end
insert into public.role_permissions (role_key, perm_key) values
  ('giam_doc', 'quality.create'), ('giam_doc', 'quality.manage'),
  ('dieu_hanh', 'quality.create'), ('dieu_hanh', 'quality.manage'), ('ban_ve', 'quality.create')
on conflict do nothing;

-- ---------- Chất lượng dịch vụ ----------
create table if not exists public.service_feedback (
  id          bigint generated always as identity primary key,
  created_at  timestamptz not null default now(),
  created_by  text not null,
  kind        text not null check (kind in ('khen', 'gop_y', 'su_co', 'that_lac')),
  stars       int check (stars between 1 and 5),
  order_code  text references public.orders (code),
  vehicle_code text references public.vehicles (code),
  driver_code text,
  content     text not null check (length(btrim(content)) between 3 and 1000),
  status      text not null default 'moi' check (status in ('moi', 'dang_xu_ly', 'da_xu_ly')),
  handled_by  text,
  handled_at  timestamptz,
  resolution  text
);
create index if not exists service_feedback_status_idx on public.service_feedback (status, created_at desc);
alter table public.service_feedback enable row level security;
drop policy if exists service_feedback_read on public.service_feedback;
create policy service_feedback_read on public.service_feedback for select to authenticated
  using (private.has_perm('quality.manage') or (private.has_perm('quality.create') and created_by = public.my_code()));
revoke all on public.service_feedback from anon, authenticated;
grant select on public.service_feedback to authenticated;
drop trigger if exists log_service_feedback on public.service_feedback;
create trigger log_service_feedback after insert or update or delete on public.service_feedback
  for each row execute function public.log_change();

create or replace function public.feedback_create(p_kind text, p_stars int, p_order text, p_vehicle text, p_driver text, p_content text)
returns bigint language plpgsql security definer set search_path = '' as $$
declare v_id bigint;
begin
  perform private.assert_perm('quality.create');
  if p_kind not in ('khen', 'gop_y', 'su_co', 'that_lac') then raise exception 'Chọn loại phản hồi'; end if;
  if p_stars is not null and p_stars not between 1 and 5 then raise exception 'Số sao từ 1 đến 5'; end if;
  if length(btrim(coalesce(p_content, ''))) < 3 then raise exception 'Nhập nội dung phản hồi'; end if;
  if nullif(btrim(coalesce(p_order, '')), '') is not null and not exists (select 1 from public.orders where code = btrim(p_order)) then
    raise exception 'Không tìm thấy đơn %', btrim(p_order);
  end if;
  if nullif(btrim(coalesce(p_vehicle, '')), '') is not null and not exists (select 1 from public.vehicles where code = btrim(p_vehicle)) then
    raise exception 'Không tìm thấy xe %', btrim(p_vehicle);
  end if;
  if nullif(btrim(coalesce(p_driver, '')), '') is not null and not exists (select 1 from public.staff where code = btrim(p_driver)) then
    raise exception 'Không tìm thấy nhân viên %', btrim(p_driver);
  end if;
  insert into public.service_feedback (created_by, kind, stars, order_code, vehicle_code, driver_code, content)
  values (public.my_code(), p_kind, p_stars, nullif(btrim(coalesce(p_order, '')), ''), nullif(btrim(coalesce(p_vehicle, '')), ''),
          nullif(btrim(coalesce(p_driver, '')), ''), btrim(p_content))
  returning id into v_id;
  return v_id;
end $$;

create or replace function public.feedback_list(p_status text default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_manage boolean := private.has_perm('quality.manage');
begin
  if not (v_manage or private.has_perm('quality.create')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'at', f.created_at, 'kind', f.kind, 'stars', f.stars,
      'order', f.order_code, 'vehicle', f.vehicle_code, 'driver', f.driver_code,
      'driver_name', (select s.full_name from public.staff s where s.code = f.driver_code),
      'content', f.content, 'status', f.status, 'by', (select s.full_name from public.staff s where s.code = f.created_by),
      'handled_by', (select s.full_name from public.staff s where s.code = f.handled_by), 'handled_at', f.handled_at,
      'resolution', f.resolution) order by f.created_at desc)
    from (select * from public.feedback_rows(p_status, v_manage)) f), '[]'::jsonb);
end $$;

-- Bảng nội bộ lọc theo quyền (người chỉ có quality.create chỉ thấy phản hồi do mình ghi)
create or replace function public.feedback_rows(p_status text, p_all boolean) returns setof public.service_feedback
language sql stable security definer set search_path = '' as $$
  select * from public.service_feedback
   where (p_all or created_by = public.my_code()) and (p_status is null or status = p_status)
   order by created_at desc limit 200
$$;
revoke execute on function public.feedback_rows(text, boolean) from public, anon, authenticated;

create or replace function public.feedback_handle(p_id bigint, p_status text, p_resolution text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform private.assert_perm('quality.manage');
  if p_status not in ('moi', 'dang_xu_ly', 'da_xu_ly') then raise exception 'Trạng thái không hợp lệ'; end if;
  if p_status = 'da_xu_ly' and length(btrim(coalesce(p_resolution, ''))) < 3 then raise exception 'Đánh dấu đã xử lý phải ghi cách xử lý'; end if;
  update public.service_feedback set status = p_status, resolution = nullif(btrim(coalesce(p_resolution, '')), ''),
         handled_by = public.my_code(), handled_at = now() where id = p_id;
  if not found then raise exception 'Không tìm thấy phản hồi'; end if;
end $$;

-- ---------- Cấu hình chung + ngân hàng ----------
create or replace function public.settings_get() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_banks jsonb;
begin
  if not (private.has_perm('settings.general') or private.has_perm('settings.bank_accounts') or private.has_perm('settings.roles')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  select coalesce(nullif(value, '')::jsonb, '[]'::jsonb) into v_banks from public.app_settings where key = 'bank_accounts';
  if v_banks is null or v_banks = '[]'::jsonb then
    select case when coalesce((select value from public.app_settings where key = 'bank_acc'), '') = '' then '[]'::jsonb
      else jsonb_build_array(jsonb_build_object('bank_code', coalesce((select value from public.app_settings where key = 'bank_code'), ''),
             'acc', (select value from public.app_settings where key = 'bank_acc'),
             'name', coalesce((select value from public.app_settings where key = 'bank_name'), ''), 'default', true)) end
      into v_banks;
  end if;
  return jsonb_build_object(
    'complaint_phone', coalesce((select value from public.app_settings where key = 'complaint_phone'), ''),
    'dropoff_places', coalesce((select value from public.app_settings where key = 'dropoff_places'), ''),
    'overtime_grace_min', coalesce(nullif((select value from public.app_settings where key = 'overtime_grace_min'), ''), '10'),
    'banks', v_banks);
end $$;

create or replace function public.settings_general_save(p_complaint_phone text, p_dropoff_places text, p_overtime_grace int) returns void
language plpgsql security definer set search_path = '' as $$
declare places text[];
begin
  perform private.assert_perm('settings.general');
  if coalesce(p_complaint_phone, '') !~ '^[0-9 ().+-]*$' or regexp_replace(coalesce(p_complaint_phone, ''), '\D', '', 'g') !~ '^([0-9]{8,15})?$' then raise exception 'Số điện thoại khiếu nại gồm 8–15 số'; end if;
  if p_overtime_grace is null or p_overtime_grace not between 0 and 60 then raise exception 'Ngưỡng miễn bù giờ từ 0 đến 60 phút'; end if;
  select array_agg(btrim(x)) filter (where btrim(x) <> '') into places from unnest(string_to_array(coalesce(p_dropoff_places, ''), '|')) x;
  if coalesce(array_length(places, 1), 0) > 30 then raise exception 'Tối đa 30 điểm trả khách'; end if;
  if exists (select 1 from unnest(coalesce(places, '{}')) x where length(x) > 60) then raise exception 'Tên điểm trả khách tối đa 60 ký tự'; end if;
  insert into public.app_settings (key, value) values
    ('complaint_phone', regexp_replace(coalesce(p_complaint_phone, ''), '\D', '', 'g')),
    ('dropoff_places', array_to_string(coalesce(places, '{}'), '|')),
    ('overtime_grace_min', p_overtime_grace::text)
  on conflict (key) do update set value = excluded.value, updated_at = now();
end $$;

create or replace function public.bank_accounts_save(p_accounts jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare
  a jsonb;
  n int;
  defaults int := 0;
  d jsonb;
begin
  perform private.assert_perm('settings.bank_accounts');
  if jsonb_typeof(p_accounts) <> 'array' then raise exception 'Danh sách tài khoản không hợp lệ'; end if;
  n := jsonb_array_length(p_accounts);
  if n > 5 then raise exception 'Tối đa 5 tài khoản'; end if;
  for a in select * from jsonb_array_elements(p_accounts) loop
    if (a ->> 'bank_code') not in ('BIDV','VCB','TCB','MB','ACB','VPB','TPB','STB','ICB','VBA','SHB','VIB','HDB','OCB','MSB','EIB','LPB','SCB') then
      raise exception 'Chọn ngân hàng trong danh sách';
    end if;
    if coalesce(a ->> 'acc', '') !~ '^[0-9]{6,20}$' then raise exception 'Số tài khoản gồm 6–20 chữ số'; end if;
    if length(btrim(coalesce(a ->> 'name', ''))) not between 3 and 60 then raise exception 'Tên chủ tài khoản 3–60 ký tự'; end if;
    if coalesce((a ->> 'default')::boolean, false) then defaults := defaults + 1; d := a; end if;
  end loop;
  if n > 0 and defaults <> 1 then raise exception 'Chọn đúng một tài khoản mặc định'; end if;
  insert into public.app_settings (key, value) values ('bank_accounts', p_accounts::text),
    ('bank_code', coalesce(d ->> 'bank_code', '')), ('bank_acc', coalesce(d ->> 'acc', '')), ('bank_name', upper(btrim(coalesce(d ->> 'name', ''))))
  on conflict (key) do update set value = excluded.value, updated_at = now();
end $$;

-- ---------- Phân quyền ----------
create or replace function public.roles_matrix() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.assert_perm('settings.roles');
  return jsonb_build_object(
    'permissions', (select jsonb_agg(jsonb_build_object('key', p.key, 'module', m.name, 'name', p.name, 'sensitive', p.sensitive) order by m.name, p.key)
                      from public.permissions p join public.modules m on m.key = p.module_key),
    'roles', (select jsonb_agg(jsonb_build_object('key', r.key, 'name', r.name,
                'locked', r.key = 'giam_doc',
                'perms', coalesce((select jsonb_agg(rp.perm_key order by rp.perm_key) from public.role_permissions rp where rp.role_key = r.key), '[]'::jsonb))
                order by r.key) from public.roles r));
end $$;

create or replace function public.role_perm_set(p_role text, p_perm text, p_allow boolean, p_reason text) returns void
language plpgsql security definer set search_path = '' as $$
declare me bigint := public.my_staff_id();
begin
  perform private.assert_perm('settings.roles');
  if length(btrim(coalesce(p_reason, ''))) < 3 then raise exception 'Đổi phân quyền phải ghi lý do'; end if;
  if p_role = 'giam_doc' then raise exception 'Vai trò Giám đốc cố định, không sửa được'; end if;
  if not exists (select 1 from public.roles where key = p_role) then raise exception 'Không có vai trò %', p_role; end if;
  if not exists (select 1 from public.permissions where key = p_perm) then raise exception 'Không có quyền %', p_perm; end if;
  if p_role = public.my_role()::text or exists (select 1 from public.user_roles where staff_id = me and role_key = p_role) then
    raise exception 'Không tự sửa quyền của vai trò mình đang giữ';
  end if;
  if p_allow then
    if not private.has_perm(p_perm) then raise exception 'Bạn không thể cấp quyền mà chính mình không có (%)', p_perm; end if;
    insert into public.role_permissions (role_key, perm_key) values (p_role, p_perm) on conflict do nothing;
  else
    delete from public.role_permissions where role_key = p_role and perm_key = p_perm;
  end if;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'role_permissions', p_role || ':' || p_perm,
          case when p_allow then 'GRANT' else 'REVOKE' end, jsonb_build_object('reason', btrim(p_reason)));
end $$;

create or replace function public.staff_perms(p_code text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare s public.staff;
begin
  perform private.assert_perm('settings.roles');
  select * into s from public.staff where code = p_code;
  if not found then raise exception 'Không tìm thấy nhân viên %', p_code; end if;
  return jsonb_build_object('code', s.code, 'name', s.full_name, 'role', s.role, 'active', s.active,
    'overrides', coalesce((select jsonb_object_agg(o.perm_key, o.effect) from public.user_permission_overrides o where o.staff_id = s.id), '{}'::jsonb),
    'effective', coalesce((select jsonb_agg(e.perm_key order by e.perm_key) from public.user_effective_permissions e where e.staff_id = s.id), '[]'::jsonb));
end $$;

create or replace function public.staff_override_set(p_code text, p_perm text, p_effect text, p_reason text) returns void
language plpgsql security definer set search_path = '' as $$
declare t public.staff;
begin
  perform private.assert_perm('settings.roles');
  if p_effect not in ('allow', 'deny', 'inherit') then raise exception 'Chọn Cho phép, Cấm hoặc Kế thừa'; end if;
  if length(btrim(coalesce(p_reason, ''))) < 3 then raise exception 'Đổi phân quyền phải ghi lý do'; end if;
  select * into t from public.staff where code = p_code;
  if not found then raise exception 'Không tìm thấy nhân viên %', p_code; end if;
  if t.id = public.my_staff_id() then raise exception 'Không tự sửa quyền của chính mình'; end if;
  if not exists (select 1 from public.permissions where key = p_perm) then raise exception 'Không có quyền %', p_perm; end if;
  if p_effect = 'allow' and not private.has_perm(p_perm) then raise exception 'Bạn không thể cấp quyền mà chính mình không có (%)', p_perm; end if;
  if p_effect = 'inherit' then
    delete from public.user_permission_overrides where staff_id = t.id and perm_key = p_perm;
  else
    insert into public.user_permission_overrides (staff_id, perm_key, effect, reason, created_by)
    values (t.id, p_perm, p_effect, btrim(p_reason), public.my_code())
    on conflict (staff_id, perm_key) do update set effect = excluded.effect, reason = excluded.reason, created_by = excluded.created_by, created_at = now();
  end if;
  insert into public.change_log (actor, actor_role, tbl, row_key, op, new_data)
  values (public.my_code(), public.my_role()::text, 'user_permission_overrides', p_code || ':' || p_perm, upper(p_effect),
          jsonb_build_object('reason', btrim(p_reason)));
end $$;

-- ---------- Nhật ký (che SĐT / số tài khoản) ----------
create or replace function private.mask_audit(p_tbl text, p_key text, p jsonb) returns jsonb
language plpgsql immutable set search_path = '' as $$
declare r jsonb := p; k text; v text;
begin
  if p is null then return null; end if;
  if p_tbl = 'app_settings' and coalesce(p_key, '') like 'bank%' then return jsonb_build_object('masked', true); end if;
  for k in select jsonb_object_keys(p) loop
    if k in ('customer_phone', 'phone') and jsonb_typeof(p -> k) = 'string' then
      v := regexp_replace(p ->> k, '\D', '', 'g');
      r := jsonb_set(r, array[k], to_jsonb(case when length(v) >= 6 then left(v, 3) || '****' || right(v, 3) else '***' end));
    elsif k = 'activation_code' then
      r := r - k;
    end if;
  end loop;
  return r;
end $$;

create or replace function public.audit_search(p_tbl text default null, p_key text default null, p_actor text default null,
  p_from date default null, p_to date default null, p_limit int default 100) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  lim int := least(greatest(coalesce(p_limit, 100), 1), 200);
  t0 timestamptz := case when p_from is null then null else p_from::timestamp at time zone 'Asia/Ho_Chi_Minh' end;
  t1 timestamptz := case when p_to is null then null else (p_to + 1)::timestamp at time zone 'Asia/Ho_Chi_Minh' end;
begin
  perform private.assert_perm('audit.view');
  return coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'at', x.at, 'actor', x.actor,
        'actor_name', (select s.full_name from public.staff s where s.code = x.actor), 'role', x.actor_role, 'tbl', x.tbl,
        'key', x.row_key, 'op', x.op, 'old', private.mask_audit(x.tbl, x.row_key, x.old_data),
        'new', private.mask_audit(x.tbl, x.row_key, x.new_data)) order by x.at desc, x.id desc)
    from (select * from public.change_log c
           where (nullif(btrim(coalesce(p_tbl, '')), '') is null or c.tbl = btrim(p_tbl))
             and (nullif(btrim(coalesce(p_key, '')), '') is null or c.row_key ilike '%' || btrim(p_key) || '%')
             and (nullif(btrim(coalesce(p_actor, '')), '') is null or c.actor = btrim(p_actor))
             and (t0 is null or c.at >= t0) and (t1 is null or c.at < t1)
           order by c.at desc, c.id desc limit lim) x), '[]'::jsonb);
end $$;

revoke execute on function public.feedback_create(text, int, text, text, text, text), public.feedback_list(text),
  public.feedback_handle(bigint, text, text), public.settings_get(), public.settings_general_save(text, text, int),
  public.bank_accounts_save(jsonb), public.roles_matrix(), public.role_perm_set(text, text, boolean, text),
  public.staff_perms(text), public.staff_override_set(text, text, text, text),
  public.audit_search(text, text, text, date, date, int) from public, anon;
grant execute on function public.feedback_create(text, int, text, text, text, text), public.feedback_list(text),
  public.feedback_handle(bigint, text, text), public.settings_get(), public.settings_general_save(text, text, int),
  public.bank_accounts_save(jsonb), public.roles_matrix(), public.role_perm_set(text, text, boolean, text),
  public.staff_perms(text), public.staff_override_set(text, text, text, text),
  public.audit_search(text, text, text, date, date, int) to authenticated;
