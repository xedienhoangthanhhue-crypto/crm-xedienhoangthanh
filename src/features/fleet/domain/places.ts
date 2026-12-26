import { cleanVehicleCode, type GpsCar, metersBetween, parkedAt } from './fleet'

/**
 * Các bãi trên bản đồ. `dir`: ô danh sách xe của bãi nằm phía nào so với điểm bãi (quay lưng vào nhau để các ô
 * không chồng lên nhau). `short`: tên gọn dùng trong câu.
 */
export const PLACES = [
  {
    id: 'th',
    name: '🅿️ BÃI XE ĐIỆN THÁI HÒA',
    short: 'bãi Thái Hòa',
    lat: 16.4693,
    lng: 107.5777,
    dir: 'left',
  },
  {
    id: 'dv',
    name: '📍 BÃI XE DỊCH VỤ · điểm danh',
    short: 'bãi Dịch vụ',
    lat: 16.471338,
    lng: 107.581577,
    dir: 'right',
  },
  {
    id: 'tvk',
    name: '📍 BÃI XE TRẦN VĂN KỶ · điểm danh',
    short: 'bãi Trần Văn Kỷ',
    lat: 16.47569,
    lng: 107.571145,
    dir: 'top',
  },
  {
    id: 'bx',
    name: '🚏 BẾN XE NGUYỄN HOÀNG',
    short: 'bến xe Nguyễn Hoàng',
    lat: 16.466844,
    lng: 107.582626,
    dir: 'right',
  },
] as const

/** Bãi đón khách: xe về tới đây mới tính là "đã về bãi". */
const HOME = PLACES[0]

/** Xe ngoài bãi mà quá chừng này không có tín hiệu thì vị trí không còn đáng tin. */
const CAR_LOST_MS = 5 * 60_000

/** Dấu cách không xuống dòng giữa số và đơn vị. */
export const distanceText = (m: number): string =>
  m < 1000
    ? `${Math.max(10, Math.round(m / 10) * 10)}\u00a0m`
    : `${(m / 1000).toFixed(1).replace('.', ',')}\u00a0km`

export type GpsWhere = {
  /** home = đã về bãi đón khách · place = đang ở bãi khác · away = ngoài đường · lost = mất tín hiệu */
  kind: 'home' | 'place' | 'away' | 'lost'
  text: string
  /** Khoảng cách tới bãi đón khách (mét) */
  meters: number
}

/**
 * Xe đang ở đâu so với bãi, theo GPS. `sinceMs` = lúc trả khách: tín hiệu cũ hơn lúc đó thì chưa biết xe đã về chưa.
 * Xe đỗ ở bãi hay tắt máy, tín hiệu thưa: vị trí cuối ở bãi vẫn tính là ở bãi. Null = xe không có GPS.
 */
export function gpsWhere(g: GpsCar | undefined, sinceMs: number | null, nowMs: number): GpsWhere | null {
  if (!g) return null
  const meters = metersBetween(g, HOME)
  const silentMs = Math.max(0, nowMs - g.at)
  const mins = Math.round(silentMs / 60_000)
  const silent = `GPS mất tín hiệu ${mins < 60 ? `${mins} phút` : `${Math.round(mins / 60)} giờ`}`
  if (sinceMs !== null && g.at < sinceMs) return { kind: 'lost', meters, text: silent }
  const p = parkedAt(g, PLACES)
  if (p) {
    return p.id === HOME.id
      ? { kind: 'home', meters, text: `Đã về ${HOME.short}` }
      : { kind: 'place', meters, text: `Đang ở ${p.short} (cách Thái Hòa ${distanceText(meters)})` }
  }
  if (silentMs > CAR_LOST_MS)
    return { kind: 'lost', meters, text: `${silent}, lúc đó cách bãi ${distanceText(meters)}` }
  const moving = g.speed > 3 ? `đang chạy ${Math.round(g.speed)}\u00a0km/h` : 'đang đứng yên'
  return { kind: 'away', meters, text: `Còn cách bãi ${distanceText(meters)} · ${moving}` }
}

/** Tra xe GPS theo số xe. */
export const gpsByCode = (cars: readonly GpsCar[]): Map<string, GpsCar> =>
  new Map(cars.map((c) => [cleanVehicleCode(c.code), c]))
