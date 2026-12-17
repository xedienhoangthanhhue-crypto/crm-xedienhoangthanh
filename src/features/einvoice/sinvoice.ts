import 'server-only'
import { z } from 'zod'

/** Gọi Viettel SInvoice. Tài khoản chỉ ở biến môi trường máy chủ. KHÔNG log payload, MST, email, phản hồi (AGENTS 9). */
const BASE = process.env.SINVOICE_BASE_URL ?? ''
const USER = process.env.SINVOICE_USERNAME ?? ''
const PASS = process.env.SINVOICE_PASSWORD ?? ''
export const SELLER_TAX = process.env.SINVOICE_TAX_CODE ?? ''
const TIMEOUT_MS = 90_000

export const sinvoiceConfigured = (): boolean => Boolean(BASE && USER && PASS && SELLER_TAX)

let token: string | null = null

async function login(): Promise<string> {
  // Theo tài liệu Viettel: đăng nhập ở GỐC máy chủ (/auth/login), còn các hàm nghiệp vụ nằm dưới /services/einvoiceapplication/api/.
  const r = await fetch(`${new URL(BASE).origin}/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Accept: 'application/json' },
    body: JSON.stringify({ username: USER, password: PASS }),
    signal: AbortSignal.timeout(20_000),
    cache: 'no-store',
  })
  const j = z.object({ access_token: z.string() }).safeParse(await r.json().catch(() => null))
  if (!r.ok || !j.success) throw new Error('SINVOICE_LOGIN')
  token = j.data.access_token
  return token
}

type Body = { json: unknown } | { form: Record<string, string> }

async function post(
  path: string,
  body: Body,
  again = true,
  timeoutMs = TIMEOUT_MS,
): Promise<{ status: number; data: unknown }> {
  const t = token ?? (await login())
  const isForm = 'form' in body
  const r = await fetch(`${BASE}/${path}`, {
    method: 'POST',
    headers: {
      Cookie: `access_token=${t}`,
      Accept: 'application/json',
      'Content-Type': isForm ? 'application/x-www-form-urlencoded' : 'application/json',
    },
    body: isForm ? new URLSearchParams(body.form).toString() : JSON.stringify(body.json),
    signal: AbortSignal.timeout(timeoutMs),
    cache: 'no-store',
  })
  const data: unknown = await r.json().catch(() => null)
  // Token hết hạn: Viettel trả 500 + message "GENERAL" → đăng nhập lại, gọi lại đúng 1 lần
  if (r.status === 500 && (data as { message?: string } | null)?.message === 'GENERAL' && again) {
    token = null
    return post(path, body, false, timeoutMs)
  }
  return { status: r.status, data }
}

const createRes = z.object({
  errorCode: z.string().nullish(),
  description: z.string().nullish(),
  result: z
    .object({
      invoiceNo: z.string().nullish(),
      reservationCode: z.string().nullish(),
    })
    .nullish(),
})

export type IssueOutcome =
  | { kind: 'ok'; invoiceNo: string; reservationCode: string | null }
  | { kind: 'no_number'; reservationCode: string | null }
  | { kind: 'unknown'; error: string }
  | { kind: 'rejected'; code: string; text: string }

export async function createInvoice(payload: unknown, timeoutMs = TIMEOUT_MS): Promise<IssueOutcome> {
  let res: { status: number; data: unknown }
  try {
    res = await post(`InvoiceAPI/InvoiceWS/createInvoice/${SELLER_TAX}`, { json: payload }, true, timeoutMs)
  } catch (e) {
    // Timeout / mất mạng: KHÔNG biết đã tạo chưa. Lỗi đăng nhập thì chắc chắn chưa tạo.
    if (e instanceof Error && e.message === 'SINVOICE_LOGIN')
      return { kind: 'rejected', code: 'SINVOICE_LOGIN', text: '' }
    return { kind: 'unknown', error: e instanceof Error ? e.name : 'NETWORK' }
  }
  if (res.status >= 500) return { kind: 'unknown', error: `HTTP_${res.status}` }
  const p = createRes.safeParse(res.data)
  if (res.status === 200 && p.success && !p.data.errorCode && p.data.result) {
    const r = p.data.result
    return r.invoiceNo
      ? { kind: 'ok', invoiceNo: r.invoiceNo, reservationCode: r.reservationCode ?? null }
      : { kind: 'no_number', reservationCode: r.reservationCode ?? null }
  }
  const d = res.data as { message?: string; data?: string; errorCode?: string; description?: string } | null
  return {
    kind: 'rejected',
    code: d?.message ?? d?.errorCode ?? `HTTP_${res.status}`,
    text: d?.data ?? d?.description ?? '',
  }
}

export type FoundInvoice = { invoiceNo: string; reservationCode: string | null }

/** Tra cứu theo transactionUuid. null = Viettel chưa có hóa đơn này; ném lỗi = không tra được (mạng / đăng nhập). */
export async function searchByUuid(uuid: string): Promise<FoundInvoice | null> {
  const res = await post('InvoiceAPI/InvoiceWS/searchInvoiceByTransactionUuid', {
    form: { supplierTaxCode: SELLER_TAX, transactionUuid: uuid },
  })
  const list = (res.data as { result?: { invoiceNo?: string; reservationCode?: string }[] } | null)?.result
  const first = Array.isArray(list) ? list[0] : undefined
  return first?.invoiceNo
    ? { invoiceNo: first.invoiceNo, reservationCode: first.reservationCode ?? null }
    : null
}

export async function getPdf(
  invoiceNo: string,
  templateCode: string,
  uuid: string,
): Promise<Uint8Array | null> {
  const res = await post('InvoiceAPI/InvoiceUtilsWS/getInvoiceRepresentationFile', {
    json: { supplierTaxCode: SELLER_TAX, invoiceNo, templateCode, transactionUuid: uuid, fileType: 'PDF' },
  })
  const b = (res.data as { fileToBytes?: unknown } | null)?.fileToBytes
  // Tài liệu mô tả là mảng byte; JSON thực tế có thể là Base64. Xác nhận khi thử trên môi trường Viettel.
  if (typeof b === 'string') return Uint8Array.from(Buffer.from(b, 'base64'))
  if (Array.isArray(b)) return Uint8Array.from(b as number[])
  return null
}
