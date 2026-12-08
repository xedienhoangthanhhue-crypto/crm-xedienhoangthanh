import { z } from 'zod'
import { vi } from '@/shared/i18n/vi'
import { normalizePhone } from '@/shared/lib/phone'

const phone = z
  .string()
  .transform(normalizePhone)
  .refine((v) => v.length >= 9, vi.login.badPhone)

export const loginSchema = z.object({
  phone,
  password: z.string().min(1, vi.login.wrongLogin),
})

export const activateSchema = z
  .object({
    phone,
    code: z
      .string()
      .trim()
      .regex(/^\d{6}$/, vi.login.badCode),
    password: z.string().min(8, vi.login.shortPassword),
    password2: z.string(),
  })
  .refine((v) => v.password === v.password2, { message: vi.login.mismatch, path: ['password2'] })

export const mfaVerifySchema = z.object({
  factorId: z.uuid('Chưa có thiết bị xác thực, tải lại trang'),
  code: z
    .string()
    .trim()
    .regex(/^[0-9]{6}$/, 'Nhập đủ 6 số trong ứng dụng xác thực'),
})
