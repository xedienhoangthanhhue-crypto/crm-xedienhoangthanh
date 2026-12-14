import 'server-only'
import { createClient } from '@/lib/supabase/server'
import type { CounterReport } from '../domain/counter'
import type { Dashboard, Report } from '../domain/reports'
import { dateField, mapCounterReport, mapDashboard, mapReport } from '../schemas'

export async function getDashboard(day?: string): Promise<Dashboard | null> {
  const ok = day && dateField.safeParse(day).success ? day : undefined
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('dashboard_day', ok ? { p_day: ok } : {})
  return error ? null : mapDashboard(data)
}

export async function getReport(from: string, to: string): Promise<Report | null> {
  if (!dateField.safeParse(from).success || !dateField.safeParse(to).success) return null
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('report_period', { p_from: from, p_to: to })
  return error ? null : mapReport(data)
}

/** Báo cáo quầy vé chi tiết (quyền ticket.view). Lỗi / không có quyền → null. */
export async function getCounterReport(from: string, to: string): Promise<CounterReport | null> {
  if (!dateField.safeParse(from).success || !dateField.safeParse(to).success) return null
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('counter_report', { p_from: from, p_to: to })
  return error ? null : mapCounterReport(data)
}
