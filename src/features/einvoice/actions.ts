'use server'

import { revalidatePath } from 'next/cache'
import { createClient } from '@/lib/supabase/server'
import { requirePermission } from '@/shared/auth/require-permission'
import type { ActionResult } from '@/shared/errors'
import { fail, ok } from '@/shared/errors'
import { buildInvoice } from './domain/payload'
import { viettelMessage } from './domain/status'
import { idSchema, issueSchema, prepareSchema, recheckSchema, settingsSchema } from './schemas'
import { createInvoice, type IssueOutcome, SELLER_TAX, searchByUuid, sinvoiceConfigured } from './sinvoice'

const PATH = '/hoa-don-dien-tu'
const NOT_LINKED =
  'Chưa nối Viettel: máy chủ chưa có tài khoản SInvoice (4 biến SINVOICE_*). Nhờ kỹ thuật cài đặt'

function mapError(code: string | undefined, message: string): string {
  if (code === '42501') return 'Bạn không có quyền thực hiện thao tác này'
  if (code === 'P0001' && message) return message
  return 'Không lưu được, kiểm tra mạng rồi thử lại'
}

type Supabase = Awaited<ReturnType<typeof createClient>>

function toResult(o: IssueOutcome) {
  if (o.kind === 'ok') return { kind: 'ok', invoice_no: o.invoiceNo, reservation_code: o.reservationCode }
  if (o.kind === 'no_number') return { kind: 'no_number', reservation_code: o.reservationCode }
  if (o.kind === 'unknown') return { kind: 'unknown', error_code: o.error, error_text: '' }
  return { kind: 'rejected', error_code: o.code, error_text: o.text }
}

async function finish(
  supabase: Supabase,
  id: number,
  out: IssueOutcome,
): Promise<ActionResult<{ status: string; invoiceNo?: string }>> {
  const rec = await supabase.rpc('einvoice_record', { p_id: id, p_result: toResult(out) })
  revalidatePath(PATH)
  if (rec.error)
    return fail('Đã gửi Viettel nhưng chưa ghi được kết quả. Đợi 90 giây rồi bấm Kiểm tra lại, đừng xuất lại')
  if (out.kind === 'ok') return ok({ status: 'da_phat_hanh', invoiceNo: out.invoiceNo })
  if (out.kind === 'rejected') return fail(viettelMessage(out.code))
  return ok({ status: out.kind === 'no_number' ? 'chua_co_so' : 'khong_ro' })
}

export async function issueEinvoiceAction(
  input: unknown,
): Promise<ActionResult<{ status: string; invoiceNo?: string }>> {
  const parsed = issueSchema.safeParse(input)
  if (!parsed.success) return fail(parsed.error.issues[0]?.message ?? 'Dữ liệu chưa đúng')
  const allowed = await requirePermission('finance.einvoice_issue')
  if (!allowed.ok) return allowed
  if (!sinvoiceConfigured()) return fail(NOT_LINKED)
  const v = parsed.data
  const supabase = await createClient()

  const prep = await supabase.rpc('einvoice_prepare', {
    p_group_key: v.groupKey,
    p_company: v.company,
    p_tax_code: v.taxCode,
    p_address: v.address,
    p_email: v.email || null,
  })
  if (prep.error) return fail(mapError(prep.error.code, prep.error.message))
  const p = prepareSchema.safeParse(prep.data)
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
      company: d.buyer.company,
      taxCode: d.buyer.tax_code,
      address: d.buyer.address,
      email: d.buyer.email,
    },
    lines: d.lines.map((l) => ({
      orderCode: l.order_code,
      routeName: l.route_name,
      ticket: l.ticket,
      overtime: l.overtime,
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

  const out = await createInvoice(built.payload)
  return finish(supabase, d.id, out)
}

/** Kiểm tra lại: tra Viettel theo transactionUuid TRƯỚC khi gửi lại; gửi lại dùng ĐÚNG uuid và payload đã lưu. */
export async function recheckEinvoiceAction(
  id: unknown,
): Promise<ActionResult<{ status: string; invoiceNo?: string }>> {
  const parsed = idSchema.safeParse(id)
  if (!parsed.success) return fail('Hóa đơn không hợp lệ')
  const allowed = await requirePermission('finance.einvoice_issue')
  if (!allowed.ok) return allowed
  if (!sinvoiceConfigured()) return fail(NOT_LINKED)
  const supabase = await createClient()

  const t = await supabase.rpc('einvoice_recheck_ticket', { p_id: parsed.data })
  if (t.error) return fail(mapError(t.error.code, t.error.message))
  const r = recheckSchema.safeParse(t.data)
  if (!r.success) return fail('Dữ liệu hóa đơn từ máy chủ không đọc được')

  let found: Awaited<ReturnType<typeof searchByUuid>>
  try {
    found = await searchByUuid(r.data.transaction_uuid)
  } catch {
    return fail('Không tra được Viettel lúc này, đợi 90 giây rồi thử lại')
  }
  if (found)
    return finish(supabase, parsed.data, {
      kind: 'ok',
      invoiceNo: found.invoiceNo,
      reservationCode: found.reservationCode,
    })

  if (r.data.status === 'chua_co_so') return fail('Viettel chưa cấp số, thử lại sau 1–2 phút')
  if (!r.data.has_payload) {
    // Chưa từng gửi được nội dung: chắc chắn chưa có hóa đơn → mở cho xuất lại
    return finish(supabase, parsed.data, {
      kind: 'rejected',
      code: 'CHUA_GUI',
      text: 'Chưa gửi được lần nào',
    })
  }
  const out = await createInvoice(r.data.payload)
  return finish(supabase, parsed.data, out)
}

export async function saveEinvoiceSettingsAction(input: unknown): Promise<ActionResult> {
  const parsed = settingsSchema.safeParse(input)
  if (!parsed.success) return fail(parsed.error.issues[0]?.message ?? 'Dữ liệu chưa đúng')
  const allowed = await requirePermission('finance.einvoice_issue')
  if (!allowed.ok) return allowed
  const v = parsed.data
  const supabase = await createClient()
  const { error } = await supabase.rpc('einvoice_save_settings', {
    p_vat: v.vat,
    p_template: v.template,
    p_series: v.series,
    p_seller_name: v.sellerName,
    p_seller_address: v.sellerAddress,
  })
  if (error) return fail(mapError(error.code, error.message))
  revalidatePath(PATH)
  return ok(undefined)
}
