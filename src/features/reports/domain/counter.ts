/** Báo cáo quầy vé: tiền, số xe, từng gói, từng đơn. Thuần (AGENTS 3). Mọi số do máy chủ tính. */
import { formatDate } from '@/shared/lib/format-datetime'
import { buildXlsx, ST, type XCell, type XSheet } from './xlsx'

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

const S = (v: string, s: number = ST.text): XCell => ({ t: 's', v, s })
const N = (v: number, s: number = ST.int): XCell => ({ t: 'n', v, s })
const D = (v: string, s: number = ST.datetime): XCell => ({ t: 'd', v: v || null, s })

/** Trang "Tổng hợp": tiêu đề, chỉ số chính, các bảng theo gói / thanh toán / quầy / nguồn. */
function summarySheet(r: CounterReport): XSheet {
  const s = r.summary
  const rows: XCell[][] = []
  const merges: string[] = []
  const heights: Record<number, number> = {}
  const push = (row: XCell[]) => rows.push(row)
  push([
    S('BÁO CÁO QUẦY VÉ · XE ĐIỆN HOÀNG THÀNH HUẾ', ST.title),
    S('', ST.title),
    S('', ST.title),
    S('', ST.title),
    S('', ST.title),
  ])
  merges.push('A1:E1')
  heights[1] = 32
  push([S(`Kỳ báo cáo: ${formatDate(r.from)} → ${formatDate(r.to)}`, ST.subtitle)])
  push([])
  push([
    S('CHỈ SỐ CHÍNH', ST.section),
    S('', ST.section),
    S('', ST.section),
    S('', ST.section),
    S('', ST.section),
  ])
  push([S('Chỉ số', ST.header), S('Giá trị', ST.header)])
  const kv = (label: string, v: number, money = false, bold = false) =>
    push([S(label, bold ? ST.label : ST.text), N(v, money ? (bold ? ST.moneyBold : ST.money) : ST.int)])
  kv('Số đơn (không tính đơn hủy)', s.orders)
  kv('Số khách', s.guests)
  kv('Số xe đi', s.cars, false, true)
  kv('Tổng tiền vé (đ)', s.amount, true, true)
  kv('   Tiền mặt (đ)', s.cash, true)
  kv('   Chuyển khoản (đ)', s.transfer, true)
  kv('Tiền bù giờ (đ)', s.overtimeAmount, true)
  kv('Đơn hoàn tất', s.done)
  kv('Đơn đang chạy', s.running)
  kv('Đơn chờ điều xe', s.waiting)
  kv('Đơn hủy', s.cancelled)
  kv('Tiền đơn hủy, hoàn lại khách (đ)', s.cancelledAmount, true)
  const group = (title: string, items: CounterGroup[], extra: boolean) => {
    push([])
    push([
      S(title.toUpperCase(), ST.section),
      S('', ST.section),
      S('', ST.section),
      S('', ST.section),
      S('', ST.section),
    ])
    push(
      extra
        ? [
            S('Tên', ST.header),
            S('Số đơn', ST.header),
            S('Số khách', ST.header),
            S('Số xe', ST.header),
            S('Tiền (đ)', ST.header),
          ]
        : [
            S('Tên', ST.header),
            S('Số đơn', ST.header),
            S('', ST.header),
            S('', ST.header),
            S('Tiền (đ)', ST.header),
          ],
    )
    if (items.length === 0) push([S('Chưa có số liệu')])
    for (const x of items)
      push([
        S(x.name),
        N(x.orders),
        extra ? N(x.guests ?? 0) : null,
        extra ? N(x.cars ?? 0) : null,
        N(x.amount, ST.money),
      ])
    if (items.length > 0)
      push([
        S('Cộng', ST.totalText),
        N(
          items.reduce((a, x) => a + x.orders, 0),
          ST.totalInt,
        ),
        extra
          ? N(
              items.reduce((a, x) => a + (x.guests ?? 0), 0),
              ST.totalInt,
            )
          : S('', ST.totalText),
        extra
          ? N(
              items.reduce((a, x) => a + (x.cars ?? 0), 0),
              ST.totalInt,
            )
          : S('', ST.totalText),
        N(
          items.reduce((a, x) => a + x.amount, 0),
          ST.totalMoney,
        ),
      ])
  }
  group('Từng gói', r.routes, true)
  group('Theo cách thanh toán', r.payments, false)
  group('Theo quầy', r.counters, true)
  group('Theo nguồn khách', r.sources, true)
  return { name: 'Tổng hợp', rows, widths: [40, 14, 14, 14, 20], merges, heights }
}

const DETAIL_HEAD = [
  ['Mã đơn', 20],
  ['Giờ bán', 17],
  ['Quầy', 20],
  ['Người bán', 18],
  ['Gói', 26],
  ['Số khách', 10],
  ['Số xe', 8],
  ['Tiền (đ)', 14],
  ['Thanh toán', 18],
  ['Trạng thái', 14],
  ['Nguồn', 16],
  ['CTV', 18],
  ['Tên khách', 20],
  ['SĐT (che)', 14],
  ['Xe', 12],
  ['Lái xe', 18],
  ['Giờ đón', 17],
  ['Giờ trả', 17],
  ['Phút quá giờ', 11],
  ['Tiền bù giờ (đ)', 14],
  ['Đã đối soát', 11],
  ['Ghi chú', 30],
] as const

/** Trang "Chi tiết đơn": mỗi đơn một dòng, tiêu đề cố định, có bộ lọc; đơn hủy tô nền hồng. */
function detailSheet(r: CounterReport): XSheet {
  const rows: XCell[][] = [DETAIL_HEAD.map(([h]) => S(h, ST.header))]
  for (const o of r.rows) {
    const bad = o.status === 'Hủy'
    const t = bad ? ST.badText : ST.text
    const n = bad ? ST.badInt : ST.int
    const m = bad ? ST.badMoney : ST.money
    rows.push([
      S(o.code, t),
      D(o.createdAt, bad ? ST.badDatetime : ST.datetime),
      S(o.counter, t),
      S(o.seller, t),
      S(o.route, t),
      N(o.guests, n),
      N(o.cars, n),
      N(o.amount, m),
      S(o.payment, t),
      S(o.status, t),
      S(o.source, t),
      S(o.ctv, t),
      S(o.customer, t),
      S(o.phone, t),
      S(o.vehicles, t),
      S(o.drivers, t),
      D(o.startedAt, bad ? ST.badDatetime : ST.datetime),
      D(o.endedAt, bad ? ST.badDatetime : ST.datetime),
      N(o.overtimeMin, n),
      N(o.overtimeAmount, m),
      S(o.reconciled ? 'Có' : 'Chưa', t),
      S(o.note, t),
    ])
  }
  const last = `V${Math.max(rows.length, 1)}`
  return {
    name: 'Chi tiết đơn',
    rows,
    widths: DETAIL_HEAD.map(([, w]) => w),
    freezeRows: 1,
    autoFilter: `A1:${last}`,
    heights: { 1: 30 },
  }
}

/** Nội dung file Excel (.xlsx) báo cáo quầy vé: trang Tổng hợp + trang Chi tiết đơn. */
export function counterXlsx(r: CounterReport, now: Date = new Date()): Uint8Array {
  return buildXlsx([summarySheet(r), detailSheet(r)], now)
}
