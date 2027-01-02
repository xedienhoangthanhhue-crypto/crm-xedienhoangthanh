import { tripClock } from '@/shared/lib/trip-clock'
import type { Bank } from '@/shared/lib/viet-qr'

/** Luật hiển thị màn lái xe & hàng lượt. Thuần (không next/react/supabase). */

export type DriverState = 'nghi' | 'cho' | 'toi_luot' | 'dang_chay' | 'tam_nghi' | 'tan_ca'

export const STATE_LABEL: Record<DriverState, string> = {
  nghi: 'Sẵn sàng nhận khách',
  cho: 'Sẵn sàng nhận khách',
  toi_luot: 'Tới lượt',
  dang_chay: 'Đang chạy',
  tam_nghi: 'Tạm nghỉ',
  tan_ca: 'Đã tan ca',
}

export type DriverRow = {
  staffCode: string
  fullName: string
  team: string
  carCode: string | null
  state: DriverState
  queuedAt: string | null
  assignedAt: string | null
  orderCode: string | null
  trips: number
  /** Thông báo từ hệ thống (vd đơn bị hủy lúc đang ra đón); rỗng = không có. */
  notice: string
}

/** Đơn của lái xe đang làm. SĐT khách KHÔNG nằm ở đây; chỉ lấy qua nút Xem SĐT (AGENTS 13). */
export type MyOrder = {
  code: string
  status: string
  guests: number
  vehicles: number
  pickup: string
  startedAt: string | null
  routeName: string
  durationMin: number | null
  photos: string
}

export type DriverHome = {
  myCode: string
  me: DriverRow | null
  rows: DriverRow[]
  cars: string[]
  order: MyOrder | null
  waiting: number
  /** Điểm trả khách có sẵn (cài đặt). */
  places: string[]
  serverNow: string
}

/** Một xe trong ô chọn xe (0141): đủ xe đang dùng, không chỉ xe trống. */
export type CarChoice = {
  code: string
  mine: boolean
  /** Tên lái xe khác đang giữ; rỗng = không ai giữ */
  holder: string
  /** Đang chở khách */
  busy: boolean
  repair: boolean
}

/** Xếp xe thành từng nhóm cho dễ tìm. canSwap = đang giữ xe nên được đổi chéo với người khác. */
export function carGroups(cars: readonly CarChoice[], canSwap: boolean) {
  const held = (c: CarChoice) => c.holder !== '' && !c.mine
  return [
    { label: 'Xe trống', can: true, cars: cars.filter((c) => !c.busy && !c.repair && !held(c)) },
    {
      label: canSwap ? 'Người khác đang giữ (chọn là đổi xe cho nhau)' : 'Người khác đang giữ',
      can: canSwap,
      cars: cars.filter((c) => !c.busy && !c.repair && held(c)),
    },
    { label: 'Đang chở khách', can: false, cars: cars.filter((c) => c.busy && !c.repair) },
    { label: 'Đang bảo trì', can: false, cars: cars.filter((c) => c.repair) },
  ].filter((g) => g.cars.length > 0)
}

export const SWAP_REASONS = ['Xe hỏng', 'Hết pin', 'Đổi theo điều hành', 'Khác'] as const

/** Tới lượt quá 3 phút chưa đón → tô vàng cho tổ trưởng/quầy (legacy DQ_LATE_MIN). */
export const LATE_MINUTES = 3

/** Hàng chờ theo giờ xếp hàng (giờ máy chủ). */
export function queueOf(rows: readonly DriverRow[]): DriverRow[] {
  return rows
    .filter((r) => r.state === 'cho')
    .sort((a, b) => Date.parse(a.queuedAt ?? '') - Date.parse(b.queuedAt ?? ''))
}

export type QueueSpot = {
  position: number
  total: number
  ahead: DriverRow | null
  behind: DriverRow | null
}

/** Vị trí của mình + người đứng trên (đi trước) / dưới (đi sau). Không trong hàng → null. */
export function queueSpot(queue: readonly DriverRow[], myCode: string): QueueSpot | null {
  const i = queue.findIndex((r) => r.staffCode === myCode)
  if (i < 0) return null
  return { position: i + 1, total: queue.length, ahead: queue[i - 1] ?? null, behind: queue[i + 1] ?? null }
}

export function minutesSince(iso: string | null, nowMs: number): number | null {
  if (!iso) return null
  const t = Date.parse(iso)
  return Number.isNaN(t) ? null : Math.floor((nowMs - t) / 60000)
}

export function isLate(row: DriverRow, nowMs: number): boolean {
  if (row.state !== 'toi_luot') return false
  const m = minutesSince(row.assignedAt, nowMs)
  return m !== null && m >= LATE_MINUTES
}

const pad2 = (n: number) => String(n).padStart(2, '0')

/** Số giây còn lại của gói (âm = quá giờ). Gói không có thời lượng → null. */
export function secondsLeft(order: MyOrder, nowMs: number): number | null {
  return tripClock(order.startedAt, order.durationMin, nowMs).leftSec
}

/** Đồng hồ phút:giây, vd "Còn 59:45", "Quá 5:01". */
export function countdownText(leftSec: number): string {
  const s = Math.abs(leftSec)
  return `${leftSec >= 0 ? 'Còn' : 'Quá'} ${Math.floor(s / 60)}:${pad2(s % 60)}`
}

/** Số phút trễ dùng để tính tiền: lẻ giây tính tròn phút, đúng như máy chủ. Chưa quá giờ → 0. */
export function lateMinutes(leftSec: number): number {
  return leftSec < 0 ? Math.ceil(-leftSec / 60) : 0
}

