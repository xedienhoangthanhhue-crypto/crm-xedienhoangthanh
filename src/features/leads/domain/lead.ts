export type LeadStatus = 'moi' | 'da_mua' | 'huy' | 'het_han'

/** Khách CTV của chính mình (SĐT đầy đủ — chỉ CTV chủ lead thấy). */
export type MyLead = {
  id: string
  createdAt: string
  customerName: string
  phone: string
  guests: number
  routeCode: string
  routeName: string
  note: string
  status: LeadStatus
  orderCode: string
  vehicles: number | null
}

/** Kết quả tra 3 số cuối cho quầy: SĐT đã che (AGENTS 13, 30 — không gửi ngược lên server). */
export type LeadMatch = {
  id: string
  createdAt: string
  customerName: string
  phoneMasked: string
  guests: number
  routeCode: string
  routeName: string
  ctvCode: string
  ctvName: string
}

export type LeadRoute = { code: string; name: string; price: number }

export const STATUS_LABEL: Record<LeadStatus, string> = {
  moi: 'Chưa tới quầy',
  da_mua: 'Đã mua vé',
  huy: 'Hủy',
  het_han: 'Hết hạn',
}

export const DEFAULT_LEAD_GUESTS = 2

export function isLast3(value: string): boolean {
  return /^\d{3}$/.test(value)
}

/** Chỉ giữ 3 chữ số cuối người dùng gõ (bỏ ký tự khác). */
export function cleanLast3(value: string): string {
  return value.replace(/\D/g, '').slice(0, 3)
}

/** Dòng mô tả trên thẻ khách CTV ở quầy: "Đã đặt ngoài kia · Anh Nam · 4 khách · 60 phút · CTV Linh · 08:15". */
export function describeMatch(m: LeadMatch, time: string): string {
  return [
    'Đã đặt ngoài kia',
    m.customerName || 'Khách',
    `${m.guests} khách`,
    m.routeName,
    `CTV ${m.ctvName || m.ctvCode}`,
    time,
  ]
    .filter(Boolean)
    .join(' · ')
}

export type CtvNotification = {
  id: string
  kind: 'toi_quay' | 'da_mua'
  message: string
  orderCode: string
  createdAt: string
  read: boolean
}

/** Một dòng trong bảng khách CTV hôm nay của quầy (SĐT đã che). */
export type BoardLead = LeadMatch & {
  /** SĐT đủ, chỉ có ở bảng quầy (chủ chốt 14/12/2026). */
  phone: string
  status: 'moi' | 'da_mua'
  orderCode: string
  note: string
  inWaitlist: boolean
}

/** Khách CTV còn bán thẳng được từ bảng quầy: chưa mua vé và chưa nằm trong hàng chờ (đã vào hàng chờ thì bán ở màn Hàng chờ). */
export function canSellDirect(l: Pick<BoardLead, 'status' | 'inWaitlist'>): boolean {
  return l.status === 'moi' && !l.inWaitlist
}
