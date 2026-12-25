import { z } from 'zod'
import { normalizePhone } from '@/shared/lib/phone'
import { isValidTax, MAX_GUESTS, PAYMENTS, SOURCES } from './domain/sale'
import type { OvertimeDone, OvertimeDue } from './domain/types'

const sourceValues = SOURCES.map((s) => s.value) as [string, ...string[]]

export const invoiceSchema = z.object({
  company: z.string().trim().min(1, 'Nhập tên công ty'),
  tax: z.string().refine(isValidTax, 'Mã số thuế phải đủ 10 số (hoặc 13 số cho chi nhánh), không có chữ'),
  address: z.string().trim().min(1, 'Nhập địa chỉ công ty'),
  phone: z.string().optional(),
  email: z
    .string()
    .trim()
    .max(120)
    .optional()
    .refine((v) => !v || /^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(v), 'Email nhận hóa đơn sai định dạng'),
})

/** Client chỉ gửi LỰA CHỌN (gói, số khách, cách trả). Không có trường tiền (AGENTS 16). */
export const sellSchema = z
  .object({
    requestId: z.string().uuid('Mã chống bấm đúp không hợp lệ, tải lại trang'),
    counter: z.enum(['Sau Điện Thái Hòa', 'Cửa Hiển Nhơn'], { message: 'Chọn quầy bán vé' }),
    guests: z.number().int().min(1, 'Số khách từ 1 đến 99').max(MAX_GUESTS, 'Số khách từ 1 đến 99'),
    routeCode: z.string().min(1, 'Chọn gói'),
    payment: z.enum(PAYMENTS, { message: 'Chọn cách thanh toán' }),
    source: z.enum(sourceValues, { message: 'Chọn nguồn khách' }),
    ctvCode: z.string().optional(),
    customerName: z.string().trim().max(120).optional(),
    phone: z.string().transform(normalizePhone).optional(),
    invoice: invoiceSchema.optional(),
    leadId: z.string().uuid().optional(),
    waitlistId: z.string().uuid().optional(),
  })
  .refine((v) => !v.phone || !!v.waitlistId || /^0\d{9,10}$/.test(v.phone), {
    message: 'Số điện thoại không đúng (10–11 số, bắt đầu bằng 0). Khách nước ngoài thì để trống',
    path: ['phone'],
  })
  .refine((v) => v.source !== 'CTV' || !!v.ctvCode, {
    message: 'Chọn CTV đã giới thiệu khách',
    path: ['ctvCode'],
  })

export type SellInput = z.input<typeof sellSchema>

export const sellResultSchema = z.object({
  code: z.string(),
  codes: z.array(z.string()).min(1),
  amount: z.number(),
  vehicles: z.number(),
  vehicle_codes: z.string(),
  driver_codes: z.string().optional(),
  status: z.string(),
  duplicate: z.boolean(),
})

export type SellResult = {
  code: string
  /** Mỗi xe một vé: đoàn nhiều xe có nhiều mã vé */
  codes: string[]
  amount: number
  vehicles: number
  vehicleCodes: string
  driverCodes: string
  status: string
  duplicate: boolean
  /** Chỉ có khi khách đề nghị hóa đơn. */
  invoice?: { status: 'da_phat_hanh' | 'cho' | 'loi' | 'bo_qua'; invoiceNo?: string; message?: string }
}

export const duplicateSchema = z.object({ phone: z.string().transform(normalizePhone) })

const dupRow = z.object({
  code: z.string(),
  status: z.string(),
  guests: z.number(),
  vehicles: z.number(),
  route_name: z.string().nullable(),
  created_at: z.string(),
})
export const dupRows = z.array(dupRow)

export type DuplicateOrder = {
  code: string
  status: string
  guests: number
  vehicles: number
  routeName: string
  createdAt: string
}

const otDueRows = z.array(
  z.object({
    code: z.string(),
    ended_at: z.string(),
    minutes: z.number(),
    billed_min: z.number(),
    amount: z.number(),
    cars: z.string(),
    drivers: z.string().nullable(),
    route_name: z.string().nullable(),
    company: z.string(),
    pending_approval: z.boolean(),
    today: z.boolean(),
  }),
)

/** Bù giờ chưa thu của các chuyến HÔM NAY (ngày cũ xử lý ở Đối soát). Không có quyền / lỗi → rỗng. */
export function mapOvertimeDue(raw: unknown): OvertimeDue[] {
  const p = otDueRows.safeParse(raw)
  if (!p.success) return []
  return p.data
    .filter((r) => r.today)
    .map((r) => ({
      code: r.code,
      endedAt: r.ended_at,
      minutes: r.minutes,
      billedMin: r.billed_min,
      amount: r.amount,
      cars: r.cars,
      drivers: r.drivers ?? '',
      routeName: r.route_name ?? '',
      company: r.company,
      pendingApproval: r.pending_approval,
    }))
}

const otDoneRows = z.array(
  z.object({
    code: z.string(),
    amount: z.number(),
    cars: z.string(),
    at: z.string(),
    today_trip: z.boolean(),
    can_invoice: z.boolean(),
    invoice_no: z.string(),
    in_ticket_invoice: z.boolean(),
  }),
)

export function mapOvertimeDone(raw: unknown): OvertimeDone[] {
  const p = otDoneRows.safeParse(raw)
  if (!p.success) return []
  return p.data.map((r) => ({
    code: r.code,
    amount: r.amount,
    cars: r.cars,
    at: r.at,
    todayTrip: r.today_trip,
    canInvoice: r.can_invoice,
    invoiceNo: r.invoice_no,
    inTicketInvoice: r.in_ticket_invoice,
  }))
}
