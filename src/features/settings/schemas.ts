import { z } from 'zod'
import {
  type AuditRow,
  BANKS,
  type Feedback,
  type Matrix,
  type SettingsData,
  type StaffPerms,
} from './domain/settings'

const bankCodes = BANKS.map((b) => b[0]) as [string, ...string[]]
const settings = z.object({
  complaint_phone: z.string(),
  dropoff_places: z.string(),
  overtime_grace_min: z.union([z.string(), z.number()]),
  banks: z.array(
    z.object({ bank_code: z.string(), acc: z.string(), name: z.string(), default: z.boolean().nullish() }),
  ),
})
export function mapSettings(raw: unknown): SettingsData | null {
  const p = settings.safeParse(raw)
  if (!p.success) return null
  const d = p.data
  return {
    general: {
      complaintPhone: d.complaint_phone,
      dropoffPlaces: d.dropoff_places,
      overtimeGrace: Number(d.overtime_grace_min) || 0,
    },
    banks: d.banks.map((b) => ({
      bankCode: b.bank_code,
      acc: b.acc,
      name: b.name,
      isDefault: b.default ?? false,
    })),
  }
}

const matrix = z.object({
  permissions: z.array(
    z.object({ key: z.string(), module: z.string(), name: z.string(), sensitive: z.boolean() }),
  ),
  roles: z.array(
    z.object({ key: z.string(), name: z.string(), locked: z.boolean(), perms: z.array(z.string()) }),
  ),
})
export const mapMatrix = (raw: unknown): Matrix | null => {
  const p = matrix.safeParse(raw)
  return p.success ? p.data : null
}

const sp = z.object({
  code: z.string(),
  name: z.string(),
  role: z.string(),
  active: z.boolean(),
  overrides: z.record(z.string(), z.enum(['allow', 'deny'])),
  effective: z.array(z.string()),
})
export const mapStaffPerms = (raw: unknown): StaffPerms | null => {
  const p = sp.safeParse(raw)
  return p.success ? p.data : null
}

const audit = z.array(
  z.object({
    id: z.number(),
    at: z.string(),
    actor: z.string().nullable(),
    actor_name: z.string().nullable(),
    role: z.string().nullable(),
    tbl: z.string(),
    key: z.string().nullable(),
    op: z.string(),
    old: z.unknown(),
    new: z.unknown(),
  }),
)
export function mapAudit(raw: unknown): AuditRow[] | null {
  const p = audit.safeParse(raw)
  if (!p.success) return null
  return p.data.map((r) => ({
    id: r.id,
    at: r.at,
    actor: r.actor ?? '',
    actorName: r.actor_name ?? '',
    role: r.role ?? '',
    tbl: r.tbl,
    key: r.key ?? '',
    op: r.op,
    old: r.old,
    nu: r.new,
  }))
}

const fb = z.array(
  z.object({
    id: z.number(),
    at: z.string(),
    kind: z.string(),
    stars: z.number().nullable(),
    order: z.string().nullable(),
    vehicle: z.string().nullable(),
    driver: z.string().nullable(),
    driver_name: z.string().nullable(),
    content: z.string(),
    status: z.string(),
    by: z.string().nullable(),
    handled_by: z.string().nullable(),
    handled_at: z.string().nullable(),
    resolution: z.string().nullable(),
  }),
)
export function mapFeedback(raw: unknown): Feedback[] | null {
  const p = fb.safeParse(raw)
  if (!p.success) return null
  return p.data.map((r) => ({
    id: r.id,
    at: r.at,
    kind: r.kind,
    stars: r.stars,
    order: r.order ?? '',
    vehicle: r.vehicle ?? '',
    driver: r.driver ?? '',
    driverName: r.driver_name ?? '',
    content: r.content,
    status: r.status,
    by: r.by ?? '',
    handledBy: r.handled_by ?? '',
    handledAt: r.handled_at,
    resolution: r.resolution ?? '',
  }))
}

export const bankSchema = z.object({
  accounts: z
    .array(
      z.object({
        bankCode: z.enum(bankCodes, { message: 'Chọn ngân hàng trong danh sách' }),
        acc: z
          .string()
          .trim()
          .regex(/^\d{6,20}$/, 'Số tài khoản gồm 6–20 chữ số'),
        name: z.string().trim().min(3, 'Tên chủ tài khoản tối thiểu 3 ký tự').max(60),
        isDefault: z.boolean(),
      }),
    )
    .max(5, 'Tối đa 5 tài khoản')
    .refine(
      (a) => a.length === 0 || a.filter((x) => x.isDefault).length === 1,
      'Chọn đúng một tài khoản mặc định',
    ),
})
export const generalSchema = z.object({
  complaintPhone: z
    .string()
    .trim()
    .regex(/^[0-9 ().+-]*$/, 'Số điện thoại chỉ gồm chữ số')
    .max(20),
  dropoffPlaces: z.string().max(1000),
  overtimeGrace: z.number().int().min(0, 'Từ 0').max(60, 'Tối đa 60 phút'),
})
const reason = z.string().trim().min(3, 'Đổi phân quyền phải ghi lý do').max(300)
export const rolePermSchema = z.object({
  role: z.string().min(2).max(30),
  perm: z.string().min(3).max(60),
  allow: z.boolean(),
  reason,
})
export const overrideSchema = z.object({
  code: z.string().min(2).max(20),
  perm: z.string().min(3).max(60),
  effect: z.enum(['allow', 'deny', 'inherit']),
  reason,
})
export const codeSchema = z.object({ code: z.string().trim().min(2).max(20) })
export const auditSchema = z.object({
  tbl: z.string().trim().max(60),
  key: z.string().trim().max(60),
  actor: z.string().trim().max(20),
  from: z.string().regex(/^(\d{4}-\d{2}-\d{2})?$/),
  to: z.string().regex(/^(\d{4}-\d{2}-\d{2})?$/),
})
export const feedbackSchema = z.object({
  kind: z.enum(['khen', 'gop_y', 'su_co', 'that_lac'], { message: 'Chọn loại phản hồi' }),
  stars: z.number().int().min(1).max(5).nullable(),
  order: z.string().trim().max(40),
  vehicle: z.string().trim().max(20),
  driver: z.string().trim().max(20),
  content: z.string().trim().min(3, 'Nhập nội dung phản hồi').max(1000),
})
export const handleSchema = z.object({
  id: z.number().int().positive(),
  status: z.enum(['moi', 'dang_xu_ly', 'da_xu_ly']),
  resolution: z.string().trim().max(500),
})
