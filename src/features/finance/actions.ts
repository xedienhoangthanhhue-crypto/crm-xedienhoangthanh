'use server'

import { revalidatePath } from 'next/cache'
import { issueInvoiceForOvertime, type SaleInvoice } from '@/features/einvoice/server'
import { createClient } from '@/lib/supabase/server'
import { requirePermission } from '@/shared/auth/require-permission'
import type { ActionResult } from '@/shared/errors'
import { fail, ok } from '@/shared/errors'
import {
  closeSchema,
  deleteExpenseSchema,
  expenseSchema,
  orderCode,
  receiveOvertimeSchema,
  reconcileDaySchema,
  reopenSchema,
  settleSchema,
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
const done = () => {
  revalidatePath('/doi-soat')
  revalidatePath('/ban-ve')
}

/** Xác nhận khớp MỘT đơn. Máy chủ từ chối đơn chưa thu / chưa hoàn tất / chờ duyệt miễn. */
export async function reconcileOrderAction(code: unknown): Promise<ActionResult> {
  const parsed = orderCode.safeParse(code)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission(['finance.reconcile', 'finance.reconcile_own'])
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { error } = await supabase.rpc('reconcile_order', { p_code: parsed.data })
  if (error) return fail(mapError(error.code, error.message))
  done()
  return ok(undefined)
}

/** Đối soát tất cả khoản chờ của ngày; trả số đơn khớp và số đơn bị bỏ. */
export async function reconcileDayAction(
  input: unknown,
): Promise<ActionResult<{ done: number; skipped: number }>> {
  const parsed = reconcileDaySchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission(['finance.reconcile', 'finance.reconcile_own'])
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('reconcile_day', { p_day: parsed.data.day })
  if (error) return fail(mapError(error.code, error.message))
  done()
  const r = (data ?? {}) as { done?: number; skipped?: number }
  return ok({ done: r.done ?? 0, skipped: r.skipped ?? 0 })
}

/** Lập phiếu chi (máy chủ cộng tổng, cấp mã) hoặc sửa phiếu (có `code`). */
export async function saveExpenseAction(
  input: unknown,
): Promise<ActionResult<{ code: string; total: number }>> {
  const parsed = expenseSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const v = parsed.data
  const allowed = await requirePermission(v.code ? 'expense.edit' : 'expense.create')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const args = {
    p_title: v.title,
    p_category: v.category,
    p_receiver: v.receiver,
    p_phone: v.phone,
    p_car: v.car,
    p_method: v.method,
    p_items: v.items,
    p_note: v.note,
  }
  const { data, error } = v.code
    ? await supabase.rpc('expense_update', { p_code: v.code, ...args })
    : await supabase.rpc('expense_create', args)
  if (error) return fail(mapError(error.code, error.message))
  done()
  const r = (data ?? {}) as { code?: string; total?: number }
  return ok({ code: r.code ?? v.code ?? '', total: r.total ?? 0 })
}

/** Xoá mềm phiếu chi (giám đốc, có lý do). */
export async function deleteExpenseAction(input: unknown): Promise<ActionResult> {
  const parsed = deleteExpenseSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('expense.delete')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { error } = await supabase.rpc('expense_delete', {
    p_code: parsed.data.code,
    p_reason: parsed.data.reason,
  })
  if (error) return fail(mapError(error.code, error.message))
  done()
  return ok(undefined)
}

/** Chi trả một khoản hoàn tiền cho khách. */
export async function settleRefundAction(
  input: unknown,
): Promise<ActionResult<{ order: string; amount: number }>> {
  const parsed = settleSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('finance.mark_paid')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('refund_settle', {
    p_id: parsed.data.id,
    p_method: parsed.data.method,
  })
  if (error) return fail(mapError(error.code, error.message))
  done()
  const r = (data ?? {}) as { order?: string; amount?: number }
  return ok({ order: r.order ?? '', amount: r.amount ?? 0 })
}

export type CloseResult = {
  expectedCash: number
  countedCash: number
  diffCash: number
  expectedTransfer: number
  countedTransfer: number
  diffTransfer: number
  orders: number
}

/** Chốt ca: quầy nhập số đã đếm → máy chủ so với số hệ thống. */
export async function closeShiftAction(input: unknown): Promise<ActionResult<CloseResult>> {
  const parsed = closeSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('finance.mark_paid')
  if (!allowed.ok) return allowed
  const v = parsed.data
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('shift_close', {
    p_counter: v.counter,
    p_day: v.day,
    p_counted_cash: v.cash,
    p_counted_transfer: v.transfer,
    p_note: v.note,
  })
  if (error) return fail(mapError(error.code, error.message))
  done()
  const r = (data ?? {}) as Record<string, number | undefined>
  return ok({
    expectedCash: r.expected_cash ?? 0,
    countedCash: r.counted_cash ?? v.cash,
    diffCash: r.diff_cash ?? 0,
    expectedTransfer: r.expected_transfer ?? 0,
    countedTransfer: r.counted_transfer ?? v.transfer,
    diffTransfer: r.diff_transfer ?? 0,
    orders: r.orders ?? 0,
  })
}

/** Mở lại ca đã chốt: quyền nhạy cảm → MFA (AAL2) + lý do (AGENTS 15). */
export async function reopenShiftAction(input: unknown): Promise<ActionResult> {
  const parsed = reopenSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('finance.edit_money')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { error } = await supabase.rpc('shift_reopen', { p_id: parsed.data.id, p_reason: parsed.data.reason })
  if (error) return fail(mapError(error.code, error.message))
  done()
  return ok(undefined)
}

/**
 * Quầy / kế toán thu tiền bù giờ (0124): ghi đã thu trước, rồi mới xuất hóa đơn bù giờ riêng.
 * Số tiền do máy chủ chốt khi trả khách; người lái chuyến đó không tự xác nhận được (máy chủ kiểm).
 */
export async function receiveOvertimeAction(input: unknown): Promise<ActionResult<{ invoice: SaleInvoice }>> {
  const parsed = receiveOvertimeSchema.safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('finance.mark_paid')
  if (!allowed.ok) return allowed
  const supabase = await createClient()
  const { error } = await supabase.rpc('ot_receive', {
    p_code: parsed.data.code,
    p_method: parsed.data.method ?? null,
    p_counter: parsed.data.counter ?? null,
  })
  if (error) return fail(mapError(error.code, error.message))
  const email = parsed.data.email || undefined
  const invoice = await issueInvoiceForOvertime(parsed.data.code, Boolean(email), email)
  done()
  return ok({ invoice })
}

/** Bù giờ đã thu mà chưa có số hóa đơn (Viettel lỗi lúc thu): quầy gửi lại. Không thu tiền lần nữa. */
export async function retryOvertimeInvoiceAction(
  input: unknown,
): Promise<ActionResult<{ invoice: SaleInvoice }>> {
  const parsed = receiveOvertimeSchema.pick({ code: true }).safeParse(input)
  if (!parsed.success) return fail(first(parsed.error))
  const allowed = await requirePermission('finance.mark_paid')
  if (!allowed.ok) return allowed
  const invoice = await issueInvoiceForOvertime(parsed.data.code, true)
  done()
  return ok({ invoice })
}
