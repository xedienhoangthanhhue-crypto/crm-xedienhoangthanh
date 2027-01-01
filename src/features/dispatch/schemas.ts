import { z } from 'zod'
import type { DispatchBoard, PublicTrip, TripPreview, WaivePending, WaiveRequest } from './domain/dispatch'
import { checkWaiveReason } from './domain/waive-reason'

const waitingRow = z.object({
  code: z.string(),
  customer: z.string().nullable(),
  phone: z.string().nullable().optional(),
  guests: z.number(),
  vehicles: z.number(),
  route_code: z.string(),
  route_name: z.string().nullable(),
  pickup: z.string().nullable(),
  source: z.string().nullable(),
  created_at: z.string(),
  in_queue: z.boolean(),
  drivers: z.string().nullable(),
  cars: z.string().nullable(),
  group_seq: z.number().nullable().optional(),
  group_size: z.number().nullable().optional(),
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
  group_seq: z.number().nullable().optional(),
  group_size: z.number().nullable().optional(),
})
const readyRow = z.object({
  code: z.string(),
  battery: z.number().nullable(),
  driver: z.string().nullable(),
  trips: z.number(),
})
const readyDriverRow = z.object({
  staff_code: z.string(),
  name: z.string().nullable(),
  car: z.string(),
  since: z.string().nullable(),
  trips: z.number(),
})
const fleetRow = z.object({
  code: z.string(),
  status: z.string(),
  battery: z.number().nullable(),
  location: z.string().nullable(),
  driver: z.string().nullable(),
  driver_state: z.string().nullable().optional(),
  worked_today: z.boolean().optional(),
})

export const boardSchema = z.object({
  now: z.string(),
  waiting: z.array(waitingRow),
  active: z.array(activeRow),
  ready: z.array(readyRow),
  ready_drivers: z.array(readyDriverRow),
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
      phone: w.phone ?? '',
      guests: w.guests,
      vehicles: w.vehicles,
      routeCode: w.route_code,
      routeName: w.route_name ?? w.route_code,
      pickup: w.pickup ?? '',
      source: w.source ?? '',
      createdAt: w.created_at,
      inQueue: w.in_queue,
      groupSeq: w.group_seq ?? null,
      groupSize: w.group_size ?? null,
      drivers: w.drivers ?? '',
      cars: w.cars ?? '',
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
      groupSeq: a.group_seq ?? null,
      groupSize: a.group_size ?? null,
    })),
    ready: b.ready.map((r) => ({ code: r.code, battery: r.battery, driver: r.driver ?? '', trips: r.trips })),
    readyDrivers: b.ready_drivers.map((r) => ({
      staffCode: r.staff_code,
      name: r.name ?? r.staff_code,
      car: r.car,
      since: r.since ?? '',
      trips: r.trips,
    })),
    fleet: b.fleet.map((f) => ({
      code: f.code,
      status: f.status,
      battery: f.battery,
      location: f.location ?? '',
      driver: f.driver ?? '',
      driverState: f.driver_state ?? null,
      workedToday: f.worked_today ?? true,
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
  can_waive: z.boolean(),
  grace_min: z.number(),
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
    canWaive: v.can_waive,
    graceMin: v.grace_min,
    countedMin: v.counted_min,
    dropoffAt: v.dropoff_at,
  }
}

export const orderCodeSchema = z.string().trim().min(1, 'Thiếu mã đơn').max(40)

export const startManualSchema = z.object({
  code: orderCodeSchema,
  driver: z.string().trim().min(1, 'Chọn lái xe nhận chuyến'),
  reason: z.string().trim().min(3, 'Ghi lý do không quét được vé').max(150),
})

export const completeSchema = z.object({
  code: orderCodeSchema,
  /** Số tiền bù giờ quầy muốn thu; bỏ trống = thu đủ theo máy chủ. Máy chủ kẹp ở trần. */
  overtime: z.number().int().min(0).max(100_000_000).optional(),
  reason: z.string().trim().max(300).optional(),
})

export const waiveRequestSchema = z.object({
  code: orderCodeSchema,
  /** Số tiền MIỄN (không phải số còn thu). Máy chủ kiểm trần và quyền. */
  amount: z.number().int().min(1000, 'Số tiền miễn tối thiểu 1.000đ').max(100_000_000),
  reason: z
    .string()
    .trim()
    .max(300)
    .refine((v) => checkWaiveReason(v) === null, 'Ghi rõ lý do miễn (ít nhất 2 từ), ví dụ: khách kẹt đường'),
})

/** Quầy xin hủy toàn bộ bù giờ: không gửi số tiền, máy chủ tự lấy (AGENTS 16) */
export const cancelRequestSchema = waiveRequestSchema.omit({ amount: true })

export const waiveCandidateRows = z.array(
  z.object({
    code: z.string(),
    cars: z.string().nullish(),
    ended_at: z.string().nullable(),
    minutes: z.number(),
    amount: z.number(),
    route_name: z.string().nullable(),
    drivers: z.string().nullable(),
  }),
)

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
      drivers: z.string().nullable().optional(),
    }),
  ),
})

export const dayParam = z.string().regex(/^\d{4}-\d{2}-\d{2}$/)

