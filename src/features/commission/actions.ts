'use server'

import { createClient } from '@/lib/supabase/server'
import { requirePermission } from '@/shared/auth/require-permission'
import type { ActionResult } from '@/shared/errors'
import { fail, ok } from '@/shared/errors'
import { reportCsv } from './domain/commission'
import { mapReport, rangeSchema } from './schemas'

/** Xuất báo cáo CTV ra file (CSV mở bằng Excel). Nhạy cảm → máy chủ bắt MFA (AAL2) và ghi nhật ký. */
export async function exportCtvAction(input: unknown): Promise<ActionResult<{ csv: string; rows: number }>> {
  const parsed = rangeSchema.safeParse(input)
  if (!parsed.success) return fail(parsed.error.issues[0]?.message ?? 'Kỳ báo cáo chưa đúng')
  const allowed = await requirePermission('report.export')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('ctv_report', {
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
  const rep = mapReport(data)
  if (!rep) return fail('Không đọc được dữ liệu báo cáo')
  return ok({ csv: reportCsv(rep), rows: rep.rows.length })
}
