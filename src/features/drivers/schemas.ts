import { z } from 'zod'
import { CHECKLIST, type DriverHome, type DriverRow, type DriverState } from './domain/driver'

const state = z.enum(['nghi', 'cho', 'toi_luot', 'dang_chay', 'tam_nghi', 'tan_ca'])

const rowSchema = z.object({
  staff_code: z.string(),
  full_name: z.string().nullable().optional(),
  team: z.string().nullable().optional(),
  car_code: z.string().nullable(),
  state,
  queued_at: z.string().nullable(),
  assigned_at: z.string().nullable(),
  order_code: z.string().nullable(),
  trips: z.number(),
})

const orderSchema = z.object({
  code: z.string(),
  status: z.string(),
  guests: z.number(),
  vehicles: z.number(),
  pickup: z.string().nullable(),
  started_at: z.string().nullable(),
  route_name: z.string().nullable(),
  duration_min: z.number().nullable(),
  photos: z.string().nullable(),
})

export const homeSchema = z.object({
  my_code: z.string().nullable(),
  me: rowSchema.nullable(),
  rows: z.array(rowSchema),
  cars: z.array(z.string()),
  order: orderSchema.nullable(),
  waiting: z.number(),
  now: z.string(),
})

function toRow(r: z.infer<typeof rowSchema>): DriverRow {
  return {
    staffCode: r.staff_code,
    fullName: r.full_name ?? r.staff_code,
    team: r.team ?? '',
    carCode: r.car_code,
    state: r.state as DriverState,
    queuedAt: r.queued_at,
    assignedAt: r.assigned_at,
    orderCode: r.order_code,
    trips: r.trips,
  }
}

export function mapHome(raw: unknown): DriverHome | null {
  const p = homeSchema.safeParse(raw)
  if (!p.success || !p.data.my_code) return null
  const d = p.data
  return {
    myCode: d.my_code as string,
    me: d.me ? toRow(d.me) : null,
    rows: d.rows.map(toRow),
    cars: d.cars,
    order: d.order
      ? {
          code: d.order.code,
          status: d.order.status,
          guests: d.order.guests,
          vehicles: d.order.vehicles,
          pickup: d.order.pickup ?? '',
          startedAt: d.order.started_at,
          routeName: d.order.route_name ?? '',
          durationMin: d.order.duration_min,
          photos: d.order.photos ?? '',
        }
      : null,
    waiting: d.waiting,
    serverNow: d.now,
  }
}

const checksShape = Object.fromEntries(CHECKLIST.map((c) => [c.key, z.boolean()])) as Record<
  (typeof CHECKLIST)[number]['key'],
  z.ZodBoolean
>

export const takeCarSchema = z.object({
  car: z.string().min(1, 'Chọn xe bạn lái hôm nay'),
  battery: z
    .number({ error: 'Nhập % pin còn lại của xe' })
    .int()
    .min(0, 'Pin từ 0 đến 100')
    .max(100, 'Pin từ 0 đến 100'),
  checks: z.object(checksShape),
  reason: z.string().trim().max(200).optional(),
})

export const checkinSchema = z.object({
  lat: z.number().min(-90).max(90),
  lng: z.number().min(-180).max(180),
  accuracy: z.number().min(0).max(100000).optional(),
})

export const setStateSchema = z.enum(['tam_nghi', 'tan_ca', 'nghi'])

export const photoSchema = z.object({
  orderCode: z.string().min(1).max(60),
  path: z.string().regex(/^[A-Za-z0-9._/-]{5,200}$/, 'Đường dẫn ảnh không hợp lệ'),
})

export const reorderSchema = z.object({
  staff: z.string().min(1).max(40),
  dir: z.enum(['up', 'down']),
})

export const staffCodeSchema = z.string().min(1).max(40)
