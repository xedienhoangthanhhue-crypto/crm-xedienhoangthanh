import type { WaiveRequest } from '@/features/dispatch'
import type { OvertimeRate } from '@/shared/lib/overtime-rate'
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
/** Chuyến đã trả khách hôm nay, trễ giờ, chưa thu tiền bù giờ (0124) */
export type OvertimeDue = {
  code: string
  endedAt: string
  /** Số phút trễ thật */
  minutes: number
  /** Số phút tính tiền theo bảng giá */
  billedMin: number
  amount: number
  cars: string
  drivers: string
  routeName: string
  /** Tên công ty nếu vé có xuất hóa đơn công ty */
  company: string
  pendingApproval: boolean
}
/** Bù giờ đã thu hôm nay: in lại vé, thấy khoản nào chưa có hóa đơn */
export type OvertimeDone = {
  code: string
  amount: number
  cars: string
  at: string
  /** Chuyến chạy hôm nay; false = khoản của ngày cũ hôm nay mới ghi nhận (kế toán xử lý) */
  todayTrip: boolean
  /** Còn trong 12 giờ: quầy xuất được hóa đơn */
  canInvoice: boolean
  /** Rỗng = chưa có số hóa đơn */
  invoiceNo: string
  /** Hóa đơn vé đã gồm bù giờ nên không cần hóa đơn riêng */
  inTicketInvoice: boolean
}
/** Dữ liệu bù giờ hôm nay, dùng chung cho màn Bù giờ và khung ở Bán nhanh */
export type OvertimeData = Pick<
  QuickSaleData,
  'bank' | 'overtimeDue' | 'overtimeDone' | 'overtimeRates' | 'waiveRequests'
>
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
  overtimeDue: OvertimeDue[]
  overtimeDone: OvertimeDone[]
  /** Yêu cầu hủy bù giờ hôm nay và câu trả lời (0130) */
  waiveRequests: WaiveRequest[]
  overtimeRates: OvertimeRate[]
}
