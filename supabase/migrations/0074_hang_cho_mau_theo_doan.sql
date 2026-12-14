-- 0074: danh sách khách chờ xe của lái xe có thêm mã đoàn (group_id) để tô cùng màu các xe cùng một đoàn (chủ chốt 14/12/2026).
-- Chỉ thêm một trường, không đổi quyền, không có SĐT đủ.
CREATE OR REPLACE FUNCTION public.driver_waiting()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not (private.has_perm('queue.self') or private.has_perm('queue.reorder') or private.has_perm('queue.view')) then
    raise exception 'Bạn không có quyền thực hiện thao tác này' using errcode = '42501';
  end if;
  return jsonb_build_object('now', now(), 'rows', coalesce((
    select jsonb_agg(jsonb_build_object(
             'code', o.code, 'customer', o.customer_name, 'guests', o.guests, 'route_name', r.name,
             'pickup', o.pickup, 'created_at', o.created_at, 'phone', private.mask_phone(o.customer_phone),
             'group_seq', o.group_seq, 'group_size', o.group_size, 'group_id', o.group_id) order by o.created_at, o.code)
      from public.orders o join public.routes r on r.code = o.route_code
     where o.status = 'Chờ điều xe' and coalesce(o.driver_codes, '') = '' and o.created_at > now() - interval '1 day'
  ), '[]'::jsonb));
end $function$;
