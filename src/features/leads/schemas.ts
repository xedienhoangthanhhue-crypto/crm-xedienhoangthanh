import { z } from 'zod'
import { normalizePhone } from '@/shared/lib/phone'

export const createLeadSchema = z.object({
  phone: z
    .string()
    .transform(normalizePhone)
    .refine((v) => /^0\d{9}$/.test(v), 'Số điện thoại khách chưa đúng (10 số, bắt đầu bằng 0)'),
  name: z.string().trim().max(120).optional(),
  guests: z.number().int().min(1, 'Số khách từ 1 đến 99').max(99, 'Số khách từ 1 đến 99'),
  routeCode: z.string().min(1, 'Chọn gói muốn đi'),
  note: z.string().trim().max(300).optional(),
})

export const leadIdSchema = z.string().uuid('Khách không hợp lệ')
export const last3Schema = z.string().regex(/^\d{3}$/, 'Nhập đúng 3 số cuối điện thoại')

const matchRow = z.object({
  id: z.string(),
  created_at: z.string(),
  customer_name: z.string().nullable(),
  phone_masked: z.string(),
  guests: z.number(),
  route_code: z.string().nullable(),
  route_name: z.string().nullable(),
  ctv_code: z.string(),
  ctv_name: z.string().nullable(),
})
export const matchRows = z.array(matchRow)

export const myLeadRow = z.object({
  id: z.string(),
  created_at: z.string(),
  customer_name: z.string().nullable(),
  phone: z.string(),
  guests: z.number(),
  route_code: z.string().nullable(),
  route_name: z.string().nullable(),
  note: z.string().nullable(),
  status: z.enum(['moi', 'da_mua', 'huy', 'het_han']),
  order_code: z.string().nullable(),
  vehicles: z.number().nullable(),
})
export const myLeadRows = z.array(myLeadRow)

export const matchPhoneSchema = z.string().trim().min(9).max(20)
export const matchPhonePayload = z.object({ match: matchRow.nullable() })
export const notificationsPayload = z.object({
  unread: z.number(),
  rows: z.array(
    z.object({
      id: z.string(),
      kind: z.enum(['toi_quay', 'da_mua']),
      message: z.string(),
      order_code: z.string().nullable(),
      created_at: z.string(),
      read: z.boolean(),
    }),
  ),
})

export const boardPayload = z.object({
  rows: z.array(
    matchRow.extend({
      phone: z.string(),
      status: z.enum(['moi', 'da_mua']),
      order_code: z.string().nullable(),
      note: z.string().nullable(),
      in_waitlist: z.boolean(),
    }),
  ),
})
export const boardQuerySchema = z.string().trim().max(60)
