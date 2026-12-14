import { z } from 'zod'
import type { CounterGroup, CounterReport } from './domain/counter'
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

const cGroup = z.object({
  name: z.string(),
  code: z.string().nullish(),
  orders: z.number(),
  guests: z.number().nullish(),
  cars: z.number().nullish(),
  amount: z.number(),
})
const cRow = z.object({
  code: z.string(),
  created_at: z.string(),
  counter: z.string().nullable(),
  seller: z.string().nullable(),
  route: z.string().nullable(),
  guests: z.number(),
  cars: z.number().nullable(),
  amount: z.number(),
  payment: z.string().nullable(),
  status: z.string(),
  source: z.string().nullable(),
  ctv: z.string().nullable(),
  customer: z.string().nullable(),
  phone: z.string().nullable(),
  vehicles: z.string().nullable(),
  drivers: z.string().nullable(),
  started_at: z.string().nullable(),
  ended_at: z.string().nullable(),
  overtime_min: z.number().nullable(),
  overtime_amount: z.number().nullable(),
  reconciled: z.boolean().nullable(),
  note: z.string().nullable(),
})
const counterPayload = z.object({
  from: z.string(),
  to: z.string(),
  summary: z.object({
    orders: z.number(),
    guests: z.number(),
    cars: z.number(),
    amount: z.number(),
    cash: z.number(),
    transfer: z.number(),
    overtime_amount: z.number(),
    done: z.number(),
    running: z.number(),
    waiting: z.number(),
    cancelled: z.number(),
    cancelled_amount: z.number(),
  }),
  routes: z.array(cGroup),
  payments: z.array(cGroup),
  counters: z.array(cGroup),
  sources: z.array(cGroup),
  rows: z.array(cRow),
  rows_total: z.number(),
  rows_limit: z.number(),
})
const grp = (g: z.infer<typeof cGroup>): CounterGroup => ({
  name: g.name,
  ...(g.code ? { code: g.code } : {}),
  orders: g.orders,
  ...(g.guests == null ? {} : { guests: g.guests }),
  ...(g.cars == null ? {} : { cars: g.cars }),
  amount: g.amount,
})
export function mapCounterReport(raw: unknown): CounterReport | null {
  const p = counterPayload.safeParse(raw)
  if (!p.success) return null
  const d = p.data
  const s = d.summary
  return {
    from: d.from,
    to: d.to,
    summary: {
      orders: s.orders,
      guests: s.guests,
      cars: s.cars,
      amount: s.amount,
      cash: s.cash,
      transfer: s.transfer,
      overtimeAmount: s.overtime_amount,
      done: s.done,
      running: s.running,
      waiting: s.waiting,
      cancelled: s.cancelled,
      cancelledAmount: s.cancelled_amount,
    },
    routes: d.routes.map(grp),
    payments: d.payments.map(grp),
    counters: d.counters.map(grp),
    sources: d.sources.map(grp),
    rows: d.rows.map((o) => ({
      code: o.code,
      createdAt: o.created_at,
      counter: o.counter ?? '',
      seller: o.seller ?? '',
      route: o.route ?? '',
      guests: o.guests,
      cars: o.cars ?? 0,
      amount: o.amount,
      payment: o.payment ?? '',
      status: o.status,
      source: o.source ?? '',
      ctv: o.ctv ?? '',
      customer: o.customer ?? '',
      phone: o.phone ?? '',
      vehicles: o.vehicles ?? '',
      drivers: o.drivers ?? '',
      startedAt: o.started_at ?? '',
      endedAt: o.ended_at ?? '',
      overtimeMin: o.overtime_min ?? 0,
      overtimeAmount: o.overtime_amount ?? 0,
      reconciled: o.reconciled ?? false,
      note: o.note ?? '',
    })),
    rowsTotal: d.rows_total,
    rowsLimit: d.rows_limit,
  }
}
