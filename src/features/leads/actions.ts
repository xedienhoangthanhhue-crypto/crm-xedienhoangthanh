'use server'

import { revalidatePath } from 'next/cache'
import { createClient } from '@/lib/supabase/server'
import { requirePermission } from '@/shared/auth/require-permission'
import type { ActionResult } from '@/shared/errors'
import { fail, ok } from '@/shared/errors'
import type { BoardLead, LeadMatch } from './domain/lead'
import {
  boardPayload,
  boardQuerySchema,
  createLeadSchema,
  last3Schema,
  leadIdSchema,
  matchPhonePayload,
  matchPhoneSchema,
  matchRows,
} from './schemas'

function mapError(code: string | undefined, message: string): string {
  if (code === '42501') return 'Bạn không có quyền thực hiện thao tác này'
  if (code === 'P0001' && message) return message
  return 'Không lưu được, kiểm tra mạng rồi thử lại'
}

export async function createLeadAction(input: unknown): Promise<ActionResult> {
  const parsed = createLeadSchema.safeParse(input)
  if (!parsed.success) return fail(parsed.error.issues[0]?.message ?? 'Dữ liệu chưa đúng')
  const allowed = await requirePermission('lead.create')
  if (!allowed.ok) return allowed
  const v = parsed.data
  const supabase = await createClient()
  const { error } = await supabase.rpc('lead_create', {
    p_phone: v.phone,
    p_name: v.name ?? null,
    p_guests: v.guests,
    p_route_code: v.routeCode,
    p_note: v.note ?? null,
  })
  if (error) return fail(mapError(error.code, error.message))
  revalidatePath('/khach-ctv')
  return ok(undefined)
}

export async function cancelLeadAction(id: unknown): Promise<ActionResult> {
  const parsed = leadIdSchema.safeParse(id)
  if (!parsed.success) return fail(parsed.error.issues[0]?.message ?? 'Khách không hợp lệ')
  const allowed = await requirePermission('lead.create')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { error } = await supabase.rpc('lead_cancel', { p_id: parsed.data })
  if (error) return fail(mapError(error.code, error.message))
  revalidatePath('/khach-ctv')
  return ok(undefined)
}

/** 3 số cuối gửi qua Server Action, không đưa vào URL hay log (AGENTS 9). Trả SĐT đã che. */
export async function lookupLeadAction(last3: unknown): Promise<ActionResult<LeadMatch[]>> {
  const parsed = last3Schema.safeParse(last3)
  if (!parsed.success) return fail(parsed.error.issues[0]?.message ?? 'Nhập đúng 3 số cuối điện thoại')
  const allowed = await requirePermission('lead.lookup')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('lead_lookup', { p_last3: parsed.data })
  if (error) return fail(mapError(error.code, error.message))
  const rows = matchRows.safeParse(data ?? [])
  if (!rows.success) return fail('Dữ liệu trả về không đúng định dạng')
  return ok(
    rows.data.map((r) => ({
      id: r.id,
      createdAt: r.created_at,
      customerName: r.customer_name ?? '',
      phoneMasked: r.phone_masked,
      guests: r.guests,
      routeCode: r.route_code ?? '',
      routeName: r.route_name ?? '',
      ctvCode: r.ctv_code,
      ctvName: r.ctv_name ?? '',
    })),
  )
}

/** Quầy gõ ĐỦ SĐT: trùng khách CTV giữ chỗ hôm nay thì trả tên CTV (SĐT che) và máy chủ báo CTV. SĐT gửi qua Server Action (AGENTS 9). */
export async function matchLeadPhoneAction(phone: unknown): Promise<ActionResult<LeadMatch | null>> {
  const parsed = matchPhoneSchema.safeParse(phone)
  if (!parsed.success) return ok(null)
  const allowed = await requirePermission(['lead.lookup', 'ticket.sell', 'waitlist.manage'])
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('lead_match_phone', { p_phone: parsed.data })
  if (error) return fail(mapError(error.code, error.message))
  const p = matchPhonePayload.safeParse(data)
  if (!p.success) return fail('Dữ liệu trả về không đúng định dạng')
  const r = p.data.match
  if (!r) return ok(null)
  return ok({
    id: r.id,
    createdAt: r.created_at,
    customerName: r.customer_name ?? '',
    phoneMasked: r.phone_masked,
    guests: r.guests,
    routeCode: r.route_code ?? '',
    routeName: r.route_name ?? '',
    ctvCode: r.ctv_code,
    ctvName: r.ctv_name ?? '',
  })
}

export async function markNotificationsReadAction(): Promise<ActionResult> {
  const allowed = await requirePermission('lead.create')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { error } = await supabase.rpc('notifications_mark_read')
  if (error) return fail(mapError(error.code, error.message))
  return ok(undefined)
}

/** Bảng khách CTV hôm nay cho quầy; q = 3 số cuối / số đủ / tên (gửi qua Server Action, AGENTS 9). */
export async function leadBoardAction(q: unknown): Promise<ActionResult<BoardLead[]>> {
  const parsed = boardQuerySchema.safeParse(q ?? '')
  if (!parsed.success) return fail('Từ khóa tra quá dài')
  const allowed = await requirePermission(['lead.lookup', 'ticket.sell', 'waitlist.manage'])
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('lead_board', { p_q: parsed.data })
  if (error) return fail(mapError(error.code, error.message))
  const p = boardPayload.safeParse(data)
  if (!p.success) return fail('Dữ liệu trả về không đúng định dạng')
  return ok(
    p.data.rows.map((r) => ({
      id: r.id,
      createdAt: r.created_at,
      customerName: r.customer_name ?? '',
      phoneMasked: r.phone_masked,
      phone: r.phone,
      guests: r.guests,
      routeCode: r.route_code ?? '',
      routeName: r.route_name ?? '',
      ctvCode: r.ctv_code,
      ctvName: r.ctv_name ?? '',
      status: r.status,
      orderCode: r.order_code ?? '',
      note: r.note ?? '',
      inWaitlist: r.in_waitlist,
    })),
  )
}

/** Đưa khách CTV (chưa mua vé) vào hàng chờ đăng ký. SĐT lấy trong DB theo id, không đi qua trình duyệt. */
export async function leadToWaitlistAction(id: unknown): Promise<ActionResult> {
  const parsed = leadIdSchema.safeParse(id)
  if (!parsed.success) return fail(parsed.error.issues[0]?.message ?? 'Khách không hợp lệ')
  const allowed = await requirePermission('waitlist.manage')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { error } = await supabase.rpc('lead_to_waitlist', { p_id: parsed.data })
  if (error) return fail(mapError(error.code, error.message))
  revalidatePath('/hang-cho')
  return ok(undefined)
}
