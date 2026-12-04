import { z } from 'zod'
import type { DispatchBoard, TripPreview } from './domain/dispatch'

const waitingRow = z.object({
  code: z.string(),
  customer: z.string().nullable(),
  guests: z.number(),
  vehicles: z.number(),
  route_code: z.string(),
  route_name: z.string().nullable(),
  pickup: z.string().nullable(),
  source: z.string().nullable(),
  created_at: z.string(),
  in_queue: z.boolean(),
})
const activeRow = z.object({
  code: z.string(),
  customer: z.string().nullable(),
  guests: z.number(),
  vehicles: z.number(),
  route_code: z.string(),
  route_name: z.string().nullable(),
  duration_min: z.number().nullable(),
  cars: z.string().nullable(),
  started_at: z.string().nullable(),
  drivers: z.string().nullable(),
  has_photo: z.boolean(),
})
const readyRow = z.object({
  code: z.string(),
  battery: z.number().nullable(),
  driver: z.string().nullable(),
  trips: z.number(),
})
const fleetRow = z.object({
  code: z.string(),
  status: z.string(),
  battery: z.number().nullable(),
  location: z.string().nullable(),
  driver: z.string().nullable(),
})

export const boardSchema = z.object({
  now: z.string(),
  waiting: z.array(waitingRow),
  active: z.array(activeRow),
  ready: z.array(readyRow),
  fleet: z.array(fleetRow),
})

export function mapBoard(raw: unknown): DispatchBoard | null {
  const p = boardSchema.safeParse(raw)
  if (!p.success) return null
  const b = p.data
  return {
    nowMs: new Date(b.now).getTime(),
    waiting: b.waiting.map((w) => ({
      code: w.code,
      customer: w.customer ?? '',
      guests: w.guests,
      vehicles: w.vehicles,
      routeCode: w.route_code,
      routeName: w.route_name ?? w.route_code,
      pickup: w.pickup ?? '',
      source: w.source ?? '',
      createdAt: w.created_at,
      inQueue: w.in_queue,
    })),
    active: b.active.map((a) => ({
      code: a.code,
      customer: a.customer ?? '',
      guests: a.guests,
      vehicles: a.vehicles,
      routeCode: a.route_code,
      routeName: a.route_name ?? a.route_code,
      durationMin: a.duration_min,
      cars: a.cars ?? '',
      startedAt: a.started_at,
      drivers: a.drivers ?? '',
      hasPhoto: a.has_photo,
    })),
    ready: b.ready.map((r) => ({ code: r.code, battery: r.battery, driver: r.driver ?? '', trips: r.trips })),
    fleet: b.fleet.map((f) => ({
      code: f.code,
      status: f.status,
      battery: f.battery,
      location: f.location ?? '',
      driver: f.driver ?? '',
    })),
  }
}

export const previewSchema = z.object({
  status: z.string(),
  planned: z.number().nullable(),
  used: z.number(),
  overtime_min: z.number(),
  max_amount: z.number(),
  suggest: z.number(),
  odd: z.boolean(),
  warn: z.string(),
  vehicles: z.number(),
  per_min: z.number().nullable(),
  can_waive: z.boolean(),
  grace_min: z.number(),
  allowance_min: z.number(),
  counted_min: z.number(),
  dropoff_at: z.string().nullable(),
})

export function mapPreview(raw: unknown): TripPreview | null {
  const p = previewSchema.safeParse(raw)
  if (!p.success) return null
  const v = p.data
  return {
    status: v.status,
    planned: v.planned,
    used: v.used,
    overtimeMin: v.overtime_min,
    maxAmount: v.max_amount,
    suggest: v.suggest,
    odd: v.odd,
    warn: v.warn,
    vehicles: v.vehicles,
    perMin: v.per_min,
    canWaive: v.can_waive,
    graceMin: v.grace_min,
    allowanceMin: v.allowance_min,
    countedMin: v.counted_min,
    dropoffAt: v.dropoff_at,
  }
}

export const orderCodeSchema = z.string().trim().min(1, 'Thiếu mã đơn').max(40)

export const assignSchema = z.object({
  code: orderCodeSchema,
  cars: z.array(z.string().trim().min(1)).min(1, 'Chọn xe để giao').max(10),
})

export const completeSchema = z.object({
  code: orderCodeSchema,
  /** Số tiền bù giờ quầy muốn thu; bỏ trống = thu đủ theo máy chủ. Máy chủ kẹp ở trần. */
  overtime: z.number().int().min(0).max(100_000_000).optional(),
  reason: z.string().trim().max(300).optional(),
})

export const roadCashRow = z.object({
  code: z.string(),
  amount: z.number(),
  guests: z.number(),
  route_name: z.string().nullable(),
  status: z.string(),
  created_at: z.string(),
  driver: z.string().nullable(),
})
export const roadCashRows = z.array(roadCashRow)

export const overtimeReport = z.object({
  day: z.string(),
  rows: z.array(
    z.object({
      code: z.string(),
      route_name: z.string().nullable(),
      cars: z.string().nullable(),
      guests: z.number(),
      vehicles: z.number(),
      counter: z.string().nullable(),
      ended_at: z.string().nullable(),
      overtime_min: z.number(),
      charged: z.number(),
      max: z.number(),
      by: z.string().nullable(),
      reason: z.string().nullable(),
      reconciled: z.boolean(),
    }),
  ),
})

export const dayParam = z.string().regex(/^\d{4}-\d{2}-\d{2}$/)

export const tripFeed = z.object({
  day: z.string(),
  now: z.string(),
  rows: z.array(
    z.object({
      code: z.string(),
      route_name: z.string().nullable(),
      planned: z.number().nullable(),
      cars: z.string().nullable(),
      drivers: z.string().nullable(),
      guests: z.number(),
      vehicles: z.number(),
      status: z.string(),
      started_at: z.string(),
      dropoff_at: z.string().nullable(),
      ended_at: z.string().nullable(),
      overtime_min: z.number(),
      charged: z.number(),
      max: z.number(),
      by: z.string().nullable(),
      reason: z.string().nullable(),
    }),
  ),
})

const stat = z.object({
  code: z.string(),
  name: z.string().nullable(),
  trips: z.number(),
  over: z.number(),
  waived: z.number(),
  waived_amount: z.number(),
  charged: z.number(),
})
export const waiveStats = z.object({
  from: z.string(),
  to: z.string(),
  counters: z.array(stat),
  drivers: z.array(stat),
})
