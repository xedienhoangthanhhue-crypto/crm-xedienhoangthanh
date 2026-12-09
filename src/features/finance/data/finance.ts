import 'server-only'
import { createClient } from '@/lib/supabase/server'
import type { FinanceDay } from '../domain/finance'
import { dayField, mapFinance, mapShift } from '../schemas'

/** Số liệu đối soát của một ngày (giờ VN, máy chủ tính). Lỗi quyền / mạng → null. */
export async function getFinanceDay(day?: string): Promise<FinanceDay | null> {
  const ok = day && dayField.safeParse(day).success ? day : undefined
  const supabase = await createClient()
  const args = ok ? { p_day: ok } : {}
  const [finance, shift] = await Promise.all([
    supabase.rpc('finance_day', args),
    supabase.rpc('shift_preview', args),
  ])
  if (finance.error) return null
  const mapped = mapFinance(finance.data)
  return mapped && { ...mapped, shift: mapShift(shift.data) }
}

/** Một phiếu chi để in: tìm trong số liệu ngày của chính phiếu (mã PC-yymmdd-nnn → ngày). */
export async function getExpense(code: string) {
  const m = /^PC-(\d{2})(\d{2})(\d{2})-\d+$/.exec(code)
  if (!m) return null
  const data = await getFinanceDay(`20${m[1]}-${m[2]}-${m[3]}`)
  return data?.expenses.find((e) => e.code === code) ?? null
}
