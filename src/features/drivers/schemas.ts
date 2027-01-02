import { z } from 'zod'
import type { DriverHome, DriverRow, DriverState } from './domain/driver'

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
  notice: z.string().nullable().optional(),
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
  places: z.array(z.string()).optional(),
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
    notice: r.notice ?? '',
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
    places: d.places ?? [],
    serverNow: d.now,
  }
}

export const carRows = z.array(
  z.object({
    code: z.string(),
    mine: z.boolean(),
    holder: z.string().nullable(),
    busy: z.boolean(),
    repair: z.boolean(),
  }),
)
export const takeCarResult = z.object({
  running: z.boolean().optional(),
  with: z.string().nullable().optional(),
  with_car: z.string().nullable().optional(),
})

export const takeCarSchema = z.object({
  car: z.string().min(1, 'Chọn xe bạn lái hôm nay'),
  reason: z.string().trim().max(200).optional(),
})

export const setStateSchema = z.enum(['tam_nghi', 'tan_ca', 'nghi'])

export const tokenSchema = z.uuid({ message: 'Mã này không phải vé của công ty' })
export const collectSchema = z.object({
  code: z.string().trim().min(3).max(60),
  method: z.enum(['Tiền mặt', 'Chuyển khoản QR'], { message: 'Chọn cách khách trả' }),
})
const dueRow = z.object({
  code: z.string(),
  route_name: z.string(),
  minutes: z.number(),
  amount: z.number(),
  pending_approval: z.boolean(),
})
export const duePayload = z.object({
  rows: z.array(dueRow),
  bank: z.record(z.string(), z.string().nullable()).nullable(),
})

const eventRow = z.object({
  id: z.number(),
  at: z.string(),
  staff_code: z.string(),
  full_name: z.string().nullable(),
  kind: z.enum(['kiem_xe', 'doi_xe', 'lam_thay', 'doc_duong']),
  car_code: z.string().nullable(),
  ok: z.boolean().nullable(),
  data: z.record(z.string(), z.unknown()).nullable(),
  status: z.string().nullable(),
  order_code: z.string().nullable(),
  handled_by: z.string().nullable(),
})
export const eventRows = z.array(eventRow)
export const rosterRows = z.array(z.object({ code: z.string(), full_name: z.string() }))

export const faultSchema = z.object({
  description: z
    .string()
    .trim()
    .min(3, 'Mô tả lỗi của xe (ví dụ: lốp sau xẹp, đèn trái không sáng)')
    .max(500),
})
export const coverSchema = z.object({ staff: z.string().min(1, 'Chọn người bạn làm thay').max(40) })
export const roadSchema = z.object({
  guests: z.number().int().min(1, 'Số khách từ 1 đến 7').max(7, 'Số khách từ 1 đến 7'),
  route: z.string().min(1, 'Chọn gói khách muốn đi'),
  note: z.string().trim().max(200).optional(),
})
export const carCodeSchema = z.string().min(1).max(40)
export const eventIdSchema = z.number().int().positive()

/** Điểm trả khách lái xe chọn / gõ (khách đôi khi xin trả điểm riêng). */
export const placeSchema = z
  .string()
  .trim()
  .min(2, 'Chọn hoặc gõ điểm trả khách')
  .max(60, 'Điểm trả tối đa 60 ký tự')

export const finishTripSchema = z.object({
  orderCode: z.string().min(1).max(60),
  path: z.string().regex(/^[A-Za-z0-9._/-]{5,200}$/, 'Đường dẫn ảnh không hợp lệ'),
  place: placeSchema,
})

export const groupPanelPayload = z.object({
  pick: z
    .object({
      order_code: z.string(),
      remaining: z.number(),
      pending: z.number(),
      free: z.number(),
      candidates: z.array(z.object({ code: z.string(), name: z.string(), car: z.string() })),
    })
    .nullable(),
  incoming: z.array(
    z.object({
      id: z.number(),
      from_name: z.string(),
      route_name: z.string().nullable(),
      expires_at: z.string(),
    }),
  ),
  outgoing: z.array(
    z.object({
      id: z.number(),
      to_name: z.string(),
      status: z.enum(['pending', 'accepted', 'declined', 'expired']),
    }),
  ),
  team: z
    .object({ size: z.number(), remaining: z.number(), cars: z.array(z.string()) })
    .nullable()
    .default(null),
})
export const groupInviteSchema = z
  .array(z.string().trim().min(2).max(20))
  .min(1, 'Chọn ít nhất một lái xe đi cùng')
  .max(20)
export const groupAnswerSchema = z.object({ id: z.number().int().positive(), accept: z.boolean() })

export const waitingPayload = z.object({
  now: z.string(),
  rows: z.array(
    z.object({
      code: z.string(),
      customer: z.string().nullable(),
      guests: z.number(),
      route_name: z.string().nullable(),
      pickup: z.string().nullable(),
      created_at: z.string(),
      phone: z.string().nullable(),
      group_seq: z.number().nullable(),
      group_size: z.number().nullable(),
      group_id: z.string().nullable().optional(),
    }),
  ),
})

const runningRow = z.object({
  staff_code: z.string(),
  full_name: z.string().nullable(),
  team: z.string().nullable(),
  car_code: z.string().nullable(),
  route_name: z.string().nullable(),
  duration_min: z.number().nullable(),
  guests: z.number(),
  started_at: z.string().nullable(),
  dropoff_place: z.string().nullable(),
  return_min: z.number().nullable(),
  via_gallery: z.boolean().optional(),
})
const tripRow = z.object({
  staff_code: z.string(),
  full_name: z.string().nullable(),
  car_code: z.string().nullable(),
  route_name: z.string().nullable(),
  guests: z.number(),
  started_at: z.string().nullable(),
  dropoff_at: z.string().nullable(),
  dropoff_place: z.string().nullable(),
  status: z.string(),
  via_gallery: z.boolean().optional(),
})
export const boardPayload = z.object({
  now: z.string(),
  me: z.string().nullable(),
  running: z.array(runningRow),
  trips: z.array(tripRow),
})

export const lookupQuery = z
  .string()
  .trim()
  .min(3, 'Gõ 3 số cuối hoặc cả số SĐT khách, hoặc mã vé')
  .max(30, 'Gõ ngắn lại')
export const lookupPayload = z.object({
  now: z.string(),
  rows: z.array(
    z.object({
      code: z.string(),
      created_at: z.string(),
      status: z.string(),
      phone_masked: z.string().nullable(),
      route_name: z.string().nullable(),
      guests: z.number(),
      cars: z.string().nullable(),
      drivers: z.string().nullable(),
      started_at: z.string().nullable(),
      dropoff_at: z.string().nullable(),
      dropoff_place: z.string().nullable(),
      counter: z.string().nullable(),
    }),
  ),
})