const TZ = 'Asia/Ho_Chi_Minh'

function vnParts(d: Date) {
  const p = Object.fromEntries(
    new Intl.DateTimeFormat('en-GB', {
      timeZone: TZ,
      year: 'numeric',
      month: '2-digit',
      day: '2-digit',
      hour: '2-digit',
      minute: '2-digit',
      second: '2-digit',
      hourCycle: 'h23',
    })
      .formatToParts(d)
      .map((x) => [x.type, x.value]),
  )
  return { y: p.year, mo: p.month, d: p.day, h: p.hour, mi: p.minute, s: p.second }
}

/** Đường dẫn ảnh trả khách: `yyyy-mm-dd/<đơn>_<lái xe>_HHMMSS.jpg` (máy chủ kiểm có mã lái xe trong tên). */
export function photoPath(orderCode: string, staffCode: string, now: Date): string {
  const p = vnParts(now)
  return `${p.y}-${p.mo}-${p.d}/${orderCode}_${staffCode}_${p.h}${p.mi}${p.s}.jpg`
}

/** Dòng chữ đóng dấu lên ảnh: "mã đơn · lái xe · xe · ngày giờ". */
export function photoStamp(orderCode: string, staffCode: string, carCode: string, now: Date): string {
  const p = vnParts(now)
  return `${orderCode} · ${staffCode} · xe ${carCode} · ${p.d}/${p.mo}/${p.y} ${p.h}:${p.mi}:${p.s}`
}

export function clockText(now: Date): string {
  const p = vnParts(now)
  return `${p.d}/${p.mo}/${p.y} · ${p.h}:${p.mi}:${p.s}`
}

/** Cạnh dài tối đa của ảnh sau khi nén (chủ cho ảnh rõ hơn 01/01/2027; trước đó 1280 px, chất lượng 0.7). Kho ảnh nhận tối đa 3 MB. */
export const PHOTO_MAX_EDGE = 1600
export const PHOTO_QUALITY = 0.8
export function scaleToFit(
  w: number,
  h: number,
  maxEdge = PHOTO_MAX_EDGE,
): { width: number; height: number } {
  const k = Math.min(1, maxEdge / Math.max(w, h))
  return { width: Math.round(w * k), height: Math.round(h * k) }
}

export { pad2 }

/** Ngày hôm nay theo giờ Việt Nam (yyyy-mm-dd) — dùng lọc realtime `driver_status.day`. */
export function vnDay(now: Date): string {
  const p = vnParts(now)
  return `${p.y}-${p.mo}-${p.d}`
}

export type EventKind = 'kiem_xe' | 'doi_xe' | 'lam_thay' | 'doc_duong'
export type DriverEvent = {
  id: number
  at: string
  staffCode: string
  fullName: string
  kind: EventKind
  carCode: string
  ok: boolean | null
  data: Record<string, unknown>
  status: string | null
  orderCode: string
  handledBy: string
}
export type RoadRoute = { code: string; name: string; price: number }

export const EVENT_LABEL: Record<EventKind, string> = {
  kiem_xe: 'Kiểm xe',
  doi_xe: 'Đổi xe',
  lam_thay: 'Làm thay ca',
  doc_duong: 'Khách dọc đường',
}
export const EVENT_STATUS_LABEL: Record<string, string> = {
  cho_xac_nhan: 'Chờ xác nhận',
  da_xac_nhan: 'Đã xác nhận',
  da_duyet: 'Đã tạo vé',
  cho_duyet: 'Chờ duyệt',
  tu_choi: 'Từ chối',
}

/** Dòng mô tả ngắn của một mục nhật ký. */
export function describeEvent(e: DriverEvent): string {
  const d = e.data
  switch (e.kind) {
    case 'kiem_xe':
      return e.ok === false
        ? `Báo hỏng xe ${e.carCode}: ${String(d.loi ?? '')}`
        : d.battery == null
          ? `Nhận xe ${e.carCode}`
          : `Nhận xe ${e.carCode} · pin ${String(d.battery)}%`
    case 'doi_xe':
      return `Đổi ${String(d.tu_xe ?? '?')} → ${e.carCode}${d.giua_chuyen ? ' giữa chuyến' : ''}${d.doi_voi ? ` với ${String(d.doi_voi)}` : ''} · ${String(d.ly_do ?? '')}`
    case 'lam_thay':
      return `Làm thay ca cho ${String(d.ten ?? d.thay_cho ?? '')}`
    case 'doc_duong':
      return `${String(d.guests ?? '?')} khách dọc đường · đơn ${e.orderCode}`
  }
}

export type OvertimeDue = {
  rows: { code: string; routeName: string; minutes: number; amount: number; pendingApproval: boolean }[]
  /** Tài khoản công ty; null = chưa cài, không hiện QR. */
  bank: Bank | null
}

/** Khách đang chờ xe (mỗi vé một xe). SĐT luôn che: lái xe không xem được số đủ của khách đang chờ (chủ chốt 10/12/2026). */
export type WaitingTicket = {
  code: string
  customer: string
  guests: number
  routeName: string
  pickup: string
  createdAt: string
  phone: string
  groupSeq: number | null
  groupSize: number | null
  groupId: string | null
}

/** Chờ quá ngần này phút thì báo đỏ (chủ giữ cảnh báo 10/12/2026). */
export const WAIT_ALERT_MIN = 10

export function waitedMinutes(createdAt: string, nowMs: number): number {
  return Math.max(0, Math.floor((nowMs - Date.parse(createdAt)) / 60000))
}
