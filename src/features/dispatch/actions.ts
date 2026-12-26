'use server'

import { revalidatePath } from 'next/cache'
import { createClient } from '@/lib/supabase/server'
import { requirePermission } from '@/shared/auth/require-permission'
import type { ActionResult } from '@/shared/errors'
import { fail, ok } from '@/shared/errors'
import type { TripPreview } from './domain/dispatch'
import {
  cancelRequestSchema,
  completeSchema,
  decideSchema,
  mapPreview,
  orderCodeSchema,
  startManualSchema,
  waiveRequestSchema,
} from './schemas'

function mapError(code: string | undefined, message: string): string {
  if (code === '42501') return 'Bạn không có quyền thực hiện thao tác này'
  if (code === 'P0001' && message) return message
  return 'Không thực hiện được, kiểm tra mạng rồi thử lại'
}

const first = (e: { issues: { message: string }[] }) => e.issues[0]?.message ?? 'Dữ liệu chưa đúng'
const done = () => {
  revalidatePath('/dieu-xe')
  revalidatePath('/yeu-cau-nhan-vien')
  revalidatePath('/xin-duyet')
  revalidatePath('/lai-xe')
  revalidatePath('/ban-nhanh')
}

/** Lái xe không quét được vé: quầy cho lái xe đã nhận xe chạy chuyến này, có lý do (máy chủ ghi nhật ký). */
export async function startManualAction(input: unknown): Promise<ActionResult> {
  const parsed = startManualSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('dispatch.assign')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { error } = await supabase.rpc('order_start_manual', {
    p_code: parsed.data.code,
    p_driver: parsed.data.driver,
    p_reason: parsed.data.reason,
  })
  if (error) return fail(mapError(error.code, error.message))
  done()
  return ok(undefined)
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

export type TripDone = {
  code: string
  overtimeMin: number
  overtimeAmount: number
  amount: number
  /** Quầy xin miễn vượt mức → chuyến đã hoàn tất nhưng còn tạm thu đủ, chờ người thứ hai duyệt. */
  pendingApproval: boolean
  waiveAmount: number
}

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
  const r = (data ?? {}) as {
    overtime_min?: number
    overtime_amount?: number
    amount?: number
    pending_approval?: boolean
    waive_amount?: number
  }
  return ok({
    code: parsed.data.code,
    overtimeMin: r.overtime_min ?? 0,
    overtimeAmount: r.overtime_amount ?? 0,
    amount: r.amount ?? 0,
    pendingApproval: r.pending_approval ?? false,
    waiveAmount: r.waive_amount ?? 0,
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

/** Duyệt / từ chối đề nghị miễn bù giờ. Người đề nghị không tự duyệt (máy chủ kiểm). */
export async function decideWaiveAction(input: unknown): Promise<ActionResult<{ approved: boolean }>> {
  const parsed = decideSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('dispatch.overtime_waive')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { error } = await supabase.rpc('overtime_waive_decide', {
    p_code: parsed.data.code,
    p_approve: parsed.data.approve,
    ...(parsed.data.note ? { p_note: parsed.data.note } : {}),
  })
  if (error) return fail(mapError(error.code, error.message))
  done()
  return ok({ approved: parsed.data.approve })
}

/** Điều hành / giám đốc miễn, giảm bù giờ SAU chuyến, trước khi quầy thu tiền. Quầy không có quyền này (chủ chốt 25/12/2026). */
export async function requestWaiveAction(
  input: unknown,
): Promise<ActionResult<{ applied: boolean; pendingApproval: boolean; remaining: number }>> {
  const parsed = waiveRequestSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('dispatch.overtime_waive')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('overtime_waive_request', {
    p_code: parsed.data.code,
    p_amount: parsed.data.amount,
    p_reason: parsed.data.reason,
  })
  if (error) return fail(mapError(error.code, error.message))
  done()
  const r = (data ?? {}) as { applied?: boolean; pending_approval?: boolean; remaining?: number }
  return ok({
    applied: r.applied ?? false,
    pendingApproval: r.pending_approval ?? false,
    remaining: r.remaining ?? 0,
  })
}

/**
 * Quầy nhắn người có quyền miễn xin hủy TOÀN BỘ bù giờ của chuyến (bất khả kháng, chủ chốt 26/12/2026).
 * Tiền chưa đổi cho tới khi được đồng ý; người vốn có quyền miễn bấm thì hủy luôn (máy chủ quyết).
 */
export async function askCancelOvertimeAction(input: unknown): Promise<ActionResult<{ applied: boolean }>> {
  const parsed = cancelRequestSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission(['dispatch.overtime_request', 'dispatch.overtime_waive'])
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('overtime_cancel_request', {
    p_code: parsed.data.code,
    p_reason: parsed.data.reason,
  })
  if (error) return fail(mapError(error.code, error.message))
  done()
  return ok({ applied: (data as { applied?: boolean } | null)?.applied ?? false })
}

/** Khách chịu trả tiền trong lúc chờ: quầy rút yêu cầu rồi thu bình thường. */
export async function withdrawCancelAction(input: unknown): Promise<ActionResult> {
  const parsed = cancelRequestSchema.pick({ code: true }).safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission(['dispatch.overtime_request', 'dispatch.overtime_waive'])
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { error } = await supabase.rpc('overtime_cancel_withdraw', { p_code: parsed.data.code })
  if (error) return fail(mapError(error.code, error.message))
  done()
  return ok(undefined)
}

/** Số yêu cầu đang chờ người đang đăng nhập trả lời (nút báo trên đầu trang hỏi lại định kỳ). Chỉ đọc. */
export async function countRequestsAction(): Promise<ActionResult<{ count: number }>> {
  const allowed = await requirePermission('dispatch.overtime_waive')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('waive_pending')
  if (error) return fail(mapError(error.code, error.message))
  return ok({ count: Array.isArray(data) ? data.length : 0 })
}
