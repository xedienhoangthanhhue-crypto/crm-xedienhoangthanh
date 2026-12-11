import { z } from 'zod'
import { normalizePhone } from '@/shared/lib/phone'

export const addSchema = z.object({
  phone: z
    .string()
    .transform(normalizePhone)
    .refine((v) => /^0\d{9}$/.test(v), 'Số điện thoại khách chưa đúng (10 số, bắt đầu bằng 0)'),
  guests: z.number().int().min(1, 'Số khách từ 1 đến 99').max(99, 'Số khách từ 1 đến 99'),
  name: z.string().trim().max(120).optional(),
  note: z.string().trim().max(300).optional(),
})

export const idSchema = z.string().uuid('Khách không hợp lệ')

export const closeSchema = z.object({
  id: idSchema,
  kind: z.enum(['bo_qua', 'huy']),
  reason: z.string().trim().min(3, 'Ghi lý do (ít nhất 3 ký tự)').max(150, 'Lý do tối đa 150 ký tự'),
})

export const listSchema = z.object({
  now: z.string(),
  free_cars: z.number(),
  ready: z.number(),
  rows: z.array(
    z.object({
      id: z.string(),
      seq: z.number(),
      name: z.string().nullable(),
      phone: z.string(),
      guests: z.number(),
      vehicles: z.number(),
      status: z.enum(['cho', 'da_goi']),
      created_at: z.string(),
      called_at: z.string().nullable(),
      hold_until: z.string().nullable(),
      note: z.string().nullable(),
    }),
  ),
})

export const entrySchema = z.object({
  id: z.string(),
  seq: z.number(),
  name: z.string().nullable(),
  phone: z.string(),
  guests: z.number(),
})
export type WaitEntry = { id: string; seq: number; name: string; phone: string; guests: number }
