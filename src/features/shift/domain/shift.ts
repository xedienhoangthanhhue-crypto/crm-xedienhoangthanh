/** Ca làm việc trong ngày: thuần, không phụ thuộc next / react / supabase (AGENTS 3). */

export type Person = {
  code: string
  name: string
  role: string
  team: string | null
  vao: string | null
  ra: string | null
  lastKind: 'vao' | 'ra' | null
  place: string | null
  lateMin: number
  car: string | null
  state: string | null
  trips: number
}

export type CarRow = { code: string; status: string; driver: string | null; state: string | null }

export type Board = {
  day: string
  now: string
  start: string
  /** Có khi là bảng của một tổ (màn Tổ của tôi). */
  team?: string | undefined
  people: Person[]
  cars: CarRow[]
}

export type PersonStatus = 'vang' | 'chay' | 'cho' | 'nghi' | 'trong_ca' | 'da_ve'

export const STATUS_LABEL: Record<PersonStatus, string> = {
  vang: 'Chưa điểm danh',
  chay: 'Đang chạy',
  cho: 'Sẵn sàng',
  nghi: 'Tạm nghỉ',
  trong_ca: 'Đang trong ca',
  da_ve: 'Đã ra ca',
}

export const ROLE_LABEL: Record<string, string> = {
  lai_xe: 'Lái xe',
  ban_ve: 'Bán vé',
  dieu_hanh: 'Điều hành',
  ke_toan: 'Kế toán',
  ky_thuat: 'Kỹ thuật',
  kinh_doanh: 'Kinh doanh',
  giam_doc: 'Giám đốc',
  ctv: 'CTV',
}

/** Trạng thái hiển thị của một người, suy từ điểm danh + trạng thái hàng lượt. */
export function personStatus(p: Person): PersonStatus {
  if (!p.vao) return p.ra ? 'da_ve' : 'vang'
  if (p.lastKind === 'ra') return 'da_ve'
  if (p.role === 'lai_xe') {
    if (p.state === 'dang_chay') return 'chay'
    if (p.state === 'tan_ca') return 'da_ve'
    if (p.state === 'tam_nghi') return 'nghi'
    // Đã nhận xe, chưa chở khách = sẵn sàng (hàng lượt đã bỏ, lái xe tự quét QR nhận chuyến)
    if ((p.state === 'nghi' || p.state === 'cho' || p.state === 'toi_luot') && p.car) return 'cho'
  }
  return 'trong_ca'
}

export type Summary = {
  expected: number
  present: number
  inShift: number
  left: number
  absent: number
  late: number
  drivers: {
    present: number
    expected: number
    running: number
    waiting: number
    resting: number
    carsInUse: number
  }
  counters: { present: number; expected: number }
  tech: { present: number; expected: number }
  trips: number
}

export function summarize(people: Person[]): Summary {
  const present = people.filter((p) => p.vao)
  const st = (p: Person) => personStatus(p)
  const inShift = present.filter((p) => st(p) !== 'da_ve')
  const drv = people.filter((p) => p.role === 'lai_xe')
  const drvIn = drv.filter((p) => p.vao && st(p) !== 'da_ve')
  const cars = new Set(drvIn.map((p) => p.car).filter((c): c is string => !!c))
  return {
    expected: people.length,
    present: present.length,
    inShift: inShift.length,
    left: present.length - inShift.length,
    absent: people.length - present.length,
    late: present.filter((p) => p.lateMin > 0).length,
    drivers: {
      present: drv.filter((p) => p.vao).length,
      expected: drv.length,
      running: drvIn.filter((p) => st(p) === 'chay').length,
      waiting: drvIn.filter((p) => st(p) === 'cho').length,
      resting: drvIn.filter((p) => st(p) === 'nghi').length,
      carsInUse: cars.size,
    },
    counters: {
      present: people.filter((p) => p.role === 'ban_ve' && p.vao).length,
      expected: people.filter((p) => p.role === 'ban_ve').length,
    },
    tech: {
      present: people.filter((p) => p.role === 'ky_thuat' && p.vao).length,
      expected: people.filter((p) => p.role === 'ky_thuat').length,
    },
    trips: people.reduce((s, p) => s + p.trips, 0),
  }
}

const ORDER: Record<PersonStatus, number> = { chay: 0, cho: 1, trong_ca: 2, nghi: 3, da_ve: 4, vang: 5 }

/** Đang làm xếp trước, chưa điểm danh xếp cuối; cùng nhóm thì theo tên. */
export function sortPeople(people: Person[]): Person[] {
  return [...people].sort(
    (a, b) => ORDER[personStatus(a)] - ORDER[personStatus(b)] || a.name.localeCompare(b.name, 'vi'),
  )
}

export function lateText(lateMin: number): string {
  return lateMin > 0 ? `Trễ ${lateMin} phút` : ''
}
