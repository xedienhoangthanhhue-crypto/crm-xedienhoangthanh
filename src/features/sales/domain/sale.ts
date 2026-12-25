/** Số khách tối đa trên mỗi xe (AGENTS 16). */
export const SEATS_PER_CAR = 7

export const MAX_GUESTS = 99

/** Số xe tối đa một đơn (99 khách ÷ 7). */
export const MAX_CARS = Math.floor(MAX_GUESTS / SEATS_PER_CAR)

export function clampCars(value: number): number {
  if (!Number.isFinite(value)) return 1
  return Math.min(MAX_CARS, Math.max(1, Math.trunc(value)))
}

export function clampGuests(value: number): number {
  if (!Number.isFinite(value)) return 1
  return Math.min(MAX_GUESTS, Math.max(1, Math.trunc(value)))
}

/** Số xe = ceil(khách / 7). Chỉ để HIỂN THỊ — máy chủ tính lại (AGENTS 16). */
export function carsFor(guests: number): number {
  return Math.ceil(clampGuests(guests) / SEATS_PER_CAR)
}

/** Tiền hiển thị = giá gói × số xe (chỉ để xem). */
export function displayTotal(pricePerCar: number, guests: number): number {
  return pricePerCar * carsFor(guests)
}

/** Quầy đang chọn trên máy này (localStorage). */
export const COUNTER_KEY = 'ht_counter'

export const COUNTERS = [
  { value: 'Sau Điện Thái Hòa', label: 'Thái Hòa (bán vé)' },
  { value: 'Cửa Hiển Nhơn', label: 'Hiển Nhơn (trả khách · bù giờ)' },
] as const

export const PAYMENTS = ['Tiền mặt', 'Chuyển khoản QR'] as const
export type Payment = (typeof PAYMENTS)[number]

export const SOURCES = [
  { value: 'Khách tự đến', label: 'Khách trong · khách lẻ tự đến', group: 'Khách trong (tới quầy)' },
  { value: 'HDV đặt trước', label: 'Khách trong · HDV / đặt trước', group: 'Khách trong (tới quầy)' },
  { value: 'Khách đoàn', label: 'Khách trong · đoàn / lữ hành', group: 'Khách trong (tới quầy)' },
  { value: 'CTV', label: 'Khách ngoài · CTV đưa vào', group: 'Khách ngoài (CTV ngoài cổng)' },
  { value: 'TikTok', label: 'TikTok', group: 'Online' },
  { value: 'Facebook', label: 'Facebook', group: 'Online' },
] as const
export type Source = (typeof SOURCES)[number]['value']

/** Tên gói rút gọn trên nút chọn gói (giống legacy). */
export function shortRouteName(name: string): string {
  return name
    .replace(/\s*\(.*?\)\s*/g, ' ')
    .replace('khứ hồi BX Nguyễn Hoàng', '+ BX N.Hoàng')
    .replace('Vòng quanh Hoàng Thành không dừng', 'Vòng quanh không dừng')
    .trim()
}

/** Mã số thuế: chỉ giữ số và gạch, cần từ 10 chữ số trở lên. */
export function cleanTax(value: string): string {
  return value.replace(/[^\d-]/g, '')
}
export function isValidTax(value: string): boolean {
  if (/[A-Za-zÀ-ỹ]/.test(value)) return false
  const n = value.replace(/\D/g, '').length
  return n === 10 || n === 13
}

/** Phút còn lại của gói (âm = quá giờ). Null nếu gói không có thời lượng. */
export function minutesLeft(
  startedAt: string | null,
  durationMin: number | null,
  now: number,
): number | null {
  if (!startedAt || !durationMin) return null
  const elapsed = Math.ceil((now - new Date(startedAt).getTime()) / 60000)
  return durationMin - elapsed
}

export function minutesSince(iso: string, now: number): number {
  return Math.max(0, Math.floor((now - new Date(iso).getTime()) / 60000))
}

/** Mức bù giờ ứng với số phút trễ (chỉ để xếp xe vào đúng ô; số tiền luôn lấy từ máy chủ). Dưới mức đầu → null. */
export function overtimeLevel(rates: { fromMin: number }[], minutes: number): number | null {
  let level: number | null = null
  for (const r of rates) if (r.fromMin <= minutes && r.fromMin > (level ?? -1)) level = r.fromMin
  return level
}
