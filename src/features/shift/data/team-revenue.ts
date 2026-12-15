import 'server-only'
import { createClient } from '@/lib/supabase/server'
import type { TeamRevenue } from '../domain/team'
import { dayField, mapTeamRevenue } from '../schemas'

/** Doanh thu và chuyến của TỔ mình (máy chủ lọc theo tổ, kiểm quyền team.revenue, SĐT đã che). Lỗi → null. */
export async function getTeamRevenue(from?: string, to?: string): Promise<TeamRevenue | null> {
  const f = from && dayField.safeParse(from).success ? from : undefined
  const t = to && dayField.safeParse(to).success ? to : undefined
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('team_revenue', {
    ...(f ? { p_from: f } : {}),
    ...(t ? { p_to: t } : {}),
  })
  return error ? null : mapTeamRevenue(data)
}
