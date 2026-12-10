/** Luật hiển thị Đội xe. Thuần (không next/react/supabase) — AGENTS 3. */

export const STATUSES = ['Sẵn sàng', 'Đang chạy', 'Đang sạc', 'Bảo trì', 'Ngừng'] as const
export type FleetStatus = (typeof STATUSES)[number]

/** Trạng thái chọn được khi thêm/sửa xe (Đang chạy do hệ thống; Ngừng qua nút Ngừng xe). */
export const EDITABLE_STATUSES = ['Sẵn sàng', 'Đang sạc', 'Bảo trì'] as const

export type FleetTrip = {
  code: string
  routeName: string
  guests: number
  startedAt: string | null
  durationMin: number | null
}

export type FleetCar = {
  code: string
  plate: string
  seats: number
  status: string
  battery: number | null
  location: string
  nextMaint: string
  note: string
  driver: string
  tripsToday: number
  trip: FleetTrip | null
}

/** Xe có GPS nhưng không có trong Đội xe → xám. */
export type MapTone = 'ready' | 'running' | 'soon' | 'over' | 'other'

/** Mã xe: bỏ khoảng trắng, in hoa — khớp `private.clean_vehicle_code` ở DB. */
export function cleanVehicleCode(s: string): string {
  return s.replace(/\s+/g, '').toUpperCase()
}

export const isValidVehicleCode = (c: string): boolean => /^[A-Z0-9._-]{1,20}$/.test(c)

export type BulkRow = { code: string; plate: string; seats: number }

/** Mỗi dòng: `mã, biển số, số chỗ` (phẩy / chấm phẩy / tab). Dòng trống hoặc mã sai bị bỏ; mã trùng trong danh sách chỉ lấy 1. */
export function parseBulk(text: string): { rows: BulkRow[]; invalid: number } {
  const seen = new Set<string>()
  const rows: BulkRow[] = []
  let invalid = 0
  for (const line of text.split(/\r?\n/)) {
    const parts = line.split(/[,;\t]/).map((p) => p.trim())
    const code = cleanVehicleCode(parts[0] ?? '')
    if (!code) continue
    if (!isValidVehicleCode(code)) {
      invalid++
      continue
    }
    if (seen.has(code)) continue
    seen.add(code)
    const seats = Number.parseInt(parts[2] ?? '', 10)
    rows.push({ code, plate: parts[1] ?? '', seats: seats >= 1 && seats <= 60 ? seats : 7 })
  }
  return { rows, invalid }
}

export const statusTone = (status: string): string =>
  status === 'Sẵn sàng'
    ? 'bg-emerald-100 text-emerald-800 border-emerald-300'
    : status === 'Đang chạy'
      ? 'bg-blue-100 text-blue-800 border-blue-300'
      : status === 'Đang sạc'
        ? 'bg-amber-100 text-amber-800 border-amber-300'
        : status === 'Ngừng'
          ? 'bg-slate-200 text-slate-700 border-slate-300'
          : 'bg-rose-100 text-rose-800 border-rose-300'

export const batteryColor = (b: number | null): string =>
  b === null ? 'bg-slate-300' : b >= 70 ? 'bg-emerald-500' : b >= 35 ? 'bg-amber-500' : 'bg-rose-500'

/** Số phút còn lại (âm = quá giờ) của chuyến đang chạy; null nếu gói không tính giờ. */
export function tripMinutesLeft(trip: FleetTrip | null, nowMs: number): number | null {
  if (!trip?.startedAt || !trip.durationMin) return null
  return trip.durationMin - Math.ceil((nowMs - Date.parse(trip.startedAt)) / 60000)
}

const SOON_MIN = 10

/** Màu ghim bản đồ: sẵn sàng xanh lá, đang chạy xanh dương, sắp về vàng, quá giờ đỏ, khác xám. */
export function mapTone(car: FleetCar | undefined, nowMs: number): MapTone {
  if (!car) return 'other'
  if (car.status === 'Sẵn sàng') return 'ready'
  if (car.status !== 'Đang chạy') return 'other'
  const left = tripMinutesLeft(car.trip, nowMs)
  if (left === null) return 'running'
  return left < 0 ? 'over' : left <= SOON_MIN ? 'soon' : 'running'
}

/** Chống công thức Excel: ô bắt đầu bằng = + - @ hoặc tab/CR được đặt dấu nháy trước. */
const csvCell = (v: string | number): string => {
  const raw = String(v)
  const safe = /^[=+\-@\t\r]/.test(raw) ? `'${raw}` : raw
  return `"${safe.replace(/"/g, '""')}"`
}

/** CSV xuất danh sách xe (UTF-8 có BOM để Excel đọc tiếng Việt). */
export function fleetCsv(cars: FleetCar[]): string {
  const head = ['So hieu', 'Bien so', 'So cho', 'Tai xe', 'Trang thai', 'Ghi chu']
  const lines = [head, ...cars.map((c) => [c.code, c.plate, c.seats, c.driver, c.status, c.note])]
  return `﻿${lines.map((r) => r.map(csvCell).join(',')).join('\r\n')}`
}

export type GpsCar = {
  code: string
  plate: string
  lat: number
  lng: number
  speed: number
  status: string
  statusSec: number
  dayKm: number
  at: number
}

export type GpsPayload = {
  at: number
  cars: GpsCar[]
  stale: boolean
  accounts: { account: number; ok: boolean; cars: number; error?: string }[]
}

/** GPS coi là mất kết nối khi dữ liệu cũ quá 2 phút. */
export const GPS_LOST_MS = 120_000
export const gpsLost = (at: number, nowMs: number, stale: boolean): boolean =>
  stale || nowMs - at > GPS_LOST_MS

/** "cập nhật 1 phút trước" */
export function agoText(at: number, nowMs: number): string {
  const s = Math.max(0, Math.round((nowMs - at) / 1000))
  if (s < 60) return `${s} giây trước`
  const m = Math.round(s / 60)
  return m < 60 ? `${m} phút trước` : `${Math.round(m / 60)} giờ trước`
}

/** Khoảng cách (mét) giữa hai toạ độ. */
export function metersBetween(a: { lat: number; lng: number }, b: { lat: number; lng: number }): number {
  const rad = Math.PI / 180
  const dLat = (b.lat - a.lat) * rad
  const dLng = (b.lng - a.lng) * rad
  const h = Math.sin(dLat / 2) ** 2 + Math.cos(a.lat * rad) * Math.cos(b.lat * rad) * Math.sin(dLng / 2) ** 2
  return 2 * 6_371_000 * Math.asin(Math.sqrt(h))
}

/** Xe ĐỨNG YÊN cách bãi dưới `maxM` mét thì coi là đang ở bãi đó (bãi gần nhất). Đang chạy thì không gom. */
export function parkedAt<P extends { lat: number; lng: number }>(
  car: { lat: number; lng: number; speed: number },
  places: readonly P[],
  maxM = 200,
): P | null {
  if (car.speed > 3) return null
  let best: P | null = null
  let bestM = maxM
  for (const p of places) {
    const m = metersBetween(car, p)
    if (m <= bestM) {
      best = p
      bestM = m
    }
  }
  return best
}
