'use server'

import { revalidatePath } from 'next/cache'
import { createClient } from '@/lib/supabase/server'
import { requirePermission } from '@/shared/auth/require-permission'
import type { ActionResult } from '@/shared/errors'
import { fail, ok } from '@/shared/errors'
import type { LookupRow } from './domain/board'
import {
  carCodeSchema,
  collectSchema,
  coverSchema,
  eventIdSchema,
  faultSchema,
  groupAnswerSchema,
  groupInviteSchema,
  lookupPayload,
  lookupQuery,
  photoSchema,
  placeSchema,
  roadSchema,
  setStateSchema,
  takeCarSchema,
  tokenSchema,
} from './schemas'

function mapError(code: string | undefined, message: string): string {
  if (code === '42501') return 'Bạn không có quyền thực hiện thao tác này'
  if (code === 'P0001' && message) return message
  return 'Không thực hiện được, kiểm tra mạng rồi thử lại'
}

const first = (e: { issues: { message: string }[] }) => e.issues[0]?.message ?? 'Dữ liệu chưa đúng'
const done = () => revalidatePath('/lai-xe')

export async function takeCarAction(input: unknown): Promise<ActionResult> {
  const parsed = takeCarSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('queue.self')
  if (!allowed.ok) return allowed
  const v = parsed.data
  const supabase = await createClient()
  const { error } = await supabase.rpc('driver_take_car', {
    p_car: v.car,
    p_reason: v.reason ?? null,
  })
  if (error) return fail(mapError(error.code, error.message))
  done()
  return ok(undefined)
}

/** Nhận chuyến: lái xe quét mã QR trên vé. Máy chủ kiểm xe đã nhận, vé còn chờ, chưa xe nào nhận (AGENTS 21). */
export async function startTripAction(token: unknown, viaGallery = false): Promise<ActionResult> {
  const parsed = tokenSchema.safeParse(token)
  if (!parsed.success) return fail('Mã này không phải vé của công ty')
  const allowed = await requirePermission('queue.self')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { error } = await supabase.rpc('driver_start', {
    p_token: parsed.data,
    p_gallery: viaGallery === true,
  })
  if (error) return fail(mapError(error.code, error.message))
  done()
  return ok(undefined)
}

/** Lái xe quét đầu tiên của đoàn mời lái xe đi cùng. Máy chủ kiểm: xe rảnh, đủ số xe còn thiếu. */
export async function groupInviteAction(drivers: unknown): Promise<ActionResult<{ invited: number }>> {
  const parsed = groupInviteSchema.safeParse(drivers)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('queue.self')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('driver_group_invite', { p_drivers: parsed.data })
  if (error) return fail(mapError(error.code, error.message))
  done()
  const invited = (data as { invited?: number } | null)?.invited ?? parsed.data.length
  return ok({ invited })
}

/** Lái xe được mời trả lời. Đồng ý thì máy chủ gắn vé còn chờ của đoàn vào xe của mình. */
export async function groupAnswerAction(
  input: unknown,
): Promise<ActionResult<{ result: 'accepted' | 'declined' | 'expired' | 'full' }>> {
  const parsed = groupAnswerSchema.safeParse(input)
  if (!parsed.success) return fail('Lời mời không hợp lệ')
  const allowed = await requirePermission('queue.self')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('driver_group_answer', {
    p_invite: parsed.data.id,
    p_accept: parsed.data.accept,
  })
  if (error) return fail(mapError(error.code, error.message))
  done()
  const result = (data as { result?: string } | null)?.result
  if (result === 'accepted' || result === 'declined' || result === 'expired' || result === 'full') {
    return ok({ result })
  }
  return fail('Không đọc được kết quả, tải lại trang')
}

/** Lái xe ghi đã thu tiền bù giờ (số tiền do máy chủ giữ, client chỉ chọn cách khách trả). */
export async function collectOvertimeAction(input: unknown): Promise<ActionResult> {
  const parsed = collectSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('queue.self')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { error } = await supabase.rpc('driver_collect_overtime', {
    p_code: parsed.data.code,
    p_method: parsed.data.method,
  })
  if (error) return fail(mapError(error.code, error.message))
  done()
  return ok(undefined)
}

/** Sau khi ảnh đã nằm trong kho riêng tư: gắn vào đơn (máy chủ NỐI THÊM, không ghi đè). */
export async function attachPhotoAction(input: unknown): Promise<ActionResult> {
  const parsed = photoSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('queue.self')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { error } = await supabase.rpc('order_add_dropoff_photo', {
    p_code: parsed.data.orderCode,
    p_path: parsed.data.path,
  })
  if (error) return fail(mapError(error.code, error.message))
  return ok(undefined)
}

/**
 * Lái xe xem SĐT của đơn mình ĐANG GIỮ (chủ chốt 04/12/2026). Mỗi lần bấm là một lần gọi, máy chủ giới hạn
 * tần suất và ghi nhật ký. Số chỉ nằm trong kết quả này: không vào URL, log hay cache (AGENTS 9).
 */
export async function customerPhoneAction(): Promise<ActionResult<{ phone: string }>> {
  const allowed = await requirePermission('queue.self')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('driver_customer_phone')
  if (error) return fail(mapError(error.code, error.message))
  return ok({ phone: typeof data === 'string' ? data : '' })
}

export type DropoffResult = {
  busy: boolean
  trips: number
  finished: boolean
  overtimeMin: number
  overtimeAmount: number
}

