import { normalizePhone } from '@/shared/lib/phone'

/** Tài khoản Supabase đăng nhập bằng email giả từ SĐT, giống legacy. */
export function phoneToEmail(phone: string, domain: string): string {
  return `${normalizePhone(phone)}@${domain}`
}
