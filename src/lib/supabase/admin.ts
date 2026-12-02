import 'server-only'
import { createClient } from '@supabase/supabase-js'

/** Secret key: CHỈ tạo/khoá tài khoản (AGENTS 8). Không ghi bảng nghiệp vụ bằng client này. */
export function createAdminClient() {
  return createClient(process.env.NEXT_PUBLIC_SUPABASE_URL ?? '', process.env.SUPABASE_SECRET_KEY ?? '', {
    auth: { autoRefreshToken: false, persistSession: false },
  })
}
