/** Điều xe: hàm thuần (không React / Next / Supabase). Số tiền do máy chủ tính, ở đây chỉ hiển thị và ước giờ. */

export const WAIT_ALERT_MIN = 10
/** Gói không tính giờ: thời gian ƯỚC TÍNH để đoán giờ xe về bến (giữ như legacy). */
export const ROUTE_EST_MINUTES: Record<string, number> = { T06: 20, T07: 25, T08: 25 }
/** Xe vừa trả khách hiện nhãn "Đang về bãi" tối đa chừng này phút. */
export const RETURNING_MAX_MIN = 30

export type WaitingOrder = {
  code: string
  customer: string
  /** SĐT đã che (090****1234), không bao giờ là số đủ. */
  phone: string
  guests: number
  vehicles: number
  routeCode: string
  routeName: string
  pickup: string
  source: string
  createdAt: string
  /** Đã giao lái xe (chờ họ ra đón). */
  inQueue: boolean
  /** Tên lái xe + xe đã giao (nếu có). */
  drivers: string
  cars: string
  /** Đoàn nhiều xe: vé thứ mấy trên tổng số (mỗi xe một vé). */
  groupSeq: number | null
  groupSize: number | null
}

export type ActiveOrder = {
  code: string
  customer: string
  guests: number
  vehicles: number
  routeCode: string
  routeName: string
  durationMin: number | null
  cars: string
  startedAt: string | null
  drivers: string
  hasPhoto: boolean
  groupSeq: number | null
  groupSize: number | null
}

/** Lái xe đã báo sẵn sàng (đã nhận xe) — quầy chọn người chạy chuyến từ danh sách này. */
export type ReadyDriver = { staffCode: string; name: string; car: string; since: string; trips: number }
export type ReadyCar = { code: string; battery: number | null; driver: string; trips: number }
export type FleetCar = {
  code: string
  status: string
  battery: number | null
  location: string
  driver: string
  /** Trạng thái lái xe đang giữ xe hôm nay (driver_status.state), null nếu chưa ai nhận */
  driverState: string | null
}

export type DispatchBoard = {
  nowMs: number
  waiting: WaitingOrder[]
  active: ActiveOrder[]
  ready: ReadyCar[]
  readyDrivers: ReadyDriver[]
  fleet: FleetCar[]
}

export type TripPreview = {
  status: string
  planned: number | null
  used: number
  overtimeMin: number
  maxAmount: number
  suggest: number
  odd: boolean
  warn: string
  vehicles: number
  canWaive: boolean
  graceMin: number
  countedMin: number
  dropoffAt: string | null
}

export const minutesSince = (iso: string | null, nowMs: number): number =>
  iso ? Math.max(0, Math.floor((nowMs - new Date(iso).getTime()) / 60000)) : 0

/** Số phút còn lại của chuyến (âm = quá giờ). Gói không tính giờ → dùng thời gian ước tính; không có → null. */
export function tripLeft(o: ActiveOrder, nowMs: number): { left: number; exact: boolean } | null {
  if (!o.startedAt) return null
  const elapsed = Math.floor((nowMs - new Date(o.startedAt).getTime()) / 60000)
  if (o.durationMin && o.durationMin > 0) return { left: o.durationMin - elapsed, exact: true }
  const est = ROUTE_EST_MINUTES[o.routeCode]
  return est ? { left: est - elapsed, exact: false } : null
}

export const carList = (cars: string): string[] =>
  cars
    .split(',')
    .map((s) => s.trim())
    .filter(Boolean)

export type Eta = { at: number; cars: string[]; est: boolean }

/**
 * Dự kiến giờ có xe cho từng đoàn đang chờ (theo thứ tự hàng): xe sẵn sàng dùng ngay,
 * rồi tới xe đang chạy về sớm nhất (giờ khởi hành + thời gian gói).
 */
