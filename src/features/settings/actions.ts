'use server'

import { revalidatePath } from 'next/cache'
import { createClient } from '@/lib/supabase/server'
import { requirePermission } from '@/shared/auth/require-permission'
import type { ActionResult } from '@/shared/errors'
import { fail, ok } from '@/shared/errors'
import type { AuditRow, StaffPerms } from './domain/settings'
import {
  auditSchema,
  bankSchema,
  codeSchema,
  feedbackSchema,
  generalSchema,
  handleSchema,
  mapAudit,
  mapStaffPerms,
  overrideSchema,
  rolePermSchema,
} from './schemas'

function mapError(code: string | undefined, message: string): string {
  if (code === '42501')
    return message.includes('MFA')
      ? 'Thao tác này cần xác thực 2 lớp: bấm vào tên bạn ở góc trên để nhập mã'
      : 'Bạn không có quyền thực hiện thao tác này'
  if (code === 'P0001' && message) return message
  return 'Không thực hiện được, kiểm tra mạng rồi thử lại'
}
const first = (e: { issues: { message: string }[] }) => e.issues[0]?.message ?? 'Dữ liệu chưa đúng'
const done = () => revalidatePath('/cai-dat')

/** Lưu danh sách tài khoản ngân hàng (settings.bank_accounts + MFA). Người dùng nhập số tài khoản, không ai nhập hộ. */
export async function saveBanksAction(input: unknown): Promise<ActionResult> {
  const parsed = bankSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('settings.bank_accounts')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { error } = await supabase.rpc('bank_accounts_save', {
    p_accounts: parsed.data.accounts.map((a) => ({
      bank_code: a.bankCode,
      acc: a.acc,
      name: a.name,
      default: a.isDefault,
    })),
  })
  if (error) return fail(mapError(error.code, error.message))
  done()
  revalidatePath('/ban-nhanh')
  return ok(undefined)
}

export async function saveGeneralAction(input: unknown): Promise<ActionResult> {
  const parsed = generalSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('settings.general')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { error } = await supabase.rpc('settings_general_save', {
    p_complaint_phone: parsed.data.complaintPhone,
    p_dropoff_places: parsed.data.dropoffPlaces,
    p_overtime_grace: parsed.data.overtimeGrace,
  })
  if (error) return fail(mapError(error.code, error.message))
  done()
  return ok(undefined)
}

export async function setRolePermAction(input: unknown): Promise<ActionResult> {
  const parsed = rolePermSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('settings.roles')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const v = parsed.data
  const { error } = await supabase.rpc('role_perm_set', {
    p_role: v.role,
    p_perm: v.perm,
    p_allow: v.allow,
    p_reason: v.reason,
  })
  if (error) return fail(mapError(error.code, error.message))
  done()
  return ok(undefined)
}

export async function getStaffPermsAction(input: unknown): Promise<ActionResult<StaffPerms>> {
  const parsed = codeSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('settings.roles')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('staff_perms', { p_code: parsed.data.code })
  if (error) return fail(mapError(error.code, error.message))
  const m = mapStaffPerms(data)
  return m ? ok(m) : fail('Không đọc được quyền của nhân viên')
}

export async function setOverrideAction(input: unknown): Promise<ActionResult> {
  const parsed = overrideSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('settings.roles')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const v = parsed.data
  const { error } = await supabase.rpc('staff_override_set', {
    p_code: v.code,
    p_perm: v.perm,
    p_effect: v.effect,
    p_reason: v.reason,
  })
  if (error) return fail(mapError(error.code, error.message))
  done()
  return ok(undefined)
}

export async function searchAuditAction(input: unknown): Promise<ActionResult<AuditRow[]>> {
  const parsed = auditSchema.safeParse(input)
  if (!parsed.success) return fail('Bộ lọc nhật ký chưa đúng')
  const allowed = await requirePermission('audit.view')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const v = parsed.data
  const { data, error } = await supabase.rpc('audit_search', {
    p_tbl: v.tbl || null,
    p_key: v.key || null,
    p_actor: v.actor || null,
    p_from: v.from || null,
    p_to: v.to || null,
    p_limit: 100,
  })
  if (error) return fail(mapError(error.code, error.message))
  const rows = mapAudit(data)
  return rows ? ok(rows) : fail('Không đọc được nhật ký')
}

export async function createFeedbackAction(input: unknown): Promise<ActionResult> {
  const parsed = feedbackSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('quality.create')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const v = parsed.data
  const { error } = await supabase.rpc('feedback_create', {
    p_kind: v.kind,
    p_stars: v.stars,
    p_order: v.order || null,
    p_vehicle: v.vehicle || null,
    p_driver: v.driver || null,
    p_content: v.content,
  })
  if (error) return fail(mapError(error.code, error.message))
  done()
  return ok(undefined)
}

export async function handleFeedbackAction(input: unknown): Promise<ActionResult> {
  const parsed = handleSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('quality.manage')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const v = parsed.data
  const { error } = await supabase.rpc('feedback_handle', {
    p_id: v.id,
    p_status: v.status,
    p_resolution: v.resolution,
  })
  if (error) return fail(mapError(error.code, error.message))
  done()
  return ok(undefined)
}
