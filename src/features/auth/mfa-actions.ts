'use server'

import { revalidatePath } from 'next/cache'
import { createClient } from '@/lib/supabase/server'
import { getClaims } from '@/shared/auth/session'
import type { ActionResult } from '@/shared/errors'
import { fail } from '@/shared/errors'
import { mfaVerifySchema } from './schemas'

const signedOut = 'Phiên đăng nhập đã hết, đăng nhập lại'

/** Tạo thiết bị TOTP mới. Mã QR và khoá chỉ trả về cho chính người đang đăng nhập, không lưu, không log. */
export async function mfaEnrollAction(): Promise<
  ActionResult<{ factorId: string; qr: string; secret: string }>
> {
  if (!(await getClaims())) return fail(signedOut)
  const supabase = await createClient()
  const { data: list, error: listError } = await supabase.auth.mfa.listFactors()
  if (listError) return fail('Không đọc được trạng thái xác thực, thử lại')
  if (list.totp.length > 0) return fail('Tài khoản đã đăng ký rồi, tải lại trang rồi nhập mã')
  // bỏ các lần quét dở trước đó (chưa xác nhận)
  for (const f of list.all) {
    if (f.status === 'unverified') await supabase.auth.mfa.unenroll({ factorId: f.id })
  }
  const { data, error } = await supabase.auth.mfa.enroll({
    factorType: 'totp',
    friendlyName: `CRM ${Date.now()}`,
  })
  if (error) return fail('Không tạo được mã QR, thử lại sau ít phút')
  return { ok: true, data: { factorId: data.id, qr: data.totp.qr_code, secret: data.totp.secret } }
}

/** Nhập mã 6 số: xác nhận đăng ký, hoặc nâng phiên hiện tại lên AAL2. */
export async function mfaVerifyAction(input: unknown): Promise<ActionResult> {
  const parsed = mfaVerifySchema.safeParse(input)
  if (!parsed.success) return fail(parsed.error.issues[0]?.message ?? 'Mã không hợp lệ')
  if (!(await getClaims())) return fail(signedOut)
  const supabase = await createClient()
  const { error } = await supabase.auth.mfa.challengeAndVerify({
    factorId: parsed.data.factorId,
    code: parsed.data.code,
  })
  if (error) return fail('Mã không đúng hoặc đã hết hạn. Chờ mã mới trong ứng dụng rồi nhập lại')
  revalidatePath('/', 'layout')
  return { ok: true, data: undefined }
}
