import 'server-only'
import { createClient } from '@/lib/supabase/server'
import { type EinvoiceData, getSchema, listSchema } from './schemas'
import { getPdf, sinvoiceConfigured } from './sinvoice'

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
