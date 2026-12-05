-- Chủ chốt (05/12/2026): nhật ký hiện 4 SỐ CUỐI của SĐT để dễ tìm (090****3199). Chỉ đổi cách che trong màn nhật ký.
create or replace function private.mask_audit(p_tbl text, p_key text, p jsonb) returns jsonb
language plpgsql immutable set search_path = '' as $$
declare r jsonb := p; k text; v text;
begin
  if p is null then return null; end if;
  if p_tbl = 'app_settings' and coalesce(p_key, '') like 'bank%' then return jsonb_build_object('masked', true); end if;
  for k in select jsonb_object_keys(p) loop
    if k in ('customer_phone', 'phone') and jsonb_typeof(p -> k) = 'string' then
      v := regexp_replace(p ->> k, '\D', '', 'g');
      r := jsonb_set(r, array[k], to_jsonb(case when length(v) >= 8 then left(v, 3) || '****' || right(v, 4) else '***' end));
    elsif k = 'activation_code' then
      r := r - k;
    end if;
  end loop;
  return r;
end $$;
