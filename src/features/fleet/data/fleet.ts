import 'server-only'
import { createClient } from '@/lib/supabase/server'
import type { FleetCar } from '../domain/fleet'
import { mapFleet } from '../schemas'

/** Danh sách đội xe qua RPC (kiểm quyền fleet.view trong DB). Lỗi quyền / mạng → null. */
export async function getFleet(): Promise<{ nowMs: number; drivers: string[]; cars: FleetCar[] } | null> {
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('fleet_list')
  if (error) return null
  return mapFleet(data)
}
