'use server'

import { revalidatePath } from 'next/cache'
import { createClient } from '@/lib/supabase/server'
import { requirePermission } from '@/shared/auth/require-permission'
import type { ActionResult } from '@/shared/errors'
import { fail, ok } from '@/shared/errors'
import { type IssueResult, mapError, recordOutcome, runIssue } from './issue'
import { idSchema, issueSchema, recheckSchema, settingsSchema } from './schemas'
import { createInvoice, searchByUuid, sinvoiceConfigured } from './sinvoice'

const PATH = '/hoa-don-dien-tu'
const NOT_LINKED =
  'Chưa nối Viettel: máy chủ chưa có tài khoản SInvoice (4 biến SINVOICE_*). Nhờ kỹ thuật cài đặt'

export async function issueEinvoiceAction(input: unknown): Promise<IssueResult> {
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
  return runIssue(supabase, prep.data)
}

/** Kiểm tra lại: tra Viettel theo transactionUuid TRƯỚC khi gửi lại; gửi lại dùng ĐÚNG uuid và payload đã lưu. */
export async function recheckEinvoiceAction(id: unknown): Promise<IssueResult> {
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
    return recordOutcome(supabase, parsed.data, {
      kind: 'ok',
      invoiceNo: found.invoiceNo,
      reservationCode: found.reservationCode,
    })

  if (r.data.status === 'chua_co_so') return fail('Viettel chưa cấp số, thử lại sau 1–2 phút')
  if (!r.data.has_payload) {
    // Chưa từng gửi được nội dung: chắc chắn chưa có hóa đơn → mở cho xuất lại
    return recordOutcome(supabase, parsed.data, {
      kind: 'rejected',
      code: 'CHUA_GUI',
      text: 'Chưa gửi được lần nào',
    })
  }
  const out = await createInvoice(r.data.payload)
  return recordOutcome(supabase, parsed.data, out)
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
