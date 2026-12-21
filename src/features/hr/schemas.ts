import { z } from 'zod'
import { type AttReport, type PriceRow, ROLES, type StaffRow, TEAMS } from './domain/hr'

const staffRow = z.object({
  code: z.string(),
  name: z.string(),
  phone: z.string().nullable(),
  dept: z.string(),
  title: z.string().nullable(),
  role: z.string(),
  team: z.string().nullable(),
  gender: z.enum(['nam', 'nu']).nullable().optional(),
  leader: z.boolean().nullable(),
  active: z.boolean(),
  activated: z.boolean(),
  code_shown: z.boolean(),
  rate: z.number(),
})
export function mapStaff(raw: unknown): StaffRow[] | null {
  const p = z.array(staffRow).safeParse(raw)
  if (!p.success) return null
  return p.data.map((s) => ({
    code: s.code,
    name: s.name,
    phone: s.phone ?? '',
    dept: s.dept,
    title: s.title ?? '',
    role: s.role,
    team: s.team ?? '',
    gender: s.gender ?? null,
    leader: s.leader ?? false,
    active: s.active,
    activated: s.activated,
    codeShown: s.code_shown,
    rate: s.rate,
  }))
}

const priceRow = z.object({
  code: z.string(),
  name: z.string(),
  group: z.string(),
  minutes: z.number().nullable(),
  price: z.number(),
  max_guests: z.number(),
  active: z.boolean(),
})
export function mapPricing(raw: unknown): PriceRow[] | null {
  const p = z.array(priceRow).safeParse(raw)
  if (!p.success) return null
  return p.data.map((r) => ({
    code: r.code,
    name: r.name,
    group: r.group,
    minutes: r.minutes,
    price: r.price,
    maxGuests: r.max_guests,
    active: r.active,
  }))
}

const attReport = z.object({
  day: z.string(),
  start: z.string(),
  grace: z.number(),
  radius: z.number(),
  rows: z.array(
    z.object({
      code: z.string(),
      name: z.string(),
      role: z.string(),
      team: z.string().nullable(),
      vao: z.string().nullable(),
      ra: z.string().nullable(),
      place: z.string().nullable(),
      distance_m: z.number().nullable(),
      late_min: z.number(),
    }),
  ),
  month: z.array(
    z.object({
      code: z.string(),
      name: z.string(),
      days: z.number(),
      late_days: z.number(),
      late_min: z.number(),
    }),
  ),
})
export function mapAttendance(raw: unknown): AttReport | null {
  const p = attReport.safeParse(raw)
  if (!p.success) return null
  const d = p.data
  return {
    day: d.day,
    start: d.start,
    grace: d.grace,
    radius: d.radius,
    rows: d.rows.map((r) => ({
      code: r.code,
      name: r.name,
      role: r.role,
      team: r.team ?? '',
      vao: r.vao,
      ra: r.ra,
      place: r.place ?? '',
      distanceM: r.distance_m,
      lateMin: r.late_min,
    })),
    month: d.month.map((m) => ({
      code: m.code,
      name: m.name,
      days: m.days,
      lateDays: m.late_days,
      lateMin: m.late_min,
    })),
  }
}

export const myAttendance = z.object({
  last_kind: z.enum(['vao', 'ra']).nullable(),
  skip_location: z.boolean().optional(),
  gender: z.enum(['nam', 'nu']).nullable().optional(),
  last_at: z.string().nullable(),
  has_staff: z.boolean(),
})

export const dateField = z.string().regex(/^\d{4}-\d{2}-\d{2}$/, 'Ngày không đúng')
const roleKeys = ROLES.map((r) => r.key) as [string, ...string[]]
export const staffSchema = z.object({
  code: z.string().trim().max(20),
  isNew: z.boolean(),
  name: z.string().trim().min(2, 'Nhập họ tên').max(120),
  phone: z
    .string()
    .trim()
    .refine((v) => {
      const d = v.replace(/\D/g, '')
      const n = d.startsWith('84') && d.length >= 11 ? `0${d.slice(2)}` : d
      return /^0\d{9,10}$/.test(n)
    }, 'Số điện thoại phải gồm 10–11 số'),
  dept: z.string().trim().min(2, 'Nhập phòng ban').max(80),
  title: z.string().trim().max(80),
  role: z.enum(roleKeys, { message: 'Chọn vai trò' }),
  team: z.enum(['', ...TEAMS]),
  gender: z.enum(['nam', 'nu'], { message: 'Chọn giới tính (anh hoặc chị)' }),
  leader: z.boolean(),
  rate: z.number().int().min(0, 'Hoa hồng không âm').max(100000, 'Hoa hồng tối đa 100.000đ/xe'),
})
export const activeSchema = z.object({
  code: z.string().trim().min(2).max(20),
  active: z.boolean(),
  reason: z.string().trim().min(3, 'Phải ghi lý do').max(300),
})
export const codeSchema = z.object({ code: z.string().trim().min(2).max(20) })
export const accountResetSchema = z.object({
  code: z.string().trim().min(2).max(20),
  reason: z.string().trim().min(3, 'Phải ghi lý do').max(300),
})
export const pricingSchema = z.object({
  code: z
    .string()
    .trim()
    .regex(/^T\d{2}$/, 'Mã gói dạng T01…T99'),
  isNew: z.boolean(),
  name: z.string().trim().min(2, 'Nhập tên gói').max(200),
  group: z.string().trim().min(1, 'Nhập nhóm gói').max(40),
  minutes: z.number().int().min(5, 'Số phút từ 5').max(600, 'Số phút tối đa 600').nullable(),
  price: z
    .number()
    .int()
    .min(0)
    .max(100_000_000)
    .refine((n) => n % 1000 === 0, 'Giá phải là bội số của 1.000đ'),
  maxGuests: z.number().int().min(1, 'Khách tối đa từ 1').max(99),
  active: z.boolean(),
  reason: z.string().trim().min(3, 'Sửa bảng giá phải ghi lý do').max(300),
})
export const attSettingsSchema = z.object({
  start: z.string().regex(/^([01]\d|2[0-3]):[0-5]\d$/, 'Giờ vào ca dạng HH:MM'),
  grace: z.number().int().min(0).max(120, 'Cho phép trễ tối đa 120 phút'),
  radius: z.number().int().min(30, 'Bán kính từ 30 m').max(1000, 'Bán kính tối đa 1000 m'),
})
/** Ra ca không lấy được vị trí vẫn ghi được (lat/lng null); vào ca bắt buộc có vị trí (0119). */
export const checkinSchema = z
  .object({
    kind: z.enum(['vao', 'ra']),
    lat: z.number().min(-90).max(90).nullable(),
    lng: z.number().min(-180).max(180).nullable(),
    accuracy: z.number().int().min(0).max(100000).nullable(),
    /** Lý do ra ca ngoài phạm vi / không có vị trí (0119) */
    reason: z.string().trim().max(200).optional(),
  })
  .refine((v) => v.kind === 'ra' || (v.lat !== null && v.lng !== null), 'Cần bật định vị để vào ca')

export const distanceSchema = z.object({
  lat: z.number().min(-90).max(90),
  lng: z.number().min(-180).max(180),
})
