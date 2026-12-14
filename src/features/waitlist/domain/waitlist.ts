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
}

export type WaitData = { now: string; freeCars: number; ready: number; rows: WaitRow[] }

/** Số xe một nhóm khách cần (7 khách / xe). */
export function carsNeeded(guests: number): number {
  return Math.max(1, Math.ceil(guests / 7))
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
