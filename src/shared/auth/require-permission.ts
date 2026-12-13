import 'server-only'
import { createClient } from '@/lib/supabase/server'
import type { ActionResult } from '@/shared/errors'
import { fail, ok } from '@/shared/errors'
import type { PermissionKey } from './permission-keys'

/**
 * Bước 2 của Server Action (AGENTS 6): kiểm quyền hiệu lực qua `my_access()`.
 * Truyền mảng = có MỘT trong các quyền là đủ. Kiểm lần nữa trong RPC bằng `private.assert_perm`. Không xác định được → TỪ CHỐI (AGENTS 7).
 */
export async function requirePermission(key: PermissionKey | PermissionKey[]): Promise<ActionResult> {
  const keys = Array.isArray(key) ? key : [key]
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('my_access')
  const perms = (data as { permissions?: unknown } | null)?.permissions
  if (error || !Array.isArray(perms) || !keys.some((k) => perms.includes(k))) {
    return fail('Bạn không có quyền thực hiện thao tác này')
  }
  return ok(undefined)
}
