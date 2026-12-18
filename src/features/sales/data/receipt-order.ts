import 'server-only'
import { headers } from 'next/headers'
import { getTicketInvoice } from '@/features/einvoice/server'
import { createClient } from '@/lib/supabase/server'
import { qrPath } from '@/shared/lib/qr-path'
import type { Bank, ReceiptOrder } from '../domain/receipt'

type Row = {
  code: string
  created_at: string
  ended_at: string | null
  route_code: string
  customer_name: string | null
  guests: number
  vehicles_needed: number
  vehicle_codes: string | null
  amount: number
  overtime_min: number
  overtime_amount: number
  payment_method: string | null
  paid: boolean
  driver_codes: string | null
  created_by: number | null
  invoice_company: string | null
  invoice_tax_code: string | null
  invoice_address: string | null
  public_token: string
}

/** Dữ liệu vé: đọc từ máy chủ SAU khi đơn đã lưu (AGENTS 20). Người thu = NGƯỜI TẠO ĐƠN, không phải người đang xem. */
export async function getReceiptOrder(
  code: string,
): Promise<{ order: ReceiptOrder; bank: Bank | null } | null> {
  const supabase = await createClient()
  const { data } = await supabase
    .from('orders')
    .select(
      'code,created_at,ended_at,route_code,customer_name,guests,vehicles_needed,vehicle_codes,amount,overtime_min,overtime_amount,payment_method,paid,driver_codes,created_by,invoice_company,invoice_tax_code,invoice_address,public_token',
    )
    .eq('code', code)
    .maybeSingle()
  const o = data as Row | null
  if (!o) return null

  const [route, cashier, settings, phones, einvoice] = await Promise.all([
    supabase.from('routes').select('name,duration_min').eq('code', o.route_code).maybeSingle(),
    o.created_by == null
      ? Promise.resolve({ data: null })
      : supabase.from('staff').select('full_name').eq('id', o.created_by).maybeSingle(),
    supabase
      .from('app_settings')
      .select('key,value')
      .in('key', ['bank_code', 'bank_acc', 'bank_name', 'complaint_phone']),
    // Vé in đủ số (chủ chốt 09/12/2026); cột gốc không đọc thẳng được, RPC kiểm quyền + ghi nhật ký (AGENTS 13)
    supabase.rpc('order_receipt_phones', { p_code: o.code }),
    getTicketInvoice(o.code),
  ])
  const set = new Map(
    ((settings.data ?? []) as { key: string; value: string }[]).map((s) => [s.key, s.value]),
  )
  const contact = (phones.data ?? {}) as { phone?: string; invoice_phone?: string }
  const bankCode = set.get('bank_code') ?? ''
  const bankAcc = set.get('bank_acc') ?? ''
  const bank: Bank | null =
    bankCode && bankAcc ? { bankCode, bankAcc, bankName: set.get('bank_name') ?? '' } : null

  const origin = await trustedOrigin()
  const track = origin ? qrPath(`${origin}/ve/${o.public_token}`) : undefined
  const complaintPhone = set.get('complaint_phone') || undefined

  return {
    bank,
    order: {
      track,
      complaintPhone,
      code: o.code,
      createdAt: o.created_at,
      endedAt: o.ended_at,
      routeName: (route.data as { name: string } | null)?.name ?? o.route_code,
      durationMin: (route.data as { duration_min: number | null } | null)?.duration_min ?? null,
      customerName: o.customer_name ?? 'Khách lẻ',
      phone: contact.phone ?? '',
      guests: o.guests,
      vehicles: o.vehicles_needed,
      vehicleCodes: o.vehicle_codes ?? '',
      amount: o.amount,
      overtimeMin: o.overtime_min,
      overtimeAmount: o.overtime_amount,
      paymentMethod: o.payment_method ?? '',
      paid: o.paid,
      driverCodes: o.driver_codes ?? '',
      cashier: (cashier.data as { full_name: string } | null)?.full_name ?? '',
      ticketInvoice: einvoice?.invoiceNo
        ? {
            template: (einvoice.template ?? '').split('/')[0] ?? '',
            series: einvoice.series,
            no: stripSeries(einvoice.invoiceNo, einvoice.series),
            lookupCode: einvoice.lookupCode,
            vat: einvoice.vat,
          }
        : undefined,
      invoice: o.invoice_company
        ? {
            company: o.invoice_company,
            tax: o.invoice_tax_code ?? '',
            address: o.invoice_address ?? '',
            phone: contact.invoice_phone ?? '',
            no: einvoice ? stripSeries(einvoice.invoiceNo, einvoice.series) : '',
            series: einvoice?.series ?? '',
            lookupCode: einvoice?.lookupCode ?? '',
          }
        : null,
    },
  }
}

/** Viettel trả số kèm ký hiệu (C26GPA32132); trên vé chỉ in phần số (32132). */
function stripSeries(no: string, series: string): string {
  return series && no.startsWith(series) ? no.slice(series.length) : no
}

// Tên miền in trên QR vé lấy từ cấu hình, KHÔNG tin header do người gọi gửi (chống giả tên miền).
async function trustedOrigin(): Promise<string | null> {
  const fixed = process.env.APP_URL ?? process.env.NEXT_PUBLIC_SITE_URL
  const prod = process.env.VERCEL_PROJECT_PRODUCTION_URL
  const raw = fixed || (prod ? `https://${prod}` : '')
  if (raw) {
    try {
      return new URL(raw).origin
    } catch {
      return null
    }
  }
  // Chạy máy cá nhân: chỉ chấp nhận localhost
  const host = (await headers()).get('host') ?? ''
  return /^localhost(:\d+)?$/.test(host) ? `http://${host}` : null
}
