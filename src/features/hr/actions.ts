'use server'

import { revalidatePath } from 'next/cache'
import { deleteLoginAccount } from '@/features/auth/server'
import { createClient } from '@/lib/supabase/server'
import { requirePermission } from '@/shared/auth/require-permission'
import { getClaims } from '@/shared/auth/session'
import type { ActionResult } from '@/shared/errors'
import { fail, ok } from '@/shared/errors'
import {
  accountResetSchema,
  activeSchema,
  attSettingsSchema,
  checkinSchema,
  codeSchema,
  distanceSchema,
  pricingSchema,
  staffSchema,
} from './schemas'

function mapError(code: string | undefined, message: string): string {
  if (code === '42501') {
    return message.includes('MFA')
      ? 'Thao tác này cần xác thực 2 lớp: bấm vào tên bạn ở góc trên để nhập mã'
      : 'Bạn không có quyền thực hiện thao tác này'
  }
  if (code === 'P0001' && message) return message
  return 'Không thực hiện được, kiểm tra mạng rồi thử lại'
}
const first = (e: { issues: { message: string }[] }) => e.issues[0]?.message ?? 'Dữ liệu chưa đúng'
const done = () => revalidatePath('/nhan-su')

export async function saveStaffAction(input: unknown): Promise<ActionResult<{ code: string }>> {
  const parsed = staffSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const v = parsed.data
  const allowed = await requirePermission('hr.edit')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('hr_staff_save', {
    p_code: v.code,
    p_name: v.name,
    p_phone: v.phone,
    p_dept: v.dept,
    p_title: v.title,
    p_role: v.role,
    p_team: v.team || null,
    p_leader: v.leader,
    p_rate: v.rate,
    p_is_new: v.isNew,
    p_gender: v.gender,
  })
  if (error) return fail(mapError(error.code, error.message))
  done()
  return ok({ code: (data as { code?: string } | null)?.code ?? v.code })
}

export async function setStaffActiveAction(input: unknown): Promise<ActionResult> {
  const parsed = activeSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('hr.edit')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { error } = await supabase.rpc('hr_staff_set_active', {
    p_code: parsed.data.code,
    p_active: parsed.data.active,
    p_reason: parsed.data.reason,
  })
  if (error) return fail(mapError(error.code, error.message))
  done()
  return ok(undefined)
}

/** Xem mã kích hoạt: MFA + chỉ 1 lần + nhật ký. Mã không lưu ở đâu ngoài state của hộp thoại. */
export async function viewActivationCodeAction(input: unknown): Promise<ActionResult<{ code: string }>> {
  const parsed = codeSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('hr.activate_code')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('hr_activation_code', { p_code: parsed.data.code })
  if (error) return fail(mapError(error.code, error.message))
  done()
  return ok({ code: typeof data === 'string' ? data : '' })
}

export async function resetActivationAction(input: unknown): Promise<ActionResult> {
  const parsed = codeSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('hr.activate_code')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { error } = await supabase.rpc('hr_activation_reset', { p_code: parsed.data.code })
  if (error) return fail(mapError(error.code, error.message))
  done()
  return ok(undefined)
}

/**
 * Quên mật khẩu hoặc mất điện thoại xác thực 2 lớp: xoá tài khoản đăng nhập rồi cấp mã kích hoạt mới,
 * nhân viên tự đặt mật khẩu. RPC kiểm quyền + MFA + ghi nhật ký TRƯỚC, khoá máy chủ chỉ xoá đúng tài khoản RPC trả về.
 */
export async function resetAccountAction(input: unknown): Promise<ActionResult> {
  const parsed = accountResetSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('hr.activate_code')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data: userId, error } = await supabase.rpc('hr_account_reset', {
    p_code: parsed.data.code,
    p_reason: parsed.data.reason,
  })
  if (error) return fail(mapError(error.code, error.message))
  if (typeof userId !== 'string') return fail('Không cấp lại được, thử lại sau')
  if (!(await deleteLoginAccount(userId)))
    return fail('Chưa xoá được tài khoản cũ, kiểm tra mạng rồi bấm lại')
  const code = await supabase.rpc('hr_activation_reset', { p_code: parsed.data.code })
  done()
  if (code.error) return fail('Đã xoá mật khẩu cũ. Bấm "Mã kích hoạt" → "Cấp lại mã" để lấy mã mới')
  return ok(undefined)
}

