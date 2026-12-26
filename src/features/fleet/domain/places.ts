import { type ArrivedCar, type CarWhere, silentText } from '@/shared/lib/car-where'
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
    // sân xe giữa nhà mái nâu và mái xanh, chủ chỉ trên ảnh vệ tinh 26/12/2026 (điểm cũ lệch 93 m)
    lat: 16.468472,
    lng: 107.577792,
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

/**
 * Xe đang ở đâu so với bãi, theo vị trí GPS cuối cùng (không trả toạ độ).
 * Xe đỗ ở bãi hay tắt máy, tín hiệu thưa: vị trí cuối ở bãi vẫn tính là ở bãi.
 */
export function carWhere(g: GpsCar, nowMs: number): CarWhere {
  const meters = Math.round(metersBetween(g, HOME))
  const base = { code: cleanVehicleCode(g.code), at: g.at, meters }
  const p = parkedAt(g, PLACES)
  if (p) {
    return p.id === HOME.id
      ? { ...base, kind: 'home', text: `Đã về ${HOME.short}` }
      : { ...base, kind: 'place', text: `Đang ở ${p.short} (cách Thái Hòa ${distanceText(meters)})` }
  }
  if (nowMs - g.at > CAR_LOST_MS)
    return {
      ...base,
      kind: 'lost',
      text: `${silentText(g.at, nowMs)}, lúc đó cách bãi ${distanceText(meters)}`,
    }
  const moving = g.speed > 3 ? `đang chạy ${Math.round(g.speed)}\u00a0km/h` : 'đang đứng yên'
  return { ...base, kind: 'away', text: `Còn cách bãi ${distanceText(meters)} · ${moving}` }
}

/** Trả khách ngay gần bãi thì chờ thêm 1 phút mới coi là đã về. Máy chủ kiểm lại đúng mốc này (RPC `cars_arrived_by_gps`). */
const ARRIVE_AFTER_MS = 60_000

/** Xe đang về (`sinceMs` = lúc trả khách) mà GPS sau đó thấy đứng ở bãi Thái Hòa. */
export function arrivedCars(
  returning: readonly { code: string; sinceMs: number }[],
  cars: readonly CarWhere[],
): ArrivedCar[] {
  const since = new Map(returning.map((r) => [r.code, r.sinceMs]))
  return cars
    .filter((c) => c.kind === 'home' && c.at >= (since.get(c.code) ?? Number.NaN) + ARRIVE_AFTER_MS)
    .map((c) => ({ code: c.code, at: c.at }))
}
