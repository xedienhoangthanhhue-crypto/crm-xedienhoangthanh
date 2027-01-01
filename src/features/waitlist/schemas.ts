import { z } from 'zod'
import { normalizePhone } from '@/shared/lib/phone'

export const addSchema = z
  .object({
    phone: z.string().optional(),
    foreign: z.boolean().default(false),
    guests: z.number().int().min(1, 'Nhập số xe từ 1 đến 14').max(99, 'Nhập số xe từ 1 đến 14'),
    name: z.string().trim().max(120).optional(),
    note: z.string().trim().max(300).optional(),
  })
  .superRefine((v, ctx) => {
    const digits = (v.phone ?? '').replace(/\D/g, '')
    if (v.foreign) {
      if (digits && !/^\d{6,15}$/.test(digits))
        ctx.addIssue({
          code: 'custom',
          path: ['phone'],
          message: 'Số điện thoại / WhatsApp chưa đúng (6 đến 15 số), hoặc để trống',
        })
    } else if (!/^0\d{9}$/.test(normalizePhone(v.phone ?? ''))) {
      ctx.addIssue({
        code: 'custom',
        path: ['phone'],
        message: 'Số điện thoại khách chưa đúng (10 số, bắt đầu bằng 0)',
      })
    }
  })
  .transform((v) => ({
    ...v,
    phone: v.foreign ? (v.phone ?? '').replace(/\D/g, '') || undefined : normalizePhone(v.phone ?? ''),
  }))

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
      is_foreign: z.boolean().default(false),
      route_name: z.string().nullable().optional(),
      ctv_name: z.string().nullable().optional(),
      group_id: z.string().nullable().optional(),
      group_seq: z.number().nullish(),
      group_size: z.number().nullish(),
    }),
  ),
})

export const entrySchema = z.object({
  id: z.string(),
  seq: z.number(),
  name: z.string().nullable(),
  phone: z.string(),
  guests: z.number(),
  route_code: z.string().nullable().optional(),
  ctv_name: z.string().nullable().optional(),
})
export type WaitEntry = {
  id: string
  seq: number
  name: string
  phone: string
  guests: number
  routeCode: string
  ctvName: string
}
