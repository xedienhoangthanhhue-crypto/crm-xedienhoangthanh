import { z } from 'zod'
import { cleanVehicleCode, EDITABLE_STATUSES, type FleetCar, isValidVehicleCode } from './domain/fleet'

const tripRaw = z.object({
  code: z.string(),
  route_name: z.string().nullable(),
  guests: z.number(),
  started_at: z.string().nullable(),
  duration_min: z.number().nullable(),
})

const carRaw = z.object({
  code: z.string(),
  plate: z.string().nullable(),
  seats: z.number(),
  status: z.string(),
  battery: z.number().nullable(),
  location: z.string().nullable(),
  next_maint: z.string().nullable(),
  note: z.string().nullable(),
  driver: z.string().nullable(),
  trips_today: z.number(),
  trip: tripRaw.nullable(),
})

export const fleetPayload = z.object({
  now: z.string(),
  drivers: z.array(z.string()),
  rows: z.array(carRaw),
})

export function mapFleet(raw: unknown): { nowMs: number; drivers: string[]; cars: FleetCar[] } | null {
  const p = fleetPayload.safeParse(raw)
  if (!p.success) return null
  return {
    nowMs: Date.parse(p.data.now),
    drivers: p.data.drivers,
    cars: p.data.rows.map((r) => ({
      code: r.code,
      plate: r.plate ?? '',
      seats: r.seats,
      status: r.status,
      battery: r.battery,
      location: r.location ?? '',
      nextMaint: r.next_maint ?? '',
      note: r.note ?? '',
      driver: r.driver ?? '',
      tripsToday: r.trips_today,
      trip: r.trip
        ? {
            code: r.trip.code,
            routeName: r.trip.route_name ?? '',
            guests: r.trip.guests,
            startedAt: r.trip.started_at,
            durationMin: r.trip.duration_min,
          }
        : null,
    })),
  }
}

const codeField = z
  .string()
  .transform(cleanVehicleCode)
  .refine((c) => c !== '', 'Vui lòng nhập số hiệu xe')
  .refine((c) => c === '' || isValidVehicleCode(c), 'Số hiệu xe chỉ gồm chữ, số, dấu . _ - (tối đa 20 ký tự)')

export const saveSchema = z.object({
  code: codeField,
  isNew: z.boolean(),
  plate: z.string().trim().max(30, 'Biển số tối đa 30 ký tự'),
  seats: z.number().int().min(1, 'Số chỗ từ 1 đến 60').max(60, 'Số chỗ từ 1 đến 60'),
  status: z.enum(EDITABLE_STATUSES, { message: 'Chọn trạng thái' }),
  driver: z.string().trim().max(80),
  note: z.string().trim().max(300, 'Ghi chú tối đa 300 ký tự'),
  nextMaint: z
    .string()
    .regex(/^(\d{4}-\d{2}-\d{2})?$/, 'Ngày bảo dưỡng không đúng')
    .optional(),
})

export const statusSchema = z.object({ code: codeField, status: z.enum(EDITABLE_STATUSES) })
export const retireSchema = z.object({
  code: codeField,
  reason: z.string().trim().min(3, 'Ngừng xe phải ghi lý do').max(300),
})
export const importSchema = z.object({
  rows: z
    .array(z.object({ code: z.string(), plate: z.string().max(30), seats: z.number().int().min(1).max(60) }))
    .min(1, 'Chưa có dòng nào để nhập')
    .max(200, 'Mỗi lần nhập tối đa 200 xe'),
})

/** Xe GPS thấy đã về bãi (số xe + lúc GPS báo, mili giây). Máy chủ kiểm lại nhãn, giờ và quyền trong RPC. */
export const arrivedSchema = z.object({
  cars: z
    .array(z.object({ code: z.string().min(1).max(20), at: z.number().int().positive() }))
    .min(1)
    .max(200),
})
export const arrivedResult = z.object({ cars: z.array(z.string()) })
