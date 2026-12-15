-- 0093: màn Nhân sự bắt buộc chọn giới tính (anh / chị) khi thêm hoặc sửa, và nhận hai tổ mới "Tổ anh An", "Tổ anh Lâm".
-- (Trước đó hàm chỉ nhận hai tổ cũ nên sửa lái xe đã chia tổ mới sẽ bị báo "Tổ không hợp lệ".)

drop function if exists public.hr_staff_save(text, text, text, text, text, text, text, boolean, integer, boolean);

CREATE OR REPLACE FUNCTION public.hr_staff_save(p_code text, p_name text, p_phone text, p_dept text, p_title text, p_role text, p_team text, p_leader boolean, p_rate integer, p_is_new boolean, p_gender text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_code text := btrim(coalesce(p_code, ''));
  ph text := private.norm_phone(p_phone);
  old public.staff;
  v_has boolean;
begin
  perform private.assert_perm('hr.edit');
  if btrim(coalesce(p_name, '')) = '' or length(p_name) > 120 then raise exception 'Nhập họ tên (tối đa 120 ký tự)'; end if;
  if ph !~ '^0[0-9]{9,10}$' then raise exception 'Số điện thoại phải gồm 10–11 số, bắt đầu bằng 0'; end if;
  if btrim(coalesce(p_dept, '')) = '' then raise exception 'Nhập phòng ban'; end if;
  if p_role not in ('giam_doc', 'dieu_hanh', 'ke_toan', 'ban_ve', 'lai_xe', 'kinh_doanh', 'ctv', 'ky_thuat') then raise exception 'Vai trò không hợp lệ'; end if;
  if p_team is not null and p_team not in ('Tổ anh An', 'Tổ anh Lâm', 'Tổ Thế Miếu', 'Tổ Thái Hòa') then raise exception 'Tổ không hợp lệ'; end if;
  if p_gender is null or p_gender not in ('nam', 'nu') then raise exception 'Chọn giới tính (anh hoặc chị)'; end if;
  if p_rate is null or p_rate not between 0 and 100000 then raise exception 'Hoa hồng mỗi xe từ 0 đến 100.000đ'; end if;
  if exists (select 1 from public.staff where private.norm_phone(phone) = ph and code <> v_code) then
    raise exception 'Số điện thoại này đã thuộc một nhân viên khác';
  end if;

  if p_is_new then
    perform pg_advisory_xact_lock(hashtext('hr_staff_new'));
    perform private.assert_perm('settings.roles');
    select 'NS-' || lpad((coalesce(max(substr(code, 4)::int) filter (where code ~ '^NS-[0-9]+$'), 0) + 1)::text, 2, '0')
      into v_code from public.staff;
    insert into public.staff (code, full_name, phone, dept, job_title, role, team, is_leader, commission_per_car, activation_code, gender)
    values (v_code, btrim(p_name), ph, btrim(p_dept), nullif(btrim(coalesce(p_title, '')), ''), p_role::public.app_role,
            case when p_role = 'lai_xe' then p_team end, p_role = 'lai_xe' and coalesce(p_leader, false), p_rate,
            lpad((floor(random() * 1000000))::int::text, 6, '0'), p_gender);
  else
    select * into old from public.staff where code = v_code;
    v_has := found;
    if not v_has then raise exception 'Không tìm thấy nhân viên %', v_code; end if;
    if old.role::text <> p_role then perform private.assert_perm('settings.roles'); end if;
    -- tổ trưởng có quyền ghi hàng lượt: đổi cờ này cần quyền phân quyền (MFA)
    if old.is_leader is distinct from (p_role = 'lai_xe' and coalesce(p_leader, false)) then
      perform private.assert_perm('settings.roles');
    end if;
    update public.staff set full_name = btrim(p_name), phone = ph, dept = btrim(p_dept),
           job_title = nullif(btrim(coalesce(p_title, '')), ''), role = p_role::public.app_role,
           team = case when p_role = 'lai_xe' then p_team end,
           is_leader = p_role = 'lai_xe' and coalesce(p_leader, false), commission_per_car = p_rate,
           gender = p_gender
     where code = v_code;
  end if;
  return jsonb_build_object('code', v_code);
end $function$;

CREATE OR REPLACE FUNCTION public.hr_staff_list()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform private.assert_perm('hr.view');
  return coalesce((select jsonb_agg(jsonb_build_object(
      'code', s.code, 'name', s.full_name, 'phone', s.phone, 'dept', s.dept, 'title', s.job_title, 'role', s.role,
      'team', s.team, 'leader', s.is_leader, 'active', s.active, 'activated', s.auth_user_id is not null,
      'code_shown', s.activation_shown, 'rate', s.commission_per_car, 'gender', s.gender) order by s.code)
    from public.staff s), '[]'::jsonb);
end $function$;
