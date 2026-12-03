import 'server-only'
import { createClient } from '@/lib/supabase/server'
import type { DriverHome } from '../domain/driver'
import { mapHome } from '../schemas'

/** Một lần gọi RPC cho cả màn lái xe và bảng hàng lượt (4G). Không có SĐT khách. */
export async function getDriverHome(): Promise<DriverHome | null> {
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('driver_home')
  if (error) return null
  return mapHome(data)
}