export function queueEtas(
  waiting: WaitingOrder[],
  readyCount: number,
  active: ActiveOrder[],
  nowMs: number,
): Record<string, Eta | null> {
  const pool: { at: number; car: string; est: boolean }[] = Array.from({ length: readyCount }, () => ({
    at: nowMs,
    car: '',
    est: false,
  }))
  const back: { at: number; car: string; est: boolean }[] = []
  for (const o of active) {
    if (!o.startedAt) continue
    const exact = o.durationMin && o.durationMin > 0 ? o.durationMin : null
    const mins = exact ?? ROUTE_EST_MINUTES[o.routeCode]
    if (!mins) continue
    const at = Math.max(nowMs, new Date(o.startedAt).getTime() + mins * 60000)
    for (const car of carList(o.cars)) back.push({ at, car, est: exact === null })
  }
  back.sort((a, b) => a.at - b.at)
  pool.push(...back)
  const res: Record<string, Eta | null> = {}
  let i = 0
  for (const w of waiting) {
    const need = Math.max(1, w.vehicles)
    const slice = pool.slice(i, i + need)
    i += need
    res[w.code] =
      slice.length < need
        ? null
        : {
            at: Math.max(...slice.map((s) => s.at)),
            cars: slice.map((s) => s.car).filter(Boolean),
            est: slice.some((s) => s.est),
          }
  }
  return res
}

/** "Đang về bãi · trả khách 09:05" (do máy chủ ghi) → số phút từ lúc trả; null nếu không phải hoặc đã quá lâu. */
export function returningMinutes(location: string, nowMs: number): number | null {
  const m = /^Đang về bãi · (?:trả khách|xe về) (\d{1,2}):(\d{2})/.exec(location)
  if (!m) return null
  // giờ Việt Nam hiện tại (UTC+7)
  const vn = new Date(nowMs + 7 * 3600000)
  const nowMin = vn.getUTCHours() * 60 + vn.getUTCMinutes()
  let mins = nowMin - (Number(m[1]) * 60 + Number(m[2]))
  if (mins < 0) mins += 1440 // báo về lúc 23:55, xem lúc 00:05 hôm sau
  return mins >= 0 && mins <= RETURNING_MAX_MIN ? mins : null
}

/** "… · về bãi 09:15" (máy chủ tính theo điểm trả khách) → giờ dự kiến và số phút còn lại (0 = sắp tới / đã tới). Null nếu không có. */
export function returnEta(
  location: string | null | undefined,
  nowMs: number,
): { at: string; left: number } | null {
  const m = / · về bãi (\d{1,2}):(\d{2})/.exec(location ?? '')
  if (!m) return null
  const vn = new Date(nowMs + 7 * 3600000)
  const nowMin = vn.getUTCHours() * 60 + vn.getUTCMinutes()
  let left = Number(m[1]) * 60 + Number(m[2]) - nowMin
  if (left < -720) left += 1440 // hẹn 00:05, xem lúc 23:55
  return { at: `${(m[1] ?? '').padStart(2, '0')}:${m[2]}`, left: Math.max(0, left) }
}

export const hhmmVn = (ms: number): string => {
  const d = new Date(ms + 7 * 3600000)
  return `${String(d.getUTCHours()).padStart(2, '0')}:${String(d.getUTCMinutes()).padStart(2, '0')}`
}

/** Bù giờ hôm nay còn miễn / giảm được (lái xe chưa thu tiền khách) */
export type WaiveCandidate = {
  code: string
  endedAt: string | null
  minutes: number
  amount: number
  routeName: string
  drivers: string
}

export type RoadCash = {
  code: string
  amount: number
  guests: number
  routeName: string
  status: string
  createdAt: string
  driver: string
}

export type OvertimeRow = {
  code: string
  routeName: string
  cars: string
  /** Tên lái xe chạy chuyến (nhiều xe thì cách nhau dấu phẩy). */
  drivers: string
  guests: number
  vehicles: number
  counter: string
  endedAt: string | null
  overtimeMin: number
  charged: number
  max: number
  /** Người bấm XE VỀ ở quầy; rỗng = lái xe báo trả khách, quầy thu sau. */
  by: string
  reason: string
  reconciled: boolean
}