export async function dropoffAction(place: unknown): Promise<ActionResult<DropoffResult>> {
  const parsedPlace = placeSchema.safeParse(place)
  if (!parsedPlace.success) return fail(first(parsedPlace.error))
  const allowed = await requirePermission('queue.self')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('driver_dropoff', { p_place: parsedPlace.data })
  if (error) return fail(mapError(error.code, error.message))
  const r = (data ?? {}) as Record<string, unknown>
  done()
  return ok({
    busy: r.busy === true,
    trips: Number(r.trips ?? 0),
    finished: r.finished === true,
    overtimeMin: Number(r.overtime_min ?? 0),
    overtimeAmount: Number(r.overtime_amount ?? 0),
  })
}

export async function setStateAction(input: unknown): Promise<ActionResult<{ carLost: boolean }>> {
  const parsed = setStateSchema.safeParse(input)
  if (!parsed.success) return fail('Trạng thái không hợp lệ')
  const allowed = await requirePermission('queue.self')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('driver_set_state', { p_state: parsed.data })
  if (error) return fail(mapError(error.code, error.message))
  done()
  return ok({ carLost: (data as { car_lost?: boolean } | null)?.car_lost === true })
}

export async function reportFaultAction(input: unknown): Promise<ActionResult> {
  const parsed = faultSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('queue.self')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { error } = await supabase.rpc('driver_report_fault', { p_description: parsed.data.description })
  if (error) return fail(mapError(error.code, error.message))
  done()
  return ok(undefined)
}

export async function coverAction(input: unknown): Promise<ActionResult> {
  const parsed = coverSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('queue.self')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { error } = await supabase.rpc('driver_cover', { p_for: parsed.data.staff })
  if (error) return fail(mapError(error.code, error.message))
  done()
  return ok(undefined)
}

export async function confirmEventAction(id: unknown): Promise<ActionResult> {
  const parsed = eventIdSchema.safeParse(id)
  if (!parsed.success) return fail('Mục nhật ký không hợp lệ')
  const allowed = await requirePermission('queue.confirm_swap')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { error } = await supabase.rpc('event_confirm', { p_id: parsed.data })
  if (error) return fail(mapError(error.code, error.message))
  done()
  return ok(undefined)
}

export async function markCarReadyAction(car: unknown): Promise<ActionResult> {
  const parsed = carCodeSchema.safeParse(car)
  if (!parsed.success) return fail('Mã xe không hợp lệ')
  const allowed = await requirePermission('fleet.edit')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { error } = await supabase.rpc('vehicle_mark_ready', { p_car: parsed.data })
  if (error) return fail(mapError(error.code, error.message))
  done()
  return ok(undefined)
}

/** Khách dọc đường: không cần quầy duyệt. Máy chủ tạo đơn, lái xe thu tiền mặt rồi về nộp quầy. */
export async function roadOrderAction(
  input: unknown,
): Promise<ActionResult<{ code: string; amount: number }>> {
  const parsed = roadSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('queue.self')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('driver_road_order', {
    p_guests: parsed.data.guests,
    p_route: parsed.data.route,
    p_note: parsed.data.note ?? null,
  })
  if (error) return fail(mapError(error.code, error.message))
  const r = (data ?? {}) as { code?: string; amount?: number }
  done()
  return ok({ code: r.code ?? '', amount: Number(r.amount ?? 0) })
}

/** Lái xe đã đọc thông báo (vd đơn bị hủy lúc đang ra đón). */
export async function ackNoticeAction(): Promise<ActionResult> {
  const allowed = await requirePermission('queue.self')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { error } = await supabase.rpc('driver_ack_notice')
  if (error) return fail(mapError(error.code, error.message))
  done()
  return ok(undefined)
}

/** Khách phàn nàn: tra 3 số cuối SĐT (hoặc mã vé) ra xe nào, lái xe nào chạy. SĐT gửi qua Server Action, kết quả chỉ dạng che. */
export async function tripLookupAction(q: unknown): Promise<ActionResult<LookupRow[]>> {
  const parsed = lookupQuery.safeParse(q)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission(['queue.self', 'queue.reorder', 'queue.view', 'ticket.view'])
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('trip_lookup', { p_q: parsed.data })
  if (error) return fail(mapError(error.code, error.message))
  const p = lookupPayload.safeParse(data)
  if (!p.success) return fail('Không đọc được kết quả tra, thử lại')
  return ok(
    p.data.rows.map((r) => ({
      code: r.code,
      createdAt: r.created_at,
      status: r.status,
      phoneMasked: r.phone_masked ?? '',
      routeName: r.route_name ?? '',
      guests: r.guests,
      cars: r.cars ?? '',
      drivers: r.drivers ?? '',
      startedAt: r.started_at,
      dropoffAt: r.dropoff_at,
      dropoffPlace: r.dropoff_place ?? '',
      counter: r.counter ?? '',
    })),
  )
}

/** Xe về tới bãi Thái Hòa: lái xe báo để hết nhãn "Đang về bãi". Máy chủ chỉ đổi xe của chính người bấm. */
export async function arrivedAction(): Promise<ActionResult> {
  const allowed = await requirePermission('queue.self')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { error } = await supabase.rpc('driver_arrived')
  if (error) return fail(mapError(error.code, error.message))
  done()
  return ok(undefined)
}
