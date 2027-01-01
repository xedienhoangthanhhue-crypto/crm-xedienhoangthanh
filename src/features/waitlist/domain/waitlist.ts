export type WaitRow = {
  id: string
  seq: number
  name: string
  phone: string
  guests: number
  vehicles: number
  status: 'cho' | 'da_goi'
  createdAt: string
  calledAt: string | null
  holdUntil: string | null
  note: string
  isForeign: boolean
  routeName: string
  ctvName: string
  /** Đoàn nhiều xe: các ô cùng groupId, groupSeq là xe thứ mấy trong đoàn. */
  groupId: string | null
  groupSeq: number
  groupSize: number
}

/** Màu các đoàn nhiều xe (viết đủ tên lớp để Tailwind nhận ra). */
export const WAIT_GROUP_COLORS = [
  { card: 'bg-violet-300 border-violet-600', badge: 'bg-violet-600 text-white' },
  { card: 'bg-sky-300 border-sky-600', badge: 'bg-sky-600 text-white' },
  { card: 'bg-emerald-300 border-emerald-600', badge: 'bg-emerald-600 text-white' },
  { card: 'bg-fuchsia-300 border-fuchsia-600', badge: 'bg-fuchsia-600 text-white' },
  { card: 'bg-orange-300 border-orange-600', badge: 'bg-orange-600 text-white' },
  { card: 'bg-cyan-300 border-cyan-600', badge: 'bg-cyan-600 text-white' },
] as const

export type WaitGroup = { letter: string; color: (typeof WAIT_GROUP_COLORS)[number] }

/** Gán chữ (A, B, C…) và màu cho từng đoàn từ 2 xe trở lên, theo thứ tự xuất hiện. */
export function waitGroups(rows: readonly WaitRow[]): Map<string, WaitGroup> {
  const res = new Map<string, WaitGroup>()
  let i = 0
  for (const r of rows) {
    if (!r.groupId || r.groupSize < 2 || res.has(r.groupId)) continue
    res.set(r.groupId, {
      letter: String.fromCharCode(65 + (i % 26)),
      color: WAIT_GROUP_COLORS[i % WAIT_GROUP_COLORS.length] as (typeof WAIT_GROUP_COLORS)[number],
    })
    i++
  }
  return res
}

export type WaitData = { now: string; freeCars: number; ready: number; rows: WaitRow[] }

/** Số xe một nhóm khách cần (7 khách / xe). */
export function carsNeeded(guests: number): number {
  return Math.max(1, Math.ceil(guests / 7))
}

/** Tối đa 14 xe một lần đăng ký (máy chủ nhận tới 99 khách). */
export const MAX_WAIT_CARS = 14

/** Quầy nhập số xe; máy chủ vẫn nhận số khách. Sai / để trống → 0 để bị báo lỗi, không tự đoán. */
export function guestsForCars(cars: number): number {
  return Number.isInteger(cars) && cars >= 1 && cars <= MAX_WAIT_CARS ? cars * 7 : 0
}

/**
 * Gợi ý gọi khách theo đúng thứ tự đăng ký: lấy lần lượt tới khi hết xe trống.
 * Khách đã được gọi đang giữ xe riêng nên không tính vào gợi ý. Không nhảy cóc qua người đứng trước.
 */
export function suggestCalls(freeCars: number, rows: readonly WaitRow[]): number[] {
  const picked: number[] = []
  let left = freeCars
  for (const r of rows) {
    if (r.status !== 'cho') continue
    const need = carsNeeded(r.guests)
    if (need > left) break
    picked.push(r.seq)
    left -= need
  }
  return picked
}

/** Số phút đã chờ tính từ lúc đăng ký (không âm). */
export function waitedMinutes(createdAt: string, now: string): number {
  const ms = new Date(now).getTime() - new Date(createdAt).getTime()
  return Number.isFinite(ms) ? Math.max(0, Math.floor(ms / 60000)) : 0
}

/** Số giây còn giữ chỗ (0 nếu hết hạn / không giữ). */
export function holdSecondsLeft(holdUntil: string | null, now: string): number {
  if (!holdUntil) return 0
  const ms = new Date(holdUntil).getTime() - new Date(now).getTime()
  return Number.isFinite(ms) ? Math.max(0, Math.ceil(ms / 1000)) : 0
}

export type QueuePosition = {
  row: WaitRow
  /** Đứng thứ mấy trong hàng chờ hiện tại (1 = đầu hàng). */
  position: number
  /** Số khách / số xe của những người đứng trước. */
  aheadGuests: number
  aheadCars: number
}

function plain(s: string): string {
  return s
    .normalize('NFD')
    .replace(/\p{Diacritic}/gu, '')
    .replace(/đ/gi, 'd')
    .toLowerCase()
}

/** SĐT đã che dạng `090****4555` → { head: '090', tail: '4555' }. */
function maskParts(masked: string): { head: string; tail: string } | null {
  const m = /^(\d*)\*+(\d+)$/.exec(masked.replace(/\s/g, ''))
  return m ? { head: m[1] ?? '', tail: m[2] ?? '' } : null
}

/**
 * Khách ra hỏi "tôi đứng thứ mấy?": tra theo số thứ tự (1–3 số), 3–4 số cuối SĐT, số đủ, hoặc tên.
 * Chỉ so với SĐT đã che nên không cần số đủ từ máy chủ. Vị trí tính theo hàng chờ hiện tại (đã trừ người đã bán/hủy).
 */
export function findInQueue(rows: readonly WaitRow[], query: string): QueuePosition[] {
  const q = query.trim()
  if (q === '') return []
  const hasLetters = /\p{L}/u.test(q)
  let digits = q.replace(/\D/g, '')
  if (digits.startsWith('84') && digits.length >= 11) digits = `0${digits.slice(2)}`
  const text = plain(q)
  const out: QueuePosition[] = []
  let aheadGuests = 0
  let aheadCars = 0
  rows.forEach((row, i) => {
    let hit = false
    if (hasLetters) {
      hit = plain(row.name).includes(text)
    } else if (digits.length > 0) {
      const parts = maskParts(row.phone)
      if (digits.length <= 3 && String(row.seq) === String(Number(digits))) hit = true
      if (!hit && parts && digits.length >= 3) {
        hit =
          digits.length <= parts.tail.length
            ? parts.tail.endsWith(digits)
            : digits.startsWith(parts.head) && digits.endsWith(parts.tail)
      }
    }
    if (hit) out.push({ row, position: i + 1, aheadGuests, aheadCars })
    aheadGuests += row.guests
    aheadCars += carsNeeded(row.guests)
  })
  return out
}
