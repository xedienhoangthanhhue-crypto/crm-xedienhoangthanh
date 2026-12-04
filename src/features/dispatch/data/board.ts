import 'server-only'
import { createClient } from '@/lib/supabase/server'
import type { DispatchBoard, OvertimeRow, RoadCash } from '../domain/dispatch'
import { dayParam, mapBoard, overtimeReport, roadCashRows } from '../schemas'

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

/** Báo cáo bù giờ trong ngày (giờ Việt Nam) để 2 quầy đối chiếu. `day` sai định dạng → hôm nay. */
export async function getOvertimeReport(day?: string): Promise<{ day: string; rows: OvertimeRow[] } | null> {
  const supabase = await createClient()
  const ok = day && dayParam.safeParse(day).success ? day : undefined
  const { data, error } = await supabase.rpc('overtime_report', ok ? { p_day: ok } : {})
  if (error) return null
  const p = overtimeReport.safeParse(data)
  if (!p.success) return null
  return {
    day: p.data.day,
    rows: p.data.rows.map((r) => ({
      code: r.code,
      routeName: r.route_name ?? '',
      cars: r.cars ?? '',
      guests: r.guests,
      vehicles: r.vehicles,
      counter: r.counter ?? '',
      endedAt: r.ended_at,
      overtimeMin: r.overtime_min,
      charged: r.charged,
      max: r.max,
      by: r.by ?? '',
      reason: r.reason ?? '',
      reconciled: r.reconciled,
    })),
  }
}
