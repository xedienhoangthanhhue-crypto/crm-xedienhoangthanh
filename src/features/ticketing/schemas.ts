import { z } from 'zod'
import type { GalleryItem, OrderItem } from './domain/ticketing'
import { splitPhotos } from './domain/ticketing'

export const orderCode = z.string().trim().min(1, 'Thiếu mã đơn').max(40)

export const listQuery = z.object({
  filter: z.enum(['dang_xu_ly', 'hoan_tat', 'huy', 'tat_ca']).default('dang_xu_ly'),
  day: z
    .string()
    .regex(/^\d{4}-\d{2}-\d{2}$/)
    .optional(),
  source: z.string().trim().max(40).optional(),
  ctv: z
    .string()
    .trim()
    .regex(/^[A-Za-z0-9_-]{1,20}$/)
    .optional(),
  q: z.string().trim().max(60).optional(),
})
export type ListQuery = z.infer<typeof listQuery>

export const cancelSchema = z.object({
  code: orderCode,
  reason: z.string().trim().min(3, 'Hủy đơn phải ghi lý do').max(300),
})

export const changeSchema = z
  .object({
    code: orderCode,
    routeCode: z.string().trim().max(40).optional(),
    guests: z.number().int().min(1, 'Số khách từ 1 đến 99').max(99, 'Số khách từ 1 đến 99').optional(),
    reason: z.string().trim().min(3, 'Đổi đơn phải ghi lý do').max(300),
    payment: z.enum(['Tiền mặt', 'Chuyển khoản QR'], { message: 'Chọn cách thanh toán' }).optional(),
  })
  .refine((v) => v.routeCode !== undefined || v.guests !== undefined, {
    message: 'Chọn gói hoặc số khách mới',
  })

const row = z.object({
  code: z.string(),
  created_at: z.string(),
  status: z.string(),
  customer_name: z.string().nullable(),
  phone_masked: z.string().nullable(),
  guests: z.number(),
  vehicles: z.number(),
  cars: z.string().nullable(),
  drivers: z.string().nullable(),
  started_at: z.string().nullable(),
  dropoff_at: z.string().nullable(),
  dropoff_place: z.string().nullable(),
  route_name: z.string().nullable(),
  amount: z.number(),
  paid: z.boolean(),
  payment_method: z.string().nullable(),
  source: z.string().nullable(),
  ctv_code: z.string().nullable(),
  counter: z.string().nullable(),
  has_photo: z.boolean(),
  waive_status: z.string().nullable(),
})

export function mapOrders(raw: unknown): OrderItem[] | null {
  const p = z.array(row).safeParse(raw ?? [])
  if (!p.success) return null
  return p.data.map((r) => ({
    code: r.code,
    createdAt: r.created_at,
    status: r.status,
    customerName: r.customer_name ?? '',
    phoneMasked: r.phone_masked ?? '',
    guests: r.guests,
    vehicles: r.vehicles,
    cars: r.cars ?? '',
    drivers: r.drivers ?? '',
    startedAt: r.started_at,
    dropoffAt: r.dropoff_at,
    dropoffPlace: r.dropoff_place ?? '',
    routeName: r.route_name ?? '',
    amount: r.amount,
    paid: r.paid,
    paymentMethod: r.payment_method ?? '',
    source: r.source ?? '',
    ctvCode: r.ctv_code ?? '',
    counter: r.counter ?? '',
    hasPhoto: r.has_photo,
    waiveStatus: r.waive_status,
    overtime: null,
  }))
}

const galleryRow = z.object({
  code: z.string(),
  route_name: z.string().nullable(),
  cars: z.string().nullable(),
  guests: z.number(),
  status: z.string(),
  started_at: z.string().nullable(),
  dropoff_at: z.string().nullable(),
  photos: z.string().nullable(),
  pickup_photos: z.string().nullable(),
  pickup_photo_at: z.string().nullable(),
})
export const galleryPayload = z.object({ day: z.string(), rows: z.array(galleryRow) })

export type GalleryRaw = Omit<
  GalleryItem,
  'photos' | 'pickupPhotos' | 'drivers' | 'soldAt' | 'punctuality'
> & {
  rawPhotos: string[]
  rawPickup: string[]
}

export function mapGallery(rows: z.infer<typeof galleryRow>[]): GalleryRaw[] {
  return rows.map((r) => ({
    code: r.code,
    routeName: r.route_name ?? '',
    cars: r.cars ?? '',
    guests: r.guests,
    status: r.status,
    startedAt: r.started_at,
    dropoffAt: r.dropoff_at,
    pickupAt: r.pickup_photo_at,
    rawPhotos: splitPhotos(r.photos),
    rawPickup: splitPhotos(r.pickup_photos),
  }))
}
