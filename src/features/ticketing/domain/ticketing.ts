export type OrderFilter = 'dang_xu_ly' | 'hoan_tat' | 'huy' | 'tat_ca'

export const FILTERS: { value: OrderFilter; label: string }[] = [
  { value: 'dang_xu_ly', label: 'Đang xử lý' },
  { value: 'hoan_tat', label: 'Hoàn tất' },
  { value: 'huy', label: 'Hủy' },
  { value: 'tat_ca', label: 'Tất cả' },
]

/** Bù giờ của đơn: đã thu thì có giờ thu, cách trả và số hóa đơn riêng. */
export type OrderOvertime = {
  minutes: number
  amount: number
  collected: boolean
  method: string
  invoiceNo: string
}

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
  /** null = đơn không có tiền bù giờ */
  overtime: OrderOvertime | null
}

export type Punctuality = { kind: 'dung_gio' | 'tre' | 'khong_tinh'; label: string }

/**
 * Chuyến đã trả khách đúng giờ hay trễ. Số phút trễ là số MÁY CHỦ đã chốt lúc trả khách (`orders.overtime_min`),
 * nên luôn khớp tiền bù giờ. Gói ra bến xe và gói không có số phút thì không tính giờ.
 */
export function punctuality(o: {
  status: string
  overtimeMin: number | null
  durationMin: number | null
  noOvertime: boolean
}): Punctuality | null {
  if (o.status !== 'Hoàn tất') return null
  if (o.durationMin === null || o.noOvertime) return { kind: 'khong_tinh', label: 'Không tính giờ' }
  const late = o.overtimeMin ?? 0
  return late > 0 ? { kind: 'tre', label: `Trễ ${late} phút` } : { kind: 'dung_gio', label: 'Đúng giờ' }
}

export type GalleryItem = {
  code: string
  routeName: string
  cars: string
  /** Tên lái xe chở chuyến này; rỗng nếu chưa biết. */
  drivers: string
  guests: number
  status: string
  /** Giờ quầy xuất vé. */
  soldAt: string | null
  /** Đúng giờ / trễ mấy phút; null = chuyến chưa xong hoặc không đọc được. */
  punctuality: Punctuality | null
  /** Giờ lái xe quét QR trên vé (bắt đầu chuyến). */
  startedAt: string | null
  dropoffAt: string | null
  /** Link ảnh khách xuống xe (đã ký ngắn hạn ở máy chủ). */
  photos: string[]
  /** Link ảnh vé lúc đón khách (đầu kia để đối chiếu). */
  pickupPhotos: string[]
  pickupAt: string | null
}

/** 'NS-01,NS-02' → 'Tên A, Tên B'; mã nào không tra được tên thì giữ mã. */
export const driverNames = (codes: string | null | undefined, names: ReadonlyMap<string, string>): string =>
  splitPhotos(codes)
    .map((c) => names.get(c) ?? c)
    .join(', ')

export type OrderPhotos = { pickup: string[]; dropoff: string[] }

export const splitPhotos = (s: string | null | undefined): string[] =>
  (s ?? '')
    .split(',')
    .map((x) => x.trim())
    .filter(Boolean)

const PHOTO_PATH = /^\d{4}-\d{2}-\d{2}\/(ve\/)?[\w-]+\.(jpg|png)$/
export const isPhotoPath = (path: string): boolean => PHOTO_PATH.test(path)

/** Link xem ảnh cố định (không ký, không đổi giữa các lần tải trang) để trình duyệt khỏi tải lại; quyền kiểm ở /api/anh. */
export const photoUrls = (paths: string[]): string[] => paths.filter(isPhotoPath).map((p) => `/api/anh/${p}`)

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
