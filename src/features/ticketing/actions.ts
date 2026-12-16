'use server'

import { revalidatePath } from 'next/cache'
import { createClient } from '@/lib/supabase/server'
import { requirePermission } from '@/shared/auth/require-permission'
import type { ActionResult } from '@/shared/errors'
import { fail, ok } from '@/shared/errors'
import { getOrders, signPhotos } from './data/orders'
import type { OrderItem, OrderPhotos } from './domain/ticketing'
import { splitPhotos } from './domain/ticketing'
import { cancelSchema, changeSchema, listQuery, orderCode } from './schemas'

function mapError(code: string | undefined, message: string): string {
  if (code === '42501') return 'Bạn không có quyền thực hiện thao tác này'
  if (code === 'P0001' && message) return message
  return 'Không thực hiện được, kiểm tra mạng rồi thử lại'
}
const first = (e: { issues: { message: string }[] }) => e.issues[0]?.message ?? 'Dữ liệu chưa đúng'

/** Tra cứu (3 số cuối SĐT / tên / mã đơn). Chữ tra không đi qua URL (AGENTS 9); kết quả chỉ có SĐT đã che. */
export async function searchOrdersAction(input: unknown): Promise<ActionResult<OrderItem[]>> {
  const parsed = listQuery.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('ticket.view')
  if (!allowed.ok) return allowed
  const rows = await getOrders(parsed.data)
  return rows ? ok(rows) : fail('Tra quá nhanh hoặc mất mạng, chờ một chút rồi tra lại')
}

/** Khách dọc đường lái xe thu tiền mặt: người có quyền thu tiền bấm đã nhận tiền (máy chủ kiểm đúng loại đơn, chưa thu, chưa hủy). */
export async function roadCashReceivedAction(code: unknown): Promise<ActionResult> {
  const parsed = orderCode.safeParse(code)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('finance.mark_paid')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { error } = await supabase.rpc('road_cash_received', { p_code: parsed.data })
  if (error) return fail(mapError(error.code, error.message))
  revalidatePath('/ban-ve')
  revalidatePath('/dieu-xe')
  return ok(undefined)
}

/** Hủy đơn: quyền ticket.cancel, bắt buộc lý do; không hủy đơn Hoàn tất (máy chủ kiểm). */
export async function cancelOrderAction(
  input: unknown,
): Promise<ActionResult<{ paid: boolean; amount: number }>> {
  const parsed = cancelSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('ticket.cancel')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('order_cancel', {
    p_code: parsed.data.code,
    p_reason: parsed.data.reason,
  })
  if (error) return fail(mapError(error.code, error.message))
  revalidatePath('/ban-ve')
  revalidatePath('/dieu-xe')
  revalidatePath('/ban-nhanh')
  revalidatePath('/lai-xe')
  const r = (data ?? {}) as { paid?: boolean; amount?: number }
  return ok({ paid: r.paid ?? false, amount: r.amount ?? 0 })
}

/** Link ảnh hai đầu của một đơn (vé lúc đón + khách xuống xe), ký 5 phút. Quyền xem theo chính sách kho (RLS). */
export async function orderPhotosAction(code: unknown): Promise<ActionResult<OrderPhotos>> {
  const parsed = orderCode.safeParse(code)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('ticket.view')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase
    .from('orders')
    .select('dropoff_photos,pickup_photos')
    .eq('code', parsed.data)
    .maybeSingle()
  if (error || !data) return fail('Không tìm thấy đơn')
  const row = data as { dropoff_photos: string | null; pickup_photos: string | null }
  const [pickup, dropoff] = await Promise.all([
    signPhotos(splitPhotos(row.pickup_photos)),
    signPhotos(splitPhotos(row.dropoff_photos)),
  ])
  return pickup.length + dropoff.length > 0 ? ok({ pickup, dropoff }) : fail('Đơn này chưa có ảnh')
}

export type ChangeResult = {
  oldAmount: number
  newAmount: number
  delta: number
  vehicles: number
  reassigned: boolean
}

/** Đổi gói / số khách đơn chưa chạy. Tiền do máy chủ tính; giảm tiền (hoàn khách) chỉ người có ticket.cancel. */
export async function changeOrderAction(input: unknown): Promise<ActionResult<ChangeResult>> {
  const parsed = changeSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('ticket.change')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('order_change', {
    p_code: parsed.data.code,
    p_reason: parsed.data.reason,
    ...(parsed.data.routeCode ? { p_route_code: parsed.data.routeCode } : {}),
    ...(parsed.data.guests !== undefined ? { p_guests: parsed.data.guests } : {}),
    ...(parsed.data.payment ? { p_payment: parsed.data.payment } : {}),
  })
  if (error) {
    if (error.code === '42501')
      return fail('Giảm tiền / hoàn khách chỉ Giám đốc làm được — nhờ Giám đốc đổi đơn này')
    return fail(mapError(error.code, error.message))
  }
  revalidatePath('/ban-ve')
  revalidatePath('/dieu-xe')
  revalidatePath('/ban-nhanh')
  revalidatePath('/lai-xe')
  const r = (data ?? {}) as {
    old_amount?: number
    new_amount?: number
    delta?: number
    vehicles?: number
    reassigned?: boolean
  }
  return ok({
    oldAmount: r.old_amount ?? 0,
    newAmount: r.new_amount ?? 0,
    delta: r.delta ?? 0,
    vehicles: r.vehicles ?? 1,
    reassigned: r.reassigned ?? false,
  })
}