export async function savePricingAction(input: unknown): Promise<ActionResult> {
  const parsed = pricingSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const v = parsed.data
  const allowed = await requirePermission('pricing.edit')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { error } = await supabase.rpc('pricing_save', {
    p_code: v.code,
    p_name: v.name,
    p_group: v.group,
    p_minutes: v.minutes,
    p_price: v.price,
    p_max_guests: v.maxGuests,
    p_active: v.active,
    p_reason: v.reason,
    p_is_new: v.isNew,
  })
  if (error) return fail(mapError(error.code, error.message))
  done()
  revalidatePath('/ban-nhanh')
  return ok(undefined)
}

export async function saveAttendanceSettingsAction(input: unknown): Promise<ActionResult> {
  const parsed = attSettingsSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('settings.general')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { error } = await supabase.rpc('attendance_settings_save', {
    p_start: parsed.data.start,
    p_grace: parsed.data.grace,
    p_radius: parsed.data.radius,
  })
  if (error) return fail(mapError(error.code, error.message))
  done()
  return ok(undefined)
}

export type CheckinResult = {
  kind: 'vao' | 'ra'
  at: string
  place: string
  distanceM: number
  lateMin: number
}

/** Điểm danh của chính mình: ai có tài khoản gắn nhân viên đều dùng được; RPC kiểm lại và tính khoảng cách ở máy chủ. */
export async function checkinAction(input: unknown): Promise<ActionResult<CheckinResult>> {
  const parsed = checkinSchema.safeParse(input)
  if (!parsed.success) return fail('Không đọc được vị trí, bật định vị rồi thử lại')
  // Không có mã quyền riêng (ai gắn nhân viên cũng điểm danh); phải đăng nhập, RPC kiểm lại nhân viên
  if (!(await getClaims())) return fail('Phiên đăng nhập đã hết, đăng nhập lại rồi điểm danh')
  const v = parsed.data
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('attendance_checkin', {
    p_kind: v.kind,
    p_lat: v.lat as number,
    p_lng: v.lng as number,
    ...(v.accuracy === null ? {} : { p_accuracy: v.accuracy }),
    ...(v.reason ? { p_reason: v.reason } : {}),
  })
  if (error) return fail(mapError(error.code, error.message))
  const r = (data ?? {}) as {
    kind?: 'vao' | 'ra'
    at?: string
    place?: string
    distance_m?: number
    late_min?: number
  }
  revalidatePath('/nhan-su')
  return ok({
    kind: r.kind ?? v.kind,
    at: r.at ?? '',
    place: r.place ?? '',
    distanceM: r.distance_m ?? 0,
    lateMin: r.late_min ?? 0,
  })
}

export type DistanceResult = { place: string; distanceM: number; radiusM: number; ok: boolean; needM: number }

/** Xem trước khoảng cách tới bãi điểm danh (máy chủ tính, không lộ toạ độ bãi, không ghi gì). */
export async function checkinDistanceAction(input: unknown): Promise<ActionResult<DistanceResult>> {
  const parsed = distanceSchema.safeParse(input)
  if (!parsed.success) return fail('Không đọc được vị trí, bật định vị rồi thử lại')
  if (!(await getClaims())) return fail('Phiên đăng nhập đã hết, đăng nhập lại rồi điểm danh')
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('attendance_distance', {
    p_lat: parsed.data.lat,
    p_lng: parsed.data.lng,
  })
  if (error) return fail(mapError(error.code, error.message))
  const r = (data ?? {}) as {
    place?: string
    distance_m?: number
    radius_m?: number
    ok?: boolean
    need_m?: number
  }
  return ok({
    place: r.place ?? '',
    distanceM: r.distance_m ?? 0,
    radiusM: r.radius_m ?? 0,
    ok: r.ok === true,
    needM: r.need_m ?? 0,
  })
}
