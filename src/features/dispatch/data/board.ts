import 'server-only'
import { createClient } from '@/lib/supabase/server'
import type { DispatchBoard, RoadCash } from '../domain/dispatch'
import { mapBoard, roadCashRows } from '../schemas'

/** Một lần gọi RPC cho cả màn Điều xe. Không có SĐT khách (AGENTS 13). */
export async function getDispatchBoard(): Promise<DispatchBoard | null> {
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('dispatch_board')
  if (error) return null
  return mapBoard(data)
}

/** Tiền khách dọc đường lái xe đã thu, quầy chưa nhận. */
export async function getRoadCash(): Promise<RoadCash[]> {
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('road_cash_pending')
  if (error) return []
  const p = roadCashRows.safeParse(data ?? [])
  if (!p.success) return []
  return p.data.map((r) => ({
    code: r.code,
    amount: r.amount,
    guests: r.guests,
    routeName: r.route_name ?? '',
    status: r.status,
    createdAt: r.created_at,
    driver: r.driver ?? '',
  }))
}
