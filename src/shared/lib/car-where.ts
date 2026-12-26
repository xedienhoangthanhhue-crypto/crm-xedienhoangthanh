/** Xe đang ở đâu so với bãi đón khách, theo GPS. Thuần; không chứa toạ độ nên dùng được cho cả màn lái xe. */
export type CarWhere = {
  code: string
  /** Lúc GPS báo vị trí này */
  at: number
  /** home = đã về bãi đón khách · place = đang ở bãi khác · away = ngoài đường · lost = mất tín hiệu */
  kind: 'home' | 'place' | 'away' | 'lost'
  text: string
  /** Khoảng cách tới bãi đón khách (mét) */
  meters: number
}
/** Xe vừa về tới bãi mà hệ thống chưa ghi; `at` = lúc GPS báo. */
export type ArrivedCar = { code: string; at: number }
export type CarWherePayload = { at: number; stale: boolean; cars: CarWhere[]; arrived?: ArrivedCar[] }

/** GPS coi là mất kết nối khi dữ liệu cũ quá 2 phút. */
export const GPS_LOST_MS = 120_000
export const gpsLost = (at: number, nowMs: number, stale: boolean): boolean =>
  stale || nowMs - at > GPS_LOST_MS

export function silentText(at: number, nowMs: number): string {
  const mins = Math.round(Math.max(0, nowMs - at) / 60_000)
  return `GPS mất tín hiệu ${mins < 60 ? `${mins} phút` : `${Math.round(mins / 60)} giờ`}`
}

/** `sinceMs` = lúc trả khách: tín hiệu có trước lúc đó thì chưa biết xe đã về chưa. Null = xe không có GPS. */
export function whereSince(w: CarWhere | undefined, sinceMs: number | null, nowMs: number): CarWhere | null {
  if (!w) return null
  return sinceMs !== null && w.at < sinceMs ? { ...w, kind: 'lost', text: silentText(w.at, nowMs) } : w
}
