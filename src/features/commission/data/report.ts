import 'server-only'
import { createClient } from '@/lib/supabase/server'
import type { CtvReport } from '../domain/commission'
import { dateField, mapReport } from '../schemas'

/** Báo cáo CTV theo kỳ (mặc định từ đầu tháng). Lỗi quyền / mạng → null. */
export async function getCtvReport(from?: string, to?: string): Promise<CtvReport | null> {
  const f = from && dateField.safeParse(from).success ? from : undefined
  const t = to && dateField.safeParse(to).success ? to : undefined
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('ctv_report', {
    ...(f ? { p_from: f } : {}),
    ...(t ? { p_to: t } : {}),
  })
  if (error) return null
  return mapReport(data)
}
