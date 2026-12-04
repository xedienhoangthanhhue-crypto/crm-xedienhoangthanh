'use server'

import { revalidatePath } from 'next/cache'
import { createClient } from '@/lib/supabase/server'
import { requirePermission } from '@/shared/auth/require-permission'
import type { ActionResult } from '@/shared/errors'
import { fail, ok } from '@/shared/errors'
import type { TripPreview } from './domain/dispatch'
import { assignSchema, completeSchema, mapPreview, orderCodeSchema } from './schemas'

function mapError(code: string | undefined, message: string): string {
  if (code === '42501') return 'Bạn không có quyền thực hiện thao tác này'
  if (code === 'P0001' && message) return message
  return 'Không thực hiện được, kiểm tra mạng rồi thử lại'
}

const first = (e: { issues: { message: string }[] }) => e.issues[0]?.message ?? 'Dữ liệu chưa đúng'
const done = () => {
  revalidatePath('/dieu-xe')
  revalidatePath('/lai-xe')
  revalidatePath('/ban-nhanh')
}

/** Giao xe tay cho đơn đang chờ. Xe vừa bị quầy khác giao → máy chủ báo rõ. */
export async function assignCarsAction(input: unknown): Promise<ActionResult<{ cars: string }>> {
  const parsed = assignSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('dispatch.assign')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('assign_cars', {
    p_code: parsed.data.code,
    p_cars: parsed.data.cars,
  })
  if (error) return fail(mapError(error.code, error.message))
  done()
  const cars = (data as { cars?: string } | null)?.cars ?? parsed.data.cars.join(', ')
  return ok({ cars })
}

/** Số liệu cho hộp "khách đi quá giờ" — máy chủ tính, client chỉ hiển thị. */
export async function previewTripAction(code: unknown): Promise<ActionResult<TripPreview>> {
  const parsed = orderCodeSchema.safeParse(code)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('dispatch.complete')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('trip_preview', { p_code: parsed.data })
  if (error) return fail(mapError(error.code, error.message))
  const preview = mapPreview(data)
  return preview ? ok(preview) : fail('Không đọc được số liệu bù giờ, thử lại')
}

export type TripDone = { code: string; overtimeMin: number; overtimeAmount: number; amount: number }

/** XE VỀ: máy chủ lưu xong mới trả xe / lái xe; trả về đúng số bù giờ đã chốt để in phiếu. */
export async function completeTripAction(input: unknown): Promise<ActionResult<TripDone>> {
  const parsed = completeSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('dispatch.complete')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('complete_trip', {
    p_code: parsed.data.code,
    ...(parsed.data.overtime === undefined ? {} : { p_overtime: parsed.data.overtime }),
    ...(parsed.data.reason ? { p_reason: parsed.data.reason } : {}),
  })
  if (error) return fail(mapError(error.code, error.message))
  done()
  const r = (data ?? {}) as { overtime_min?: number; overtime_amount?: number; amount?: number }
  return ok({
    code: parsed.data.code,
    overtimeMin: r.overtime_min ?? 0,
    overtimeAmount: r.overtime_amount ?? 0,
    amount: r.amount ?? 0,
  })
}

export async function roadCashReceivedAction(code: unknown): Promise<ActionResult> {
  const parsed = orderCodeSchema.safeParse(code)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('finance.mark_paid')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { error } = await supabase.rpc('road_cash_received', { p_code: parsed.data })
  if (error) return fail(mapError(error.code, error.message))
  done()
  return ok(undefined)
}
