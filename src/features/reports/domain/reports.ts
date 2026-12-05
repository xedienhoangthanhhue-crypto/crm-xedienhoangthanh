/** Tổng quan & báo cáo. Thuần (AGENTS 3). Mọi số do máy chủ tính; ở đây chỉ so sánh kỳ, tỉ lệ thanh và CSV. */

export type Kpi = { revenue: number; orders: number; guests: number; done: number; cars: number }
export type Named = { name: string; orders: number; revenue: number; guests?: number }
export type DayRow = { day: string; orders: number; guests: number; revenue: number; done: number }
export type Dashboard = {
  day: string
  kpi: Kpi
  fleet: { running: number; ready: number; charging: number; maintenance: number }
  waiting: number
  alerts: { overtime: number; waitingLong: number; lowBattery: number }
  hours: { hour: number; revenue: number; orders: number }[]
  sources: Named[]
  routes: Named[]
  ctvs: Named[]
  days: DayRow[]
}
export type Trips = { name: string; trips: number; code?: string }
export type Report = {
  from: string
  to: string
  prevFrom: string
  prevTo: string
  cur: Kpi
  prev: Kpi
  sources: Named[]
  routes: Named[]
  counters: Named[]
  ctvs: Named[]
  cars: Trips[]
  drivers: Trips[]
}

/** % thay đổi so với kỳ trước; kỳ trước = 0 thì không so được (null). */
export function deltaPct(cur: number, prev: number): number | null {
  if (prev === 0) return cur === 0 ? 0 : null
  return Math.round(((cur - prev) / prev) * 1000) / 10
}
export const deltaText = (d: number | null): string => (d === null ? 'mới' : `${d > 0 ? '+' : ''}${d}%`)

/** Độ dài thanh (0–100) theo giá trị lớn nhất. */
export function barWidth(v: number, max: number): number {
  if (max <= 0 || v <= 0) return 0
  return Math.max(2, Math.round((v / max) * 100))
}

export type Preset = 'today' | 'week' | 'month' | 'year'
const pad = (n: number) => String(n).padStart(2, '0')
const fmt = (d: Date) => `${d.getUTCFullYear()}-${pad(d.getUTCMonth() + 1)}-${pad(d.getUTCDate())}`
export function presetRange(preset: Preset, today: string): { from: string; to: string } {
  const d = new Date(`${today}T00:00:00Z`)
  if (preset === 'today') return { from: today, to: today }
  if (preset === 'month') return { from: `${today.slice(0, 7)}-01`, to: today }
  if (preset === 'year') return { from: `${today.slice(0, 4)}-01-01`, to: today }
  return { from: fmt(new Date(d.getTime() - ((d.getUTCDay() + 6) % 7) * 86_400_000)), to: today }
}

export function csvCell(v: string | number | null): string {
  let s = v === null ? '' : String(v)
  if (/^[=+\-@\t\r]/.test(s)) s = `'${s}`
  return /[",\r\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s
}

export function reportCsv(r: Report): string {
  const named = (title: string, rows: Named[]): (string | number | null)[][] => [
    [],
    [title],
    ['Ten', 'Don', 'Khach', 'Doanh thu'],
    ...rows.map((x) => [x.name, x.orders, x.guests ?? 0, x.revenue]),
  ]
  const trips = (title: string, rows: Trips[]): (string | number | null)[][] => [
    [],
    [title],
    ['Ten', 'So chuyen'],
    ...rows.map((x) => [x.name, x.trips]),
  ]
  const lines: (string | number | null)[][] = [
    [`Bao cao ${r.from} den ${r.to}`, `So voi ${r.prevFrom} den ${r.prevTo}`],
    ['Chi so', 'Ky nay', 'Ky truoc'],
    ['Doanh thu', r.cur.revenue, r.prev.revenue],
    ['Don', r.cur.orders, r.prev.orders],
    ['Khach', r.cur.guests, r.prev.guests],
    ['Xe', r.cur.cars, r.prev.cars],
    ['Chuyen hoan thanh', r.cur.done, r.prev.done],
    ...named('Theo nguon khach', r.sources),
    ...named('Theo goi', r.routes),
    ...named('Theo quay', r.counters),
    ...named('Theo CTV', r.ctvs),
    ...trips('Chuyen theo xe', r.cars),
    ...trips('Chuyen theo lai xe', r.drivers),
  ]
  return `﻿${lines.map((l) => l.map(csvCell).join(',')).join('\r\n')}`
}
