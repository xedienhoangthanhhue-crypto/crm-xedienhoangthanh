'use server'

import { createClient } from '@/lib/supabase/server'
import { requirePermission } from '@/shared/auth/require-permission'
import type { ActionResult } from '@/shared/errors'
import { fail, ok } from '@/shared/errors'
import { type SellResult, sellResultSchema, sellSchema } from './schemas'

/** Mã Postgres → câu chữ tiếng Việt (AGENTS 32). Lỗi nghiệp vụ do RPC raise đã là tiếng Việt cụ thể. */
function mapError(code: string | undefined, message: string): string {
  if (code === '42501') return 'Bạn không có quyền bán vé hoặc cần xác thực 2 lớp'
  if (code === 'P0001' && message) return message
  if (code === '23505') return 'Mã đơn bị trùng, bấm BÁN lại'
  return 'CHƯA LƯU ĐƯỢC VÉ. Kiểm tra mạng rồi bấm BÁN lại — không in vé khi chưa lưu được.'
}

/** Server Action 5 bước: Zod → quyền → RPC → map lỗi → làm mới dữ liệu (AGENTS 6, 32). */
export async function sellAction(input: unknown): Promise<ActionResult<SellResult>> {
  const parsed = sellSchema.safeParse(input)
  if (!parsed.success) return fail(parsed.error.issues[0]?.message ?? 'Dữ liệu chưa đúng')
  const v = parsed.data

  const allowed = await requirePermission('ticket.sell')
  if (!allowed.ok) return allowed

  const supabase = await createClient()
  const { data, error } = await supabase.rpc('sell_order', {
    p_request_id: v.requestId,
    p_counter: v.counter,
    p_guests: v.guests,
    p_route_code: v.routeCode,
    p_payment: v.payment,
    p_source: v.source,
    p_ctv_code: v.ctvCode ?? null,
    p_customer_name: v.customerName ?? null,
    p_phone: v.phone ?? null,
    p_invoice: v.invoice
      ? {
          company: v.invoice.company,
          tax: v.invoice.tax,
          address: v.invoice.address,
          phone: v.invoice.phone ?? v.phone ?? '',
        }
      : null,
    p_lead_id: v.leadId ?? null,
  })
  if (error) return fail(mapError(error.code, error.message))

  const res = sellResultSchema.safeParse(data)
  if (!res.success) return fail(mapError(undefined, ''))
  const r = res.data
  return ok({
    code: r.code,
    amount: r.amount,
    vehicles: r.vehicles,
    vehicleCodes: r.vehicle_codes,
    driverCodes: r.driver_codes ?? '',
    status: r.status,
    duplicate: r.duplicate,
  })
}
