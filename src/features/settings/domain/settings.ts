/** Cài đặt: phân quyền, ngân hàng, cấu hình chung, nhật ký, chất lượng dịch vụ. Thuần (AGENTS 3). */

export const BANKS = [
  ['BIDV', 'BIDV'],
  ['VCB', 'Vietcombank'],
  ['TCB', 'Techcombank'],
  ['MB', 'MB Bank'],
  ['ACB', 'ACB'],
  ['VPB', 'VPBank'],
  ['TPB', 'TPBank'],
  ['STB', 'Sacombank'],
  ['ICB', 'VietinBank'],
  ['VBA', 'Agribank'],
  ['SHB', 'SHB'],
  ['VIB', 'VIB'],
  ['HDB', 'HDBank'],
  ['OCB', 'OCB'],
  ['MSB', 'MSB'],
  ['EIB', 'Eximbank'],
  ['LPB', 'LPBank'],
  ['SCB', 'SCB'],
] as const
export const bankName = (code: string): string => BANKS.find((b) => b[0] === code)?.[1] ?? code

export type BankAccount = { bankCode: string; acc: string; name: string; isDefault: boolean }
export type GeneralSettings = { complaintPhone: string; dropoffPlaces: string; overtimeGrace: number }
export type SettingsData = { general: GeneralSettings; banks: BankAccount[] }

export type PermInfo = { key: string; module: string; name: string; sensitive: boolean }
export type RoleInfo = { key: string; name: string; locked: boolean; perms: string[] }
export type Matrix = { permissions: PermInfo[]; roles: RoleInfo[] }
export type StaffPerms = {
  code: string
  name: string
  role: string
  active: boolean
  overrides: Record<string, 'allow' | 'deny'>
  effective: string[]
}

export type AuditRow = {
  id: number
  at: string
  actor: string
  actorName: string
  role: string
  tbl: string
  key: string
  op: string
  old: unknown
  nu: unknown
}

export const FEEDBACK_KINDS = [
  { key: 'khen', label: 'Khen' },
  { key: 'gop_y', label: 'Góp ý' },
  { key: 'su_co', label: 'Sự cố' },
  { key: 'that_lac', label: 'Đồ thất lạc' },
] as const
export const FEEDBACK_STATUS = [
  { key: 'moi', label: 'Mới' },
  { key: 'dang_xu_ly', label: 'Đang xử lý' },
  { key: 'da_xu_ly', label: 'Đã xử lý' },
] as const
export type Feedback = {
  id: number
  at: string
  kind: string
  stars: number | null
  order: string
  vehicle: string
  driver: string
  driverName: string
  content: string
  status: string
  by: string
  handledBy: string
  handledAt: string | null
  resolution: string
}
export const kindLabel = (k: string): string => FEEDBACK_KINDS.find((x) => x.key === k)?.label ?? k
export const statusLabel = (k: string): string => FEEDBACK_STATUS.find((x) => x.key === k)?.label ?? k
export const starsText = (n: number | null): string => (n === null ? '' : '★'.repeat(n) + '☆'.repeat(5 - n))

/** Kết quả quyền một người: kế thừa từ vai trò, hoặc bị override. */
export function permResult(
  key: string,
  rolePerms: readonly string[],
  override: 'allow' | 'deny' | undefined,
): { allowed: boolean; why: string } {
  if (override === 'deny') return { allowed: false, why: 'Cấm riêng' }
  if (override === 'allow') return { allowed: true, why: 'Cho phép riêng' }
  const inRole = rolePerms.includes(key)
  return { allowed: inRole, why: inRole ? 'Theo vai trò' : 'Không có' }
}

/** URL xem thử mã QR (VietQR). Số tài khoản chỉ đi tới dịch vụ ảnh, không lưu / không ghi log. */
export function qrPreviewUrl(a: Pick<BankAccount, 'bankCode' | 'acc' | 'name'>): string {
  if (!a.bankCode || !/^\d{6,20}$/.test(a.acc)) return ''
  return `https://img.vietqr.io/image/${encodeURIComponent(a.bankCode)}-${encodeURIComponent(a.acc)}-compact2.png?accountName=${encodeURIComponent(a.name)}`
}

/** Tóm tắt nhật ký: liệt kê khoá bị đổi (không in cả JSON dài). */
export function summarizeChange(old: unknown, nu: unknown): string {
  const pick = (v: unknown) => (v && typeof v === 'object' ? (v as Record<string, unknown>) : {})
  const o = pick(old)
  const n = pick(nu)
  const keys = [...new Set([...Object.keys(o), ...Object.keys(n)])].slice(0, 6)
  return keys
    .map(
      (k) =>
        `${k}: ${o[k] === undefined ? '∅' : JSON.stringify(o[k])} → ${n[k] === undefined ? '∅' : JSON.stringify(n[k])}`,
    )
    .join('; ')
}
