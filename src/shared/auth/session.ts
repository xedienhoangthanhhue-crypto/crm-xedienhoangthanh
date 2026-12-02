import 'server-only'
import { createClient } from '@/lib/supabase/server'

/** Xác thực server bằng getClaims(), không dùng getSession() để phân quyền (AGENTS 12). */
export async function getClaims() {
  const supabase = await createClient()
  const { data, error } = await supabase.auth.getClaims()
  if (error || !data) return null
  return data.claims
}
