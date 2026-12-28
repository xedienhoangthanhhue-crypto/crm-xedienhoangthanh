import 'server-only'
import { createClient } from '@/lib/supabase/server'
import { mapError, runIssue } from './issue'
import { type EinvoiceData, forOrderSchema, getSchema, listSchema } from './schemas'
import { getPdf, sinvoiceConfigured } from './sinvoice'

export { sinvoiceConfigured }

export async function getEinvoiceList(): Promise<{ data: EinvoiceData; configured: boolean } | null> {
  const supabase = await createClient()
  const { data } = await supabase.rpc('einvoice_list', {})
  const p = listSchema.safeParse(data)
  return p.success ? { data: p.data, configured: sinvoiceConfigured() } : null
}

type PdfResult = { ok: true; bytes: Uint8Array; name: string } | { ok: false; status: number; error: string }

export async function getInvoicePdf(id: number): Promise<PdfResult> {
  if (!sinvoiceConfigured()) return { ok: false, status: 503, error: 'Chưa nối Viettel' }
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('einvoice_get', { p_id: id })
  const p = getSchema.safeParse(data)
  if (error || !p.success) return { ok: false, status: 404, error: 'Không tìm thấy hóa đơn' }
  if (p.data.status !== 'da_phat_hanh' || !p.data.invoice_no || !p.data.template_code)
    return { ok: false, status: 409, error: 'Hóa đơn chưa có số' }
  try {
    const bytes = await getPdf(p.data.invoice_no, p.data.template_code, p.data.transaction_uuid)
    return bytes
      ? { ok: true, bytes, name: p.data.invoice_no }
      : { ok: false, status: 502, error: 'Viettel chưa trả file, đợi 5 giây rồi tải lại' }
  } catch {
    return { ok: false, status: 502, error: 'Không tải được từ Viettel, thử lại sau' }
  }
}

export type SaleInvoice = {
  status: 'da_phat_hanh' | 'cho' | 'loi' | 'bo_qua'
  invoiceNo?: string
  message?: string
}

/** Khách đề nghị hóa đơn: xuất NGAY sau khi đơn đã lưu. Lỗi không làm hỏng việc bán; kế toán xử lý tiếp ở màn Hóa đơn điện tử. */
export async function issueInvoiceForSale(
  orderCode: string,
  asked = false,
  email?: string,
): Promise<SaleInvoice> {
  if (!sinvoiceConfigured())
    return { status: 'bo_qua', message: 'Chưa nối Viettel, kế toán xuất hóa đơn sau' }
  const supabase = await createClient()
  const prep = await supabase.rpc('einvoice_prepare_sale', {
    p_order_code: orderCode,
    p_email: email ?? null,
  })
  return issuePrepared(supabase, prep, asked)
}

/** Bù giờ quầy vừa thu: hóa đơn RIÊNG, cùng khóa tổng và công tắc với hóa đơn vé. Lỗi không làm mất việc đã thu tiền. */
export async function issueInvoiceForOvertime(
  orderCode: string,
  asked = false,
  email?: string,
): Promise<SaleInvoice> {
  if (!sinvoiceConfigured())
    return { status: 'bo_qua', message: 'Chưa nối Viettel, kế toán xuất hóa đơn sau' }
  const supabase = await createClient()
  const prep = await supabase.rpc('einvoice_prepare_overtime', {
    p_order_code: orderCode,
    p_email: email ?? null,
  })
  return issuePrepared(supabase, prep, asked)
}

async function issuePrepared(
  supabase: Awaited<ReturnType<typeof createClient>>,
  prep: { data: unknown; error: { code: string; message: string } | null },
  asked: boolean,
): Promise<SaleInvoice> {
  if (prep.error) return { status: 'loi', message: mapError(prep.error.code, prep.error.message) }
  // Khách lẻ mà công tắc tự xuất đang TẮT: bỏ qua êm
  const skipped = prep.data as { skip?: boolean; locked?: boolean } | null
  if (skipped?.skip === true) {
    // Khóa tổng đang bật: chỉ báo khi khách ĐÒI hóa đơn công ty; khách lẻ thì im lặng
    return skipped.locked === true && asked
      ? { status: 'bo_qua', message: 'Hóa đơn điện tử đang bị khóa, chưa gửi Viettel' }
      : { status: 'bo_qua' }
  }
  // Quầy đang chờ in vé: chỉ đợi Viettel tối đa 15 giây, quá thì vé in không số, kế toán Kiểm tra lại sau
  const r = await runIssue(supabase, prep.data, 15_000)
  if (!r.ok) return { status: 'loi', message: r.error }
  return r.data.status === 'da_phat_hanh'
    ? { status: 'da_phat_hanh', invoiceNo: r.data.invoiceNo ?? '' }
    : { status: 'cho', message: 'Viettel chưa trả số hóa đơn, kế toán bấm Kiểm tra lại' }
}

export type TicketInvoice = {
  status: string
  invoiceNo: string
  series: string
  template: string
  vat: number | null
  lookupCode: string
}

/** Số hóa đơn in lên vé (mỗi vé một số; đoàn công ty trước 0136 dùng chung số) hoặc lên vé bù giờ. Không có hóa đơn / chưa có số → null. */
export async function getTicketInvoice(
  orderCode: string,
  kind: 've' | 'bu_gio' = 've',
): Promise<TicketInvoice | null> {
  const supabase = await createClient()
  const { data } = await supabase.rpc('einvoice_for_order', { p_code: orderCode, p_kind: kind })
  const p = forOrderSchema.safeParse(data)
  if (!p.success || !p.data?.invoice_no) return null
  return {
    status: p.data.status,
    invoiceNo: p.data.invoice_no,
    series: p.data.series ?? '',
    template: p.data.template ?? '',
    vat: p.data.vat ?? null,
    lookupCode: p.data.reservation_code ?? '',
  }
}
