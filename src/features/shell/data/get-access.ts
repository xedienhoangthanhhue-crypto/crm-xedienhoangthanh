import 'server-only'
import { createClient } from '@/lib/supabase/server'
import { type Access, accessSchema } from '../schemas'

/** Quyền hiệu lực từ `my_access()` (AGENTS 7). Trả null khi không xác định được → TỪ CHỐI. */
export async function fetchAccess(): Promise<Access | null> {
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('my_access')
  if (error || data == null) return null
  const parsed = accessSchema.safeParse(data)
  return parsed.success ? parsed.data : null
}
