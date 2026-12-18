export type OrderFilter = 'dang_xu_ly' | 'hoan_tat' | 'huy' | 'tat_ca'

export const FILTERS: { value: OrderFilter; label: string }[] = [
  { value: 'dang_xu_ly', label: 'Đang xử lý' },
  { value: 'hoan_tat', label: 'Hoàn tất' },
  { value: 'huy', label: 'Hủy' },
  { value: 'tat_ca', label: 'Tất cả' },
]

export type OrderItem = {
  code: string
  createdAt: string
  status: string
  customerName: string
  phoneMasked: string
  guests: number
  vehicles: number
  cars: string
  /** Tên lái xe chở đơn này (tra khi khách gọi báo quên đồ). */
  drivers: string
  startedAt: string | null
  dropoffAt: string | null
  dropoffPlace: string
  routeName: string
  amount: number
  paid: boolean
  paymentMethod: string
  source: string
  ctvCode: string
  counter: string
  hasPhoto: boolean
  waiveStatus: string | null
}

export type GalleryItem = {
  code: string
  routeName: string
  cars: string
  guests: number
  status: string
  startedAt: string | null
  dropoffAt: string | null
  /** Link ảnh khách xuống xe (đã ký ngắn hạn ở máy chủ). */
  photos: string[]
  /** Link ảnh vé lúc đón khách (đầu kia để đối chiếu). */
  pickupPhotos: string[]
  pickupAt: string | null
}

export type OrderPhotos = { pickup: string[]; dropoff: string[] }

export const splitPhotos = (s: string | null | undefined): string[] =>
  (s ?? '')
    .split(',')
    .map((x) => x.trim())
    .filter(Boolean)

/** Chỉ hủy được khi xe chưa chạy; khách đã lên xe thì không hủy chuyến (máy chủ kiểm lại). */
export const canCancelStatus = (status: string): boolean => status === 'Chờ điều xe'

/** Gói để chọn khi đổi đơn (giá chỉ để xem trước; tiền thật do máy chủ tính lại). */
export type RouteChoice = { code: string; name: string; price: number; durationMin: number | null }

/** Xem trước tiền sau khi đổi: giá gói × ceil(số khách / 7). Máy chủ tính lại khi lưu (AGENTS 16). */
export function previewChange(price: number, guests: number): { vehicles: number; amount: number } {
  const vehicles = Math.max(1, Math.ceil(guests / 7))
  return { vehicles, amount: price * vehicles }
}

/** Chỉ đổi được khi xe chưa chạy (giống điều kiện hủy; máy chủ kiểm lại). */
export const canChangeStatus = (status: string): boolean => status === 'Chờ điều xe'

export const STATUS_TONE: Record<string, string> = {
  'Chờ điều xe': 'bg-amber-100 text-amber-800',
  'Đang chạy': 'bg-blue-100 text-blue-800',
  'Hoàn tất': 'bg-emerald-100 text-emerald-800',
  Hủy: 'bg-slate-200 text-slate-600',
}

/** Số phút xe đã chạy kể từ lúc đón (làm tròn lên như cách máy chủ tính bù giờ). Chỉ để xem; tiền do máy chủ tính. */
export function elapsedMin(startedAt: string, now: number): number {
  return Math.max(0, Math.ceil((now - new Date(startedAt).getTime()) / 60000))
}