export function overtimeTotals(rows: OvertimeRow[]) {
  return rows.reduce(
    (t, r) => ({
      charged: t.charged + r.charged,
      max: t.max + r.max,
      reduced: t.reduced + (r.charged < r.max ? 1 : 0),
    }),
    { charged: 0, max: 0, reduced: 0 },
  )
}

export type TripFeedRow = {
  code: string
  routeName: string
  planned: number | null
  cars: string
  drivers: string
  guests: number
  vehicles: number
  status: string
  startedAt: string
  dropoffAt: string | null
  endedAt: string | null
  overtimeMin: number
  charged: number
  max: number
  by: string
  reason: string
  waiveStatus: 'cho_duyet' | 'da_duyet' | 'tu_choi' | null
  waiveAmount: number
  waiveBy: string
  waiveDecidedBy: string
  /** Giờ máy chủ ghi khi lái xe gửi ảnh vé lúc đón; null = chưa có. */
  pickupPhotoAt: string | null
  /** Chuyến bắt đầu sau khi bật tính năng → bắt buộc có ảnh vé. */
  pickupRequired: boolean
  /** Điểm trả khách lái xe báo (rỗng = chưa báo). */
  dropoffPlace: string
  /** Lý do lái xe không chụp được ảnh vé lúc đón (rỗng = không có). */
  pickupSkipReason: string
  /** Giờ máy chủ ghi khi lái xe quét mã trên vé; null = không quét. */
  pickupScannedAt: string | null
  /** Nhận chuyến bằng ảnh thư viện: bảng tin tô màu tím để mọi người cùng biết. */
  pickupViaGallery: boolean
}

export type TripOutcome = {
  tone: 'run' | 'ok' | 'grace' | 'paid' | 'waived' | 'pending' | 'rejected'
  text: string
}

/** Kết quả hiển thị của một chuyến trên bảng tin. */
export function tripOutcome(r: TripFeedRow, nowMs: number): TripOutcome {
  if (r.status !== 'Hoàn tất') {
    const elapsed = minutesSince(r.startedAt, nowMs)
    if (r.planned && elapsed > r.planned)
      return { tone: 'run', text: `Đang chạy · đã ${elapsed} phút (quá ${elapsed - r.planned})` }
    return { tone: 'run', text: `Đang chạy · ${elapsed} phút${r.planned ? ` / gói ${r.planned}` : ''}` }
  }
  if (r.waiveStatus === 'cho_duyet')
    return {
      tone: 'pending',
      text: `Quá ${r.overtimeMin} phút — CHỜ DUYỆT miễn ${r.waiveAmount.toLocaleString('vi-VN')}đ (đang tạm thu đủ ${r.charged.toLocaleString('vi-VN')}đ)`,
    }
  if (r.waiveStatus === 'tu_choi')
    return {
      tone: 'rejected',
      text: `Quá ${r.overtimeMin} phút — đề nghị miễn ${r.waiveAmount.toLocaleString('vi-VN')}đ bị TỪ CHỐI, thu đủ ${r.charged.toLocaleString('vi-VN')}đ`,
    }
  if (r.overtimeMin <= 0) return { tone: 'ok', text: 'Đúng giờ' }
  if (r.max <= 0) return { tone: 'grace', text: `Quá ${r.overtimeMin} phút — trong ngưỡng miễn, không thu` }
  if (r.charged >= r.max)
    return { tone: 'paid', text: `Quá ${r.overtimeMin} phút — thu đủ ${r.charged.toLocaleString('vi-VN')}đ` }
  return {
    tone: 'waived',
    text: `Quá ${r.overtimeMin} phút — MIỄN ${(r.max - r.charged).toLocaleString('vi-VN')}đ (thu ${r.charged.toLocaleString('vi-VN')}đ)`,
  }
}

export type WaivePending = {
  code: string
  routeName: string
  cars: string
  guests: number
  drivers: string
  startedAt: string | null
  dropoffAt: string | null
  endedAt: string | null
  overtimeMin: number
  owed: number
  waiveAmount: number
  reason: string
  by: string
  /** Chính người đang xem là người đề nghị → không tự duyệt. */
  mine: boolean
}