const waiveStatus = z.enum(['cho_duyet', 'da_duyet', 'tu_choi']).nullable()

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
      waive_status: waiveStatus,
      waive_amount: z.number().nullable(),
      waive_by: z.string().nullable(),
      waive_decided_by: z.string().nullable(),
      pickup_photo_at: z.string().nullable(),
      pickup_required: z.boolean(),
      dropoff_place: z.string().nullable(),
      pickup_skip_reason: z.string().nullable(),
      pickup_scanned_at: z.string().nullable(),
      group_accepted_at: z.string().nullable().optional(),
      pickup_via_gallery: z.boolean().optional(),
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

export const decideSchema = z.object({
  code: orderCodeSchema,
  approve: z.boolean(),
  note: z.string().trim().max(300).optional(),
})

const pendingRow = z.object({
  code: z.string(),
  route_name: z.string().nullable(),
  cars: z.string().nullable(),
  guests: z.number(),
  drivers: z.string().nullable(),
  started_at: z.string().nullable(),
  dropoff_at: z.string().nullable(),
  ended_at: z.string().nullable(),
  overtime_min: z.number(),
  owed: z.number(),
  waive_amount: z.number().nullable(),
  reason: z.string().nullable(),
  by: z.string().nullable(),
  mine: z.boolean().nullable(),
})
export const pendingRows = z.array(pendingRow)

export function mapPending(raw: unknown): WaivePending[] {
  const p = pendingRows.safeParse(raw ?? [])
  if (!p.success) return []
  return p.data.map((r) => ({
    code: r.code,
    routeName: r.route_name ?? '',
    cars: r.cars ?? '',
    guests: r.guests,
    drivers: r.drivers ?? '',
    startedAt: r.started_at,
    dropoffAt: r.dropoff_at,
    endedAt: r.ended_at,
    overtimeMin: r.overtime_min,
    owed: r.owed,
    waiveAmount: r.waive_amount ?? 0,
    reason: r.reason ?? '',
    by: r.by ?? '',
    mine: r.mine ?? false,
  }))
}

const waiveRequestRows = z.array(
  z.object({
    code: z.string(),
    cars: z.string(),
    drivers: z.string().nullable(),
    minutes: z.number(),
    amount: z.number(),
    reason: z.string(),
    status: z.enum(['cho_duyet', 'da_duyet', 'tu_choi']),
    by: z.string().nullable(),
    requested_at: z.string().nullish(),
    decided_by: z.string().nullable(),
    decided_at: z.string().nullable(),
    note: z.string().nullable(),
  }),
)

/** Không có quyền / lỗi → rỗng */
export function mapWaiveRequests(raw: unknown): WaiveRequest[] {
  const p = waiveRequestRows.safeParse(raw ?? [])
  if (!p.success) return []
  return p.data.map((r) => ({
    code: r.code,
    cars: r.cars,
    drivers: r.drivers ?? '',
    minutes: r.minutes,
    amount: r.amount,
    reason: r.reason,
    status: r.status,
    by: r.by ?? '',
    requestedAt: r.requested_at ?? null,
    decidedBy: r.decided_by ?? '',
    decidedAt: r.decided_at,
    note: r.note ?? '',
  }))
}

export const tokenSchema = z.string().uuid()

const publicTrip = z.object({
  code: z.string(),
  route_name: z.string().nullable(),
  planned: z.number().nullable(),
  guests: z.number(),
  vehicles: z.number(),
  status: z.string(),
  started_at: z.string().nullable(),
  dropoff_at: z.string().nullable(),
  ended_at: z.string().nullable(),
  overtime_min: z.number(),
  overtime_charged: z.number(),
  overtime_max: z.number(),
  live_overtime_min: z.number().default(0),
  live_overtime_est: z.number().default(0),
  waive_status: waiveStatus,
  ticket_amount: z.number(),
  allowance_min: z.number().default(0),
  pay_amount: z.number().default(0),
  pay_bank: z.object({ code: z.string(), acc: z.string(), name: z.string() }).nullable().default(null),
  vehicle_codes: z.string().default(''),
  driver_names: z.string().default(''),
  driver_phones: z.string().default(''),
  elapsed_min: z.number().default(0),
  complaint_phone: z.string(),
})

export function mapPublicTrip(raw: unknown): PublicTrip | null {
  const p = publicTrip.safeParse(raw)
  if (!p.success) return null
  const v = p.data
  return {
    code: v.code,
    routeName: v.route_name ?? '',
    planned: v.planned,
    guests: v.guests,
    vehicles: v.vehicles,
    status: v.status,
    startedAt: v.started_at,
    dropoffAt: v.dropoff_at,
    endedAt: v.ended_at,
    overtimeMin: v.overtime_min,
    overtimeCharged: v.overtime_charged,
    overtimeMax: v.overtime_max,
    liveOvertimeMin: v.live_overtime_min,
    liveOvertimeEst: v.live_overtime_est,
    waiveStatus: v.waive_status,
    ticketAmount: v.ticket_amount,
    allowanceMin: v.allowance_min,
    payAmount: v.pay_amount,
    payBank: v.pay_bank
      ? { bankCode: v.pay_bank.code, bankAcc: v.pay_bank.acc, bankName: v.pay_bank.name }
      : null,
    vehicleCodes: v.vehicle_codes,
    driverNames: v.driver_names,
    driverPhones: v.driver_phones,
    elapsedMin: v.elapsed_min,
    complaintPhone: v.complaint_phone,
  }
}
