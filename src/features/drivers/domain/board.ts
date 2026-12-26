import { tripClock } from '@/shared/lib/trip-clock'

/** Bảng giám sát chéo giữa lái xe (thuần, không SĐT / tiền / toạ độ). */
export type RunningTrip = {
  staffCode: string
  fullName: string
  team: string
  carCode: string
  routeName: string
  durationMin: number | null
  guests: number
  startedAt: string | null
  dropoffPlace: string | null
  returnMin: number | null
  /** Nhận chuyến bằng ảnh thư viện (không phải camera trực tiếp): tô màu khác để mọi người cùng biết. */
  viaGallery: boolean
}

export type DayTrip = {
  staffCode: string
  fullName: string
  carCode: string
  routeName: string
  guests: number
  startedAt: string | null
  dropoffAt: string | null
  dropoffPlace: string | null
  status: string
  viaGallery: boolean
}

export type DriverBoard = { now: string; me: string; running: RunningTrip[]; trips: DayTrip[] }

/** Đã chạy bao nhiêu phút và còn bao nhiêu phút theo gói (âm = quá giờ). */
export function progress(
  t: Pick<RunningTrip, 'startedAt' | 'durationMin'>,
  nowMs: number,
): { ran: number; left: number | null; leftSec: number | null } {
  return tripClock(t.startedAt, t.durationMin, nowMs)
}

/** Giờ xe dự kiến về bãi = giờ hết gói (hoặc bây giờ nếu đã quá) + thời gian đi từ điểm trả về bãi. Null nếu chưa biết điểm. */
export function expectedBackMs(t: RunningTrip, nowMs: number): number | null {
  if (t.returnMin === null) return null
  const { left } = progress(t, nowMs)
  const wait = left !== null && left > 0 ? left : 0
  return nowMs + (wait + t.returnMin) * 60000
}

export function tripMinutes(t: Pick<DayTrip, 'startedAt' | 'dropoffAt'>): number | null {
  if (!t.startedAt || !t.dropoffAt) return null
  const m = Math.round((Date.parse(t.dropoffAt) - Date.parse(t.startedAt)) / 60000)
  return Number.isNaN(m) || m < 0 ? null : m
}

export type LookupRow = {
  code: string
  createdAt: string
  status: string
  phoneMasked: string
  routeName: string
  guests: number
  cars: string
  drivers: string
  startedAt: string | null
  dropoffAt: string | null
  dropoffPlace: string
  counter: string
}

/** Xe vừa trả khách hiện ở mục "Xe về bãi" tối đa chừng này phút. */
const RETURN_SHOW_MIN = 60

/** Xe đã trả khách, chưa chở khách mới: mỗi xe lấy chuyến gần nhất, trả lâu nhất đứng trước. */
export function returningTrips(
  board: Pick<DriverBoard, 'running' | 'trips'>,
  nowMs: number,
): (DayTrip & { dropMs: number; ago: number })[] {
  const busy = new Set(board.running.map((r) => r.carCode))
  const last = new Map<string, DayTrip & { dropMs: number; ago: number }>()
  for (const t of board.trips) {
    if (t.status !== 'Hoàn tất' || !t.dropoffAt || busy.has(t.carCode)) continue
    const dropMs = Date.parse(t.dropoffAt)
    const ago = Math.max(0, Math.floor((nowMs - dropMs) / 60_000))
    if (Number.isNaN(dropMs) || ago > RETURN_SHOW_MIN) continue
    const cur = last.get(t.carCode)
    if (!cur || dropMs > cur.dropMs) last.set(t.carCode, { ...t, dropMs, ago })
  }
  return [...last.values()].sort((a, b) => a.dropMs - b.dropMs)
}
