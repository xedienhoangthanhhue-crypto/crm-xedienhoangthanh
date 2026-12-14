/** Báo cáo quầy vé: tiền, số xe, từng gói, từng đơn. Thuần (AGENTS 3). Mọi số do máy chủ tính. */
import { formatDateTime } from '@/shared/lib/format-datetime'
import { csvCell } from './reports'

export type CounterSummary = {
  orders: number
  guests: number
  cars: number
  amount: number
  cash: number
  transfer: number
  overtimeAmount: number
  done: number
  running: number
  waiting: number
  cancelled: number
  cancelledAmount: number
}
export type CounterGroup = {
  name: string
  code?: string
  orders: number
  guests?: number
  cars?: number
  amount: number
}
export type CounterRow = {
  code: string
  createdAt: string
  counter: string
  seller: string
  route: string
  guests: number
  cars: number
  amount: number
  payment: string
  status: string
  source: string
  ctv: string
  customer: string
  phone: string
  vehicles: string
  drivers: string
  startedAt: string
  endedAt: string
  overtimeMin: number
  overtimeAmount: number
  reconciled: boolean
  note: string
}
export type CounterReport = {
  from: string
  to: string
  summary: CounterSummary
  routes: CounterGroup[]
  payments: CounterGroup[]
  counters: CounterGroup[]
  sources: CounterGroup[]
  rows: CounterRow[]
  rowsTotal: number
  rowsLimit: number
}

type Cell = string | number | null

/** Nội dung file CSV (mở bằng Excel, có BOM để đọc đúng tiếng Việt). */
export function counterCsv(r: CounterReport): string {
  const s = r.summary
  const group = (title: string, rows: CounterGroup[]): Cell[][] => [
    [],
    [title],
    ['Tên', 'Số đơn', 'Số khách', 'Số xe', 'Tiền (đ)'],
    ...rows.map((x) => [x.name, x.orders, x.guests ?? '', x.cars ?? '', x.amount]),
  ]
  const lines: Cell[][] = [
    [`Báo cáo quầy vé từ ${r.from} đến ${r.to}`],
    [],
    ['Chỉ số', 'Giá trị'],
    ['Số đơn (không tính đơn hủy)', s.orders],
    ['Số khách', s.guests],
    ['Số xe đi', s.cars],
    ['Tổng tiền vé (đ)', s.amount],
    ['  Tiền mặt (đ)', s.cash],
    ['  Chuyển khoản (đ)', s.transfer],
    ['Tiền bù giờ (đ)', s.overtimeAmount],
    ['Đơn hoàn tất', s.done],
    ['Đơn đang chạy', s.running],
    ['Đơn chờ điều xe', s.waiting],
    ['Đơn hủy', s.cancelled],
    ['Tiền đơn hủy (đ)', s.cancelledAmount],
    ...group('Theo gói', r.routes),
    ...group('Theo cách thanh toán', r.payments),
    ...group('Theo quầy', r.counters),
    ...group('Theo nguồn khách', r.sources),
    [],
    [`Chi tiết từng đơn (${r.rows.length}/${r.rowsTotal} đơn)`],
    [
      'Mã đơn',
      'Giờ bán',
      'Quầy',
      'Người bán',
      'Gói',
      'Số khách',
      'Số xe',
      'Tiền (đ)',
      'Thanh toán',
      'Trạng thái',
      'Nguồn',
      'CTV',
      'Tên khách',
      'SĐT (che)',
      'Xe',
      'Lái xe',
      'Giờ đón',
      'Giờ trả',
      'Phút quá giờ',
      'Tiền bù giờ (đ)',
      'Đã đối soát',
      'Ghi chú',
    ],
    ...r.rows.map((o) => [
      o.code,
      formatDateTime(o.createdAt),
      o.counter,
      o.seller,
      o.route,
      o.guests,
      o.cars,
      o.amount,
      o.payment,
      o.status,
      o.source,
      o.ctv,
      o.customer,
      o.phone,
      o.vehicles,
      o.drivers,
      formatDateTime(o.startedAt),
      formatDateTime(o.endedAt),
      o.overtimeMin,
      o.overtimeAmount,
      o.reconciled ? 'Có' : 'Chưa',
      o.note,
    ]),
  ]
  return `﻿${lines.map((l) => l.map(csvCell).join(',')).join('\r\n')}`
}
