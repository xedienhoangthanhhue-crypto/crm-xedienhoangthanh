import { z } from 'zod'
import { optionalInvoiceEmail } from '@/shared/lib/invoice-email'
import { CATEGORIES, COUNTERS, EXPENSE_METHODS, type FinanceDay, type OvertimeRow } from './domain/finance'
import type { ShiftPreview } from './domain/shift'

const orderRow = z.object({
  code: z.string(),
  created_at: z.string(),
  route_name: z.string().nullable(),
  amount: z.number(),
  overtime: z.number(),
  method: z.string().nullable(),
  paid: z.boolean(),
  status: z.string(),
  reconciled: z.boolean(),
  mine: z.boolean().optional(),
  source: z.string().nullable(),
  ctv: z.string().nullable(),
  counter: z.string().nullable(),
  commission: z.number().nullable(),
  waive_pending: z.boolean().nullable(),
})
const item = z.object({ name: z.string(), qty: z.number(), unit: z.string().nullish(), price: z.number() })
const expenseRow = z.object({
  code: z.string(),
  at: z.string(),
  title: z.string(),
  category: z.string().nullable(),
  receiver: z.string(),
  receiver_phone: z.string().nullable(),
  car: z.string().nullable(),
  method: z.string(),
  items: z.array(item),
  total: z.number(),
  note: z.string().nullable(),
  by: z.string().nullable(),
})
const refundRow = z.object({
  id: z.number(),
  order: z.string(),
  at: z.string(),
  amount: z.number(),
  reason: z.string(),
  settled: z.boolean(),
  settled_method: z.string().nullable(),
  settled_at: z.string().nullable(),
  order_method: z.string().nullable(),
  counter: z.string().nullable(),
})
const closingRow = z.object({
  id: z.number(),
  counter: z.string(),
  expected_cash: z.number(),
  counted_cash: z.number(),
  expected_transfer: z.number(),
  counted_transfer: z.number(),
  orders: z.number(),
  note: z.string().nullable(),
  at: z.string(),
  by: z.string().nullable(),
  reopened: z.boolean(),
  reopen_reason: z.string().nullable(),
})
export const financePayload = z.object({
  day: z.string(),
  totals: z.object({
    revenue: z.number(),
    reconciled: z.number(),
    pending: z.number(),
    expenses: z.number(),
    commission: z.number(),
    gross: z.number(),
    margin: z.number().nullable(),
  }),
  orders: z.array(orderRow),
  expenses: z.array(expenseRow),
  refunds: z.array(refundRow),
  closings: z.array(closingRow),
  blockers: z.object({ waive_pending: z.number(), road_cash: z.number(), running: z.number() }),
})

const expected = z.object({
  counter: z.string(),
  orders: z.number(),
  cash_sales: z.number(),
  cash_orders: z.number(),
  cash_refund: z.number(),
  cash: z.number(),
  transfer_sales: z.number(),
  transfer_orders: z.number(),
  transfer_refund: z.number(),
  transfer: z.number(),
  overtime_cash: z.number().default(0),
  overtime_transfer: z.number().default(0),
})
const shiftPayload = z.object({ counters: z.array(expected), road_cash: z.number() })

export function mapShift(raw: unknown): ShiftPreview | null {
  const p = shiftPayload.safeParse(raw)
  if (!p.success) return null
  return {
    roadCash: p.data.road_cash,
    counters: p.data.counters.map((c) => ({
      counter: c.counter,
      orders: c.orders,
      cashSales: c.cash_sales,
      cashOrders: c.cash_orders,
      cashRefund: c.cash_refund,
      cash: c.cash,
      transferSales: c.transfer_sales,
      transferOrders: c.transfer_orders,
      transferRefund: c.transfer_refund,
      transfer: c.transfer,
      overtimeCash: c.overtime_cash,
      overtimeTransfer: c.overtime_transfer,
    })),
  }
}

const otRows = z.array(
  z.object({
    code: z.string(),
    ended_at: z.string(),
    minutes: z.number(),
    amount: z.number(),
    method: z.string().nullable(),
    drivers: z.string().nullable(),
    pending_approval: z.boolean(),
  }),
)
export function mapOvertime(raw: unknown): OvertimeRow[] {
  const p = otRows.safeParse(raw)
  if (!p.success) return []
  return p.data.map((r) => ({
    code: r.code,
    endedAt: r.ended_at,
    minutes: r.minutes,
    amount: r.amount,
    method: r.method ?? '',
    drivers: r.drivers ?? '',
    pendingApproval: r.pending_approval,
  }))
}
export const receiveOvertimeSchema = z.object({
  code: z.string().trim().min(3).max(40),
  method: z.enum(['Tiền mặt', 'Chuyển khoản QR']).optional(),
  /** Quầy thu (tính vào tiền chốt ca của quầy đó). Kế toán nhận trực tiếp thì để trống. */
  counter: z.enum(['Sau Điện Thái Hòa', 'Cửa Hiển Nhơn']).optional(),
  /** Khách cần hóa đơn: chỉ chuyển sang Viettel theo hóa đơn bù giờ, không lưu vào đơn. */
  email: optionalInvoiceEmail,
})

