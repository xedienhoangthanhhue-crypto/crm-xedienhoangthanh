import { createBrowserClient } from '@supabase/ssr'

/** Chỉ dùng cho auth UI, Realtime và upload ảnh trả khách (AGENTS 4). */
export function createClient() {
  return createBrowserClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL ?? '',
    process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY ?? '',
  )
}
