'use server'

import { redirect } from 'next/navigation'
import { createAdminClient } from '@/lib/supabase/admin'
import { createClient } from '@/lib/supabase/server'
import type { ActionResult } from '@/shared/errors'
import { fail } from '@/shared/errors'
import { vi } from '@/shared/i18n/vi'
import { phoneToEmail } from './domain/login-email'
import { activateSchema, loginSchema } from './schemas'

const domain = () => process.env.LOGIN_EMAIL_DOMAIN ?? 'nv.xedienhoangthanh.vn'

export async function loginAction(input: unknown): Promise<ActionResult> {
  const parsed = loginSchema.safeParse(input)
  if (!parsed.success) return fail(parsed.error.issues[0]?.message ?? vi.login.badPhone)
  const supabase = await createClient()
  const { error } = await supabase.auth.signInWithPassword({
    email: phoneToEmail(parsed.data.phone, domain()),
    password: parsed.data.password,
  })
  if (error) return fail(vi.login.wrongLogin)
  redirect('/')
}

export async function activateAction(input: unknown): Promise<ActionResult> {
  const parsed = activateSchema.safeParse(input)
  if (!parsed.success) return fail(parsed.error.issues[0]?.message ?? vi.login.badPhone)
  const { phone, code, password } = parsed.data
  // Chặn dò mã 6 số: 5 lần sai / 30 phút theo SĐT thì khoá tạm (đếm ở DB, rà soát 05/12/2026)
  const gate = await createClient()
  const { data: allowed } = await gate.rpc('activation_check', { p_phone: phone })
  if (allowed === false)
    return fail('Nhập sai nhiều lần. Chờ 30 phút rồi thử lại, hoặc liên hệ quản lý để cấp lại mã.')
  // Supabase đám mây từ chối email ảo (kiểm MX) khi signUp công khai, nên tạo tài khoản bằng khoá máy chủ
  // (đúng phạm vi AGENTS 8: chỉ tạo/khoá tài khoản). Mã kích hoạt vẫn do trigger ở DB kiểm khi chèn auth.users;
  // lỗi trả chung để không lộ tài khoản nào tồn tại.
  const { error } = await createAdminClient().auth.admin.createUser({
    email: phoneToEmail(phone, domain()),
    password,
    email_confirm: true,
    user_metadata: { phone, code },
  })
  if (error) {
    if (!/already registered|already exists|email_exists/i.test(`${error.code ?? ''} ${error.message}`)) {
      await gate.rpc('activation_fail', { p_phone: phone })
    }
    return fail(
      /already registered|already exists|email_exists/i.test(`${error.code ?? ''} ${error.message}`)
        ? vi.login.alreadyActivated
        : vi.login.wrongCode,
    )
  }
  const supabase = await createClient()
  const { error: signInError } = await supabase.auth.signInWithPassword({
    email: phoneToEmail(phone, domain()),
    password,
  })
  if (signInError) return fail(vi.login.wrongLogin)
  redirect('/')
}

export async function logoutAction(): Promise<void> {
  const supabase = await createClient()
  await supabase.auth.signOut()
  redirect('/dang-nhap')
}
