'use server'

import { revalidatePath } from 'next/cache'
import { createClient } from '@/lib/supabase/server'
import { requirePermission } from '@/shared/auth/require-permission'
import type { ActionResult } from '@/shared/errors'
import { fail, ok } from '@/shared/errors'
import { getOrders, signPhotos } from './data/orders'
import type { OrderItem } from './domain/ticketing'
import { splitPhotos } from './domain/ticketing'
import { cancelSchema, listQuery, orderCode } from './schemas'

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

/** Link ảnh trả khách của một đơn, ký 5 phút. Quyền xem ảnh theo chính sách kho (RLS), không theo nút ẩn/hiện. */
export async function orderPhotosAction(code: unknown): Promise<ActionResult<string[]>> {
  const parsed = orderCode.safeParse(code)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('ticket.view')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase
    .from('orders')
    .select('dropoff_photos')
    .eq('code', parsed.data)
    .maybeSingle()
  if (error || !data) return fail('Không tìm thấy đơn')
  const urls = await signPhotos(splitPhotos((data as { dropoff_photos: string | null }).dropoff_photos))
  return urls.length > 0 ? ok(urls) : fail('Đơn này chưa có ảnh trả khách')
}
