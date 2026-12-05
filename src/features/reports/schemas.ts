import { z } from 'zod'
import type { Dashboard, Report } from './domain/reports'

const kpi = z.object({
  revenue: z.number(),
  orders: z.number(),
  guests: z.number(),
  done: z.number(),
  cars: z.number(),
})
const named = z.object({
  name: z.string(),
  orders: z.number(),
  revenue: z.number(),
  guests: z.number().nullish(),
})
const trips = z.object({ name: z.string(), trips: z.number(), code: z.string().nullish() })
const dash = z.object({
  day: z.string(),
  kpi,
  fleet: z.object({ running: z.number(), ready: z.number(), charging: z.number(), maintenance: z.number() }),
  waiting: z.number(),
  alerts: z.object({ overtime: z.number(), waiting_long: z.number(), low_battery: z.number() }),
  hours: z.array(z.object({ hour: z.number(), revenue: z.number(), orders: z.number() })),
  sources: z.array(named),
  routes: z.array(named),
  ctvs: z.array(named),
  days: z.array(
    z.object({
      day: z.string(),
      orders: z.number(),
      guests: z.number(),
      revenue: z.number(),
      done: z.number(),
    }),
  ),
})
const strip = (n: z.infer<typeof named>) => ({
  name: n.name,
  orders: n.orders,
  revenue: n.revenue,
  ...(n.guests == null ? {} : { guests: n.guests }),
})
const tr = (t: z.infer<typeof trips>) => ({
  name: t.name,
  trips: t.trips,
  ...(t.code ? { code: t.code } : {}),
})

export function mapDashboard(raw: unknown): Dashboard | null {
  const p = dash.safeParse(raw)
  if (!p.success) return null
  const d = p.data
  return {
    day: d.day,
    kpi: d.kpi,
    fleet: d.fleet,
    waiting: d.waiting,
    alerts: {
      overtime: d.alerts.overtime,
      waitingLong: d.alerts.waiting_long,
      lowBattery: d.alerts.low_battery,
    },
    hours: d.hours,
    sources: d.sources.map(strip),
    routes: d.routes.map(strip),
    ctvs: d.ctvs.map(strip),
    days: d.days,
  }
}

const rep = z.object({
  from: z.string(),
  to: z.string(),
  prev_from: z.string(),
  prev_to: z.string(),
  cur: kpi,
  prev: kpi,
  sources: z.array(named),
  routes: z.array(named),
  counters: z.array(named),
  ctvs: z.array(named),
  cars: z.array(trips),
  drivers: z.array(trips),
})
export function mapReport(raw: unknown): Report | null {
  const p = rep.safeParse(raw)
  if (!p.success) return null
  const d = p.data
  return {
    from: d.from,
    to: d.to,
    prevFrom: d.prev_from,
    prevTo: d.prev_to,
    cur: d.cur,
    prev: d.prev,
    sources: d.sources.map(strip),
    routes: d.routes.map(strip),
    counters: d.counters.map(strip),
    ctvs: d.ctvs.map(strip),
    cars: d.cars.map(tr),
    drivers: d.drivers.map(tr),
  }
}

export const dateField = z.string().regex(/^\d{4}-\d{2}-\d{2}$/, 'Ngày không đúng')
export const rangeSchema = z.object({ from: dateField, to: dateField })
