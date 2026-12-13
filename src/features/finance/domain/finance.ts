/** Luật hiển thị Đối soát & phiếu chi. Thuần (AGENTS 3). Số tiền thật do máy chủ tính; ở đây chỉ lọc / xem trước. */

import type { ShiftPreview } from './shift'

export const CATEGORIES = ['Sửa chữa xe', 'Sạc điện', 'Văn phòng phẩm', 'Ăn uống', 'Khác'] as const
export const EXPENSE_METHODS = ['Tiền mặt', 'Chuyển khoản'] as const
export const COUNTERS = ['Sau Điện Thái Hòa', 'Cửa Hiển Nhơn'] as const

export type Totals = {
  revenue: number
  reconciled: number
  pending: number
  expenses: number
  commission: number
  gross: number
  margin: number | null
}

export type TxOrder = {
  code: string
  createdAt: string
  routeName: string
  amount: number
  overtime: number
  method: string
  paid: boolean
  status: string
  reconciled: boolean
  /** Đơn do chính người đang xem bán (quầy chỉ đối soát đơn của mình) */
  mine: boolean
  source: string
  ctv: string
  counter: string
  commission: number
  waivePending: boolean
  /** Có tiền bù giờ lái xe chưa nộp. */
  otPending: boolean
}

export type ExpenseItem = { name: string; qty: number; unit: string; price: number }

export type ExpenseRow = {
  code: string
  at: string
  title: string
  category: string
  receiver: string
  receiverPhone: string
  car: string
  method: string
  items: ExpenseItem[]
  total: number
  note: string
  by: string
}

export type RefundRow = {
  id: number
  order: string
  at: string
  amount: number
  reason: string
  settled: boolean
  settledMethod: string
  settledAt: string | null
  orderMethod: string
  counter: string
}

export type ClosingRow = {
  id: number
  counter: string
  expectedCash: number
  countedCash: number
  expectedTransfer: number
  countedTransfer: number
  orders: number
  note: string
  at: string
  by: string
  reopened: boolean
  reopenReason: string
}

export type OvertimeRow = {
  code: string
  endedAt: string
  minutes: number
  amount: number
  /** Rỗng = lái xe chưa bấm thu. */
  method: string
  drivers: string
  pendingApproval: boolean
}

export type FinanceDay = {
  day: string
  totals: Totals
  orders: TxOrder[]
  expenses: ExpenseRow[]
  refunds: RefundRow[]
  closings: ClosingRow[]
  blockers: { wavePending: number; roadCash: number; running: number }
  /** Số theo máy của từng quầy (chốt ca). null = không tải được. */
  shift: ShiftPreview | null
  /** Bù giờ lái xe thu chưa nộp, mọi ngày. */
  overtimePending: OvertimeRow[]
}

export const METHOD_FILTERS = [
  { value: 'ALL', label: 'Tất cả cách trả' },
  { value: 'cash', label: 'Tiền mặt (gồm lái xe thu)' },
  { value: 'transfer', label: 'Chuyển khoản' },
  { value: 'wallet', label: 'Ví' },
] as const
export const STATE_FILTERS = [
  { value: 'ALL', label: 'Tất cả trạng thái' },
  { value: 'pending', label: 'Chờ đối soát' },
  { value: 'done', label: 'Đã đối soát' },
] as const

export function methodGroup(method: string): 'cash' | 'transfer' | 'wallet' {
  if (method.startsWith('Tiền mặt')) return 'cash'
  if (method.startsWith('Chuyển khoản')) return 'transfer'
  return 'wallet'
}

/** Đơn đủ điều kiện "Xác nhận khớp": đã thu + chưa hủy + không chờ duyệt miễn (máy chủ kiểm lại). */
export const canReconcile = (o: TxOrder): boolean =>
  o.paid && o.status !== 'Hủy' && !o.waivePending && !o.otPending && !o.reconciled

export function matchRow(o: TxOrder, method: string, state: string): boolean {
  if (method !== 'ALL' && methodGroup(o.method) !== method) return false
  if (state === 'pending') return o.status !== 'Hủy' && !o.reconciled
  if (state === 'done') return o.reconciled
  return true
}

/** Lý do một đơn chưa đối soát được (hiện trên dòng). */
export function blockReason(o: TxOrder): string {
  if (o.reconciled) return ''
  if (o.status === 'Hủy') return 'Đã hủy'
  if (!o.paid) return 'Chưa thu tiền'
  if (o.waivePending) return 'Chờ duyệt miễn bù giờ'
  if (o.otPending) return 'Lái xe chưa nộp bù giờ'
  return ''
}

export const lineTotal = (i: { qty: number; price: number }): number =>
  Math.round(Math.max(0, i.qty) * Math.max(0, i.price))
/** Tạm tính phiếu chi (máy chủ cộng lại khi lưu). */
export const itemsTotal = (items: { qty: number; price: number }[]): number =>
  items.reduce((s, i) => s + lineTotal(i), 0)

export type DraftItem = { name: string; qty: string; unit: string; price: string }
export const toNumber = (s: string): number => {
  const n = Number(s.replace(/\./g, '').replace(',', '.'))
  return Number.isFinite(n) && n >= 0 ? n : 0
}
/** Số lượng (có thể thập phân): dấu chấm hoặc phẩy đều là dấu thập phân, KHÔNG phải dấu nghìn (QA-005: "1.5" không thành 15). */
export const toQty = (s: string): number => {
  const n = Number(s.trim().replace(',', '.'))
  return Number.isFinite(n) && n >= 0 ? n : 0
}
