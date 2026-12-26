'use server'

import { revalidatePath } from 'next/cache'
import { createClient } from '@/lib/supabase/server'
import { requirePermission } from '@/shared/auth/require-permission'
import type { ActionResult } from '@/shared/errors'
import { fail, ok } from '@/shared/errors'
import { arrivedResult, arrivedSchema, importSchema, retireSchema, saveSchema, statusSchema } from './schemas'

function mapError(code: string | undefined, message: string): string {
  if (code === '42501') return 'Bạn không có quyền thực hiện thao tác này'
  if (code === 'P0001' && message) return message
  return 'Không thực hiện được, kiểm tra mạng rồi thử lại'
}
const first = (e: { issues: { message: string }[] }) => e.issues[0]?.message ?? 'Dữ liệu chưa đúng'
const done = () => {
  revalidatePath('/doi-xe')
  revalidatePath('/dieu-xe')
}

/** Thêm xe mới hoặc sửa xe (quyền fleet.edit). Không đổi số hiệu xe đã có. */
export async function saveVehicleAction(input: unknown): Promise<ActionResult<{ code: string }>> {
  const parsed = saveSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('fleet.edit')
  if (!allowed.ok) return allowed
  const v = parsed.data
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('fleet_save', {
    p_code: v.code,
    p_plate: v.plate,
    p_seats: v.seats,
    p_status: v.status,
    p_driver: v.driver,
    p_note: v.note,
    ...(v.nextMaint ? { p_next_maint: v.nextMaint } : {}),
    p_is_new: v.isNew,
  })
  if (error) return fail(mapError(error.code, error.message))
  done()
  return ok({ code: (data as { code?: string } | null)?.code ?? v.code })
}

/** Đổi trạng thái Sẵn sàng / Đang sạc / Bảo trì. Máy chủ từ chối xe đang chạy. */
export async function setVehicleStatusAction(input: unknown): Promise<ActionResult> {
  const parsed = statusSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowedEdit = await requirePermission('fleet.edit')
  if (!allowedEdit.ok) {
    const allowedAssign = await requirePermission('dispatch.assign')
    if (!allowedAssign.ok) return allowedAssign
  }
  const supabase = await createClient()
  const { error } = await supabase.rpc('fleet_set_status', {
    p_code: parsed.data.code,
    p_status: parsed.data.status,
  })
  if (error) return fail(mapError(error.code, error.message))
  done()
  return ok(undefined)
}

/** Ngừng xe (không xoá cứng, có lý do). */
export async function retireVehicleAction(input: unknown): Promise<ActionResult> {
  const parsed = retireSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('fleet.edit')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { error } = await supabase.rpc('fleet_retire', {
    p_code: parsed.data.code,
    p_reason: parsed.data.reason,
  })
  if (error) return fail(mapError(error.code, error.message))
  done()
  return ok(undefined)
}

/** Nhập nhiều xe: chỉ THÊM, bỏ qua xe trùng. */
export async function importVehiclesAction(
  input: unknown,
): Promise<ActionResult<{ added: number; skipped: number }>> {
  const parsed = importSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('fleet.edit')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('fleet_import', { p_rows: parsed.data.rows })
  if (error) return fail(mapError(error.code, error.message))
  done()
  const r = (data ?? {}) as { added?: number; skipped?: number }
  return ok({ added: r.added ?? 0, skipped: r.skipped ?? 0 })
}

/** GPS thấy xe đã đứng ở bãi Thái Hòa → ghi xe về bãi. Quầy / điều hành / giám đốc: mọi xe; lái xe: chỉ xe đang giữ. */
export async function gpsArrivedAction(input: unknown): Promise<ActionResult<{ cars: string[] }>> {
  const parsed = arrivedSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission(['fleet.gps', 'queue.self'])
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('cars_arrived_by_gps', {
    p_cars: parsed.data.cars.map((c) => ({ code: c.code, at: new Date(c.at).toISOString() })),
  })
  if (error) return fail(mapError(error.code, error.message))
  const res = arrivedResult.safeParse(data)
  const cars = res.success ? res.data.cars : []
  if (cars.length > 0) {
    done()
    revalidatePath('/lai-xe')
  }
  return ok({ cars })
}
