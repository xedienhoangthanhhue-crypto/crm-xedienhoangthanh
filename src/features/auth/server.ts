import 'server-only'
import { createAdminClient } from '@/lib/supabase/admin'
import { createClient } from '@/lib/supabase/server'

/** Xoá tài khoản đăng nhập (không xoá nhân viên). Người gọi PHẢI được RPC hr_account_reset cho phép trước. */
export async function deleteLoginAccount(userId: string): Promise<boolean> {
  const { error } = await createAdminClient().auth.admin.deleteUser(userId)
  return !error
}

export type MfaState = { factorId: string | null; verified: boolean }

/** factorId = thiết bị đã đăng ký; verified = phiên này đã nhập mã (AAL2). */
export async function getMfaState(): Promise<MfaState> {
  const supabase = await createClient()
  const [factors, level] = await Promise.all([
    supabase.auth.mfa.listFactors(),
    supabase.auth.mfa.getAuthenticatorAssuranceLevel(),
  ])
  return {
    factorId: factors.data?.totp[0]?.id ?? null,
    verified: level.data?.currentLevel === 'aal2',
  }
}
