'use server'

import { createClient } from '@/lib/supabase/server'
import { requirePermission } from '@/shared/auth/require-permission'
import type { ActionResult } from '@/shared/errors'
import { fail, ok } from '@/shared/errors'
import { counterXlsx } from './domain/counter'
import { reportCsv } from './domain/reports'
import { mapCounterReport, mapReport, rangeSchema } from './schemas'

/** Xuất báo cáo kỳ (CSV mở bằng Excel). Nhạy cảm → máy chủ bắt MFA (AAL2), giới hạn dòng và ghi nhật ký. */
export async function exportReportAction(input: unknown): Promise<ActionResult<{ csv: string }>> {
  const parsed = rangeSchema.safeParse(input)
  if (!parsed.success) return fail(parsed.error.issues[0]?.message ?? 'Kỳ báo cáo chưa đúng')
  const allowed = await requirePermission('report.export')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('report_period', {
    p_from: parsed.data.from,
    p_to: parsed.data.to,
    p_export: true,
  })
  if (error) {
    if (error.code === '42501')
      return fail(
        error.message.includes('MFA')
          ? 'Xuất file cần xác thực 2 lớp: bấm vào tên bạn ở góc trên để nhập mã'
          : 'Bạn không có quyền xuất file',
      )
    return fail(error.code === 'P0001' && error.message ? error.message : 'Không xuất được, thử lại sau')
  }
  const r = mapReport(data)
  return r ? ok({ csv: reportCsv(r) }) : fail('Không đọc được dữ liệu báo cáo')
}

/** Xuất báo cáo quầy vé (file Excel .xlsx, trả dạng base64): tối đa 3000 đơn, nhạy cảm → MFA (khi bật) + ghi nhật ký. SĐT chỉ dạng che. */
export async function exportCounterReportAction(
  input: unknown,
): Promise<ActionResult<{ file: string; name: string }>> {
  const parsed = rangeSchema.safeParse(input)
  if (!parsed.success) return fail(parsed.error.issues[0]?.message ?? 'Kỳ báo cáo chưa đúng')
  const allowed = await requirePermission('report.counter_export')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('counter_report', {
    p_from: parsed.data.from,
    p_to: parsed.data.to,
    p_export: true,
  })
  if (error) {
    if (error.code === '42501')
      return fail(
        error.message.includes('MFA')
          ? 'Xuất file cần xác thực 2 lớp: bấm vào tên bạn ở góc trên để nhập mã'
          : 'Bạn không có quyền xuất file',
      )
    return fail(error.code === 'P0001' && error.message ? error.message : 'Không xuất được, thử lại sau')
  }
  const r = mapCounterReport(data)
  return r
    ? ok({
        file: Buffer.from(counterXlsx(r)).toString('base64'),
        name: `bao_cao_quay_ve_${r.from}_${r.to}.xlsx`,
      })
    : fail('Không đọc được dữ liệu báo cáo')
}
