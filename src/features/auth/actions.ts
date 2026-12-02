'use server'

import { redirect } from 'next/navigation'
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
  const supabase = await createClient()
  // Mã kích hoạt do trigger ở DB kiểm (bước 3); lỗi trả chung để không lộ tài khoản nào tồn tại.
  const { data, error } = await supabase.auth.signUp({
    email: phoneToEmail(phone, domain()),
    password,
    options: { data: { phone, code } },
  })
  if (error) {
    return fail(
      /already registered|already exists/i.test(error.message)
        ? vi.login.alreadyActivated
        : vi.login.wrongCode,
    )
  }
  if (!data.session) return fail(vi.login.wrongCode)
  redirect('/')
}

export async function logoutAction(): Promise<void> {
  const supabase = await createClient()
  await supabase.auth.signOut()
  redirect('/dang-nhap')
}