export type PublicTrip = {
  code: string
  routeName: string
  planned: number | null
  guests: number
  vehicles: number
  status: string
  startedAt: string | null
  dropoffAt: string | null
  endedAt: string | null
  overtimeMin: number
  overtimeCharged: number
  overtimeMax: number
  /** Đang chạy: phút quá giờ và bù giờ tạm tính tới thời điểm xem (máy chủ tính) */
  liveOvertimeMin: number
  liveOvertimeEst: number
  waiveStatus: 'cho_duyet' | 'da_duyet' | 'tu_choi' | null
  ticketAmount: number
  /** Bù giờ khách còn phải trả (máy chủ tính; 0 nếu đã thu / không có) và tài khoản công ty để tạo QR */
  payAmount: number
  /** Bù giờ của chuyến đã thu xong */
  overtimePaid: boolean
  /** Mức trong bảng giá (vd 10–14 phút); null = không có phí, hoặc chuyến cũ tính giá khác bảng */
  levelFrom: number | null
  levelTo: number | null
  /** Số phút quá giờ đầu được miễn (đã trừ trước khi tính tiền) */
  allowanceMin: number
  payBank: { bankCode: string; bankAcc: string; bankName: string } | null
  /** Số xe và tên lái xe đang chạy vé (rỗng khi xe chưa nhận chuyến) */
  vehicleCodes: string
  driverNames: string
  /** SĐT lái xe (nhân viên) để khách gọi; rỗng khi xe chưa nhận chuyến */
  driverPhones: string
  /** Số phút đã chạy tới lúc xem (giờ máy chủ; 0 khi chưa chạy / đã xong) */
  elapsedMin: number
  complaintPhone: string
}

export type PublicOvertime = {
  minutes: number
  live: boolean
  amount: number
  /** "10–14 phút", "từ 30 phút"; rỗng khi không rõ mức */
  level: string
  state: 'khong_thu' | 'tam_tinh' | 'can_tra' | 'da_thu' | 'dang_xet' | 'duoc_mien'
}

/** Khung quá giờ khách thấy khi quét vé. Đúng giờ → null. Số tiền lấy nguyên từ máy chủ, không tính ở đây. */
export function publicOvertime(
  t: Pick<
    PublicTrip,
    | 'status'
    | 'overtimeMin'
    | 'overtimeCharged'
    | 'overtimeMax'
    | 'overtimePaid'
    | 'liveOvertimeMin'
    | 'liveOvertimeEst'
    | 'waiveStatus'
    | 'levelFrom'
    | 'levelTo'
  >,
): PublicOvertime | null {
  const live = t.status !== 'Hoàn tất'
  const minutes = live ? t.liveOvertimeMin : t.overtimeMin
  if (t.status === 'Hủy' || minutes <= 0) return null
  const amount = live ? t.liveOvertimeEst : t.overtimeCharged
  const level =
    t.levelFrom === null
      ? ''
      : t.levelTo === null
        ? `từ ${t.levelFrom} phút`
        : `${t.levelFrom}–${t.levelTo} phút`
  const state = live
    ? amount > 0
      ? 'tam_tinh'
      : 'khong_thu'
    : amount <= 0
      ? // miễn ngay lúc trả khách thì không có trạng thái duyệt: bảng giá có phí mà thu 0đ là đã miễn
        t.waiveStatus === 'da_duyet' || t.overtimeMax > 0
        ? 'duoc_mien'
        : 'khong_thu'
      : t.overtimePaid
        ? 'da_thu'
        : t.waiveStatus === 'cho_duyet'
          ? 'dang_xet'
          : 'can_tra'
  return { minutes, live, amount, level, state }
}

export type WaiveStat = {
  code: string
  name: string
  trips: number
  over: number
  waived: number
  waivedAmount: number
  charged: number
}

/** Cảnh báo người miễn nhiều bất thường: từ 3 chuyến miễn và chiếm ≥ 40% số chuyến quá giờ. */
export const isWaiveOutlier = (s: WaiveStat): boolean =>
  s.waived >= 3 && s.over > 0 && s.waived / s.over >= 0.4
