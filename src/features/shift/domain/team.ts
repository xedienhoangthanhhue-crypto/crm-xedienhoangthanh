/** Doanh thu và chuyến của một tổ: thuần, không phụ thuộc next / react / supabase (AGENTS 3). */

export type TeamMember = {
  code: string
  name: string
  leader: boolean
  trips: number
  running: number
  guests: number
  revenue: number
}

export type TeamTrip = {
  code: string
  status: string
  driverCode: string | null
  driver: string | null
  route: string | null
  car: string | null
  guests: number
  amount: number
  overtime: number
  paid: boolean
  /** SĐT đủ (chủ chốt 15/12/2026); máy chủ giới hạn tần suất và ghi nhật ký mỗi lần xem. */
  phone: string
  at: string
}

export type TeamRevenue = {
  from: string
  to: string
  team: string
  members: TeamMember[]
  trips: TeamTrip[]
}

export type TeamTotals = { trips: number; running: number; guests: number; revenue: number }

export function teamTotals(members: TeamMember[]): TeamTotals {
  return members.reduce<TeamTotals>(
    (t, m) => ({
      trips: t.trips + m.trips,
      running: t.running + m.running,
      guests: t.guests + m.guests,
      revenue: t.revenue + m.revenue,
    }),
    { trips: 0, running: 0, guests: 0, revenue: 0 },
  )
}

export type TeamPreset = 'today' | 'week' | 'month'

const pad = (n: number) => String(n).padStart(2, '0')
const fmt = (d: Date) => `${d.getUTCFullYear()}-${pad(d.getUTCMonth() + 1)}-${pad(d.getUTCDate())}`

/** Khoảng ngày theo "hôm nay" giờ Việt Nam (đã tính ở máy chủ). Tuần bắt đầu từ thứ Hai. */
export function teamRange(preset: TeamPreset, today: string): { from: string; to: string } {
  if (preset === 'today') return { from: today, to: today }
  if (preset === 'month') return { from: `${today.slice(0, 7)}-01`, to: today }
  const d = new Date(`${today}T00:00:00Z`)
  return { from: fmt(new Date(d.getTime() - ((d.getUTCDay() + 6) % 7) * 86_400_000)), to: today }
}
