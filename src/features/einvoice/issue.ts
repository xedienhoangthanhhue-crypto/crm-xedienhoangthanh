import 'server-only'
import { revalidatePath } from 'next/cache'
import type { createClient } from '@/lib/supabase/server'
import type { ActionResult } from '@/shared/errors'
import { fail, ok } from '@/shared/errors'
import { buildInvoice } from './domain/payload'
import { viettelMessage } from './domain/status'
import { prepareSchema } from './schemas'
import { createInvoice, type IssueOutcome, SELLER_TAX } from './sinvoice'

type Supabase = Awaited<ReturnType<typeof createClient>>
export type IssueResult = ActionResult<{ status: string; invoiceNo?: string }>

export function mapError(code: string | undefined, message: string): string {
  if (code === '42501') return 'Bạn không có quyền thực hiện thao tác này'
  if (code === 'P0001' && message) return message
  return 'Không lưu được, kiểm tra mạng rồi thử lại'
}

function toResult(o: IssueOutcome) {
  if (o.kind === 'ok') return { kind: 'ok', invoice_no: o.invoiceNo, reservation_code: o.reservationCode }
  if (o.kind === 'no_number') return { kind: 'no_number', reservation_code: o.reservationCode }
  if (o.kind === 'unknown') return { kind: 'unknown', error_code: o.error, error_text: '' }
  return { kind: 'rejected', error_code: o.code, error_text: o.text }
}

/** Ghi kết quả Viettel vào DB rồi trả kết quả cho người bấm. */
export async function recordOutcome(supabase: Supabase, id: number, out: IssueOutcome): Promise<IssueResult> {
  const rec = await supabase.rpc('einvoice_record', { p_id: id, p_result: toResult(out) })
  revalidatePath('/hoa-don-dien-tu')
  if (rec.error)
    return fail('Đã gửi Viettel nhưng chưa ghi được kết quả. Đợi 90 giây rồi bấm Kiểm tra lại, đừng xuất lại')
  if (out.kind === 'ok') return ok({ status: 'da_phat_hanh', invoiceNo: out.invoiceNo })
  if (out.kind === 'rejected') return fail(viettelMessage(out.code))
  return ok({ status: out.kind === 'no_number' ? 'chua_co_so' : 'khong_ro' })
}

/** Từ dữ liệu `einvoice_prepare*`: dựng nội dung (thuần) → DB kiểm tổng → gửi Viettel → ghi kết quả. */
export async function runIssue(
  supabase: Supabase,
  prepared: unknown,
  timeoutMs?: number,
): Promise<IssueResult> {
  const p = prepareSchema.safeParse(prepared)
  if (!p.success) return fail('Dữ liệu hóa đơn từ máy chủ không đọc được')
  const d = p.data
  const built = buildInvoice({
    uuid: d.transaction_uuid,
    vat: d.vat,
    templateCode: d.template_code,
    series: d.series,
    invoiceType: d.invoice_type,
    seller: { taxCode: SELLER_TAX, name: d.seller_name, address: d.seller_address },
    buyer: {
      retail: d.buyer.retail === true,
      company: d.buyer.company,
      taxCode: d.buyer.tax_code ?? '',
      address: d.buyer.address,
      email: d.buyer.email,
    },
    lines: d.lines.map((l) => ({
      orderCode: l.order_code,
      routeName: l.route_name,
      ticket: l.ticket,
      overtime: l.overtime,
      overtimeMin: l.overtime_min,
      overtimeName: l.overtime_name ?? undefined,
      method: l.method,
    })),
  })
  const saved = await supabase.rpc('einvoice_set_payload', {
    p_id: d.id,
    p_payload: built.payload,
    p_before_tax: built.before,
    p_tax: built.tax,
    p_with_tax: built.total,
  })
  if (saved.error) {
    await supabase.rpc('einvoice_record', {
      p_id: d.id,
      p_result: { kind: 'rejected', error_code: 'CRM_TOTAL', error_text: saved.error.message },
    })
    return fail(mapError(saved.error.code, saved.error.message))
  }
  const out = await createInvoice(built.payload, timeoutMs)
  return recordOutcome(supabase, d.id, out)
}