export function mapFinance(raw: unknown): FinanceDay | null {
  const p = financePayload.safeParse(raw)
  if (!p.success) return null
  const d = p.data
  return {
    day: d.day,
    totals: d.totals,
    orders: d.orders.map((o) => ({
      code: o.code,
      createdAt: o.created_at,
      routeName: o.route_name ?? '',
      amount: o.amount,
      overtime: o.overtime,
      method: o.method ?? '',
      paid: o.paid,
      status: o.status,
      reconciled: o.reconciled,
      mine: o.mine ?? true,
      source: o.source ?? '',
      ctv: o.ctv ?? '',
      counter: o.counter ?? '',
      commission: o.commission ?? 0,
      waivePending: o.waive_pending ?? false,
      otPending: false,
    })),
    expenses: d.expenses.map((e) => ({
      code: e.code,
      at: e.at,
      title: e.title,
      category: e.category ?? '',
      receiver: e.receiver,
      receiverPhone: e.receiver_phone ?? '',
      car: e.car ?? '',
      method: e.method,
      items: e.items.map((i) => ({ name: i.name, qty: i.qty, unit: i.unit ?? '', price: i.price })),
      total: e.total,
      note: e.note ?? '',
      by: e.by ?? '',
    })),
    refunds: d.refunds.map((r) => ({
      id: r.id,
      order: r.order,
      at: r.at,
      amount: r.amount,
      reason: r.reason,
      settled: r.settled,
      settledMethod: r.settled_method ?? '',
      settledAt: r.settled_at,
      orderMethod: r.order_method ?? '',
      counter: r.counter ?? '',
    })),
    closings: d.closings.map((c) => ({
      id: c.id,
      counter: c.counter,
      expectedCash: c.expected_cash,
      countedCash: c.counted_cash,
      expectedTransfer: c.expected_transfer,
      countedTransfer: c.counted_transfer,
      orders: c.orders,
      note: c.note ?? '',
      at: c.at,
      by: c.by ?? '',
      reopened: c.reopened,
      reopenReason: c.reopen_reason ?? '',
    })),
    blockers: {
      wavePending: d.blockers.waive_pending,
      roadCash: d.blockers.road_cash,
      running: d.blockers.running,
    },
    shift: null,
    overtimePending: [],
  }
}

const day = z.string().regex(/^\d{4}-\d{2}-\d{2}$/, 'Ngày không đúng')
export const orderCode = z.string().trim().min(3).max(40)
export const reconcileDaySchema = z.object({ day })
export const settleSchema = z.object({
  id: z.number().int().positive(),
  method: z.enum(['Tiền mặt', 'Chuyển khoản QR'], { message: 'Chọn cách hoàn tiền' }),
})
export const expenseSchema = z.object({
  code: z.string().trim().max(40).optional(),
  title: z.string().trim().min(2, 'Nhập nội dung chi').max(200),
  category: z.enum(CATEGORIES, { message: 'Chọn loại chi' }),
  receiver: z.string().trim().min(2, 'Phải ghi người nhận tiền').max(120),
  phone: z.string().trim().max(20),
  car: z.string().trim().max(20),
  method: z.enum(EXPENSE_METHODS, { message: 'Chọn cách chi' }),
  items: z
    .array(
      z.object({
        name: z.string().trim().min(1, 'Mỗi món cần có tên').max(120),
        qty: z.number().min(0, 'Số lượng không được âm').max(100000),
        unit: z.string().trim().max(20),
        price: z.number().min(0, 'Đơn giá không được âm').max(1_000_000_000),
      }),
    )
    .min(1, 'Phiếu chi cần ít nhất một món')
    .max(50),
  note: z.string().trim().max(300),
})
export const deleteExpenseSchema = z.object({
  code: z.string().trim().min(3).max(40),
  reason: z.string().trim().min(3, 'Xoá phiếu chi phải ghi lý do').max(300),
})
const money = z.number().int().min(0, 'Số tiền không được âm').max(2_000_000_000)
export const closeSchema = z.object({
  counter: z.enum(COUNTERS, { message: 'Chọn quầy cần chốt ca' }),
  day,
  cash: money,
  transfer: money,
  note: z.string().trim().max(300),
})
export const reopenSchema = z.object({
  id: z.number().int().positive(),
  reason: z.string().trim().min(3, 'Mở lại ca phải ghi lý do').max(300),
})
export { day as dayField }
