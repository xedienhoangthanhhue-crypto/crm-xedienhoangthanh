import type { Bank } from './receipt'

export type RouteOption = { code: string; name: string; price: number; durationMin: number | null }
export type RunningOrder = {
  code: string
  routeName: string
  durationMin: number | null
  guests: number
  vehicleCodes: string
  startedAt: string | null
  paid: boolean
  paymentMethod: string
  /** Tên lái xe chạy vé (theo ngày hôm nay); rỗng nếu chưa biết */
  driverNames: string
}
export type WaitingOrder = {
  code: string
  customerName: string
  vehicles: number
  createdAt: string
  driverCodes: string
  /** Tên lái xe đã giao (rỗng nếu chưa giao) */
  driverNames: string
}
/** Vé đã lưu nhưng quầy chưa xác nhận "đã in" (0118) */
export type UnprintedTicket = {
  code: string
  createdAt: string
  routeName: string
  guests: number
  status: string
}
export type CtvOption = { code: string; name: string }

export type QuickSaleData = {
  routes: RouteOption[]
  running: RunningOrder[]
  waiting: WaitingOrder[]
  readyCars: number
  queueSize: number
  /** Giờ máy chủ lúc tải trang — client đếm tiếp từ đây (tránh lệch khi hydrate). */
  nowMs: number
  ctvs: CtvOption[]
  bank: Bank | null
  unprinted: UnprintedTicket[]
}
