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

/** Đã chạy bao nhiêu phút (làm tròn lên như máy chủ tính bù giờ) và còn bao nhiêu phút theo gói (âm = quá giờ). */
export function progress(
  t: Pick<RunningTrip, 'startedAt' | 'durationMin'>,
  nowMs: number,
): { ran: number; left: number | null } {
  const s = t.startedAt ? Date.parse(t.startedAt) : Number.NaN
  if (Number.isNaN(s)) return { ran: 0, left: null }
  const ran = Math.max(0, Math.ceil((nowMs - s) / 60000))
  return { ran, left: t.durationMin ? t.durationMin - ran : null }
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
