'use server'

import { issueInvoiceForSale, type SaleInvoice } from '@/features/einvoice/server'
import { createClient } from '@/lib/supabase/server'
import { requirePermission } from '@/shared/auth/require-permission'
import type { ActionResult } from '@/shared/errors'
import { fail, ok } from '@/shared/errors'
import {
  type DuplicateOrder,
  duplicateSchema,
  dupRows,
  type SellResult,
  sellResultSchema,
  sellSchema,
} from './schemas'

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
    p_waitlist_id: v.waitlistId ?? null,
  })
  if (error) return fail(mapError(error.code, error.message))

  const res = sellResultSchema.safeParse(data)
  if (!res.success) return fail(mapError(undefined, ''))
  const r = res.data
  // Xuất hóa đơn ngay sau khi đơn đã lưu (khách lẻ chỉ khi công tắc bật). Bán trùng (bấm đúp) không xuất lần hai.
  // Khách công ty: một hóa đơn cho cả đoàn (gọi 1 lần). Khách lẻ: MỖI VÉ MỘT HÓA ĐƠN.
  let invoice: SaleInvoice | undefined
  if (!r.duplicate) {
    const codes = v.invoice ? [r.code] : r.codes.length ? r.codes : [r.code]
    const outs: SaleInvoice[] = []
    for (const c of codes)
      outs.push(await issueInvoiceForSale(c, Boolean(v.invoice), v.invoice?.email || undefined))
    const bad = outs.find((o) => o.status === 'loi' || o.status === 'cho')
    const done = outs.filter((o) => o.status === 'da_phat_hanh')
    invoice = bad
      ? bad
      : done.length
        ? { status: 'da_phat_hanh', invoiceNo: done.map((o) => o.invoiceNo).join(', ') }
        : (outs[0] ?? { status: 'bo_qua' })
  }
  return ok({
    code: r.code,
    amount: r.amount,
    vehicles: r.vehicles,
    codes: r.codes,
    vehicleCodes: r.vehicle_codes,
    driverCodes: r.driver_codes ?? '',
    status: r.status,
    duplicate: r.duplicate,
    ...(invoice ? { invoice } : {}),
  })
}

/**
 * Nhắc quầy khi cùng SĐT còn đơn hôm nay (báo trùng đoàn). CHỈ NHẮC, không chặn bán.
 * Kết quả không có SĐT; máy chủ giới hạn tần suất. Lỗi mạng → bỏ qua, không làm vướng việc bán.
 */
export async function duplicateCheckAction(input: unknown): Promise<ActionResult<DuplicateOrder[]>> {
  const parsed = duplicateSchema.safeParse(input)
  if (!parsed.success) return ok([])
  const allowed = await requirePermission('ticket.sell')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('duplicate_check', { p_phone: parsed.data.phone })
  if (error) return ok([])
  const rows = dupRows.safeParse(data ?? [])
  if (!rows.success) return ok([])
  return ok(
    rows.data.map((r) => ({
      code: r.code,
      status: r.status,
      guests: r.guests,
      vehicles: r.vehicles,
      routeName: r.route_name ?? '',
      createdAt: r.created_at,
    })),
  )
}

/** Quầy xác nhận đã in vé (0118). Máy chủ ghi người bấm + giờ; nhật ký do trigger. */
export async function markPrintedAction(codes: string[]): Promise<ActionResult<number>> {
  const list = codes.filter((c) => /^[A-Za-z0-9_-]{1,40}$/.test(c)).slice(0, 50)
  if (list.length === 0) return fail('Chưa chọn vé nào')
  const allowed = await requirePermission('ticket.view')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('ticket_mark_printed', { p_codes: list })
  if (error) return fail('Chưa ghi được "đã in", thử lại')
  return ok(typeof data === 'number' ? data : 0)
}
