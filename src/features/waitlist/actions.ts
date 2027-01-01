'use server'

import { revalidatePath } from 'next/cache'
import { createClient } from '@/lib/supabase/server'
import { requirePermission } from '@/shared/auth/require-permission'
import type { ActionResult } from '@/shared/errors'
import { fail, ok } from '@/shared/errors'
import { addSchema, closeSchema, idSchema } from './schemas'
import { getWaitlist } from './server'

function mapError(code: string | undefined, message: string): string {
  if (code === '42501') return 'Bạn không có quyền thực hiện thao tác này'
  if (code === 'P0001' && message) return message
  return 'Không lưu được, kiểm tra mạng rồi thử lại'
}

export async function addWaitAction(input: unknown): Promise<ActionResult<{ seq: number }>> {
  const parsed = addSchema.safeParse(input)
  if (!parsed.success) return fail(parsed.error.issues[0]?.message ?? 'Dữ liệu chưa đúng')
  const allowed = await requirePermission('waitlist.manage')
  if (!allowed.ok) return allowed
  const v = parsed.data
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('waitlist_add', {
    p_phone: v.phone ?? null,
    p_guests: v.guests,
    p_name: v.name ?? undefined,
    p_note: v.note ?? undefined,
    p_foreign: v.foreign,
  })
  if (error) return fail(mapError(error.code, error.message))
  revalidatePath('/hang-cho')
  // Báo khách đang đứng thứ mấy lúc này, không phải số cấp trong ngày
  const id = (data as { id?: string } | null)?.id
  const { rows } = await getWaitlist()
  return ok({ seq: rows.find((r) => r.id === id)?.seq ?? rows.length })
}

/** Gọi khách: máy chủ trả SĐT đầy đủ MỘT lần (có giới hạn tần suất + nhật ký). Không lưu, không đưa vào URL. */
export async function callWaitAction(id: unknown): Promise<ActionResult<{ phone: string }>> {
  const parsed = idSchema.safeParse(id)
  if (!parsed.success) return fail(parsed.error.issues[0]?.message ?? 'Khách không hợp lệ')
  const allowed = await requirePermission('waitlist.manage')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('waitlist_call', { p_id: parsed.data })
  if (error) return fail(mapError(error.code, error.message))
  revalidatePath('/hang-cho')
  return ok({ phone: String(data ?? '') })
}

export async function closeWaitAction(input: unknown): Promise<ActionResult> {
  const parsed = closeSchema.safeParse(input)
  if (!parsed.success) return fail(parsed.error.issues[0]?.message ?? 'Dữ liệu chưa đúng')
  const allowed = await requirePermission('waitlist.manage')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { error } = await supabase.rpc('waitlist_close', {
    p_id: parsed.data.id,
    p_kind: parsed.data.kind,
    p_reason: parsed.data.reason,
  })
  if (error) return fail(mapError(error.code, error.message))
  revalidatePath('/hang-cho')
  return ok(undefined)
}
