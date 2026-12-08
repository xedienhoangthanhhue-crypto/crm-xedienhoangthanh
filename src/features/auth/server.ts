import 'server-only'
import { createClient } from '@/lib/supabase/server'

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
