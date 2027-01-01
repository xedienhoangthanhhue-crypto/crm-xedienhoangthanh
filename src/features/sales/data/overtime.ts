import 'server-only'
import { getWaiveRequests } from '@/features/dispatch/server'
import { createClient } from '@/lib/supabase/server'
import type { Bank } from '../domain/receipt'
import type { OvertimeData } from '../domain/types'
import { mapOvertimeDone, mapOvertimeDue } from '../schemas'

/** Bù giờ hôm nay: xe cần thu, vé đã thu, bảng giá (dùng cho màn Bù giờ và khung BÙ GIỜ ở Bán nhanh). */
export async function getOvertimeData(): Promise<OvertimeData> {
  const supabase = await createClient()
  const [due, done, rates, settings, waiveRequests] = await Promise.all([
    supabase.rpc('ot_pending'),
    supabase.rpc('ot_collected_today'),
    supabase.from('overtime_rates').select('from_min,amount').order('from_min'),
    supabase.from('app_settings').select('key,value').in('key', ['bank_code', 'bank_acc', 'bank_name']),
    getWaiveRequests(1),
  ])
  const set = new Map(
    ((settings.data ?? []) as { key: string; value: string }[]).map((s) => [s.key, s.value]),
  )
  const bankCode = set.get('bank_code') ?? ''
  const bankAcc = set.get('bank_acc') ?? ''
  const bank: Bank | null =
    bankCode && bankAcc ? { bankCode, bankAcc, bankName: set.get('bank_name') ?? '' } : null
  return {
    bank,
    overtimeDue: mapOvertimeDue(due.data),
    overtimeDone: mapOvertimeDone(done.data),
    waiveRequests,
    overtimeRates: ((rates.data ?? []) as { from_min: number; amount: number }[]).map((r) => ({
      fromMin: r.from_min,
      amount: r.amount,
    })),
  }
}
