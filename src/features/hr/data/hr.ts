import 'server-only'
import { createClient } from '@/lib/supabase/server'
import type { AttReport, PriceRow, StaffRow } from '../domain/hr'
import { dateField, mapAttendance, mapPricing, mapStaff, myAttendance } from '../schemas'

export async function getStaff(): Promise<StaffRow[] | null> {
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('hr_staff_list')
  return error ? null : mapStaff(data)
}

export async function getPricing(): Promise<PriceRow[] | null> {
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('pricing_list')
  return error ? null : mapPricing(data)
}

export async function getAttendance(day?: string): Promise<AttReport | null> {
  const ok = day && dateField.safeParse(day).success ? day : undefined
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('attendance_report', ok ? { p_day: ok } : {})
  return error ? null : mapAttendance(data)
}

/** Trạng thái điểm danh hôm nay của chính mình (nút "Điểm danh" trên header). */
export async function getMyAttendance(): Promise<{
  lastKind: 'vao' | 'ra' | null
  lastAt: string | null
  /** Tài khoản thử được bỏ qua định vị (chủ chốt 15/12/2026). */
  skipLocation: boolean
  /** Dùng để xưng hô trên màn VÀO CA; null = chưa biết. */
  gender: 'nam' | 'nu' | null
} | null> {
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('attendance_me')
  if (error) return null
  const p = myAttendance.safeParse(data)
  if (!p.success || !p.data.has_staff) return null
  return {
    lastKind: p.data.last_kind,
    lastAt: p.data.last_at,
    skipLocation: p.data.skip_location ?? false,
    gender: p.data.gender ?? null,
  }
}
